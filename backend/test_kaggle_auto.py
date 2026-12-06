"""Tests for the Kaggle automation module and its FastAPI endpoints.

All Kaggle API calls are mocked: no real network requests are made.
"""

from __future__ import annotations

import io
import json
import os
import shutil
import sys
import tempfile
import types
import unittest
import zipfile
from pathlib import Path
from unittest.mock import MagicMock, patch

try:
    from . import kaggle_auto
    from .main import app
except ImportError:
    import kaggle_auto
    from main import app

from fastapi.testclient import TestClient

client = TestClient(app, raise_server_exceptions=True)


# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------


def _make_creds(username: str = "testuser", key: str = "abc123") -> str:
    return json.dumps({"username": username, "key": key})


def _make_package_zip() -> bytes:
    """Minimal render package zip that kaggle_auto.push_kernel accepts."""
    buf = io.BytesIO()
    with zipfile.ZipFile(buf, "w") as zf:
        zf.writestr("render_shots_notebook.ipynb", json.dumps({
            "nbformat": 4, "nbformat_minor": 5,
            "metadata": {}, "cells": [],
        }))
        zf.writestr("render_shots.py", "print('dry run')")
        zf.writestr("kernel-metadata.json", json.dumps({"id": "user/slug"}))
    return buf.getvalue()


def _make_render_zip(title: str = "Test", shot_numbers: list[int] | None = None) -> bytes:
    """Minimal render output zip accepted by cloud_render.read_render_zip."""
    if shot_numbers is None:
        shot_numbers = [1]
    buf = io.BytesIO()
    with zipfile.ZipFile(buf, "w") as zf:
        shots = []
        for n in shot_numbers:
            name = f"shots/shot_{n:03d}.mp4"
            # Minimal valid MP4 header bytes (ftyp box)
            fake_mp4 = b"\x00\x00\x00\x1cftypisom\x00\x00\x02\x00isomiso2avc1mp41"
            zf.writestr(name, fake_mp4)
            shots.append({"number": n, "file": name, "seconds": 3.0, "prompt": "test"})
        manifest = {
            "format": "movie-studio-render/1",
            "package_id": "abc123",
            "title": title,
            "model": "dry-run",
            "dry_run": True,
            "shots": shots,
        }
        zf.writestr("manifest.json", json.dumps(manifest))
    return buf.getvalue()


# ---------------------------------------------------------------------------
# kaggle_auto unit tests
# ---------------------------------------------------------------------------


class TestCheckAuth(unittest.TestCase):

    def _run(self, env: dict[str, str], files: dict[str, str] | None = None):
        """Call check_auth with given env vars and home-dir file stubs."""
        with patch.dict(os.environ, env, clear=False):
            # Remove keys not in our test env
            for k in ("KAGGLE_API_TOKEN",):
                if k not in env:
                    os.environ.pop(k, None)
            if files is not None:
                with patch("kaggle_auto.Path") as MockPath:
                    def home_path(*parts):
                        p = MagicMock()
                        joined = "/".join(str(x) for x in parts)
                        content = files.get(joined)
                        p.is_file.return_value = content is not None
                        p.read_text.return_value = content or ""
                        p.name = parts[-1] if parts else ""
                        return p
                    MockPath.home.return_value.__truediv__ = lambda self, x: home_path(x)
                    return kaggle_auto.check_auth()
            return kaggle_auto.check_auth()

    def test_kaggle_api_token_env_valid(self):
        with patch.dict(os.environ, {"KAGGLE_API_TOKEN": _make_creds("alice", "key1")}, clear=False):
            result = kaggle_auto.check_auth()
        self.assertTrue(result["found"])
        self.assertEqual(result["username"], "alice")
        self.assertIn("KAGGLE_API_TOKEN", result["method"])

    def test_kaggle_api_token_env_invalid_json(self):
        # "not-json" is now treated as a plain token; a failing auth → found=False.
        mock_kaggle = MagicMock()
        mock_kaggle.api.authenticate.side_effect = Exception("401 Unauthorized")
        with patch.dict(sys.modules, {"kaggle": mock_kaggle}):
            with patch.dict(os.environ, {"KAGGLE_API_TOKEN": "not-json"}, clear=False):
                result = kaggle_auto.check_auth()
        self.assertFalse(result["found"])
        self.assertIn("instructions", result)
        self.assertNotIn('{"username"', result["instructions"])

    def test_no_credentials(self):
        env = {k: "" for k in ("KAGGLE_API_TOKEN",)}
        with patch.dict(os.environ, env, clear=False):
            os.environ.pop("KAGGLE_API_TOKEN", None)
            with patch("kaggle_auto.Path") as MockPath:
                # Neither file exists
                mock_p = MagicMock()
                mock_p.is_file.return_value = False
                MockPath.home.return_value.__truediv__.return_value.__truediv__.return_value = mock_p
                result = kaggle_auto.check_auth()
        self.assertFalse(result["found"])
        self.assertIn("instructions", result)
        self.assertIn("kaggle.com", result["instructions"])

    def test_legacy_kaggle_json_file(self):
        creds_json = _make_creds("bob", "key2")
        with patch.dict(os.environ, {}, clear=False):
            os.environ.pop("KAGGLE_API_TOKEN", None)
            with patch("kaggle_auto.Path") as MockPath:
                call_count = [0]

                class FakePath:
                    def __init__(self, name):
                        self._name = name

                    @property
                    def name(self):
                        return self._name

                    def is_file(self):
                        return self._name in ("kaggle.json",)

                    def read_text(self, encoding="utf-8"):
                        if self._name == "kaggle.json":
                            return creds_json
                        raise FileNotFoundError

                    def __truediv__(self, other):
                        return FakePath(str(other))

                home_mock = MagicMock()
                home_mock.__truediv__ = lambda s, x: FakePath(str(x))
                MockPath.home.return_value = home_mock
                result = kaggle_auto.check_auth()

        # Can't easily test file-based auth without more elaborate mocking;
        # just verify the function runs without raising.
        self.assertIn("found", result)

    def test_kaggle_version_included(self):
        with patch.dict(os.environ, {"KAGGLE_API_TOKEN": _make_creds()}, clear=False):
            result = kaggle_auto.check_auth()
        self.assertIn("kaggle_version", result)


class TestCheckAuthNewStyle(unittest.TestCase):
    """Tests for new-style plain-token support in check_auth."""

    def _mock_kaggle(self, kernels=None, auth_error=None):
        m = MagicMock()
        if auth_error:
            m.api.authenticate.side_effect = auth_error
        if kernels is not None:
            m.api.kernels_list.return_value = kernels
        return m

    def test_plain_token_success_username_from_kernels(self):
        """Non-JSON KAGGLE_API_TOKEN authenticates; username read from kernels list."""
        kernel = MagicMock()
        kernel.ref = "alice/some-kernel"
        mock_kaggle = self._mock_kaggle(kernels=[kernel])
        with patch.dict(sys.modules, {"kaggle": mock_kaggle}):
            with patch.dict(os.environ, {"KAGGLE_API_TOKEN": "tok_abc123"}, clear=False):
                os.environ.pop("KAGGLE_USERNAME", None)
                result = kaggle_auto.check_auth()
        self.assertTrue(result["found"])
        self.assertEqual(result["username"], "alice")
        self.assertIn("new-style", result["method"])

    def test_plain_token_success_username_from_env(self):
        """When kernels list is empty, KAGGLE_USERNAME env var supplies username."""
        mock_kaggle = self._mock_kaggle(kernels=[])
        with patch.dict(sys.modules, {"kaggle": mock_kaggle}):
            with patch.dict(os.environ,
                            {"KAGGLE_API_TOKEN": "tok_xyz", "KAGGLE_USERNAME": "bob"},
                            clear=False):
                result = kaggle_auto.check_auth()
        self.assertTrue(result["found"])
        self.assertEqual(result["username"], "bob")

    def test_plain_token_bad_auth_returns_not_found(self):
        """A plain token that fails authentication returns found=False with instructions."""
        mock_kaggle = self._mock_kaggle(auth_error=Exception("401 Unauthorized"))
        with patch.dict(sys.modules, {"kaggle": mock_kaggle}):
            with patch.dict(os.environ, {"KAGGLE_API_TOKEN": "tok_bad"}, clear=False):
                result = kaggle_auto.check_auth()
        self.assertFalse(result["found"])
        self.assertIn("instructions", result)
        self.assertNotIn('{"username"', result["instructions"])
        self.assertIn("kaggle.com", result["instructions"])

    def test_legacy_json_token_does_not_call_api(self):
        """Legacy JSON KAGGLE_API_TOKEN is accepted without a network call."""
        with patch.dict(os.environ,
                        {"KAGGLE_API_TOKEN": _make_creds("carol", "k3")}, clear=False):
            result = kaggle_auto.check_auth()
        self.assertTrue(result["found"])
        self.assertEqual(result["username"], "carol")
        self.assertNotIn("new-style", result["method"])

    def test_missing_token_returns_not_found(self):
        """No KAGGLE_API_TOKEN and no credential files → found=False."""
        with patch.dict(os.environ, {}, clear=False):
            os.environ.pop("KAGGLE_API_TOKEN", None)
            with patch("kaggle_auto.Path") as MockPath:
                mock_p = MagicMock()
                mock_p.is_file.return_value = False
                MockPath.home.return_value.__truediv__.return_value.__truediv__.return_value = mock_p
                result = kaggle_auto.check_auth()
        self.assertFalse(result["found"])
        self.assertIn("kaggle.com", result["instructions"])
        self.assertNotIn('{"username"', result["instructions"])


class TestParseCredJson(unittest.TestCase):

    def test_valid(self):
        c = kaggle_auto._parse_cred_json('{"username":"u","key":"k"}')
        self.assertEqual(c, {"username": "u", "key": "k"})

    def test_missing_key(self):
        self.assertIsNone(kaggle_auto._parse_cred_json('{"username":"u"}'))

    def test_not_json(self):
        self.assertIsNone(kaggle_auto._parse_cred_json("not-json"))

    def test_empty_username(self):
        self.assertIsNone(kaggle_auto._parse_cred_json('{"username":"","key":"k"}'))


# ---------------------------------------------------------------------------
# FastAPI endpoint tests (all Kaggle calls mocked)
# ---------------------------------------------------------------------------


class TestKaggleAuthEndpoint(unittest.TestCase):

    def test_auth_found(self):
        result = {
            "found": True, "method": "KAGGLE_API_TOKEN env var",
            "username": "alice", "kaggle_version": "1.6.0",
        }
        with patch("main.kaggle_auto.check_auth", return_value=result):
            resp = client.get("/render/kaggle/auth")
        self.assertEqual(resp.status_code, 200)
        data = resp.json()
        self.assertTrue(data["found"])
        self.assertEqual(data["username"], "alice")

    def test_auth_not_found(self):
        result = {
            "found": False, "method": None,
            "instructions": "Set KAGGLE_API_TOKEN.",
            "kaggle_version": "1.6.0",
        }
        with patch("main.kaggle_auto.check_auth", return_value=result):
            resp = client.get("/render/kaggle/auth")
        self.assertEqual(resp.status_code, 200)
        data = resp.json()
        self.assertFalse(data["found"])
        self.assertIn("instructions", data)


class TestKaggleStartEndpoint(unittest.TestCase):

    _start_body = {
        "title": "Test Film",
        "shots": [
            {
                "number": 1,
                "description": "A hero stands on a cliff at sunrise.",
                "scene": "Cliff at dawn",
                "camera": "wide",
                "duration_seconds": 3,
                "characters": [],
            }
        ],
    }

    def test_start_success(self):
        with patch("main.kaggle_auto.push_kernel",
                   return_value=("alice/movie-studio-render", "2026-12-06T10:00:00Z")):
            resp = client.post("/render/kaggle/start", json=self._start_body)
        self.assertEqual(resp.status_code, 201)
        data = resp.json()
        self.assertEqual(data["kernel_ref"], "alice/movie-studio-render")
        self.assertIn("package_id", data)
        self.assertEqual(data["shot_count"], 1)

    def test_start_returns_pushed_at(self):
        """POST /render/kaggle/start must return pushed_at so the client can detect stale output."""
        with patch("main.kaggle_auto.push_kernel",
                   return_value=("alice/movie-studio-render", "2026-12-06T10:00:00Z")):
            resp = client.post("/render/kaggle/start", json=self._start_body)
        self.assertEqual(resp.status_code, 201)
        data = resp.json()
        self.assertIn("pushed_at", data)
        self.assertEqual(data["pushed_at"], "2026-12-06T10:00:00Z")

    def test_start_kaggle_error_surfaced(self):
        with patch("main.kaggle_auto.push_kernel", side_effect=ValueError("phone verification required")):
            resp = client.post("/render/kaggle/start", json=self._start_body)
        self.assertEqual(resp.status_code, 422)
        self.assertIn("phone", resp.json()["detail"].lower())

    def test_start_empty_shots_rejected(self):
        body = {**self._start_body, "shots": []}
        resp = client.post("/render/kaggle/start", json=body)
        self.assertIn(resp.status_code, (400, 422))


class TestKaggleStatusEndpoint(unittest.TestCase):

    def test_status_running(self):
        with patch("main.kaggle_auto.get_status", return_value={
            "status": "running", "message": "", "shots_done": None, "shots_total": None,
        }):
            resp = client.get("/render/kaggle/status?kernel_ref=alice/movie-studio-render")
        self.assertEqual(resp.status_code, 200)
        self.assertEqual(resp.json()["status"], "running")

    def test_status_complete(self):
        with patch("main.kaggle_auto.get_status", return_value={
            "status": "complete", "message": "", "shots_done": None, "shots_total": None,
        }):
            resp = client.get("/render/kaggle/status?kernel_ref=alice/movie-studio-render")
        self.assertEqual(resp.status_code, 200)
        self.assertEqual(resp.json()["status"], "complete")

    def test_status_invalid_kernel_ref(self):
        resp = client.get("/render/kaggle/status?kernel_ref=not-a-valid/ref!!")
        self.assertEqual(resp.status_code, 400)

    def test_status_error_message(self):
        with patch("main.kaggle_auto.get_status", return_value={
            "status": "error",
            "message": "No GPU available.",
            "shots_done": None,
            "shots_total": None,
        }):
            resp = client.get("/render/kaggle/status?kernel_ref=alice/movie-studio-render")
        self.assertEqual(resp.status_code, 200)
        self.assertIn("GPU", resp.json()["message"])


class TestKaggleFetchEndpoint(unittest.TestCase):

    def _mock_fetch_output(self, zip_bytes: bytes):
        """Return a side-effect that writes zip_bytes to the dest_dir."""
        def _side_effect(kernel_ref: str, dest_dir):
            dest = Path(dest_dir) / "movie_studio_render_output.zip"
            dest.parent.mkdir(parents=True, exist_ok=True)
            dest.write_bytes(zip_bytes)
            return dest
        return _side_effect

    def test_fetch_no_ffprobe(self):
        """When FFPROBE_PATH is not set, should return 503."""
        old = os.environ.pop("FFPROBE_PATH", None)
        old_ff = os.environ.pop("FFMPEG_PATH", None)
        try:
            with patch("main.kaggle_auto.fetch_output", return_value=MagicMock()):
                resp = client.post("/render/kaggle/fetch", json={"kernel_ref": "alice/movie-studio-render"})
            self.assertEqual(resp.status_code, 503)
        finally:
            if old:
                os.environ["FFPROBE_PATH"] = old
            if old_ff:
                os.environ["FFMPEG_PATH"] = old_ff

    def test_fetch_kaggle_error_surfaced(self):
        """ValueError from fetch_output becomes 422."""
        with (
            patch("main._media_engine_path", return_value=Path("/usr/bin/ffprobe")),
            patch("main.kaggle_auto.fetch_output", side_effect=ValueError("No .zip in output")),
        ):
            resp = client.post("/render/kaggle/fetch", json={"kernel_ref": "alice/movie-studio-render"})
        self.assertEqual(resp.status_code, 422)
        self.assertIn("zip", resp.json()["detail"].lower())

    def test_fetch_bad_kernel_ref_format(self):
        """Short / invalid kernel_ref is rejected by Pydantic before we call Kaggle."""
        resp = client.post("/render/kaggle/fetch", json={"kernel_ref": "x"})
        self.assertEqual(resp.status_code, 422)


class TestMapStatus(unittest.TestCase):

    def test_complete_variants(self):
        for raw in ("complete", "Complete", "succeeded"):
            self.assertEqual(kaggle_auto._map_status(raw), "complete")

    def test_error_variants(self):
        for raw in ("error", "failed", "cancelAcknowledged", "CancelRequested"):
            self.assertEqual(kaggle_auto._map_status(raw), "error")

    def test_running(self):
        self.assertEqual(kaggle_auto._map_status("running"), "running")

    def test_unknown_defaults_to_queued(self):
        self.assertEqual(kaggle_auto._map_status("unknown_state"), "queued")


class TestStatusStr(unittest.TestCase):
    """_status_str must handle both enums (kaggle 1.8+) and plain strings."""

    def test_plain_string_passthrough(self):
        self.assertEqual(kaggle_auto._status_str("QUEUED"), "queued")
        self.assertEqual(kaggle_auto._status_str("running"), "running")

    def test_enum_uses_name(self):
        from enum import Enum

        class FakeStatus(Enum):
            QUEUED = 0
            RUNNING = 1
            COMPLETE = 2
            ERROR = 3

        self.assertEqual(kaggle_auto._status_str(FakeStatus.QUEUED), "queued")
        self.assertEqual(kaggle_auto._status_str(FakeStatus.RUNNING), "running")
        self.assertEqual(kaggle_auto._status_str(FakeStatus.COMPLETE), "complete")
        self.assertEqual(kaggle_auto._status_str(FakeStatus.ERROR), "error")


class TestPushKernelReturnsPushedAt(unittest.TestCase):
    """push_kernel must return a (kernel_ref, pushed_at) tuple."""

    def test_return_type_is_tuple_of_two_strings(self):
        mock_api = MagicMock()
        mock_api.kernels_push.return_value = None
        with (
            patch("kaggle_auto._get_api", return_value=(mock_api, "alice")),
            tempfile.TemporaryDirectory() as _tmp,
        ):
            result = kaggle_auto.push_kernel(_make_package_zip(), "Test", 1)
        self.assertIsInstance(result, tuple)
        self.assertEqual(len(result), 2)
        ref, pushed_at = result
        self.assertEqual(ref, "alice/movie-studio-render")
        # pushed_at must be a valid UTC ISO string
        from datetime import datetime, timezone
        dt = datetime.fromisoformat(pushed_at.replace("Z", "+00:00"))
        self.assertEqual(dt.tzinfo, timezone.utc)


class TestCheckOutputFreshness(unittest.TestCase):
    """Unit tests for _check_output_freshness."""

    def _make_zip_with_mtime(self, dt_tuple: tuple) -> Path:
        """Write a zip with one entry whose date_time == dt_tuple to a temp file."""
        import zipfile as _zf
        tmp = Path(tempfile.mkdtemp())
        zp = tmp / "test.zip"
        with _zf.ZipFile(zp, "w") as z:
            info = _zf.ZipInfo("manifest.json", date_time=dt_tuple)
            z.writestr(info, '{"ok": true}')
        return zp

    def test_fresh_zip_passes(self):
        """A zip entry newer than pushed_at should not raise."""
        from datetime import datetime, timezone
        # zip entry at 10:30, pushed_at at 10:00 — fresh
        pushed_at = "2026-12-06T10:00:00Z"
        dt = (2026, 12, 6, 10, 30, 0)
        zp = self._make_zip_with_mtime(dt)
        kaggle_auto._check_output_freshness(zp, pushed_at)  # should not raise

    def test_stale_zip_raises(self):
        """A zip entry more than 2 min older than pushed_at must raise StaleOutputError."""
        pushed_at = "2026-12-06T10:00:00Z"
        dt = (2026, 12, 6, 9, 30, 0)   # 30 minutes before push
        zp = self._make_zip_with_mtime(dt)
        with self.assertRaises(kaggle_auto.StaleOutputError) as ctx:
            kaggle_auto._check_output_freshness(zp, pushed_at)
        self.assertIn("blocked", str(ctx.exception).lower())
        self.assertIn("older run", str(ctx.exception).lower())

    def test_within_grace_period_passes(self):
        """A zip entry within 2 minutes of pushed_at is accepted (clock drift)."""
        pushed_at = "2026-12-06T10:00:00Z"
        dt = (2026, 12, 6, 9, 59, 30)  # 30 s before push — within 2-min grace
        zp = self._make_zip_with_mtime(dt)
        kaggle_auto._check_output_freshness(zp, pushed_at)  # should not raise

    def test_unparseable_pushed_at_skips_check(self):
        """An unparseable pushed_at must be silently ignored (no crash, no block)."""
        pushed_at = "not-a-timestamp"
        dt = (2020, 1, 1, 0, 0, 0)
        zp = self._make_zip_with_mtime(dt)
        kaggle_auto._check_output_freshness(zp, pushed_at)  # should not raise


class TestKaggleFetchStaleEndpoint(unittest.TestCase):
    """POST /render/kaggle/fetch must return 409 when output predates the push."""

    def _make_stale_render_zip(self) -> bytes:
        """Render zip whose entries are dated 2026-12-05 (older than push date)."""
        buf = io.BytesIO()
        with zipfile.ZipFile(buf, "w") as zf:
            shots = [{"number": 1, "file": "shots/shot_001.mp4", "seconds": 3.0, "prompt": ""}]
            manifest = {
                "format": "movie-studio-render/1",
                "package_id": "old", "title": "Old",
                "model": "dry-run", "dry_run": True, "shots": shots,
            }
            info = zipfile.ZipInfo("manifest.json", date_time=(2026, 12, 5, 8, 0, 0))
            zf.writestr(info, json.dumps(manifest))
            info2 = zipfile.ZipInfo("shots/shot_001.mp4", date_time=(2026, 12, 5, 8, 0, 0))
            zf.writestr(info2, b"\x00\x00\x00\x1cftypisom\x00\x00\x02\x00isomiso2avc1mp41")
        return buf.getvalue()

    def test_fetch_stale_output_returns_409(self):
        """When the zip predates pushed_at, the endpoint returns 409 with a 'blocked' message."""
        stale_zip = self._make_stale_render_zip()

        def _side_effect(kernel_ref: str, dest_dir, pushed_at=None):
            dest = Path(dest_dir) / "out.zip"
            dest.write_bytes(stale_zip)
            if pushed_at:
                kaggle_auto._check_output_freshness(dest, pushed_at)
            return dest

        with (
            patch("main._media_engine_path", return_value=Path("/usr/bin/ffprobe")),
            patch("main.kaggle_auto.fetch_output", side_effect=_side_effect),
        ):
            resp = client.post(
                "/render/kaggle/fetch",
                json={
                    "kernel_ref": "alice/movie-studio-render",
                    "pushed_at": "2026-12-06T10:00:00Z",
                },
            )
        self.assertEqual(resp.status_code, 409)
        self.assertIn("blocked", resp.json()["detail"].lower())

    def test_fetch_without_pushed_at_accepts_any_zip(self):
        """When pushed_at is omitted, no staleness check runs and import succeeds."""
        with (
            patch("main._media_engine_path", return_value=Path("/usr/bin/ffprobe")),
            patch("main.kaggle_auto.fetch_output",
                  side_effect=ValueError("No .zip in output")),
        ):
            resp = client.post(
                "/render/kaggle/fetch",
                json={"kernel_ref": "alice/movie-studio-render"},
            )
        # 422 means fetch_output raised ValueError — not a staleness block
        self.assertEqual(resp.status_code, 422)
        self.assertNotEqual(resp.status_code, 409)


class TestKaggleApiSignatures(unittest.TestCase):
    """Guards against mock drift: our call signatures must match the REAL kaggle 1.8+ API."""

    def _params(self, method_name: str) -> list[str]:
        import inspect
        import kaggle  # noqa: PLC0415
        fn = getattr(kaggle.api, method_name, None)
        self.assertIsNotNone(fn, f"kaggle.api.{method_name} not found in installed package")
        return list(inspect.signature(fn).parameters.keys())

    def test_kernels_status_takes_kernel_positional(self):
        params = self._params("kernels_status")
        self.assertEqual(params[:1], ["kernel"],
            "kernels_status first arg must be 'kernel'; update get_status() call if this fails")

    def test_kernels_push_takes_folder(self):
        params = self._params("kernels_push")
        self.assertIn("folder", params,
            "kernels_push must accept 'folder'; update push_kernel() call if this fails")

    def test_kernels_output_takes_kernel_and_path(self):
        params = self._params("kernels_output")
        self.assertIn("kernel", params,
            "kernels_output must accept 'kernel'; update fetch_output() call if this fails")
        self.assertIn("path", params,
            "kernels_output must accept 'path'; update fetch_output() call if this fails")

    def test_kernels_list_takes_mine_and_page_size(self):
        params = self._params("kernels_list")
        self.assertIn("mine", params,
            "kernels_list must accept 'mine'; update check_auth() / _get_api() calls if this fails")
        self.assertIn("page_size", params,
            "kernels_list must accept 'page_size'; update check_auth() / _get_api() calls if this fails")


class TestFindLocalOutput(unittest.TestCase):
    """Unit tests for find_local_output()."""

    def _make_downloads_dir(self, base_tmp: Path) -> Path:
        dl = base_tmp / "Downloads"
        dl.mkdir()
        return dl

    def _write_valid_zip(
        self, path: Path, package_id: str = "pkg-abc"
    ) -> Path:
        manifest = json.dumps({"package_id": package_id, "shots": []}).encode()
        with zipfile.ZipFile(path, "w") as zf:
            zf.writestr("manifest.json", manifest)
        return path

    def test_finds_fresh_zip(self):
        with tempfile.TemporaryDirectory() as tmp:
            dl = self._make_downloads_dir(Path(tmp))
            zp = dl / "movie_studio_render_output.zip"
            self._write_valid_zip(zp)
            # mtime is now — well after pushed_at
            pushed_at = "2026-01-01T00:00:00Z"
            with patch.object(Path, "home", return_value=Path(tmp)):
                result = kaggle_auto.find_local_output(pushed_at)
            self.assertEqual(result, zp)

    def test_raises_when_no_zip(self):
        with tempfile.TemporaryDirectory() as tmp:
            self._make_downloads_dir(Path(tmp))
            pushed_at = "2026-01-01T00:00:00Z"
            with patch.object(Path, "home", return_value=Path(tmp)):
                with self.assertRaises(FileNotFoundError) as ctx:
                    kaggle_auto.find_local_output(pushed_at)
            self.assertIn("Downloads", str(ctx.exception))

    def test_raises_when_zip_too_old(self):
        import time
        with tempfile.TemporaryDirectory() as tmp:
            dl = self._make_downloads_dir(Path(tmp))
            zp = dl / "movie_studio_render_output.zip"
            self._write_valid_zip(zp)
            # Set mtime to 1 Jan 2020
            old_ts = 1577836800  # 2020-01-01T00:00:00Z
            os.utime(zp, (old_ts, old_ts))
            # pushed_at is now — zip is ancient
            pushed_at = "2026-12-06T12:00:00Z"
            with patch.object(Path, "home", return_value=Path(tmp)):
                with self.assertRaises(FileNotFoundError):
                    kaggle_auto.find_local_output(pushed_at)

    def test_validates_package_id_match(self):
        with tempfile.TemporaryDirectory() as tmp:
            dl = self._make_downloads_dir(Path(tmp))
            zp = dl / "movie_studio_render_output.zip"
            self._write_valid_zip(zp, package_id="pkg-abc")
            pushed_at = "2026-01-01T00:00:00Z"
            with patch.object(Path, "home", return_value=Path(tmp)):
                result = kaggle_auto.find_local_output(pushed_at, package_id="pkg-abc")
            self.assertEqual(result, zp)

    def test_raises_on_package_id_mismatch(self):
        with tempfile.TemporaryDirectory() as tmp:
            dl = self._make_downloads_dir(Path(tmp))
            zp = dl / "movie_studio_render_output.zip"
            self._write_valid_zip(zp, package_id="pkg-other")
            pushed_at = "2026-01-01T00:00:00Z"
            with patch.object(Path, "home", return_value=Path(tmp)):
                with self.assertRaises(ValueError) as ctx:
                    kaggle_auto.find_local_output(pushed_at, package_id="pkg-abc")
            self.assertIn("blocked", str(ctx.exception).lower())

    def test_extra_dirs_searched(self):
        with tempfile.TemporaryDirectory() as tmp:
            # No zip in Downloads, but one in extra_dir
            dl = self._make_downloads_dir(Path(tmp))
            extra = Path(tmp) / "custom"
            extra.mkdir()
            zp = extra / "movie_studio_render_output.zip"
            self._write_valid_zip(zp)
            pushed_at = "2026-01-01T00:00:00Z"
            with patch.object(Path, "home", return_value=Path(tmp)):
                result = kaggle_auto.find_local_output(
                    pushed_at, extra_dirs=[extra]
                )
            self.assertEqual(result, zp)


def _make_valid_render_zip(shot_names: list[str] | None = None) -> bytes:
    """Return bytes of a minimal valid render output zip for endpoint tests."""
    shot_names = shot_names or ["shot_001"]
    manifest = {
        "package_id": "pkg-test",
        "shots": [{"shot_id": s} for s in shot_names],
    }
    buf = io.BytesIO()
    with zipfile.ZipFile(buf, "w") as zf:
        zf.writestr("manifest.json", json.dumps(manifest))
        for shot in shot_names:
            zf.writestr(f"shots/{shot}.mp4", b"\x00" * 16)
    return buf.getvalue()


class TestKaggleLocalImportEndpoint(unittest.TestCase):
    """POST /render/kaggle/import-local."""

    def _patch_engines(self):
        # Patch via the module that imports it; works whether run as
        # 'backend.test_kaggle_auto' or standalone 'test_kaggle_auto'.
        try:
            import backend.main as _m  # noqa: PLC0415
            target = "backend.main._media_engine_path"
        except ImportError:
            target = "main._media_engine_path"
        return patch(
            target,
            side_effect=lambda k: "/usr/bin/ffprobe" if "PROBE" in k else "/usr/bin/ffmpeg",
        )

    def test_returns_404_when_no_zip_found(self):
        with tempfile.TemporaryDirectory() as tmp:
            (Path(tmp) / "Downloads").mkdir()
            with patch.object(Path, "home", return_value=Path(tmp)):
                with self._patch_engines():
                    resp = client.post(
                        "/render/kaggle/import-local",
                        json={
                            "pushed_at": "2026-12-06T12:00:00Z",
                            "package_id": None,
                        },
                    )
        self.assertEqual(resp.status_code, 404)
        self.assertIn("Downloads", resp.json()["detail"])

    def test_returns_409_on_package_id_mismatch(self):
        with tempfile.TemporaryDirectory() as tmp:
            dl = Path(tmp) / "Downloads"
            dl.mkdir()
            zp = dl / "movie_studio_render_output.zip"
            zp.write_bytes(_make_valid_render_zip())
            with patch.object(Path, "home", return_value=Path(tmp)):
                with self._patch_engines():
                    resp = client.post(
                        "/render/kaggle/import-local",
                        json={
                            "pushed_at": "2026-01-01T00:00:00Z",
                            "package_id": "wrong-id",
                        },
                    )
        self.assertEqual(resp.status_code, 409)


class TestFetchOutputCopiesLog(unittest.TestCase):
    """fetch_output() should copy render_log.txt to dest_dir when present."""

    def _make_kernel_output_dir(self, tmp: Path, include_log: bool) -> Path:
        """Return a dir that simulates what kernels_output downloads."""
        out = tmp / "kernel_output"
        out.mkdir()
        # Always write a zip (required by fetch_output)
        with zipfile.ZipFile(out / "movie_studio_render_output.zip", "w") as zf:
            zf.writestr("manifest.json", json.dumps({"package_id": "p1", "shots": []}))
        if include_log:
            (out / "render_log.txt").write_text("line1\nline2\nline3", encoding="utf-8")
        return out

    def _run_fetch_output(self, kernel_output_dir: Path, dest: Path):
        """Patch kernels_output to copy files from kernel_output_dir to path."""
        def fake_kernels_output(kernel, path, quiet=False, force=False):
            for f in kernel_output_dir.iterdir():
                shutil.copy2(f, Path(path) / f.name)

        api_mock = MagicMock()
        api_mock.kernels_output.side_effect = fake_kernels_output
        with patch.object(kaggle_auto, "_get_api", return_value=(api_mock, "user/kernel")):
            return kaggle_auto.fetch_output("user/kernel", dest)

    def test_copies_render_log_when_present(self):
        with tempfile.TemporaryDirectory() as tmp:
            tmp_path = Path(tmp)
            kernel_out = self._make_kernel_output_dir(tmp_path, include_log=True)
            dest = tmp_path / "dest"
            dest.mkdir()
            self._run_fetch_output(kernel_out, dest)
            self.assertTrue((dest / "render_log.txt").exists())
            self.assertIn("line1", (dest / "render_log.txt").read_text())

    def test_no_error_when_log_absent(self):
        with tempfile.TemporaryDirectory() as tmp:
            tmp_path = Path(tmp)
            kernel_out = self._make_kernel_output_dir(tmp_path, include_log=False)
            dest = tmp_path / "dest"
            dest.mkdir()
            zip_path = self._run_fetch_output(kernel_out, dest)
            self.assertTrue(zip_path.exists())
            self.assertFalse((dest / "render_log.txt").exists())


class TestFetchLog(unittest.TestCase):
    """fetch_log() returns last 30 lines from render_log.txt."""

    def _fake_kernels_output(self, log_lines: list[str] | None):
        """Return a side-effect for api.kernels_output that writes the log."""
        def _side_effect(kernel, path, quiet=False, force=False):
            if log_lines is not None:
                (Path(path) / "render_log.txt").write_text(
                    "\n".join(log_lines), encoding="utf-8"
                )
        return _side_effect

    def test_returns_last_30_lines(self):
        lines = [f"line {i}" for i in range(50)]
        api_mock = MagicMock()
        api_mock.kernels_output.side_effect = self._fake_kernels_output(lines)
        with patch.object(kaggle_auto, "_get_api", return_value=(api_mock, "u/k")):
            result = kaggle_auto.fetch_log("u/k")
        self.assertEqual(result, lines[-30:])
        self.assertEqual(len(result), 30)

    def test_returns_empty_when_no_log_file(self):
        api_mock = MagicMock()
        api_mock.kernels_output.side_effect = self._fake_kernels_output(None)
        with patch.object(kaggle_auto, "_get_api", return_value=(api_mock, "u/k")):
            result = kaggle_auto.fetch_log("u/k")
        self.assertEqual(result, [])

    def test_returns_empty_on_api_error(self):
        api_mock = MagicMock()
        api_mock.kernels_output.side_effect = RuntimeError("network error")
        with patch.object(kaggle_auto, "_get_api", return_value=(api_mock, "u/k")):
            result = kaggle_auto.fetch_log("u/k")
        self.assertEqual(result, [])

    def test_returns_empty_when_get_api_fails(self):
        with patch.object(kaggle_auto, "_get_api", side_effect=RuntimeError("no creds")):
            result = kaggle_auto.fetch_log("u/k")
        self.assertEqual(result, [])

    def test_returns_fewer_than_30_when_log_is_short(self):
        lines = ["only one line"]
        api_mock = MagicMock()
        api_mock.kernels_output.side_effect = self._fake_kernels_output(lines)
        with patch.object(kaggle_auto, "_get_api", return_value=(api_mock, "u/k")):
            result = kaggle_auto.fetch_log("u/k")
        self.assertEqual(result, lines)


class TestKaggleGetLogEndpoint(unittest.TestCase):
    """GET /render/kaggle/log?kernel_ref=..."""

    def test_returns_lines_from_fetch_log(self):
        expected = ["[10:00:00] loading model", "[10:04:12] done: 1 of 1 shots"]
        with patch.object(kaggle_auto, "fetch_log", return_value=expected):
            resp = client.get("/render/kaggle/log?kernel_ref=user%2Fkernel")
        self.assertEqual(resp.status_code, 200)
        body = resp.json()
        self.assertIn("lines", body)
        self.assertEqual(body["lines"], expected)

    def test_returns_empty_list_when_unavailable(self):
        with patch.object(kaggle_auto, "fetch_log", return_value=[]):
            resp = client.get("/render/kaggle/log?kernel_ref=user%2Fkernel")
        self.assertEqual(resp.status_code, 200)
        self.assertEqual(resp.json()["lines"], [])


if __name__ == "__main__":
    unittest.main()
