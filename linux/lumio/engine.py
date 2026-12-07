"""Enveloppe autour de yt-dlp : recherche, métadonnées, mise à jour du moteur.

Suit `Sources/Lumio/Engine.swift` de la version macOS. Aucune dépendance à GTK ici.
"""

from __future__ import annotations

import datetime
import json
import os
import shutil
import subprocess
import threading
from dataclasses import dataclass
from pathlib import Path
from typing import Callable

from . import fmt, paths
from .models import Chapter, SubTrack, VideoDetail, VideoSummary, YTFormat


class EngineError(Exception):
    pass


class EngineMissing(EngineError):
    def __init__(self) -> None:
        super().__init__("Moteur de téléchargement introuvable. Installez-le depuis Réglages.")


@dataclass
class EngineInfo:
    path: str | None = None
    version: str | None = None
    managed: bool = False

    @property
    def outdated(self) -> bool:
        """Vrai si la version a plus de 60 jours : YouTube change souvent, un moteur ancien échoue."""
        try:
            year, month, day = (int(part) for part in (self.version or "").split(".")[:3])
            released = datetime.date(year, month, day)
        except ValueError:
            return False
        return (datetime.date.today() - released).days > 60


@dataclass
class ProcResult:
    status: int
    out: bytes
    err: str


def managed_binary() -> Path:
    return paths.engine_dir() / "bin" / "yt-dlp"


def binary() -> Path | None:
    """La copie privée d'abord ; à défaut, un yt-dlp du système (souvent trop ancien)."""
    managed = managed_binary()
    if os.access(managed, os.X_OK):
        return managed
    found = shutil.which("yt-dlp", path=_search_path())
    return Path(found) if found else None


def _search_path() -> str:
    home = str(Path.home())
    # Le dossier du moteur vient en tête : il contient aussi deno, le moteur JavaScript
    # dont yt-dlp a besoin pour YouTube.
    return ":".join([
        str(paths.engine_dir() / "bin"), f"{home}/.deno/bin", f"{home}/.local/bin",
        "/usr/local/bin", "/usr/bin", "/bin", "/usr/sbin", "/sbin",
    ])


def environment() -> dict[str, str]:
    env = dict(os.environ)
    env["PATH"] = _search_path()
    env["PYTHONUNBUFFERED"] = "1"
    env["LC_ALL"] = "C.UTF-8"
    # L'app peut être lancée par un Python qui a ses propres réglages : le moteur a les siens.
    for name in ("PYTHONPATH", "PYTHONHOME", "VIRTUAL_ENV"):
        env.pop(name, None)
    return env


def run_process(
    command: list[str],
    on_line: Callable[[str], None] | None = None,
    register: Callable[[subprocess.Popen], None] | None = None,
) -> ProcResult:
    """Lance un exécutable et lit stdout et stderr sans risque d'interblocage.

    `on_line` reçoit chaque ligne (stdout et stderr), depuis un fil d'arrière-plan.
    """
    process = subprocess.Popen(
        command, stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.PIPE,
        env=environment(),
    )
    if register:
        register(process)
    chunks: dict[str, list[bytes]] = {"out": [], "err": []}

    def pump(stream, key: str) -> None:
        for raw in iter(stream.readline, b""):
            chunks[key].append(raw)
            if on_line:
                on_line(raw.decode("utf-8", "replace").rstrip("\r\n"))
        stream.close()

    threads = [
        threading.Thread(target=pump, args=(process.stdout, "out"), daemon=True),
        threading.Thread(target=pump, args=(process.stderr, "err"), daemon=True),
    ]
    for thread in threads:
        thread.start()
    status = process.wait()
    for thread in threads:
        thread.join()
    return ProcResult(status, b"".join(chunks["out"]), b"".join(chunks["err"]).decode("utf-8", "replace"))


def run(arguments: list[str], on_line=None, register=None) -> ProcResult:
    path = binary()
    if path is None:
        raise EngineMissing()
    return run_process([str(path), *arguments], on_line=on_line, register=register)


def info() -> EngineInfo:
    path = binary()
    if path is None:
        return EngineInfo()
    try:
        version = run_process([str(path), "--version"]).out.decode("utf-8", "replace").strip()
    except OSError:
        version = ""
    return EngineInfo(str(path), version or None, path == managed_binary())


def last_error(stderr: str) -> str:
    lines = [line for line in stderr.split("\n") if line.strip()]
    errors = [line for line in lines if line.startswith("ERROR:")]
    error = errors[-1] if errors else (lines[-1] if lines else "Erreur inconnue")
    return error.replace("ERROR: ", "")


def _number(value) -> float | None:
    return float(value) if isinstance(value, (int, float)) and not isinstance(value, bool) else None


def _int(value) -> int | None:
    number = _number(value)
    return int(number) if number is not None else None


# ---------------------------------------------------------------- Recherche


def search_arguments(query: str, limit: int) -> list[str]:
    is_url = query.startswith("http://") or query.startswith("https://")
    target = query if is_url else f"ytsearch{limit}:{query}"
    return ["--flat-playlist", "-J", "--playlist-end", str(limit), "--no-warnings", target]


def search(query: str, limit: int, register=None) -> list[VideoSummary]:
    """Recherche par mots-clés, ou liste le contenu d'un lien (vidéo, playlist, chaîne)."""
    result = run(search_arguments(query, limit), register=register)
    return parse_list(result)


def parse_list(result: ProcResult) -> list[VideoSummary]:
    try:
        root = json.loads(result.out)
    except ValueError:
        raise EngineError(last_error(result.err)) from None
    if not isinstance(root, dict):
        raise EngineError(last_error(result.err))
    entries = root.get("entries")
    if not isinstance(entries, list):
        entries = [root]
    # La liste d'une chaîne ne répète pas son nom sur chaque vidéo : on le reprend de l'en-tête.
    list_channel, list_channel_id = root.get("channel"), root.get("channel_id")
    seen: set[str] = set()
    videos: list[VideoSummary] = []
    for entry in entries:
        video = summary_from(entry) if isinstance(entry, dict) else None
        if video is None or video.id in seen:
            continue
        seen.add(video.id)
        video.channel = video.channel or list_channel
        video.channel_id = video.channel_id or list_channel_id
        videos.append(video)
    return videos


def summary_from(entry: dict) -> VideoSummary | None:
    video_id, title = entry.get("id"), entry.get("title")
    if not isinstance(video_id, str) or len(video_id) != 11 or not isinstance(title, str):
        return None
    if "/shorts/" in (entry.get("url") or ""):
        return None
    duration = _number(entry.get("duration"))
    if not duration or duration <= 0:
        return None
    thumbs = [t for t in entry.get("thumbnails") or [] if isinstance(t, dict)]
    best = max(thumbs, key=lambda t: _number(t.get("width")) or 0, default=None)
    return VideoSummary(
        id=video_id,
        title=title,
        channel=entry.get("channel") or entry.get("uploader"),
        duration=duration,
        view_count=_int(entry.get("view_count")),
        thumbnail=(best or {}).get("url") or entry.get("thumbnail"),
        channel_id=entry.get("channel_id"),
        published_at=_number(entry.get("timestamp")),
    )


# ---------------------------------------------------------------- Détail


def detail(video: VideoSummary, register=None) -> VideoDetail:
    result = run(["-J", "--no-playlist", "--no-warnings", video.url], register=register)
    try:
        root = json.loads(result.out)
    except ValueError:
        raise EngineError(last_error(result.err)) from None
    if not isinstance(root, dict):
        raise EngineError(last_error(result.err))
    return parse_detail(root, video)


def parse_detail(root: dict, video: VideoSummary) -> VideoDetail:
    raw_formats = [f for f in root.get("formats") or [] if isinstance(f, dict)]
    formats = [
        YTFormat(
            id=f["format_id"],
            ext=f.get("ext") or "",
            vcodec=f.get("vcodec") or "none",
            acodec=f.get("acodec") or "none",
            height=_int(f.get("height")),
            fps=_number(f.get("fps")),
            tbr=_number(f.get("tbr")),
            size=_int(f.get("filesize")) or _int(f.get("filesize_approx")),
            language=f.get("language"),
            note=f.get("format_note") or "",
            proto=f.get("protocol") or "",
            url=f.get("url"),
        )
        for f in raw_formats if isinstance(f.get("format_id"), str)
    ]
    summary = VideoSummary(
        id=video.id,
        title=root.get("title") or video.title,
        channel=root.get("channel") or video.channel,
        duration=_number(root.get("duration")) or video.duration,
        view_count=_int(root.get("view_count")) or video.view_count,
        thumbnail=video.thumbnail or root.get("thumbnail"),
        channel_id=root.get("channel_id") or video.channel_id,
        published_at=video.published_at,
    )
    manifest = next(
        (f["manifest_url"] for f in raw_formats
         if (f.get("protocol") or "").startswith("m3u8") and isinstance(f.get("manifest_url"), str)),
        None,
    )
    agent = next(
        (f["http_headers"]["User-Agent"] for f in raw_formats
         if isinstance(f.get("http_headers"), dict) and f["http_headers"].get("User-Agent")),
        None,
    )
    chapters = [
        Chapter(start, c["title"])
        for c in root.get("chapters") or []
        if isinstance(c, dict) and isinstance(c.get("title"), str)
        and (start := _number(c.get("start_time"))) is not None
    ]
    return VideoDetail(
        summary=summary,
        description=root.get("description") or "",
        upload_date=root.get("upload_date"),
        like_count=_int(root.get("like_count")),
        formats=formats,
        subtitles=_tracks(root.get("subtitles"), auto=False),
        auto_subtitles=_tracks(root.get("automatic_captions"), auto=True),
        chapters=chapters,
        stream_url=manifest,
        user_agent=agent,
    )


def _tracks(raw, auto: bool) -> list[SubTrack]:
    if not isinstance(raw, dict):
        return []
    tracks = []
    for code, entries in raw.items():
        if code == "live_chat" or not isinstance(entries, list):
            continue
        entries = [e for e in entries if isinstance(e, dict)]
        name = (entries[0].get("name") if entries else None) or fmt.language(code)
        vtt = next((e.get("url") for e in entries if e.get("ext") == "vtt"), None)
        tracks.append(SubTrack(code, name, auto, vtt))
    return sorted(tracks, key=lambda t: t.name.casefold())


# ---------------------------------------------------------------- Mise à jour du moteur


def install_or_update(log: Callable[[str], None]) -> None:
    """Installe ou met à jour une copie privée de yt-dlp dans le dossier de données de l'app.

    Environnement Python isolé : rien n'est modifié ailleurs sur le système. On y installe aussi
    deno, le moteur JavaScript dont yt-dlp a besoin pour YouTube, absent des dépôts d'Ubuntu
    et de Debian.
    """
    python = shutil.which("python3", path="/usr/bin:/usr/local/bin:/bin")
    if not python:
        raise EngineError("Python 3 est introuvable (requis pour installer le moteur).")
    venv = paths.engine_dir()
    venv_python = venv / "bin" / "python3"
    if not os.access(venv_python, os.X_OK):
        log("Création de l'environnement…")
        venv.parent.mkdir(parents=True, exist_ok=True)
        created = run_process([python, "-m", "venv", str(venv)])
        if created.status != 0:
            message = (created.err or created.out.decode("utf-8", "replace")).strip()
            if "ensurepip" in message or "python3-venv" in message:
                message = "Le paquet python3-venv manque : sudo apt install python3-venv"
            raise EngineError(message.split("\n")[-1] if message else "Échec de la création de l'environnement")
    log("Téléchargement de la dernière version…")
    installed = run_process(
        [str(venv_python), "-m", "pip", "install", "--upgrade", "--disable-pip-version-check",
         "yt-dlp[default]", "deno"],
        on_line=lambda line: log(line[:90]) if line else None,
    )
    if installed.status != 0:
        lines = [line for line in installed.err.split("\n") if line.strip()]
        raise EngineError(lines[-1] if lines else "Échec de l'installation")
