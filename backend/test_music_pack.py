"""Tests for the music_pack module and brain auto_music action."""

import csv
import io
import os
import sys
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

# Allow running from project root or backend/.
sys.path.insert(0, str(Path(__file__).parent))

try:
    from . import brain, music_pack
except ImportError:
    import brain
    import music_pack


def _make_pack(tmpdir: Path, files: list[str]) -> Path:
    """Create a minimal pack directory with empty files."""
    pack = tmpdir / "pack"
    pack.mkdir()
    for name in files:
        (pack / name).write_bytes(b"")
    return pack


def _write_register(directory: Path, rows: list[dict]) -> None:
    csv_path = directory / music_pack.REGISTER_FILENAME
    with csv_path.open("w", newline="", encoding="utf-8") as fh:
        writer = csv.DictWriter(fh, fieldnames=music_pack.REGISTER_COLUMNS)
        writer.writeheader()
        for row in rows:
            full_row = {c: row.get(c, "") for c in music_pack.REGISTER_COLUMNS}
            writer.writerow(full_row)


class ScanPackTests(unittest.TestCase):
    def test_scan_empty_dir(self):
        with tempfile.TemporaryDirectory() as td:
            tracks = music_pack.scan_pack(Path(td))
        self.assertEqual(tracks, [])

    def test_scan_none_dir(self):
        self.assertEqual(music_pack.scan_pack(None), [])

    def test_scan_nonexistent_dir(self):
        self.assertEqual(music_pack.scan_pack(Path("/no/such/dir")), [])

    def test_scan_parses_mood_and_title(self):
        with tempfile.TemporaryDirectory() as td:
            pack = _make_pack(Path(td), ["calm_morning_mist.mp3"])
            tracks = music_pack.scan_pack(pack)
        self.assertEqual(len(tracks), 1)
        self.assertEqual(tracks[0].mood, "calm")
        self.assertEqual(tracks[0].title, "morning mist")
        self.assertEqual(tracks[0].filename, "calm_morning_mist.mp3")
        self.assertEqual(len(tracks[0].id), 32)

    def test_scan_ignores_bad_filename(self):
        with tempfile.TemporaryDirectory() as td:
            pack = _make_pack(Path(td), ["noseparator.mp3", "unknownmood_theme.mp3"])
            tracks = music_pack.scan_pack(pack)
        self.assertEqual(tracks, [])

    def test_scan_multiple_moods(self):
        with tempfile.TemporaryDirectory() as td:
            pack = _make_pack(
                Path(td),
                ["calm_rain.mp3", "epic_battle.mp3", "happy_dance.mp3"],
            )
            tracks = music_pack.scan_pack(pack)
        moods = {t.mood for t in tracks}
        self.assertEqual(moods, {"calm", "epic", "happy"})

    def test_make_id_is_deterministic(self):
        a = music_pack.make_id("calm_rain.mp3")
        b = music_pack.make_id("calm_rain.mp3")
        self.assertEqual(a, b)
        self.assertEqual(len(a), 32)

    def test_make_id_differs_by_filename(self):
        self.assertNotEqual(
            music_pack.make_id("calm_rain.mp3"),
            music_pack.make_id("calm_shine.mp3"),
        )


class RegisterTests(unittest.TestCase):
    def test_load_register_missing_file(self):
        with tempfile.TemporaryDirectory() as td:
            reg = music_pack.load_register(Path(td))
        self.assertEqual(reg, {})

    def test_load_register_none(self):
        self.assertEqual(music_pack.load_register(None), {})

    def test_load_register_reads_rows(self):
        with tempfile.TemporaryDirectory() as td:
            pack = Path(td)
            _write_register(
                pack,
                [{"file": "calm_rain.mp3", "licence": "CC0", "source": "freesound"}],
            )
            reg = music_pack.load_register(pack)
        self.assertIn("calm_rain.mp3", reg)
        self.assertEqual(reg["calm_rain.mp3"]["licence"], "CC0")

    def test_licensed_tracks_excludes_blocked(self):
        with tempfile.TemporaryDirectory() as td:
            pack = _make_pack(Path(td), ["calm_rain.mp3", "happy_bounce.mp3"])
            _write_register(pack, [{"file": "calm_rain.mp3", "licence": "CC0"}])
            tracks = music_pack.licensed_tracks(pack)
        self.assertEqual(len(tracks), 1)
        self.assertEqual(tracks[0].filename, "calm_rain.mp3")

    def test_licensed_tracks_all_blocked_when_no_register(self):
        with tempfile.TemporaryDirectory() as td:
            pack = _make_pack(Path(td), ["calm_rain.mp3"])
            tracks = music_pack.licensed_tracks(pack)
        self.assertEqual(tracks, [])


class PickForMoodTests(unittest.TestCase):
    def test_pick_returns_licensed_track(self):
        with tempfile.TemporaryDirectory() as td:
            pack = _make_pack(Path(td), ["calm_rain.mp3"])
            _write_register(pack, [{"file": "calm_rain.mp3", "licence": "CC0"}])
            track = music_pack.pick_for_mood("calm", pack)
        self.assertIsNotNone(track)
        self.assertEqual(track.mood, "calm")

    def test_pick_returns_none_when_mood_not_found(self):
        with tempfile.TemporaryDirectory() as td:
            pack = _make_pack(Path(td), ["calm_rain.mp3"])
            _write_register(pack, [{"file": "calm_rain.mp3", "licence": "CC0"}])
            track = music_pack.pick_for_mood("epic", pack)
        self.assertIsNone(track)

    def test_pick_returns_none_when_no_licence(self):
        with tempfile.TemporaryDirectory() as td:
            pack = _make_pack(Path(td), ["calm_rain.mp3"])
            # No register written → all tracks blocked
            track = music_pack.pick_for_mood("calm", pack)
        self.assertIsNone(track)

    def test_pick_returns_none_when_no_pack(self):
        track = music_pack.pick_for_mood("calm", None)
        self.assertIsNone(track)


class BrainAutoMusicTests(unittest.TestCase):
    """validate_action for auto_music converts to add_music or clarify."""

    def _ctx(self):
        return brain.BrainContext()

    def test_validate_auto_music_no_pack_dir(self):
        """No MOVIE_MUSIC_PACK_DIR → clarify."""
        with patch.object(music_pack, "pack_dir", return_value=None):
            action = brain.BrainAction(action="auto_music", mood="calm")
            result = brain.validate_action(action, self._ctx())
        self.assertEqual(result.action, "clarify")
        self.assertIn("licensed", result.question.lower())

    def test_validate_auto_music_no_track(self):
        """No licensed track for mood → clarify."""
        with tempfile.TemporaryDirectory() as td:
            pack = _make_pack(Path(td), ["happy_dance.mp3"])
            _write_register(pack, [{"file": "happy_dance.mp3", "licence": "CC0"}])
            with patch.object(music_pack, "pack_dir", return_value=pack):
                action = brain.BrainAction(action="auto_music", mood="calm")
                result = brain.validate_action(action, self._ctx())
        self.assertEqual(result.action, "clarify")

    def test_validate_auto_music_converts_to_add_music(self):
        """Licensed track found → converted to add_music."""
        with tempfile.TemporaryDirectory() as td:
            pack = _make_pack(Path(td), ["calm_rain.mp3"])
            _write_register(pack, [{"file": "calm_rain.mp3", "licence": "CC0"}])
            with patch.object(music_pack, "pack_dir", return_value=pack):
                action = brain.BrainAction(action="auto_music", mood="calm")
                result = brain.validate_action(action, self._ctx())
        self.assertEqual(result.action, "add_music")
        self.assertEqual(result.music, "calm_rain.mp3")
        self.assertEqual(result.volume_percent, 40)

    def test_validate_auto_music_blocked_track(self):
        """Track exists but has no licence row → clarify."""
        with tempfile.TemporaryDirectory() as td:
            pack = _make_pack(Path(td), ["calm_rain.mp3"])
            # No register written
            with patch.object(music_pack, "pack_dir", return_value=pack):
                action = brain.BrainAction(action="auto_music", mood="calm")
                result = brain.validate_action(action, self._ctx())
        self.assertEqual(result.action, "clarify")

    def test_validate_auto_music_unknown_mood(self):
        """Unknown mood → clarify."""
        with patch.object(music_pack, "pack_dir", return_value=None):
            action = brain.BrainAction(action="auto_music", mood="spooky")
            result = brain.validate_action(action, self._ctx())
        self.assertEqual(result.action, "clarify")
        self.assertIn("moods", result.question.lower())


class BrainKeywordShortcutTests(unittest.TestCase):
    """interpret() keyword shortcut for mood music (no Ollama needed)."""

    def _interpret_keyword(self, text: str, pack=None):
        req = brain.InterpretRequest(text=text)
        with patch.object(music_pack, "pack_dir", return_value=pack):
            return brain.interpret(req)

    def test_add_calm_music_skips_ollama(self):
        """'add calm music' → auto_music → clarify (no pack) without calling AI."""
        with patch.object(brain, "_run_json", side_effect=AssertionError("should not call AI")):
            with patch.object(music_pack, "pack_dir", return_value=None):
                result = brain.interpret(brain.InterpretRequest(text="add calm music"))
        self.assertEqual(len(result["actions"]), 1)
        self.assertEqual(result["actions"][0]["action"], "clarify")

    def test_add_happy_music_shortcut(self):
        """'add some happy music' also triggers the shortcut."""
        with patch.object(brain, "_run_json", side_effect=AssertionError("should not call AI")):
            with patch.object(music_pack, "pack_dir", return_value=None):
                result = brain.interpret(brain.InterpretRequest(text="add some happy music"))
        self.assertEqual(result["actions"][0]["action"], "clarify")

    def test_non_mood_phrase_calls_ai(self):
        """Normal request still calls the AI."""
        called = []

        def fake_run(provider, system, user, schema, gemini_call):
            called.append(True)
            return '{"actions": [{"action": "clarify", "question": "what?"}]}'

        with patch.object(brain, "_run_json", side_effect=fake_run):
            with patch.object(music_pack, "pack_dir", return_value=None):
                brain.interpret(brain.InterpretRequest(text="trim clip 2 to 5 seconds"))
        self.assertTrue(called, "AI was not called for a non-mood request")

    def test_check_sentence_not_in_examples(self):
        """Worked examples must not copy the check sentence 'add calm music'."""
        for sentence, _ in brain.EXAMPLES:
            self.assertNotEqual(
                sentence.lower().strip(),
                "add calm music",
                "Worked example copied the check sentence",
            )


class TrackByIdTests(unittest.TestCase):
    def test_track_by_id_found(self):
        with tempfile.TemporaryDirectory() as td:
            pack = _make_pack(Path(td), ["calm_rain.mp3"])
            expected_id = music_pack.make_id("calm_rain.mp3")
            track = music_pack.track_by_id(expected_id, pack)
        self.assertIsNotNone(track)
        self.assertEqual(track.filename, "calm_rain.mp3")

    def test_track_by_id_not_found(self):
        with tempfile.TemporaryDirectory() as td:
            pack = _make_pack(Path(td), ["calm_rain.mp3"])
            track = music_pack.track_by_id("a" * 32, pack)
        self.assertIsNone(track)


if __name__ == "__main__":
    unittest.main()
