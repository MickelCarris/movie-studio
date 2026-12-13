"""Tests for the dialogue-script parser (character/voice/expression).

These are deterministic (no Ollama, no network, no GPU), so they can run
anywhere, including the cloud sandbox with no phone attached -- unlike the
Kaggle/Edge-TTS/Whisper paths, there is no excuse not to actually run these
before claiming this feature works.
"""
import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).parent.parent))  # repo root on path

from storyforge.backend.app.planner import (
    parse_dialogue_script, assign_character_voices, make_scenes, _detect_mood,
)


class TestDialogueParsing(unittest.TestCase):
    STORY = (
        "Steve(Father): Hey, alex where have you been?\n"
        "Alex(son): That's none of your business dad. (Angrily)\n"
        "Steve(Father): Watch your tone with me. (Sternly)\n"
    )

    def test_no_dialogue_returns_none(self):
        self.assertIsNone(parse_dialogue_script("Once upon a time, a boy walked into the forest.", "en"))

    def test_detects_both_characters(self):
        scenes, characters = parse_dialogue_script(self.STORY, "en")
        names = {c["name"] for c in characters}
        self.assertEqual(names, {"Steve", "Alex"})
        self.assertEqual(len(scenes), 3)

    def test_character_role_captured(self):
        _, characters = parse_dialogue_script(self.STORY, "en")
        by_name = {c["name"]: c for c in characters}
        self.assertEqual(by_name["Steve"]["role"], "Father")
        self.assertEqual(by_name["Alex"]["role"], "son")

    def test_each_character_gets_own_voice(self):
        _, characters = parse_dialogue_script(self.STORY, "en")
        voices = {c["name"]: c["voice_id"] for c in characters}
        self.assertNotEqual(voices["Steve"], voices["Alex"])
        # Both read as male from role hints -> different voices from the
        # English male pool, not the same id with no differentiation.
        self.assertIn("en-US-", voices["Steve"])
        self.assertIn("en-US-", voices["Alex"])

    def test_mood_tag_stripped_and_captured_as_expression(self):
        scenes, _ = parse_dialogue_script(self.STORY, "en")
        alex_line = next(s for s in scenes if s["character"] == "Alex")
        self.assertNotIn("(", alex_line["narration"])
        self.assertNotIn("Angrily", alex_line["narration"])
        self.assertEqual(alex_line["expression"], "angry")

    def test_expression_falls_back_to_mood_detector_when_no_tag(self):
        story = "Mara(Daughter): I can't stop crying since you left.\n"
        scenes, _ = parse_dialogue_script(story, "en")
        self.assertEqual(scenes[0]["expression"], "sad")  # "crying" -> sad mood -> sad expression

    def test_same_gender_characters_get_distinct_pitch_for_indian_language(self):
        story = (
            "Kumar(Uncle): Where is the file?\n"
            "Raj(Brother): I kept it on the table.\n"
        )
        _, characters = parse_dialogue_script(story, "ta")
        by_name = {c["name"]: c for c in characters}
        # Tamil Edge TTS only has one male voice -> same voice id, but
        # different pitch/rate so they're still told apart.
        self.assertEqual(by_name["Kumar"]["voice_id"], by_name["Raj"]["voice_id"])
        self.assertNotEqual(
            (by_name["Kumar"]["voice_rate"], by_name["Kumar"]["voice_pitch"]),
            (by_name["Raj"]["voice_rate"], by_name["Raj"]["voice_pitch"]),
        )

    def test_unknown_gender_characters_alternate(self):
        story = (
            "Alex(friend): Did you see that?\n"
            "Sam(friend): See what?\n"
        )
        _, characters = parse_dialogue_script(story, "en")
        genders = [c["voice_id"] for c in characters]
        self.assertNotEqual(genders[0], genders[1])

    def test_visual_prompt_includes_fixed_character_description(self):
        scenes, characters = parse_dialogue_script(self.STORY, "en")
        steve = next(c for c in characters if c["name"] == "Steve")
        for s in scenes:
            if s["character"] == "Steve":
                self.assertIn(steve["description"], s["visual_prompt"])

    def test_description_asks_for_a_visible_name_tag(self):
        _, characters = parse_dialogue_script(self.STORY, "en")
        for c in characters:
            self.assertIn(f'"{c["name"]}"', c["description"])
            self.assertIn("name tag", c["description"].lower())

    def test_addressed_character_mentioned_in_prompt(self):
        scenes, _ = parse_dialogue_script(self.STORY, "en")
        first = scenes[0]
        self.assertEqual(first["character"], "Steve")
        self.assertIn("Alex", first["visual_prompt"])  # "Hey, alex..." references Alex

    def test_plain_narration_lines_still_work_mixed_in(self):
        story = "The sun was setting.\nSteve(Father): Let's go home.\n"
        scenes, characters = parse_dialogue_script(story, "en")
        self.assertIsNone(scenes[0]["character"])
        self.assertEqual(scenes[1]["character"], "Steve")
        self.assertEqual(len(characters), 1)

    def test_reassigning_voices_preserves_reference_image(self):
        _, characters = parse_dialogue_script(self.STORY, "en")
        characters[0]["reference_image_path"] = "assets/steve.jpg"
        reassigned = assign_character_voices(characters, "ta")
        self.assertEqual(reassigned[0]["reference_image_path"], "assets/steve.jpg")
        # and voice should now come from the Tamil pool, not English
        self.assertTrue(reassigned[0]["voice_id"].startswith("ta-IN-"))


class TestMakeScenesRouting(unittest.IsolatedAsyncioTestCase):
    async def test_dialogue_story_skips_ollama_entirely(self):
        # No Ollama running in this sandbox at all; if this routed to the
        # Ollama/keyword path it would either hang or silently fall back to
        # keyword-split (destroying character attribution). It must come
        # back instantly via the deterministic path.
        scenes, characters, engine = await make_scenes(
            "Steve(Father): Hey, alex where have you been?\n"
            "Alex(son): That's none of your business dad. (Angrily)\n",
            "en",
        )
        self.assertEqual(engine, "dialogue-script")
        self.assertEqual(len(characters), 2)
        self.assertEqual(scenes[1]["expression"], "angry")

    async def test_plain_story_falls_back_to_keyword_split(self):
        # No Ollama reachable here -> must fall back cleanly, same as before.
        scenes, characters, engine = await make_scenes(
            "The sun was setting over the quiet village.", "en")
        self.assertEqual(engine, "keyword-fallback")
        self.assertEqual(characters, [])
        self.assertTrue(scenes)


if __name__ == "__main__":
    unittest.main()
