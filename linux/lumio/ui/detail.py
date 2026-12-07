"""Fiche d'une vidéo : lecture immédiate et options de téléchargement."""

from __future__ import annotations

from dataclasses import replace

import gi

gi.require_version("Gtk", "4.0")
gi.require_version("Adw", "1")
from gi.repository import Adw, Gtk, Pango  # noqa: E402

from .. import fmt  # noqa: E402
from ..models import AUDIO_FORMATS, CODECS, H264, DownloadOptions, VideoDetail, VideoSummary  # noqa: E402
from .widgets import ChipGroup, Cover, button, clear, label  # noqa: E402


class DetailPage(Adw.NavigationPage):
    def __init__(self, app, video: VideoSummary) -> None:
        super().__init__(title=video.title, tag="detail")
        self.app = app
        self.video = video
        self.detail: VideoDetail | None = None
        self.error: str | None = None
        self.options = DownloadOptions(height=int(app.settings.get("default_height")))
        self._subtitle_checks: list[tuple[Gtk.CheckButton, object]] = []

        toolbar = Adw.ToolbarView()
        toolbar.add_top_bar(Adw.HeaderBar(show_title=False))
        self.set_child(toolbar)
        scroller = Gtk.ScrolledWindow()
        scroller.set_policy(Gtk.PolicyType.NEVER, Gtk.PolicyType.AUTOMATIC)
        toolbar.set_content(scroller)
        clamp = Adw.Clamp(maximum_size=1040, margin_start=24, margin_end=24, margin_bottom=40)
        scroller.set_child(clamp)
        page = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=18)
        clamp.set_child(page)

        # En-tête : image, titre, boutons.
        head = Gtk.Box(spacing=24)
        cover = Cover(400, 225, radius=10)
        cover.set_urls(video.hero_images)
        cover.set_valign(Gtk.Align.START)
        head.append(cover)
        info = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=8, hexpand=True, valign=Gtk.Align.CENTER)
        self._title = label(video.title, "page-title", lines=3, selectable=False)
        info.append(self._title)
        self._meta = label(self._meta_line(), "dim", lines=2)
        info.append(self._meta)
        actions = Gtk.Box(spacing=10, margin_top=8)
        self._watch = button("Regarder", "primary", self._watch_clicked, icon="media-playback-start-symbolic")
        actions.append(self._watch)
        self._download = button("Télécharger", "secondary", self._download_clicked, icon="folder-download-symbolic")
        self._download.set_sensitive(False)
        actions.append(self._download)
        info.append(actions)
        self._status = label("", "dim", lines=3)
        info.append(self._status)
        head.append(info)
        page.append(head)

        self._options = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=14)
        self._options.add_css_class("panel")
        waiting = Gtk.Box(spacing=10)
        waiting.append(Gtk.Spinner(spinning=True))
        waiting.append(label("Lecture des formats proposés par YouTube…", "dim"))
        self._options.append(waiting)
        page.append(self._options)

        self._description = label("", "dim", lines=400, selectable=True)
        self._description.set_ellipsize(Pango.EllipsizeMode.NONE)
        page.append(self._description)

        self.refresh_state()
        app.load_detail(video, self._loaded, self._failed)

    # ------------------------------------------------------------ chargement

    def _meta_line(self) -> str:
        video = self.detail.summary if self.detail else self.video
        parts = [video.channel, fmt.views(video.view_count),
                 fmt.year(self.detail.upload_date) if self.detail else "", fmt.long_duration(video.duration)]
        return " · ".join(part for part in parts if part)

    def _failed(self, error: Exception) -> None:
        self.error = str(error)
        clear(self._options)
        self._options.append(label(f"Impossible de lire cette vidéo : {error}", "error", lines=4))

    def _loaded(self, detail: VideoDetail) -> None:
        self.detail = detail
        self._title.set_label(detail.summary.title)
        self._meta.set_label(self._meta_line())
        self._description.set_label(detail.description.strip())
        self._build_options()
        self.refresh_state()

    # ------------------------------------------------------------ options

    def _section(self, title: str) -> Gtk.Box:
        box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=8)
        box.append(label(title.upper(), "section-title"))
        self._options.append(box)
        return box

    def _build_options(self) -> None:
        detail, options = self.detail, self.options
        clear(self._options)
        heights = detail.heights
        if heights:
            options.height = max((h for h in heights if h <= options.height), default=heights[-1])
            available = detail.codecs(options.height)
            options.codec = H264 if H264 in available else next((c for c in CODECS if c in available), H264)
        else:
            options.kind = "audio"

        kind = ChipGroup(self._set_kind)
        kind.add("video", "Vidéo", enabled=bool(heights))
        kind.add("audio", "Audio seul", enabled=bool(detail.audio_formats) or bool(heights))
        self._section("Type").append(kind)

        self._video_box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=14)
        self._options.append(self._video_box)
        outer, self._options = self._options, self._video_box
        resolution = ChipGroup(self._set_height)
        for height in heights:
            resolution.add(height, detail.height_label(height), VideoDetail.height_tag(height))
        self._section("Résolution").append(resolution)
        self._codecs = ChipGroup(self._set_codec)
        for codec in CODECS:
            self._codecs.add(codec, codec.label, codec.container.upper())
        self._section("Codec vidéo").append(self._codecs)
        self._options = outer

        self._audio_box = self._section("Format audio")
        audio = ChipGroup(lambda value: self._set("audio_format", value))
        for key, (name, note) in AUDIO_FORMATS.items():
            audio.add(key, name, note)
        self._audio_box.append(audio)

        if detail.audio_languages:
            languages = ChipGroup(lambda value: self._set("audio_language", value))
            languages.add(None, "Originale")
            for code in detail.audio_languages:
                languages.add(code, fmt.language(code))
            self._section("Piste audio").append(languages)
            languages.select(None)

        tracks = detail.subtitles + [t for t in detail.auto_subtitles if self._common(t.code)]
        if tracks:
            box = self._section("Sous-titres")
            flow = Gtk.FlowBox(selection_mode=Gtk.SelectionMode.NONE, max_children_per_line=6,
                               column_spacing=12, halign=Gtk.Align.START)
            self._subtitle_checks = []
            for track in tracks[:40]:
                check = Gtk.CheckButton(label=track.name + (" (auto)" if track.auto else ""))
                check.connect("toggled", lambda *_: self._subtitles_changed())
                self._subtitle_checks.append((check, track))
                child = Gtk.FlowBoxChild(focusable=False)
                child.set_child(check)
                flow.append(child)
            box.append(flow)

        extras = self._section("Extras")
        row = Gtk.Box(spacing=18)
        for attribute, text in (
            ("embed_subtitles", "Sous-titres intégrés au fichier"),
            ("embed_metadata", "Miniature et métadonnées"),
            ("embed_chapters", "Chapitres"),
            ("remove_sponsors", "Retirer les segments sponsorisés"),
        ):
            check = Gtk.CheckButton(label=text, active=getattr(options, attribute))
            check.connect("toggled", lambda c, a=attribute: self._set(a, c.get_active()))
            row.append(check)
        extras.append(row)

        self._size = label("", "dim")
        self._options.append(self._size)

        kind.select(options.kind)
        resolution.select(options.height)
        audio.select(options.audio_format)
        self._refresh_codecs()
        self._refresh_visibility()

    @staticmethod
    def _common(code: str) -> bool:
        """Les traductions automatiques existent en plus de cent langues : on garde les courantes."""
        return code.endswith("-orig") or code.split("-")[0] in ("fr", "en", "es", "de", "it", "pt")

    def _set(self, attribute: str, value) -> None:
        setattr(self.options, attribute, value)
        self._refresh_size()

    def _set_kind(self, kind: str) -> None:
        self.options.kind = kind
        self._refresh_visibility()

    def _set_height(self, height: int) -> None:
        self.options.height = height
        self._refresh_codecs()

    def _set_codec(self, codec) -> None:
        self.options.codec = codec
        self._refresh_size()

    def _subtitles_changed(self) -> None:
        self.options.subtitles = frozenset(t for check, t in self._subtitle_checks if check.get_active())
        self._refresh_size()

    def _refresh_codecs(self) -> None:
        available = self.detail.codecs(self.options.height)
        for codec in CODECS:
            self._codecs.set_enabled(codec, codec in available)
        if self.options.codec not in available and available:
            self.options.codec = H264 if H264 in available else next(c for c in CODECS if c in available)
        self._codecs.select(self.options.codec)
        self._refresh_size()

    def _refresh_visibility(self) -> None:
        self._video_box.set_visible(self.options.kind == "video")
        self._audio_box.set_visible(self.options.kind == "audio")
        self._refresh_size()

    def _refresh_size(self) -> None:
        if not hasattr(self, "_size"):
            return
        size = fmt.size(self.detail.estimated_size(self.options))
        text = self.options.quality_label + (f" · environ {size}" if size else "")
        self._size.set_label(f"{text} · dossier {self.app.settings.download_dir}")

    # ------------------------------------------------------------ actions

    def refresh_state(self) -> None:
        """Met les boutons d'accord avec la bibliothèque et la file de téléchargements."""
        owned = self.app.library.for_video(self.video.id)
        job = self.app.downloads.job_for(self.video.id)
        self._download.set_sensitive(self.detail is not None and job is None)
        if job is not None:
            self._status.set_label(f"{job.stage} — {int(job.fraction * 100)} %")
        elif owned is not None:
            self._status.set_label(f"Dans votre bibliothèque ({owned.quality}) : « Regarder » lit le fichier, sans connexion.")
        elif self.app.stream_error and self.app.stream_error[0] == self.video.id:
            self._status.set_label(self.app.stream_error[1])
        else:
            self._status.set_label("")
        self._watch.set_sensitive(self.app.stream_loading != self.video.id)

    def _watch_clicked(self) -> None:
        self.app.watch(self.video)
        self.refresh_state()

    def _download_clicked(self) -> None:
        if self.detail is None:
            return
        self.app.downloads.enqueue(self.detail, replace(self.options))
        self.app.toast("Téléchargement ajouté à la file", "Voir", lambda: self.app.show_tab("downloads", pop=True))
        self.refresh_state()
