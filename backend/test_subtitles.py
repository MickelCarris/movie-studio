"""Subtitles: SRT parsing/writing, the soundtrack command, and real runs of
whisper.cpp and the burn-in when the tools are installed (skipped if not)."""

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

SRT = """1
00:00:00,000 --> 00:00:03,200
 The lost dog ran across the beach.

2
00:00:03,200 --> 00:00:05,920
 Then he found his way home.

3
00:00:06,000 --> 00:00:07,000
[BLANK_AUDIO]
"""


class SrtTests(unittest.TestCase):
    def test_parse_skips_blank_audio_and_round_trips(self):
        cues = studio.parse_srt(SRT)
        self.assertEqual([c.text for c in cues], ["The lost dog ran across the beach.", "Then he found his way home."])
        self.assertEqual((cues[1].start_seconds, cues[1].end_seconds), (3.2, 5.92))
        again = studio.parse_srt(studio.to_srt(cues))
        self.assertEqual(again, cues)

    def test_to_srt_sorts_and_formats_hours(self):
        cues = [
            studio.SubtitleCue(start_seconds=3725.5, end_seconds=3726, text="late"),
            studio.SubtitleCue(start_seconds=1, end_seconds=2, text="early"),
        ]
        text = studio.to_srt(cues)
        self.assertTrue(text.startswith("1\n00:00:01,000 --> 00:00:02,000\nearly"))
        self.assertIn("01:02:05,500 --> 01:02:06,000", text)

    def test_soundtrack_matches_export_timing(self):
        clips = [
            {"source_path": "a.mp4", "start_seconds": 1, "end_seconds": 4, "has_audio": True},
            {"source_path": "b.mp4", "start_seconds": 0, "end_seconds": 2, "has_audio": False},
            {"source_path": "a.mp4", "start_seconds": 0, "end_seconds": 3, "has_audio": True},
        ]
        args = studio.transcription_audio_args(clips, [1.0, 0.0], "speech.wav")
        graph = args[args.index("-filter_complex") + 1]
        self.assertIn("acrossfade=d=1.000", graph)
        self.assertIn("concat=n=2:v=0:a=1", graph)
        self.assertIn("anullsrc", " ".join(args))
        self.assertEqual(args[-1], "speech.wav")

    def test_srt_download(self):
        client = TestClient(main.app)
        created = client.post("/subtitles/srt", json={"cues": [{"start_seconds": 0, "end_seconds": 2, "text": "Hello"}]})
        self.assertEqual(created.status_code, 201)
        download = client.get(created.json()["download_url"])
        self.assertEqual(download.status_code, 200)
        self.assertIn("00:00:00,000 --> 00:00:02,000\nHello", download.text.replace("\r\n", "\n"))
        self.assertEqual(client.get("/subtitles/srt/../x").status_code, 404)

    def test_transcribe_without_whisper_says_how_to_set_it_up(self):
        with patch.object(studio, "whisper_paths", return_value=None):
            response = TestClient(main.app).post(
                "/subtitles/transcribe", json={"clips": [{"asset_id": "a" * 32, "start_seconds": 0, "end_seconds": 1}]}
            )
        self.assertEqual(response.status_code, 503)
        self.assertIn("WHISPER_CLI_PATH", response.json()["detail"])


FFMPEG = os.getenv("FFMPEG_PATH", "")


def _h264() -> str:
    """libopenh264 on the laptop, libx264 on Linux builds (cloud container)."""
    try:
        return main._verify_export_encoders(Path(FFMPEG))
    except Exception:
        return "libopenh264"



def _speech_wav(path: Path) -> bool:
    """Make a spoken sentence with Windows' built-in voice (no download)."""
    if os.name != "nt":
        return False
    script = (
        "Add-Type -AssemblyName System.Speech; $s = New-Object System.Speech.Synthesis.SpeechSynthesizer; "
        f"$s.SetOutputToWaveFile('{path}'); $s.Speak('The lost dog ran across the beach.'); $s.Dispose()"
    )
    result = subprocess.run(["powershell", "-NoProfile", "-Command", script], capture_output=True, timeout=60)
    return result.returncode == 0 and path.is_file() and path.stat().st_size > 1000


@unittest.skipUnless(FFMPEG and Path(FFMPEG).is_file() and studio.whisper_paths(), "needs FFmpeg and whisper.cpp")
class RealSubtitleTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.directory = Path(tempfile.mkdtemp())
        cls.env = patch.dict(os.environ, {"MOVIE_MEDIA_DIR": str(cls.directory / "media")})
        cls.env.start()
        cls.client = TestClient(main.app)
        wav = cls.directory / "speech.wav"
        if not _speech_wav(wav):
            raise unittest.SkipTest("Windows speech voice not available")
        video = cls.directory / "talk.mp4"
        subprocess.run(
            [FFMPEG, "-y", "-loglevel", "error", "-f", "lavfi", "-i", "color=c=0x224466:size=640x360:rate=25",
             "-i", str(wav), "-shortest", "-c:v", _h264(), "-c:a", "aac", "-pix_fmt", "yuv420p", str(video)],
            check=True,
        )
        with open(video, "rb") as handle:
            response = cls.client.post("/media", files={"file": ("talk.mp4", handle, "video/mp4")})
        assert response.status_code == 201, response.text
        cls.asset = response.json()

    @classmethod
    def tearDownClass(cls):
        cls.env.stop()
        shutil.rmtree(cls.directory, ignore_errors=True)

    def clip(self):
        return {"asset_id": self.asset["id"], "start_seconds": 0, "end_seconds": self.asset["duration_seconds"]}

    def test_whisper_hears_the_sentence(self):
        response = self.client.post("/subtitles/transcribe", json={"clips": [self.clip()], "language": "en"})
        self.assertEqual(response.status_code, 200, response.text)
        words = " ".join(c["text"] for c in response.json()["cues"]).lower()
        self.assertIn("lost dog", words)
        self.assertIn("beach", words)

    def _export_frame(self, subtitles):
        body = {"clips": [self.clip()], "subtitles": subtitles}
        job_id = self.client.post("/exports", json=body).json()["id"]
        for _ in range(240):
            job = self.client.get(f"/exports/{job_id}").json()
            if job["status"] in ("completed", "failed"):
                break
            time.sleep(0.5)
        self.assertEqual(job["status"], "completed", job.get("error_message"))
        out = self.directory / f"{job_id}.mp4"
        out.write_bytes(self.client.get(f"/exports/{job_id}/download").content)
        # Bottom fifth of the frame at 1 second, as raw grey pixels.
        frame = subprocess.run(
            [FFMPEG, "-loglevel", "error", "-ss", "1", "-i", str(out), "-frames:v", "1",
             "-vf", "crop=iw:ih/5:0:ih*4/5,scale=320:36", "-f", "rawvideo", "-pix_fmt", "gray", "-"],
            capture_output=True, check=True,
        ).stdout
        return frame

    def test_burned_in_subtitles_change_the_picture(self):
        plain = self._export_frame([])
        with_subs = self._export_frame([{"start_seconds": 0, "end_seconds": 3, "text": "The lost dog"}])
        self.assertEqual(len(plain), len(with_subs))
        difference = sum(abs(a - b) for a, b in zip(plain, with_subs)) / len(plain)
        self.assertGreater(difference, 3, "subtitle text should be visible at the bottom")


if __name__ == "__main__":
    unittest.main()
