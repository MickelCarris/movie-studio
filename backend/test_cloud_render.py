"""Tests for the free Kaggle Cloud Render feature (no Kaggle, GPU or FFmpeg)."""

import ast
import io
import json
import os
import re
import sys
import tempfile
import unittest
import zipfile
from pathlib import Path
from unittest.mock import patch

from fastapi.testclient import TestClient

os.environ.setdefault("GEMINI_API_KEY", "unit-test-key")

from backend import cloud_render, main  # noqa: E402

SHOTS = [
    {"number": 1, "scene": "Beach", "description": "Wide shot of waves at sunrise", "camera": "wide", "duration_seconds": 4},
    {"number": 2, "scene": "Beach", "description": "Maya looks at the sea", "camera": "close-up", "duration_seconds": 3, "characters": ["Maya"]},
]


def build(**overrides):
    request = cloud_render.RenderPackageRequest.model_validate(
        {"title": "Sea Story", "shots": SHOTS, **overrides}
    )
    return cloud_render.build_package(request)


def zip_files(data: bytes) -> dict[str, bytes]:
    with zipfile.ZipFile(io.BytesIO(data)) as archive:
        return {name: archive.read(name) for name in archive.namelist()}


def make_render_zip(path: Path, manifest: dict, files: dict[str, bytes]) -> Path:
    with zipfile.ZipFile(path, "w") as archive:
        archive.writestr("manifest.json", json.dumps(manifest))
        for name, data in files.items():
            archive.writestr(name, data)
    return path


def good_manifest(count=2):
    return {
        "format": cloud_render.RENDER_FORMAT,
        "package_id": "x",
        "title": "Sea Story",
        "dry_run": True,
        "shots": [
            {"number": n, "file": f"shots/shot_{n:03d}.mp4", "seconds": 2} for n in range(1, count + 1)
        ],
    }


class PackageTests(unittest.TestCase):
    def test_package_contents(self):
        package_id, data = build()
        files = zip_files(data)
        self.assertEqual(
            set(files), {"render_shots.py", "kernel-metadata.json", "shotlist.json", "README.txt"}
        )
        self.assertRegex(package_id, r"^[0-9a-f]{32}$")
        metadata = json.loads(files["kernel-metadata.json"])
        self.assertTrue(metadata["enable_gpu"])
        self.assertTrue(metadata["enable_internet"])
        self.assertEqual(metadata["code_file"], "render_shots.py")
        self.assertIn("GPU T4 x1", files["README.txt"].decode())

    def test_script_is_valid_python_with_shots_embedded(self):
        _, data = build()
        script = zip_files(data)["render_shots.py"].decode()
        compile(script, "render_shots.py", "exec")
        literal = re.search(r"PACKAGE = json.loads\((.+)\)\n", script).group(1)
        package = json.loads(ast.literal_eval(literal))
        self.assertEqual([s["description"] for s in package["shots"]], [s["description"] for s in SHOTS])
        self.assertEqual(package["settings"]["model_id"], cloud_render.DEFAULT_MODEL_ID)
        self.assertIn("torch.float16", script)  # T4 has no bfloat16

    def test_quotes_and_newlines_in_descriptions_are_safe(self):
        tricky = [{"number": 1, "description": 'He says "\'\'\' hi"\nthen leaves \\o/', "duration_seconds": 2}]
        _, data = cloud_render.build_package(
            cloud_render.RenderPackageRequest.model_validate({"title": "T", "shots": tricky})
        )
        compile(zip_files(data)["render_shots.py"].decode(), "render_shots.py", "exec")

    def test_duplicate_shot_numbers_rejected(self):
        with self.assertRaises(ValueError):
            build(shots=[SHOTS[0], SHOTS[0]])


class ScriptRoundTripTests(unittest.TestCase):
    """Run the generated Kaggle script with rendering faked, then import its zip."""

    def run_script(self, work: Path, rendered_numbers=None):
        _, data = build()
        source = zip_files(data)["render_shots.py"].decode()
        assert source.rstrip().endswith("main()")
        namespace: dict = {"__name__": "render_shots"}
        exec(compile(source.rstrip()[: -len("main()")], "render_shots.py", "exec"), namespace)
        namespace["WORK"] = str(work)
        namespace["SHOT_DIR"] = str(work / "shots")
        namespace["OUTPUT_ZIP"] = str(work / cloud_render.OUTPUT_ZIP_NAME)
        namespace["DRY_RUN"] = True

        def fake_render(shots):
            results = []
            for shot in shots:
                if rendered_numbers is not None and shot["number"] not in rendered_numbers:
                    results.append(None)  # e.g. time budget reached
                    continue
                Path(namespace["shot_path"](shot)).write_bytes(b"fake-mp4-%d" % shot["number"])
                results.append({"seconds": 2.0})
            return results

        namespace["render_dry_run"] = fake_render
        namespace["main"]()
        return namespace, work / cloud_render.OUTPUT_ZIP_NAME

    def test_frames_and_prompt_helpers(self):
        with tempfile.TemporaryDirectory() as tmp:
            ns, _ = self.run_script(Path(tmp))
        for seconds in (0.5, 3, 4, 100):
            frames = ns["frames_for"](seconds)
            self.assertEqual((frames - 1) % 4, 0)
            self.assertTrue(17 <= frames <= 81)
        prompt = ns["prompt_for"](SHOTS[1])
        self.assertIn("Maya looks at the sea", prompt)
        self.assertIn("close-up shot", prompt)
        self.assertIn("featuring Maya", prompt)

    def test_output_zip_imports_cleanly(self):
        with tempfile.TemporaryDirectory() as tmp:
            _, output = self.run_script(Path(tmp))
            manifest, shots = cloud_render.read_render_zip(output, Path(tmp) / "extract")
        self.assertEqual(manifest["format"], cloud_render.RENDER_FORMAT)
        self.assertTrue(manifest["dry_run"])
        self.assertEqual([e["number"] for e, _ in shots], [1, 2])

    def test_partial_render_packages_only_finished_shots(self):
        with tempfile.TemporaryDirectory() as tmp:
            _, output = self.run_script(Path(tmp), rendered_numbers={2})
            manifest, shots = cloud_render.read_render_zip(output, Path(tmp) / "extract")
        self.assertEqual([e["number"] for e, _ in shots], [2])


class ImportValidationTests(unittest.TestCase):
    def setUp(self):
        self.tmp = Path(tempfile.mkdtemp())
        self.addCleanup(lambda: cloud_render.clean_dir(self.tmp))

    def reject(self, path, expected):
        with self.assertRaises(cloud_render.RenderImportError) as raised:
            cloud_render.read_render_zip(path, self.tmp / "out")
        self.assertIn(expected, str(raised.exception))

    def test_not_a_zip(self):
        path = self.tmp / "x.zip"
        path.write_bytes(b"hello")
        self.reject(path, "isn't a zip")

    def test_missing_manifest(self):
        path = self.tmp / "x.zip"
        with zipfile.ZipFile(path, "w") as archive:
            archive.writestr("shots/shot_001.mp4", b"x")
        self.reject(path, "no manifest")

    def test_wrong_format(self):
        manifest = good_manifest(1)
        manifest["format"] = "something-else"
        self.reject(make_render_zip(self.tmp / "x.zip", manifest, {"shots/shot_001.mp4": b"x"}), "format")

    def test_path_traversal_is_blocked(self):
        manifest = good_manifest(1)
        manifest["shots"][0]["file"] = "../../evil.mp4"
        self.reject(make_render_zip(self.tmp / "x.zip", manifest, {"../../evil.mp4": b"x"}), "Unexpected file")
        self.assertFalse((self.tmp.parent / "evil.mp4").exists())

    def test_listed_file_missing(self):
        self.reject(make_render_zip(self.tmp / "x.zip", good_manifest(2), {"shots/shot_001.mp4": b"x"}), "missing")

    def test_oversized_shot(self):
        path = make_render_zip(self.tmp / "x.zip", good_manifest(1), {"shots/shot_001.mp4": b"x" * 100})
        with patch.object(cloud_render, "MAX_SHOT_FILE_BYTES", 10):
            self.reject(path, "larger than 250 MB")


class EndpointTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        root = Path(self.tmp.name)
        patcher = patch.dict(
            os.environ,
            {
                "MOVIE_MEDIA_DIR": str(root / "media"),
                "MOVIE_TEMP_DIR": str(root / "temp"),
                "FFPROBE_PATH": sys.executable,
                "FFMPEG_PATH": sys.executable,
            },
        )
        patcher.start()
        self.addCleanup(patcher.stop)
        self.root = root
        self.client = TestClient(main.app)

    def test_create_and_download_package(self):
        response = self.client.post("/render/kaggle/packages", json={"title": "Sea Story", "shots": SHOTS})
        self.assertEqual(response.status_code, 201)
        body = response.json()
        self.assertEqual(body["shot_count"], 2)
        download = self.client.get(body["download_url"])
        self.assertEqual(download.status_code, 200)
        self.assertIn("render_shots.py", zip_files(download.content))
        self.assertEqual(self.client.get("/render/kaggle/packages/" + "0" * 32 + "/download").status_code, 404)
        self.assertEqual(self.client.get("/render/kaggle/packages/../download").status_code, 404)

    def test_package_needs_shots(self):
        self.assertEqual(self.client.post("/render/kaggle/packages", json={"shots": []}).status_code, 422)

    def fake_metadata(self, path, _ffprobe):
        if b"bad" in Path(path).read_bytes():
            raise main.InvalidVideoFile
        return {
            "duration_seconds": 2.0,
            "width": 832,
            "height": 480,
            "frame_rate": 16.0,
            "video_codec": "h264",
            "audio_codec": None,
        }

    @staticmethod
    def fake_thumbnail(_video, thumbnail_path, _duration, _ffmpeg):
        Path(thumbnail_path).write_bytes(b"jpg")

    def test_import_adds_shots_to_library_and_cleans_temp(self):
        manifest = good_manifest(3)
        manifest["shots"][0]["warning"] = "frames look black"
        path = make_render_zip(
            self.root / "render.zip",
            manifest,
            {"shots/shot_001.mp4": b"ok1", "shots/shot_002.mp4": b"bad", "shots/shot_003.mp4": b"ok3"},
        )
        with patch.object(main, "_video_metadata", side_effect=self.fake_metadata), patch.object(
            main, "_create_thumbnail", side_effect=self.fake_thumbnail
        ):
            with path.open("rb") as handle:
                response = self.client.post(
                    "/render/kaggle/import", files={"file": ("render.zip", handle, "application/zip")}
                )
        self.assertEqual(response.status_code, 200, response.text)
        body = response.json()
        self.assertEqual(
            [a["filename"] for a in body["imported"]], ["sea-story_shot_001.mp4", "sea-story_shot_003.mp4"]
        )
        self.assertEqual(body["skipped"], [{"number": 2, "reason": "not a readable video"}])
        self.assertEqual(body["warnings"], ["Shot 1: frames look black"])
        listed = self.client.get("/media").json()
        self.assertEqual(len(listed), 2)
        leftovers = [p.name for p in (self.root / "temp").iterdir() if p.name.startswith(".render-")]
        self.assertEqual(leftovers, [])

    def test_import_rejects_bad_zip_with_reason(self):
        response = self.client.post(
            "/render/kaggle/import", files={"file": ("x.zip", b"not a zip", "application/zip")}
        )
        self.assertEqual(response.status_code, 422)
        self.assertIn("isn't a zip", response.json()["detail"])


if __name__ == "__main__":
    unittest.main()
