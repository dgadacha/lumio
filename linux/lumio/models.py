"""Modèles, et traduction des options de téléchargement en arguments yt-dlp.

Ce fichier suit `Sources/Lumio/Models.swift` de la version macOS : les arguments produits par
`DownloadOptions.arguments()` doivent rester les mêmes des deux côtés.
"""

from __future__ import annotations

import time
import uuid
from dataclasses import asdict, dataclass, field, fields
from pathlib import Path

from . import fmt


def _known(cls, raw: dict) -> dict:
    """Ne garde que les clés que le modèle connaît : un fichier plus récent reste lisible."""
    names = {f.name for f in fields(cls)}
    return {key: value for key, value in raw.items() if key in names}


# ---------------------------------------------------------------- Catalogue


@dataclass
class VideoSummary:
    id: str
    title: str
    channel: str | None = None
    duration: float | None = None
    view_count: int | None = None
    thumbnail: str | None = None
    channel_id: str | None = None
    published_at: float | None = None

    @property
    def url(self) -> str:
        return f"https://www.youtube.com/watch?v={self.id}"

    @property
    def card_images(self) -> list[str]:
        return [u for u in (self.thumbnail, f"https://i.ytimg.com/vi/{self.id}/mqdefault.jpg") if u]

    @property
    def hero_images(self) -> list[str]:
        return [
            u for u in (
                f"https://i.ytimg.com/vi/{self.id}/maxresdefault.jpg",
                self.thumbnail,
                f"https://i.ytimg.com/vi/{self.id}/hqdefault.jpg",
            ) if u
        ]

    @property
    def subtitle_line(self) -> str:
        return " · ".join(part for part in (self.channel, fmt.views(self.view_count)) if part)

    def to_json(self) -> dict:
        return asdict(self)

    @classmethod
    def from_json(cls, raw: dict) -> "VideoSummary":
        return cls(**_known(cls, raw))


@dataclass
class HomeRow:
    title: str
    query: str
    items: list[VideoSummary] = field(default_factory=list)

    def to_json(self) -> dict:
        return {"title": self.title, "query": self.query, "items": [v.to_json() for v in self.items]}

    @classmethod
    def from_json(cls, raw: dict) -> "HomeRow":
        return cls(raw["title"], raw["query"], [VideoSummary.from_json(v) for v in raw.get("items", [])])


@dataclass(frozen=True)
class VCodec:
    key: str
    label: str
    container: str
    selector: str

    @staticmethod
    def from_raw(raw: str) -> "VCodec | None":
        if raw.startswith("avc"):
            return H264
        if raw.startswith("av01"):
            return AV1
        if raw.startswith("vp9") or raw.startswith("vp09"):
            return VP9
        return None


H264 = VCodec("h264", "H.264", "mp4", "[vcodec^=avc]")
AV1 = VCodec("av1", "AV1", "mp4", "[vcodec^=av01]")
VP9 = VCodec("vp9", "VP9", "mkv", "[vcodec^=vp]")
CODECS = (H264, AV1, VP9)


@dataclass(frozen=True)
class YTFormat:
    id: str
    ext: str
    vcodec: str
    acodec: str
    height: int | None
    fps: float | None
    tbr: float | None
    size: int | None
    language: str | None
    note: str
    proto: str
    url: str | None = None

    @property
    def is_video(self) -> bool:
        return self.vcodec != "none" and not self.proto.startswith("mhtml")

    @property
    def is_audio_only(self) -> bool:
        return self.vcodec == "none" and self.acodec != "none"

    @property
    def codec(self) -> VCodec | None:
        return VCodec.from_raw(self.vcodec)


@dataclass(frozen=True)
class SubTrack:
    code: str
    name: str
    auto: bool
    url: str | None = None

    @property
    def id(self) -> str:
        return ("a:" if self.auto else "m:") + self.code


@dataclass(frozen=True)
class Chapter:
    start: float
    title: str


@dataclass(frozen=True)
class StreamSource:
    """Ce que le lecteur ouvre pour lire sans télécharger."""

    video: str
    audio: str | None
    height: int | None
    label: str


@dataclass
class VideoDetail:
    summary: VideoSummary
    description: str = ""
    upload_date: str | None = None
    like_count: int | None = None
    formats: list[YTFormat] = field(default_factory=list)
    subtitles: list[SubTrack] = field(default_factory=list)
    auto_subtitles: list[SubTrack] = field(default_factory=list)
    chapters: list[Chapter] = field(default_factory=list)
    stream_url: str | None = None
    user_agent: str | None = None
    fetched_at: float = field(default_factory=time.time)

    @property
    def video_formats(self) -> list[YTFormat]:
        """Flux vidéo directs (HTTP), ceux que yt-dlp privilégie."""
        return [
            f for f in self.formats
            if f.is_video and f.proto.startswith("http") and f.codec is not None and (f.height or 0) >= 144
        ]

    @property
    def audio_formats(self) -> list[YTFormat]:
        return [f for f in self.formats if f.is_audio_only and f.proto.startswith("http")]

    @property
    def heights(self) -> list[int]:
        return sorted({f.height for f in self.video_formats if f.height}, reverse=True)

    def codecs(self, height: int) -> set[VCodec]:
        return {f.codec for f in self.video_formats if f.height == height and f.codec}

    def height_label(self, height: int) -> str:
        fps = max((f.fps or 0 for f in self.video_formats if f.height == height), default=0)
        return f"{height}p" + (str(int(round(fps))) if fps > 30 else "")

    @staticmethod
    def height_tag(height: int) -> str | None:
        if height >= 4320:
            return "8K"
        if height >= 2160:
            return "4K"
        if height >= 1440:
            return "QHD"
        if height >= 1080:
            return "HD"
        return None

    @property
    def audio_languages(self) -> list[str]:
        """Langues audio distinctes (pistes doublées)."""
        ordered: list[str] = []
        for f in self.audio_formats:
            if f.language and f.language not in ordered:
                ordered.append(f.language)
        return ordered if len(ordered) > 1 else []

    def estimated_size(self, options: "DownloadOptions") -> int | None:
        audios = [f for f in self.audio_formats
                  if options.audio_language is None or f.language == options.audio_language]
        wants_opus = options.codec == VP9 if options.kind == "video" else options.audio_format == "opus"
        preferred = [f for f in audios if (f.acodec == "opus" if wants_opus else f.acodec.startswith("mp4a"))]
        audio = max(preferred or audios, key=lambda f: f.tbr or 0, default=None)
        if options.kind != "video":
            return audio.size if audio else None
        candidates = [f for f in self.video_formats if f.height == options.height and f.codec == options.codec]
        video = max(candidates, key=lambda f: f.tbr or 0, default=None)
        if video is None or not video.size:
            return None
        return video.size + ((audio.size or 0) if audio else 0)

    def stream_source(self, max_height: int = 1080) -> StreamSource | None:
        """Flux à lire en streaming : la meilleure vidéo sous le plafond, et sa piste audio.

        mpv décode H.264, VP9 et AV1 : contrairement au Mac, rien n'oblige à s'arrêter à 1080p.
        À défaut de flux directs, on retombe sur le manifeste adaptatif (HLS).
        """
        # Vidéo seule : la piste audio vient à part, dans sa meilleure qualité.
        videos = [f for f in self.video_formats
                  if f.url and f.acodec == "none" and (f.height or 0) <= max_height]
        audios = [f for f in self.audio_formats if f.url and not f.id.endswith("-drc")
                  and (f.acodec.startswith("mp4a") or f.acodec == "opus")]
        if videos and audios:
            top = max(f.height or 0 for f in videos)
            # À définition égale : H.264 d'abord (décodé partout par le matériel), puis VP9, puis AV1.
            order = {"h264": 0, "vp9": 1, "av1": 2}
            best = min((f for f in videos if f.height == top),
                       key=lambda f: (order[f.codec.key], -(f.fps or 0), -(f.tbr or 0)))
            original = [f for f in audios if f.note and "original" in f.note.lower()] or audios
            audio = max(original, key=lambda f: f.tbr or 0)
            return StreamSource(best.url, audio.url, best.height, f"{self.height_label(top)} {best.codec.label}")
        if self.stream_url:
            return StreamSource(self.stream_url, None, None, "Automatique")
        return None


# ---------------------------------------------------------------- Options de téléchargement

AUDIO_FORMATS = {
    "m4a": ("M4A", "AAC, sans réencodage"),
    "mp3": ("MP3", "universel"),
    "opus": ("Opus", "le plus léger"),
    "flac": ("FLAC", "sans perte"),
}


@dataclass
class DownloadOptions:
    kind: str = "video"  # « video » ou « audio »
    height: int = 1080
    codec: VCodec = H264
    audio_format: str = "m4a"
    audio_language: str | None = None
    subtitles: frozenset[SubTrack] = frozenset()
    embed_subtitles: bool = True
    embed_metadata: bool = True
    embed_chapters: bool = True
    remove_sponsors: bool = False

    @property
    def quality_label(self) -> str:
        if self.kind == "audio":
            return f"Audio {AUDIO_FORMATS[self.audio_format][0]}"
        return f"{self.height}p {self.codec.label}"

    def arguments(self) -> list[str]:
        """Arguments yt-dlp correspondant à ces choix."""
        args: list[str] = []
        language = f"[language^={self.audio_language}]" if self.audio_language else ""
        if self.kind == "video":
            h = f"[height<={self.height}]"
            audio_codec = "[acodec=opus]" if self.codec == VP9 else "[acodec^=mp4a]"
            selector = "/".join([
                f"bv*{h}{self.codec.selector}+ba{audio_codec}{language}",
                f"bv*{h}{self.codec.selector}+ba{language}",
                f"bv*{h}{self.codec.selector}+ba",
                f"bv*{h}+ba",
                f"b{h}",
                "b",
            ])
            args += ["-f", selector, "--merge-output-format", self.codec.container]
        else:
            prefer = f"ba[ext=m4a]{language}/" if self.audio_format == "m4a" else ""
            args += ["-f", f"{prefer}ba{language}/ba/b", "-x",
                     "--audio-format", self.audio_format, "--audio-quality", "0"]
        if self.subtitles:
            embed = self.embed_subtitles and self.kind == "video"
            # --write-subs est aussi requis à l'intégration : sans lui, yt-dlp efface les .vtt
            # une fois intégrés, alors que le lecteur de l'app lit ces fichiers.
            if embed or any(not s.auto for s in self.subtitles):
                args.append("--write-subs")
            if any(s.auto for s in self.subtitles):
                args.append("--write-auto-subs")
            codes = ",".join(sorted({s.code for s in self.subtitles}))
            args += ["--sub-langs", codes, "--sub-format", "vtt/best", "--convert-subs", "vtt",
                     "--sleep-subtitles", "1"]
            if embed:
                args.append("--embed-subs")
        if self.embed_metadata:
            args += ["--embed-metadata", "--embed-thumbnail"]
        if self.embed_chapters:
            args.append("--embed-chapters")
        if self.remove_sponsors:
            args += ["--sponsorblock-remove", "sponsor,selfpromo"]
        return args


# ---------------------------------------------------------------- Bibliothèque


@dataclass
class LibraryItem:
    video_id: str
    title: str
    folder: str
    media_file: str
    kind: str = "video"
    quality: str = ""
    channel: str | None = None
    duration: float | None = None
    summary_text: str | None = None
    thumb_file: str | None = None
    subtitles: list[dict] = field(default_factory=list)  # {"code": …, "file": …}
    size: int = 0
    added_at: float = field(default_factory=time.time)
    position: float = 0
    last_played_at: float | None = None
    watched: bool = False
    id: str = field(default_factory=lambda: str(uuid.uuid4()))

    @property
    def media_path(self) -> Path:
        return Path(self.folder) / self.media_file

    @property
    def images(self) -> list[str]:
        urls = [str(Path(self.folder) / self.thumb_file)] if self.thumb_file else []
        return urls + [f"https://i.ytimg.com/vi/{self.video_id}/mqdefault.jpg"]

    @property
    def progress(self) -> float | None:
        if not self.duration or self.duration <= 0 or self.position <= 5:
            return None
        return min(1.0, self.position / self.duration)

    def to_json(self) -> dict:
        return asdict(self)

    @classmethod
    def from_json(cls, raw: dict) -> "LibraryItem":
        return cls(**_known(cls, raw))
