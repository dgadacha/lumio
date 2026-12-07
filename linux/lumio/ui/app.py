"""L'application : état, fenêtre principale, navigation entre les pages."""

from __future__ import annotations

import time
from concurrent.futures import ThreadPoolExecutor

import gi

gi.require_version("Gtk", "4.0")
gi.require_version("Adw", "1")
from gi.repository import Adw, Gdk, Gio, GLib, Gtk  # noqa: E402

from .. import APP_ID, engine  # noqa: E402
from ..models import HomeRow, LibraryItem, VideoDetail, VideoSummary  # noqa: E402
from ..stores import DownloadManager, History, HomeCache, Library, Settings  # noqa: E402
from .detail import DetailPage  # noqa: E402
from .pages import DownloadsPage, HomePage, LibraryPage, SearchPage, SettingsPage  # noqa: E402
from .player import Playable, PlayerPage  # noqa: E402
from .util import load_css, on_main, run_async  # noqa: E402
from .widgets import label  # noqa: E402

TABS = [
    ("home", "Accueil", "go-home-symbolic"),
    ("search", "Recherche", "system-search-symbolic"),
    ("library", "Bibliothèque", "folder-videos-symbolic"),
    ("downloads", "Téléchargements", "folder-download-symbolic"),
    ("settings", "Réglages", "preferences-system-symbolic"),
]
DETAIL_MAX_AGE = 2 * 3600  # les liens des flux expirent au bout de quelques heures
ROW_SIZE = 14


class Lumio(Adw.Application):
    def __init__(self) -> None:
        super().__init__(application_id=APP_ID, flags=Gio.ApplicationFlags.DEFAULT_FLAGS)
        self.window: Adw.ApplicationWindow | None = None
        self.settings = Settings()
        self.library = Library()
        self.history = History()
        self.downloads = DownloadManager(self.library, self.settings, post=on_main)
        self.home_cache = HomeCache()
        self.home_rows: list[HomeRow] = []
        self.home_error: str | None = None
        self.home_loading = False
        self.search_query = ""
        self.search_results: list[VideoSummary] = []
        self.search_loading = False
        self.search_error: str | None = None
        self._search_token = 0
        self.engine_info: engine.EngineInfo | None = None
        self.engine_message: str | None = None
        self.engine_working = False
        self.stream_loading: str | None = None
        self._session_height: int | None = None
        self.stream_error: tuple[str, str] | None = None
        self._details: dict[str, VideoDetail] = {}
        self._detail_waiters: dict[str, list[tuple]] = {}
        self.player: PlayerPage | None = None
        self.detail_page: DetailPage | None = None
        self.pages: dict[str, Gtk.Widget] = {}

    # ------------------------------------------------------------ fenêtre

    def do_activate(self) -> None:
        if self.window is not None:
            self.window.present()
            return
        Adw.StyleManager.get_default().set_color_scheme(Adw.ColorScheme.FORCE_DARK)
        load_css()
        self.window = Adw.ApplicationWindow(application=self, title="Lumio",
                                            default_width=1360, default_height=860)
        self.window.set_icon_name(APP_ID)
        self._toasts = Adw.ToastOverlay()
        self.window.set_content(self._toasts)
        self.nav = Adw.NavigationView()
        self.nav.connect("popped", self._popped)
        self._toasts.set_child(self.nav)

        root = Gtk.Box()
        root.append(self._sidebar())
        right = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, hexpand=True)
        header = Adw.HeaderBar()
        self.search_entry = Gtk.SearchEntry(placeholder_text="Rechercher, ou coller un lien YouTube")
        self.search_entry.set_size_request(460, -1)
        self.search_entry.connect("activate", lambda entry: self.search(entry.get_text()))
        header.set_title_widget(self.search_entry)
        right.append(header)
        self.stack = Gtk.Stack(vexpand=True, transition_type=Gtk.StackTransitionType.CROSSFADE,
                               transition_duration=120)
        self.pages = {
            "home": HomePage(self), "search": SearchPage(self), "library": LibraryPage(self),
            "downloads": DownloadsPage(self), "settings": SettingsPage(self),
        }
        for name, page in self.pages.items():
            self.stack.add_named(page, name)
        right.append(self.stack)
        root.append(right)
        self.nav.add(Adw.NavigationPage(title="Lumio", tag="main", child=root))

        self.downloads.subscribe(self._downloads_changed)
        self.library.subscribe(self._refresh_detail)
        self._shortcuts()
        self.window.connect("close-request", self._closing)
        self.window.present()

        cached, fresh = self.home_cache.load(self._rows_config())
        self.home_rows = cached
        self.pages["home"].render()
        self._start_engine(load_home=not fresh)

        from .. import debug
        debug.attach(self)

    def _sidebar(self) -> Gtk.Widget:
        box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL)
        box.add_css_class("sidebar")
        box.set_size_request(220, -1)
        brand = Gtk.WindowHandle()
        wordmark = label("Lumio", "wordmark")
        wordmark.set_margin_start(20)
        wordmark.set_margin_top(16)
        wordmark.set_margin_bottom(14)
        brand.set_child(wordmark)
        box.append(brand)
        self._tabs = Gtk.ListBox(selection_mode=Gtk.SelectionMode.SINGLE)
        self._tab_rows: dict[str, Gtk.ListBoxRow] = {}
        for name, text, icon in TABS:
            row = Gtk.ListBoxRow()
            row.tab = name
            content = Gtk.Box(spacing=12)
            content.append(Gtk.Image.new_from_icon_name(icon))
            title = Gtk.Label(label=text, xalign=0, hexpand=True)
            content.append(title)
            if name == "downloads":
                self._badge = Gtk.Label(visible=False)
                self._badge.add_css_class("badge-count")
                content.append(self._badge)
            row.set_child(content)
            self._tabs.append(row)
            self._tab_rows[name] = row
        self._tabs.connect("row-selected", lambda _list, row: row and self.show_tab(row.tab))
        box.append(self._tabs)
        return box

    def _shortcuts(self) -> None:
        controller = Gtk.ShortcutController(scope=Gtk.ShortcutScope.GLOBAL)

        def add(trigger: str, action) -> None:
            def run(*_args) -> bool:
                if self.player is not None:
                    return False
                action()
                return True
            controller.add_shortcut(Gtk.Shortcut.new(
                Gtk.ShortcutTrigger.parse_string(trigger), Gtk.CallbackAction.new(run)))

        add("<Control>f", self.focus_search)
        add("<Control>k", self.focus_search)
        # Par la fermeture de la fenêtre, pour que les téléchargements en cours soient arrêtés proprement.
        add("<Control>q", lambda: self.window.close())
        add("<Alt>Left", self.back)
        self.window.add_controller(controller)
        keys = Gtk.EventControllerKey()
        keys.set_propagation_phase(Gtk.PropagationPhase.CAPTURE)
        keys.connect("key-pressed", self._key)
        self.window.add_controller(keys)

    def _key(self, _controller, keyval, code, state) -> bool:
        if self.player is not None:
            return self.player.handle_key(keyval, code, state)
        if keyval == Gdk.KEY_Escape and self.detail_page is not None:
            self.back()
            return True
        return False

    def focus_search(self) -> None:
        self.back_to_main()
        self.search_entry.grab_focus()

    def _closing(self, _window) -> bool:
        if self.player is not None:
            self.player.close()
        self.downloads.shutdown()
        return False

    # ------------------------------------------------------------ navigation

    def show_tab(self, name: str, pop: bool = False) -> None:
        if pop:
            self.back_to_main()
        self.stack.set_visible_child_name(name)
        row = self._tab_rows[name]
        if self._tabs.get_selected_row() is not row:
            self._tabs.select_row(row)
        if name == "settings":
            self.pages["settings"].render()

    @property
    def tab(self) -> str:
        return self.stack.get_visible_child_name()

    def back(self) -> None:
        if self.nav.get_visible_page().get_tag() != "main":
            self.nav.pop()

    def back_to_main(self) -> None:
        if self.player is not None:
            self.player.close()
        self.nav.pop_to_tag("main")

    def _popped(self, _nav, page) -> None:
        if page is self.detail_page:
            self.detail_page = None
        if page is self.player:
            self.player = None
            self.pages["home"].render()

    def open_detail(self, video: VideoSummary) -> None:
        if self.detail_page is not None and self.detail_page.video.id == video.id:
            return
        self.nav.pop_to_tag("main")
        self.detail_page = DetailPage(self, video)
        self.nav.push(self.detail_page)

    def _refresh_detail(self) -> None:
        if self.detail_page is not None:
            self.detail_page.refresh_state()

    def toast(self, text: str, action_label: str | None = None, action=None) -> Adw.Toast:
        toast = Adw.Toast(title=text, timeout=4, use_markup=False)
        if action_label and action:
            toast.set_button_label(action_label)
            toast.connect("button-clicked", lambda *_: action())
        self._toasts.add_toast(toast)
        return toast

    def _downloads_changed(self) -> None:
        count = self.downloads.active_count
        self._badge.set_label(str(count))
        self._badge.set_visible(count > 0)
        self._refresh_detail()

    # ------------------------------------------------------------ moteur

    def _start_engine(self, load_home: bool) -> None:
        def ready(info: engine.EngineInfo) -> None:
            self.engine_info = info
            due = time.time() - float(self.settings.get("engine_checked_at")) > 86_400
            if not info.managed:
                # Premier lancement : Lumio installe sa propre copie, à jour, du moteur.
                self.update_engine(then=lambda: self.load_home(force=load_home))
            else:
                self.load_home(force=load_home)
                if self.settings.get("auto_update_engine") and due:
                    self.update_engine()
        run_async(engine.info, ready)
        GLib.timeout_add_seconds(3600, self._engine_check)

    def _engine_check(self) -> bool:
        """Toutes les heures : met le moteur à jour s'il n'a pas été vérifié depuis un jour."""
        due = time.time() - float(self.settings.get("engine_checked_at")) > 86_400
        if due and self.settings.get("auto_update_engine") and self.player is None:
            self.update_engine()
        return True

    def update_engine(self, manual: bool = False, then=None) -> None:
        if self.engine_working:
            return
        if self.downloads.active_count and not manual:
            return
        first = self.engine_info is None or not self.engine_info.managed
        self.engine_working = True
        self.downloads.engine_busy = True
        self.engine_message = ("Installation du moteur de téléchargement (une minute, au premier lancement)…"
                               if first else "Mise à jour du moteur…")
        self._engine_changed()

        def log(line: str) -> None:
            on_main(self._engine_log, line, first)

        def work() -> engine.EngineInfo:
            engine.install_or_update(log)
            return engine.info()

        def done(info: engine.EngineInfo) -> None:
            self.engine_info = info
            self.settings.set("engine_checked_at", time.time())
            self._engine_finished(None)
            if manual:
                self.toast(f"Moteur à jour : version {info.version}")
            if then:
                then()

        def failed(error: Exception) -> None:
            self._engine_finished(f"Le moteur n'a pas pu être {'installé' if first else 'mis à jour'} : {error}")
            if then:
                then()

        run_async(work, done, failed)

    def _engine_log(self, line: str, first: bool) -> None:
        if self.engine_working and first and line.startswith(("Collecting", "Downloading", "Installing", "Création", "Téléchargement")):
            self.engine_message = f"Installation du moteur de téléchargement… {line[:70]}"
            self._engine_changed()

    def _engine_finished(self, error: str | None) -> None:
        self.engine_working = False
        self.engine_message = error
        self.downloads.engine_busy = False
        self.downloads.resume()
        self._engine_changed()

    def _engine_changed(self) -> None:
        if not self.home_rows or self.engine_message is None or not self.engine_working:
            self.pages["home"].render()
        self.pages["settings"].render()

    # ------------------------------------------------------------ accueil

    def _rows_config(self) -> str:
        return "\n".join(f"{title}|{query}" for title, query in self.settings.rows())

    def load_home(self, force: bool) -> None:
        if self.home_loading or (not force and self.home_rows):
            return
        if engine.binary() is None:
            self.home_error = self.engine_message or "Le moteur de téléchargement n'est pas installé."
            self.pages["home"].render()
            return
        self.home_loading = True
        self.home_error = None
        config = self._rows_config()
        wanted = self.settings.rows()

        def work() -> tuple[list[HomeRow], str | None]:
            error: list[str] = []

            def fetch(row: tuple[str, str]) -> HomeRow:
                title, query = row
                try:
                    return HomeRow(title, query, engine.search(query, ROW_SIZE))
                except engine.EngineError as problem:
                    error.append(str(problem))
                    return HomeRow(title, query, [])

            with ThreadPoolExecutor(max_workers=3) as pool:
                rows = list(pool.map(fetch, wanted))
            return rows, (error[0] if error else None)

        def done(result: tuple[list[HomeRow], str | None]) -> None:
            rows, error = result
            self.home_loading = False
            if any(row.items for row in rows):
                self.home_rows = rows
                self.home_cache.save(config, rows)
            else:
                self.home_error = error or "YouTube n'a rien renvoyé. Vérifiez la connexion."
            self.pages["home"].render()

        self.pages["home"].render()
        run_async(work, done)

    # ------------------------------------------------------------ recherche

    def search(self, query: str) -> None:
        query = query.strip()
        if not query:
            return
        self._search_token += 1
        token = self._search_token
        self.search_query, self.search_loading, self.search_error = query, True, None
        self.search_results = []
        self.settings.remember_search(query)
        self.show_tab("search", pop=True)
        self.pages["search"].render()

        def done(videos: list[VideoSummary]) -> None:
            if token != self._search_token:
                return
            self.search_loading = False
            self.search_results = videos
            self.pages["search"].render()

        def failed(error: Exception) -> None:
            if token != self._search_token:
                return
            self.search_loading = False
            self.search_error = str(error)
            self.pages["search"].render()

        run_async(lambda: engine.search(query, 30), done, failed)

    # ------------------------------------------------------------ fiche et lecture

    def load_detail(self, video: VideoSummary, done, failed) -> None:
        """Les formats d'une vidéo. Deux demandes pour la même vidéo n'en lancent qu'une."""
        cached = self._details.get(video.id)
        if cached is not None and time.time() - cached.fetched_at < DETAIL_MAX_AGE:
            done(cached)
            return
        waiters = self._detail_waiters.setdefault(video.id, [])
        waiters.append((done, failed))
        if len(waiters) > 1:
            return

        def finished(result, index: int) -> None:
            if index == 0:
                self._details[video.id] = result
            for callbacks in self._detail_waiters.pop(video.id, []):
                callbacks[index](result)

        run_async(lambda: engine.detail(video), lambda d: finished(d, 0), lambda e: finished(e, 1))

    def watch(self, video: VideoSummary) -> None:
        """Lit une vidéo en streaming. Si elle est dans la bibliothèque, on lit le fichier."""
        owned = self.library.for_video(video.id)
        if owned is not None:
            self.play_item(owned)
            return
        if self.stream_loading is not None:
            return
        self.stream_loading, self.stream_error = video.id, None
        preparing = self.toast("Préparation de la lecture…")

        def done(detail: VideoDetail) -> None:
            self.stream_loading = None
            preparing.dismiss()
            media = self._stream_media(detail, self._session_height or int(self.settings.get("stream_height")))
            if media is None:
                self._stream_failed(video, "YouTube ne propose pas de flux lisible directement pour cette vidéo. Vous pouvez la télécharger.")
                return
            media.start = self.history.position(video.id)
            self._refresh_detail()
            self._play(media,
                       on_progress=lambda position, duration: self.history.record(detail.summary, position, duration),
                       on_quality=lambda height: self._change_quality(detail, height))

        def failed(error: Exception) -> None:
            self.stream_loading = None
            preparing.dismiss()
            self._stream_failed(video, str(error))

        self.load_detail(video, done, failed)

    def _stream_failed(self, video: VideoSummary, message: str) -> None:
        self.stream_error = (video.id, message)
        self.toast(message)
        self._refresh_detail()

    def _stream_media(self, detail: VideoDetail, max_height: int) -> Playable | None:
        source = detail.stream_source(max_height)
        if source is None:
            return None
        summary = detail.summary
        return Playable(
            title=summary.title,
            subtitle=" · ".join(part for part in (summary.channel, source.label) if part),
            url=source.video, audio_url=source.audio, user_agent=detail.user_agent,
            remote_subtitles=detail.subtitles + [t for t in detail.auto_subtitles if DetailPage._common(t.code)],
            heights=detail.heights if source.audio else [], height=source.height,
            quality_label=source.label, is_stream=True,
            fallback_url=detail.stream_url if source.audio else None,
        )

    def _change_quality(self, detail: VideoDetail, height: int) -> None:
        media = self._stream_media(detail, height)
        if media is not None and self.player is not None:
            # Vaut jusqu'à la fermeture de l'app ; le plafond durable est celui des Réglages.
            self._session_height = height
            self.player.change_source(media)

    def play_item(self, item: LibraryItem) -> None:
        if not item.media_path.exists():
            self.toast("Le fichier est introuvable : il a été déplacé ou supprimé.")
            return
        media = Playable(
            title=item.title,
            subtitle=" · ".join(part for part in (item.channel, item.quality) if part),
            url=str(item.media_path), start=item.position,
        )
        self._play(media, on_progress=lambda position, duration: self.library.update_position(item.id, position, duration))

    def _play(self, media: Playable, on_progress, on_quality=None) -> None:
        if self.player is not None:
            self.player.close()
        self.player = PlayerPage(
            media, float(self.settings.get("volume")), on_progress, on_close=self._player_closed,
            on_quality=on_quality, on_volume=lambda value: self.settings.set("volume", int(value)))
        self.nav.push(self.player)

    def _player_closed(self) -> None:
        if self.player is not None and self.nav.get_visible_page() is self.player:
            self.nav.pop()

    # ------------------------------------------------------------ bibliothèque

    def open_folder(self, folder: str) -> None:
        Gio.AppInfo.launch_default_for_uri(GLib.filename_to_uri(folder, None), None)

    def trash_item(self, item: LibraryItem) -> None:
        """Met le dossier du titre à la corbeille, d'où il se restaure avec le gestionnaire de fichiers."""
        try:
            Gio.File.new_for_path(item.folder).trash(None)
        except GLib.Error as error:
            self.toast(f"Mise à la corbeille impossible : {error.message}")
            return
        self.library.forget(item)
        self.toast(f"« {item.title[:40]} » est dans la corbeille")


def main(argv: list[str] | None = None) -> int:
    return Lumio().run(argv)
