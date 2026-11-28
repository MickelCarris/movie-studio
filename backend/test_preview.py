"""Low-res preview proxies for the editor's live preview player.

The argument tests are pure. The real-FFmpeg tests run when FFMPEG_PATH and
FFPROBE_PATH are set and are skipped otherwise."""

import json
import os
import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

from fastapi.testclient import TestClient

os.environ.setdefault("GEMINI_API_KEY", "unit-test-key")

from backend import main, studio  # noqa: E402


class ProxyArgsTests(unittest.TestCase):
    def test_small_light_h264(self):
        args = studio.proxy_args("in.mp4", "out.mp4", "libx264", has_audio=True)
        joined = " ".join(args)
        self.assertIn("scale=640:640:force_original_aspect_ratio=decrease", joined)
        self.assertIn("fps=15", joined)
        self.assertIn("-tune fastdecode", joined)
        self.assertIn("-g 15", joined)
        self.assertIn("-ac 1", joined)
        self.assertNotIn("reverse", joined)
        self.assertEqual(args[-1], "out.mp4")

    def test_openh264_uses_a_bitrate(self):
        args = studio.proxy_args("in.mp4", "out.mp4", "libopenh264", has_audio=False)
        self.assertIn("libopenh264", args)
        self.assertIn("600k", args)
        self.assertIn("-an", args)
        self.assertNotIn("-tune", args)

    def test_reversed_proxy(self):
        joined = " ".join(studio.proxy_args("in.mp4", "out.mp4", "libx264", has_audio=True, reverse=True))
        self.assertIn("format=yuv420p,reverse", joined)
        self.assertIn("aresample=44100,areverse", joined)


class ProxyEndpointTests(unittest.TestCase):
    def setUp(self):
        self.directory = Path(tempfile.mkdtemp())
        self.env = patch.dict(os.environ, {"MOVIE_MEDIA_DIR": str(self.directory)})
        self.env.start()
        self.client = TestClient(main.app)

    def tearDown(self):
        self.env.stop()
        shutil.rmtree(self.directory, ignore_errors=True)

    def test_unknown_or_unmade_proxy_is_404(self):
        self.assertEqual(self.client.get("/media/not-an-id/proxy.mp4").status_code, 404)
        self.assertEqual(self.client.get(f"/media/{'a' * 32}/proxy.mp4").status_code, 404)
        self.assertEqual(self.client.post(f"/media/{'a' * 32}/proxy").status_code, 404)

    def test_long_video_has_no_reversed_preview(self):
        asset = main.MediaAsset.model_validate({
            "id": "a" * 32, "filename": "long.mp4", "file_size_bytes": 1, "duration_seconds": 120,
            "width": 640, "height": 360, "frame_rate": 25, "video_codec": "h264", "audio_codec": None,
            "thumbnail_url": "/x", "created_at": "2026-11-27T00:00:00Z",
        })
        with patch.object(main, "_load_export_source", return_value=(asset, Path("long.mp4"))):
            response = self.client.post(f"/media/{'a' * 32}/proxy?reverse=true")
        self.assertEqual(response.status_code, 422)
        self.assertIn("export still reverses", response.json()["detail"])

    def test_missing_ffmpeg_is_reported(self):
        asset = main.MediaAsset.model_validate({
            "id": "a" * 32, "filename": "a.mp4", "file_size_bytes": 1, "duration_seconds": 5,
            "width": 640, "height": 360, "frame_rate": 25, "video_codec": "h264", "audio_codec": None,
            "thumbnail_url": "/x", "created_at": "2026-11-27T00:00:00Z",
        })
        with patch.object(main, "_load_export_source", return_value=(asset, Path("a.mp4"))), \
                patch.dict(os.environ, {"FFMPEG_PATH": ""}):
            response = self.client.post(f"/media/{'a' * 32}/proxy")
        self.assertEqual(response.status_code, 503)


FFMPEG = os.getenv("FFMPEG_PATH", "")
FFPROBE = os.getenv("FFPROBE_PATH", "")


@unittest.skipUnless(FFMPEG and FFPROBE and Path(FFMPEG).is_file(), "needs real FFmpeg")
class RealProxyTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.directory = Path(tempfile.mkdtemp())
        cls.env = patch.dict(os.environ, {"MOVIE_MEDIA_DIR": str(cls.directory / "media")})
        cls.env.start()
        cls.client = TestClient(main.app)
        encoder = main._verify_export_encoders(Path(FFMPEG))
        source = cls.directory / "ramp.mp4"
        # 1280x720, getting brighter each second, with sound.
        subprocess.run(
            [FFMPEG, "-y", "-loglevel", "error",
             "-f", "lavfi", "-i", "color=c=black:s=1280x720:r=30:d=3,format=gray,geq=lum='min(255,20+T*70)'",
             "-f", "lavfi", "-i", "sine=frequency=440:d=3",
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

    def fetch(self, url):
        response = self.client.get(url)
        self.assertEqual(response.status_code, 200)
        path = self.directory / f"proxy-{len(response.content)}.mp4"
        path.write_bytes(response.content)
        return path

    def probe(self, path):
        result = subprocess.run(
            [FFPROBE, "-v", "error", "-show_entries", "stream=codec_type,codec_name,width,height,r_frame_rate,channels",
             "-of", "json", str(path)], capture_output=True, text=True, check=True)
        return {s["codec_type"]: s for s in json.loads(result.stdout)["streams"]}

    def brightness(self, path, at):
        frame = subprocess.run(
            [FFMPEG, "-v", "error", "-ss", f"{at}", "-i", str(path), "-frames:v", "1",
             "-vf", "scale=16:9,format=gray", "-f", "rawvideo", "-"],
            capture_output=True, check=True).stdout
        return sum(frame) / len(frame)

    def test_proxy_is_small_cached_and_seekable(self):
        first = self.client.post(f"/media/{self.asset_id}/proxy")
        self.assertEqual(first.status_code, 200, first.text)
        self.assertFalse(first.json()["cached"])
        again = self.client.post(f"/media/{self.asset_id}/proxy").json()
        self.assertTrue(again["cached"])

        path = self.fetch(first.json()["url"])
        streams = self.probe(path)
        self.assertEqual(streams["video"]["codec_name"], "h264")
        self.assertEqual((streams["video"]["width"], streams["video"]["height"]), (640, 360))
        self.assertEqual(streams["video"]["r_frame_rate"], "15/1")
        self.assertEqual(streams["audio"]["channels"], 1)
        self.assertLess(path.stat().st_size, 400_000)  # 3 s: well under 1 Mbit/s

        partial = self.client.get(first.json()["url"], headers={"Range": "bytes=0-99"})
        self.assertEqual(partial.status_code, 206)  # the browser player can seek
        self.assertEqual(len(partial.content), 100)

    def test_reversed_proxy_runs_backwards(self):
        response = self.client.post(f"/media/{self.asset_id}/proxy?reverse=true")
        self.assertEqual(response.status_code, 200, response.text)
        self.assertIn("reverse=true", response.json()["url"])
        path = self.fetch(response.json()["url"])
        self.assertGreater(self.brightness(path, 0.1), self.brightness(path, 2.7))


if __name__ == "__main__":
    unittest.main()
