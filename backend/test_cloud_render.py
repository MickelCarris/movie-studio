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
            set(files),
            {"render_shots.py", "render_shots_notebook.ipynb", "kernel-metadata.json", "shotlist.json", "README.txt"},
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
        # Strip the try/except wrapper (which calls main()) to exec only the
        # definitions, then call main() ourselves with fakes in place.
        import re as _re
        body = _re.split(r"\ntry:\n\s+main\(\)", source, maxsplit=1)[0]
        namespace: dict = {"__name__": "render_shots"}
        exec(compile(body, "render_shots.py", "exec"), namespace)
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
    def fake_thumbnail(_video, thumbnail_path, _duration, _ffmpeg, is_still=False):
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


# Shared fixture for cross-language character sheet tests (Task 5).
# Must match the CharacterProfile used in the Dart characterSheet test.
_FIXTURE_PROFILE = {
    "name": "Zara Voss",
    "age": "28",
    "genderPresentation": "Feminine",
    "storyRole": "Pilot",
    "appearance": "Athletic build, sharp eyes",
    "clothing": "Flight suit",
    "hairstyle": "Short bob",
    "personality": "Brave and decisive",
    "voiceDescription": "Firm and clear",
}
_FIXTURE_SHEET = (
    "Zara Voss (28, Feminine). Pilot. "
    "Appearance: Athletic build, sharp eyes. "
    "Outfit: Flight suit. Hair: Short bob. "
    "Personality: Brave and decisive. Voice: Firm and clear"
)


class CharacterSheetInPromptTests(unittest.TestCase):
    """Task 1: character sheets are embedded in the render script and appear in prompts."""

    def _build_with_chars(self):
        shots = [
            {"number": 1, "scene": "Cockpit", "description": "Zara checks instruments",
             "characters": ["Zara Voss"], "duration_seconds": 4},
            {"number": 2, "scene": "Cockpit", "description": "Empty cockpit",
             "duration_seconds": 3},
        ]
        request = cloud_render.RenderPackageRequest.model_validate({
            "title": "Test",
            "shots": shots,
            "character_sheets": {"Zara Voss": _FIXTURE_SHEET},
        })
        return cloud_render.build_package(request)

    def _run_script(self, work: Path):
        _, data = self._build_with_chars()
        source = zip_files(data)["render_shots.py"].decode()
        namespace: dict = {"__name__": "render_shots"}
        exec(compile(source.rstrip()[:-len("main()")], "render_shots.py", "exec"), namespace)
        namespace["WORK"] = str(work)
        namespace["SHOT_DIR"] = str(work / "shots")
        namespace["OUTPUT_ZIP"] = str(work / cloud_render.OUTPUT_ZIP_NAME)
        namespace["DRY_RUN"] = True

        def fake_render(shots):
            return [{"seconds": 2.0} for _ in shots]

        namespace["render_dry_run"] = fake_render
        namespace["main"]()
        return namespace

    def test_character_sheet_in_prompt_for_matching_shot(self):
        with tempfile.TemporaryDirectory() as tmp:
            ns = self._run_script(Path(tmp))
        shots_data = ns["PACKAGE"]["shots"]
        shot_with_char = next(s for s in shots_data if s["number"] == 1)
        shot_without_char = next(s for s in shots_data if s["number"] == 2)
        prompt1 = ns["prompt_for"](shot_with_char)
        prompt2 = ns["prompt_for"](shot_without_char)
        self.assertIn("Zara Voss", prompt1)
        self.assertIn(_FIXTURE_SHEET, prompt1)
        self.assertNotIn("Zara Voss", prompt2)

    def test_character_sheet_embedded_in_script(self):
        _, data = self._build_with_chars()
        script = zip_files(data)["render_shots.py"].decode()
        self.assertIn("Zara Voss", script)
        self.assertIn("Pilot", script)


class CharacterSheetCrossLanguageTests(unittest.TestCase):
    """Task 5: Python character_sheet() matches the Dart characterSheet getter for the same fixture."""

    def test_fixture_sheet_matches_python_function(self):
        result = cloud_render.character_sheet(_FIXTURE_PROFILE)
        self.assertEqual(result, _FIXTURE_SHEET)

    def test_empty_optional_fields_omitted(self):
        profile = dict(_FIXTURE_PROFILE, clothing="", hairstyle="", voiceDescription="")
        sheet = cloud_render.character_sheet(profile)
        self.assertIn("Zara Voss (28, Feminine)", sheet)
        self.assertNotIn("Outfit:", sheet)
        self.assertNotIn("Hair:", sheet)
        self.assertNotIn("Voice:", sheet)


class StylePresetTests(unittest.TestCase):
    """Style presets expand into style and negative_prompt before the script is generated."""

    def test_animated_preset_is_default(self):
        _, data = build()
        script = zip_files(data)["render_shots.py"].decode()
        # The animated preset's negative includes "realistic"
        self.assertIn("realistic", script)
        # The animated style text is in the script
        self.assertIn("cel-shaded", script)

    def test_realistic_preset(self):
        request = cloud_render.RenderPackageRequest.model_validate({
            "title": "Real Film",
            "shots": SHOTS,
            "settings": {"style_preset": "realistic"},
        })
        _, data = cloud_render.build_package(request)
        script = zip_files(data)["render_shots.py"].decode()
        self.assertIn("photorealistic", script)
        self.assertIn("cartoon", script)  # in realistic negative prompt

    def test_explicit_style_overrides_preset(self):
        request = cloud_render.RenderPackageRequest.model_validate({
            "title": "Custom",
            "shots": SHOTS,
            "settings": {"style_preset": "animated", "style": "my custom style"},
        })
        _, data = cloud_render.build_package(request)
        script = zip_files(data)["render_shots.py"].decode()
        self.assertIn("my custom style", script)

    def test_explicit_negative_prompt_overrides_preset(self):
        request = cloud_render.RenderPackageRequest.model_validate({
            "title": "Custom",
            "shots": SHOTS,
            "settings": {"negative_prompt": "no people"},
        })
        _, data = cloud_render.build_package(request)
        script = zip_files(data)["render_shots.py"].decode()
        self.assertIn("no people", script)

    def test_unknown_preset_falls_back_to_animated(self):
        request = cloud_render.RenderPackageRequest.model_validate({
            "title": "Film",
            "shots": SHOTS,
            "settings": {"style_preset": "unknown-xyz"},
        })
        _, data = cloud_render.build_package(request)
        script = zip_files(data)["render_shots.py"].decode()
        self.assertIn("cel-shaded", script)  # animated fallback


class NotebookTests(unittest.TestCase):
    """The render package includes a valid Jupyter notebook."""

    def test_notebook_in_package(self):
        _, data = build()
        files = zip_files(data)
        self.assertIn("render_shots_notebook.ipynb", files)

    def test_notebook_is_valid_json(self):
        _, data = build()
        notebook_bytes = zip_files(data)["render_shots_notebook.ipynb"]
        notebook = json.loads(notebook_bytes.decode())
        self.assertEqual(notebook["nbformat"], 4)
        self.assertIsInstance(notebook["cells"], list)
        self.assertGreaterEqual(len(notebook["cells"]), 2)

    def test_notebook_has_code_cells(self):
        _, data = build()
        notebook = json.loads(zip_files(data)["render_shots_notebook.ipynb"].decode())
        cell_types = [c["cell_type"] for c in notebook["cells"]]
        self.assertTrue(all(t == "code" for t in cell_types))

    def test_notebook_script_cell_contains_shots(self):
        _, data = build()
        notebook = json.loads(zip_files(data)["render_shots_notebook.ipynb"].decode())
        # The last cell should contain the full render script with the shots
        last_cell_source = "".join(notebook["cells"][-1]["source"])
        self.assertIn("Maya looks at the sea", last_cell_source)
        self.assertIn("PACKAGE = json.loads", last_cell_source)

    def test_notebook_script_cell_is_valid_python(self):
        _, data = build()
        notebook = json.loads(zip_files(data)["render_shots_notebook.ipynb"].decode())
        last_cell_source = "".join(notebook["cells"][-1]["source"])
        compile(last_cell_source, "notebook_cell.py", "exec")

    def test_notebook_has_no_torch_pin(self):
        """Setup cell must not pin or install a specific torch version."""
        _, data = build()
        notebook = json.loads(zip_files(data)["render_shots_notebook.ipynb"].decode())
        full_text = "\n".join("".join(c["source"]) for c in notebook["cells"])
        self.assertNotIn("torch==", full_text, "Notebook must not pin torch version")
        self.assertNotIn("torchvision==", full_text, "Notebook must not pin torchvision version")
        self.assertNotIn("cu118", full_text, "Notebook must not use the cu118 wheel index")

    def test_preflight_cell_is_first(self):
        """First cell must check GPU availability and print preflight info."""
        _, data = build()
        notebook = json.loads(zip_files(data)["render_shots_notebook.ipynb"].decode())
        first_cell_source = "".join(notebook["cells"][0]["source"])
        self.assertIn("torch.cuda.is_available", first_cell_source,
                      "First cell must check CUDA availability")
        self.assertIn("PREFLIGHT", first_cell_source,
                      "First cell must reference PREFLIGHT")
        # Must NOT contain the render logic (shots/PACKAGE)
        self.assertNotIn("PACKAGE = json.loads", first_cell_source,
                         "Preflight cell must not contain the render script")

    def test_hf_cache_in_kaggle_temp(self):
        """Both the preflight cell and render script must direct HF cache to /kaggle/temp."""
        _, data = build()
        notebook = json.loads(zip_files(data)["render_shots_notebook.ipynb"].decode())
        full_text = "\n".join("".join(c["source"]) for c in notebook["cells"])
        self.assertIn("/kaggle/temp", full_text,
                      "Notebook must set HF cache to /kaggle/temp")
        # The render script itself must also set HF_HOME
        script = zip_files(data)["render_shots.py"].decode()
        self.assertIn("/kaggle/temp", script,
                      "render_shots.py must reference /kaggle/temp for HF cache")


if __name__ == "__main__":
    unittest.main()
