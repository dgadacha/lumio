"""Essais de la couche logique (aucune fenêtre, aucun réseau) : python3 -m unittest discover -s tests"""

import os
import tempfile
import unittest
from pathlib import Path

os.environ["LUMIO_DATA_DIR"] = tempfile.mkdtemp(prefix="lumio-essais-")

from lumio import engine, fmt  # noqa: E402
from lumio.models import AV1, H264, VP9, DownloadOptions, SubTrack, VideoSummary  # noqa: E402
from lumio.stores import (DownloadJob, DownloadManager, History, Library, Settings,  # noqa: E402
                          download_arguments, subtitle_files)

VIDEO = VideoSummary(id="abcdefghijk", title="Film de démonstration", channel="Chaîne d'essai", duration=600)


def fake_formats():
    def video(fid, codec, height, fps=30, tbr=1000, size=1000):
        return {"format_id": fid, "ext": "mp4", "vcodec": codec, "acodec": "none", "height": height, "fps": fps,
                "tbr": tbr, "filesize": size, "protocol": "https", "url": f"https://exemple.test/{fid}",
                "http_headers": {"User-Agent": "Agent"}}
    return [
        {"format_id": "sb0", "protocol": "mhtml", "vcodec": "none", "acodec": "none", "height": 90},
        {"format_id": "140", "ext": "m4a", "vcodec": "none", "acodec": "mp4a.40.2", "tbr": 129, "filesize": 100,
         "protocol": "https", "url": "https://exemple.test/140", "language": "en"},
        {"format_id": "251", "ext": "webm", "vcodec": "none", "acodec": "opus", "tbr": 140, "filesize_approx": 110,
         "protocol": "https", "url": "https://exemple.test/251", "language": "en"},
        {"format_id": "251-drc", "ext": "webm", "vcodec": "none", "acodec": "opus", "tbr": 150, "filesize": 120,
         "protocol": "https", "url": "https://exemple.test/251-drc", "language": "en"},
        video("136", "avc1.4d401f", 720), video("137", "avc1.640028", 1080, tbr=4000, size=5000),
        video("248", "vp9", 1080, tbr=3000), video("399", "av01.0.08M.08", 1080),
        video("313", "vp09.00.50.08", 2160, fps=60, tbr=18000, size=90000),
        {"format_id": "95", "ext": "mp4", "vcodec": "avc1.4d401f", "acodec": "mp4a.40.2", "height": 720,
         "protocol": "m3u8_native", "url": "https://exemple.test/95.m3u8",
         "manifest_url": "https://exemple.test/manifeste.m3u8"},
    ]


class Arguments(unittest.TestCase):
    """Les arguments doivent rester ceux de la version macOS (Models.swift, Stores.swift)."""

    def test_video_par_defaut(self):
        self.assertEqual(DownloadOptions().arguments(), [
            "-f",
            "bv*[height<=1080][vcodec^=avc]+ba[acodec^=mp4a]/bv*[height<=1080][vcodec^=avc]+ba/"
            "bv*[height<=1080][vcodec^=avc]+ba/bv*[height<=1080]+ba/b[height<=1080]/b",
            "--merge-output-format", "mp4", "--embed-metadata", "--embed-thumbnail", "--embed-chapters",
        ])

    def test_vp9_langue_et_sous_titres(self):
        options = DownloadOptions(height=2160, codec=VP9, audio_language="fr", remove_sponsors=True,
                                  subtitles=frozenset({SubTrack("fr", "Français", False), SubTrack("en", "Anglais", True)}))
        args = options.arguments()
        self.assertEqual(args[1].split("/")[0], "bv*[height<=2160][vcodec^=vp]+ba[acodec=opus][language^=fr]")
        self.assertEqual(args[2:4], ["--merge-output-format", "mkv"])
        self.assertEqual(args[4:], [
            "--write-subs", "--write-auto-subs", "--sub-langs", "en,fr", "--sub-format", "vtt/best",
            "--convert-subs", "vtt", "--sleep-subtitles", "1", "--embed-subs",
            "--embed-metadata", "--embed-thumbnail", "--embed-chapters", "--sponsorblock-remove", "sponsor,selfpromo",
        ])

    def test_audio(self):
        options = DownloadOptions(kind="audio", audio_format="mp3", embed_metadata=False, embed_chapters=False,
                                  subtitles=frozenset({SubTrack("en", "Anglais", True)}))
        self.assertEqual(options.arguments(), [
            "-f", "ba/ba/b", "-x", "--audio-format", "mp3", "--audio-quality", "0",
            "--write-auto-subs", "--sub-langs", "en", "--sub-format", "vtt/best", "--convert-subs", "vtt",
            "--sleep-subtitles", "1",
        ])
        self.assertEqual(DownloadOptions(kind="audio").arguments()[1], "ba[ext=m4a]/ba/ba/b")
        self.assertEqual(DownloadOptions(kind="audio").quality_label, "Audio M4A")

    def test_ligne_de_commande_complete(self):
        args = download_arguments(Path("/tmp/dossier"), DownloadOptions(), VIDEO.url)
        self.assertEqual(args[:4], ["--newline", "--progress", "--no-playlist", "--ignore-errors"])
        self.assertIn("after_move:FILE|%(filepath)s", args)
        self.assertEqual(args[args.index("-P"):args.index("-P") + 4],
                         ["-P", "/tmp/dossier", "-o", "%(title).100B [%(id)s].%(ext)s"])
        self.assertEqual(args[-1], "https://www.youtube.com/watch?v=abcdefghijk")

    def test_recherche(self):
        self.assertEqual(engine.search_arguments("chats", 12)[-1], "ytsearch12:chats")
        self.assertEqual(engine.search_arguments("https://youtu.be/x", 12)[-1], "https://youtu.be/x")


class Lecture(unittest.TestCase):
    def test_liste(self):
        root = {"channel": "Chaîne", "channel_id": "UC1", "entries": [
            {"id": "aaaaaaaaaaa", "title": "Une", "duration": 61, "view_count": 1500,
             "thumbnails": [{"url": "petite", "width": 100}, {"url": "grande", "width": 400}]},
            {"id": "aaaaaaaaaaa", "title": "Doublon", "duration": 61},
            {"id": "bbbbbbbbbbb", "title": "Court", "duration": 30, "url": "https://www.youtube.com/shorts/bbbbbbbbbbb"},
            {"id": "ccccccccccc", "title": "Direct", "duration": None},
            {"id": "UCchaine", "title": "Une chaîne", "duration": 10},
            None,
        ]}
        import json
        videos = engine.parse_list(engine.ProcResult(0, json.dumps(root).encode(), ""))
        self.assertEqual([v.id for v in videos], ["aaaaaaaaaaa"])
        self.assertEqual((videos[0].thumbnail, videos[0].channel, videos[0].channel_id), ("grande", "Chaîne", "UC1"))
        self.assertEqual(videos[0].subtitle_line, "Chaîne · 2 k vues")

    def test_erreur(self):
        with self.assertRaises(engine.EngineError) as caught:
            engine.parse_list(engine.ProcResult(1, b"", "WARNING: x\nERROR: Vidéo indisponible\n"))
        self.assertEqual(str(caught.exception), "Vidéo indisponible")

    def test_detail(self):
        root = {"title": "Titre complet", "duration": 600, "upload_date": "20240131", "formats": fake_formats(),
                "subtitles": {"fr": [{"ext": "json3", "url": "j"}, {"ext": "vtt", "url": "v", "name": "Français"}],
                              "live_chat": [{}]},
                "automatic_captions": {"en": [{"ext": "vtt", "url": "a"}]},
                "chapters": [{"start_time": 0, "title": "Début"}, {"title": "Sans début"}]}
        detail = engine.parse_detail(root, VIDEO)
        self.assertEqual(detail.heights, [2160, 1080, 720])
        self.assertEqual(detail.codecs(1080), {H264, VP9, AV1})
        self.assertEqual(detail.height_label(2160), "2160p60")
        self.assertEqual(detail.stream_url, "https://exemple.test/manifeste.m3u8")
        self.assertEqual(detail.user_agent, "Agent")
        self.assertEqual([(t.code, t.url, t.auto) for t in detail.subtitles + detail.auto_subtitles],
                         [("fr", "v", False), ("en", "a", True)])
        self.assertEqual(len(detail.chapters), 1)
        self.assertEqual(detail.estimated_size(DownloadOptions()), 5100)
        self.assertEqual(detail.estimated_size(DownloadOptions(height=2160, codec=VP9)), 90120)
        # Streaming : H.264 à 1080p, mais VP9 quand lui seul monte en 4K ; jamais la piste compressée (drc).
        source = detail.stream_source(1080)
        self.assertEqual((source.video, source.audio, source.height), ("https://exemple.test/137", "https://exemple.test/251", 1080))
        self.assertEqual(detail.stream_source(2160).video, "https://exemple.test/313")
        self.assertEqual(detail.stream_source(100).video, "https://exemple.test/manifeste.m3u8")


class Stores(unittest.TestCase):
    def test_progression(self):
        job = DownloadJob(VIDEO, "", DownloadOptions(), 1000, Path("/tmp"))
        job.handle("PROG|400|800|NA|1000.5|4")
        self.assertAlmostEqual(job.fraction, 0.4)
        self.assertEqual((job.speed, job.eta, job.stage), (1000.5, 4.0, "Téléchargement"))
        job.handle("PROG|800|800|NA|NA|NA")
        job.handle("PROG|100|200|NA|NA|NA")  # second fichier : l'audio
        self.assertAlmostEqual(job.fraction, 0.9)
        job.handle("PP|Merger|started")
        self.assertEqual((job.state, job.stage), (DownloadJob.FINISHING, "Assemblage vidéo et audio"))
        job.handle("FILE|/tmp/x.mp4")
        self.assertEqual(job.media_path, "/tmp/x.mp4")

    def test_sous_titres_du_dossier(self):
        folder = Path(tempfile.mkdtemp())
        for name in ("Titre [id].fr.vtt", "Titre [id].en-orig.vtt", "Titre [id].mp4"):
            (folder / name).write_text("")
        self.assertEqual([s["code"] for s in subtitle_files(folder)], ["en-orig", "fr"])

    def test_reglages_bibliotheque_historique(self):
        settings = Settings()
        settings.set("home_rows", "Nature | documentaire nature\nMusique\n\n")
        settings.remember_search("blender")
        settings.remember_search("https://youtu.be/x")
        self.assertEqual(Settings().rows(), [("Parce que vous avez cherché « blender »", "blender"),
                                            ("Nature", "documentaire nature"), ("Musique", "Musique")])
        history = History()
        history.record(VIDEO, 120, 600)
        self.assertEqual(History().position(VIDEO.id), 120)
        history.record(VIDEO, 590, 600)
        self.assertTrue(history.watched(VIDEO.id))
        self.assertEqual(history.position(VIDEO.id), 0)
        self.assertEqual(Library().items, [])

    def test_file_annulation(self):
        manager = DownloadManager(Library(), Settings())
        manager.engine_busy = True  # rien ne démarre : on ne teste que la file
        detail = engine.parse_detail({"formats": fake_formats()}, VIDEO)
        job = manager.enqueue(detail, DownloadOptions())
        self.assertEqual((job.state, job.expected_bytes, manager.active_count), (DownloadJob.QUEUED, 5100, 1))
        manager.cancel(job)
        self.assertEqual(manager.active_count, 0)
        manager.clear_finished()
        self.assertEqual(manager.jobs, [])


class MiseEnForme(unittest.TestCase):
    def test_tout(self):
        self.assertEqual(fmt.duration(3725), "1:02:05")
        self.assertEqual(fmt.duration(65), "1:05")
        self.assertEqual(fmt.long_duration(3720), "1 h 2 min")
        self.assertEqual(fmt.views(1_250_000), "1,2 M vues")
        self.assertEqual(fmt.views(999), "999 vues")
        self.assertEqual(fmt.size(1_500_000), "1,5 Mo")
        self.assertEqual(fmt.language("fr"), "Français")
        self.assertEqual(fmt.language("en-orig"), "Anglais")
        self.assertEqual(fmt.year("20261026"), "2026")
        self.assertTrue(engine.EngineInfo(version="2020.01.01").outdated)


if __name__ == "__main__":
    unittest.main()
