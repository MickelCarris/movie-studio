import os
import sys
import tempfile
import unittest
import uuid
from datetime import datetime, timezone
from pathlib import Path
from unittest.mock import patch

os.environ.setdefault("GEMINI_API_KEY", "unit-test-key")

from fastapi.testclient import TestClient

from backend import main


class ExportEndpointTests(unittest.TestCase):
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
        self.assets = [self._create_asset(), self._create_asset()]

    def _create_asset(self):
        asset_id = uuid.uuid4().hex
        asset_directory = self.media_root / asset_id
        asset_directory.mkdir(parents=True)
        asset = main.MediaAsset(
            id=asset_id,
            filename=f"{asset_id}.mp4",
            file_size_bytes=10,
            duration_seconds=5,
            width=1280,
            height=720,
            frame_rate=24,
            video_codec="h264",
            audio_codec="aac",
            thumbnail_url=f"/media/{asset_id}/thumbnail",
            created_at=datetime.now(timezone.utc),
        )
        (asset_directory / "metadata.json").write_text(
            asset.model_dump_json(),
            encoding="utf-8",
        )
        (asset_directory / "original.mp4").write_bytes(b"test-video")
        return asset

    def _valid_request(self):
        return {
            "clips": [
                {
                    "asset_id": self.assets[0].id,
                    "start_seconds": 0.5,
                    "end_seconds": 2.5,
                },
                {
                    "asset_id": self.assets[1].id,
                    "start_seconds": 1,
                    "end_seconds": 4,
                },
            ]
        }

    def test_rejects_invalid_asset_id(self):
        response = self.client.post(
            "/exports",
            json={
                "clips": [
                    {
                        "asset_id": "../outside",
                        "start_seconds": 0,
                        "end_seconds": 1,
                    }
                ]
            },
        )

        self.assertEqual(response.status_code, 422)
        self.assertFalse((self.media_root / "exports").exists())

    def test_rejects_trim_ranges_outside_media_duration(self):
        response = self.client.post(
            "/exports",
            json={
                "clips": [
                    {
                        "asset_id": self.assets[0].id,
                        "start_seconds": 2,
                        "end_seconds": 5.1,
                    }
                ]
            },
        )

        self.assertEqual(response.status_code, 422)
        self.assertFalse((self.media_root / "exports").exists())

    def test_rejects_empty_or_reversed_trim_ranges(self):
        response = self.client.post(
            "/exports",
            json={
                "clips": [
                    {
                        "asset_id": self.assets[0].id,
                        "start_seconds": 2,
                        "end_seconds": 2,
                    }
                ]
            },
        )

        self.assertEqual(response.status_code, 422)

    def test_rejects_export_when_required_encoders_are_missing(self):
        with patch.object(
            main,
            "_verify_export_encoders",
            side_effect=main.MediaEngineUnavailable,
        ):
            response = self.client.post("/exports", json=self._valid_request())

        self.assertEqual(response.status_code, 503)
        self.assertFalse((self.media_root / "exports").exists())

    def test_creates_persistent_job_with_clip_order_and_status_routes(self):
        def finish_test_job(job_id, _clips, _duration):
            main._update_export_job(
                main._export_job_path(job_id),
                status="failed",
                error_message="Test worker stopped before rendering.",
            )
            main.EXPORT_LOCK.release()

        with patch.object(main, "_verify_export_encoders"), patch.object(
            main,
            "_run_export_job",
            side_effect=finish_test_job,
        ):
            response = self.client.post("/exports", json=self._valid_request())

        self.assertEqual(response.status_code, 202)
        job = response.json()
        self.assertEqual(job["status"], "queued")
        self.assertEqual(job["progress_percent"], 0)
        stored_job = self.client.get(f"/exports/{job['id']}")
        self.assertEqual(stored_job.status_code, 200)
        self.assertEqual(stored_job.json()["status"], "failed")

        jobs = self.client.get("/exports")
        self.assertEqual(jobs.status_code, 200)
        self.assertEqual([entry["id"] for entry in jobs.json()], [job["id"]])

    def test_download_rejects_incomplete_export(self):
        def finish_test_job(job_id, _clips, _duration):
            main._update_export_job(
                main._export_job_path(job_id),
                status="failed",
                error_message="Test worker stopped before rendering.",
            )
            main.EXPORT_LOCK.release()

        with patch.object(main, "_verify_export_encoders"), patch.object(
            main,
            "_run_export_job",
            side_effect=finish_test_job,
        ):
            response = self.client.post("/exports", json=self._valid_request())

        download = self.client.get(f"/exports/{response.json()['id']}/download")
        self.assertEqual(download.status_code, 409)


if __name__ == "__main__":
    unittest.main()
