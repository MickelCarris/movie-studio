"""End-to-end check of the new character/voice/mood pipeline through the
real FastAPI app (fastapi==0.100.1 / pydantic<2, same as Termux), using the
TestClient. Only Edge TTS's actual network call is mocked -- everything
else (project creation, dialogue parsing, per-character voice assignment,
persistence, render_request.json) runs for real against a temp storage dir.
"""
import json
import os
import sys
import tempfile
import unittest
from unittest.mock import patch
from pathlib import Path

sys.path.insert(0, "/home/claude/movie-studio")

STORY = (
    "Steve(Father): Hey, alex where have you been?\n"
    "Alex(son): That's none of your business dad. (Angrily)\n"
)


class TestCharacterPipelineE2E(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.mkdtemp()
        os.environ["STORYFORGE_STORAGE"] = self.tmp
        # config.settings reads the env var at import time, so force a fresh
        # import of the whole app package for this test.
        for mod in list(sys.modules):
            if mod.startswith("storyforge.backend.app"):
                del sys.modules[mod]
        from fastapi.testclient import TestClient
        from storyforge.backend.app.main import app
        self.client = TestClient(app)

    def test_full_flow(self):
        r = self.client.post("/api/projects", json={
            "title": "Father and Son", "story": STORY,
            "language": "en", "voice_gender": "female",
        })
        self.assertEqual(r.status_code, 201, r.text)
        pid = r.json()["id"]

        r = self.client.post(f"/api/projects/{pid}/scenes")
        self.assertEqual(r.status_code, 200, r.text)
        body = r.json()
        self.assertEqual(body["engine"], "dialogue-script")
        self.assertEqual(len(body["characters"]), 2)
        self.assertEqual(body["scenes"][1]["expression"], "angry")
        steve_voice = next(c["voice_id"] for c in body["characters"] if c["name"] == "Steve")
        alex_voice = next(c["voice_id"] for c in body["characters"] if c["name"] == "Alex")
        self.assertNotEqual(steve_voice, alex_voice)

        async def fake_create_voice(text, output, voice, rate, pitch):
            output.parent.mkdir(parents=True, exist_ok=True)
            output.write_bytes(b"fake-mp3-bytes")

        with patch("storyforge.backend.app.media.create_voice_for_scene", fake_create_voice):
            r = self.client.post(f"/api/projects/{pid}/voice", json={
                "voice": "auto", "language": "en", "gender": "female",
            })
        self.assertEqual(r.status_code, 200, r.text)
        self.assertEqual(r.json()["scenes_voiced"], 2)

        # Each character's own audio file was actually written (not skipped).
        audio_dir = Path(self.tmp) / pid / "audio"
        self.assertTrue((audio_dir / "voice_001.mp3").exists())
        self.assertTrue((audio_dir / "voice_002.mp3").exists())

        # render_request.json carries the character roster + baked-in
        # consistent descriptions in each scene's visual_prompt.
        r = self.client.get(f"/api/projects/{pid}/render-request")
        self.assertEqual(r.status_code, 200, r.text)
        rr = json.loads(r.content)
        self.assertEqual(len(rr["characters"]), 2)
        steve_desc = next(c["description"] for c in rr["characters"] if c["name"] == "Steve")
        self.assertIn(steve_desc, rr["scenes"][0]["visual_prompt"])

    def test_plain_story_unaffected_single_voice(self):
        r = self.client.post("/api/projects", json={
            "title": "Plain", "story": "The sun set over the quiet village.",
            "language": "en", "voice_gender": "female",
        })
        pid = r.json()["id"]
        r = self.client.post(f"/api/projects/{pid}/scenes")
        self.assertEqual(r.json()["engine"], "keyword-fallback")
        self.assertEqual(r.json()["characters"], [])


if __name__ == "__main__":
    unittest.main()
