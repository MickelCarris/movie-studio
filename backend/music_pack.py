"""Music pack: a folder of royalty-free tracks named mood_title.mp3.

Tracks are only usable after they appear in the licence register
(music_pack/licence_register.csv). Any track not listed there is "blocked"
and must never be added to a movie or export.
"""

from __future__ import annotations

import csv
import hashlib
import json
import os
import re
import subprocess
from dataclasses import dataclass
from datetime import datetime, timezone
from pathlib import Path
from typing import Any

MOODS = ["calm", "happy", "funny", "sad", "tense", "epic", "mystery"]
_MOOD_PAT = re.compile(
    r"^(" + "|".join(MOODS) + r")_(.+)\.(mp3|wav|m4a|aac|ogg|flac|opus)$",
    re.IGNORECASE,
)
REGISTER_FILENAME = "licence_register.csv"
REGISTER_COLUMNS = ["file", "source", "licence", "url", "date_added", "attribution_required"]


@dataclass(frozen=True)
class PackTrack:
    id: str          # MD5 of filename (32 hex chars) — stable, path-free
    filename: str    # e.g. calm_morning_mist.mp3
    mood: str        # lowercase mood word
    title: str       # human-readable title (derived from filename)
    path: Path       # absolute path to the file


def pack_dir() -> Path | None:
    """Return the music pack directory from MOVIE_MUSIC_PACK_DIR, or None."""
    value = os.environ.get("MOVIE_MUSIC_PACK_DIR", "").strip()
    return Path(value) if value else None


def make_id(filename: str) -> str:
    """Stable 32-hex-char ID for a pack track, derived from its filename."""
    return hashlib.md5(filename.lower().encode()).hexdigest()


def scan_pack(directory: Path | None) -> list[PackTrack]:
    """Return all well-named tracks in *directory* (must exist).

    Filenames must be ``mood_title.ext``.  Tracks with no licence row are
    *not* excluded here — call :func:`licensed_tracks` for that filter.
    """
    if directory is None or not directory.is_dir():
        return []
    tracks: list[PackTrack] = []
    for entry in sorted(directory.iterdir()):
        if not entry.is_file():
            continue
        m = _MOOD_PAT.match(entry.name)
        if not m:
            continue
        mood = m.group(1).lower()
        raw_title = m.group(2)
        title = raw_title.replace("_", " ").strip()
        tracks.append(
            PackTrack(
                id=make_id(entry.name),
                filename=entry.name,
                mood=mood,
                title=title,
                path=entry,
            )
        )
    return tracks


def load_register(directory: Path | None) -> dict[str, dict[str, str]]:
    """Return the licence register as ``{filename: row_dict}``.

    Returns an empty dict when the directory is None or the CSV is missing.
    """
    if directory is None:
        return {}
    csv_path = directory / REGISTER_FILENAME
    if not csv_path.is_file():
        return {}
    rows: dict[str, dict[str, str]] = {}
    try:
        with csv_path.open(newline="", encoding="utf-8") as fh:
            reader = csv.DictReader(fh)
            for row in reader:
                filename = row.get("file", "").strip()
                if filename:
                    rows[filename] = dict(row)
    except OSError:
        pass
    return rows


def licensed_tracks(directory: Path | None) -> list[PackTrack]:
    """Tracks that have a row in the licence register."""
    register = load_register(directory)
    return [t for t in scan_pack(directory) if t.filename in register]


def pick_for_mood(mood: str, directory: Path | None) -> PackTrack | None:
    """Return the first licensed track matching *mood*, or None."""
    lower = mood.strip().lower()
    for track in licensed_tracks(directory):
        if track.mood == lower:
            return track
    return None


def track_by_id(pack_id: str, directory: Path | None) -> PackTrack | None:
    """Find a pack track by its synthetic ID."""
    for track in scan_pack(directory):
        if track.id == pack_id:
            return track
    return None


def _probe_duration(path: Path) -> float:
    """Return duration in seconds via ffprobe; 0.0 if unavailable."""
    ffprobe = os.environ.get("FFPROBE_PATH", "ffprobe").strip() or "ffprobe"
    try:
        result = subprocess.run(
            [ffprobe, "-v", "quiet", "-print_format", "json", "-show_streams", str(path)],
            capture_output=True,
            timeout=10,
        )
        data = json.loads(result.stdout)
        for stream in data.get("streams", []):
            dur = stream.get("duration")
            if dur:
                return float(dur)
    except Exception:
        pass
    return 0.0


def as_audio_asset_dict(track: PackTrack, probe: bool = True) -> dict[str, Any]:
    """Return an AudioAsset-compatible dict for a pack track."""
    duration = _probe_duration(track.path) if probe and track.path.is_file() else 0.0
    suffix = track.path.suffix.lower().lstrip(".")
    codec_map = {"mp3": "mp3", "wav": "pcm_s16le", "m4a": "aac", "aac": "aac",
                 "ogg": "vorbis", "flac": "flac", "opus": "opus"}
    codec = codec_map.get(suffix, suffix)
    size = track.path.stat().st_size if track.path.is_file() else 0
    mtime = track.path.stat().st_mtime if track.path.is_file() else 0.0
    created_at = datetime.fromtimestamp(mtime, tz=timezone.utc).isoformat()
    return {
        "id": track.id,
        "filename": track.filename,
        "file_size_bytes": size,
        "duration_seconds": duration,
        "audio_codec": codec,
        "created_at": created_at,
    }
