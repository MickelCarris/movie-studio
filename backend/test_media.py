import json
import os
import sys
import tempfile
import unittest
from pathlib import Path
from subprocess import CompletedProcess
from unittest.mock import patch

os.environ.setdefault("GEMINI_API_KEY", "unit-test-key")

from fastapi.testclient import TestClient

from backend import main


class MediaEndpointTests(unittest.TestCase):
    def setUp(self):
        self.temporary_directory = tempfile.TemporaryDirectory()
        self.addCleanup(self.temporary_directory.cleanup)
        self.media_root = Path(self.temporary_directory.name) / "media"
        self.environment_patch = patch.dict(
            os.environ,
            {
                "MOVIE_MEDIA_DIR": str(self.media_root),
                "FFPROBE_PATH": sys.executable,
                "FFMPEG_PATH": sys.executable,
            },
        )
        self.environment_patch.start()
        self.addCleanup(self.environment_patch.stop)
        self.client = TestClient(main.app)

    @staticmethod
    def _successful_media_tool(command, **_kwargs):
        if "-show_entries" in command:
            return CompletedProcess(
                command,
                0,
                stdout=json.dumps(
                    {
                        "format": {"duration": "5.0"},
                        "streams": [
                            {
                                "codec_type": "video",
                                "codec_name": "h264",
                                "width": 1280,
                                "height": 720,
                                "avg_frame_rate": "24/1",
                                "r_frame_rate": "24/1",
                            },
                            {"codec_type": "audio", "codec_name": "aac"},
                        ],
                    }
                ),
                stderr="",
            )

        Path(command[-1]).write_bytes(b"test-thumbnail")
        return CompletedProcess(command, 0, stdout="", stderr="")

    @patch("backend.main.subprocess.run")
    def test_upload_persists_safe_asset_metadata_and_thumbnail(self, run_tool):
        run_tool.side_effect = self._successful_media_tool

        response = self.client.post(
            "/media",
            files={"file": ("..\\outside.mp4", b"video-data", "video/mp4")},
        )

        self.assertEqual(response.status_code, 201)
        asset = response.json()
        self.assertEqual(asset["filename"], "outside.mp4")
        self.assertEqual(asset["file_size_bytes"], len(b"video-data"))
        self.assertEqual(asset["duration_seconds"], 5.0)
        self.assertEqual(asset["width"], 1280)
        self.assertEqual(asset["height"], 720)
        self.assertEqual(asset["frame_rate"], 24.0)
        self.assertEqual(asset["video_codec"], "h264")
        self.assertEqual(asset["audio_codec"], "aac")
        self.assertRegex(asset["id"], r"^[0-9a-f]{32}$")
        self.assertEqual(
            asset["thumbnail_url"],
            f"/media/{asset['id']}/thumbnail",
        )

        stored_video = self.media_root / asset["id"] / "original.mp4"
        self.assertTrue(stored_video.is_file())
        self.assertEqual(stored_video.read_bytes(), b"video-data")
        self.assertFalse((Path(self.temporary_directory.name) / "outside.mp4").exists())

        listed_assets = self.client.get("/media")
        self.assertEqual(listed_assets.status_code, 200)
        self.assertEqual(listed_assets.json(), [asset])

        thumbnail = self.client.get(asset["thumbnail_url"])
        self.assertEqual(thumbnail.status_code, 200)
        self.assertEqual(thumbnail.content, b"test-thumbnail")
        self.assertEqual(thumbnail.headers["content-type"], "image/jpeg")

    @patch("backend.main.subprocess.run")
    def test_rejects_unsupported_file_type_before_running_media_tools(
        self, run_tool
    ):
        response = self.client.post(
            "/media",
            files={"file": ("document.txt", b"not-video", "text/plain")},
        )

        self.assertEqual(response.status_code, 415)
        run_tool.assert_not_called()
        self.assertFalse(self.media_root.exists())

    def test_missing_media_engine_returns_safe_error_and_stores_nothing(self):
        with patch.dict(
            os.environ,
            {"FFPROBE_PATH": str(self.media_root / "missing-ffprobe.exe")},
        ):
            response = self.client.post(
                "/media",
                files={"file": ("clip.mp4", b"video-data", "video/mp4")},
            )

        self.assertEqual(response.status_code, 503)
        self.assertNotIn(str(self.media_root), response.text)
        self.assertFalse(self.media_root.exists())

    def test_rejects_upload_over_configured_limit(self):
        with patch.object(main, "MAX_MEDIA_FILE_BYTES", 4):
            response = self.client.post(
                "/media",
                files={"file": ("clip.mp4", b"12345", "video/mp4")},
            )

        self.assertEqual(response.status_code, 413)
        self.assertEqual(list(self.media_root.iterdir()), [])

    def test_request_body_limit_rejects_before_form_parsing(self):
        with patch.object(main, "MAX_MEDIA_FILE_BYTES", 4), patch.object(
            main, "MAX_MULTIPART_OVERHEAD_BYTES", 0
        ):
            response = self.client.post(
                "/media",
                files={"file": ("clip.mp4", b"video-data", "video/mp4")},
                headers={"Origin": "http://localhost:5173"},
            )

        self.assertEqual(response.status_code, 413)
        self.assertEqual(
            response.headers.get("access-control-allow-origin"),
            "http://localhost:5173",
        )
        self.assertFalse(self.media_root.exists())

    @patch("backend.main.subprocess.run")
    def test_invalid_video_is_rejected_and_temporary_files_are_removed(
        self, run_tool
    ):
        run_tool.return_value = CompletedProcess(
            [], 1, stdout="", stderr="untrusted parser detail"
        )

        response = self.client.post(
            "/media",
            files={"file": ("clip.mp4", b"not-a-video", "video/mp4")},
        )

        self.assertEqual(response.status_code, 422)
        self.assertNotIn("untrusted parser detail", response.text)
        self.assertEqual(list(self.media_root.iterdir()), [])

    def test_thumbnail_route_rejects_invalid_asset_id(self):
        response = self.client.get("/media/../../outside/thumbnail")

        self.assertEqual(response.status_code, 404)

    def test_cors_allows_local_frontends_but_not_arbitrary_origins(self):
        local_response = self.client.get(
            "/media",
            headers={"Origin": "http://localhost:5173"},
        )
        external_response = self.client.get(
            "/media",
            headers={"Origin": "http://example.invalid"},
        )

        self.assertEqual(
            local_response.headers.get("access-control-allow-origin"),
            "http://localhost:5173",
        )
        self.assertNotIn(
            "access-control-allow-origin",
            external_response.headers,
        )


class AutoEditAnalysisEndpointTests(unittest.TestCase):
    def setUp(self):
        self.temporary_directory = tempfile.TemporaryDirectory()
        self.addCleanup(self.temporary_directory.cleanup)
        self.media_root = Path(self.temporary_directory.name) / "media"
        self.environment_patch = patch.dict(
            os.environ,
            {
                "MOVIE_MEDIA_DIR": str(self.media_root),
                "FFPROBE_PATH": sys.executable,
                "FFMPEG_PATH": sys.executable,
            },
        )
        self.environment_patch.start()
        self.addCleanup(self.environment_patch.stop)
        self.client = TestClient(main.app)

    def _make_asset_directory(self, asset_id: str, filename: str = "clip.mp4"):
        asset_directory = Path(self.temporary_directory.name) / "media" / asset_id
        asset_directory.mkdir(parents=True, exist_ok=True)
        (asset_directory / f"original{Path(filename).suffix}").write_bytes(
            b"fake-video-data"
        )
        metadata = {
            "id": asset_id,
            "filename": filename,
            "file_size_bytes": 1024,
            "duration_seconds": 10.0,
            "width": 1280,
            "height": 720,
            "frame_rate": 24.0,
            "video_codec": "h264",
            "audio_codec": "aac",
            "thumbnail_url": f"/media/{asset_id}/thumbnail",
            "created_at": "2026-01-01T00:00:00+00:00",
        }
        (asset_directory / "metadata.json").write_text(json.dumps(metadata))
        return asset_id

    @patch("backend.main._sample_frame_metrics")
    def test_analyze_returns_scored_segments(self, sample_mock):
        asset_id = self._make_asset_directory("a" * 32, "first.mp4")
        sample_mock.return_value = [
            (0.6, 0.1),
            (0.7, 0.2),
            (0.5, 0.05),
            (0.8, 0.3),
        ]

        response = self.client.get(f"/media/{asset_id}/analyze?style=cinematic")

        self.assertEqual(response.status_code, 200)
        data = response.json()
        self.assertEqual(data["asset_id"], asset_id)
        self.assertEqual(data["duration_seconds"], 10.0)
        self.assertGreater(len(data["segments"]), 0)
        for segment in data["segments"]:
            self.assertIn("start_seconds", segment)
            self.assertIn("end_seconds", segment)
            self.assertIn("brightness", segment)
            self.assertIn("motion", segment)
            self.assertIn("score", segment)
            self.assertIn("reason", segment)
            self.assertGreaterEqual(segment["score"], 0.0)
            self.assertLessEqual(segment["score"], 1.0)

    @patch("backend.main._sample_frame_metrics")
    def test_analyze_applies_style_weighting(self, sample_mock):
        asset_id = self._make_asset_directory("b" * 32, "second.mp4")
        sample_mock.return_value = [(0.6, 0.1)] * 4

        cinematic_response = self.client.get(
            f"/media/{asset_id}/analyze?style=cinematic"
        )
        fast_response = self.client.get(
            f"/media/{asset_id}/analyze?style=fast-paced"
        )

        self.assertEqual(cinematic_response.status_code, 200)
        self.assertEqual(fast_response.status_code, 200)
        cinematic_score = cinematic_response.json()["segments"][0]["score"]
        fast_score = fast_response.json()["segments"][0]["score"]
        self.assertIsInstance(cinematic_score, float)
        self.assertIsInstance(fast_score, float)

    def test_analyze_rejects_invalid_style(self):
        asset_id = self._make_asset_directory("c" * 32, "third.mp4")
        response = self.client.get(
            f"/media/{asset_id}/analyze?style=not-a-style"
        )
        self.assertEqual(response.status_code, 422)

    def test_analyze_rejects_missing_asset(self):
        response = self.client.get("/media/" + "0" * 32 + "/analyze")
        self.assertEqual(response.status_code, 404)

    @patch("backend.main._sample_frame_metrics")
    def test_analyze_handles_analysis_failure(self, sample_mock):
        asset_id = self._make_asset_directory("d" * 32, "fourth.mp4")
        sample_mock.side_effect = main.MediaProcessingTimeout

        response = self.client.get(f"/media/{asset_id}/analyze")
        self.assertEqual(response.status_code, 504)


if __name__ == "__main__":
    unittest.main()
