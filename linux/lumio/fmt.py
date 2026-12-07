"""Mise en forme des durées, des vues, des tailles et des langues, en français."""

from __future__ import annotations

import math

_LANGUAGES = {
    "fr": "Français", "en": "Anglais", "es": "Espagnol", "de": "Allemand", "it": "Italien",
    "pt": "Portugais", "nl": "Néerlandais", "ja": "Japonais", "ko": "Coréen", "zh": "Chinois",
    "ar": "Arabe", "ru": "Russe", "pl": "Polonais", "tr": "Turc", "hi": "Hindi", "sv": "Suédois",
    "da": "Danois", "no": "Norvégien", "fi": "Finnois", "el": "Grec", "he": "Hébreu",
    "id": "Indonésien", "vi": "Vietnamien", "th": "Thaï", "uk": "Ukrainien", "cs": "Tchèque",
    "ro": "Roumain", "hu": "Hongrois", "ca": "Catalan",
}


def _valid(seconds) -> bool:
    return isinstance(seconds, (int, float)) and math.isfinite(seconds) and seconds > 0


def duration(seconds) -> str:
    if not _valid(seconds):
        return ""
    s = int(round(seconds))
    h, m, sec = s // 3600, (s % 3600) // 60, s % 60
    return f"{h}:{m:02d}:{sec:02d}" if h else f"{m}:{sec:02d}"


def clock(seconds) -> str:
    """Comme `duration`, mais « 0:00 » pour zéro : la position dans le lecteur."""
    if not isinstance(seconds, (int, float)) or not math.isfinite(seconds) or seconds < 0:
        seconds = 0
    return duration(seconds) or "0:00"


def long_duration(seconds) -> str:
    if not _valid(seconds):
        return ""
    s = int(round(seconds))
    h, m = s // 3600, (s % 3600) // 60
    if h:
        return f"{h} h {m} min" if m else f"{h} h"
    return f"{m} min" if m else f"{s} s"


def views(count) -> str:
    if count is None:
        return ""
    n = float(count)
    if n >= 1_000_000_000:
        text = f"{n / 1_000_000_000:.1f} Md"
    elif n >= 1_000_000:
        text = f"{n / 1_000_000:.1f} M"
    elif n >= 1_000:
        text = f"{n / 1_000:.0f} k"
    else:
        text = str(int(count))
    return text.replace(".0", "").replace(".", ",") + " vues"


def size(count) -> str:
    if not count or count <= 0:
        return ""
    value = float(count)
    for unit in ("octets", "ko", "Mo", "Go", "To"):
        if value < 1000 or unit == "To":
            if unit == "octets":
                return f"{int(value)} octets"
            text = f"{value:.1f}" if value < 100 else f"{value:.0f}"
            return text.replace(".0", "").replace(".", ",") + f" {unit}"
        value /= 1000
    return ""


def speed(bytes_per_second) -> str:
    text = size(bytes_per_second)
    return f"{text}/s" if text else ""


def language(code: str) -> str:
    clean = code.replace("-orig", "")
    base = clean.split("-")[0].lower()
    name = _LANGUAGES.get(base)
    if not name:
        return clean
    return name if base == clean.lower() else f"{name} ({clean})"


def year(upload_date) -> str:
    """« 20261026 » donne « 2026 »."""
    return upload_date[:4] if upload_date and len(upload_date) >= 4 else ""
