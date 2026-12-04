"""Tests for the cutout animation engine (animation.py).

Covers:
- Scene spec validation (happy and error paths)
- Movie Brain action validation for make_scene
- Check sentences not copied into worked examples
- Renderer: frame rendering with Pillow (single-frame checks)
- Real 10-second render with all 3 characters using real FFmpeg (skips if unavailable)
"""
import os
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).parent))
import animation
from brain import validate_action, BrainAction, BrainContext


# ---------------------------------------------------------------------------
# Minimal valid scene spec helper
# ---------------------------------------------------------------------------

def _minimal_spec(duration=4, fps=12, bg="sky", with_kittu=True):
    spec = {"duration": duration, "fps": fps,
            "background": {"type": bg}, "characters": [], "timeline": {}}
    if with_kittu:
        spec["characters"].append({"id": "kittu", "position": [0.5, 0.6],
                                   "scale": 1.0, "facing": "right"})
    return spec


def _three_char_spec(duration=10, fps=12):
    """Full 10-second spec with kittu, meena, and vada."""
    return {
        "duration": duration,
        "fps": fps,
        "background": {"type": "room"},
        "characters": [
            {"id": "kittu", "position": [0.2, 0.65], "scale": 1.0, "facing": "right"},
            {"id": "meena", "position": [0.5, 0.65], "scale": 1.0, "facing": "left"},
            {"id": "vada",  "position": [0.8, 0.65], "scale": 1.1, "facing": "left"},
        ],
        "timeline": {
            "kittu": [
                {"action": "idle",    "start": 0.0, "end": 2.0},
                {"action": "walk_to", "start": 2.0, "end": 5.0, "x": 0.35, "y": 0.65},
                {"action": "wave",    "start": 5.0, "end": 7.0},
                {"action": "talk",    "start": 7.0, "end": 10.0},
            ],
            "meena": [
                {"action": "idle",    "start": 0.0, "end": 3.0},
                {"action": "look",    "start": 1.0, "end": 2.5, "direction": "right"},
                {"action": "jump",    "start": 3.0, "end": 4.5},
                {"action": "emote",   "start": 4.5, "end": 6.0, "emotion": "happy"},
                {"action": "talk",    "start": 6.0, "end": 9.0},
            ],
            "vada": [
                {"action": "idle",    "start": 0.0, "end": 4.0},
                {"action": "emote",   "start": 2.0, "end": 3.5, "emotion": "surprised"},
                {"action": "wave",    "start": 4.0, "end": 6.0},
                {"action": "walk_to", "start": 6.0, "end": 9.0, "x": 0.65, "y": 0.65},
                {"action": "jump",    "start": 9.0, "end": 10.0},
            ],
        },
    }


# ---------------------------------------------------------------------------
# Spec validation tests
# ---------------------------------------------------------------------------

class TestValidateSceneSpec(unittest.TestCase):

    def test_minimal_valid(self):
        animation.validate_scene_spec(_minimal_spec())

    def test_all_three_chars_valid(self):
        animation.validate_scene_spec(_three_char_spec())

    def test_bad_duration_zero(self):
        s = _minimal_spec()
        s["duration"] = 0
        with self.assertRaises(animation.SceneValidationError):
            animation.validate_scene_spec(s)

    def test_bad_duration_negative(self):
        s = _minimal_spec()
        s["duration"] = -1
        with self.assertRaises(animation.SceneValidationError):
            animation.validate_scene_spec(s)

    def test_duration_too_long(self):
        s = _minimal_spec()
        s["duration"] = 61
        with self.assertRaises(animation.SceneValidationError):
            animation.validate_scene_spec(s)

    def test_bad_fps(self):
        s = _minimal_spec()
        s["fps"] = 30
        with self.assertRaises(animation.SceneValidationError):
            animation.validate_scene_spec(s)

    def test_bad_background_type(self):
        s = _minimal_spec()
        s["background"]["type"] = "forest"
        with self.assertRaises(animation.SceneValidationError):
            animation.validate_scene_spec(s)

    def test_missing_character_id(self):
        s = _minimal_spec()
        s["characters"][0].pop("id")
        with self.assertRaises(animation.SceneValidationError):
            animation.validate_scene_spec(s)

    def test_duplicate_character_id(self):
        s = _minimal_spec()
        s["characters"].append({"id": "kittu", "position": [0.7, 0.6],
                                 "scale": 1.0, "facing": "left"})
        with self.assertRaises(animation.SceneValidationError):
            animation.validate_scene_spec(s)

    def test_scale_out_of_range(self):
        s = _minimal_spec()
        s["characters"][0]["scale"] = 5.0
        with self.assertRaises(animation.SceneValidationError):
            animation.validate_scene_spec(s)

    def test_bad_facing(self):
        s = _minimal_spec()
        s["characters"][0]["facing"] = "forward"
        with self.assertRaises(animation.SceneValidationError):
            animation.validate_scene_spec(s)

    def test_timeline_references_unknown_char(self):
        s = _minimal_spec()
        s["timeline"]["meena"] = [{"action": "idle", "start": 0.0, "end": 2.0}]
        with self.assertRaises(animation.SceneValidationError):
            animation.validate_scene_spec(s)

    def test_bad_action_name(self):
        s = _minimal_spec()
        s["timeline"]["kittu"] = [{"action": "dance", "start": 0.0, "end": 2.0}]
        with self.assertRaises(animation.SceneValidationError):
            animation.validate_scene_spec(s)

    def test_action_start_after_end(self):
        s = _minimal_spec()
        s["timeline"]["kittu"] = [{"action": "idle", "start": 3.0, "end": 1.0}]
        with self.assertRaises(animation.SceneValidationError):
            animation.validate_scene_spec(s)

    def test_walk_to_missing_coords(self):
        s = _minimal_spec()
        s["timeline"]["kittu"] = [{"action": "walk_to", "start": 0.0, "end": 2.0}]
        with self.assertRaises(animation.SceneValidationError):
            animation.validate_scene_spec(s)

    def test_emote_bad_emotion(self):
        s = _minimal_spec()
        s["timeline"]["kittu"] = [{"action": "emote", "start": 0.0, "end": 2.0,
                                    "emotion": "bored"}]
        with self.assertRaises(animation.SceneValidationError):
            animation.validate_scene_spec(s)

    def test_bad_camera_type(self):
        s = _minimal_spec()
        s["camera"] = {"type": "rotate"}
        with self.assertRaises(animation.SceneValidationError):
            animation.validate_scene_spec(s)

    def test_all_valid_fps(self):
        for fps in (8, 12, 24):
            s = _minimal_spec(fps=fps)
            animation.validate_scene_spec(s)

    def test_all_backgrounds(self):
        for bg in ("sky", "room", "street"):
            s = _minimal_spec(bg=bg)
            animation.validate_scene_spec(s)


# ---------------------------------------------------------------------------
# Movie Brain make_scene validation tests
# ---------------------------------------------------------------------------

class TestBrainMakeScene(unittest.TestCase):

    def _ctx(self, characters=None):
        return BrainContext(
            assets=[],
            timeline=[],
            characters=characters or ["kittu", "meena", "vada"],
            has_story=False,
            music_files=[],
            has_music=False,
        )

    def _make_action(self, **kwargs):
        base = {
            "action": "make_scene",
            "description": "kittu and meena playing in a sunny park",
            "character_ids": ["kittu", "meena"],
            "background": "sky",
            "duration_seconds": 8,
        }
        base.update(kwargs)
        return BrainAction(**base)

    def test_valid_make_scene(self):
        a = self._make_action()
        result = validate_action(a, self._ctx())
        self.assertEqual(result.action, "make_scene")
        self.assertEqual(result.background, "sky")
        self.assertIn("kittu", result.character_ids)

    def test_make_scene_clamps_duration_max(self):
        a = self._make_action(duration_seconds=120)
        result = validate_action(a, self._ctx())
        self.assertLessEqual(result.duration_seconds, 60)

    def test_make_scene_clamps_duration_min(self):
        a = self._make_action(duration_seconds=0)
        result = validate_action(a, self._ctx())
        self.assertGreaterEqual(result.duration_seconds, 1)

    def test_make_scene_unknown_char_falls_back_to_builtin(self):
        # Unknown ids are silently dropped; kittu is the fallback
        a = self._make_action(character_ids=["nobody"])
        result = validate_action(a, self._ctx())
        self.assertEqual(result.action, "make_scene")
        self.assertIn("kittu", result.character_ids)

    def test_make_scene_empty_description_becomes_clarify(self):
        a = self._make_action(description="")
        result = validate_action(a, self._ctx())
        self.assertEqual(result.action, "clarify")

    def test_make_scene_bad_background_corrected_to_sky(self):
        a = self._make_action(background="forest")
        result = validate_action(a, self._ctx())
        self.assertEqual(result.action, "make_scene")
        self.assertEqual(result.background, "sky")

    def test_make_scene_no_chars_defaults_to_kittu(self):
        a = self._make_action(character_ids=[])
        result = validate_action(a, self._ctx(characters=[]))
        self.assertEqual(result.action, "make_scene")
        self.assertIn("kittu", result.character_ids)

    def test_make_scene_builtin_always_valid(self):
        for cid in ("kittu", "meena", "vada"):
            a = self._make_action(character_ids=[cid])
            result = validate_action(a, self._ctx(characters=[]))
            self.assertEqual(result.action, "make_scene")
            self.assertIn(cid, result.character_ids)

    def test_check_sentences_not_in_examples(self):
        """Check sentences used in live tests must not appear verbatim in EXAMPLES,
        so the AI has to understand the request rather than look it up.
        """
        import brain as brain_mod
        from brain_live_check import ANIMATE_SENTENCES
        example_inputs = {text.lower() for text, _ in brain_mod.EXAMPLES}
        for sentence in ANIMATE_SENTENCES:
            self.assertNotIn(
                sentence.lower(),
                example_inputs,
                f"Check sentence was copied verbatim into EXAMPLES: {sentence!r}",
            )


# ---------------------------------------------------------------------------
# Renderer tests (require Pillow; FFmpeg tests are skipped if not available)
# ---------------------------------------------------------------------------

def _ffmpeg_available():
    ffmpeg = os.environ.get("FFMPEG_PATH", "ffmpeg")
    try:
        result = subprocess.run([ffmpeg, "-version"],
                                capture_output=True, timeout=5)
        return result.returncode == 0
    except Exception:
        return False


@unittest.skipUnless(animation._PILLOW_OK, "Pillow not installed")
class TestRendererSingleFrame(unittest.TestCase):
    """Single-frame render check: validates render_frame returns an image of
    the requested size for all character combinations, without crashing."""

    def test_render_single_frame_size(self):
        spec = _minimal_spec(duration=4)
        img = animation.render_frame(spec, t=2.0, width=320, height=180,
                                     character_specs=animation.BUILTIN_CHARACTERS)
        self.assertEqual(img.size, (320, 180))

    def test_render_frame_all_chars(self):
        spec = _three_char_spec()
        img = animation.render_frame(spec, t=5.0, width=320, height=180,
                                     character_specs=animation.BUILTIN_CHARACTERS)
        self.assertEqual(img.size, (320, 180))

    def test_render_frame_zero(self):
        spec = _minimal_spec()
        img = animation.render_frame(spec, t=0.0, width=320, height=180,
                                     character_specs=animation.BUILTIN_CHARACTERS)
        self.assertEqual(img.size, (320, 180))

    def test_render_frame_end(self):
        spec = _minimal_spec(duration=4)
        img = animation.render_frame(spec, t=3.9, width=320, height=180,
                                     character_specs=animation.BUILTIN_CHARACTERS)
        self.assertEqual(img.size, (320, 180))

    def test_all_backgrounds_render(self):
        for bg in ("sky", "room", "street"):
            spec = _minimal_spec(bg=bg)
            img = animation.render_frame(spec, t=1.0, width=320, height=180,
                                         character_specs=animation.BUILTIN_CHARACTERS)
            self.assertEqual(img.size, (320, 180))

    def test_render_during_walk(self):
        spec = _three_char_spec()
        img = animation.render_frame(spec, t=3.5, width=320, height=180,
                                     character_specs=animation.BUILTIN_CHARACTERS)
        self.assertEqual(img.size, (320, 180))

    def test_render_during_talk(self):
        spec = _three_char_spec()
        img = animation.render_frame(spec, t=8.0, width=320, height=180,
                                     character_specs=animation.BUILTIN_CHARACTERS)
        self.assertEqual(img.size, (320, 180))


@unittest.skipUnless(animation._PILLOW_OK, "Pillow not installed")
@unittest.skipUnless(_ffmpeg_available(), "FFmpeg not available")
class TestRendererFullScene(unittest.TestCase):
    """Real FFmpeg render of a 10-second scene with all three characters.
    Extracts 5 frames and verifies the MP4 at the expected size.
    """

    @classmethod
    def setUpClass(cls):
        cls.tmp = tempfile.mkdtemp(prefix="anim_test_")
        cls.output = os.path.join(cls.tmp, "scene_test.mp4")
        spec = _three_char_spec(duration=10, fps=12)
        cls.ffmpeg = os.environ.get("FFMPEG_PATH", "ffmpeg")
        cls.ffprobe = os.environ.get("FFPROBE_PATH", "ffprobe")
        # Choose encoder: prefer libopenh264, fall back to libx264
        h264 = "libopenh264"
        result = subprocess.run(
            [cls.ffmpeg, "-encoders"], capture_output=True, text=True, timeout=10
        )
        if "libopenh264" not in result.stdout:
            h264 = "libx264"
        animation.render_scene(
            spec=spec,
            output_path=cls.output,
            ffmpeg_path=cls.ffmpeg,
            h264_encoder=h264,
            width=320,
            height=180,
            fps=12,
            supersampling=1,  # 1× for speed; default is 2×
            on_progress=None,
        )
        # Extract 5 evenly-spaced frames
        cls.frames = []
        for i in range(5):
            ts = 1.0 + i * 1.5          # 1.0, 2.5, 4.0, 5.5, 7.0
            frame_path = os.path.join(cls.tmp, f"frame_{i:02d}.png")
            subprocess.run(
                [cls.ffmpeg, "-y", "-ss", str(ts), "-i", cls.output,
                 "-vframes", "1", frame_path],
                capture_output=True, timeout=15, check=True
            )
            cls.frames.append(frame_path)

    @classmethod
    def tearDownClass(cls):
        import shutil
        shutil.rmtree(cls.tmp, ignore_errors=True)

    def test_mp4_exists_and_nonzero(self):
        self.assertTrue(os.path.isfile(self.output))
        self.assertGreater(os.path.getsize(self.output), 10_000)

    def test_expected_frame_count(self):
        result = subprocess.run(
            [self.ffprobe, "-v", "error", "-select_streams", "v:0",
             "-count_frames", "-show_entries", "stream=nb_read_frames",
             "-of", "default=nokey=1:noprint_wrappers=1", self.output],
            capture_output=True, text=True, timeout=60
        )
        # 10 s × 12 fps = 120 frames (allow ±2 for timing rounding)
        frames = int(result.stdout.strip())
        self.assertGreaterEqual(frames, 118)
        self.assertLessEqual(frames, 122)

    def test_five_frames_extracted(self):
        self.assertEqual(len(self.frames), 5)
        for f in self.frames:
            self.assertTrue(os.path.isfile(f),
                            f"Missing extracted frame: {f}")
            self.assertGreater(os.path.getsize(f), 1_000)

    def test_frame_dimensions(self):
        from PIL import Image
        for f in self.frames:
            img = Image.open(f)
            self.assertEqual(img.size, (320, 180),
                             f"Frame {f} has wrong size {img.size}")

    def test_all_three_characters_appear(self):
        """Each character's x-region should contain some colour variation."""
        from PIL import Image
        for f in [self.frames[0], self.frames[2]]:
            img = Image.open(f).convert("RGB")
            # Width 320 → kittu at ~64px, meena at ~160px, vada at ~256px
            for x_px in (64, 160, 256):
                crop = img.crop((x_px - 5, 100, x_px + 5, 120))
                pixels = list(crop.getdata())
                r_vals = [p[0] for p in pixels]
                self.assertGreater(max(r_vals) - min(r_vals), 0,
                                   f"No colour variation near x={x_px}")


if __name__ == "__main__":
    unittest.main()
