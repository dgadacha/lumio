"""Outils de l'interface : travail en arrière-plan, images, feuille de style."""

from __future__ import annotations

import hashlib
import threading
import urllib.request
from collections import OrderedDict
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

import gi

gi.require_version("Gtk", "4.0")
gi.require_version("Gdk", "4.0")
from gi.repository import Gdk, GLib, Gtk  # noqa: E402

from .. import paths  # noqa: E402

_work = ThreadPoolExecutor(max_workers=4, thread_name_prefix="lumio-travail")
_images = ThreadPoolExecutor(max_workers=10, thread_name_prefix="lumio-images")
# Les grandes images (bannière, fiche) ne font pas la queue derrière cent vignettes.
_large = ThreadPoolExecutor(max_workers=2, thread_name_prefix="lumio-grandes-images")


def on_main(call, *args) -> None:
    """Ramène un appel sur le fil de l'interface."""
    def run() -> bool:
        call(*args)
        return False
    GLib.idle_add(run)


def run_async(work, done=None, failed=None) -> None:
    """Lance `work` en arrière-plan, puis `done(résultat)` ou `failed(erreur)` sur le fil principal."""
    def task() -> None:
        try:
            result = work()
        except Exception as error:  # noqa: BLE001 : l'erreur est remise à l'interface
            if failed:
                on_main(failed, error)
            else:
                on_main(_report, error)
            return
        if done:
            on_main(done, result)
    _work.submit(task)


def _report(error: Exception) -> None:
    print(f"lumio : {type(error).__name__} : {error}", flush=True)


def load_css() -> None:
    provider = Gtk.CssProvider()
    provider.load_from_path(str(Path(__file__).with_name("style.css")))
    Gtk.StyleContext.add_provider_for_display(
        Gdk.Display.get_default(), provider, Gtk.STYLE_PROVIDER_PRIORITY_APPLICATION + 1)


# ---------------------------------------------------------------- Images


class ImageStore:
    """Charge les vignettes hors du fil principal, avec un cache en mémoire et sur le disque."""

    LIMIT = 300
    AGENT = "Mozilla/5.0 (X11; Linux x86_64) Lumio"

    def __init__(self) -> None:
        self._memory: OrderedDict[str, Gdk.Texture] = OrderedDict()
        self._lock = threading.Lock()
        self._dir = paths.cache_dir() / "images"
        self._dir.mkdir(parents=True, exist_ok=True)

    def cached(self, urls: list[str]) -> Gdk.Texture | None:
        with self._lock:
            for url in urls:
                if url in self._memory:
                    self._memory.move_to_end(url)
                    return self._memory[url]
        return None

    def load(self, urls: list[str], done, large: bool = False) -> None:
        """Essaie chaque adresse dans l'ordre et remet la première image valide à `done`."""
        hit = self.cached(urls)
        if hit is not None:
            done(hit)
            return
        (_large if large else _images).submit(lambda: on_main(done, self._fetch(urls)))

    def _fetch(self, urls: list[str]) -> Gdk.Texture | None:
        for url in urls:
            try:
                if url.startswith("/"):
                    texture = Gdk.Texture.new_from_filename(url)
                else:
                    texture = self._remote(url)
            except (GLib.Error, OSError, ValueError):
                continue
            # YouTube renvoie une image grise de 120 px quand la vignette demandée n'existe pas.
            if texture is None or (not url.startswith("/") and texture.get_width() <= 160):
                continue
            with self._lock:
                self._memory[url] = texture
                while len(self._memory) > self.LIMIT:
                    self._memory.popitem(last=False)
            return texture
        return None

    def _remote(self, url: str) -> Gdk.Texture | None:
        if not url.startswith("https://") and not url.startswith("http://"):
            return None
        cached = self._dir / hashlib.sha1(url.encode()).hexdigest()
        if cached.exists():
            try:
                return Gdk.Texture.new_from_filename(str(cached))
            except GLib.Error:
                cached.unlink(missing_ok=True)
        request = urllib.request.Request(url, headers={"User-Agent": self.AGENT})
        with urllib.request.urlopen(request, timeout=15) as response:
            if response.status != 200:
                return None
            data = response.read(8 << 20)
        texture = Gdk.Texture.new_from_bytes(GLib.Bytes.new(data))
        temporary = cached.with_suffix(".tmp")
        temporary.write_bytes(data)
        temporary.replace(cached)
        return texture

    def disk_size(self) -> int:
        return sum(f.stat().st_size for f in self._dir.iterdir() if f.is_file())

    def clear_disk(self) -> None:
        for file in self._dir.iterdir():
            if file.is_file():
                file.unlink(missing_ok=True)


images = ImageStore()
