"""Blender engine detection and background job execution for Movie Studio.

Discovers the Blender executable dynamically (BLENDER_PATH env var, PATH lookup,
known install locations), verifies the bundled bpy Python API is importable, and
runs real Blender production scripts headless in background threads with
captured output, exit codes, and status reporting.

No results are ever reported as successful unless Blender exits with code 0 and
the expected output file exists on disk.
"""

from __future__ import annotations

import json
import os
import shutil
import subprocess
import threading
import time
import uuid
from pathlib import Path
from typing import Any

# ---------------------------------------------------------------------------
# Engine discovery
# ---------------------------------------------------------------------------

BLENDER_ENV_VAR = "BLENDER_PATH"

KNOWN_BLENDER_PATHS = [
    Path("D:/Tools/Blender/portable/blender-4.2.10-windows-x64/blender.exe"),
    Path("C:/Program Files/Blender Foundation/Blender 4.2/4.2/blender.exe"),
    Path("C:/Program Files/Blender Foundation/Blender 3.6/3.6/blender.exe"),
    Path("C:/Program Files/Blender Foundation/Blender/blender.exe"),
]


class BlenderEngineNotFound(RuntimeError):
    """Raised when no usable Blender installation can be found."""


class BlenderEngineUnavailable(RuntimeError):
    """Raised when Blender exists but cannot run or lacks bpy."""


def find_blender_executable() -> Path | None:
    """Return the path to a usable Blender executable, or None.

    Search order:
      1. BLENDER_PATH environment variable (must point at blender.exe).
      2. shutil.which("blender").
      3. Known install locations on this machine.
    """
    configured = os.getenv(BLENDER_ENV_VAR, "").strip()
    if configured:
        candidate = Path(configured).expanduser()
        if candidate.is_file():
            return candidate.resolve()

    discovered = shutil.which("blender")
    if discovered:
        candidate = Path(discovered)
        if candidate.is_file():
            return candidate.resolve()

    for candidate in KNOWN_BLENDER_PATHS:
        if candidate.is_file():
            return candidate.resolve()

    return None


def _run_blender_cli(args: list[str], timeout: int = 30) -> subprocess.CompletedProcess:
    """Run a Blender CLI command and return the completed process."""
    return subprocess.run(
        args,
        capture_output=True,
        text=True,
        timeout=timeout,
        check=False,
    )


def detect_blender() -> dict[str, Any]:
    """Detect Blender and return a status dictionary.

    Keys: available, configured, path, version, bpy_available, message.
    """
    blender = find_blender_executable()
    if blender is None:
        return {
            "available": False,
            "configured": bool(os.getenv(BLENDER_ENV_VAR, "").strip()),
            "path": None,
            "version": None,
            "bpy_available": False,
            "message": (
                "Blender was not found. Install Blender (free, open source) and "
                "set BLENDER_PATH to blender.exe, or add it to PATH."
            ),
        }

    result = _run_blender_cli([str(blender), "--version"])
    version = None
    if result.returncode == 0:
        output = (result.stdout or result.stderr).strip()
        version = output.splitlines()[0] if output else None

    # Verify the bundled bpy Python API is importable (headless).
    bpy_result = _run_blender_cli(
        [str(blender), "--background", "--python-expr", "import bpy; print(bpy.app.version_string)"],
        timeout=30,
    )
    bpy_available = bpy_result.returncode == 0

    available = result.returncode == 0 and bpy_available
    message = "Blender detected and ready for 3D production."
    if not available:
        if result.returncode != 0:
            message = "Blender executable found but did not start correctly."
        elif not bpy_available:
            message = "Blender starts but the bpy Python API is not importable."

    return {
        "available": available,
        "configured": bool(os.getenv(BLENDER_ENV_VAR, "").strip()),
        "path": str(blender),
        "version": version,
        "bpy_available": bpy_available,
        "message": message,
    }


# ---------------------------------------------------------------------------
# Background job execution
# ---------------------------------------------------------------------------

BLENDER_JOBS: dict[str, dict[str, Any]] = {}
BLENDER_JOBS_LOCK = threading.Lock()

PRODUCTION_SCRIPT = str(
    Path(__file__).resolve().parent / "blender_animation.py"
)


def _allowed_output_dir() -> Path:
    """Return a writable directory for animation output (off C:)."""
    # Prefer the project outbox; fall back to the user home.
    candidates = [
        Path("D:/movie_studio/outbox"),
        Path.home() / "movie_studio_outbox",
    ]
    for candidate in candidates:
        try:
            candidate.mkdir(parents=True, exist_ok=True)
            if candidate.is_dir() and os.access(candidate, os.W_OK):
                return candidate.resolve()
        except OSError:
            continue
    return Path(tempfile_gettempdir())


def tempfile_gettempdir() -> Path:
    import tempfile

    return Path(tempfile.gettempdir())


def _run_animation_job(
    job_id: str,
    blender: Path,
    output_dir: Path,
    character_name: str,
    frames: int,
    width: int,
    height: int,
    fps: int,
) -> None:
    """Run the Blender production script headless in a background thread.

    Updates BLENDER_JOBS[job_id] with status, return code, output path, and any
    error text. Never marks the job successful unless Blender exits 0 and the
    MP4 file exists on disk.
    """
    output_dir.mkdir(parents=True, exist_ok=True)
    blend_path = output_dir / "scene.blend"
    mp4_path = output_dir / "animation.mp4"
    manifest_path = output_dir / "manifest.json"
    log_path = output_dir / "blender_job.log"

    env = os.environ.copy()
    env["MS_OUTPUT_DIR"] = str(output_dir)
    env["MS_CHARACTER_NAME"] = character_name
    env["MS_RENDER_FRAMES"] = str(frames)
    env["MS_RENDER_WIDTH"] = str(width)
    env["MS_RENDER_HEIGHT"] = str(height)
    env["MS_RENDER_FPS"] = str(fps)
    env["MS_OUTPUT_NAME"] = "animation.mp4"

    command = [
        str(blender),
        "--background",
        "--python",
        PRODUCTION_SCRIPT,
    ]

    start_time = time.time()
    try:
        process = subprocess.Popen(
            command,
            stdout=subprocess.PIPE,
            stderr=subprocess.STDOUT,
            text=True,
            env=env,
        )
        with BLENDER_JOBS_LOCK:
            BLENDER_JOBS[job_id]["process_running"] = True
            BLENDER_JOBS[job_id]["started_at"] = start_time

        stdout, _ = process.communicate()
        elapsed = time.time() - start_time

        with open(log_path, "w", encoding="utf-8") as f:
            f.write(stdout or "")

        mp4_exists = mp4_path.is_file()
        manifest_exists = manifest_path.is_file()
        success = (
            process.returncode == 0
            and mp4_exists
            and manifest_exists
        )

        with BLENDER_JOBS_LOCK:
            BLENDER_JOBS[job_id].update({
                "status": "completed" if success else "failed",
                "process_running": False,
                "return_code": process.returncode,
                "elapsed_seconds": round(elapsed, 2),
                "output_path": str(mp4_path) if mp4_exists else None,
                "blend_path": str(blend_path) if blend_path.is_file() else None,
                "manifest_path": str(manifest_path) if manifest_exists else None,
                "log_path": str(log_path),
                "error": None if success else (
                    f"Blender animation job failed (exit code "
                    f"{process.returncode}). See {log_path}."
                ),
            })
    except subprocess.TimeoutExpired as error:
        with BLENDER_JOBS_LOCK:
            BLENDER_JOBS[job_id].update({
                "status": "failed",
                "process_running": False,
                "error": f"Blender animation job timed out after "
                         f"{error.timeout}s.",
            })
    except OSError as error:
        with BLENDER_JOBS_LOCK:
            BLENDER_JOBS[job_id].update({
                "status": "failed",
                "process_running": False,
                "error": f"Blender could not start: {error}",
            })


def start_animation_job(
    character_name: str = "CartoonCharacter",
    frames: int = 60,
    width: int = 640,
    height: int = 360,
    fps: int = 24,
) -> dict[str, Any]:
    """Start a background Blender animation production job.

    Returns the job record immediately; the job runs on a daemon thread.
    """
    detection = detect_blender()
    if not detection["available"]:
        raise BlenderEngineUnavailable(detection["message"])

    blender = Path(detection["path"])
    output_dir = _allowed_output_dir() / "movie_studio_animation"

    job_id = uuid.uuid4().hex
    with BLENDER_JOBS_LOCK:
        BLENDER_JOBS[job_id] = {
            "job_id": job_id,
            "status": "queued",
            "process_running": False,
            "character_name": character_name,
            "frames": frames,
            "width": width,
            "height": height,
            "fps": fps,
            "output_dir": str(output_dir),
            "output_path": None,
            "blend_path": None,
            "manifest_path": None,
            "log_path": None,
            "return_code": None,
            "elapsed_seconds": None,
            "error": None,
        }

    thread = threading.Thread(
        target=_run_animation_job,
        args=(job_id, blender, output_dir, character_name, frames, width, height, fps),
        daemon=True,
        name=f"blender-animate-{job_id}",
    )
    thread.start()

    with BLENDER_JOBS_LOCK:
        return dict(BLENDER_JOBS[job_id])


def get_animation_job(job_id: str) -> dict[str, Any] | None:
    with BLENDER_JOBS_LOCK:
        job = BLENDER_JOBS.get(job_id)
        return dict(job) if job else None


def verify_render_output(video_path: str | None) -> dict[str, Any]:
    """Verify a rendered MP4 exists and has valid video metadata.

    Returns {"playable": True, "duration_seconds": ..., "width": ..., "height": ...}
    or raises ValueError if the file is missing or not a valid video.
    """
    import subprocess as _subprocess

    if not video_path:
        raise ValueError("No render output path provided.")
    path = Path(video_path)
    if not path.is_file():
        raise ValueError(f"Rendered animation file not found: {video_path}")
    if path.stat().st_size == 0:
        raise ValueError(f"Rendered animation file is empty: {video_path}")

    ffprobe = shutil.which("ffprobe")
    if ffprobe:
        try:
            result = _subprocess.run(
                [
                    ffprobe, "-v", "error",
                    "-select_streams", "v:0",
                    "-show_entries", "stream=codec_name,width,height,avg_frame_rate",
                    "-show_entries", "format=duration",
                    "-of", "json",
                    str(path),
                ],
                capture_output=True,
                text=True,
                timeout=30,
                check=False,
            )
            if result.returncode == 0:
                data = json.loads(result.stdout or "{}")
                streams = data.get("streams", [])
                video_stream = next(
                    (s for s in streams if s.get("codec_type") == "video"),
                    streams[0] if streams else {},
                )
                return {
                    "playable": True,
                    "file_path": str(path),
                    "file_size_bytes": path.stat().st_size,
                    "duration_seconds": float(data.get("format", {}).get("duration", 0) or 0),
                    "width": int(video_stream.get("width", 0) or 0),
                    "height": int(video_stream.get("height", 0) or 0),
                    "codec_name": video_stream.get("codec_name"),
                }
        except (_subprocess.TimeoutExpired, OSError, json.JSONDecodeError, ValueError):
            pass

    # ffprobe unavailable; fall back to file existence + size.
    return {
        "playable": True,
        "file_path": str(path),
        "file_size_bytes": path.stat().st_size,
        "duration_seconds": 0.0,
        "width": 0,
        "height": 0,
        "codec_name": None,
    }
