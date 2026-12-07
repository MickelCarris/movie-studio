"""Tests for Movie Brain AI with a simulated Ollama and Gemini (no network)."""

import json
import os
import subprocess
import sys
import unittest
from pathlib import Path
from types import SimpleNamespace
from unittest.mock import Mock, patch

import httpx
from fastapi.testclient import TestClient

os.environ.setdefault("GEMINI_API_KEY", "unit-test-key")

from backend import brain, main  # noqa: E402

CONTEXT = {
    "assets": [
        {"filename": "beach.mp4", "duration_seconds": 12},
        {"filename": "city.mov", "duration_seconds": 8},
    ],
    "timeline": [
        {"position": 1, "filename": "beach.mp4", "start_seconds": 0, "end_seconds": 12, "source_duration_seconds": 12},
        {"position": 2, "filename": "city.mov", "start_seconds": 0, "end_seconds": 8, "source_duration_seconds": 8},
        {"position": 3, "filename": "beach.mp4", "start_seconds": 2, "end_seconds": 6, "source_duration_seconds": 12},
    ],
    "characters": ["Maya"],
    "has_story": True,
    "music_files": [{"filename": "calm_piano.mp3", "duration_seconds": 90}],
    "has_music": True,
}


def ollama_reply(actions):
    """A fake httpx response shaped like Ollama's /api/chat reply."""
    return httpx.Response(
        200,
        json={"message": {"role": "assistant", "content": json.dumps({"actions": actions})}},
        request=httpx.Request("POST", "http://127.0.0.1:11434/api/chat"),
    )


def ctx():
    return brain.BrainContext.model_validate(CONTEXT)


class ValidationTests(unittest.TestCase):
    def check(self, **fields):
        return brain.validate_action(brain.BrainAction(**fields), ctx())

    def test_valid_actions_pass_through(self):
        cases = [
            dict(action="remove_clip", clip=3),
            dict(action="trim_clip", clip=1, start=0, end=5),
            dict(action="split_clip", clip=1, at=4),
            dict(action="reorder_clip", clip=2, to_position=1),
            dict(action="set_volume", volume_percent=50),
            dict(action="set_volume", clip=2, volume_percent=0),
            dict(action="add_music", music="calm_piano", volume_percent=30),
            dict(action="add_title", text="The End", at=10, duration_seconds=3),
            dict(action="set_volume", target="music", volume_percent=30),
            dict(action="fade", target="movie", direction="out", seconds=2),
            dict(action="add_credits", text="Directed by Maya"),
            dict(action="add_transition", style="crossfade", seconds=1),
            dict(action="set_export", resolution="1080p", aspect="9:16"),
            dict(action="undo"),
            dict(action="redo"),
            dict(action="export"),
            dict(action="write_story", idea="a lost dog", genre="Drama"),
            dict(action="create_character", name="Leo", role="hero"),
            dict(action="generate_shotlist", max_shots=6),
        ]
        for fields in cases:
            with self.subTest(fields=fields):
                self.assertEqual(self.check(**fields).action, fields["action"])

    def test_problems_become_clarify_questions(self):
        cases = [
            (dict(action="remove_clip", clip=9), "no clip 9"),
            (dict(action="remove_clip"), "which clip"),
            (dict(action="trim_clip", clip=2, start=0, end=20), "only 8.0 seconds"),
            (dict(action="trim_clip", clip=1, start=5, end=2), "before the end"),
            (dict(action="split_clip", clip=3, at=8), "between 2.0 and 6.0"),
            (dict(action="reorder_clip", clip=1, to_position=7), "which position"),
            (dict(action="set_volume", volume_percent=500), "volume"),
            (dict(action="add_title", text="  "), "title say"),
            (dict(action="add_clip", asset="missing.mp4"), "can't find"),
            (dict(action="create_character"), "called"),
            (dict(action="write_story"), "about"),
            (dict(action="trim_clip", clip=2, start=0, end=8), "how long"),
            (dict(action="fade", target="clip", clip=9), "no clip 9"),
            (dict(action="add_title", text="Hi", at=99), "when should"),
            (dict(action="add_title", text="Hi", color="sparkly"), "colour"),
            (dict(action="add_transition", style="spin"), "which transition"),
            (dict(action="add_transition", clip=3), "between clips"),
            (dict(action="set_export", resolution="4k"), "720p or 1080p"),
            (dict(action="set_export"), "which export"),
        ]
        for fields, expected in cases:
            with self.subTest(fields=fields):
                result = self.check(**fields)
                self.assertEqual(result.action, "clarify")
                self.assertIn(expected, result.question.lower())

    def test_title_placement_end_is_computed_from_movie_length(self):
        # Sequence is 12 + 8 + 4 = 24 seconds.
        result = self.check(action="add_title", text="The End", placement="end", duration_seconds=3, color="red")
        self.assertEqual((result.at, result.duration_seconds, result.color), (21, 3, "#FF3B30"))
        start = self.check(action="add_title", text="Hi")
        self.assertEqual((start.at, start.placement, start.screen_position, start.size), (0, "start", "center", "medium"))

    def test_credits_go_at_the_end(self):
        result = self.check(action="add_credits", text="Directed by Maya")
        self.assertEqual((result.at, result.duration_seconds), (16, 8))

    def test_music_needs_an_imported_file_and_resolves_names(self):
        self.assertEqual(self.check(action="add_music", music="piano").music, "calm_piano.mp3")
        # Small models invent file names; with one file we use it.
        self.assertEqual(self.check(action="add_music", music="ambient_nature.mp3").music, "calm_piano.mp3")
        empty = brain.BrainContext.model_validate({**CONTEXT, "music_files": [], "has_music": False})
        result = brain.validate_action(brain.BrainAction(action="add_music", music="x"), empty)
        self.assertIn("import a music file", result.question.lower())
        lower = brain.validate_action(brain.BrainAction(action="set_volume", target="music", volume_percent=20), empty)
        self.assertIn("no music", lower.question.lower())

    def test_transition_styles_are_normalised(self):
        self.assertEqual(self.check(action="add_transition", style="fade to black").style, "fade_black")
        self.assertEqual(self.check(action="add_transition", style="dissolve").style, "crossfade")

    def test_prompt_examples_do_not_copy_live_check_sentences(self):
        from backend import brain_live_check

        examples = {text.lower() for text, _ in brain.EXAMPLES}
        for sentence in (
            brain_live_check.SENTENCES
            + brain_live_check.NEW_SENTENCES
            + brain_live_check.LATEST_SENTENCES
        ):
            self.assertNotIn(sentence.lower(), examples)

    def test_clip_from_text(self):
        cases = {
            "mute the second clip": 2,
            "fade out clip 3": 3,
            "remove the last clip": 3,
            "trim the 1st clip": 1,
            "put clip 2 before clip 1": None,
            "lower the music": None,
        }
        for text, expected in cases.items():
            with self.subTest(text=text):
                self.assertEqual(brain.clip_from_text(text, 3), expected)

    def test_interpret_context_includes_workspace_selection_and_recent_requests(self):
        context = brain.BrainContext(
            workspace="story",
            selected_assets=["harbor.mp4"],
            recent_instructions=["Create a harbor scene."],
        )

        payload = json.loads(brain._context_text(context))

        self.assertEqual(payload["workspace"], "story")
        self.assertEqual(payload["selected_assets"], ["harbor.mp4"])
        self.assertEqual(payload["recent_instructions"], ["Create a harbor scene."])

    @patch("backend.brain.httpx.post")
    def test_missing_clip_number_is_taken_from_the_sentence(self, post):
        post.return_value = ollama_reply([{"action": "set_volume", "target": "clip", "volume_percent": 0}])
        result = brain.interpret(brain.InterpretRequest(text="mute the second clip", context=ctx()))
        self.assertEqual(result["actions"], [{"action": "set_volume", "clip": 2, "target": "clip", "volume_percent": 0.0}])

    @patch("backend.brain.httpx.post")
    def test_music_added_earlier_in_the_plan_can_be_changed(self, post):
        post.return_value = ollama_reply([
            {"action": "add_music", "music": "calm_piano.mp3"},
            {"action": "set_volume", "target": "music", "volume_percent": 20},
        ])
        no_music = brain.BrainContext.model_validate({**CONTEXT, "has_music": False})
        result = brain.interpret(brain.InterpretRequest(text="add the piano music quietly", context=no_music))
        self.assertEqual([a["action"] for a in result["actions"]], ["add_music", "set_volume"])

    def test_add_clip_resolves_partial_name_to_real_file(self):
        self.assertEqual(self.check(action="add_clip", asset="city").asset, "city.mov")

    def test_shotlist_without_story_or_idea_asks(self):
        empty = brain.BrainContext()
        result = brain.validate_action(brain.BrainAction(action="generate_shotlist"), empty)
        self.assertEqual(result.action, "clarify")

    def test_empty_sequence_asks_to_add_clip_first(self):
        result = brain.validate_action(
            brain.BrainAction(action="remove_clip", clip=1), brain.BrainContext()
        )
        self.assertIn("empty", result.question.lower())


class SubtitleActionTests(unittest.TestCase):
    """make_subtitles: Movie Brain asks the editor to run offline Whisper."""

    def check(self, **fields):
        return brain.validate_action(brain.BrainAction(**fields), ctx())

    def test_language_names_become_whisper_codes(self):
        cases = {None: "auto", "English": "en", "tamil": "ta", "Hindi": "hi", "ja": "ja", "Mandarin": "zh"}
        for given, code in cases.items():
            with self.subTest(given=given):
                result = self.check(action="make_subtitles", language=given)
                self.assertEqual(result.action, "make_subtitles")
                self.assertEqual(result.language, code)

    def test_codes_match_the_backend_subtitle_languages(self):
        from backend import studio

        self.assertEqual(set(brain.SUBTITLE_LANGUAGE_NAMES.values()), studio.SUBTITLE_LANGUAGES)
        self.assertEqual(set(brain.SUBTITLE_LANGUAGE_LABELS), studio.SUBTITLE_LANGUAGES)

    def test_unsupported_language_asks(self):
        result = self.check(action="make_subtitles", language="Klingon")
        self.assertEqual(result.action, "clarify")
        self.assertIn("Tamil", result.question)

    def test_empty_sequence_asks(self):
        result = brain.validate_action(brain.BrainAction(action="make_subtitles"), brain.BrainContext())
        self.assertEqual(result.action, "clarify")
        self.assertIn("Add clips", result.question)

    def test_action_is_in_the_prompt(self):
        self.assertIn("make_subtitles", brain.SYSTEM_PROMPT)

    @patch("backend.brain.httpx.post")
    def test_add_subtitles(self, post):
        post.return_value = ollama_reply([{"action": "make_subtitles"}])
        result = brain.interpret(brain.InterpretRequest(text="add subtitles", context=ctx()))
        self.assertEqual(result["actions"], [{"action": "make_subtitles", "language": "auto"}])

    @patch("backend.brain.httpx.post")
    def test_language_in_the_sentence_is_kept_when_the_model_drops_it(self, post):
        post.return_value = ollama_reply([{"action": "make_subtitles"}])
        result = brain.interpret(brain.InterpretRequest(text="make subtitles in English", context=ctx()))
        self.assertEqual(result["actions"], [{"action": "make_subtitles", "language": "en"}])


class ParseTests(unittest.TestCase):
    def test_accepts_code_fence_single_object_and_unknown_action(self):
        self.assertEqual(brain._parse_actions('```json\n{"actions":[{"action":"export"}]}\n```')[0].action, "export")
        self.assertEqual(brain._parse_actions('{"action":"export"}')[0].action, "export")
        unknown = brain._parse_actions('{"actions":[{"action":"fly_drone"}]}')[0]
        self.assertEqual(unknown.action, "clarify")
        self.assertIn("fly_drone", unknown.question)

    def test_invalid_json_raises_friendly_error(self):
        with self.assertRaises(brain.BrainAIError) as raised:
            brain._parse_actions("not json at all")
        self.assertEqual(raised.exception.code, "ai_bad_output")

    def test_caps_number_of_actions(self):
        raw = json.dumps({"actions": [{"action": "export"}] * 20})
        self.assertEqual(len(brain._parse_actions(raw)), brain.MAX_ACTIONS)


class OllamaTests(unittest.TestCase):
    def setUp(self):
        patcher = patch.dict(os.environ, {"MOVIE_BRAIN_PROVIDER": "", "MOVIE_BRAIN_MODEL": ""})
        patcher.start()
        self.addCleanup(patcher.stop)

    @patch("backend.brain.httpx.post")
    def test_multi_step_sentence_becomes_checked_actions(self, post):
        post.return_value = ollama_reply(
            [
                {"action": "remove_clip", "clip": 3},
                {"action": "trim_clip", "clip": 1, "start": 0, "end": 5},
                {"action": "export"},
            ]
        )
        request = brain.InterpretRequest(
            text="remove the last clip, cut the first one to 5 seconds and save it",
            context=ctx(),
        )
        result = brain.interpret(request)
        self.assertEqual(result["provider"], "ollama")
        self.assertEqual([a["action"] for a in result["actions"]], ["remove_clip", "trim_clip", "export"])

        payload = post.call_args.kwargs["json"]
        self.assertEqual(payload["model"], brain.DEFAULT_OLLAMA_MODEL)
        self.assertFalse(payload["stream"])
        self.assertFalse(payload["think"])
        self.assertEqual(payload["format"]["type"], "object")
        self.assertIn("beach.mp4", payload["messages"][1]["content"])
        self.assertTrue(post.call_args.args[0].endswith("/api/chat"))

    @patch("backend.brain.httpx.post", side_effect=httpx.ConnectError("refused"))
    def test_ollama_not_running_message(self, _post):
        with self.assertRaises(brain.BrainAIError) as raised:
            brain.interpret(brain.InterpretRequest(text="export"))
        self.assertEqual(raised.exception.code, "ollama_not_running")
        self.assertIn("Start menu", raised.exception.message)

    @patch("backend.brain.httpx.post")
    def test_missing_model_tells_exact_pull_command(self, post):
        post.return_value = httpx.Response(
            404, text='{"error":"model \\"x\\" not found, try pulling it first"}',
            request=httpx.Request("POST", "http://x"),
        )
        with self.assertRaises(brain.BrainAIError) as raised:
            brain.interpret(brain.InterpretRequest(text="export"))
        self.assertEqual(raised.exception.code, "ollama_model_missing")
        self.assertIn(f"ollama pull {brain.DEFAULT_OLLAMA_MODEL}", raised.exception.message)

    @patch("backend.brain.httpx.post", side_effect=httpx.ReadTimeout("slow"))
    def test_timeout_message(self, _post):
        with self.assertRaises(brain.BrainAIError) as raised:
            brain.interpret(brain.InterpretRequest(text="export"))
        self.assertEqual(raised.exception.code, "ai_timeout")

    @patch("backend.brain.httpx.get")
    def test_status_reports_running_and_installed(self, get):
        get.return_value = httpx.Response(
            200,
            json={"models": [{"name": brain.DEFAULT_OLLAMA_MODEL}]},
            request=httpx.Request("GET", "http://x"),
        )
        status = brain.ollama_status()
        self.assertTrue(status["running"])
        self.assertTrue(status["model_installed"])

    @patch("backend.brain.httpx.get", side_effect=httpx.ConnectError("refused"))
    def test_status_reports_not_running(self, _get):
        status = brain.ollama_status()
        self.assertFalse(status["running"])
        self.assertIn("isn't running", status["message"])


class GeminiTests(unittest.TestCase):
    def test_gemini_used_only_when_chosen(self):
        fake = Mock()
        fake.models.generate_content.return_value = SimpleNamespace(
            text=json.dumps({"actions": [{"action": "export"}]})
        )
        call = brain.gemini_json_caller(fake, "gemini-test")
        with patch("backend.brain.httpx.post") as post:
            result = brain.interpret(
                brain.InterpretRequest(text="export", provider="gemini"), gemini_call=call
            )
        post.assert_not_called()
        self.assertEqual(result["actions"], [{"action": "export"}])

    def test_gemini_without_key_explains_it_is_optional(self):
        with self.assertRaises(brain.BrainAIError) as raised:
            brain.interpret(brain.InterpretRequest(text="export", provider="gemini"), gemini_call=None)
        self.assertEqual(raised.exception.code, "gemini_not_configured")

    def test_gemini_errors_are_generic(self):
        fake = Mock()
        fake.models.generate_content.side_effect = RuntimeError("secret account detail")
        call = brain.gemini_json_caller(fake, "gemini-test")
        with self.assertRaises(brain.BrainAIError) as raised:
            call("prompt")
        self.assertNotIn("secret", raised.exception.message)


class ShotlistTests(unittest.TestCase):
    @patch("backend.brain.httpx.post")
    def test_shotlist_is_numbered_and_clamped(self, post):
        shots = [
            {"number": 7, "scene": "Beach", "description": "Wide shot of waves", "camera": "wide", "duration_seconds": 99},
            {"number": 2, "scene": "Beach", "description": "Maya looks up", "camera": "close-up", "duration_seconds": 3, "characters": ["Maya"]},
            {"number": 3, "description": "   "},
        ]
        post.return_value = httpx.Response(
            200,
            json={"message": {"content": json.dumps({"shots": shots})}},
            request=httpx.Request("POST", "http://x"),
        )
        result = brain.shotlist(brain.ShotlistRequest(story="Maya at the beach."))
        self.assertEqual([s["number"] for s in result["shots"]], [1, 2])
        self.assertEqual(result["shots"][0]["duration_seconds"], 30)
        self.assertEqual(result["total_seconds"], 33)

    def test_shotlist_needs_story_or_idea(self):
        with self.assertRaises(brain.BrainAIError) as raised:
            brain.shotlist(brain.ShotlistRequest())
        self.assertEqual(raised.exception.code, "no_story")


class EndpointTests(unittest.TestCase):
    def setUp(self):
        self.client = TestClient(main.app)

    @patch("backend.brain.httpx.post", side_effect=httpx.ConnectError("refused"))
    def test_interpret_endpoint_returns_structured_error(self, _post):
        response = self.client.post("/brain/interpret", json={"text": "export"})
        self.assertEqual(response.status_code, 503)
        self.assertEqual(response.json()["detail"]["code"], "ollama_not_running")

    @patch("backend.brain.httpx.post")
    def test_interpret_endpoint_success(self, post):
        post.return_value = ollama_reply([{"action": "split_clip", "clip": 1, "at": 4}])
        response = self.client.post("/brain/interpret", json={"text": "split the first clip at 4 seconds", "context": CONTEXT})
        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.json()["actions"][0]["action"], "split_clip")

    @patch("backend.brain.httpx.get", side_effect=httpx.ConnectError("refused"))
    def test_status_endpoint(self, _get):
        body = self.client.get("/brain/status").json()
        self.assertEqual(body["default_provider"], "ollama")
        self.assertFalse(body["ollama"]["running"])

    @patch("backend.brain.httpx.post")
    def test_story_defaults_to_local_ai(self, post):
        post.return_value = httpx.Response(
            200, json={"message": {"content": "A local story"}}, request=httpx.Request("POST", "http://x")
        )
        response = self.client.post("/generate-story", json={"idea": "a robot"})
        self.assertEqual(response.json(), {"story": "A local story"})


class CharacterSheetTests(unittest.TestCase):
    """Stage B: character sheet included in Kaggle render packages."""

    def test_valid_actions_include_edit_and_scene(self):
        c = brain.BrainContext.model_validate({**CONTEXT, "scenes": ["Harbour at dawn"]})
        result = brain.validate_action(
            brain.BrainAction(action="edit_character", name="Maya", field="personality", new_value="confident"),
            c,
        )
        self.assertEqual(result.action, "edit_character")
        self.assertEqual(result.name, "Maya")
        self.assertEqual(result.field, "personality")
        self.assertEqual(result.new_value, "confident")

    def test_edit_character_unknown_name_asks(self):
        result = brain.validate_action(brain.BrainAction(action="edit_character", name="Zara"), ctx())
        self.assertEqual(result.action, "clarify")
        self.assertIn("Zara", result.question)
        self.assertIn("Maya", result.question)

    def test_edit_character_no_name_asks(self):
        result = brain.validate_action(brain.BrainAction(action="edit_character"), ctx())
        self.assertEqual(result.action, "clarify")
        self.assertIn("character", result.question.lower())

    def test_edit_character_partial_name_resolves(self):
        c = brain.BrainContext.model_validate({**CONTEXT, "characters": ["Maya Chen"]})
        result = brain.validate_action(
            brain.BrainAction(action="edit_character", name="maya", field="age", new_value="30"),
            c,
        )
        self.assertEqual(result.action, "edit_character")
        self.assertEqual(result.name, "Maya Chen")

    def test_edit_character_no_field_asks(self):
        result = brain.validate_action(
            brain.BrainAction(action="edit_character", name="Maya"), ctx()
        )
        self.assertEqual(result.action, "clarify")
        self.assertIn("field", result.question.lower())

    def test_edit_character_unknown_field_asks(self):
        result = brain.validate_action(
            brain.BrainAction(action="edit_character", name="Maya", field="shoes", new_value="red boots"),
            ctx(),
        )
        self.assertEqual(result.action, "clarify")
        self.assertIn("shoes", result.question)

    def test_edit_character_no_new_value_asks(self):
        result = brain.validate_action(
            brain.BrainAction(action="edit_character", name="Maya", field="clothing"),
            ctx(),
        )
        self.assertEqual(result.action, "clarify")
        self.assertIn("clothing", result.question.lower())

    def test_add_character_to_scene_valid(self):
        c = brain.BrainContext.model_validate({**CONTEXT, "scenes": ["Harbour at dawn"]})
        result = brain.validate_action(brain.BrainAction(action="add_character_to_scene", name="Maya", scene="Harbour at dawn"), c)
        self.assertEqual(result.action, "add_character_to_scene")
        self.assertEqual(result.name, "Maya")
        self.assertEqual(result.scene, "Harbour at dawn")

    def test_add_character_to_scene_no_scene_asks(self):
        c = brain.BrainContext.model_validate({**CONTEXT, "scenes": ["Harbour at dawn"]})
        result = brain.validate_action(brain.BrainAction(action="add_character_to_scene", name="Maya"), c)
        self.assertEqual(result.action, "clarify")
        self.assertIn("Harbour at dawn", result.question)

    def test_add_character_to_scene_unknown_scene_asks(self):
        c = brain.BrainContext.model_validate({**CONTEXT, "scenes": ["Harbour at dawn"]})
        result = brain.validate_action(brain.BrainAction(action="add_character_to_scene", name="Maya", scene="NonExistent"), c)
        self.assertEqual(result.action, "clarify")
        self.assertIn("NonExistent", result.question)

    def test_add_character_to_scene_partial_scene_resolves(self):
        c = brain.BrainContext.model_validate({**CONTEXT, "scenes": ["Harbour at dawn"]})
        result = brain.validate_action(brain.BrainAction(action="add_character_to_scene", name="Maya", scene="harbour"), c)
        self.assertEqual(result.action, "add_character_to_scene")
        self.assertEqual(result.scene, "Harbour at dawn")

    def test_add_character_to_scene_unknown_character_asks(self):
        c = brain.BrainContext.model_validate({**CONTEXT, "scenes": ["Harbour at dawn"]})
        result = brain.validate_action(brain.BrainAction(action="add_character_to_scene", name="Bob", scene="Harbour at dawn"), c)
        self.assertEqual(result.action, "clarify")
        self.assertIn("Bob", result.question)

    @patch("backend.brain.httpx.post")
    def test_edit_character_action_returned_by_interpret(self, post):
        post.return_value = ollama_reply([
            {"action": "edit_character", "name": "Maya", "field": "personality", "new_value": "serious"}
        ])
        c = brain.BrainContext.model_validate(CONTEXT)
        result = brain.interpret(brain.InterpretRequest(text="make Maya more serious", context=c))
        self.assertEqual(result["actions"][0]["action"], "edit_character")
        self.assertEqual(result["actions"][0]["name"], "Maya")
        self.assertEqual(result["actions"][0]["field"], "personality")

    @patch("backend.brain.httpx.post")
    def test_add_character_to_scene_returned_by_interpret(self, post):
        post.return_value = ollama_reply([{"action": "add_character_to_scene", "name": "Maya", "scene": "Market"}])
        c = brain.BrainContext.model_validate({**CONTEXT, "scenes": ["Market"]})
        result = brain.interpret(brain.InterpretRequest(text="add Maya to the Market scene", context=c))
        self.assertEqual(result["actions"][0]["action"], "add_character_to_scene")
        self.assertEqual(result["actions"][0]["scene"], "Market")

    def test_new_actions_in_system_prompt(self):
        self.assertIn("edit_character", brain.SYSTEM_PROMPT)
        self.assertIn("add_character_to_scene", brain.SYSTEM_PROMPT)


class NoKeyStartupTest(unittest.TestCase):
    def test_backend_starts_without_gemini_key(self):
        root = Path(__file__).resolve().parent.parent
        env = {k: v for k, v in os.environ.items() if k != "GEMINI_API_KEY"}
        code = (
            "import dotenv; dotenv.load_dotenv = lambda *a, **k: False\n"
            "from backend import main\n"
            "assert main.client is None\n"
            "print('started')\n"
        )
        result = subprocess.run(
            [sys.executable, "-c", code], cwd=root, env=env, capture_output=True, text=True, timeout=120
        )
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn("started", result.stdout)


if __name__ == "__main__":
    unittest.main()


class SetCinematicTest(unittest.TestCase):
    def test_set_cinematic_in_actions(self):
        self.assertIn("set_cinematic", brain.ACTIONS)
        self.assertIn("smart_vlog", brain.ACTIONS)

    def test_set_cinematic_in_system_prompt(self):
        self.assertIn("set_cinematic", brain.SYSTEM_PROMPT)
        self.assertIn("smart_vlog", brain.SYSTEM_PROMPT)

    def test_validate_set_cinematic_valid_grade(self):
        a = brain.BrainAction(action="set_cinematic", color_grade="warm")
        ctx = brain.BrainContext.model_validate(CONTEXT)
        result = brain.validate_action(a, ctx)
        self.assertEqual(result.action, "set_cinematic")
        self.assertEqual(result.color_grade, "warm")

    def test_validate_set_cinematic_invalid_grade_defaults_warm(self):
        a = brain.BrainAction(action="set_cinematic", color_grade="sunset")
        ctx = brain.BrainContext.model_validate(CONTEXT)
        result = brain.validate_action(a, ctx)
        self.assertEqual(result.color_grade, "warm")

    def test_validate_set_cinematic_all_fields(self):
        a = brain.BrainAction(
            action="set_cinematic",
            color_grade="cold",
            letterbox=True,
            grain=True,
            loudness_normalize=True,
            fade_in_seconds=1.5,
            fade_out_seconds=2.0,
        )
        ctx = brain.BrainContext.model_validate(CONTEXT)
        result = brain.validate_action(a, ctx)
        self.assertEqual(result.color_grade, "cold")
        self.assertTrue(result.letterbox)
        self.assertTrue(result.grain)
        self.assertEqual(result.fade_in_seconds, 1.5)

    def test_validate_smart_vlog_no_clips_clarifies(self):
        a = brain.BrainAction(action="smart_vlog", style="vlog", mood="epic", target_seconds=90)
        ctx = brain.BrainContext.model_validate({**CONTEXT, "library": []})
        result = brain.validate_action(a, ctx)
        self.assertEqual(result.action, "clarify")

    def test_validate_smart_vlog_with_clips(self):
        a = brain.BrainAction(action="smart_vlog", style="travel", mood="happy", target_seconds=60)
        ctx = brain.BrainContext.model_validate(CONTEXT)
        result = brain.validate_action(a, ctx)
        self.assertEqual(result.action, "smart_vlog")
        self.assertEqual(result.style, "travel")
        self.assertEqual(result.mood, "happy")
        self.assertEqual(result.target_seconds, 60)

    def test_validate_smart_vlog_invalid_style_defaults_vlog(self):
        a = brain.BrainAction(action="smart_vlog", style="wedding", mood="epic", target_seconds=90)
        ctx = brain.BrainContext.model_validate(CONTEXT)
        result = brain.validate_action(a, ctx)
        self.assertEqual(result.style, "vlog")

    def test_validate_smart_vlog_invalid_mood_defaults_epic(self):
        a = brain.BrainAction(action="smart_vlog", style="vlog", mood="angry", target_seconds=90)
        ctx = brain.BrainContext.model_validate(CONTEXT)
        result = brain.validate_action(a, ctx)
        self.assertEqual(result.mood, "epic")

    @patch("backend.brain.ollama_chat_json")
    def test_interpret_stunning_returns_smart_vlog(self, post):
        post.return_value = '[{"action": "smart_vlog", "style": "vlog", "mood": "epic", "target_seconds": 90, "voiceover": true}]'
        result = brain.interpret(brain.InterpretRequest(text="make it stunning", context=brain.BrainContext.model_validate(CONTEXT)))
        self.assertEqual(result["actions"][0]["action"], "smart_vlog")

    @patch("backend.brain.ollama_chat_json")
    def test_interpret_warm_colours_returns_set_cinematic(self, post):
        post.return_value = '[{"action": "set_cinematic", "color_grade": "warm", "grain": false}]'
        result = brain.interpret(brain.InterpretRequest(text="make the colours warm", context=brain.BrainContext.model_validate(CONTEXT)))
        self.assertEqual(result["actions"][0]["action"], "set_cinematic")
        self.assertEqual(result["actions"][0]["color_grade"], "warm")


class SmartClarifyTest(unittest.TestCase):
    """Tests for context-aware clarify messages (smarter errors)."""

    def test_clip_error_includes_sequence_positions(self):
        """When clip number is out of range, message lists available positions."""
        a = brain.BrainAction(action="remove_clip", clip=9)
        result = brain.validate_action(a, ctx())
        self.assertEqual(result.action, "clarify")
        self.assertIn("9", result.question)
        self.assertIn("1", result.question)  # lists positions

    def test_clip_none_message_lists_clips(self):
        """When clip is None for an op that needs one, message shows clip count."""
        a = brain.BrainAction(action="trim_clip", clip=None, end=5.0)
        result = brain.validate_action(a, ctx())
        self.assertEqual(result.action, "clarify")
        self.assertIn("3", result.question)  # 3 clips in fixture

    def test_add_clip_unknown_asset_shows_library(self):
        """When a named file isn't in the library, clarify lists what is."""
        a = brain.BrainAction(action="add_clip", asset="missing_file.mp4")
        result = brain.validate_action(a, ctx())
        self.assertEqual(result.action, "clarify")
        self.assertIn("beach.mp4", result.question)

    def test_add_clip_no_asset_shows_library(self):
        """When no asset given, clarify lists library."""
        a = brain.BrainAction(action="add_clip", asset=None)
        result = brain.validate_action(a, ctx())
        self.assertEqual(result.action, "clarify")
        self.assertIn("beach.mp4", result.question)

    def test_add_still_unknown_asset_shows_library(self):
        a = brain.BrainAction(action="add_still", asset="unknown.png", seconds=4)
        result = brain.validate_action(a, ctx())
        self.assertEqual(result.action, "clarify")
        self.assertIn("beach.mp4", result.question)

    def test_trim_no_end_shows_source_length(self):
        """trim_clip with no end shows source length in clarify message."""
        a = brain.BrainAction(action="trim_clip", clip=1, end=None)
        result = brain.validate_action(a, ctx())
        self.assertEqual(result.action, "clarify")
        self.assertIn("12", result.question)  # source is 12s

    def test_asset_list_helper_truncates(self):
        """_asset_list() truncates when library has more than max_items."""
        many_assets = [{"filename": f"clip{i}.mp4", "duration_seconds": 5} for i in range(10)]
        big_ctx = brain.BrainContext.model_validate({**CONTEXT, "assets": many_assets})
        result = brain._asset_list(big_ctx, max_items=6)
        self.assertIn("and 4 more", result)

    def test_asset_list_helper_all_shown(self):
        result = brain._asset_list(ctx(), max_items=6)
        self.assertIn("beach.mp4", result)
        self.assertIn("city.mov", result)
        self.assertNotIn("more", result)
