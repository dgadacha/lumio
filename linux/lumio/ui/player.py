"""Lecteur : mpv dessine dans une zone OpenGL de GTK, les commandes sont posées par-dessus.

Le même lecteur sert pour un fichier de la bibliothèque et pour un flux YouTube.
"""

from __future__ import annotations

import ctypes
import locale
import os
from dataclasses import dataclass, field

import gi

gi.require_version("Gtk", "4.0")
gi.require_version("Adw", "1")
from gi.repository import Adw, Gdk, GLib, Gtk  # noqa: E402

from .. import fmt  # noqa: E402
from ..models import SubTrack  # noqa: E402
from .widgets import icon_button, label  # noqa: E402

GL_FRAMEBUFFER_BINDING = 0x8CA6
GL_RENDERER = 0x1F01
SPEEDS = (0.5, 0.75, 1.0, 1.25, 1.5, 2.0)


def _library(*names):
    for name in names:
        try:
            return ctypes.CDLL(name)
        except OSError:
            continue
    return None


_EGL = _library("libEGL.so.1")
_GLX = _library("libGL.so.1", "libGLX.so.0")
_GLES = _library("libGLESv2.so.2")
_OPENGL = _library("libGL.so.1", "libOpenGL.so.0")
for _lib, _name in ((_EGL, "eglGetProcAddress"), (_GLX, "glXGetProcAddressARB")):
    if _lib is not None and hasattr(_lib, _name):
        getattr(_lib, _name).restype = ctypes.c_void_p
        getattr(_lib, _name).argtypes = [ctypes.c_char_p]


def _proc_address(_context, name):
    """mpv demande l'adresse des fonctions OpenGL : EGL (Wayland, X11 récent) puis GLX."""
    for lib, function in ((_EGL, "eglGetProcAddress"), (_GLX, "glXGetProcAddressARB")):
        if lib is not None and hasattr(lib, function):
            address = getattr(lib, function)(name)
            if address:
                return address
    return 0


@dataclass
class Playable:
    """Ce que le lecteur doit lire, et ce qu'il faut savoir pour l'afficher."""

    title: str
    subtitle: str = ""
    url: str = ""                      # fichier local ou flux vidéo
    audio_url: str | None = None       # piste audio séparée, en streaming
    start: float = 0
    user_agent: str | None = None
    remote_subtitles: list[SubTrack] = field(default_factory=list)
    heights: list[int] = field(default_factory=list)   # définitions proposées, en streaming
    height: int | None = None
    quality_label: str = ""
    is_stream: bool = False
    fallback_url: str | None = None    # manifeste adaptatif, si les flux directs sont refusés


class PlayerPage(Adw.NavigationPage):
    """Page du lecteur. `on_progress(position, durée)` est appelé régulièrement et à la fermeture ;
    `on_quality(hauteur)` demande un autre flux ; `on_close()` revient à la page précédente."""

    def __init__(self, media: Playable, volume: float, on_progress, on_close, on_quality=None,
                 on_volume=None) -> None:
        super().__init__(title=media.title, tag="player")
        self.media = media
        self._on_progress, self._on_close = on_progress, on_close
        self._on_quality, self._on_volume = on_quality, on_volume
        self._volume = volume
        self._mpv = None
        self._context = None
        self._proc = None
        self._seeking = False
        self._closed = False
        self._menus: list[Gtk.MenuButton] = []
        self._tried_fallback = False
        self._hide_timer = 0
        self._flash_timer = 0
        self._ticks = 0
        self._last = (0.0, 0.0)
        self.error: str | None = None
        self.messages: list[str] = []
        self.renderer = ""

        self.add_css_class("player")
        overlay = Gtk.Overlay()
        self.set_child(overlay)

        self._area = Gtk.GLArea()
        self._area.set_hexpand(True)
        self._area.set_vexpand(True)
        self._area.set_auto_render(False)
        self._area.connect("realize", self._realize)
        self._area.connect("unrealize", self._unrealize)
        self._area.connect("render", self._render)
        overlay.set_child(self._area)

        # Haut : retour, titre.
        self._top = Gtk.Box(spacing=12, valign=Gtk.Align.START)
        self._top.add_css_class("player-top")
        self._top.append(icon_button("go-previous-symbolic", "Retour (Échap)", self.close))
        titles = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=2, hexpand=True)
        titles.append(label(media.title, "player-title"))
        self._subtitle = label(media.subtitle, "dim")
        titles.append(self._subtitle)
        self._top.append(titles)
        overlay.add_overlay(self._top)

        # Centre : retour visuel d'une action, attente, erreur.
        self._flash = Gtk.Label(halign=Gtk.Align.CENTER, valign=Gtk.Align.CENTER, visible=False)
        self._flash.add_css_class("osd-flash")
        overlay.add_overlay(self._flash)
        self._spinner = Gtk.Spinner(halign=Gtk.Align.CENTER, valign=Gtk.Align.CENTER, spinning=True)
        self._spinner.set_size_request(48, 48)
        overlay.add_overlay(self._spinner)

        # Bas : barre de progression et commandes.
        self._bottom = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=4, valign=Gtk.Align.END)
        self._bottom.add_css_class("player-bottom")
        self._seek = Gtk.Scale.new_with_range(Gtk.Orientation.HORIZONTAL, 0, 1, 1)
        self._seek.set_draw_value(False)
        self._seek.set_hexpand(True)
        self._seek.set_focusable(False)
        self._seek.connect("change-value", self._seek_changed)
        self._bottom.append(self._seek)

        controls = Gtk.Box(spacing=6)
        self._play_button = icon_button("media-playback-pause-symbolic", "Lecture / pause (Espace)", self.toggle_pause)
        controls.append(self._play_button)
        controls.append(icon_button("media-seek-backward-symbolic", "Reculer de 10 s (←)", lambda: self.seek_by(-10)))
        controls.append(icon_button("media-seek-forward-symbolic", "Avancer de 10 s (→)", lambda: self.seek_by(10)))
        self._mute_button = icon_button("audio-volume-high-symbolic", "Couper le son (M)", self.toggle_mute)
        controls.append(self._mute_button)
        self._volume_scale = Gtk.Scale.new_with_range(Gtk.Orientation.HORIZONTAL, 0, 100, 5)
        self._volume_scale.set_draw_value(False)
        self._volume_scale.set_size_request(90, -1)
        self._volume_scale.set_focusable(False)
        self._volume_scale.set_value(volume)
        self._volume_scale.connect("value-changed", lambda s: self._set_volume(s.get_value(), flash=False))
        controls.append(self._volume_scale)
        self._time = Gtk.Label(label="0:00 / 0:00", hexpand=True, xalign=0, margin_start=8)
        self._time.add_css_class("time")
        controls.append(self._time)

        self._subs_button = self._menu_button("media-view-subtitles-symbolic", "Sous-titres", self._fill_subtitles)
        controls.append(self._subs_button)
        self._audio_button = self._menu_button("audio-x-generic-symbolic", "Piste audio", self._fill_audio)
        controls.append(self._audio_button)
        controls.append(self._menu_button("power-profile-performance-symbolic", "Vitesse", self._fill_speed))
        if media.is_stream and media.heights and on_quality:
            controls.append(self._menu_button("preferences-system-symbolic", "Qualité", self._fill_quality))
        controls.append(icon_button("view-fullscreen-symbolic", "Plein écran (F)", self.toggle_fullscreen))
        self._bottom.append(controls)
        overlay.add_overlay(self._bottom)

        # Souris et clavier.
        motion = Gtk.EventControllerMotion()
        motion.connect("motion", self._pointer_moved)
        overlay.add_controller(motion)
        click = Gtk.GestureClick(button=Gdk.BUTTON_PRIMARY)
        click.connect("released", self._clicked)
        self._area.add_controller(click)
        scroll = Gtk.EventControllerScroll(flags=Gtk.EventControllerScrollFlags.VERTICAL)
        scroll.connect("scroll", lambda _c, _dx, dy: self._set_volume(self._volume - 5 * dy) or True)
        self._area.add_controller(scroll)
        # Les touches arrivent par la fenêtre (voir `Lumio._key`) : quand les commandes se cachent,
        # plus rien n'a le focus dans la page, et un contrôleur posé ici ne recevrait plus rien.
        self._last_pointer = (-1.0, -1.0)
        self.connect("hiding", lambda *_: self._shutdown())

    # ------------------------------------------------------------ mpv

    def _realize(self, area: Gtk.GLArea) -> None:
        area.make_current()
        if area.get_error() is not None:
            self._fail("OpenGL est indisponible : impossible d'afficher la vidéo.")
            return
        import mpv  # importé ici : l'app s'ouvre même si la bibliothèque manque

        # GTK règle les nombres à la française ; mpv exige le point décimal.
        locale.setlocale(locale.LC_NUMERIC, "C")
        extra = {}
        software = self._software_rendering(area)
        if software or area.get_context().get_use_es():
            # Sans carte graphique (machine virtuelle, pilote absent), les filtres d'agrandissement
            # soignés de mpv donnent une image quadrillée, et même noire avec un contexte GLES.
            # Faute d'avoir pu l'essayer sur du matériel, GLES prend aussi le filtre simple.
            extra = {"scale": "bilinear", "cscale": "bilinear", "dscale": "bilinear"}
            if software:
                extra["hwdec"] = "no"
        try:
            self._mpv = mpv.MPV(
                vo="libmpv", hwdec="auto-safe", keep_open="yes", ytdl=False, osc=False,
                input_default_bindings=False, input_vo_keyboard=False, sub_auto="fuzzy",
                audio_client_name="Lumio", volume=self._volume, volume_max=100,
                log_handler=self._log, loglevel="warn",
                # Sans sortie son, la lecture continue en silence au lieu de s'arrêter.
                audio_fallback_to_null="yes",
            )
            for name, value in extra.items():
                self._set(name, value)
            self._proc = mpv.MpvGlGetProcAddressFn(_proc_address)
            self._context = mpv.MpvRenderContext(
                self._mpv, "opengl", opengl_init_params={"get_proc_address": self._proc})
        except Exception as error:  # noqa: BLE001 : mpv lève des types variés selon la version
            self._fail(f"Le lecteur n'a pas pu démarrer : {error}")
            return
        self._context.update_cb = lambda: GLib.idle_add(self._queue_render)
        self._load(self.media.url, self.media.audio_url, self.media.start)
        self._tick_source = GLib.timeout_add(250, self._tick)
        self._schedule_hide()

    def _gl(self, area: Gtk.GLArea):
        """La bibliothèque OpenGL qui correspond au contexte de la zone (GLES ou OpenGL)."""
        return (_GLES or _OPENGL) if area.get_context().get_use_es() else (_OPENGL or _GLES)

    def _software_rendering(self, area: Gtk.GLArea) -> bool:
        gl = self._gl(area)
        if gl is None:
            return False
        gl.glGetString.restype = ctypes.c_char_p
        gl.glGetString.argtypes = [ctypes.c_uint]
        self.renderer = (gl.glGetString(GL_RENDERER) or b"").decode("utf-8", "replace")
        return any(name in self.renderer.lower() for name in ("llvmpipe", "softpipe", "swiftshader", "software"))

    def _log(self, level: str, component: str, message: str) -> None:
        """Les avertissements de mpv, gardés pour expliquer un échec de lecture."""
        self.messages.append(f"{component}: {message.strip()}")
        del self.messages[:-12]
        if os.environ.get("LUMIO_DEBUG"):
            print(f"[mpv] {level} {component}: {message.strip()}", flush=True)

    def _load(self, url: str, audio: str | None, start: float) -> None:
        player = self._mpv
        if self.media.user_agent:
            self._set("user-agent", self.media.user_agent)
        self._set("audio-files", [audio] if audio else [])
        self._set("start", f"{max(0.0, start):.2f}")
        player.play(url)

    def _queue_render(self) -> bool:
        if not self._closed:
            self._area.queue_render()
        return False

    def _render(self, area: Gtk.GLArea, _context) -> bool:
        # GTK dessine la zone dans un tampon à lui : mpv doit viser celui-là, pas l'écran.
        gl = self._gl(area)
        if self._context is None or gl is None:
            return False
        framebuffer = ctypes.c_int(0)
        gl.glGetIntegerv(GL_FRAMEBUFFER_BINDING, ctypes.byref(framebuffer))
        scale = area.get_scale_factor()
        self._context.render(flip_y=True, opengl_fbo={
            "w": area.get_width() * scale, "h": area.get_height() * scale, "fbo": framebuffer.value})
        return True

    def _unrealize(self, area: Gtk.GLArea) -> None:
        area.make_current()
        self._shutdown()

    def _shutdown(self) -> None:
        if self._closed:
            return
        self._closed = True
        self._report()
        for timer in (self._hide_timer, self._flash_timer, getattr(self, "_tick_source", 0)):
            if timer:
                GLib.source_remove(timer)
        self._hide_timer = self._flash_timer = self._tick_source = 0
        if self._context is not None:
            if self._area.get_realized():
                self._area.make_current()
            self._context.update_cb = None
            self._context.free()
            self._context = None
        if self._mpv is not None:
            self._mpv.terminate()
            self._mpv = None
        window = self.get_root()
        if isinstance(window, Gtk.Window) and window.is_fullscreen():
            window.unfullscreen()

    def _fail(self, message: str) -> None:
        self.error = message
        self._spinner.set_visible(False)
        self._flash.set_label(message)
        self._flash.set_visible(True)

    def _get(self, name: str):
        try:
            return getattr(self._mpv, name.replace("-", "_")) if self._mpv is not None else None
        except Exception:  # noqa: BLE001 : propriété indisponible tant que rien n'est chargé
            return None

    def _set(self, name: str, value) -> None:
        if self._mpv is not None:
            setattr(self._mpv, name.replace("-", "_"), value)

    # ------------------------------------------------------------ état

    @property
    def position(self) -> float:
        return self._last[0]

    @property
    def duration(self) -> float:
        return self._last[1]

    def _tick(self) -> bool:
        if self._closed or self._mpv is None:
            return False
        position, duration = self._get("time-pos"), self._get("duration")
        if isinstance(position, (int, float)) and isinstance(duration, (int, float)) and duration > 0:
            self._last = (float(position), float(duration))
            if not self._seeking:
                self._seek.set_range(0, duration)
                self._seek.set_value(position)
            self._time.set_label(f"{fmt.clock(position)} / {fmt.clock(duration)}")
        paused = bool(self._get("pause"))
        self._play_button.set_icon_name(
            "media-playback-start-symbolic" if paused else "media-playback-pause-symbolic")
        loading = self._get("time-pos") is None or bool(self._get("paused-for-cache"))
        self._spinner.set_visible(loading and self.error is None)
        if self._get("idle-active") and self._ticks > 8 and self._last[1] == 0:
            # Rien n'a pu être ouvert : on tente le manifeste adaptatif avant d'abandonner.
            if self.media.fallback_url and not self._tried_fallback:
                self._tried_fallback = True
                self._load(self.media.fallback_url, None, self.media.start)
            elif self.error is None:
                reason = ("le flux a été refusé. Rouvrez la vidéo, ou téléchargez-la."
                          if self.media.is_stream else "mpv n'a pas pu ouvrir ce fichier.")
                detail = f"\n{self.messages[-1]}" if self.messages else ""
                self._fail(f"Lecture impossible : {reason}{detail}")
        if self._get("eof-reached") and self._last[1] > 0:
            self._last = (self._last[1], self._last[1])
            self.close()
            return False
        self._ticks += 1
        if self._ticks % 20 == 0:
            self._report()
        return True

    def _report(self) -> None:
        position, duration = self._last
        if duration > 0:
            self._on_progress(position, duration)

    # ------------------------------------------------------------ commandes

    def close(self) -> None:
        self._shutdown()
        self._on_close()

    def toggle_pause(self) -> None:
        if self._mpv is None:
            return
        paused = not bool(self._get("pause"))
        self._set("pause", paused)
        self._show_flash("Pause" if paused else "Lecture")

    def seek_by(self, seconds: float) -> None:
        if self._mpv is None or self._last[1] <= 0:
            return
        self._mpv.command("seek", str(seconds), "relative")
        self._show_flash(f"{'+' if seconds > 0 else '−'} {abs(int(seconds))} s")

    def seek_fraction(self, fraction: float) -> None:
        if self._mpv is None or self._last[1] <= 0:
            return
        self._mpv.command("seek", f"{self._last[1] * fraction:.2f}", "absolute")
        self._show_flash(f"{int(fraction * 100)} %")

    def _seek_changed(self, _scale, _scroll, value) -> bool:
        if self._mpv is not None and self._last[1] > 0:
            self._seeking = True
            self._mpv.command("seek", f"{max(0.0, min(value, self._last[1])):.2f}", "absolute")
            GLib.timeout_add(400, self._seek_done)
        return False

    def _seek_done(self) -> bool:
        self._seeking = False
        return False

    def _set_volume(self, value: float, flash: bool = True) -> None:
        value = max(0.0, min(100.0, value))
        if value == self._volume and not flash:
            return
        self._volume = value
        if self._mpv is not None:
            self._set("volume", value)
            self._set("mute", False)
        if abs(self._volume_scale.get_value() - value) > 0.5:
            self._volume_scale.set_value(value)
        self._mute_button.set_icon_name(
            "audio-volume-muted-symbolic" if value == 0 else "audio-volume-high-symbolic")
        if self._on_volume:
            self._on_volume(value)
        if flash:
            self._show_flash(f"Volume {int(value)} %")

    def toggle_mute(self) -> None:
        if self._mpv is None:
            return
        muted = not bool(self._get("mute"))
        self._set("mute", muted)
        self._mute_button.set_icon_name(
            "audio-volume-muted-symbolic" if muted else "audio-volume-high-symbolic")
        self._show_flash("Son coupé" if muted else "Son rétabli")

    def toggle_fullscreen(self) -> None:
        window = self.get_root()
        if isinstance(window, Gtk.Window):
            window.unfullscreen() if window.is_fullscreen() else window.fullscreen()

    # ------------------------------------------------------------ panneaux

    def _menu_button(self, icon: str, tooltip: str, fill) -> Gtk.MenuButton:
        menu = Gtk.MenuButton(icon_name=icon, tooltip_text=tooltip)
        menu.add_css_class("flat")
        menu.add_css_class("circular")
        menu.set_focusable(False)
        popover = Gtk.Popover()
        menu.set_popover(popover)
        popover.connect("show", lambda p: p.set_child(self._choices(p, fill())))
        self._menus.append(menu)
        return menu

    def _choices(self, popover: Gtk.Popover, entries: list[tuple[str, bool, object]]) -> Gtk.Widget:
        box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL)
        for text, selected, action in entries:
            row = Gtk.Button()
            row.add_css_class("flat")
            content = Gtk.Box(spacing=8)
            check = Gtk.Image.new_from_icon_name("object-select-symbolic")
            check.set_opacity(1 if selected else 0)
            content.append(check)
            content.append(Gtk.Label(label=text, xalign=0))
            row.set_child(content)

            def run(_button, action=action) -> None:
                popover.popdown()
                action()

            row.connect("clicked", run)
            box.append(row)
        scroller = Gtk.ScrolledWindow()
        scroller.set_policy(Gtk.PolicyType.NEVER, Gtk.PolicyType.AUTOMATIC)
        scroller.set_propagate_natural_height(True)
        scroller.set_max_content_height(360)
        scroller.set_child(box)
        return scroller

    def _tracks(self, kind: str) -> list[dict]:
        tracks = self._get("track-list") or []
        return [t for t in tracks if isinstance(t, dict) and t.get("type") == kind]

    @staticmethod
    def _track_name(track: dict) -> str:
        language = fmt.language(track["lang"]) if track.get("lang") else ""
        title = track.get("title") or ""
        return " — ".join(part for part in (language, title) if part) or f"Piste {track.get('id')}"

    def _fill_subtitles(self) -> list[tuple[str, bool, object]]:
        tracks = self._tracks("sub")
        entries = [("Désactivés", not any(t.get("selected") for t in tracks), lambda: self._select("sid", "no"))]
        loaded = set()
        for track in tracks:
            loaded.add(track.get("title"))
            entries.append((self._track_name(track), bool(track.get("selected")),
                            lambda i=track["id"]: self._select("sid", i)))
        for remote in self.media.remote_subtitles:
            name = remote.name + (" (automatiques)" if remote.auto else "")
            if remote.url and name not in loaded:
                entries.append((name, False, lambda r=remote, n=name: self._add_subtitle(r, n)))
        return entries

    def _add_subtitle(self, track: SubTrack, name: str) -> None:
        if self._mpv is not None:
            # Les sous-titres se chargent à la demande, comme sur le Mac.
            self._mpv.command_async("sub-add", track.url, "select", name, track.code)
            self._show_flash(f"Sous-titres : {name}")

    def _fill_audio(self) -> list[tuple[str, bool, object]]:
        return [(self._track_name(t), bool(t.get("selected")), lambda i=t["id"]: self._select("aid", i))
                for t in self._tracks("audio")]

    def _fill_speed(self) -> list[tuple[str, bool, object]]:
        current = self._get("speed") or 1.0
        return [(f"{str(s).replace('.', ',')}×" if s != 1.0 else "Normale", abs(current - s) < 0.01,
                 lambda s=s: self._select("speed", s)) for s in SPEEDS]

    def _fill_quality(self) -> list[tuple[str, bool, object]]:
        return [(f"{h}p", h == self.media.height, lambda h=h: self._on_quality(h)) for h in self.media.heights]

    def _select(self, name: str, value) -> None:
        if self._mpv is not None:
            self._set(name, value)

    def change_source(self, media: Playable) -> None:
        """Autre définition du même flux : on reprend au même endroit."""
        position = self._last[0]
        self.media = media
        self._subtitle.set_label(media.subtitle)
        self._tried_fallback = False
        if self._mpv is not None:
            chosen = next((t for t in self._tracks("sub") if t.get("selected") and t.get("external")), None)
            self._load(media.url, media.audio_url, position)
            self._show_flash(media.quality_label)
            if chosen and chosen.get("external-filename"):
                # Le nouveau flux repart sans les sous-titres ajoutés : on remet celui qui était affiché.
                GLib.timeout_add(1500, self._restore_subtitle, chosen)

    def _restore_subtitle(self, track: dict) -> bool:
        if self._mpv is not None and not self._closed:
            self._mpv.command_async("sub-add", track["external-filename"], "select",
                                    track.get("title") or "", track.get("lang") or "")
        return False


    # ------------------------------------------------------------ souris, clavier, affichage

    def _show_flash(self, text: str) -> None:
        if self.error is not None:
            return
        self._flash.set_label(text)
        self._flash.set_visible(True)
        if self._flash_timer:
            GLib.source_remove(self._flash_timer)
        self._flash_timer = GLib.timeout_add(700, self._hide_flash)

    def _hide_flash(self) -> bool:
        self._flash_timer = 0
        self._flash.set_visible(False)
        return False

    def _pointer_moved(self, _controller, x: float, y: float) -> None:
        # Un pointeur immobile envoie aussi des événements quand l'interface change sous lui.
        if (x, y) == self._last_pointer:
            return
        self._last_pointer = (x, y)
        self._reveal()

    def _reveal(self) -> None:
        self._top.set_visible(True)
        self._bottom.set_visible(True)
        self.set_cursor(None)
        self._schedule_hide()

    def _schedule_hide(self) -> None:
        if self._hide_timer:
            GLib.source_remove(self._hide_timer)
        self._hide_timer = GLib.timeout_add(3000, self._hide_controls)

    def _hide_controls(self) -> bool:
        self._hide_timer = 0
        busy = any(menu.get_active() for menu in self._menus)
        if busy or bool(self._get("pause")) or self._closed:
            return False
        self._top.set_visible(False)
        self._bottom.set_visible(False)
        self.set_cursor(Gdk.Cursor.new_from_name("none"))
        return False

    def _clicked(self, _gesture, count: int, _x, _y) -> None:
        if count == 2:
            self.toggle_pause()  # annule la pause du premier clic
            self.toggle_fullscreen()
        elif count == 1:
            self.toggle_pause()
        self._reveal()

    def handle_key(self, keyval, code, state) -> bool:
        if state & (Gdk.ModifierType.CONTROL_MASK | Gdk.ModifierType.ALT_MASK):
            return False
        if any(menu.get_active() for menu in self._menus):
            return False  # un panneau est ouvert : Échap le referme, les flèches le parcourent
        name = (Gdk.keyval_name(keyval) or "").lower()
        if name in ("space", "k"):
            self.toggle_pause()
        elif name in ("left", "j"):
            self.seek_by(-10)
        elif name in ("right", "l"):
            self.seek_by(10)
        elif name == "up":
            self._set_volume(self._volume + 5)
        elif name == "down":
            self._set_volume(self._volume - 5)
        elif name == "f":
            self.toggle_fullscreen()
        elif name == "m":
            self.toggle_mute()
        elif 10 <= code <= 19:
            # Rangée du haut, par position de touche : « 1 » vaut « & » sur un clavier AZERTY.
            self.seek_fraction(((code - 9) % 10) / 10)
        elif name == "escape":
            window = self.get_root()
            if isinstance(window, Gtk.Window) and window.is_fullscreen():
                window.unfullscreen()
            else:
                self.close()
        else:
            return False
        self._reveal()
        return True
