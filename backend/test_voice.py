"""
Tests for voice synthesis (voice-stage1).
Edge TTS is fully mocked — no network calls needed.
"""
from __future__ import annotations

import asyncio
import hashlib
import tempfile
import unittest
from pathlib import Path
from unittest.mock import AsyncMock, MagicMock, patch


def _hash(text: str, voice: str, rate: str, pitch: str) -> str:
    raw = f"{voice}|{rate}|{pitch}|{text}"
    return hashlib.sha256(raw.encode()).hexdigest()


# ── voice.py unit tests ───────────────────────────────────────────────────────

class TestVoiceModule(unittest.TestCase):
    def test_list_voices_returns_known_voices(self):
        from backend import voice
        ids = {v["voice_id"] for v in voice.list_voices()}
        self.assertIn("ta-IN-PallaviNeural", ids)
        self.assertIn("ta-IN-ValluvarNeural", ids)
        self.assertIn("en-US-AriaNeural", ids)
        self.assertIn("en-US-GuyNeural", ids)

    def test_list_voices_fields(self):
        from backend import voice
        for v in voice.list_voices():
            for field in ("voice_id", "language", "gender", "engine", "licence"):
                self.assertIn(field, v, f"Missing field {field!r}")

    def test_list_voices_licence_has_test_warning(self):
        from backend import voice
        for v in voice.list_voices():
            self.assertIn("TEST", v["licence"], "Licence must carry TEST warning")

    def test_cache_key_stable(self):
        from backend import voice
        k1 = voice._cache_key("hello", "en-US-AriaNeural", "+0%", "+0Hz")
        k2 = voice._cache_key("hello", "en-US-AriaNeural", "+0%", "+0Hz")
        self.assertEqual(k1, k2)

    def test_cache_key_varies_on_text(self):
        from backend import voice
        k1 = voice._cache_key("hello", "en-US-AriaNeural", "+0%", "+0Hz")
        k2 = voice._cache_key("world", "en-US-AriaNeural", "+0%", "+0Hz")
        self.assertNotEqual(k1, k2)

    def test_cache_key_varies_on_voice(self):
        from backend import voice
        k1 = voice._cache_key("hi", "en-US-AriaNeural", "+0%", "+0Hz")
        k2 = voice._cache_key("hi", "ta-IN-PallaviNeural", "+0%", "+0Hz")
        self.assertNotEqual(k1, k2)

    def test_synthesise_serves_from_cache(self):
        from backend import voice
        with tempfile.TemporaryDirectory() as tmp:
            cache = Path(tmp)
            key = voice._cache_key("hi", "en-US-AriaNeural", "+0%", "+0Hz")
            (cache / f"{key}.mp3").write_bytes(b"FAKE")
            with patch.object(voice, "VOICE_CACHE_DIR", cache):
                with patch("edge_tts.Communicate") as mock_comm:
                    result = asyncio.run(voice.synthesise_edge("hi", "en-US-AriaNeural"))
                    mock_comm.assert_not_called()
                    self.assertEqual(result.name, f"{key}.mp3")

    def test_synthesise_calls_tts_when_no_cache(self):
        from backend import voice
        with tempfile.TemporaryDirectory() as tmp:
            cache = Path(tmp)
            fake_communicate = MagicMock()
            fake_communicate.save = AsyncMock()
            with patch.object(voice, "VOICE_CACHE_DIR", cache):
                with patch("edge_tts.Communicate", return_value=fake_communicate):
                    asyncio.run(voice.synthesise_edge("hello world", "en-US-AriaNeural"))
                    fake_communicate.save.assert_called_once()

    def test_synthesise_result_is_under_cache_dir(self):
        from backend import voice
        with tempfile.TemporaryDirectory() as tmp:
            cache = Path(tmp)
            fake_communicate = MagicMock()
            fake_communicate.save = AsyncMock()
            with patch.object(voice, "VOICE_CACHE_DIR", cache):
                with patch("edge_tts.Communicate", return_value=fake_communicate):
                    result = asyncio.run(voice.synthesise_edge("test", "en-US-AriaNeural"))
                    self.assertEqual(result.parent, cache)
                    self.assertTrue(result.name.endswith(".mp3"))


# ── API endpoint tests ────────────────────────────────────────────────────────

class TestVoiceEndpoints(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        from fastapi.testclient import TestClient
        from backend.main import app
        cls.client = TestClient(app)

    def test_get_voices_200(self):
        r = self.client.get("/voice/voices")
        self.assertEqual(r.status_code, 200)
        data = r.json()
        self.assertIn("voices", data)
        self.assertGreater(len(data["voices"]), 0)

    def test_get_voices_has_tamil(self):
        r = self.client.get("/voice/voices")
        ids = {v["voice_id"] for v in r.json()["voices"]}
        self.assertIn("ta-IN-PallaviNeural", ids)

    def _cached_synthesise(self, text, voice_id):
        """Helper: pre-populate cache so no real network call."""
        from backend import voice
        with tempfile.TemporaryDirectory() as tmp:
            cache = Path(tmp)
            key = voice._cache_key(text, voice_id, "+0%", "+0Hz")
            (cache / f"{key}.mp3").write_bytes(b"FAKE_MP3")
            with patch.object(voice, "VOICE_CACHE_DIR", cache):
                r = self.client.post(
                    "/voice/synthesise",
                    json={"text": text, "voice_id": voice_id},
                )
                return r, cache, key

    def test_synthesise_201(self):
        r, _, _ = self._cached_synthesise("hello", "en-US-AriaNeural")
        self.assertEqual(r.status_code, 201)

    def test_synthesise_returns_id_and_url(self):
        r, _, _ = self._cached_synthesise("hello", "en-US-AriaNeural")
        data = r.json()
        self.assertIn("id", data)
        self.assertIn("download_url", data)
        self.assertTrue(data["download_url"].startswith("/voice/audio/"))

    def test_audio_endpoint_serves_mp3(self):
        from backend import voice
        with tempfile.TemporaryDirectory() as tmp:
            cache = Path(tmp)
            key = voice._cache_key("play", "ta-IN-PallaviNeural", "+0%", "+0Hz")
            (cache / f"{key}.mp3").write_bytes(b"CONTENT")
            with patch.object(voice, "VOICE_CACHE_DIR", cache):
                r_synth = self.client.post(
                    "/voice/synthesise",
                    json={"text": "play", "voice_id": "ta-IN-PallaviNeural"},
                )
                file_id = r_synth.json()["id"]
                r_audio = self.client.get(f"/voice/audio/{file_id}")
                self.assertEqual(r_audio.status_code, 200)
                self.assertIn("audio/mpeg", r_audio.headers["content-type"])
                self.assertEqual(r_audio.content, b"CONTENT")

    def test_audio_404_unknown_id(self):
        r = self.client.get(f"/voice/audio/{'a' * 64}")
        self.assertEqual(r.status_code, 404)

    def test_audio_404_bad_format(self):
        r = self.client.get("/voice/audio/not-a-valid-hash!!")
        self.assertEqual(r.status_code, 404)

    def test_synthesise_rejects_empty_text(self):
        r = self.client.post("/voice/synthesise", json={"text": "", "voice_id": "en-US-AriaNeural"})
        self.assertEqual(r.status_code, 422)

    def test_synthesise_rejects_too_long(self):
        r = self.client.post("/voice/synthesise", json={"text": "x" * 2001, "voice_id": "en-US-AriaNeural"})
        self.assertEqual(r.status_code, 422)


if __name__ == "__main__":
    unittest.main()
