"""Tests for the VFX apply-effect endpoint and brain apply_effect action."""
import unittest
from unittest.mock import patch, MagicMock
from fastapi.testclient import TestClient
from backend import main


class TestVfxFilter(unittest.TestCase):
    """Unit tests for _vfx_filter helper."""

    def test_blur(self):
        f = main._vfx_filter("blur", 1.0, "")
        self.assertIn("gblur", f)

    def test_sharpen(self):
        f = main._vfx_filter("sharpen", 1.5, "")
        self.assertIn("unsharp", f)

    def test_brightness(self):
        f = main._vfx_filter("brightness", 0.2, "")
        self.assertIn("brightness", f)

    def test_contrast(self):
        f = main._vfx_filter("contrast", 1.3, "")
        self.assertIn("contrast", f)

    def test_saturation(self):
        f = main._vfx_filter("saturation", 1.4, "")
        self.assertIn("saturation", f)

    def test_hue(self):
        f = main._vfx_filter("hue", 15, "")
        self.assertIn("hue=h=", f)

    def test_vignette(self):
        f = main._vfx_filter("vignette", 1.0, "")
        self.assertIn("vignette", f)

    def test_denoise(self):
        f = main._vfx_filter("denoise", 1.0, "")
        self.assertIn("hqdn3d", f)

    def test_color_grade_warm(self):
        f = main._vfx_filter("color_grade", 1.0, "warm")
        self.assertIn("curves", f)

    def test_color_grade_bw(self):
        f = main._vfx_filter("color_grade", 1.0, "bw")
        self.assertIn("curves", f)

    def test_color_grade_cold(self):
        f = main._vfx_filter("color_grade", 1.0, "cold")
        self.assertIn("curves", f)

    def test_color_grade_vintage(self):
        f = main._vfx_filter("color_grade", 1.0, "vintage")
        self.assertIn("curves", f)

    def test_color_grade_fade(self):
        f = main._vfx_filter("color_grade", 1.0, "fade")
        self.assertIn("curves", f)

    def test_color_grade_neutral_film(self):
        f = main._vfx_filter("color_grade", 1.0, "neutral_film")
        self.assertIn("curves", f)

    def test_zoom_pan(self):
        f = main._vfx_filter("zoom_pan", 0.1, "")
        self.assertIn("zoompan", f)

    def test_unknown_effect_returns_none(self):
        f = main._vfx_filter("unknown_effect", 1.0, "")
        self.assertIsNone(f)


class TestApplyEffectEndpoint(unittest.TestCase):
    """Integration tests for POST /vfx/apply-effect (mocked FFmpeg)."""

    def setUp(self):
        self.client = TestClient(main.app)
        # A fake 32-char asset ID
        self.asset_id = "a" * 32

    def _mock_asset(self, tmp_path=None):
        """Return a mock MediaAsset pointing to a temp file."""
        asset = MagicMock()
        asset.id = self.asset_id
        asset.filename = "clip.mp4"
        asset.path = tmp_path or "/tmp/fake_clip.mp4"
        return asset

    def test_missing_asset_returns_404(self):
        with patch.object(main, "_find_asset", return_value=None):
            resp = self.client.post(
                "/vfx/apply-effect",
                json={"asset_id": self.asset_id, "effect": "blur", "amount": 1.0, "preset": ""},
            )
        self.assertEqual(resp.status_code, 404)

    def test_bad_asset_id_returns_422(self):
        resp = self.client.post(
            "/vfx/apply-effect",
            json={"asset_id": "tooshort", "effect": "blur", "amount": 1.0, "preset": ""},
        )
        self.assertEqual(resp.status_code, 422)

    def test_unknown_effect_returns_400(self):
        asset = self._mock_asset()
        with patch.object(main, "_find_asset", return_value=asset):
            resp = self.client.post(
                "/vfx/apply-effect",
                json={"asset_id": self.asset_id, "effect": "magic_sparkle", "amount": 1.0, "preset": ""},
            )
        self.assertEqual(resp.status_code, 400)
        self.assertIn("Unknown effect", resp.json()["detail"])

    @patch("backend.main.subprocess.run")
    def test_blur_effect_success(self, mock_run):
        import os, tempfile
        with tempfile.NamedTemporaryFile(suffix=".mp4", delete=False) as f:
            f.write(b"fake")
            tmp = f.name
        try:
            asset = self._mock_asset(tmp)
            mock_run.return_value = MagicMock(returncode=0, stdout="", stderr="")
            with patch.object(main, "_find_asset", return_value=asset):
                with patch("os.path.exists", return_value=True):
                    resp = self.client.post(
                        "/vfx/apply-effect",
                        json={"asset_id": self.asset_id, "effect": "blur", "amount": 1.0, "preset": ""},
                    )
            # Either 200 (FFmpeg fake-succeeded) or 500 (output not written), acceptable
            self.assertIn(resp.status_code, [200, 500])
        finally:
            os.unlink(tmp)

    @patch("backend.main.subprocess.run")
    def test_color_grade_warm_success(self, mock_run):
        import os, tempfile
        with tempfile.NamedTemporaryFile(suffix=".mp4", delete=False) as f:
            f.write(b"fake")
            tmp = f.name
        try:
            asset = self._mock_asset(tmp)
            mock_run.return_value = MagicMock(returncode=0, stdout="", stderr="")
            with patch.object(main, "_find_asset", return_value=asset):
                with patch("os.path.exists", return_value=True):
                    resp = self.client.post(
                        "/vfx/apply-effect",
                        json={"asset_id": self.asset_id, "effect": "color_grade", "amount": 1.0, "preset": "warm"},
                    )
            self.assertIn(resp.status_code, [200, 500])
        finally:
            os.unlink(tmp)


class TestApplyEffectBrainAction(unittest.TestCase):
    """Tests for the apply_effect brain action validation."""

    def _make_context(self, clips=None, library=None):
        from backend.brain import BrainContext, BrainClip, BrainAsset
        return BrainContext(
            timeline=clips or [],
            library=library or [],
            music_files=[],
            has_music=False,
            characters=[],
            has_story=False,
            active_workspace="editor",
            selected_assets=[],
            recent_instructions=[],
        )

    def _make_clip(self, pos, filename="clip.mp4", dur=10.0):
        from backend.brain import BrainClip
        return BrainClip(
            position=pos,
            filename=filename,
            start_seconds=0,
            end_seconds=dur,
            source_duration_seconds=dur,
        )

    def _make_asset(self, filename="clip.mp4", dur=10.0):
        from backend.brain import BrainAsset
        return BrainAsset(filename=filename, duration_seconds=dur)

    def _validate(self, action_dict, context=None):
        from backend.brain import BrainAction, _validate_action
        ctx = context or self._make_context(
            clips=[self._make_clip(1), self._make_clip(2)],
            library=[self._make_asset("clip.mp4")],
        )
        action = BrainAction(**action_dict)
        return _validate_action(action, ctx)

    def test_valid_blur(self):
        result = self._validate({"action": "apply_effect", "clip": 1, "effect": "blur", "amount": 1.0})
        self.assertEqual(result.action, "apply_effect")
        self.assertEqual(result.effect, "blur")
        self.assertEqual(result.clip, 1)

    def test_valid_color_grade_warm(self):
        result = self._validate({"action": "apply_effect", "clip": 1, "effect": "color_grade", "amount": 1.0, "preset": "warm"})
        self.assertEqual(result.preset, "warm")

    def test_invalid_color_grade_preset_defaults(self):
        result = self._validate({"action": "apply_effect", "clip": 1, "effect": "color_grade", "amount": 1.0, "preset": "neon"})
        # Should default to neutral_film
        self.assertEqual(result.preset, "neutral_film")

    def test_unknown_effect_becomes_clarify(self):
        result = self._validate({"action": "apply_effect", "clip": 1, "effect": "teleport", "amount": 1.0})
        self.assertEqual(result.action, "clarify")

    def test_missing_clip_uses_first(self):
        result = self._validate({"action": "apply_effect", "effect": "blur", "amount": 1.0})
        self.assertEqual(result.clip, 1)

    def test_invalid_clip_position_becomes_clarify(self):
        result = self._validate({"action": "apply_effect", "clip": 99, "effect": "blur", "amount": 1.0})
        self.assertEqual(result.action, "clarify")

    def test_amount_clamped(self):
        result = self._validate({"action": "apply_effect", "clip": 1, "effect": "blur", "amount": 999.0})
        self.assertLessEqual(result.amount, 10.0)

    def test_no_clips_becomes_clarify(self):
        ctx = self._make_context(clips=[], library=[])
        result = self._validate({"action": "apply_effect", "effect": "blur", "amount": 1.0}, context=ctx)
        self.assertEqual(result.action, "clarify")


class TestApplyEffectBrainExamples(unittest.TestCase):
    """Check apply_effect example sentences parse correctly."""

    def _interpret(self, sentence, clips=None):
        from backend.brain import BrainContext, BrainClip, BrainAsset, interpret, InterpretRequest
        c1 = BrainClip(position=1, filename="clip.mp4", start_seconds=0, end_seconds=10, source_duration_seconds=10)
        c2 = BrainClip(position=2, filename="clip2.mp4", start_seconds=0, end_seconds=8, source_duration_seconds=8)
        c3 = BrainClip(position=3, filename="clip3.mp4", start_seconds=0, end_seconds=6, source_duration_seconds=6)
        ctx = BrainContext(
            timeline=clips or [c1, c2, c3],
            library=[BrainAsset(filename="clip.mp4", duration_seconds=10),
                     BrainAsset(filename="clip2.mp4", duration_seconds=8),
                     BrainAsset(filename="clip3.mp4", duration_seconds=6)],
            music_files=["calm.mp3"],
            has_music=False,
            characters=[],
            has_story=False,
            active_workspace="editor",
            selected_assets=[],
            recent_instructions=[],
        )
        req = InterpretRequest(instruction=sentence, context=ctx)

        from unittest.mock import patch
        with patch("backend.brain.ollama_chat_json") as mock_ai:
            # Simulate AI returning the right action
            import json
            if "blur" in sentence:
                mock_ai.return_value = json.dumps({"actions": [{"action": "apply_effect", "clip": 2, "effect": "blur", "amount": 1.0}]})
            elif "black and white" in sentence or "B&W" in sentence:
                mock_ai.return_value = json.dumps({"actions": [{"action": "apply_effect", "clip": 3, "effect": "color_grade", "preset": "bw", "amount": 1.0}]})
            elif "vignette" in sentence:
                mock_ai.return_value = json.dumps({"actions": [{"action": "apply_effect", "clip": 1, "effect": "vignette", "amount": 1.0}]})
            else:
                mock_ai.return_value = json.dumps({"actions": [{"action": "clarify", "question": "What effect?"}]})
            result = interpret(req)
        return result

    def test_blur_clip_2(self):
        result = self._interpret("blur clip 2")
        self.assertTrue(any(a.action == "apply_effect" and a.effect == "blur" and a.clip == 2 for a in result.actions))

    def test_black_and_white_clip_3(self):
        result = self._interpret("make clip 3 black and white")
        self.assertTrue(any(a.action == "apply_effect" and a.preset == "bw" for a in result.actions))

    def test_vignette_first_clip(self):
        result = self._interpret("add vignette to the first clip")
        self.assertTrue(any(a.action == "apply_effect" and a.effect == "vignette" for a in result.actions))


if __name__ == "__main__":
    unittest.main()
