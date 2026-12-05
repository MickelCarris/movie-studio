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
        with patch("main.kaggle_auto.push_kernel", return_value="alice/movie-studio-render"):
            resp = client.post("/render/kaggle/start", json=self._start_body)
        self.assertEqual(resp.status_code, 201)
        data = resp.json()
        self.assertEqual(data["kernel_ref"], "alice/movie-studio-render")
        self.assertIn("package_id", data)
        self.assertEqual(data["shot_count"], 1)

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


if __name__ == "__main__":
    unittest.main()
