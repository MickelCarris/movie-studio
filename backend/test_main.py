import os
import tempfile
import unittest
from pathlib import Path
from types import SimpleNamespace
from unittest.mock import Mock, patch

os.environ.setdefault("GEMINI_API_KEY", "unit-test-key")

from backend import main


class FakeApiError(Exception):
    def __init__(self, code, message="temporary failure"):
        super().__init__(message)
        self.code = code
        self.message = message
        self.details = message


class StoryGenerationRetryTests(unittest.TestCase):
    def setUp(self):
        self.client = Mock()
        self.client.models.generate_content = Mock()
        self.client_patch = patch.object(main, "client", self.client)
        self.client_patch.start()
        self.addCleanup(self.client_patch.stop)

    def test_retries_429_and_503_with_exponential_backoff(self):
        self.client.models.generate_content.side_effect = [
            FakeApiError(503),
            FakeApiError(429),
            SimpleNamespace(text="Generated story"),
        ]
        with patch.dict(
            os.environ,
            {"GEMINI_MODEL": "primary-model", "GEMINI_FALLBACK_MODEL": ""},
        ), patch.object(main.time, "sleep") as sleep:
            story = main.generate_story_text("prompt")

        self.assertEqual(story, "Generated story")
        self.assertEqual(
            [
                call.kwargs["model"]
                for call in self.client.models.generate_content.call_args_list
            ],
            ["primary-model"] * 3,
        )
        self.assertEqual([call.args[0] for call in sleep.call_args_list], [1, 2])

    def test_uses_configured_fallback_after_primary_remains_unavailable(self):
        self.client.models.generate_content.side_effect = [
            FakeApiError(503),
            FakeApiError(503),
            SimpleNamespace(text="Fallback story"),
        ]
        with patch.dict(
            os.environ,
            {
                "GEMINI_MODEL": "primary-model",
                "GEMINI_FALLBACK_MODEL": "configured-fallback",
            },
        ), patch.object(main.time, "sleep") as sleep:
            story = main.generate_story_text("prompt")

        self.assertEqual(story, "Fallback story")
        self.assertEqual(
            [
                call.kwargs["model"]
                for call in self.client.models.generate_content.call_args_list
            ],
            ["primary-model", "primary-model", "configured-fallback"],
        )
        sleep.assert_called_once_with(1)

    def test_unsupported_primary_model_uses_configured_fallback(self):
        self.client.models.generate_content.side_effect = [
            FakeApiError(404, "model not found"),
            SimpleNamespace(text="Fallback story"),
        ]
        with patch.dict(
            os.environ,
            {
                "GEMINI_MODEL": "unsupported-primary",
                "GEMINI_FALLBACK_MODEL": "configured-fallback",
            },
        ):
            story = main.generate_story_text("prompt")

        self.assertEqual(story, "Fallback story")
        self.assertEqual(
            [
                call.kwargs["model"]
                for call in self.client.models.generate_content.call_args_list
            ],
            ["unsupported-primary", "configured-fallback"],
        )

    def test_retries_other_5xx_errors(self):
        self.client.models.generate_content.side_effect = [
            FakeApiError(502),
            SimpleNamespace(text="Generated story"),
        ]
        with patch.dict(os.environ, {"GEMINI_FALLBACK_MODEL": ""}), patch.object(
            main.time, "sleep"
        ) as sleep:
            story = main.generate_story_text("prompt")

        self.assertEqual(story, "Generated story")
        self.assertEqual(self.client.models.generate_content.call_count, 2)
        sleep.assert_called_once_with(1)

    def test_non_temporary_failure_is_not_retried_or_exposed(self):
        self.client.models.generate_content.side_effect = FakeApiError(
            401, "private server response"
        )
        with patch.dict(os.environ, {"GEMINI_FALLBACK_MODEL": ""}), patch.object(
            main.time, "sleep"
        ) as sleep:
            with self.assertRaises(main.StoryGenerationUnavailable) as raised:
                main.generate_story_text("prompt")

        self.client.models.generate_content.assert_called_once()
        sleep.assert_not_called()
        self.assertNotIn("private server response", str(raised.exception))

    def test_exhausted_attempts_return_safe_user_facing_error(self):
        self.client.models.generate_content.side_effect = [
            FakeApiError(503),
            FakeApiError(503),
            FakeApiError(404, "private server response"),
        ]
        with patch.dict(
            os.environ,
            {
                "GEMINI_MODEL": "primary-model",
                "GEMINI_FALLBACK_MODEL": "configured-fallback",
            },
        ), patch.object(main.time, "sleep"):
            with self.assertRaises(main.HTTPException) as raised:
                main.generate_story(
                    main.StoryRequest(idea="A film idea", provider="gemini")
                )

        self.assertEqual(raised.exception.status_code, 503)
        self.assertEqual(raised.exception.detail, main.UNAVAILABLE_MESSAGE)
        self.assertNotIn("private server response", raised.exception.detail)
        self.assertEqual(self.client.models.generate_content.call_count, 3)
        self.assertEqual(
            [
                call.kwargs["model"]
                for call in self.client.models.generate_content.call_args_list
            ],
            ["primary-model", "primary-model", "configured-fallback"],
        )

    def test_prompt_and_story_response_contract_remain_unchanged(self):
        self.client.models.generate_content.return_value = SimpleNamespace(
            text="Generated story"
        )
        with patch.dict(os.environ, {"GEMINI_FALLBACK_MODEL": ""}):
            response = main.generate_story(
                    main.StoryRequest(idea="A film idea", provider="gemini")
                )

        self.assertEqual(response, {"story": "Generated story"})
        kwargs = self.client.models.generate_content.call_args.kwargs
        self.assertEqual(kwargs["model"], main.DEFAULT_GEMINI_MODEL)
        self.assertIn("Story idea: A film idea", kwargs["contents"])
        self.assertIn("Three-act story structure", kwargs["contents"])


class BlenderIntegrationTests(unittest.TestCase):
    def test_status_reports_missing_blender_without_claiming_availability(self):
        with patch.object(main, "_find_blender_executable", return_value=None):
            status = main.blender_status()
        self.assertFalse(status["available"])
        self.assertIsNone(status["path"])
        self.assertIn("not found", status["message"])

    def test_render_rejects_missing_project_and_output_validation(self):
        with patch.object(main, "_find_blender_executable", return_value=Path("C:/Blender/blender.exe")):
            with patch.object(main, "_is_allowed_path", return_value=True):
                with tempfile.TemporaryDirectory() as directory:
                    missing_project = str(Path(directory) / "missing.blend")
                    output = str(Path(directory) / "frames")
                    with self.assertRaises(Exception) as raised:
                        main.start_blender_render(
                            main.BlenderRenderRequest(
                                project_path=missing_project,
                                output_directory=output,
                                start_frame=1,
                                end_frame=2,
                            )
                        )
        self.assertEqual(raised.exception.status_code, 404)


class BlenderPathRestrictionTests(unittest.TestCase):
    """Path restriction: endpoints must reject paths outside allowed directories."""

    def test_is_allowed_path_accepts_inside_and_rejects_traversal(self):
        """_is_allowed_path resolves '..' — an escaped path is not allowed."""
        with tempfile.TemporaryDirectory() as d:
            allowed_root = Path(d) / "media"
            allowed_root.mkdir()
            with patch.object(main, "_media_root", return_value=allowed_root):
                with patch.object(main, "_temp_root", return_value=Path(d) / "temp"):
                    with patch.object(main.studio, "projects_root", return_value=Path(d) / "projects"):
                        inside = allowed_root / "subdir" / "project.blend"
                        self.assertTrue(main._is_allowed_path(inside))
                        escaped = allowed_root / ".." / ".." / "secret"
                        self.assertFalse(main._is_allowed_path(escaped))

    def test_open_blender_returns_400_for_disallowed_path(self):
        with patch.object(main, "_find_blender_executable", return_value=Path("C:/Blender/blender.exe")):
            with patch.object(main, "_is_allowed_path", return_value=False):
                with self.assertRaises(Exception) as raised:
                    main.open_blender(main.BlenderOpenRequest(path="C:/secret/project.blend"))
        self.assertEqual(raised.exception.status_code, 400)

    def test_render_returns_400_for_disallowed_project_path(self):
        with tempfile.TemporaryDirectory() as d:
            with patch.object(main, "_find_blender_executable", return_value=Path("C:/Blender/blender.exe")):
                with patch.object(main, "_is_allowed_path", return_value=False):
                    with self.assertRaises(Exception) as raised:
                        main.start_blender_render(
                            main.BlenderRenderRequest(
                                project_path=str(Path(d) / "project.blend"),
                                output_directory=str(Path(d) / "frames"),
                                start_frame=1,
                                end_frame=2,
                            )
                        )
        self.assertEqual(raised.exception.status_code, 400)

    def test_render_returns_400_for_disallowed_output_directory(self):
        with tempfile.TemporaryDirectory() as d:
            blend = Path(d) / "project.blend"
            blend.touch()
            with patch.object(main, "_find_blender_executable", return_value=Path("C:/Blender/blender.exe")):
                # First call (project path) → allowed; second call (output dir) → rejected
                with patch.object(main, "_is_allowed_path", side_effect=[True, False]):
                    with self.assertRaises(Exception) as raised:
                        main.start_blender_render(
                            main.BlenderRenderRequest(
                                project_path=str(blend),
                                output_directory=str(Path(d) / ".." / ".." / "frames"),
                                start_frame=1,
                                end_frame=2,
                            )
                        )
        self.assertEqual(raised.exception.status_code, 400)


if __name__ == "__main__":
    unittest.main()
