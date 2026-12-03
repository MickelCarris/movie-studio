"""Tests for Stage 4: cinematic post-processing filters and backend integration.

Pure-function tests run without FFmpeg. Real-FFmpeg tests are skipped when
FFMPEG_PATH is not set (always the case in cloud; run on the laptop to verify).
"""

import os
import subprocess
import tempfile
import unittest
from pathlib import Path

from backend.studio import (
    CinematicFinish,
    ExportClip,
    ExportSettings,
    StudioExportRequest,
    cinematic_audio_filters,
    cinematic_video_filters,
    final_pass_filter,
)

# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------

FFMPEG_PATH = os.getenv("FFMPEG_PATH", "")
SKIP_FFMPEG = not (FFMPEG_PATH and Path(FFMPEG_PATH).is_file())
SKIP_REASON = "FFMPEG_PATH not set or file not found"


def _run_ffmpeg(*args: str, timeout: int = 60) -> subprocess.CompletedProcess[str]:
    return subprocess.run(
        [FFMPEG_PATH, *args],
        capture_output=True,
        text=True,
        timeout=timeout,
    )


def _silent_clip(path: str, seconds: float = 5.0) -> None:
    """Create a minimal silent 720p test clip at *path*.
    Tries libopenh264 (laptop LGPL build) first; falls back to libx264 (cloud)."""
    for codec_args in (
        ["-c:v", "libopenh264", "-b:v", "500k"],
        ["-c:v", "libx264", "-preset", "ultrafast"],
    ):
        result = _run_ffmpeg(
            "-y",
            "-f", "lavfi", "-i", f"color=c=blue:s=1280x720:r=24:d={seconds}",
            "-f", "lavfi", "-i", f"anullsrc=r=48000:cl=stereo",
            "-t", str(seconds),
            *codec_args,
            "-c:a", "aac",
            path,
        )
        if result.returncode == 0:
            return
    raise RuntimeError("Could not create test clip: neither libopenh264 nor libx264 available")


# ---------------------------------------------------------------------------
# Pure-function tests: cinematic_video_filters
# ---------------------------------------------------------------------------


class TestCinematicVideoFilters(unittest.TestCase):

    def test_all_off_returns_empty(self):
        fin = CinematicFinish()
        self.assertEqual(cinematic_video_filters(fin, 10.0), [])

    def test_warm_grade(self):
        fin = CinematicFinish(color_grade="warm")
        result = cinematic_video_filters(fin, 10.0)
        self.assertEqual(len(result), 1)
        self.assertIn("colorbalance", result[0])

    def test_cold_grade(self):
        fin = CinematicFinish(color_grade="cold")
        result = cinematic_video_filters(fin, 10.0)
        self.assertEqual(len(result), 1)
        self.assertIn("colorbalance", result[0])

    def test_neutral_film_grade_three_tokens(self):
        fin = CinematicFinish(color_grade="neutral_film")
        result = cinematic_video_filters(fin, 10.0)
        self.assertEqual(len(result), 3)
        self.assertIn("curves", result[0])
        self.assertIn("hue", result[1])
        self.assertEqual(result[2], "format=yuv420p")

    def test_grain(self):
        fin = CinematicFinish(grain=True)
        result = cinematic_video_filters(fin, 10.0)
        self.assertEqual(len(result), 1)
        self.assertIn("noise", result[0])

    def test_letterbox(self):
        fin = CinematicFinish(letterbox=True)
        result = cinematic_video_filters(fin, 10.0)
        self.assertEqual(len(result), 1)
        self.assertIn("crop", result[0])
        self.assertIn("2.39", result[0])

    def test_letterbox_skipped_for_portrait(self):
        # 9:16 exports: letterbox would crop most of the frame, so it is a no-op.
        fin = CinematicFinish(letterbox=True)
        result = cinematic_video_filters(fin, 10.0, portrait=True)
        self.assertEqual(result, [], "letterbox must be skipped for portrait exports")

    def test_fade_in(self):
        fin = CinematicFinish(fade_in_seconds=1.0)
        result = cinematic_video_filters(fin, 10.0)
        self.assertEqual(len(result), 1)
        self.assertIn("fade=t=in", result[0])
        self.assertIn("st=0", result[0])
        self.assertIn("d=1.000", result[0])

    def test_fade_out(self):
        fin = CinematicFinish(fade_out_seconds=2.0)
        result = cinematic_video_filters(fin, 10.0)
        self.assertEqual(len(result), 1)
        self.assertIn("fade=t=out", result[0])
        self.assertIn("st=8.000", result[0])
        self.assertIn("d=2.000", result[0])

    def test_all_on_order(self):
        # grade → grain → letterbox → fade_in → fade_out (5 tokens)
        fin = CinematicFinish(
            color_grade="warm",
            grain=True,
            letterbox=True,
            fade_in_seconds=1.0,
            fade_out_seconds=1.0,
        )
        result = cinematic_video_filters(fin, 10.0)
        self.assertEqual(len(result), 5)
        self.assertIn("colorbalance", result[0])
        self.assertIn("noise", result[1])
        self.assertIn("crop", result[2])
        self.assertIn("fade=t=in", result[3])
        self.assertIn("fade=t=out", result[4])


# ---------------------------------------------------------------------------
# Pure-function tests: cinematic_audio_filters
# ---------------------------------------------------------------------------


class TestCinematicAudioFilters(unittest.TestCase):

    def test_all_off_returns_empty(self):
        fin = CinematicFinish()
        self.assertEqual(cinematic_audio_filters(fin, 10.0), [])

    def test_loudness_normalize(self):
        fin = CinematicFinish(loudness_normalize=True)
        result = cinematic_audio_filters(fin, 10.0)
        self.assertEqual(len(result), 1)
        self.assertIn("dynaudnorm", result[0])

    def test_afade_in(self):
        fin = CinematicFinish(fade_in_seconds=1.5)
        result = cinematic_audio_filters(fin, 10.0)
        self.assertEqual(len(result), 1)
        self.assertIn("afade=t=in", result[0])
        self.assertIn("d=1.500", result[0])

    def test_afade_out(self):
        fin = CinematicFinish(fade_out_seconds=2.0)
        result = cinematic_audio_filters(fin, 10.0)
        self.assertEqual(len(result), 1)
        self.assertIn("afade=t=out", result[0])
        self.assertIn("st=8.000", result[0])

    def test_fade_in_seconds_shared_with_video(self):
        fin = CinematicFinish(fade_in_seconds=1.0, fade_out_seconds=1.0)
        v = cinematic_video_filters(fin, 10.0)
        a = cinematic_audio_filters(fin, 10.0)
        self.assertEqual(len(v), 2)
        self.assertEqual(len(a), 2)


# ---------------------------------------------------------------------------
# Pure-function tests: final_pass_filter with cinematic
# ---------------------------------------------------------------------------


class TestFinalPassFilterCinematic(unittest.TestCase):

    def test_no_cinematic_unchanged(self):
        graph = final_pass_filter([], None, 10.0, 0, 720, None)
        self.assertIn("[0:v]null[vout]", graph)
        self.assertIn("[0:a]anull[aout]", graph)

    def test_cinematic_video_appended_to_chain(self):
        fin = CinematicFinish(color_grade="warm")
        graph = final_pass_filter([], None, 10.0, 0, 720, None, cinematic=fin)
        self.assertIn("colorbalance", graph)
        self.assertIn("[vout]", graph)
        self.assertIn("[aout]", graph)

    def test_cinematic_audio_no_music(self):
        fin = CinematicFinish(loudness_normalize=True)
        graph = final_pass_filter([], None, 10.0, 0, 720, None, cinematic=fin)
        self.assertIn("dynaudnorm", graph)
        self.assertIn("[0:a]dynaudnorm", graph)
        self.assertIn("[aout]", graph)

    def test_cinematic_audio_with_music(self):
        from backend.studio import ExportMusic
        music = ExportMusic(audio_id="a" * 32)
        fin = CinematicFinish(loudness_normalize=True)
        graph = final_pass_filter([], music, 10.0, 60, 720, None, cinematic=fin)
        self.assertIn("amix", graph)
        self.assertIn("dynaudnorm", graph)
        self.assertIn("[aout]", graph)

    def test_default_cinematic_no_effect(self):
        fin = CinematicFinish()
        graph_no = final_pass_filter([], None, 10.0, 0, 720, None)
        graph_def = final_pass_filter([], None, 10.0, 0, 720, None, cinematic=fin)
        self.assertEqual(graph_no, graph_def)


# ---------------------------------------------------------------------------
# StudioExportRequest model
# ---------------------------------------------------------------------------


class TestStudioExportRequestCinematic(unittest.TestCase):

    def _clip(self):
        return ExportClip(asset_id="x" * 32, start_seconds=0, end_seconds=5)

    def test_default_cinematic_all_off(self):
        req = StudioExportRequest(clips=[self._clip()])
        fin = req.cinematic
        self.assertFalse(fin.letterbox)
        self.assertEqual(fin.color_grade, "none")
        self.assertFalse(fin.grain)
        self.assertEqual(fin.fade_in_seconds, 0.0)
        self.assertEqual(fin.fade_out_seconds, 0.0)
        self.assertFalse(fin.loudness_normalize)

    def test_cinematic_round_trips(self):
        req = StudioExportRequest(
            clips=[self._clip()],
            cinematic=CinematicFinish(
                letterbox=True,
                color_grade="cold",
                grain=True,
                fade_in_seconds=1.0,
                fade_out_seconds=2.0,
                loudness_normalize=True,
            ),
        )
        d = req.cinematic.model_dump()
        fin2 = CinematicFinish(**d)
        self.assertTrue(fin2.letterbox)
        self.assertEqual(fin2.color_grade, "cold")
        self.assertTrue(fin2.grain)
        self.assertEqual(fin2.fade_in_seconds, 1.0)
        self.assertEqual(fin2.fade_out_seconds, 2.0)
        self.assertTrue(fin2.loudness_normalize)

    def test_invalid_color_grade_rejected(self):
        from pydantic import ValidationError
        with self.assertRaises(ValidationError):
            CinematicFinish(color_grade="sepia")  # type: ignore[arg-type]

    def test_fade_seconds_clamped(self):
        from pydantic import ValidationError
        with self.assertRaises(ValidationError):
            CinematicFinish(fade_in_seconds=10.0)


# ---------------------------------------------------------------------------
# Real-FFmpeg integration tests
# ---------------------------------------------------------------------------


@unittest.skipIf(SKIP_FFMPEG, SKIP_REASON)
class TestCinematicFFmpeg(unittest.TestCase):
    """Each test exports a short clip with one cinematic option and checks that
    FFmpeg exits 0. The exported file is verified to be non-empty."""

    def setUp(self):
        self._tmp = tempfile.mkdtemp()
        self._src = str(Path(self._tmp) / "src.mp4")
        _silent_clip(self._src, seconds=4.0)

    def _export(self, finish: CinematicFinish, out_name: str = "out.mp4") -> Path:
        """Build a minimal filter_complex with the cinematic options and run it."""
        from backend.studio import cinematic_video_filters, cinematic_audio_filters
        out = Path(self._tmp) / out_name
        vid_filters = cinematic_video_filters(finish, 4.0)
        aud_filters = cinematic_audio_filters(finish, 4.0)
        vf = ",".join(["scale=1280:720,setsar=1,fps=24,format=yuv420p"] + vid_filters)
        af = ",".join(["aresample=48000"] + aud_filters) if aud_filters else "aresample=48000"
        result = _run_ffmpeg(
            "-y",
            "-i", self._src,
            "-vf", vf,
            "-af", af,
            "-c:v", "libopenh264", "-b:v", "500k",
            "-c:a", "aac",
            "-t", "4",
            str(out),
        )
        if result.returncode != 0:
            # libopenh264 might not be in the cloud build; fall back to libx264
            result = _run_ffmpeg(
                "-y",
                "-i", self._src,
                "-vf", vf,
                "-af", af,
                "-c:v", "libx264", "-preset", "ultrafast",
                "-c:a", "aac",
                "-t", "4",
                str(out),
            )
        self.assertEqual(result.returncode, 0, msg=result.stderr[-2000:])
        self.assertGreater(out.stat().st_size, 1000)
        return out

    def test_warm_grade(self):
        self._export(CinematicFinish(color_grade="warm"))

    def test_cold_grade(self):
        self._export(CinematicFinish(color_grade="cold"))

    def test_neutral_film_grade(self):
        self._export(CinematicFinish(color_grade="neutral_film"))

    def test_letterbox(self):
        self._export(CinematicFinish(letterbox=True))

    def test_grain(self):
        self._export(CinematicFinish(grain=True))

    def test_fade_in_out(self):
        self._export(CinematicFinish(fade_in_seconds=0.5, fade_out_seconds=0.5))

    def test_loudness_normalize(self):
        self._export(CinematicFinish(loudness_normalize=True))

    def test_all_on(self):
        self._export(
            CinematicFinish(
                letterbox=True,
                color_grade="warm",
                grain=True,
                fade_in_seconds=0.5,
                fade_out_seconds=0.5,
                loudness_normalize=True,
            ),
            out_name="all_on.mp4",
        )


if __name__ == "__main__":
    unittest.main()
