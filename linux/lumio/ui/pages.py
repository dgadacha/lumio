"""Pages de la fenêtre : accueil, recherche, bibliothèque, téléchargements, réglages."""

from __future__ import annotations

import gi

gi.require_version("Gtk", "4.0")
gi.require_version("Adw", "1")
from gi.repository import Adw, Gio, Gtk  # noqa: E402

from .. import fmt  # noqa: E402
from ..models import HomeRow, LibraryItem, VideoSummary  # noqa: E402
from ..stores import DEFAULT_ROWS, DownloadJob  # noqa: E402
from .util import images, run_async  # noqa: E402
from .widgets import (Cover, Shelf, VideoCard, button, card_grid, clear, grid_add,  # noqa: E402
                      icon_button, label)


def scrolled(child: Gtk.Widget) -> Gtk.ScrolledWindow:
    scroller = Gtk.ScrolledWindow()
    scroller.set_policy(Gtk.PolicyType.NEVER, Gtk.PolicyType.AUTOMATIC)
    scroller.set_child(child)
    return scroller


def status(icon: str, title: str, description: str = "") -> Adw.StatusPage:
    return Adw.StatusPage(icon_name=icon, title=title, description=description, vexpand=True)


def video_card(app, video: VideoSummary) -> VideoCard:
    owned = app.library.for_video(video.id)
    return VideoCard(
        video.title, video.subtitle_line, video.card_images, lambda: app.open_detail(video),
        duration=video.duration,
        progress=owned.progress if owned else app.history.progress(video.id),
        seen=(owned.watched if owned else False) or app.history.watched(video.id),
        menu=[("Regarder", lambda: app.watch(video)), ("Ouvrir la fiche", lambda: app.open_detail(video))],
    )


# ---------------------------------------------------------------- Accueil


class HomePage(Gtk.Box):
    def __init__(self, app) -> None:
        super().__init__(orientation=Gtk.Orientation.VERTICAL)
        self.app = app
        self._box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=22, margin_bottom=40)
        self.append(scrolled(self._box))
        self.get_first_child().set_vexpand(True)
        self.card_count = 0
        self.render()

    def render(self) -> None:
        app = self.app
        clear(self._box)
        self.card_count = 0
        if app.engine_message:
            banner = Gtk.Box(spacing=10, margin_start=30, margin_end=30, margin_top=16)
            banner.add_css_class("banner")
            if app.engine_working:
                banner.append(Gtk.Spinner(spinning=True))
            banner.append(label(app.engine_message, "dim", lines=2))
            self._box.append(banner)
        rows: list[HomeRow] = [row for row in app.home_rows if row.items]
        if not rows:
            if app.home_error:
                page = status("network-error-symbolic", "L'accueil n'a pas pu être chargé", app.home_error)
                page.set_child(button("Réessayer", "secondary", lambda: app.load_home(force=True)))
                page.get_child().set_halign(Gtk.Align.CENTER)
                self._box.append(page)
            else:
                waiting = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=12, vexpand=True,
                                  valign=Gtk.Align.CENTER, margin_top=160)
                spinner = Gtk.Spinner(spinning=True, halign=Gtk.Align.CENTER)
                spinner.set_size_request(36, 36)
                waiting.append(spinner)
                text = label("Chargement de l'accueil…", "dim")
                text.set_halign(Gtk.Align.CENTER)
                waiting.append(text)
                self._box.append(waiting)
            return

        self._box.append(self._hero(rows[0].items[0]))
        resume = app.history.recent()[:12]
        if resume:
            shelf = Shelf("Reprendre la lecture")
            for video, _position in resume:
                shelf.add(video_card(app, video))
                self.card_count += 1
            self._box.append(shelf)
        for row in rows:
            shelf = Shelf(row.title)
            for video in row.items:
                shelf.add(video_card(app, video))
                self.card_count += 1
            self._box.append(shelf)

    def _hero(self, video: VideoSummary) -> Gtk.Widget:
        overlay = Gtk.Overlay()
        cover = Cover(0, 420, radius=0)
        cover.set_urls(video.hero_images)
        overlay.set_child(cover)
        shade = Gtk.Box()
        shade.add_css_class("hero-shade")
        overlay.add_overlay(shade)
        text = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=8, valign=Gtk.Align.END,
                       halign=Gtk.Align.START, margin_start=30, margin_bottom=28)
        text.append(label("À LA UNE", "hero-kicker"))
        title = label(video.title, "hero-title", lines=2)
        title.set_max_width_chars(36)
        text.append(title)
        text.append(label(" · ".join(p for p in (video.subtitle_line, fmt.long_duration(video.duration)) if p), "dim"))
        actions = Gtk.Box(spacing=10, margin_top=8)
        actions.append(button("Regarder", "primary", lambda: self.app.watch(video), icon="media-playback-start-symbolic"))
        actions.append(button("Plus d'infos", "secondary", lambda: self.app.open_detail(video), icon="dialog-information-symbolic"))
        text.append(actions)
        overlay.add_overlay(text)
        return overlay


# ---------------------------------------------------------------- Recherche


class SearchPage(Gtk.Box):
    def __init__(self, app) -> None:
        super().__init__(orientation=Gtk.Orientation.VERTICAL)
        self.app = app
        self.card_count = 0
        self.render()

    def render(self) -> None:
        app = self.app
        clear(self)
        self.card_count = 0
        if app.search_loading:
            box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=12, vexpand=True, valign=Gtk.Align.CENTER)
            spinner = Gtk.Spinner(spinning=True, halign=Gtk.Align.CENTER)
            spinner.set_size_request(36, 36)
            box.append(spinner)
            text = label(f"Recherche de « {app.search_query} »…", "dim")
            text.set_halign(Gtk.Align.CENTER)
            box.append(text)
            self.append(box)
        elif app.search_error:
            self.append(status("dialog-warning-symbolic", "La recherche a échoué", app.search_error))
        elif not app.search_query:
            self.append(status("system-search-symbolic", "Rechercher",
                               "Tapez des mots-clés, ou collez le lien d'une vidéo, d'une playlist ou d'une chaîne."))
        elif not app.search_results:
            self.append(status("system-search-symbolic", "Aucun résultat", f"Rien trouvé pour « {app.search_query} »."))
        else:
            box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=16, margin_top=18, margin_bottom=40)
            heading = label(f"Résultats pour « {app.search_query} »", "page-title")
            heading.set_margin_start(30)
            box.append(heading)
            grid = card_grid()
            for video in app.search_results:
                grid_add(grid, video_card(app, video))
                self.card_count += 1
            box.append(grid)
            scroller = scrolled(box)
            scroller.set_vexpand(True)
            self.append(scroller)


# ---------------------------------------------------------------- Bibliothèque


class LibraryPage(Gtk.Box):
    def __init__(self, app) -> None:
        super().__init__(orientation=Gtk.Orientation.VERTICAL)
        self.app = app
        self.card_count = 0
        app.library.subscribe(self.render)
        self.render()

    def render(self) -> None:
        app = self.app
        clear(self)
        self.card_count = 0
        items = app.library.items
        if not items:
            self.append(status("folder-videos-symbolic", "Votre bibliothèque est vide",
                               "Les vidéos que vous téléchargez apparaissent ici et se lisent sans connexion."))
            return
        box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=16, margin_top=18, margin_bottom=40)
        head = Gtk.Box(spacing=12, margin_start=30, margin_end=30)
        head.append(label("Bibliothèque", "page-title"))
        count = label(f"{len(items)} titre(s) · {fmt.size(app.library.total_size)}", "dim")
        count.set_valign(Gtk.Align.END)
        count.set_margin_bottom(5)
        head.append(count)
        box.append(head)
        grid = card_grid()
        for item in items:
            grid_add(grid, self._card(item))
            self.card_count += 1
        box.append(grid)
        scroller = scrolled(box)
        scroller.set_vexpand(True)
        self.append(scroller)

    def _card(self, item: LibraryItem) -> VideoCard:
        app = self.app
        subtitle = " · ".join(part for part in (item.channel, item.quality, fmt.size(item.size)) if part)
        return VideoCard(
            item.title, subtitle, item.images, lambda: app.play_item(item),
            duration=item.duration, progress=item.progress, seen=item.watched,
            menu=[
                ("Lire", lambda: app.play_item(item)),
                ("Ouvrir le dossier", lambda: app.open_folder(item.folder)),
                ("Mettre à la corbeille", lambda: app.trash_item(item)),
            ],
        )


# ---------------------------------------------------------------- Téléchargements


class DownloadsPage(Gtk.Box):
    def __init__(self, app) -> None:
        super().__init__(orientation=Gtk.Orientation.VERTICAL)
        self.app = app
        self._rows: dict[str, tuple] = {}
        self._signature: tuple = ()
        app.downloads.subscribe(self.render)
        self.render()

    def render(self) -> None:
        jobs = self.app.downloads.jobs
        signature = tuple((job.id, job.active) for job in jobs)
        if signature != self._signature:
            self._signature = signature
            self._rebuild(jobs)
        for job in jobs:
            row = self._rows.get(job.id)
            if row:
                self._update(job, *row)

    def _rebuild(self, jobs: list[DownloadJob]) -> None:
        clear(self)
        self._rows = {}
        if not jobs:
            self.append(status("folder-download-symbolic", "Aucun téléchargement",
                               "Ouvrez la fiche d'une vidéo, choisissez un format, puis « Télécharger »."))
            return
        box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=10, margin_top=18, margin_bottom=40,
                      margin_start=30, margin_end=30)
        head = Gtk.Box(spacing=12)
        title = label("Téléchargements", "page-title")
        title.set_hexpand(True)
        head.append(title)
        if any(not job.active for job in jobs):
            head.append(button("Effacer les terminés", "secondary", self.app.downloads.clear_finished))
        box.append(head)
        for job in jobs:
            box.append(self._row(job))
        scroller = scrolled(box)
        scroller.set_vexpand(True)
        self.append(scroller)

    def _row(self, job: DownloadJob) -> Gtk.Widget:
        row = Gtk.Box(spacing=14)
        row.add_css_class("download-row")
        cover = Cover(128, 72, radius=6)
        cover.set_urls(job.video.card_images)
        row.append(cover)
        middle = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=5, hexpand=True, valign=Gtk.Align.CENTER)
        middle.append(label(job.video.title, "card-title"))
        stage = label("", "card-sub")
        middle.append(stage)
        bar = Gtk.ProgressBar()
        middle.append(bar)
        row.append(middle)
        if job.active:
            cancel = icon_button("process-stop-symbolic", "Annuler", lambda: self.app.downloads.cancel(job))
            cancel.set_valign(Gtk.Align.CENTER)
            row.append(cancel)
        self._rows[job.id] = (stage, bar)
        return row

    def _update(self, job: DownloadJob, stage: Gtk.Label, bar: Gtk.ProgressBar) -> None:
        parts = [job.options.quality_label, job.stage]
        if job.state == DownloadJob.RUNNING:
            parts += [f"{int(job.fraction * 100)} %", fmt.speed(job.speed),
                      f"reste {fmt.long_duration(job.eta)}" if job.eta else ""]
        if job.state == DownloadJob.FAILED and job.error:
            parts.append(job.error)
        stage.set_label(" · ".join(part for part in parts if part))
        if job.state == DownloadJob.FAILED:
            stage.add_css_class("error")
        bar.set_fraction(job.fraction)
        bar.set_visible(job.active)


# ---------------------------------------------------------------- Réglages


class SettingsPage(Gtk.Box):
    def __init__(self, app) -> None:
        super().__init__(orientation=Gtk.Orientation.VERTICAL)
        self.app = app
        settings = app.settings
        page = Adw.PreferencesPage(vexpand=True)
        self.append(page)

        # Lecture
        group = Adw.PreferencesGroup(title="Lecture")
        self._stream = self._combo(
            "Qualité maximale en streaming", "Le lecteur choisit la meilleure définition sous ce plafond.",
            [(2160, "2160p (4K)"), (1440, "1440p"), (1080, "1080p"), (720, "720p"), (480, "480p")],
            settings.get("stream_height"), self._set_stream_height)
        group.add(self._stream)
        page.add(group)

        # Téléchargements
        group = Adw.PreferencesGroup(title="Téléchargements")
        self._folder = Adw.ActionRow(use_markup=False, title="Dossier", subtitle=str(settings.download_dir))
        choose = button("Choisir…", "flat", self._choose_folder)
        choose.set_valign(Gtk.Align.CENTER)
        self._folder.add_suffix(choose)
        reset = icon_button("edit-undo-symbolic", "Revenir au dossier par défaut", lambda: self._set_folder(""))
        reset.set_valign(Gtk.Align.CENTER)
        self._folder.add_suffix(reset)
        group.add(self._folder)
        group.add(self._combo(
            "Résolution par défaut", "Présélectionnée dans la fiche d'une vidéo.",
            [(2160, "2160p (4K)"), (1440, "1440p"), (1080, "1080p"), (720, "720p"), (480, "480p")],
            settings.get("default_height"), lambda value: settings.set("default_height", value)))
        page.add(group)

        # Accueil
        group = Adw.PreferencesGroup(
            title="Rangées de l'accueil",
            description="Une rangée par ligne : « Titre | recherche ». La recherche peut être le lien d'une chaîne ou d'une playlist.")
        self._rows = Gtk.TextView(wrap_mode=Gtk.WrapMode.NONE, monospace=True)
        self._rows.add_css_class("rows")
        self._rows.get_buffer().set_text(str(settings.get("home_rows")))
        self._rows.set_size_request(-1, 170)
        group.add(self._rows)
        actions = Gtk.Box(spacing=10, margin_top=10)
        actions.append(button("Enregistrer et recharger", "secondary", self._save_rows))
        actions.append(button("Rétablir par défaut", "flat",
                              lambda: self._rows.get_buffer().set_text(DEFAULT_ROWS)))
        group.add(actions)
        page.add(group)

        # Moteur
        group = Adw.PreferencesGroup(
            title="Moteur de téléchargement",
            description="Lumio garde sa propre copie de yt-dlp. YouTube change souvent : un moteur de quelques mois est refusé.")
        self._engine = Adw.ActionRow(use_markup=False, title="yt-dlp")
        update = button("Mettre à jour", "flat", lambda: app.update_engine(manual=True))
        update.set_valign(Gtk.Align.CENTER)
        self._engine.add_suffix(update)
        group.add(self._engine)
        auto = Adw.SwitchRow(title="Mise à jour automatique", subtitle="Une fois par jour, quand aucun téléchargement n'est en cours.")
        auto.set_active(bool(settings.get("auto_update_engine")))
        auto.connect("notify::active", lambda row, _p: settings.set("auto_update_engine", row.get_active()))
        group.add(auto)
        page.add(group)

        # Stockage
        group = Adw.PreferencesGroup(title="Stockage")
        self._library = Adw.ActionRow(use_markup=False, title="Bibliothèque")
        group.add(self._library)
        self._cache = Adw.ActionRow(use_markup=False, title="Cache des images")
        clear_cache = button("Vider", "flat", self._clear_cache)
        clear_cache.set_valign(Gtk.Align.CENTER)
        self._cache.add_suffix(clear_cache)
        group.add(self._cache)
        self._history = Adw.ActionRow(use_markup=False, title="Historique de lecture")
        clear_history = button("Effacer", "flat", self._clear_history)
        clear_history.set_valign(Gtk.Align.CENTER)
        self._history.add_suffix(clear_history)
        group.add(self._history)
        page.add(group)
        self.render()

    def _set_stream_height(self, value: int) -> None:
        self.app.settings.set("stream_height", value)
        self.app._session_height = None

    def _combo(self, title: str, subtitle: str, choices: list[tuple[int, str]], current, changed) -> Adw.ComboRow:
        row = Adw.ComboRow(title=title, subtitle=subtitle)
        row.set_model(Gtk.StringList.new([text for _value, text in choices]))
        values = [value for value, _text in choices]
        row.set_selected(values.index(current) if current in values else 2)
        row.connect("notify::selected", lambda r, _p: changed(values[r.get_selected()]))
        return row

    def render(self) -> None:
        app = self.app
        info = app.engine_info
        if app.engine_working:
            self._engine.set_subtitle(app.engine_message or "Mise à jour…")
        elif info is None or info.path is None:
            self._engine.set_subtitle("Non installé")
        else:
            origin = "copie de Lumio" if info.managed else f"copie du système ({info.path})"
            old = " — ancienne, mettez-la à jour" if info.outdated else ""
            self._engine.set_subtitle(f"Version {info.version or 'inconnue'} · {origin}{old}")
        self._folder.set_subtitle(str(app.settings.download_dir))
        self._library.set_subtitle(f"{len(app.library.items)} titre(s) · {fmt.size(app.library.total_size) or '0 octet'}")
        self._history.set_subtitle(f"{len(app.history.entries)} vidéo(s)")
        run_async(images.disk_size, lambda size: self._cache.set_subtitle(fmt.size(size) or "Vide"))

    def _choose_folder(self) -> None:
        dialog = Gtk.FileDialog(title="Dossier des téléchargements")
        dialog.select_folder(self.app.window, None, self._folder_chosen)

    def _folder_chosen(self, dialog, result) -> None:
        try:
            chosen: Gio.File = dialog.select_folder_finish(result)
        except Exception:  # noqa: BLE001 : fenêtre refermée sans choix
            return
        if chosen.get_path():
            self._set_folder(chosen.get_path())

    def _set_folder(self, path: str) -> None:
        self.app.settings.set("download_dir", path)
        self.render()

    def _save_rows(self) -> None:
        buffer = self._rows.get_buffer()
        text = buffer.get_text(buffer.get_start_iter(), buffer.get_end_iter(), False)
        self.app.settings.set("home_rows", text.strip() + "\n")
        self.app.load_home(force=True)
        self.app.toast("Rangées enregistrées")

    def _clear_cache(self) -> None:
        run_async(images.clear_disk, lambda _r: self.render())

    def _clear_history(self) -> None:
        self.app.history.clear()
        self.render()
