"""Tests that create_all_voices actually picks each character's own
voice/rate/pitch, without needing Edge TTS network access (the real
synthesis call is mocked out, same idea as test_voice.py in the main
movie-studio project)."""
import sys
import unittest
from pathlib import Path
from unittest.mock import AsyncMock, patch
import tempfile

sys.path.insert(0, str(Path(__file__).parent.parent))

from storyforge.backend.app.media import create_all_voices


class TestCreateAllVoicesPerCharacter(unittest.IsolatedAsyncioTestCase):
    async def test_character_voice_overrides_default(self):
        scenes = [
            {"scene_number": 1, "narration": "Hey Alex.", "character": "Steve"},
            {"scene_number": 2, "narration": "Not your business.", "character": "Alex"},
            {"scene_number": 3, "narration": "The wind blew.", "character": None},
        ]
        characters = [
            {"name": "Steve", "voice_id": "en-US-GuyNeural", "voice_rate": "+0%", "voice_pitch": "+0Hz"},
            {"name": "Alex", "voice_id": "en-US-DavisNeural", "voice_rate": "-6%", "voice_pitch": "-20Hz"},
        ]
        calls = []

        async def fake_create(text, output, voice, rate, pitch):
            calls.append((output.name, voice, rate, pitch))
            output.parent.mkdir(parents=True, exist_ok=True)
            output.write_bytes(b"fake-mp3")

        with tempfile.TemporaryDirectory() as tmp:
            folder = Path(tmp)
            with patch("storyforge.backend.app.media.create_voice_for_scene", fake_create):
                await create_all_voices(
                    scenes, folder, "en-US-AriaNeural", "+0%", "+0Hz",
                    characters=characters,
                )

        by_file = {name: (voice, rate, pitch) for name, voice, rate, pitch in calls}
        self.assertEqual(by_file["voice_001.mp3"], ("en-US-GuyNeural", "+0%", "+0Hz"))
        self.assertEqual(by_file["voice_002.mp3"], ("en-US-DavisNeural", "-6%", "-20Hz"))
        # Narration-only scene (no character) keeps the project-wide default voice.
        self.assertEqual(by_file["voice_003.mp3"], ("en-US-AriaNeural", "+0%", "+0Hz"))

    async def test_no_characters_list_behaves_like_before(self):
        scenes = [{"scene_number": 1, "narration": "Hello.", "character": None}]
        calls = []

        async def fake_create(text, output, voice, rate, pitch):
            calls.append((voice, rate, pitch))
            output.parent.mkdir(parents=True, exist_ok=True)
            output.write_bytes(b"fake-mp3")

        with tempfile.TemporaryDirectory() as tmp:
            folder = Path(tmp)
            with patch("storyforge.backend.app.media.create_voice_for_scene", fake_create):
                await create_all_voices(scenes, folder, "en-US-AriaNeural", "+0%", "+0Hz")

        self.assertEqual(calls, [("en-US-AriaNeural", "+0%", "+0Hz")])


if __name__ == "__main__":
    unittest.main()
