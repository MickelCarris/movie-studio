"""Tests for music, volume, fades, titles, transitions, presets and projects.

The filter-building tests are pure. The end-to-end test runs the real FFmpeg
when FFMPEG_PATH/FFPROBE_PATH are set (they are on the dev laptop) and is
skipped otherwise."""

import json
import os
import shutil
import subprocess
import tempfile
import time
import unittest
from pathlib import Path
from unittest.mock import patch

from fastapi.testclient import TestClient

os.environ.setdefault("GEMINI_API_KEY", "unit-test-key")

from backend import main, studio  # noqa: E402


def clip(**fields):
    base = {"asset_id": "a" * 32, "start_seconds": 0, "end_seconds": 4}
    return studio.ExportClip(**{**base, **fields})


class PresetTests(unittest.TestCase):
    def test_frame_sizes(self):
        cases = {
            ("720p", "16:9"): (1280, 720),
            ("1080p", "16:9"): (1920, 1080),
            ("720p", "9:16"): (720, 1280),
            ("1080p", "9:16"): (1080, 1920),
        }
        for (resolution, aspect), size in cases.items():
            settings = studio.ExportSettings(resolution=resolution, aspect=aspect)
            self.assertEqual(studio.frame_size(settings), size)

    def test_pad_and_crop(self):
        pad = studio.scale_filter(studio.ExportSettings(aspect="9:16", fit="pad"))
        crop = studio.scale_filter(studio.ExportSettings(aspect="9:16", fit="crop"))
        self.assertIn("pad=720:1280", pad)
        self.assertIn("decrease", pad)
        self.assertIn("crop=720:1280", crop)
        self.assertIn("increase", crop)


class ClipEffectTests(unittest.TestCase):
    def test_volume_mute_and_fades(self):
        audio = studio.clip_audio_filter(clip(volume_percent=50), 4, 1, 1)
        self.assertIn("volume=0.500", audio)
        self.assertIn("afade=t=in:st=0:d=1.000", audio)
        self.assertIn("afade=t=out:st=3.000:d=1.000", audio)
        self.assertIn("volume=0.000", studio.clip_audio_filter(clip(muted=True), 4, 0, 0))
        video = studio.clip_video_filter(studio.ExportSettings(), 4, 0.5, 0)
        self.assertIn("fade=t=in:st=0:d=0.500", video)
        self.assertNotIn("t=out", video)

    def test_fade_black_transition_fades_both_neighbours(self):
        clips = [clip(transition="fade_black", transition_seconds=1), clip()]
        self.assertEqual(studio.effective_fades(clips), [(0, 0.5), (0.5, 0)])

    def test_fades_never_exceed_short_clip(self):
        fades = studio.effective_fades([clip(end_seconds=1, fade_in_seconds=2, fade_out_seconds=2)])
        self.assertAlmostEqual(sum(fades[0]), 1.0, places=2)

    def test_crossfade_shortens_movie(self):
        clips = [clip(transition="crossfade", transition_seconds=1), clip(), clip(end_seconds=2)]
        self.assertEqual(studio.crossfade_lengths(clips), [1.0, 0.0])
        self.assertAlmostEqual(studio.movie_duration(clips), 9.0)
        graph = studio.join_filter([4, 4, 2], [1.0, 0.0])
        self.assertIn("xfade=transition=fade:duration=1.000:offset=3.000", graph)
        self.assertIn("acrossfade=d=1.000", graph)
        self.assertIn("concat=n=2:v=1:a=1", graph)

    def test_crossfade_limited_by_short_neighbour(self):
        clips = [clip(transition="crossfade", transition_seconds=3), clip(end_seconds=1)]
        self.assertEqual(studio.crossfade_lengths(clips), [0.45])


class TitleAndMusicTests(unittest.TestCase):
    def test_title_text_is_read_from_file_not_filter(self):
        title = studio.ExportTitle(text="It's 50% done: ok", start_seconds=1, duration_seconds=3, color="#ff0000", position="bottom", size="large")
        graph = studio.title_filter(title, 2, 720, "font.ttf")
        self.assertIn("textfile=title_2.txt", graph)
        self.assertNotIn("50%", graph)
        self.assertIn("fontcolor=0xFF0000", graph)
        self.assertIn("fontsize=72", graph)
        self.assertIn("text_align=C", graph)
        self.assertIn("y=h*0.88-text_h", graph)
        self.assertIn("between(t,1.000,4.000)", graph)

    def test_title_fits_portrait_and_long_text(self):
        large = studio.ExportTitle(text="The Lost Dog", size="large")
        # 9:16 Shorts at 1080x1920: the 12-character title must fit 90% of 1080 px.
        size = studio.title_font_size(large, 1080, 1920)
        self.assertLessEqual(size * studio.CHAR_WIDTH * 12, 1080 * 0.9)
        self.assertGreater(size, 100)
        # Landscape keeps the familiar size; long text shrinks.
        self.assertEqual(studio.title_font_size(large, 1280, 720), 72)
        long = studio.ExportTitle(text="A" * 60, size="large")
        self.assertLessEqual(studio.title_font_size(long, 1280, 720) * studio.CHAR_WIDTH * 60, 1280 * 0.9)

    def test_credits_scroll(self):
        title = studio.ExportTitle(text="Directed by Maya", kind="credits", start_seconds=10, duration_seconds=5)
        self.assertIn("y=h-(t-10.000)/5.000*(h+text_h)", studio.title_filter(title, 0, 720, None))

    def test_invalid_colour_rejected(self):
        with self.assertRaises(ValueError):
            studio.ExportTitle(text="x", color="red")

    def test_music_range_volume_fade_and_delay(self):
        music = studio.ExportMusic(audio_id="b" * 32, start_seconds=2, end_seconds=8, volume_percent=30, fade_out_seconds=1)
        graph, span = studio.music_filter(music, movie_length=10, music_length=100)
        self.assertEqual(span, 6)
        self.assertIn("atrim=0:6.000", graph)
        self.assertIn("volume=0.300", graph)
        self.assertIn("afade=t=out:st=5.000:d=1.000", graph)
        self.assertIn("adelay=2000|2000", graph)

    def test_short_music_without_loop_stops(self):
        music = studio.ExportMusic(audio_id="b" * 32, loop=False)
        _, span = studio.music_filter(music, movie_length=30, music_length=12)
        self.assertEqual(span, 12)

    def test_final_pass_mixes_music_under_clip_audio(self):
        music = studio.ExportMusic(audio_id="b" * 32)
        graph = studio.final_pass_filter([], music, 10, 50, 720, None)
        self.assertIn("[0:v]null[vout]", graph)
        self.assertIn("amix=inputs=2:duration=first:normalize=0", graph)


class ProjectStoreTests(unittest.TestCase):
    def setUp(self):
        self.directory = tempfile.mkdtemp()
        patcher = patch.dict(os.environ, {"MOVIE_PROJECTS_DIR": self.directory})
        patcher.start()
        self.addCleanup(patcher.stop)
        self.addCleanup(shutil.rmtree, self.directory, True)
        self.client = TestClient(main.app)

    def test_save_list_reopen_update(self):
        body = {"name": "Lost Dog", "project": {"timeline": [{"asset_id": "x"}], "titles": []}}
        created = self.client.post("/projects", json=body)
        self.assertEqual(created.status_code, 201)
        project_id = created.json()["id"]
        self.assertEqual(created.json()["clip_count"], 1)
        self.assertTrue((Path(self.directory) / f"{project_id}.json").is_file())

        listed = self.client.get("/projects").json()
        self.assertEqual([p["name"] for p in listed], ["Lost Dog"])

        updated = self.client.put(f"/projects/{project_id}", json={"name": "Lost Dog 2", "project": {"timeline": []}})
        self.assertEqual(updated.status_code, 200)
        opened = self.client.get(f"/projects/{project_id}").json()
        self.assertEqual(opened["name"], "Lost Dog 2")
        self.assertEqual(opened["project"], {"timeline": []})

    def test_bad_ids_and_damaged_files(self):
        self.assertEqual(self.client.get("/projects/../../etc").status_code, 404)
        self.assertEqual(self.client.get("/projects/" + "f" * 32).status_code, 404)
        (Path(self.directory) / ("e" * 32 + ".json")).write_text("{not json", encoding="utf-8")
        self.assertEqual(self.client.get("/projects/" + "e" * 32).status_code, 422)
        self.assertEqual(self.client.get("/projects").json(), [])  # damaged file skipped

    def test_too_large_project_refused(self):
        body = {"name": "Big", "project": {"blob": "x" * (studio.MAX_PROJECT_BYTES + 10)}}
        self.assertEqual(self.client.post("/projects", json=body).status_code, 413)

    def test_kaggle_kernel_fields_round_trip(self):
        """kaggleKernelRef and kaggleKernelStatus inside movie_brain_context survive save/load."""
        body = {
            "name": "My Film",
            "project": {
                "movie_brain_context": {
                    "kaggleKernelRef": "realpersonrp/movie-studio-render",
                    "kaggleKernelStatus": "queued",
                },
            },
        }
        created = self.client.post("/projects", json=body)
        self.assertEqual(created.status_code, 201)
        project_id = created.json()["id"]

        opened = self.client.get(f"/projects/{project_id}").json()
        ctx = opened["project"]["movie_brain_context"]
        self.assertEqual(ctx["kaggleKernelRef"], "realpersonrp/movie-studio-render")
        self.assertEqual(ctx["kaggleKernelStatus"], "queued")


FFMPEG = os.getenv("FFMPEG_PATH", "")


def _h264() -> str:
    """libopenh264 on the laptop, libx264 on Linux builds (cloud container)."""
    try:
        return main._verify_export_encoders(Path(FFMPEG))
    except Exception:
        return "libopenh264"

FFPROBE = os.getenv("FFPROBE_PATH", "")


@unittest.skipUnless(FFMPEG and FFPROBE and Path(FFMPEG).is_file(), "needs real FFmpeg")
class RealExportTests(unittest.TestCase):
    """Runs the real FFmpeg: upload video and music, export with every feature."""

    @classmethod
    def setUpClass(cls):
        cls.directory = Path(tempfile.mkdtemp())
        cls.env = patch.dict(os.environ, {"MOVIE_MEDIA_DIR": str(cls.directory / "media")})
        cls.env.start()
        cls.client = TestClient(main.app)
        cls.files = cls.directory / "inputs"
        cls.files.mkdir()

        def make(name, *args):
            subprocess.run([FFMPEG, "-y", "-loglevel", "error", *args, str(cls.files / name)], check=True)

        make("red.mp4", "-f", "lavfi", "-i", "testsrc2=size=640x360:rate=25", "-f", "lavfi", "-i",
             "sine=frequency=440", "-t", "3", "-c:v", _h264(), "-c:a", "aac", "-pix_fmt", "yuv420p")
        make("tall.mp4", "-f", "lavfi", "-i", "smptebars=size=360x640:rate=25", "-t", "3",
             "-c:v", _h264(), "-pix_fmt", "yuv420p")  # no audio track
        make("music.wav", "-f", "lavfi", "-i", "sine=frequency=220", "-t", "2")
        cls.video_ids = []
        for name in ("red.mp4", "tall.mp4"):
            with open(cls.files / name, "rb") as handle:
                response = cls.client.post("/media", files={"file": (name, handle, "video/mp4")})
            assert response.status_code == 201, response.text
            cls.video_ids.append(response.json()["id"])
        with open(cls.files / "music.wav", "rb") as handle:
            response = cls.client.post("/audio", files={"file": ("music.wav", handle, "audio/wav")})
        assert response.status_code == 201, response.text
        cls.audio = response.json()

    @classmethod
    def tearDownClass(cls):
        cls.env.stop()
        shutil.rmtree(cls.directory, ignore_errors=True)

    def wait(self, job_id):
        for _ in range(240):
            job = self.client.get(f"/exports/{job_id}").json()
            if job["status"] in ("completed", "failed"):
                return job
            time.sleep(0.5)
        self.fail("export did not finish")

    def probe(self, job_id):
        out = self.directory / f"{job_id}.mp4"
        out.write_bytes(self.client.get(f"/exports/{job_id}/download").content)
        result = subprocess.run(
            [FFPROBE, "-v", "error", "-show_entries", "stream=codec_type,width,height:format=duration",
             "-of", "json", str(out)], capture_output=True, text=True, check=True)
        return json.loads(result.stdout), out

    def export(self, body):
        response = self.client.post("/exports", json=body)
        self.assertEqual(response.status_code, 202, response.text)
        job = self.wait(response.json()["id"])
        self.assertEqual(job["status"], "completed", job.get("error_message"))
        return self.probe(job["id"])

    def frame_pixels(self, path, video_filter=None):
        command = [FFMPEG, "-v", "error", "-ss", "1", "-i", str(path)]
        if video_filter:
            command.extend(["-vf", video_filter])
        command.extend(["-frames:v", "1", "-f", "rawvideo", "-pix_fmt", "rgb24", "pipe:1"])
        result = subprocess.run(command, capture_output=True, check=True)
        return result.stdout

    def test_audio_library_lists_upload(self):
        listed = self.client.get("/audio").json()
        self.assertEqual(listed[0]["filename"], "music.wav")
        self.assertAlmostEqual(listed[0]["duration_seconds"], 2, delta=0.1)

    def test_audio_file_endpoint_serves_bytes(self):
        audio_id = self.audio["id"]
        r = self.client.get(f"/audio/{audio_id}/file")
        self.assertEqual(r.status_code, 200)
        self.assertGreater(len(r.content), 100)

    def test_audio_file_endpoint_404_unknown(self):
        fake_id = "a" * 32
        r = self.client.get(f"/audio/{fake_id}/file")
        self.assertEqual(r.status_code, 404)

    def test_audio_file_endpoint_422_bad_id(self):
        r = self.client.get("/audio/not-a-valid-id!!/file")
        self.assertEqual(r.status_code, 422)

    def test_rejects_non_audio(self):
        with open(self.files / "tall.mp4", "rb") as handle:
            response = self.client.post("/audio", files={"file": ("tall.mp3", handle, "audio/mpeg")})
        self.assertEqual(response.status_code, 422)

    def test_everything_together_1080p_shorts(self):
        red, tall = self.video_ids
        body = {
            "clips": [
                {"asset_id": red, "start_seconds": 0, "end_seconds": 3, "volume_percent": 50,
                 "fade_in_seconds": 0.5, "transition": "crossfade", "transition_seconds": 1},
                {"asset_id": tall, "start_seconds": 0, "end_seconds": 3, "muted": True,
                 "transition": "fade_black"},
                {"asset_id": red, "start_seconds": 1, "end_seconds": 3, "fade_out_seconds": 1},
            ],
            "music": {"audio_id": self.audio["id"], "start_seconds": 1, "volume_percent": 40, "loop": True},
            "titles": [
                {"text": "The Lost Dog", "start_seconds": 0, "duration_seconds": 2, "size": "large", "color": "#FFD60A"},
                {"text": "Directed by\nMaya", "start_seconds": 5, "duration_seconds": 2, "kind": "credits"},
            ],
            "settings": {"resolution": "1080p", "aspect": "9:16", "fit": "crop"},
        }
        response = self.client.post("/exports", json=body)
        self.assertEqual(response.status_code, 202, response.text)
        job = self.wait(response.json()["id"])
        self.assertEqual(job["status"], "completed", job.get("error_message"))
        self.assertGreater(job["file_size_bytes"], 10_000)
        self.assertEqual((job["width"], job["height"]), (1080, 1920))
        info, _ = self.probe(job["id"])
        video = next(s for s in info["streams"] if s["codec_type"] == "video")
        self.assertEqual((video["width"], video["height"]), (1080, 1920))
        # 3 + 3 + 2 seconds minus a 1 second crossfade.
        self.assertAlmostEqual(float(info["format"]["duration"]), 7.0, delta=0.4)

    def test_music_is_audible_where_clip_is_muted(self):
        _, tall = self.video_ids
        body = {
            "clips": [{"asset_id": tall, "start_seconds": 0, "end_seconds": 3, "muted": True}],
            "music": {"audio_id": self.audio["id"], "volume_percent": 100, "fade_out_seconds": 0},
        }
        job = self.wait(self.client.post("/exports", json=body).json()["id"])
        self.assertEqual(job["status"], "completed", job.get("error_message"))
        _, path = self.probe(job["id"])
        result = subprocess.run(
            [FFMPEG, "-hide_banner", "-i", str(path), "-af", "volumedetect", "-f", "null", "-"],
            capture_output=True, text=True)
        mean = float(result.stderr.split("mean_volume:")[1].split("dB")[0])
        self.assertGreater(mean, -40)  # silence would be about -91 dB

    def test_title_after_movie_end_rejected(self):
        red, _ = self.video_ids
        body = {"clips": [{"asset_id": red, "start_seconds": 0, "end_seconds": 3}],
                "titles": [{"text": "Late", "start_seconds": 10}]}
        response = self.client.post("/exports", json=body)
        self.assertEqual(response.status_code, 422)
        self.assertIn("after the movie ends", response.json()["detail"])

    def test_cinematic_letterbox_grade_and_grain_run_through_export_worker(self):
        red = self.video_ids[0]
        clip = {"asset_id": red, "start_seconds": 0, "end_seconds": 3}
        plain_info, plain_path = self.export({"clips": [clip]})
        cinematic_info, cinematic_path = self.export({
            "clips": [clip],
            "cinematic": {
                "letterbox": True,
                "color_grade": "warm",
                "grain": True,
            },
        })

        plain_video = next(s for s in plain_info["streams"] if s["codec_type"] == "video")
        cinematic_video = next(
            s for s in cinematic_info["streams"] if s["codec_type"] == "video"
        )
        self.assertEqual((cinematic_video["width"], cinematic_video["height"]), (1280, 534))
        self.assertAlmostEqual(
            cinematic_video["width"] / cinematic_video["height"], 2.39, delta=0.01
        )
        self.assertEqual((plain_video["width"], plain_video["height"]), (1280, 720))
        plain_frame = self.frame_pixels(plain_path, "scale=1280:534")
        cinematic_frame = self.frame_pixels(cinematic_path)
        self.assertEqual(len(plain_frame), len(cinematic_frame))
        self.assertNotEqual(cinematic_frame, plain_frame)

    def test_portrait_export_ignores_requested_letterbox(self):
        _, tall = self.video_ids
        info, _ = self.export({
            "clips": [{"asset_id": tall, "start_seconds": 0, "end_seconds": 3}],
            "settings": {"resolution": "720p", "aspect": "9:16"},
            "cinematic": {"letterbox": True},
        })

        video = next(s for s in info["streams"] if s["codec_type"] == "video")
        self.assertEqual((video["width"], video["height"]), (720, 1280))
        self.assertAlmostEqual(video["width"] / video["height"], 9 / 16, delta=0.001)


if __name__ == "__main__":
    unittest.main()
