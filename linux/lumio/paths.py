"""Emplacements des données, selon la convention XDG."""

from __future__ import annotations

import os
from pathlib import Path


def _xdg(variable: str, fallback: str) -> Path:
    value = os.environ.get(variable, "")
    return Path(value) if value.startswith("/") else Path.home() / fallback


def data_dir() -> Path:
    """Index de la bibliothèque, historique, réglages. `LUMIO_DATA_DIR` sert aux essais."""
    custom = os.environ.get("LUMIO_DATA_DIR", "")
    path = Path(custom) if custom else _xdg("XDG_DATA_HOME", ".local/share") / "lumio"
    path.mkdir(parents=True, exist_ok=True)
    return path


def cache_dir() -> Path:
    custom = os.environ.get("LUMIO_DATA_DIR", "")
    path = Path(custom) / "cache" if custom else _xdg("XDG_CACHE_HOME", ".cache") / "lumio"
    path.mkdir(parents=True, exist_ok=True)
    return path


def engine_dir() -> Path:
    """Copie privée de yt-dlp. Elle reste celle de l'utilisateur, même avec `LUMIO_DATA_DIR`."""
    custom = os.environ.get("LUMIO_ENGINE_DIR", "")
    return Path(custom) if custom else _xdg("XDG_DATA_HOME", ".local/share") / "lumio" / "engine"


def default_downloads() -> Path:
    """`~/Vidéos/Lumio` (ou l'équivalent déclaré dans user-dirs.dirs)."""
    videos = None
    config = _xdg("XDG_CONFIG_HOME", ".config") / "user-dirs.dirs"
    try:
        for line in config.read_text(encoding="utf-8").splitlines():
            if line.startswith("XDG_VIDEOS_DIR="):
                raw = line.split("=", 1)[1].strip().strip('"')
                raw = raw.replace("$HOME", str(Path.home()))
                if raw.startswith("/") and Path(raw) != Path.home():
                    videos = Path(raw)
    except OSError:
        pass
    return (videos or Path.home() / "Videos") / "Lumio"
