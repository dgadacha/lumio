"""Pilote de test, inactif sans la variable `LUMIO_DEBUG`.

`LUMIO_DEBUG` désigne un fichier de commandes, une par ligne, exécutées dans l'ordre :

    wait home|search|detail|playing|downloads|engine [secondes]
    tab home|search|library|downloads|settings
    search <mots-clés ou lien>
    open <n>            ouvre la fiche de la n-ième vidéo (résultats, sinon accueil)
    option <nom> <valeur>   kind, height, audio_format
    watch | download | play-library <n> | close-player | back
    reveal              montre les commandes du lecteur
    quality <hauteur> | subtitle <n> | trash <n>
    xdo <arguments>     vrais clics et touches, par xdotool
    expect <expression> vérifie l'état, par exemple : expect player["paused"]
    key <nom>           touche envoyée au lecteur (space, right, m…)
    sleep <secondes> | shot <fichier.png> | state | quit

`state` écrit l'état de l'app en JSON sur la sortie standard ; `shot` capture l'écran avec
l'outil `import` d'ImageMagick, s'il est installé. Une attente qui expire arrête l'app en erreur.
"""

from __future__ import annotations

import json
import os
import shutil
import subprocess
import sys
import time

from gi.repository import GLib

from .stores import DownloadJob


def attach(app) -> None:
    path = os.environ.get("LUMIO_DEBUG")
    if not path:
        return
    try:
        with open(path, encoding="utf-8") as script:
            commands = [line.strip() for line in script if line.strip() and not line.startswith("#")]
    except OSError as error:
        print(f"LUMIO_DEBUG : {error}", file=sys.stderr)
        return
    Driver(app, commands).step()


class Driver:
    def __init__(self, app, commands: list[str]) -> None:
        self.app = app
        self.commands = commands
        self.deadline = 0.0

    def log(self, text: str) -> None:
        print(f"[debug] {text}", flush=True)

    def step(self) -> bool:
        if not self.commands:
            return False
        name, _, argument = self.commands[0].partition(" ")
        argument = argument.strip()
        try:
            delay = self.run(name, argument)
        except Exception as error:  # noqa: BLE001 : un essai raté doit s'arrêter net
            self.log(f"ÉCHEC {self.commands[0]} : {type(error).__name__} : {error}")
            self.app.quit()
            os._exit(1)
        if delay is None:  # condition pas encore remplie : on réessaie
            GLib.timeout_add(300, self.step)
            return False
        self.log(f"ok {self.commands[0]}")
        self.commands.pop(0)
        self.deadline = 0.0
        GLib.timeout_add(int(delay * 1000) + 50, self.step)
        return False

    # Chaque commande renvoie le délai avant la suivante, ou None pour être rejouée.
    def run(self, name: str, argument: str) -> float | None:
        app = self.app
        if name == "wait":
            what, _, seconds = argument.partition(" ")
            if not self.deadline:
                self.deadline = time.time() + float(seconds or 60)
            if self.ready(what):
                return 0.3
            if time.time() > self.deadline:
                raise TimeoutError(f"« {what} » n'est pas arrivé ; état : {json.dumps(self.state(), ensure_ascii=False)}")
            return None
        if name == "sleep":
            return float(argument)
        if name == "tab":
            app.show_tab(argument, pop=True)
        elif name == "search":
            app.search(argument)
        elif name == "open":
            videos = app.search_results if app.tab == "search" else [v for row in app.home_rows for v in row.items]
            app.open_detail(videos[int(argument or 0)])
        elif name == "option":
            key, _, value = argument.partition(" ")
            page = app.detail_page
            setattr(page.options, key, int(value) if value.isdigit() else value)
            page._build_options()
        elif name == "watch":
            app.watch(app.detail_page.video)
        elif name == "download":
            app.detail_page._download_clicked()
        elif name == "play-library":
            app.play_item(app.library.items[int(argument or 0)])
        elif name == "close-player":
            app.player.close()
        elif name == "back":
            app.back()
        elif name == "key":
            player = app.player
            {"space": player.toggle_pause, "right": lambda: player.seek_by(10), "left": lambda: player.seek_by(-10),
             "m": player.toggle_mute, "f": player.toggle_fullscreen}[argument]()
        elif name == "quality":
            app.player._on_quality(int(argument))
        elif name == "subtitle":
            # Choisit la n-ième entrée du panneau Sous-titres (0 : « Désactivés »).
            entries = app.player._fill_subtitles()
            if int(argument) < len(entries):
                entries[int(argument)][2]()
            else:
                self.log("aucun sous-titre proposé par YouTube pour cette vidéo, cette fois")
        elif name == "trash":
            app.trash_item(app.library.items[int(argument or 0)])
        elif name == "xdo":
            subprocess.run(["xdotool", *argument.split()], check=True)
        elif name == "expect":
            # expect <expression Python sur l'état> : arrête l'essai si elle est fausse.
            if not eval(argument, {}, self.state()):  # noqa: S307 : fichier d'essai local
                raise AssertionError(json.dumps(self.state(), ensure_ascii=False))
        elif name == "reveal":
            app.player._reveal()
        elif name == "shot":
            tool = shutil.which("import")
            if tool:
                subprocess.run([tool, "-window", "root", argument], check=False)
        elif name == "state":
            print("[state] " + json.dumps(self.state(), ensure_ascii=False), flush=True)
        elif name == "quit":
            app.quit()
        else:
            raise ValueError(f"commande inconnue : {name}")
        return 0.4

    def ready(self, what: str) -> bool:
        app = self.app
        if what == "engine":
            return app.engine_info is not None and app.engine_info.path is not None and not app.engine_working
        if what == "home":
            if app.home_error:
                raise RuntimeError(app.home_error)
            return any(row.items for row in app.home_rows) and not app.home_loading
        if what == "search":
            if app.search_error:
                raise RuntimeError(app.search_error)
            return bool(app.search_results) and not app.search_loading
        if what == "detail":
            if app.detail_page is not None and app.detail_page.error:
                raise RuntimeError(app.detail_page.error)
            return app.detail_page is not None and app.detail_page.detail is not None
        if what == "playing":
            if app.stream_error:
                raise RuntimeError(app.stream_error[1])
            if app.player is not None and app.player.error:
                raise RuntimeError(app.player.error)
            return app.player is not None and app.player.position > 1
        if what == "downloads":
            failed = [job.error for job in app.downloads.jobs if job.state == DownloadJob.FAILED]
            if failed:
                raise RuntimeError(failed[0])
            return bool(app.downloads.jobs) and app.downloads.active_count == 0
        raise ValueError(f"attente inconnue : {what}")

    def state(self) -> dict:
        app = self.app
        player = app.player
        return {
            "tab": app.tab,
            "page": app.nav.get_visible_page().get_tag(),
            "engine": app.engine_info.version if app.engine_info else None,
            "engine_managed": bool(app.engine_info and app.engine_info.managed),
            "home_rows": [len(row.items) for row in app.home_rows],
            "home_cards": app.pages["home"].card_count,
            "home_scroll": round(app.pages["home"].get_first_child().get_vadjustment().get_value()),
            "search_results": len(app.search_results),
            "detail": None if app.detail_page is None or app.detail_page.detail is None else {
                "heights": app.detail_page.detail.heights,
                "quality": app.detail_page.options.quality_label,
            },
            "player": None if player is None else {
                "position": round(player.position, 1), "duration": round(player.duration, 1),
                "quality": player.media.quality_label, "stream": player.media.is_stream,
                "error": player.error, "ticks": player._ticks, "renderer": player.renderer,
                "subs": len(player._tracks("sub")), "remote_subs": len(player.media.remote_subtitles), "audio": len(player._tracks("audio")),
                "paused": bool(player._get("pause")), "fullscreen": app.window.is_fullscreen(),
                "mpv": {name: repr(player._get(name)) for name in ("time-pos", "duration", "pause", "idle-active", "paused-for-cache", "eof-reached")},
            },
            "downloads": [[job.state, job.stage, job.error] for job in app.downloads.jobs],
            "library": [[item.quality, item.size, item.media_path.exists(), round(item.position, 1)]
                        for item in app.library.items],
        }
