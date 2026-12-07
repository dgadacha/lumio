"""Réglages, bibliothèque, historique de lecture et file de téléchargements.

Aucune dépendance à GTK : l'interface fournit `post`, qui ramène un appel sur son fil principal,
et s'abonne aux changements par `subscribe`.
"""

from __future__ import annotations

import json
import os
import shutil
import threading
import time
import uuid
from pathlib import Path
from typing import Callable

from . import engine, paths
from .models import DownloadOptions, HomeRow, LibraryItem, SubTrack, VideoDetail, VideoSummary

DEFAULT_ROWS = """\
Documentaires à couper le souffle | documentaire nature 4k
Science et espace | documentaire espace univers
Concerts et sessions live | concert live complet
Bandes-annonces | bande annonce officielle vf
Tech et gadgets | test high-tech
En cuisine | recette de chef
Évasion | voyage 4k drone
"""


def _read(path: Path, fallback):
    try:
        return json.loads(path.read_text(encoding="utf-8"))
    except (OSError, ValueError):
        return fallback


def _write(path: Path, value) -> None:
    """Écrit à côté puis remplace : un arrêt brutal ne laisse pas un fichier à moitié écrit."""
    temporary = path.with_suffix(path.suffix + ".tmp")
    temporary.write_text(json.dumps(value, ensure_ascii=False, indent=1), encoding="utf-8")
    os.replace(temporary, path)


class Observable:
    def __init__(self) -> None:
        self._listeners: list[Callable[[], None]] = []

    def subscribe(self, listener: Callable[[], None]) -> None:
        self._listeners.append(listener)

    def changed(self) -> None:
        for listener in list(self._listeners):
            listener()


# ---------------------------------------------------------------- Réglages


class Settings(Observable):
    DEFAULTS = {
        "download_dir": "",
        "default_height": 1080,
        "stream_height": 1080,
        "home_rows": DEFAULT_ROWS,
        "auto_update_engine": True,
        "engine_checked_at": 0.0,
        "recent_searches": [],
        "volume": 100,
    }

    def __init__(self) -> None:
        super().__init__()
        self._path = paths.data_dir() / "settings.json"
        stored = _read(self._path, {})
        self._values = {**self.DEFAULTS, **(stored if isinstance(stored, dict) else {})}

    def get(self, key: str):
        return self._values.get(key, self.DEFAULTS.get(key))

    def set(self, key: str, value) -> None:
        if self._values.get(key) == value:
            return
        self._values[key] = value
        _write(self._path, self._values)
        self.changed()

    @property
    def download_dir(self) -> Path:
        custom = self.get("download_dir")
        return Path(custom) if custom else paths.default_downloads()

    def rows(self) -> list[tuple[str, str]]:
        """Les rangées de l'accueil : « Titre | recherche », une par ligne."""
        rows: list[tuple[str, str]] = []
        recent = self.get("recent_searches")
        if recent:
            rows.append((f"Parce que vous avez cherché « {recent[0]} »", recent[0]))
        for line in str(self.get("home_rows")).split("\n"):
            parts = [part.strip() for part in line.split("|", 1)]
            if not parts[0]:
                continue
            rows.append((parts[0], parts[1] if len(parts) > 1 and parts[1] else parts[0]))
        return rows

    def remember_search(self, query: str) -> None:
        if query.startswith("http://") or query.startswith("https://"):
            return
        recent = [q for q in self.get("recent_searches") if q.casefold() != query.casefold()]
        self.set("recent_searches", [query, *recent][:8])


# ---------------------------------------------------------------- Bibliothèque


class Library(Observable):
    def __init__(self) -> None:
        super().__init__()
        self._path = paths.data_dir() / "library.json"
        raw = _read(self._path, [])
        self.items: list[LibraryItem] = []
        for entry in raw if isinstance(raw, list) else []:
            try:
                self.items.append(LibraryItem.from_json(entry))
            except TypeError:
                continue

    def _save(self) -> None:
        _write(self._path, [item.to_json() for item in self.items])
        self.changed()

    def add(self, item: LibraryItem) -> None:
        self.items.insert(0, item)
        self._save()

    def for_video(self, video_id: str) -> LibraryItem | None:
        return next((i for i in self.items if i.video_id == video_id and i.media_path.exists()), None)

    def update_position(self, item_id: str, position: float, duration: float | None = None) -> None:
        for item in self.items:
            if item.id != item_id:
                continue
            if duration and duration > 0:
                item.duration = duration
            finished = bool(item.duration) and position >= item.duration * 0.95
            item.position = 0 if finished else position
            item.watched = item.watched or finished
            item.last_played_at = time.time()
            self._save()
            return

    def forget(self, item: LibraryItem) -> None:
        """Retire un titre de l'index. Le dossier, lui, est mis à la corbeille par l'interface."""
        self.items = [i for i in self.items if i.id != item.id]
        self._save()

    def restore(self, item: LibraryItem, index: int = 0) -> None:
        self.items.insert(min(index, len(self.items)), item)
        self._save()

    @property
    def total_size(self) -> int:
        return sum(item.size for item in self.items)


# ---------------------------------------------------------------- Historique


class History(Observable):
    """Vidéos regardées en streaming, et où l'on s'est arrêté."""

    LIMIT = 300

    def __init__(self) -> None:
        super().__init__()
        self._path = paths.data_dir() / "history.json"
        raw = _read(self._path, [])
        self.entries: list[dict] = [e for e in raw if isinstance(e, dict) and "video" in e] if isinstance(raw, list) else []

    def entry(self, video_id: str) -> dict | None:
        return next((e for e in self.entries if e["video"].get("id") == video_id), None)

    def position(self, video_id: str) -> float:
        entry = self.entry(video_id)
        return float(entry.get("position", 0)) if entry else 0.0

    def progress(self, video_id: str) -> float | None:
        entry = self.entry(video_id)
        if not entry or not entry.get("duration") or entry.get("position", 0) <= 5:
            return None
        return min(1.0, entry["position"] / entry["duration"])

    def watched(self, video_id: str) -> bool:
        entry = self.entry(video_id)
        return bool(entry and entry.get("watched"))

    def record(self, video: VideoSummary, position: float, duration: float) -> None:
        previous = self.entry(video.id)
        finished = duration > 0 and position >= duration * 0.95
        entry = {
            "video": video.to_json(),
            "position": 0 if finished else position,
            "duration": duration,
            "watched": finished or bool(previous and previous.get("watched")),
            "date": time.time(),
        }
        self.entries = [entry] + [e for e in self.entries if e is not previous]
        del self.entries[self.LIMIT:]
        _write(self._path, self.entries)
        self.changed()

    def recent(self) -> list[tuple[VideoSummary, float]]:
        """Vidéos commencées et pas finies, pour la rangée « Reprendre »."""
        result = []
        for entry in self.entries:
            if entry.get("position", 0) > 5 and not entry.get("watched"):
                try:
                    result.append((VideoSummary.from_json(entry["video"]), entry["position"]))
                except TypeError:
                    continue
        return result

    def clear(self) -> None:
        self.entries = []
        _write(self._path, self.entries)
        self.changed()


# ---------------------------------------------------------------- Cache de l'accueil


class HomeCache:
    MAX_AGE = 6 * 3600

    def __init__(self) -> None:
        self._path = paths.cache_dir() / "home.json"

    def load(self, config: str) -> tuple[list[HomeRow], bool]:
        """Les rangées gardées, et vrai si elles sont encore fraîches pour cette configuration."""
        raw = _read(self._path, None)
        if not isinstance(raw, dict):
            return [], False
        try:
            rows = [HomeRow.from_json(row) for row in raw.get("rows", [])]
        except (KeyError, TypeError):
            return [], False
        fresh = raw.get("config") == config and time.time() - raw.get("date", 0) < self.MAX_AGE
        return rows, fresh

    def save(self, config: str, rows: list[HomeRow]) -> None:
        _write(self._path, {"date": time.time(), "config": config, "rows": [r.to_json() for r in rows]})


# ---------------------------------------------------------------- Téléchargements

STAGES = {
    "Merger": "Assemblage vidéo et audio",
    "ExtractAudio": "Extraction audio",
    "EmbedSubtitle": "Intégration des sous-titres",
    "EmbedThumbnail": "Intégration de la miniature",
    "Metadata": "Écriture des métadonnées",
    "SponsorBlock": "Analyse des segments sponsorisés",
    "ModifyChapters": "Retrait des segments sponsorisés",
    "SubtitlesConvertor": "Conversion des sous-titres",
}

OUTPUT_TEMPLATE = "%(title).100B [%(id)s].%(ext)s"


def download_arguments(folder: Path, options: DownloadOptions, url: str) -> list[str]:
    return [
        "--newline", "--progress", "--no-playlist", "--ignore-errors",
        "--progress-template",
        "download:PROG|%(progress.downloaded_bytes)s|%(progress.total_bytes)s|"
        "%(progress.total_bytes_estimate)s|%(progress.speed)s|%(progress.eta)s",
        "--progress-template", "postprocess:PP|%(progress.postprocessor)s|%(progress.status)s",
        "--print", "after_move:FILE|%(filepath)s", "--no-simulate",
        "--write-thumbnail", "--convert-thumbnails", "jpg",
        "-P", str(folder), "-o", OUTPUT_TEMPLATE,
        *options.arguments(),
        url,
    ]


def _float(text: str) -> float | None:
    try:
        return float(text)
    except ValueError:
        return None


class DownloadJob:
    QUEUED, RUNNING, FINISHING, DONE, FAILED, CANCELLED = (
        "queued", "running", "finishing", "done", "failed", "cancelled")

    def __init__(self, video: VideoSummary, summary_text: str, options: DownloadOptions,
                 expected_bytes: int | None, root: Path) -> None:
        self.id = str(uuid.uuid4())
        self.video = video
        self.summary_text = summary_text
        self.options = options
        self.expected_bytes = expected_bytes
        self.folder = root / f"{video.id}-{uuid.uuid4().hex[:6]}"
        self.state = self.QUEUED
        self.fraction = 0.0
        self.speed: float | None = None
        self.eta: float | None = None
        self.stage = "En attente"
        self.error: str | None = None
        self.process = None
        self.media_path: str | None = None
        self._completed = 0.0
        self._last_downloaded = 0.0
        self._last_total = 0.0

    @property
    def active(self) -> bool:
        return self.state in (self.QUEUED, self.RUNNING, self.FINISHING)

    def handle(self, line: str) -> None:
        if line.startswith("PROG|"):
            parts = [_float(part) for part in line.split("|")]
            if len(parts) < 6 or parts[1] is None:
                return
            downloaded = parts[1]
            total = parts[2] or parts[3] or 0.0
            # Vidéo puis audio sont deux fichiers successifs : le compteur repart de zéro.
            if downloaded < self._last_downloaded or (
                total != self._last_total and self._last_total > 0 and downloaded < self._last_total * 0.5
            ):
                self._completed += self._last_total
            self._last_downloaded, self._last_total = downloaded, total
            whole = max(float(self.expected_bytes or 0), self._completed + total, 1.0)
            self.fraction = min(0.99, (self._completed + downloaded) / whole)
            self.speed, self.eta = parts[4], parts[5]
            self.stage = "Téléchargement"
        elif line.startswith("PP|"):
            parts = line.split("|")
            if len(parts) < 3 or parts[2] != "started":
                return
            name = STAGES.get(parts[1])
            if name:
                self.stage = name
                if parts[1] != "SubtitlesConvertor":
                    self.state = self.FINISHING
                    self.speed = self.eta = None
        elif line.startswith("FILE|"):
            self.media_path = line[5:]


class DownloadManager(Observable):
    MAX_CONCURRENT = 2

    def __init__(self, library: Library, settings: Settings,
                 post: Callable[[Callable[[], None]], None] = lambda call: call()) -> None:
        super().__init__()
        self.jobs: list[DownloadJob] = []
        self.library = library
        self.settings = settings
        self.post = post
        #: Vrai pendant une mise à jour du moteur : aucun téléchargement ne démarre.
        self.engine_busy = False

    @property
    def active_count(self) -> int:
        return sum(1 for job in self.jobs if job.active)

    def job_for(self, video_id: str) -> DownloadJob | None:
        return next((j for j in self.jobs if j.video.id == video_id and j.active), None)

    def enqueue(self, detail: VideoDetail, options: DownloadOptions) -> DownloadJob:
        job = DownloadJob(detail.summary, detail.description, options,
                          detail.estimated_size(options), self.settings.download_dir)
        self.jobs.insert(0, job)
        self.pump()
        return job

    def cancel(self, job: DownloadJob) -> None:
        if not job.active:
            return
        job.state = DownloadJob.CANCELLED
        job.stage = "Annulé"
        # Le dossier est supprimé par _run une fois le processus réellement arrêté.
        if job.process is not None:
            job.process.terminate()
        self.pump()

    def shutdown(self) -> None:
        """À la fermeture de l'app : arrête les téléchargements en cours et retire leurs dossiers
        incomplets. Ce qui est terminé est déjà dans la bibliothèque."""
        for job in [j for j in self.jobs if j.active]:
            job.state = DownloadJob.CANCELLED
            if job.process is not None:
                job.process.terminate()
                try:
                    job.process.wait(3)
                except Exception:  # noqa: BLE001 : on quitte de toute façon
                    job.process.kill()
            shutil.rmtree(job.folder, ignore_errors=True)

    def clear_finished(self) -> None:
        self.jobs = [job for job in self.jobs if job.active]
        self.changed()

    def resume(self) -> None:
        """Relance la file, par exemple après une mise à jour du moteur."""
        self.pump()

    def pump(self) -> None:
        if self.engine_busy:
            for job in self.jobs:
                if job.state == DownloadJob.QUEUED:
                    job.stage = "En attente de la mise à jour du moteur"
            self.changed()
            return
        while True:
            running = sum(1 for j in self.jobs if j.state in (DownloadJob.RUNNING, DownloadJob.FINISHING))
            waiting = [j for j in self.jobs if j.state == DownloadJob.QUEUED]
            if running >= self.MAX_CONCURRENT or not waiting:
                break
            job = waiting[-1]
            job.state = DownloadJob.RUNNING
            job.stage = "Préparation"
            threading.Thread(target=self._run, args=(job,), daemon=True).start()
        self.changed()

    # Tout ce qui suit tourne sur un fil d'arrière-plan ; l'état n'est modifié que par `post`.

    def _on_main(self, call: Callable[[], None]) -> None:
        done = threading.Event()

        def wrapped() -> None:
            try:
                call()
            finally:
                done.set()

        self.post(wrapped)
        done.wait(10)

    def _run(self, job: DownloadJob) -> None:
        def line(text: str) -> None:
            def apply() -> None:
                job.handle(text)
                self.changed()
            self.post(apply)

        def register(process) -> None:
            job.process = process
            if job.state == DownloadJob.CANCELLED:
                process.terminate()

        try:
            job.folder.mkdir(parents=True, exist_ok=True)
            result = engine.run(download_arguments(job.folder, job.options, job.video.url),
                                on_line=line, register=register)
        except (OSError, engine.EngineError) as error:
            self._on_main(lambda: self._fail(job, str(error)))
            return
        # Laisse passer les dernières lignes déjà postées sur le fil principal.
        self._on_main(lambda: None)
        if job.state == DownloadJob.CANCELLED:
            shutil.rmtree(job.folder, ignore_errors=True)
            return
        if not job.media_path or not os.path.exists(job.media_path):
            self._on_main(lambda: self._fail(job, engine.last_error(result.err)))
            return
        self._retry_missing_subtitles(job)
        if job.state == DownloadJob.CANCELLED:
            shutil.rmtree(job.folder, ignore_errors=True)
            return
        item = make_item(job)
        missing = len(missing_subtitles(job))

        def finish() -> None:
            self.library.add(item)
            job.fraction = 1.0
            job.state = DownloadJob.DONE
            job.stage = f"Terminé — {missing} sous-titre(s) refusé(s) par YouTube" if missing else "Terminé"
            self.pump()

        self._on_main(finish)

    def _fail(self, job: DownloadJob, message: str) -> None:
        if job.state != DownloadJob.CANCELLED:
            job.state = DownloadJob.FAILED
            job.error = message
            job.stage = "Échec"
        shutil.rmtree(job.folder, ignore_errors=True)
        self.pump()

    def _retry_missing_subtitles(self, job: DownloadJob) -> None:
        """YouTube limite le débit des sous-titres (HTTP 429) de façon intermittente :
        on retente les pistes manquantes, seules, après une pause."""
        for delay in (6.0, 20.0):
            missing = missing_subtitles(job)
            if not missing or job.state == DownloadJob.CANCELLED:
                return

            def announce(count=len(missing)) -> None:
                job.state = DownloadJob.FINISHING
                job.stage = f"Nouvel essai pour {count} sous-titre(s)…"
                self.changed()

            self._on_main(announce)
            time.sleep(delay)
            try:
                engine.run(subtitle_retry_arguments(job.folder, missing, job.video.url),
                           register=lambda process: setattr(job, "process", process))
            except (OSError, engine.EngineError):
                return


def subtitle_retry_arguments(folder: Path, missing: list[SubTrack], url: str) -> list[str]:
    args = ["--skip-download", "--no-playlist", "--ignore-errors"]
    if any(not s.auto for s in missing):
        args.append("--write-subs")
    if any(s.auto for s in missing):
        args.append("--write-auto-subs")
    return args + [
        "--sub-langs", ",".join(sorted(s.code for s in missing)),
        "--sub-format", "vtt/best", "--convert-subs", "vtt", "--sleep-subtitles", "3",
        "-P", str(folder), "-o", OUTPUT_TEMPLATE, url,
    ]


def subtitle_files(folder: Path) -> list[dict]:
    """Les .vtt du dossier : « Titre [id].fr.vtt » donne le code « fr »."""
    try:
        names = sorted(name for name in os.listdir(folder) if name.endswith(".vtt"))
    except OSError:
        return []
    return [{"code": name[:-4].rsplit(".", 1)[-1] or "?", "file": name} for name in names]


def missing_subtitles(job: DownloadJob) -> list[SubTrack]:
    present = {entry["code"] for entry in subtitle_files(job.folder)}
    return [s for s in job.options.subtitles if s.code not in present]


def make_item(job: DownloadJob) -> LibraryItem:
    media = Path(job.media_path)
    try:
        files = sorted(os.listdir(job.folder))
        size = media.stat().st_size
    except OSError:
        files, size = [], 0
    return LibraryItem(
        video_id=job.video.id,
        title=job.video.title,
        channel=job.video.channel,
        duration=job.video.duration,
        summary_text=job.summary_text[:600],
        folder=str(job.folder),
        media_file=media.name,
        thumb_file=next((name for name in files if name.endswith(".jpg")), None),
        subtitles=subtitle_files(job.folder),
        kind=job.options.kind,
        quality=job.options.quality_label,
        size=size,
    )
