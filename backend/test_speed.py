"""Speed control: slow motion, fast forward and reverse.

Filter and Movie Brain tests are pure. The real-FFmpeg tests run when
FFMPEG_PATH/FFPROBE_PATH are set (laptop, or the cloud container with
/usr/bin/ffmpeg) and are skipped otherwise."""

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

from backend import brain, main, studio  # noqa: E402
from backend.test_brain import CONTEXT, ctx, ollama_reply  # noqa: E402


def clip(**fields):
    base = {"asset_id": "a" * 32, "start_seconds": 0, "end_seconds": 4}
    return studio.ExportClip(**{**base, **fields})


class SpeedFilterTests(unittest.TestCase):
    def test_length_follows_speed(self):
        self.assertEqual(clip().length, 4)
        self.assertEqual(clip(speed=0.5).length, 8)
        self.assertEqual(clip(speed=2).length, 2)
        self.assertEqual(clip(speed=4, start_seconds=1, end_seconds=3).length, 0.5)

    def test_speed_limits(self):
        for bad in (0, 0.1, 4.5, -1):
            with self.subTest(speed=bad), self.assertRaises(ValueError):
                clip(speed=bad)

    def test_atempo_chain_stays_in_safe_range(self):
        self.assertEqual(studio.atempo_chain(1), [])
        self.assertEqual(studio.atempo_chain(0.5), ["atempo=0.5"])
        self.assertEqual(studio.atempo_chain(0.25), ["atempo=0.5", "atempo=0.5"])
        self.assertEqual(studio.atempo_chain(4), ["atempo=2.0", "atempo=2"])
        self.assertEqual(studio.atempo_chain(3), ["atempo=2.0", "atempo=1.5"])
        for speed in (0.25, 0.3, 0.75, 1.5, 2.5, 4):
            product = 1.0
            for part in studio.atempo_chain(speed):
                value = float(part.split("=")[1])
                self.assertTrue(0.5 <= value <= 2.0, part)
                product *= value
            self.assertAlmostEqual(product, speed, places=5)

    def test_video_filter_order(self):
        video = studio.clip_video_filter(studio.ExportSettings(), 8, 0, 1, speed=0.5, reverse=True)
        parts = video.split(",")
        self.assertLess(parts.index("reverse"), parts.index("setpts=(PTS-STARTPTS)/0.5"))
        # Fades are in movie time, after the speed change.
        self.assertIn("fade=t=out:st=7.000:d=1.000", video)
        self.assertLess(video.index("setpts"), video.index("fade=t=out"))
        plain = studio.clip_video_filter(studio.ExportSettings(), 4, 0, 0)
        self.assertNotIn("setpts", plain)
        self.assertNotIn("reverse", plain)

    def test_audio_filter_reverses_and_changes_tempo(self):
        audio = studio.clip_audio_filter(clip(speed=2, reverse=True), 2, 0, 0.5)
        self.assertLess(audio.index("areverse"), audio.index("atempo=2"))
        self.assertIn("afade=t=out:st=1.500", audio)
        self.assertNotIn("atempo", studio.clip_audio_filter(clip(), 4, 0, 0))

    def test_movie_length_and_crossfades_use_speed(self):
        clips = [clip(speed=0.5, transition="crossfade", transition_seconds=1), clip(speed=2)]
        # 8 s + 2 s, crossfade limited to 45% of the shorter (2 s) clip = 0.9 s.
        self.assertEqual(studio.crossfade_lengths(clips), [0.9])
        self.assertAlmostEqual(studio.movie_duration(clips), 9.1)

    def test_fades_are_clamped_to_the_sped_up_length(self):
        fades = studio.effective_fades([clip(speed=4, fade_in_seconds=2, fade_out_seconds=2)])
        self.assertAlmostEqual(sum(fades[0]), 1.0, places=2)

    def test_subtitle_audio_matches_export_speed(self):
        args = studio.transcription_audio_args(
            [
                {"start_seconds": 1, "end_seconds": 3, "speed": 0.5, "reverse": True,
                 "has_audio": True, "source_path": "a.mp4"},
                {"start_seconds": 0, "end_seconds": 2, "has_audio": False},
            ],
            [0.0],
            "speech.wav",
        )
        graph = args[args.index("-filter_complex") + 1]
        self.assertIn("areverse,atempo=0.5,apad,atrim=0:4.000000", graph)
        self.assertIn("atrim=0:2.000000", graph)
        self.assertEqual(args[args.index("-i") - 1], "2.000000")  # reads 2 source seconds

    def test_export_rejects_long_reverse(self):
        client = TestClient(main.app)
        asset = main.MediaAsset.model_validate({
            "id": "a" * 32, "filename": "long.mp4", "file_size_bytes": 1, "duration_seconds": 60,
            "width": 640, "height": 360, "frame_rate": 25, "video_codec": "h264", "audio_codec": "aac",
            "thumbnail_url": "/x", "created_at": "2026-11-27T00:00:00Z",
        })
        with patch.object(main, "_load_export_source", return_value=(asset, Path("long.mp4"))):
            response = client.post("/exports", json={"clips": [
                {"asset_id": "a" * 32, "start_seconds": 0, "end_seconds": 30, "reverse": True},
            ]})
        self.assertEqual(response.status_code, 422)
        self.assertIn("up to 20 seconds", response.json()["detail"])


class SpeedBrainTests(unittest.TestCase):
    def check(self, **fields):
        return brain.validate_action(brain.BrainAction(action="set_speed", **fields), ctx())

    def test_valid_speed_actions(self):
        self.assertEqual(self.check(clip=2, speed=0.5).speed, 0.5)
        self.assertTrue(self.check(clip=1, reverse=True).reverse)
        self.assertEqual(self.check(speed=2).clip, None)  # every clip

    def test_problems_become_questions(self):
        self.assertEqual(self.check(clip=2).action, "clarify")  # no speed, no reverse
        self.assertEqual(self.check(clip=9, speed=2).action, "clarify")
        self.assertIn("0.25x", self.check(clip=1, speed=10).question)
        empty = brain.validate_action(brain.BrainAction(action="set_speed", speed=2), brain.BrainContext())
        self.assertIn("empty", empty.question)

    def test_long_clip_cannot_be_reversed(self):
        long = brain.BrainContext.model_validate({
            **CONTEXT,
            "timeline": [{"position": 1, "filename": "beach.mp4", "start_seconds": 0, "end_seconds": 30,
                          "source_duration_seconds": 30}],
        })
        result = brain.validate_action(brain.BrainAction(action="set_speed", clip=1, reverse=True), long)
        self.assertEqual(result.action, "clarify")
        self.assertIn("Trim it first", result.question)

    def test_movie_length_includes_speed(self):
        slow = brain.BrainContext.model_validate({
            **CONTEXT,
            "timeline": [{"position": 1, "filename": "beach.mp4", "start_seconds": 0, "end_seconds": 4, "speed": 0.5}],
        })
        self.assertEqual(slow.movie_seconds, 8)
        title = brain.validate_action(brain.BrainAction(action="add_title", text="End", placement="end"), slow)
        self.assertEqual(title.at, 5)

    def test_action_and_examples_in_prompt(self):
        self.assertIn("set_speed", brain.SYSTEM_PROMPT)
        self.assertIn('"reverse": true', brain.SYSTEM_PROMPT)

    def interpret(self, text, actions):
        with patch("backend.brain.httpx.post", return_value=ollama_reply(actions)):
            return brain.interpret(brain.InterpretRequest(text=text, context=ctx()))["actions"]

    def test_sentence_repairs(self):
        cases = [
            # (sentence, what a small model might return, expected)
            ("make the second clip slow motion", [{"action": "set_speed"}],
             {"action": "set_speed", "clip": 2, "speed": 0.5}),
            ("speed up the first clip 2x", [{"action": "set_speed", "clip": 1}],
             {"action": "set_speed", "clip": 1, "speed": 2.0}),
            ("play the last clip in reverse", [{"action": "set_speed", "clip": 3, "speed": 1}],
             {"action": "set_speed", "clip": 3, "speed": 1.0, "reverse": True}),
            ("clip 1 at 50% speed", [{"action": "set_speed", "clip": 1, "speed": 50}],
             {"action": "set_speed", "clip": 1, "speed": 0.5}),
            ("slow clip 2 down 2x", [{"action": "set_speed", "clip": 2, "speed": 2}],
             {"action": "set_speed", "clip": 2, "speed": 0.5}),
            ("fast forward through clip 2", [{"action": "set_speed", "clip": 2}],
             {"action": "set_speed", "clip": 2, "speed": 2.0}),
        ]
        for text, reply, expected in cases:
            with self.subTest(text=text):
                self.assertEqual(self.interpret(text, reply), [expected])

    def test_context_sends_speed_to_the_ai(self):
        context = brain.BrainContext.model_validate({
            **CONTEXT,
            "timeline": [{"position": 1, "filename": "beach.mp4", "end_seconds": 4, "speed": 2, "reversed": True}],
        })
        sequence = json.loads(brain._context_text(context))["sequence"]
        self.assertEqual(sequence[0]["speed"], 2)
        self.assertTrue(sequence[0]["reversed"])


FFMPEG = os.getenv("FFMPEG_PATH", "")
FFPROBE = os.getenv("FFPROBE_PATH", "")


@unittest.skipUnless(FFMPEG and FFPROBE and Path(FFMPEG).is_file(), "needs real FFmpeg")
class RealSpeedExportTests(unittest.TestCase):
    """Real FFmpeg: slow motion, fast forward and reverse change length and order."""

    @classmethod
    def setUpClass(cls):
        cls.directory = Path(tempfile.mkdtemp())
        cls.env = patch.dict(os.environ, {"MOVIE_MEDIA_DIR": str(cls.directory / "media")})
        cls.env.start()
        cls.client = TestClient(main.app)
        encoder = main._verify_export_encoders(Path(FFMPEG))
        source = cls.directory / "ramp.mp4"
        # Picture gets brighter every second (dark at the start, bright at
        # the end) with a tone, so reverse can be checked by brightness.
        subprocess.run(
            [FFMPEG, "-y", "-loglevel", "error",
             "-f", "lavfi", "-i", "color=c=black:s=320x180:r=25:d=4,format=gray,geq=lum='min(255,20+T*55)'",
             "-f", "lavfi", "-i", "sine=frequency=440:d=4",
             "-c:v", encoder, "-pix_fmt", "yuv420p", "-c:a", "aac", "-shortest", str(source)],
            check=True,
        )
        with open(source, "rb") as handle:
            response = cls.client.post("/media", files={"file": ("ramp.mp4", handle, "video/mp4")})
        assert response.status_code == 201, response.text
        cls.asset_id = response.json()["id"]

    @classmethod
    def tearDownClass(cls):
        cls.env.stop()
        shutil.rmtree(cls.directory, ignore_errors=True)

    def export(self, **clip_fields):
        body = {"clips": [{"asset_id": self.asset_id, "start_seconds": 0, "end_seconds": 4, **clip_fields}]}
        response = self.client.post("/exports", json=body)
        self.assertEqual(response.status_code, 202, response.text)
        job_id = response.json()["id"]
        for _ in range(240):
            job = self.client.get(f"/exports/{job_id}").json()
            if job["status"] in ("completed", "failed"):
                break
            time.sleep(0.5)
        self.assertEqual(job["status"], "completed", job.get("error_message"))
        path = self.directory / f"{job_id}.mp4"
        path.write_bytes(self.client.get(f"/exports/{job_id}/download").content)
        return job, path

    def duration(self, path):
        result = subprocess.run(
            [FFPROBE, "-v", "error", "-show_entries", "stream=codec_type,duration", "-of", "json", str(path)],
            capture_output=True, text=True, check=True)
        return {s["codec_type"]: float(s["duration"]) for s in json.loads(result.stdout)["streams"]}

    def brightness(self, path, at):
        frame = subprocess.run(
            [FFMPEG, "-v", "error", "-ss", f"{at}", "-i", str(path), "-frames:v", "1",
             "-vf", "scale=32:18,format=gray", "-f", "rawvideo", "-"],
            capture_output=True, check=True).stdout
        return sum(frame) / len(frame)

    def test_slow_motion_doubles_the_length(self):
        job, path = self.export(speed=0.5)
        self.assertAlmostEqual(job["duration_seconds"], 8, delta=0.3)
        streams = self.duration(path)
        self.assertAlmostEqual(streams["video"], 8, delta=0.3)
        self.assertAlmostEqual(streams["audio"], 8, delta=0.3)

    def test_fast_forward_halves_the_length(self):
        job, path = self.export(speed=2)
        self.assertAlmostEqual(job["duration_seconds"], 2, delta=0.3)
        self.assertAlmostEqual(self.duration(path)["audio"], 2, delta=0.3)

    def test_reverse_plays_backwards(self):
        _, forward = self.export()
        job, backward = self.export(reverse=True)
        self.assertAlmostEqual(job["duration_seconds"], 4, delta=0.3)
        self.assertLess(self.brightness(forward, 0.2), self.brightness(forward, 3.6))
        self.assertGreater(self.brightness(backward, 0.2), self.brightness(backward, 3.6))


if __name__ == "__main__":
    unittest.main()
