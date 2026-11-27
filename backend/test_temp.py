"""Tests for the backend temp folder (kept off C:, cleaned after each job)."""

import os
import tempfile
import time
import unittest
from pathlib import Path
from unittest.mock import patch

os.environ.setdefault("GEMINI_API_KEY", "unit-test-key")

from backend import main  # noqa: E402


class TempFolderTests(unittest.TestCase):
    def setUp(self):
        self.base = Path(tempfile.mkdtemp())
        self.addCleanup(lambda: __import__("shutil").rmtree(self.base, ignore_errors=True))
        patcher = patch.dict(os.environ, {"MOVIE_TEMP_DIR": str(self.base / "temp")})
        patcher.start()
        self.addCleanup(patcher.stop)

    def test_default_is_project_temp_folder(self):
        with patch.dict(os.environ, {"MOVIE_TEMP_DIR": ""}):
            root = main._temp_root()
        self.assertEqual(root, (Path(main.__file__).resolve().parent.parent / "temp").resolve())

    def test_relative_override_is_rejected(self):
        with patch.dict(os.environ, {"MOVIE_TEMP_DIR": "relative/temp"}):
            with self.assertRaises(OSError):
                main._temp_root()

    def test_stale_job_folders_are_removed_but_recent_and_other_kept(self):
        root = main._temp_root()
        old = root / ".work-old"
        recent = root / ".upload-recent"
        other = root / "keep-me"
        for folder in (old, recent, other):
            folder.mkdir()
        past = time.time() - 7 * 60 * 60
        os.utime(old, (past, past))
        os.utime(other, (past, past))
        self.assertEqual(main._clean_stale_temp(), 1)
        self.assertFalse(old.exists())
        self.assertTrue(recent.exists())
        self.assertTrue(other.exists())

    def test_move_into_place_folder_and_file(self):
        source_dir = self.base / "src"
        source_dir.mkdir()
        (source_dir / "a.txt").write_text("hello")
        main._move_into_place(source_dir, self.base / "dest")
        self.assertEqual((self.base / "dest" / "a.txt").read_text(), "hello")
        self.assertFalse(source_dir.exists())

        source_file = self.base / "clip.mp4"
        source_file.write_bytes(b"data")
        main._move_into_place(source_file, self.base / "final.mp4")
        self.assertEqual((self.base / "final.mp4").read_bytes(), b"data")

    def test_cross_drive_move_uses_staging_copy(self):
        source = self.base / "src"
        source.mkdir()
        (source / "b.txt").write_text("x")
        destination = self.base / "dest"
        real_replace = os.replace
        calls = []

        def fake_replace(a, b):
            calls.append((Path(a).name, Path(b).name))
            if len(calls) == 1:
                raise OSError(17, "different drive")  # first, direct move fails
            return real_replace(a, b)

        with patch.object(main, "_same_drive", return_value=False), patch.object(
            main.os, "replace", side_effect=fake_replace
        ):
            main._move_into_place(source, destination)
        self.assertTrue(calls[1][0].startswith(".incoming-"))
        self.assertEqual((destination / "b.txt").read_text(), "x")
        self.assertFalse(source.exists())


if __name__ == "__main__":
    unittest.main()
