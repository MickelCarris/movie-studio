"""Tests for still-image (PNG/JPG) clip support in studio.py and brain.py."""
import os
import sys
import pathlib
import tempfile
import unittest
from unittest.mock import MagicMock, patch

# Allow running from the repo root or the backend directory.
sys.path.insert(0, str(pathlib.Path(__file__).parent))

import studio

# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------

def _settings(preset="720p"):
    return studio.ExportSettings(resolution=preset, aspect="16:9", fit="pad")


# ---------------------------------------------------------------------------
# still_clip_video_filter
# ---------------------------------------------------------------------------

class TestStillClipVideoFilter(unittest.TestCase):
    def _filter(self, move, duration=4.0, fade_in=0.0, fade_out=0.0, preset="720p"):
        return studio.still_clip_video_filter(
            _settings(preset), duration, fade_in, fade_out, move
        )

    def test_none_returns_no_zoompan(self):
        f = self._filter("none")
        self.assertNotIn("zoompan", f)
        # falls back to normal clip_video_filter which has scale + setsar
        self.assertIn("scale=", f)

    def test_zoom_in_has_zoompan_and_scale(self):
        f = self._filter("zoom_in")
        self.assertIn("zoompan", f)
        self.assertIn("scale=3840", f)   # 1280 * 3
        self.assertIn("zoom_in" if "zoom_in" in f else "z=", f)

    def test_zoom_out_starts_at_1_5(self):
        f = self._filter("zoom_out")
        self.assertIn("zoompan", f)
        self.assertIn("1.5", f)

    def test_pan_left_x_increases(self):
        f = self._filter("pan_left")
        self.assertIn("zoompan", f)
        # x expression grows with on
        self.assertIn("on/", f)

    def test_pan_right_x_decreases(self):
        f = self._filter("pan_right")
        self.assertIn("zoompan", f)
        self.assertIn("1-on/", f)

    def test_fade_in_appended(self):
        f = self._filter("zoom_in", fade_in=0.5)
        self.assertIn("fade=t=in", f)

    def test_fade_out_appended(self):
        f = self._filter("zoom_in", fade_out=0.5)
        self.assertIn("fade=t=out", f)

    def test_output_size_matches_preset(self):
        f = self._filter("zoom_in", preset="1080p")
        # 1920 * 3 = 5760
        self.assertIn("scale=5760", f)
        self.assertIn("s=1920x1080", f)

    def test_frames_computed_from_duration(self):
        f = self._filter("zoom_in", duration=2.0)
        # 2 s * 24 fps (EXPORT_FPS) = 48 frames
        self.assertIn("d=48", f)

    def test_still_move_enum(self):
        for move in studio.STILL_MOVES:
            f = self._filter(move)
            self.assertIsInstance(f, str)
            self.assertTrue(len(f) > 0)


# ---------------------------------------------------------------------------
# ExportClip model — still_move field
# ---------------------------------------------------------------------------

class TestExportClipStillMove(unittest.TestCase):
    def _clip(self, **kw):
        return studio.ExportClip(
            asset_id="img1",
            start_seconds=0,
            end_seconds=4,
            **kw,
        )

    def test_default_still_move_is_none(self):
        c = self._clip()
        self.assertEqual(c.still_move, "none")

    def test_zoom_in_accepted(self):
        c = self._clip(still_move="zoom_in")
        self.assertEqual(c.still_move, "zoom_in")

    def test_invalid_still_move_rejected(self):
        with self.assertRaises(Exception):
            self._clip(still_move="spin")


# ---------------------------------------------------------------------------
# STILL_MOVES constant and MAX_STILL_SECONDS
# ---------------------------------------------------------------------------

class TestStillConstants(unittest.TestCase):
    def test_still_moves_tuple(self):
        self.assertIn("none", studio.STILL_MOVES)
        self.assertIn("zoom_in", studio.STILL_MOVES)
        self.assertIn("zoom_out", studio.STILL_MOVES)
        self.assertIn("pan_left", studio.STILL_MOVES)
        self.assertIn("pan_right", studio.STILL_MOVES)

    def test_max_still_seconds(self):
        self.assertEqual(studio.MAX_STILL_SECONDS, 60.0)


# ---------------------------------------------------------------------------
# brain.py — add_still action validation
# ---------------------------------------------------------------------------

class TestBrainAddStill(unittest.TestCase):
    def setUp(self):
        import brain
        self.brain = brain
        self.context = MagicMock()
        self.context.assets = [
            MagicMock(filename="harbour.png", video_codec="still"),
            MagicMock(filename="landscape.jpg", video_codec="still"),
        ]

    def _action(self, **kw):
        a = self.brain.BrainAction(action="add_still")
        for k, v in kw.items():
            object.__setattr__(a, k, v)
        return a

    def _validate(self, **kw):
        a = self._action(**kw)
        return self.brain.validate_action(a, self.context)

    def test_missing_asset_returns_clarify(self):
        result = self._validate()
        self.assertEqual(result.action, "clarify")

    def test_unknown_asset_returns_clarify(self):
        result = self._validate(asset="missing.png")
        self.assertEqual(result.action, "clarify")

    def test_valid_asset_returns_add_still(self):
        result = self._validate(asset="harbour.png", seconds=5, move="zoom_in")
        self.assertEqual(result.action, "add_still")

    def test_seconds_defaults_to_4(self):
        result = self._validate(asset="harbour.png")
        self.assertEqual(result.action, "add_still")
        self.assertEqual(result.seconds, 4.0)

    def test_invalid_move_coerced_to_none(self):
        result = self._validate(asset="harbour.png", move="spin")
        self.assertEqual(result.action, "add_still")
        self.assertEqual(result.move, "none")

    def test_seconds_out_of_range_returns_clarify(self):
        result = self._validate(asset="harbour.png", seconds=0)
        self.assertEqual(result.action, "clarify")

    def test_seconds_too_large_returns_clarify(self):
        result = self._validate(asset="harbour.png", seconds=61)
        self.assertEqual(result.action, "clarify")


# ---------------------------------------------------------------------------
# Real-FFmpeg still-image render (skipped when FFmpeg not available)
# ---------------------------------------------------------------------------

FFMPEG = os.environ.get("FFMPEG_PATH", "")
FFPROBE = os.environ.get("FFPROBE_PATH", "")
_SKIP_FFMPEG = not (FFMPEG and pathlib.Path(FFMPEG).is_file())
_SKIP_REASON = "FFMPEG_PATH not set or file not found"


def _h264_codec_args():
    """Return the first available H.264 encoder arg list (libopenh264 or libx264)."""
    import subprocess
    for codec, args in [
        ("libopenh264", ["-c:v", "libopenh264", "-b:v", "500k"]),
        ("libx264", ["-c:v", "libx264", "-preset", "ultrafast"]),
    ]:
        result = subprocess.run(
            [FFMPEG, "-encoders"], capture_output=True, text=True, timeout=5
        )
        if codec in result.stdout:
            return args
    raise unittest.SkipTest("Neither libopenh264 nor libx264 available")


@unittest.skipIf(_SKIP_FFMPEG, _SKIP_REASON)
class TestStillRenderWithFFmpeg(unittest.TestCase):
    """Creates a tiny PNG and runs the still_clip_video_filter through FFmpeg."""

    def _make_png(self, path, width=320, height=180, color="blue"):
        import subprocess
        cmd = [
            FFMPEG, "-y", "-f", "lavfi",
            "-i", f"color={color}:s={width}x{height}:d=0.04",
            "-frames:v", "1", str(path),
        ]
        subprocess.run(cmd, capture_output=True, check=True)

    def _render_still(self, move, duration=1.0, out_path=None):
        import subprocess
        with tempfile.TemporaryDirectory() as td:
            td = pathlib.Path(td)
            png = td / "frame.png"
            self._make_png(png)
            out = out_path or td / "out.mp4"
            settings = studio.ExportSettings(resolution="720p", aspect="16:9", fit="pad")
            vf = studio.still_clip_video_filter(settings, duration, 0, 0, move)
            codec_args = _h264_codec_args()
            cmd = [
                FFMPEG, "-y",
                "-loop", "1", "-t", str(duration), "-i", str(png),
                "-f", "lavfi", "-t", str(duration),
                "-i", "anullsrc=channel_layout=stereo:sample_rate=48000",
                "-map", "0:v:0", "-map", "1:a:0",
                "-t", str(duration),
                "-vf", vf,
                *codec_args, "-c:a", "aac",
                "-pix_fmt", "yuv420p",
                str(out),
            ]
            result = subprocess.run(cmd, capture_output=True, timeout=60)
            return result.returncode, result.stderr.decode(errors="replace"), out

    def test_none_renders(self):
        rc, stderr, _ = self._render_still("none")
        self.assertEqual(rc, 0, msg=stderr)

    def test_zoom_in_renders(self):
        rc, stderr, _ = self._render_still("zoom_in")
        self.assertEqual(rc, 0, msg=stderr)

    def test_zoom_out_renders(self):
        rc, stderr, _ = self._render_still("zoom_out")
        self.assertEqual(rc, 0, msg=stderr)

    def test_pan_left_renders(self):
        rc, stderr, _ = self._render_still("pan_left")
        self.assertEqual(rc, 0, msg=stderr)

    def test_pan_right_renders(self):
        rc, stderr, _ = self._render_still("pan_right")
        self.assertEqual(rc, 0, msg=stderr)

    def test_output_has_correct_dimensions(self):
        import subprocess, json
        with tempfile.TemporaryDirectory() as td:
            td = pathlib.Path(td)
            png = td / "frame.png"
            self._make_png(png)
            out = td / "out.mp4"
            settings = studio.ExportSettings(resolution="720p", aspect="16:9", fit="pad")
            vf = studio.still_clip_video_filter(settings, 1.0, 0, 0, "zoom_in")
            codec_args = _h264_codec_args()
            subprocess.run(
                [
                    FFMPEG, "-y", "-loop", "1", "-t", "1", "-i", str(png),
                    "-f", "lavfi", "-t", "1",
                    "-i", "anullsrc=channel_layout=stereo:sample_rate=48000",
                    "-map", "0:v:0", "-map", "1:a:0",
                    "-t", "1", "-vf", vf,
                    *codec_args, "-c:a", "aac", "-pix_fmt", "yuv420p",
                    str(out),
                ],
                capture_output=True, check=True, timeout=60,
            )
            probe = subprocess.run(
                [
                    FFPROBE, "-v", "quiet", "-print_format", "json",
                    "-show_streams", str(out),
                ],
                capture_output=True, check=True,
            )
            info = json.loads(probe.stdout)
            video = next(s for s in info["streams"] if s["codec_type"] == "video")
            self.assertEqual(video["width"], 1280)
            self.assertEqual(video["height"], 720)


if __name__ == "__main__":
    unittest.main()
