
import json
import logging
import math
import os
import queue
import re
import shutil
import subprocess
import tempfile
import threading
import time
import uuid
from datetime import datetime, timezone
from fractions import Fraction
from pathlib import Path
from typing import Any, Literal

from dotenv import load_dotenv
from fastapi import BackgroundTasks, FastAPI, File, HTTPException, UploadFile
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import FileResponse
from pydantic import BaseModel, Field
from google import genai

try:
    from . import brain, cloud_render, kaggle_auto, music_pack, studio
except ImportError:  # Started as `uvicorn main:app` from inside backend/.
    import brain
    import cloud_render
    import kaggle_auto
    import music_pack  # type: ignore[no-redef]
    import studio

# Load optional settings (including the optional Gemini key) from .env.
load_dotenv()

api_key = os.getenv("GEMINI_API_KEY", "").strip()

# Gemini is optional. Without a key the backend still starts, and everything
# except Gemini (media, editing, export, local Ollama AI) keeps working.
client = genai.Client(api_key=api_key) if api_key else None

DEFAULT_GEMINI_MODEL = "gemini-2.0-flash"
MAX_TOTAL_ATTEMPTS = 3
BACKOFF_BASE_SECONDS = 1
MAX_MEDIA_FILE_BYTES = 250_000_000
MAX_RENDER_IMPORT_BYTES = 1_500_000_000
MAX_MULTIPART_OVERHEAD_BYTES = 1024 * 1024
FFPROBE_TIMEOUT_SECONDS = 30
FFMPEG_TIMEOUT_SECONDS = 60
EXPORT_TIMEOUT_SECONDS = 20 * 60
MAX_EXPORT_CLIPS = 20
MAX_EXPORT_DURATION_SECONDS = 10 * 60
SUPPORTED_VIDEO_EXTENSIONS = {
    ".avi",
    ".m4v",
    ".mkv",
    ".mov",
    ".mp4",
    ".mpeg",
    ".mpg",
    ".webm",
    ".wmv",
}
# Still images stored as clips with a fixed default duration.
SUPPORTED_IMAGE_EXTENSIONS = {".png", ".jpg", ".jpeg", ".gif", ".bmp", ".webp", ".tiff", ".tif"}
# All accepted upload extensions (video + still image).
SUPPORTED_MEDIA_EXTENSIONS = SUPPORTED_VIDEO_EXTENSIONS | SUPPORTED_IMAGE_EXTENSIONS
# Default and maximum displayed seconds for a still-image clip.
STILL_DEFAULT_SECONDS = 4.0
STILL_MAX_SECONDS = studio.MAX_STILL_SECONDS
UNAVAILABLE_MESSAGE = (
    "Story generation is temporarily unavailable. Please try again shortly."
)
logger = logging.getLogger(__name__)
EXPORT_LOCK = threading.Lock()

app = FastAPI(title="AI Movie Studio Backend")


@app.on_event("startup")
def _remove_leftover_temp_files() -> None:
    # Upload spooling and any other tempfile use goes to the project temp
    # folder (off C:) instead of the Windows temp folder.
    try:
        tempfile.tempdir = str(_temp_root())
    except OSError:
        logger.warning("Could not use the project temp folder; using system temp")
    removed = _clean_stale_temp()
    if removed:
        logger.info("Removed %d leftover temp folder(s)", removed)

allowed_cors_origins = [
    origin.strip()
    for origin in os.getenv("CORS_ALLOWED_ORIGINS", "").split(",")
    if origin.strip()
]


class UploadTooLarge(Exception):
    pass


class MediaUploadLimitMiddleware:
    def __init__(self, app):
        self.app = app

    async def __call__(self, scope, receive, send):
        limits = {
            "/media": MAX_MEDIA_FILE_BYTES,
            "/audio": MAX_MEDIA_FILE_BYTES,
            "/render/kaggle/import": MAX_RENDER_IMPORT_BYTES,
        }
        if (
            scope["type"] != "http"
            or scope["method"] != "POST"
            or scope["path"] not in limits
        ):
            await self.app(scope, receive, send)
            return

        max_request_bytes = limits[scope["path"]] + MAX_MULTIPART_OVERHEAD_BYTES
        headers = dict(scope.get("headers", []))
        content_length = headers.get(b"content-length")
        if content_length:
            try:
                declared_length = int(content_length)
            except ValueError:
                declared_length = 0
            if declared_length > max_request_bytes:
                await self._send_too_large(send)
                return

        received_bytes = 0
        response_started = False

        async def limited_receive():
            nonlocal received_bytes
            message = await receive()
            if message["type"] == "http.request":
                received_bytes += len(message.get("body", b""))
                if received_bytes > max_request_bytes:
                    raise UploadTooLarge
            return message

        async def tracked_send(message):
            nonlocal response_started
            if message["type"] == "http.response.start":
                response_started = True
            await send(message)

        try:
            await self.app(scope, limited_receive, tracked_send)
        except UploadTooLarge:
            if not response_started:
                await self._send_too_large(send)

    @staticmethod
    async def _send_too_large(send):
        body = b'{"detail":"Maximum upload size is 250 MB."}'
        await send(
            {
                "type": "http.response.start",
                "status": 413,
                "headers": [
                    (b"content-type", b"application/json"),
                    (b"content-length", str(len(body)).encode("ascii")),
                ],
            }
        )
        await send({"type": "http.response.body", "body": body})


app.add_middleware(MediaUploadLimitMiddleware)
app.add_middleware(
    CORSMiddleware,
    allow_origins=allowed_cors_origins,
    allow_origin_regex=r"^https?://(localhost|127\.0\.0\.1)(:\d+)?$",
    allow_methods=["*"],
    allow_headers=["*"],
)


class StoryRequest(BaseModel):
    idea: str
    title: str = "Untitled Movie"
    genre: str = "Action"
    duration: str = "5 minutes"
    # None means "use the backend default", which is the local Ollama AI.
    provider: Literal["ollama", "gemini"] | None = None


class BlenderOpenRequest(BaseModel):
    path: str = Field(min_length=1, max_length=4096)


class BlenderRenderRequest(BaseModel):
    project_path: str = Field(min_length=1, max_length=4096)
    output_directory: str = Field(min_length=1, max_length=4096)
    start_frame: int = Field(default=1, ge=1, le=100000)
    end_frame: int = Field(default=1, ge=1, le=100000)


class ChromaKeyRequest(BaseModel):
    asset_id: str = Field(min_length=32, max_length=32)
    key_color: str = Field(default="0x00FF00", pattern=r"^#?[0-9A-Fa-f]{6}$")
    similarity: float = Field(default=0.15, ge=0.01, le=1.0)
    blend: float = Field(default=0.08, ge=0.0, le=1.0)


class MediaAsset(BaseModel):
    id: str
    filename: str
    file_size_bytes: int
    duration_seconds: float
    width: int
    height: int
    frame_rate: float | None
    video_codec: str
    audio_codec: str | None
    thumbnail_url: str
    created_at: datetime


# Clips may carry volume, mute, fades and a transition; the request may add
# music, titles and a YouTube preset. Old requests (clips with trims only)
# keep working unchanged. See studio.py.
ExportClipRequest = studio.ExportClip
CreateExportRequest = studio.StudioExportRequest


class ExportJob(BaseModel):
    id: str
    status: Literal["queued", "processing", "completed", "failed"]
    progress_percent: int
    error_message: str | None = None
    download_url: str | None = None
    duration_seconds: float | None = None
    file_size_bytes: int | None = None
    width: int | None = None
    height: int | None = None
    stage: str | None = None
    created_at: datetime
    updated_at: datetime


class StoryGenerationUnavailable(Exception):
    """Raised when configured model attempts cannot generate a story."""


class GeminiNotConfigured(StoryGenerationUnavailable):
    """Raised when Gemini is chosen but no GEMINI_API_KEY is set."""


GEMINI_NOT_CONFIGURED_MESSAGE = (
    "Gemini is optional and is not set up. Add GEMINI_API_KEY to backend/.env "
    "and restart the backend, or switch back to the local AI (Ollama)."
)


class MediaEngineUnavailable(Exception):
    pass


class InvalidVideoFile(Exception):
    pass


class MediaProcessingTimeout(Exception):
    pass


class ExportProcessingError(Exception):
    pass


def _media_root() -> Path:
    configured_root = os.getenv("MOVIE_MEDIA_DIR")
    root = (
        Path(configured_root).expanduser()
        if configured_root
        else Path.home() / "Videos" / "MovieStudio" / "media"
    )
    if not root.is_absolute():
        raise OSError("MOVIE_MEDIA_DIR must be an absolute path")
    return root.resolve()


def _temp_root() -> Path:
    """Folder for temporary upload/export work (default: <project>/temp).

    Kept off the C: drive by default; override with MOVIE_TEMP_DIR. Every job
    deletes its own folder when it finishes, and leftovers from a crash are
    removed when the backend starts.
    """
    configured = os.getenv("MOVIE_TEMP_DIR", "").strip()
    root = (
        Path(configured).expanduser()
        if configured
        else Path(__file__).resolve().parent.parent / "temp"
    )
    if not root.is_absolute():
        raise OSError("MOVIE_TEMP_DIR must be an absolute path")
    root.mkdir(parents=True, exist_ok=True)
    return root.resolve()


def _is_allowed_path(path: Path) -> bool:
    """Return True only when path resolves inside an approved directory tree."""
    resolved = path.resolve()
    allowed = [_media_root(), _temp_root()]
    try:
        allowed.append(studio.projects_root().resolve())
    except OSError:
        pass
    return any(
        resolved == root or root in resolved.parents
        for root in allowed
    )


def _clean_stale_temp(max_age_seconds: float = 6 * 60 * 60) -> int:
    """Delete temp job folders older than max_age_seconds; return how many."""
    try:
        root = _temp_root()
    except OSError:
        return 0
    removed = 0
    now = time.time()
    for entry in root.iterdir():
        if not entry.name.startswith((".upload-", ".work-", ".render-", "tmp")):
            continue
        try:
            if now - entry.stat().st_mtime > max_age_seconds:
                shutil.rmtree(entry) if entry.is_dir() else entry.unlink()
                removed += 1
        except OSError:
            logger.warning("Could not remove stale temp entry %s", entry)
    return removed


def _same_drive(a: Path, b: Path) -> bool:
    return a.drive.lower() == b.drive.lower()


def _move_into_place(source: Path, destination: Path) -> None:
    """Move a file or folder, also across drives, without exposing a partial
    copy: copy to a hidden staging name next to the destination, then rename."""
    try:
        os.replace(source, destination)
        return
    except OSError:
        if _same_drive(source, destination):
            raise
    staging = destination.with_name(f".incoming-{uuid.uuid4().hex}")
    try:
        if source.is_dir():
            shutil.copytree(source, staging)
        else:
            shutil.copy2(source, staging)
        os.replace(staging, destination)
    except OSError:
        if staging.exists():
            shutil.rmtree(staging, ignore_errors=True) if staging.is_dir() else staging.unlink(missing_ok=True)
        raise
    if source.is_dir():
        shutil.rmtree(source, ignore_errors=True)
    else:
        source.unlink(missing_ok=True)


def _media_engine_path(variable_name: str) -> Path:
    configured_path = os.getenv(variable_name, "").strip()
    if not configured_path:
        raise MediaEngineUnavailable

    path = Path(configured_path).expanduser()
    if not path.is_absolute() or not path.is_file():
        raise MediaEngineUnavailable
    return path


def _safe_display_filename(filename: str) -> str:
    name = filename.replace("\\", "/").rsplit("/", maxsplit=1)[-1]
    return "".join(character for character in name if character.isprintable())[
        :180
    ].strip()


def _image_metadata(image_path: Path, ffprobe_path: Path) -> dict[str, Any]:
    """Return synthetic clip metadata for a still image (PNG, JPEG, …).

    FFprobe reads the dimensions; duration is set to the default still display
    time; video_codec is 'still' so the export pipeline can tell them apart.
    """
    try:
        result = subprocess.run(
            [
                str(ffprobe_path),
                "-v", "error",
                "-protocol_whitelist", "file,pipe",
                "-show_entries", "stream=codec_type,width,height",
                "-of", "json",
                str(image_path),
            ],
            capture_output=True,
            text=True,
            timeout=FFPROBE_TIMEOUT_SECONDS,
            check=False,
        )
    except subprocess.TimeoutExpired:
        raise MediaProcessingTimeout from None
    except OSError:
        raise MediaEngineUnavailable from None

    if result.returncode != 0:
        raise InvalidVideoFile

    try:
        streams = json.loads(result.stdout)["streams"]
        video_stream = next(
            s for s in streams if s.get("codec_type") in ("video", None)
        )
        width = int(video_stream["width"])
        height = int(video_stream["height"])
    except (KeyError, StopIteration, TypeError, ValueError, json.JSONDecodeError):
        raise InvalidVideoFile from None

    if width <= 0 or height <= 0:
        raise InvalidVideoFile

    return {
        "duration_seconds": STILL_MAX_SECONDS,
        "width": width,
        "height": height,
        "frame_rate": float(studio.EXPORT_FPS),
        "video_codec": "still",
        "audio_codec": None,
    }


def _video_metadata(video_path: Path, ffprobe_path: Path) -> dict[str, Any]:
    try:
        result = subprocess.run(
            [
                str(ffprobe_path),
                "-v",
                "error",
                "-protocol_whitelist",
                "file,pipe",
                "-show_entries",
                (
                    "format=duration:"
                    "stream=codec_type,codec_name,width,height,"
                    "avg_frame_rate,r_frame_rate"
                ),
                "-of",
                "json",
                str(video_path),
            ],
            capture_output=True,
            text=True,
            timeout=FFPROBE_TIMEOUT_SECONDS,
            check=False,
        )
    except subprocess.TimeoutExpired:
        raise MediaProcessingTimeout from None
    except OSError:
        raise MediaEngineUnavailable from None

    if result.returncode != 0:
        raise InvalidVideoFile

    try:
        probe_result = json.loads(result.stdout)
        streams = probe_result["streams"]
        video_stream = next(
            stream for stream in streams if stream.get("codec_type") == "video"
        )
        duration = float(probe_result["format"]["duration"])
        width = int(video_stream["width"])
        height = int(video_stream["height"])
        video_codec = str(video_stream["codec_name"])
    except (KeyError, StopIteration, TypeError, ValueError, json.JSONDecodeError):
        raise InvalidVideoFile from None

    if (
        not math.isfinite(duration)
        or duration <= 0
        or width <= 0
        or height <= 0
        or not video_codec
    ):
        raise InvalidVideoFile

    frame_rate = None
    for candidate in (
        video_stream.get("avg_frame_rate"),
        video_stream.get("r_frame_rate"),
    ):
        if not candidate or candidate == "0/0":
            continue
        try:
            parsed_rate = float(Fraction(candidate))
        except (ValueError, ZeroDivisionError, TypeError):
            continue
        if math.isfinite(parsed_rate) and parsed_rate > 0:
            frame_rate = round(parsed_rate, 3)
            break

    audio_stream = next(
        (stream for stream in streams if stream.get("codec_type") == "audio"),
        None,
    )
    return {
        "duration_seconds": round(duration, 3),
        "width": width,
        "height": height,
        "frame_rate": frame_rate,
        "video_codec": video_codec,
        "audio_codec": (
            str(audio_stream["codec_name"])
            if audio_stream and audio_stream.get("codec_name")
            else None
        ),
    }


def _create_thumbnail(
    video_path: Path,
    thumbnail_path: Path,
    duration_seconds: float,
    ffmpeg_path: Path,
    *,
    is_still: bool = False,
) -> None:
    cmd = [
        str(ffmpeg_path),
        "-nostdin",
        "-hide_banner",
        "-loglevel",
        "error",
        "-protocol_whitelist",
        "file,pipe",
        "-threads",
        "1",
    ]
    if is_still:
        cmd.extend(["-i", str(video_path)])
    else:
        seek_seconds = min(duration_seconds / 2, 10)
        cmd.extend(["-ss", f"{seek_seconds:.3f}", "-i", str(video_path)])
    cmd.extend([
        "-frames:v", "1",
        "-vf", "scale='min(640,iw)':-2",
        "-q:v", "3",
        "-f", "image2",
        str(thumbnail_path),
    ])
    try:
        result = subprocess.run(
            cmd,
            capture_output=True,
            text=True,
            timeout=FFMPEG_TIMEOUT_SECONDS,
            check=False,
        )
    except subprocess.TimeoutExpired:
        raise MediaProcessingTimeout from None
    except OSError:
        raise MediaEngineUnavailable from None

    if result.returncode != 0 or not thumbnail_path.is_file():
        raise InvalidVideoFile


def _read_media_assets() -> list[MediaAsset]:
    root = _media_root()
    if not root.exists():
        return []

    assets = []
    for asset_directory in root.iterdir():
        if not asset_directory.is_dir() or not re.fullmatch(
            r"[0-9a-f]{32}", asset_directory.name
        ):
            continue
        metadata_path = asset_directory / "metadata.json"
        try:
            assets.append(
                MediaAsset.model_validate_json(metadata_path.read_text("utf-8"))
            )
        except (OSError, ValueError):
            logger.exception(
                "Could not read media metadata for asset %s",
                asset_directory.name,
            )
            raise HTTPException(
                status_code=500,
                detail="The media library contains an unreadable item.",
            ) from None
    return sorted(assets, key=lambda asset: asset.created_at, reverse=True)


def _export_job_path(job_id: str) -> Path:
    if not re.fullmatch(r"[0-9a-f]{32}", job_id):
        raise HTTPException(status_code=404, detail="Export job not found.")
    return _media_root() / "exports" / job_id / "job.json"


def _write_export_job(job_path: Path, job: dict[str, Any]) -> None:
    temporary_path = job_path.with_name("job.json.tmp")
    temporary_path.write_text(json.dumps(job), encoding="utf-8")
    os.replace(temporary_path, job_path)


def _update_export_job(job_path: Path, **updates: Any) -> None:
    job = json.loads(job_path.read_text("utf-8"))
    job.update(updates)
    _write_export_job(job_path, job)


def _read_export_job(job_id: str) -> ExportJob:
    job_path = _export_job_path(job_id)
    try:
        return ExportJob.model_validate_json(job_path.read_text("utf-8"))
    except FileNotFoundError:
        raise HTTPException(status_code=404, detail="Export job not found.") from None
    except ValueError:
        logger.exception("Could not read export job %s", job_id)
        raise HTTPException(
            status_code=500,
            detail="The export status could not be read.",
        ) from None


def _read_export_jobs() -> list[ExportJob]:
    export_root = _media_root() / "exports"
    if not export_root.exists():
        return []

    jobs = []
    for job_directory in export_root.iterdir():
        if not job_directory.is_dir() or not re.fullmatch(
            r"[0-9a-f]{32}", job_directory.name
        ):
            continue
        jobs.append(_read_export_job(job_directory.name))
    return sorted(jobs, key=lambda job: job.created_at, reverse=True)[:20]


def _load_export_source(asset_id: str) -> tuple[MediaAsset, Path]:
    if not re.fullmatch(r"[0-9a-f]{32}", asset_id):
        raise HTTPException(status_code=422, detail="A selected media ID is invalid.")

    root = _media_root().resolve()
    asset_directory = (root / asset_id).resolve()
    if not asset_directory.is_relative_to(root) or not asset_directory.is_dir():
        raise HTTPException(status_code=404, detail="A selected video was not found.")

    try:
        asset = MediaAsset.model_validate_json(
            (asset_directory / "metadata.json").read_text("utf-8")
        )
    except (OSError, ValueError):
        raise HTTPException(status_code=404, detail="A selected video was not found.") from None

    extension = Path(asset.filename).suffix.lower()
    source_path = asset_directory / f"original{extension}"
    if (
        asset.id != asset_id
        or extension not in SUPPORTED_MEDIA_EXTENSIONS
        or not source_path.is_file()
        or not source_path.resolve().is_relative_to(asset_directory)
    ):
        raise HTTPException(status_code=404, detail="A selected video was not found.")
    return asset, source_path


H264_ENCODERS = ("libopenh264", "libx264")  # preferred first (the laptop has libopenh264)


def _verify_export_encoders(ffmpeg_path: Path) -> str:
    """Check FFmpeg can make H.264 + AAC; return the H.264 encoder to use.

    The dev laptop's LGPL build has libopenh264 (always used when present).
    Linux distribution builds (the cloud dev container) have libx264 instead.
    """
    try:
        result = subprocess.run(
            [str(ffmpeg_path), "-hide_banner", "-encoders"],
            capture_output=True,
            text=True,
            timeout=30,
            check=False,
        )
    except (OSError, subprocess.TimeoutExpired):
        raise MediaEngineUnavailable from None

    encoder = next(
        (
            name
            for name in H264_ENCODERS
            if re.search(rf"^\s*V\S*\s+{name}\b", result.stdout, re.MULTILINE)
        ),
        None,
    )
    has_aac = re.search(r"^\s*A\S*\s+aac(?:\s|$)", result.stdout, re.MULTILINE)
    if result.returncode != 0 or encoder is None or not has_aac:
        raise MediaEngineUnavailable
    return encoder


def _ffmpeg_time_seconds(value: str) -> float | None:
    try:
        hours, minutes, seconds = value.split(":")
        result = int(hours) * 3600 + int(minutes) * 60 + float(seconds)
    except (ValueError, TypeError):
        return None
    return result if math.isfinite(result) and result >= 0 else None


def _run_export_process(
    command: list[str],
    working_directory: Path,
    job_id: str,
    on_progress: Any,
) -> None:
    output_lines: queue.Queue[str] = queue.Queue()
    reader_finished = threading.Event()
    error_log_path = working_directory / "ffmpeg-error.log"

    try:
        with error_log_path.open("wb") as error_log:
            process = subprocess.Popen(
                command,
                cwd=working_directory,
                stdout=subprocess.PIPE,
                stderr=error_log,
                text=True,
                encoding="utf-8",
                errors="replace",
                bufsize=1,
            )
            if process.stdout is None:
                raise ExportProcessingError

            def read_progress() -> None:
                try:
                    for line in process.stdout:
                        output_lines.put(line.strip())
                finally:
                    reader_finished.set()

            reader = threading.Thread(target=read_progress, daemon=True)
            reader.start()
            started_at = time.monotonic()
            progress_values: dict[str, str] = {}

            while not reader_finished.is_set() or not output_lines.empty():
                if time.monotonic() - started_at > EXPORT_TIMEOUT_SECONDS:
                    process.kill()
                    process.wait()
                    reader.join(timeout=1)
                    raise MediaProcessingTimeout

                try:
                    line = output_lines.get(timeout=0.2)
                except queue.Empty:
                    continue
                if "=" not in line:
                    continue
                name, value = line.split("=", maxsplit=1)
                progress_values[name] = value
                if name == "progress":
                    seconds = _ffmpeg_time_seconds(
                        progress_values.get("out_time", "")
                    )
                    if seconds is not None:
                        on_progress(seconds)
                    progress_values.clear()

            reader.join()
            process.stdout.close()
            return_code = process.wait(timeout=10)
    except subprocess.TimeoutExpired:
        process.kill()
        process.wait()
        raise MediaProcessingTimeout from None
    except OSError:
        raise MediaEngineUnavailable from None

    if return_code != 0:
        try:
            error_lines = error_log_path.read_text(
                encoding="utf-8",
                errors="replace",
            ).splitlines()[-12:]
        except OSError:
            error_lines = ["FFmpeg did not provide an error log."]
        logger.error("Export job %s failed: %s", job_id, "\n".join(error_lines))
        raise ExportProcessingError


def _ffmpeg_base(ffmpeg_path: Path) -> list[str]:
    return [
        str(ffmpeg_path),
        "-nostdin",
        "-hide_banner",
        "-loglevel",
        "error",
        "-y",
        "-protocol_whitelist",
        "file,pipe",
    ]


PROGRESS_ARGS = ["-progress", "pipe:1", "-stats_period", "0.5", "-nostats"]


def _encode_args(settings: "studio.ExportSettings", encoder: str = "libopenh264") -> list[str]:
    return [
        "-c:v",
        encoder,
        "-b:v",
        studio.video_bitrate(settings),
        "-threads:v",
        "1",
        "-c:a",
        "aac",
        "-b:a",
        "160k",
        "-ar",
        "48000",
        "-ac",
        "2",
        "-movflags",
        "+faststart",
    ]


def _read_export_extras(job_directory: Path) -> dict[str, Any]:
    """Music, titles and settings saved next to the job by create_export."""
    path = job_directory / "request.json"
    if not path.is_file():
        return {}
    return json.loads(path.read_text("utf-8"))


def _run_export_job(
    job_id: str,
    clips: list[dict[str, Any]],
    total_duration: float,
) -> None:
    job_path = _export_job_path(job_id)
    job_directory = job_path.parent
    work_directory = None
    progress_percent = 1

    try:
        ffmpeg_path = _media_engine_path("FFMPEG_PATH")
        ffprobe_path = _media_engine_path("FFPROBE_PATH")
        encoder = _verify_export_encoders(ffmpeg_path)
        extras = _read_export_extras(job_directory)
        settings = studio.ExportSettings.model_validate(extras.get("settings") or {})
        cinematic = studio.CinematicFinish.model_validate(extras.get("cinematic") or {})
        titles = [studio.ExportTitle.model_validate(t) for t in extras.get("titles") or []]
        music = extras.get("music")
        subtitles = [studio.SubtitleCue.model_validate(c) for c in extras.get("subtitles") or []]
        export_clips = [
            studio.ExportClip.model_validate(
                {k: v for k, v in clip.items() if k not in {"source_path", "has_audio", "is_still"}}
            )
            for clip in clips
        ]
        width, height = studio.frame_size(settings)
        output_width, output_height = studio.cinematic_output_size(
            cinematic, width, height
        )
        fades = studio.effective_fades(export_clips)
        crossfades = studio.crossfade_lengths(export_clips)
        expected_duration = total_duration - sum(crossfades)
        final_pass = (
            bool(titles)
            or bool(subtitles)
            or music is not None
            or bool(studio.cinematic_video_filters(cinematic, expected_duration))
            or bool(studio.cinematic_audio_filters(cinematic, expected_duration))
        )
        # Share of the progress bar for the clip pass; the rest is joining
        # and the titles/music pass.
        clip_share = 70 if final_pass or any(crossfades) else 89

        work_directory = Path(
            tempfile.mkdtemp(prefix=".work-", dir=str(_temp_root()))
        )
        _update_export_job(
            job_path,
            status="processing",
            progress_percent=progress_percent,
            stage="Preparing clips",
            width=output_width,
            height=output_height,
        )

        def set_progress(value: int, stage: str | None = None) -> None:
            nonlocal progress_percent
            if value > progress_percent or stage:
                progress_percent = max(progress_percent, min(value, 99))
                updates: dict[str, Any] = {"progress_percent": progress_percent}
                if stage:
                    updates["stage"] = stage
                _update_export_job(job_path, **updates)

        processed_duration = 0.0
        normalized_paths = []
        for index, clip in enumerate(clips):
            export_clip = export_clips[index]
            source_duration = export_clip.source_seconds
            clip_duration = export_clip.length  # in the movie, after speed
            fade_in, fade_out = fades[index]
            normalized_path = work_directory / f"clip_{index:03d}.mp4"
            command = _ffmpeg_base(ffmpeg_path) + [
                "-filter_threads",
                "1",
                "-threads",
                "1",
            ]
            if clip.get("is_still"):
                # Still images: loop the single frame and limit to clip duration.
                command.extend([
                    "-loop", "1",
                    "-t", f"{clip_duration:.6f}",
                    "-i", str(clip["source_path"]),
                    "-f", "lavfi",
                    "-t", f"{clip_duration:.6f}",
                    "-i", "anullsrc=channel_layout=stereo:sample_rate=48000",
                    "-map", "0:v:0",
                    "-map", "1:a:0",
                    "-t", f"{clip_duration:.6f}",
                    "-vf",
                    studio.still_clip_video_filter(
                        settings,
                        clip_duration,
                        fade_in,
                        fade_out,
                        export_clip.still_move,
                    ),
                    "-af",
                    studio.clip_audio_filter(export_clip, clip_duration, fade_in, fade_out),
                    *_encode_args(settings, encoder),
                    *PROGRESS_ARGS,
                    str(normalized_path),
                ])
            else:
                if clip["start_seconds"] > 0:
                    command.extend(["-ss", f"{clip['start_seconds']:.6f}"])
                # Read only the trimmed part (the reverse filters buffer their input).
                command.extend(["-t", f"{source_duration:.6f}", "-i", str(clip["source_path"])])
                if not clip["has_audio"]:
                    command.extend(
                        [
                            "-f",
                            "lavfi",
                            "-t",
                            f"{source_duration:.6f}",
                            "-i",
                            "anullsrc=channel_layout=stereo:sample_rate=48000",
                        ]
                    )
                command.extend(
                    [
                        "-map",
                        "0:v:0",
                        "-map",
                        "0:a:0" if clip["has_audio"] else "1:a:0",
                        "-t",
                        f"{clip_duration:.6f}",
                        "-vf",
                        studio.clip_video_filter(
                            settings,
                            clip_duration,
                            fade_in,
                            fade_out,
                            export_clip.speed,
                            export_clip.reverse,
                        ),
                        "-af",
                        studio.clip_audio_filter(export_clip, clip_duration, fade_in, fade_out),
                        *_encode_args(settings, encoder),
                        *PROGRESS_ARGS,
                        str(normalized_path),
                    ]
                )

            def report_clip_progress(seconds: float) -> None:
                completed = processed_duration + min(seconds, clip_duration)
                set_progress(5 + int((completed / total_duration) * clip_share))

            set_progress(progress_percent, f"Clip {index + 1} of {len(clips)}")
            _run_export_process(
                command,
                work_directory,
                job_id,
                report_clip_progress,
            )
            if not normalized_path.is_file() or normalized_path.stat().st_size == 0:
                raise ExportProcessingError
            normalized_paths.append(normalized_path)
            processed_duration += clip_duration

        combined_path = work_directory / "combined.mp4"
        join_start = 5 + clip_share
        set_progress(join_start, "Joining clips")
        if any(crossfades):
            durations = [c.length for c in export_clips]
            command = _ffmpeg_base(ffmpeg_path)
            for path in normalized_paths:
                command.extend(["-i", path.name])
            command.extend(
                [
                    "-filter_complex",
                    studio.join_filter(durations, crossfades),
                    "-map",
                    "[vout]",
                    "-map",
                    "[aout]",
                    *_encode_args(settings, encoder),
                    *PROGRESS_ARGS,
                    str(combined_path),
                ]
            )
            join_share = 10 if final_pass else 18
        else:
            concat_path = work_directory / "concat.txt"
            concat_path.write_text(
                "".join(f"file '{path.name}'\n" for path in normalized_paths),
                encoding="utf-8",
            )
            command = _ffmpeg_base(ffmpeg_path) + [
                "-f",
                "concat",
                "-safe",
                "1",
                "-i",
                "concat.txt",
                "-c",
                "copy",
                "-movflags",
                "+faststart",
                *PROGRESS_ARGS,
                str(combined_path),
            ]
            join_share = 2
        _run_export_process(
            command,
            work_directory,
            job_id,
            lambda seconds: set_progress(
                join_start + int((seconds / max(expected_duration, 0.1)) * join_share)
            ),
        )

        result_path = combined_path
        if final_pass:
            final_start = join_start + join_share
            set_progress(final_start, "Adding titles, subtitles and music")
            font = studio.find_font_file()
            font_name = None
            if font is not None and titles:
                shutil.copy2(font, work_directory / "font.ttf")
                font_name = "font.ttf"
            subtitle_filter = None
            if subtitles:
                (work_directory / "subs.srt").write_text(
                    studio.to_srt(subtitles), encoding="utf-8"
                )
                fonts = work_directory / "fonts"
                fonts.mkdir(exist_ok=True)
                if font is not None:
                    shutil.copy2(font, fonts / font.name)
                subtitle_filter = studio.subtitles_filter(height)
            for index, title in enumerate(titles):
                (work_directory / f"title_{index}.txt").write_text(title.text, encoding="utf-8")
            command = _ffmpeg_base(ffmpeg_path) + ["-i", combined_path.name]
            music_length = 0.0
            if music is not None:
                music_model = studio.ExportMusic.model_validate(music)
                music_path = Path(extras["music_path"])
                music_length = float(extras.get("music_duration") or 0)
                if music_model.loop:
                    command.extend(["-stream_loop", "-1"])
                command.extend(["-i", str(music_path)])
            else:
                music_model = None
            final_path_tmp = work_directory / "final.mp4"
            command.extend(
                [
                    "-filter_complex",
                    studio.final_pass_filter(
                        titles,
                        music_model,
                        expected_duration,
                        music_length,
                        height,
                        font_name,
                        subtitle_filter,
                        width,
                        cinematic,
                    ),
                    "-map",
                    "[vout]",
                    "-map",
                    "[aout]",
                    "-t",
                    f"{expected_duration:.6f}",
                    *_encode_args(settings, encoder),
                    *PROGRESS_ARGS,
                    str(final_path_tmp),
                ]
            )
            _run_export_process(
                command,
                work_directory,
                job_id,
                lambda seconds: set_progress(
                    final_start + int((seconds / max(expected_duration, 0.1)) * (98 - final_start))
                ),
            )
            result_path = final_path_tmp

        set_progress(98, "Checking the file")
        details = _video_metadata(result_path, ffprobe_path)
        duration_tolerance = max(0.5, len(clips) / 24 + 0.1)
        if (
            details["video_codec"] != "h264"
            or details["audio_codec"] != "aac"
            or details["width"] != output_width
            or details["height"] != output_height
            or abs(details["duration_seconds"] - expected_duration)
            > duration_tolerance
        ):
            raise ExportProcessingError

        final_path = job_directory / "output.mp4"
        _move_into_place(result_path, final_path)
        _update_export_job(
            job_path,
            status="completed",
            progress_percent=100,
            error_message=None,
            stage="Done",
            download_url=f"/exports/{job_id}/download",
            width=details["width"],
            height=details["height"],
            duration_seconds=details["duration_seconds"],
            file_size_bytes=final_path.stat().st_size,
            updated_at=datetime.now(timezone.utc).isoformat(),
        )
    except MediaEngineUnavailable:
        _update_export_job(
            job_path,
            status="failed",
            error_message="FFmpeg/FFprobe is unavailable or the required encoders could not start.",
            updated_at=datetime.now(timezone.utc).isoformat(),
        )
    except MediaProcessingTimeout:
        _update_export_job(
            job_path,
            status="failed",
            error_message="The export exceeded its time limit. Try fewer or shorter clips.",
            updated_at=datetime.now(timezone.utc).isoformat(),
        )
    except (InvalidVideoFile, ExportProcessingError):
        _update_export_job(
            job_path,
            status="failed",
            error_message="FFmpeg could not process the selected clips into a valid H.264/AAC MP4.",
            updated_at=datetime.now(timezone.utc).isoformat(),
        )
    except OSError:
        logger.exception("Could not finish export job %s", job_id)
        _update_export_job(
            job_path,
            status="failed",
            error_message="Could not write the export. Check available disk space and try again.",
            updated_at=datetime.now(timezone.utc).isoformat(),
        )
    finally:
        if work_directory is not None:
            try:
                shutil.rmtree(work_directory)
            except OSError:
                logger.exception("Could not clean temporary files for job %s", job_id)
        EXPORT_LOCK.release()


def _http_status_code(error: Exception) -> int | None:
    for value in (
        getattr(error, "code", None),
        getattr(error, "status_code", None),
        getattr(getattr(error, "response", None), "status_code", None),
    ):
        try:
            status_code = int(value)
        except (TypeError, ValueError):
            continue
        if 100 <= status_code <= 599:
            return status_code
    return None


def _is_retryable(error: Exception) -> bool:
    status_code = _http_status_code(error)
    return status_code == 429 or (
        status_code is not None and 500 <= status_code < 600
    )


def _is_unsupported_model(error: Exception) -> bool:
    status_code = _http_status_code(error)
    if status_code == 404:
        return True
    if status_code != 400:
        return False

    message = " ".join(
        str(value or "")
        for value in (
            getattr(error, "message", None),
            getattr(error, "status", None),
            getattr(error, "details", None),
        )
    ).lower()
    return "model" in message and any(
        phrase in message
        for phrase in ("not found", "not supported", "unsupported")
    )


def generate_story_text(prompt: str) -> str:
    if client is None:
        raise GeminiNotConfigured
    primary_model = os.getenv("GEMINI_MODEL", DEFAULT_GEMINI_MODEL).strip()
    fallback_model = os.getenv("GEMINI_FALLBACK_MODEL", "").strip()
    models = [primary_model or DEFAULT_GEMINI_MODEL]
    if fallback_model and fallback_model != models[0]:
        models.append(fallback_model)

    attempts_made = 0
    for model_index, model in enumerate(models):
        attempts_remaining = MAX_TOTAL_ATTEMPTS - attempts_made
        if attempts_remaining <= 0:
            break

        # When a fallback is configured, reserve one of the three total calls
        # so it can be tried even if the primary remains unavailable.
        reserve_for_fallback = (
            1 if model_index == 0 and len(models) > 1 else 0
        )
        model_attempt_limit = min(
            attempts_remaining - reserve_for_fallback,
            MAX_TOTAL_ATTEMPTS,
        )
        if model_attempt_limit < 1:
            break

        for attempt_index in range(model_attempt_limit):
            attempts_made += 1
            try:
                response = client.models.generate_content(
                    model=model,
                    contents=prompt,
                )
                return response.text or "No story was returned."
            except Exception as error:
                has_fallback = model_index + 1 < len(models)

                if _is_retryable(error):
                    if attempt_index + 1 < model_attempt_limit:
                        time.sleep(BACKOFF_BASE_SECONDS * (2**attempt_index))
                        continue
                    break

                if has_fallback and _is_unsupported_model(error):
                    break

                raise StoryGenerationUnavailable from None

    # SDK details can contain sensitive request or account information and are
    # not useful to the client.
    raise StoryGenerationUnavailable from None


@app.get("/")
def home():
    return {"message": "AI Movie Studio backend is running!"}


@app.post("/generate-story")
def generate_story(request: StoryRequest):
    if not request.idea.strip():
        raise HTTPException(status_code=400, detail="Please enter a story idea.")

    prompt = f"""
    You are a professional Hollywood screenwriter and film director.

    Create a detailed movie story based on these details:

    Title: {request.title}
    Genre: {request.genre}
    Target duration: {request.duration}
    Story idea: {request.idea}

    Include:
    1. Movie logline
    2. Complete story summary
    3. Main characters and descriptions
    4. Three-act story structure
    5. Scene-by-scene breakdown
    6. Dialogue for important scenes
    7. A powerful ending

    Make the story cinematic, original and emotionally engaging.
    """

    provider = request.provider or brain.default_provider()
    if provider == "ollama":
        try:
            return {"story": brain.ollama_generate_text(prompt)}
        except brain.BrainAIError as error:
            raise HTTPException(
                status_code=error.http_status,
                detail=error.message,
            ) from None

    try:
        return {"story": generate_story_text(prompt)}
    except GeminiNotConfigured:
        raise HTTPException(
            status_code=503,
            detail=GEMINI_NOT_CONFIGURED_MESSAGE,
        ) from None
    except StoryGenerationUnavailable:
        raise HTTPException(
            status_code=503,
            detail=UNAVAILABLE_MESSAGE,
        ) from None


def _brain_gemini_call():
    model = os.getenv("GEMINI_MODEL", DEFAULT_GEMINI_MODEL).strip() or DEFAULT_GEMINI_MODEL
    return brain.gemini_json_caller(client, model)


@app.get("/brain/status")
def brain_status():
    """Tell the app which AI is the default and whether Ollama is ready."""
    return {
        "default_provider": brain.default_provider(),
        "ollama": brain.ollama_status(),
        "gemini": {"configured": client is not None},
    }


def _find_blender_executable() -> Path | None:
    configured = os.getenv("BLENDER_PATH", "").strip()
    if configured:
        configured_path = Path(configured).expanduser()
        if configured_path.is_file():
            return configured_path.resolve()

    discovered = shutil.which("blender")
    if discovered:
        discovered_path = Path(discovered)
        if discovered_path.is_file():
            return discovered_path.resolve()

    candidates = [
        Path("D:/Tools/Blender/blender.exe"),
        Path("D:/Blender/blender.exe"),
    ]
    program_files = os.getenv("ProgramFiles")
    if program_files:
        candidates.extend(
            sorted(Path(program_files).glob("Blender Foundation/Blender*/blender.exe"))
        )
    program_files_x86 = os.getenv("ProgramFiles(x86)")
    if program_files_x86:
        candidates.extend(
            sorted(
                Path(program_files_x86).glob(
                    "Blender Foundation/Blender*/blender.exe"
                )
            )
        )
    for candidate in candidates:
        if candidate.is_file():
            return candidate.resolve()
    return None


@app.get("/tools/blender/status")
def blender_status():
    blender = _find_blender_executable()
    if blender is None:
        return {
            "available": False,
            "configured": False,
            "path": None,
            "version": None,
            "message": "Blender was not found. Set BLENDER_PATH to an installed blender.exe.",
        }
    try:
        result = subprocess.run(
            [str(blender), "--version"],
            capture_output=True,
            text=True,
            timeout=10,
            check=False,
        )
        version_output = (result.stdout or result.stderr).strip()
        version = version_output.splitlines()[0] if version_output else None
        if result.returncode != 0:
            version = None
        return {
            "available": result.returncode == 0,
            "configured": bool(os.getenv("BLENDER_PATH", "").strip()),
            "path": str(blender),
            "version": version,
            "message": "Blender detected." if result.returncode == 0 else "Blender could not start.",
        }
    except (subprocess.TimeoutExpired, OSError):
        return {
            "available": False,
            "configured": bool(os.getenv("BLENDER_PATH", "").strip()),
            "path": str(blender),
            "version": None,
            "message": "Blender was found but did not respond.",
        }


@app.post("/tools/blender/open")
def open_blender(request: BlenderOpenRequest):
    blender = _find_blender_executable()
    if blender is None:
        raise HTTPException(status_code=503, detail="Blender is not installed or BLENDER_PATH is not configured.")
    project = Path(request.path).expanduser()
    if not project.is_absolute():
        raise HTTPException(status_code=422, detail="Choose an absolute path to a .blend project.")
    if not _is_allowed_path(project):
        raise HTTPException(status_code=400, detail="Path is outside the allowed directories (media, projects, temp).")
    if project.suffix.lower() != ".blend" or not project.is_file():
        raise HTTPException(status_code=404, detail="The selected Blender project was not found.")
    try:
        subprocess.Popen([str(blender), str(project.resolve())])
    except OSError as error:
        raise HTTPException(status_code=503, detail=f"Blender could not start: {error}") from None
    return {"launched": True, "path": str(project.resolve())}


@app.post("/tools/blender/launch")
def launch_blender():
    blender = _find_blender_executable()
    if blender is None:
        raise HTTPException(status_code=503, detail="Blender is not installed or BLENDER_PATH is not configured.")
    try:
        subprocess.Popen([str(blender)])
    except OSError as error:
        raise HTTPException(status_code=503, detail=f"Blender could not start: {error}") from None
    return {"launched": True, "path": str(blender)}


BLENDER_RENDER_JOBS: dict[str, dict[str, Any]] = {}
BLENDER_RENDER_LOCK = threading.Lock()


def _run_blender_render(job_id: str, blender: Path, project: Path,
                        output_directory: Path, start_frame: int,
                        end_frame: int) -> None:
    output_directory.mkdir(parents=True, exist_ok=True)
    output_pattern = str(output_directory / "frame_####")
    command = [
        str(blender),
        "-b",
        str(project),
        "-o",
        output_pattern,
        "-F",
        "PNG",
        "-s",
        str(start_frame),
        "-e",
        str(end_frame),
        "-a",
    ]
    try:
        process = subprocess.Popen(
            command,
            stdout=subprocess.PIPE,
            stderr=subprocess.STDOUT,
            text=True,
        )
        with BLENDER_RENDER_LOCK:
            BLENDER_RENDER_JOBS[job_id]["process_running"] = True
        process.wait()
        rendered = sorted(output_directory.glob("*.png"))
        with BLENDER_RENDER_LOCK:
            BLENDER_RENDER_JOBS[job_id].update({
                "status": "completed" if process.returncode == 0 else "failed",
                "process_running": False,
                "return_code": process.returncode,
                "rendered_files": [str(path) for path in rendered],
                "error": None if process.returncode == 0 else "Blender render process failed.",
            })
    except OSError as error:
        with BLENDER_RENDER_LOCK:
            BLENDER_RENDER_JOBS[job_id].update({
                "status": "failed",
                "process_running": False,
                "error": f"Blender could not start: {error}",
            })


@app.post("/tools/blender/render", status_code=202)
def start_blender_render(request: BlenderRenderRequest):
    blender = _find_blender_executable()
    if blender is None:
        raise HTTPException(
            status_code=503,
            detail="Blender is not installed or BLENDER_PATH is not configured.",
        )
    project = Path(request.project_path).expanduser()
    output_directory = Path(request.output_directory).expanduser()
    if not project.is_absolute():
        raise HTTPException(status_code=422, detail="Project path must be absolute.")
    if not output_directory.is_absolute():
        raise HTTPException(status_code=422, detail="Output directory must be absolute.")
    if not _is_allowed_path(project):
        raise HTTPException(status_code=400, detail="project_path is outside the allowed directories (media, projects, temp).")
    if not _is_allowed_path(output_directory):
        raise HTTPException(status_code=400, detail="output_directory is outside the allowed directories (media, projects, temp).")
    if project.suffix.lower() != ".blend" or not project.is_file():
        raise HTTPException(status_code=404, detail="The selected Blender project was not found.")
    if request.end_frame < request.start_frame:
        raise HTTPException(status_code=422, detail="End frame must be at least the start frame.")
    job_id = uuid.uuid4().hex
    with BLENDER_RENDER_LOCK:
        BLENDER_RENDER_JOBS[job_id] = {
            "job_id": job_id,
            "status": "queued",
            "process_running": False,
            "project_path": str(project.resolve()),
            "output_directory": str(output_directory.resolve()),
            "rendered_files": [],
            "error": None,
            "return_code": None,
        }
    thread = threading.Thread(
        target=_run_blender_render,
        args=(
            job_id,
            blender,
            project.resolve(),
            output_directory.resolve(),
            request.start_frame,
            request.end_frame,
        ),
        daemon=True,
        name=f"blender-render-{job_id}",
    )
    thread.start()
    return BLENDER_RENDER_JOBS[job_id]


@app.get("/tools/blender/render/{job_id}")
def get_blender_render_status(job_id: str):
    if not re.fullmatch(r"[0-9a-f]{32}", job_id):
        raise HTTPException(status_code=404, detail="Blender render job not found.")
    with BLENDER_RENDER_LOCK:
        job = BLENDER_RENDER_JOBS.get(job_id)
        if job is None:
            raise HTTPException(status_code=404, detail="Blender render job not found.")
        return dict(job)


@app.post("/brain/interpret")
def brain_interpret(request: brain.InterpretRequest):
    """Turn a sentence into checked actions. Nothing is executed here."""
    try:
        return brain.interpret(request, gemini_call=_brain_gemini_call())
    except brain.BrainAIError as error:
        raise HTTPException(status_code=error.http_status, detail=error.as_detail()) from None


@app.post("/brain/shotlist")
def brain_shotlist(request: brain.ShotlistRequest):
    """Break a story into a numbered shot list (input for Cloud Render)."""
    try:
        return brain.shotlist(request, gemini_call=_brain_gemini_call())
    except brain.BrainAIError as error:
        raise HTTPException(status_code=error.http_status, detail=error.as_detail()) from None


def _store_media_asset(
    temporary_directory: Path,
    video_path: Path,
    display_filename: str,
    file_size: int,
    ffprobe_path: Path,
    ffmpeg_path: Path,
) -> MediaAsset:
    """Inspect a video or still image in its temp folder, make a thumbnail and
    move the folder into the media library. Raises InvalidVideoFile /
    MediaEngineUnavailable / MediaProcessingTimeout / OSError."""
    extension = video_path.suffix.lower()
    is_still = extension in SUPPORTED_IMAGE_EXTENSIONS
    details = (
        _image_metadata(video_path, ffprobe_path)
        if is_still
        else _video_metadata(video_path, ffprobe_path)
    )
    thumbnail_path = temporary_directory / "thumbnail.jpg"
    _create_thumbnail(
        video_path,
        thumbnail_path,
        details["duration_seconds"],
        ffmpeg_path,
        is_still=is_still,
    )

    asset_id = uuid.uuid4().hex
    asset = MediaAsset(
        id=asset_id,
        filename=display_filename,
        file_size_bytes=file_size,
        thumbnail_url=f"/media/{asset_id}/thumbnail",
        created_at=datetime.now(timezone.utc),
        **details,
    )
    (temporary_directory / "metadata.json").write_text(
        asset.model_dump_json(),
        encoding="utf-8",
    )
    root = _media_root()
    root.mkdir(parents=True, exist_ok=True)
    _move_into_place(temporary_directory, root / asset_id)
    return asset


@app.post("/media", response_model=MediaAsset, status_code=201)
async def upload_media(file: UploadFile = File(...)):
    display_filename = _safe_display_filename(file.filename or "")
    extension = Path(display_filename).suffix.lower()
    if not display_filename or extension not in SUPPORTED_MEDIA_EXTENSIONS:
        raise HTTPException(
            status_code=415,
            detail="Choose a supported video (MP4, MOV, MKV, WebM, AVI, WMV) or image (PNG, JPG, GIF, BMP, WebP) file.",
        )

    try:
        ffprobe_path = _media_engine_path("FFPROBE_PATH")
        ffmpeg_path = _media_engine_path("FFMPEG_PATH")
    except MediaEngineUnavailable:
        raise HTTPException(
            status_code=503,
            detail="Media tools are unavailable. Configure FFPROBE_PATH and FFMPEG_PATH.",
        ) from None

    temporary_directory = None
    try:
        root = _media_root()
        root.mkdir(parents=True, exist_ok=True)
        temporary_directory = Path(
            tempfile.mkdtemp(prefix=".upload-", dir=str(_temp_root()))
        )
        video_path = temporary_directory / f"original{extension}"
        file_size = 0
        if file.size is not None and file.size > MAX_MEDIA_FILE_BYTES:
            raise UploadTooLarge

        with video_path.open("xb") as destination:
            while chunk := await file.read(1024 * 1024):
                file_size += len(chunk)
                if file_size > MAX_MEDIA_FILE_BYTES:
                    raise UploadTooLarge
                destination.write(chunk)

        if file_size == 0:
            raise InvalidVideoFile

        asset = _store_media_asset(
            temporary_directory,
            video_path,
            display_filename,
            file_size,
            ffprobe_path,
            ffmpeg_path,
        )
        temporary_directory = None
        return asset
    except UploadTooLarge:
        raise HTTPException(
            status_code=413,
            detail="The video exceeds the 250 MB upload limit.",
        ) from None
    except MediaEngineUnavailable:
        raise HTTPException(
            status_code=503,
            detail="Media tools could not start. Check their configuration and required DLLs.",
        ) from None
    except MediaProcessingTimeout:
        raise HTTPException(
            status_code=504,
            detail="Video inspection took too long. Try a smaller or simpler file.",
        ) from None
    except InvalidVideoFile:
        raise HTTPException(
            status_code=422,
            detail="The selected file is not a readable video or its preview could not be created.",
        ) from None
    except OSError:
        logger.exception("Could not store an uploaded media asset")
        raise HTTPException(
            status_code=500,
            detail="Could not store the video. Check available disk space and try again.",
        ) from None
    finally:
        await file.close()
        if temporary_directory is not None:
            shutil.rmtree(temporary_directory, ignore_errors=True)


# --------------------------------------------------------------------------
# Cloud Render (free Kaggle T4): package the shot list, import rendered shots
# --------------------------------------------------------------------------

RENDER_PACKAGE_MAX_AGE_SECONDS = 24 * 60 * 60


def _render_package_dir() -> Path:
    folder = _temp_root() / "render-packages"
    folder.mkdir(parents=True, exist_ok=True)
    return folder


def _remove_old_render_packages() -> None:
    now = time.time()
    for package in _render_package_dir().glob("*.zip"):
        try:
            if now - package.stat().st_mtime > RENDER_PACKAGE_MAX_AGE_SECONDS:
                package.unlink()
        except OSError:
            logger.warning("Could not remove old render package %s", package.name)


@app.post("/render/kaggle/packages", status_code=201)
def create_render_package(request: cloud_render.RenderPackageRequest):
    """Build the Kaggle render package for a shot list."""
    try:
        package_id, data = cloud_render.build_package(request)
    except ValueError as error:
        raise HTTPException(status_code=400, detail=str(error)) from None
    try:
        _remove_old_render_packages()
        (_render_package_dir() / f"{package_id}.zip").write_bytes(data)
    except OSError:
        logger.exception("Could not save a render package")
        raise HTTPException(
            status_code=500,
            detail="Could not save the render package. Check free disk space.",
        ) from None
    return {
        "package_id": package_id,
        "download_url": f"/render/kaggle/packages/{package_id}/download",
        "shot_count": len(request.shots),
        "title": request.title,
    }


@app.get("/render/kaggle/packages/{package_id}/download")
def download_render_package(package_id: str):
    if not re.fullmatch(r"[0-9a-f]{32}", package_id):
        raise HTTPException(status_code=404, detail="Render package not found.")
    path = _render_package_dir() / f"{package_id}.zip"
    if not path.is_file():
        raise HTTPException(
            status_code=404,
            detail="Render package not found. Packages are kept for 24 hours; make a new one.",
        )
    return FileResponse(
        path,
        media_type="application/zip",
        filename=f"movie_studio_render_{package_id[:8]}.zip",
    )


@app.post("/render/kaggle/import")
async def import_render(file: UploadFile = File(...)):
    """Import movie_studio_render_output.zip from Kaggle into the media library."""
    try:
        ffprobe_path = _media_engine_path("FFPROBE_PATH")
        ffmpeg_path = _media_engine_path("FFMPEG_PATH")
    except MediaEngineUnavailable:
        raise HTTPException(
            status_code=503,
            detail="Media tools are unavailable. Configure FFPROBE_PATH and FFMPEG_PATH.",
        ) from None

    work = Path(tempfile.mkdtemp(prefix=".render-", dir=str(_temp_root())))
    try:
        zip_path = work / "render.zip"
        received = 0
        with zip_path.open("xb") as destination:
            while chunk := await file.read(1024 * 1024):
                received += len(chunk)
                if received > MAX_RENDER_IMPORT_BYTES:
                    raise HTTPException(
                        status_code=413,
                        detail="The render zip is larger than 1.5 GB.",
                    )
                destination.write(chunk)
        try:
            manifest, shots = cloud_render.read_render_zip(zip_path, work / "shots")
        except cloud_render.RenderImportError as error:
            raise HTTPException(status_code=422, detail=str(error)) from None
        zip_path.unlink(missing_ok=True)

        slug = cloud_render.slugify(str(manifest.get("title") or "movie"))
        imported: list[MediaAsset] = []
        skipped: list[dict[str, Any]] = []
        warnings: list[str] = []
        for entry, video_file in shots:
            number = int(SHOT_NUMBER.match(Path(video_file).name).group(1))
            if entry.get("warning"):
                warnings.append(f"Shot {number}: {entry['warning']}")
            shot_dir = Path(tempfile.mkdtemp(prefix=".render-", dir=str(_temp_root())))
            try:
                video_path = shot_dir / "original.mp4"
                os.replace(video_file, video_path)
                imported.append(
                    _store_media_asset(
                        shot_dir,
                        video_path,
                        f"{slug}_shot_{number:03d}.mp4",
                        video_path.stat().st_size,
                        ffprobe_path,
                        ffmpeg_path,
                    )
                )
                shot_dir = None
            except InvalidVideoFile:
                skipped.append({"number": number, "reason": "not a readable video"})
            except MediaProcessingTimeout:
                skipped.append({"number": number, "reason": "inspection timed out"})
            except MediaEngineUnavailable:
                raise HTTPException(
                    status_code=503,
                    detail="Media tools could not start. Check their configuration.",
                ) from None
            finally:
                if shot_dir is not None:
                    shutil.rmtree(shot_dir, ignore_errors=True)
        if not imported:
            raise HTTPException(
                status_code=422,
                detail="None of the rendered shots could be imported.",
            )
        return {
            "title": manifest.get("title"),
            "dry_run": bool(manifest.get("dry_run")),
            "imported": [asset.model_dump(mode="json") for asset in imported],
            "skipped": skipped,
            "warnings": warnings,
        }
    except OSError:
        logger.exception("Could not import a render")
        raise HTTPException(
            status_code=500,
            detail="Could not import the render. Check free disk space.",
        ) from None
    finally:
        await file.close()
        shutil.rmtree(work, ignore_errors=True)


SHOT_NUMBER = re.compile(r"shot_(\d{3})\.mp4$")


# ---------------------------------------------------------------------------
# Kaggle automation: auth check, push kernel, poll status, fetch + import
# ---------------------------------------------------------------------------


class KaggleStartRequest(BaseModel):
    """Same as RenderPackageRequest – shot list + settings – plus optional title."""

    title: str = Field(default="Untitled Movie", max_length=200)
    shots: list[cloud_render.RenderShot] = Field(min_length=1, max_length=cloud_render.MAX_RENDER_SHOTS)
    settings: cloud_render.RenderSettings = Field(default_factory=cloud_render.RenderSettings)
    character_sheets: dict[str, str] = Field(default_factory=dict)


class KaggleFetchRequest(BaseModel):
    kernel_ref: str = Field(min_length=3, max_length=100)
    pushed_at: str | None = Field(default=None, description="UTC ISO-8601 timestamp of the last push; used to block stale output.")


@app.get("/render/kaggle/auth")
def kaggle_auth():
    """Check which Kaggle auth method is available, without making any API call."""
    return kaggle_auto.check_auth()


@app.post("/render/kaggle/start", status_code=201)
def kaggle_start(request: KaggleStartRequest):
    """Build the render package and push it to Kaggle as a new kernel version.

    Returns {"kernel_ref": "...", "package_id": "...", "shot_count": N}.
    """
    pkg_request = cloud_render.RenderPackageRequest(
        title=request.title,
        shots=request.shots,
        settings=request.settings,
        character_sheets=request.character_sheets,
    )
    try:
        package_id, data = cloud_render.build_package(pkg_request)
    except ValueError as exc:
        raise HTTPException(status_code=400, detail=str(exc)) from None

    try:
        kernel_ref, pushed_at = kaggle_auto.push_kernel(data, request.title, len(request.shots))
    except ValueError as exc:
        raise HTTPException(status_code=422, detail=str(exc)) from None
    except Exception as exc:
        logger.exception("Unexpected error pushing to Kaggle")
        raise HTTPException(status_code=502, detail=f"Kaggle error: {exc}") from None

    return {
        "kernel_ref": kernel_ref,
        "pushed_at": pushed_at,
        "package_id": package_id,
        "shot_count": len(request.shots),
    }


@app.get("/render/kaggle/status")
def kaggle_status(kernel_ref: str):
    """Return the current Kaggle kernel status.

    Returns {"status": "queued|running|complete|error", "message": "...",
             "shots_done": N|null, "shots_total": N|null}.
    """
    if not re.fullmatch(r"[A-Za-z0-9_-]+/[A-Za-z0-9_-]+", kernel_ref):
        raise HTTPException(status_code=400, detail="kernel_ref must be username/slug.")
    return kaggle_auto.get_status(kernel_ref)


@app.post("/render/kaggle/fetch")
async def kaggle_fetch(request: KaggleFetchRequest):
    """Download the kernel output zip and import the rendered shots.

    Reuses the same validation and import logic as POST /render/kaggle/import.
    Returns {"imported": [...], "skipped": [...], "warnings": [...]}.
    """
    try:
        ffprobe_path = _media_engine_path("FFPROBE_PATH")
        ffmpeg_path = _media_engine_path("FFMPEG_PATH")
    except MediaEngineUnavailable:
        raise HTTPException(
            status_code=503,
            detail="Media tools are unavailable. Configure FFPROBE_PATH and FFMPEG_PATH.",
        ) from None

    work = Path(tempfile.mkdtemp(prefix=".render-", dir=str(_temp_root())))
    try:
        try:
            zip_path = kaggle_auto.fetch_output(request.kernel_ref, work, request.pushed_at)
        except kaggle_auto.StaleOutputError as exc:
            raise HTTPException(status_code=409, detail=str(exc)) from None
        except ValueError as exc:
            raise HTTPException(status_code=422, detail=str(exc)) from None
        except Exception as exc:
            logger.exception("Error fetching Kaggle output")
            raise HTTPException(status_code=502, detail=f"Kaggle download error: {exc}") from None

        try:
            manifest, shots = cloud_render.read_render_zip(zip_path, work / "shots")
        except cloud_render.RenderImportError as exc:
            raise HTTPException(status_code=422, detail=str(exc)) from None
        zip_path.unlink(missing_ok=True)

        slug = cloud_render.slugify(str(manifest.get("title") or "movie"))
        imported: list[MediaAsset] = []
        skipped: list[dict[str, Any]] = []
        warnings: list[str] = []
        for entry, video_file in shots:
            number = int(SHOT_NUMBER.match(Path(video_file).name).group(1))
            if entry.get("warning"):
                warnings.append(f"Shot {number}: {entry['warning']}")
            shot_dir = Path(tempfile.mkdtemp(prefix=".render-", dir=str(_temp_root())))
            try:
                video_path = shot_dir / "original.mp4"
                os.replace(video_file, video_path)
                imported.append(
                    _store_media_asset(
                        shot_dir,
                        video_path,
                        f"{slug}_shot_{number:03d}.mp4",
                        video_path.stat().st_size,
                        ffprobe_path,
                        ffmpeg_path,
                    )
                )
                shot_dir = None
            except InvalidVideoFile:
                skipped.append({"number": number, "reason": "not a readable video"})
            except MediaProcessingTimeout:
                skipped.append({"number": number, "reason": "inspection timed out"})
            except MediaEngineUnavailable:
                raise HTTPException(
                    status_code=503,
                    detail="Media tools could not start. Check their configuration.",
                ) from None
            finally:
                if shot_dir is not None:
                    shutil.rmtree(shot_dir, ignore_errors=True)
        if not imported:
            raise HTTPException(
                status_code=422,
                detail="None of the rendered shots could be imported.",
            )
        return {
            "title": manifest.get("title"),
            "dry_run": bool(manifest.get("dry_run")),
            "imported": [asset.model_dump(mode="json") for asset in imported],
            "skipped": skipped,
            "warnings": warnings,
        }
    except HTTPException:
        raise
    except OSError:
        logger.exception("Could not fetch or import Kaggle render")
        raise HTTPException(
            status_code=500,
            detail="Could not import the render. Check free disk space.",
        ) from None
    finally:
        shutil.rmtree(work, ignore_errors=True)


class KaggleLocalImportRequest(BaseModel):
    pushed_at: str = Field(description="UTC ISO-8601 timestamp of the last push.")
    package_id: str | None = Field(default=None)
    extra_path: str | None = Field(default=None, description="Extra folder to search besides Downloads.")


def _run_render_import(zip_path: Path, work: Path, ffprobe_path: Path, ffmpeg_path: Path) -> dict[str, Any]:
    """Extract *zip_path* into *work* and store each shot as a media asset.

    Returns the same dict shape as /render/kaggle/fetch and /render/kaggle/import-local.
    """
    try:
        manifest, shots = cloud_render.read_render_zip(zip_path, work / "shots")
    except cloud_render.RenderImportError as exc:
        raise HTTPException(status_code=422, detail=str(exc)) from None
    zip_path.unlink(missing_ok=True)

    slug = cloud_render.slugify(str(manifest.get("title") or "movie"))
    imported: list[MediaAsset] = []
    skipped: list[dict[str, Any]] = []
    warnings: list[str] = []
    for entry, video_file in shots:
        number = int(SHOT_NUMBER.match(Path(video_file).name).group(1))
        if entry.get("warning"):
            warnings.append(f"Shot {number}: {entry['warning']}")
        shot_dir = Path(tempfile.mkdtemp(prefix=".render-", dir=str(_temp_root())))
        try:
            video_path = shot_dir / "original.mp4"
            os.replace(video_file, video_path)
            imported.append(
                _store_media_asset(
                    shot_dir,
                    video_path,
                    f"{slug}_shot_{number:03d}.mp4",
                    video_path.stat().st_size,
                    ffprobe_path,
                    ffmpeg_path,
                )
            )
            shot_dir = None
        except InvalidVideoFile:
            skipped.append({"number": number, "reason": "not a readable video"})
        except MediaProcessingTimeout:
            skipped.append({"number": number, "reason": "inspection timed out"})
        except MediaEngineUnavailable:
            raise HTTPException(
                status_code=503,
                detail="Media tools could not start. Check their configuration.",
            ) from None
        finally:
            if shot_dir is not None:
                shutil.rmtree(shot_dir, ignore_errors=True)
    if not imported:
        raise HTTPException(
            status_code=422,
            detail="None of the rendered shots could be imported.",
        )
    log_file = zip_path.parent / "render_log.txt"
    run_log_lines: list[str] = []
    if log_file.exists():
        try:
            raw = log_file.read_text(encoding="utf-8", errors="replace").splitlines()
            run_log_lines = raw[-30:]
        except OSError:
            pass
    return {
        "title": manifest.get("title"),
        "dry_run": bool(manifest.get("dry_run")),
        "imported": [asset.model_dump(mode="json") for asset in imported],
        "skipped": skipped,
        "warnings": warnings,
        "run_log_lines": run_log_lines,
    }


@app.post("/render/kaggle/import-local")
async def kaggle_import_local(request: KaggleLocalImportRequest):
    """Import a render output zip that the user downloaded manually from Kaggle.

    Searches ~/Downloads (and optionally extra_path) for
    movie_studio_render_output.zip. The file must be newer than pushed_at.
    If package_id is provided, the zip's manifest must match it.
    Returns the same shape as /render/kaggle/fetch.
    """
    try:
        ffprobe_path = _media_engine_path("FFPROBE_PATH")
        ffmpeg_path = _media_engine_path("FFMPEG_PATH")
    except MediaEngineUnavailable:
        raise HTTPException(
            status_code=503,
            detail="Media tools are unavailable. Configure FFPROBE_PATH and FFMPEG_PATH.",
        ) from None

    extra_dirs = [Path(request.extra_path)] if request.extra_path else None
    try:
        zip_src = kaggle_auto.find_local_output(
            request.pushed_at, request.package_id, extra_dirs
        )
    except FileNotFoundError as exc:
        raise HTTPException(status_code=404, detail=str(exc)) from None
    except kaggle_auto.StaleOutputError as exc:
        raise HTTPException(status_code=409, detail=str(exc)) from None
    except ValueError as exc:
        raise HTTPException(status_code=409, detail=str(exc)) from None

    work = Path(tempfile.mkdtemp(prefix=".render-local-", dir=str(_temp_root())))
    try:
        zip_copy = work / zip_src.name
        shutil.copy2(zip_src, zip_copy)
        return _run_render_import(zip_copy, work, ffprobe_path, ffmpeg_path)
    except HTTPException:
        raise
    except OSError:
        logger.exception("Could not import local render")
        raise HTTPException(
            status_code=500,
            detail="Could not import the render. Check free disk space.",
        ) from None
    finally:
        shutil.rmtree(work, ignore_errors=True)


@app.get("/render/kaggle/log")
async def kaggle_get_log(kernel_ref: str):
    """Return last 30 lines of render_log.txt from kernel output. Best-effort."""
    lines = kaggle_auto.fetch_log(kernel_ref)
    return {"lines": lines}


@app.get("/media", response_model=list[MediaAsset])
def list_media():
    return _read_media_assets()


@app.get("/media/{asset_id}/thumbnail")
def get_media_thumbnail(asset_id: str):
    if not re.fullmatch(r"[0-9a-f]{32}", asset_id):
        raise HTTPException(status_code=404, detail="Media item not found.")

    thumbnail_path = _media_root() / asset_id / "thumbnail.jpg"
    if not thumbnail_path.is_file():
        raise HTTPException(status_code=404, detail="Media item not found.")
    return FileResponse(thumbnail_path, media_type="image/jpeg")


# ---------------------------------------------------------------------------
# Preview proxies: small copies the editor's live preview plays
# ---------------------------------------------------------------------------

PROXY_LOCK = threading.Lock()  # one proxy at a time (8 GB laptop)


def _proxy_path(asset_id: str, reverse: bool) -> Path:
    return _media_root() / asset_id / ("proxy_reverse.mp4" if reverse else "proxy.mp4")


def _proxy_url(asset_id: str, reverse: bool) -> str:
    return f"/media/{asset_id}/proxy.mp4" + ("?reverse=true" if reverse else "")


@app.post("/media/{asset_id}/proxy")
def make_media_proxy(asset_id: str, reverse: bool = False):
    """Make (once) a low-res copy of a video for the live preview. Later calls
    return the saved copy at once. reverse=true makes a backwards copy, used
    to preview reversed clips."""
    asset, source_path = _load_export_source(asset_id)
    path = _proxy_path(asset_id, reverse)
    if path.is_file() and path.stat().st_size > 0:
        return {"url": _proxy_url(asset_id, reverse), "cached": True, "seconds_taken": 0}
    if reverse and asset.duration_seconds > studio.MAX_REVERSE_PROXY_SECONDS:
        raise HTTPException(
            status_code=422,
            detail=(
                f"A reversed preview works for videos up to {studio.MAX_REVERSE_PROXY_SECONDS:g} "
                "seconds. The export still reverses the clip."
            ),
        )
    try:
        ffmpeg_path = _media_engine_path("FFMPEG_PATH")
        encoder = _verify_export_encoders(ffmpeg_path)
    except MediaEngineUnavailable:
        raise HTTPException(status_code=503, detail="FFmpeg is unavailable. Configure FFMPEG_PATH.") from None
    if not PROXY_LOCK.acquire(timeout=120):
        raise HTTPException(status_code=409, detail="Another preview is being prepared. Try again shortly.")
    work = None
    started = time.monotonic()
    try:
        if path.is_file() and path.stat().st_size > 0:  # made while we waited
            return {"url": _proxy_url(asset_id, reverse), "cached": True, "seconds_taken": 0}
        work = Path(tempfile.mkdtemp(prefix=".work-", dir=str(_temp_root())))
        output = work / "proxy.mp4"
        result = subprocess.run(
            _ffmpeg_base(ffmpeg_path)
            + studio.proxy_args(str(source_path), str(output), encoder, asset.audio_codec is not None, reverse),
            capture_output=True,
            text=True,
            timeout=max(FFMPEG_TIMEOUT_SECONDS * 2, asset.duration_seconds * 3),
            check=False,
        )
        if result.returncode != 0 or not output.is_file() or output.stat().st_size == 0:
            logger.error("Proxy for %s failed: %s", asset_id, result.stderr[-2000:])
            raise HTTPException(status_code=422, detail="The preview copy of this video could not be made.")
        _move_into_place(output, path)
        return {
            "url": _proxy_url(asset_id, reverse),
            "cached": False,
            "seconds_taken": round(time.monotonic() - started, 1),
        }
    except subprocess.TimeoutExpired:
        raise HTTPException(status_code=504, detail="Making the preview copy took too long.") from None
    except OSError:
        logger.exception("Proxy job failed")
        raise HTTPException(status_code=503, detail="FFmpeg could not start.") from None
    finally:
        if work is not None:
            shutil.rmtree(work, ignore_errors=True)
        PROXY_LOCK.release()


@app.get("/vfx/chroma-key/{job_id}/download")
def download_chroma_key(job_id: str):
    if not re.fullmatch(r"[0-9a-f]{32}", job_id):
        raise HTTPException(status_code=404, detail="VFX result not found.")
    path = _media_root() / "exports" / job_id / "chroma-key.mp4"
    if not path.is_file():
        raise HTTPException(status_code=404, detail="VFX result not found.")
    return FileResponse(path, media_type="video/mp4", filename="chroma-key.mp4")


@app.get("/media/{asset_id}/proxy.mp4")
def get_media_proxy(asset_id: str, reverse: bool = False):
    if not re.fullmatch(r"[0-9a-f]{32}", asset_id):
        raise HTTPException(status_code=404, detail="Media item not found.")
    path = _proxy_path(asset_id, reverse)
    if not path.is_file():
        raise HTTPException(status_code=404, detail="The preview copy has not been made yet.")
    # FileResponse answers HTTP Range requests, so the player can seek.
    return FileResponse(path, media_type="video/mp4")


@app.post("/vfx/chroma-key")
def create_chroma_key(request: ChromaKeyRequest):
    """Create a real chroma-keyed MP4 in the existing export area."""
    try:
        asset, source_path = _load_export_source(request.asset_id)
    except FileNotFoundError:
        raise HTTPException(status_code=404, detail="Media item not found.") from None
    except (OSError, ValueError):
        raise HTTPException(status_code=422, detail="The media item is damaged or unreadable.") from None

    try:
        ffmpeg_path = _media_engine_path("FFMPEG_PATH")
        encoder = _verify_export_encoders(ffmpeg_path)
    except MediaEngineUnavailable:
        raise HTTPException(status_code=503, detail="FFmpeg is unavailable. Configure FFMPEG_PATH.") from None

    key_color = request.key_color.lstrip("#")
    if len(key_color) != 6:
        raise HTTPException(status_code=422, detail="Choose a six-digit hex key color.") from None
    work = None
    try:
        work = Path(tempfile.mkdtemp(prefix=".vfx-", dir=str(_temp_root())))
        output = work / "chroma-key.mp4"
        args = _ffmpeg_base(ffmpeg_path) + [
            "-i",
            str(source_path),
            "-vf",
            f"chroma=0x{key_color}:similarity={request.similarity:.3f}:blend={request.blend:.3f}",
            "-c:v",
            encoder,
            "-pix_fmt",
            "yuv420p",
            "-preset",
            "medium",
            "-an",
            "-movflags",
            "+faststart",
            str(output),
        ]
        result = subprocess.run(
            args,
            capture_output=True,
            text=True,
            timeout=max(FFMPEG_TIMEOUT_SECONDS * 2, asset.duration_seconds * 4),
            check=False,
        )
        if result.returncode != 0 or not output.is_file() or output.stat().st_size == 0:
            logger.error("Chroma key failed: %s", result.stderr[-2000:])
            raise HTTPException(status_code=422, detail="FFmpeg could not create the chroma-keyed result.") from None
        job_id = uuid.uuid4().hex
        output_dir = _media_root() / "exports" / job_id
        output_dir.mkdir(parents=True, exist_ok=True)
        final_output = output_dir / "chroma-key.mp4"
        _move_into_place(output, final_output)
        return {
            "completed": True,
            "download_url": f"/vfx/chroma-key/{job_id}/download",
            "source_asset_id": request.asset_id,
            "file_name": "chroma-key.mp4",
        }
    except subprocess.TimeoutExpired:
        raise HTTPException(status_code=504, detail="Chroma-key processing took too long.") from None
    except OSError:
        logger.exception("Chroma-key processing failed")
        raise HTTPException(status_code=503, detail="FFmpeg could not start.") from None
    finally:
        if work is not None:
            shutil.rmtree(work, ignore_errors=True)


# ---------------------------------------------------------------------------
# VFX / Apply-effect endpoint — real FFmpeg video filters
# ---------------------------------------------------------------------------

class ApplyEffectRequest(BaseModel):
    asset_id: str = Field(min_length=32, max_length=32)
    # Effect type: color_grade | blur | sharpen | vignette | zoom_pan |
    #              brightness | contrast | saturation | hue | denoise
    effect: str = Field(min_length=1, max_length=40)
    # Generic float param (strength / amount / degrees depending on effect)
    amount: float = Field(default=1.0)
    # Extra string param (e.g. "warm", "cold", "bw" for color_grade)
    preset: str = Field(default="")


def _vfx_filter(effect: str, amount: float, preset: str) -> str | None:
    """Return an FFmpeg -vf filter string for the requested effect, or None."""
    e = effect.lower().strip()
    if e == "blur":
        radius = max(1, min(20, int(amount * 5)))
        return f"gblur=sigma={radius}"
    if e == "sharpen":
        a = max(0.1, min(5.0, amount))
        return f"unsharp=luma_msize_x=5:luma_msize_y=5:luma_amount={a:.2f}"
    if e == "brightness":
        b = max(-1.0, min(1.0, amount))
        return f"eq=brightness={b:.3f}"
    if e == "contrast":
        c = max(0.1, min(3.0, amount))
        return f"eq=contrast={c:.3f}"
    if e == "saturation":
        s = max(0.0, min(3.0, amount))
        return f"eq=saturation={s:.3f}"
    if e == "hue":
        h = max(-180, min(180, amount))
        return f"hue=h={h:.1f}"
    if e == "vignette":
        a2 = max(0.1, min(2.0, amount))
        return f"vignette=PI/{a2:.2f}"
    if e == "denoise":
        return "hqdn3d=4:3:6:4.5"
    if e in ("color_grade", "grade"):
        p = preset.lower()
        if p == "warm":
            return "curves=r='0/0 0.5/0.6 1/1':g='0/0 0.5/0.5 1/0.95':b='0/0 0.5/0.4 1/0.85'"
        if p == "cold":
            return "curves=r='0/0 0.5/0.4 1/0.85':g='0/0 0.5/0.5 1/0.95':b='0/0 0.5/0.6 1/1'"
        if p in ("bw", "grayscale"):
            return "colorchannelmixer=.3:.4:.3:0:.3:.4:.3:0:.3:.4:.3"
        if p == "fade":
            return "curves=all='0/0.08 1/0.92'"
        if p == "vintage":
            return "curves=r='0/0.1 0.5/0.6 1/0.9':g='0/0 0.5/0.5 1/0.85':b='0/0.05 0.5/0.4 1/0.7'"
        # Default neutral-film
        return "curves=all='0/0.05 1/0.95'"
    if e == "zoom_pan":
        # Ken Burns: slow zoom from 1× to 1+amount× over the duration
        z = max(0.01, min(0.5, amount))
        return f"zoompan=z='min(zoom+0.0015,{1.0+z:.3f})':d=125:s=1280x720"
    return None


@app.post("/vfx/apply-effect")
def apply_vfx_effect(request: ApplyEffectRequest):
    """Apply a single FFmpeg video filter to a media asset."""
    try:
        asset, source_path = _load_export_source(request.asset_id)
    except FileNotFoundError:
        raise HTTPException(status_code=404, detail="Media item not found.") from None
    except (OSError, ValueError):
        raise HTTPException(status_code=422, detail="The media item is damaged.") from None

    vf = _vfx_filter(request.effect, request.amount, request.preset)
    if vf is None:
        raise HTTPException(status_code=422, detail=f"Unknown effect '{request.effect}'.") from None

    try:
        ffmpeg_path = _media_engine_path("FFMPEG_PATH")
        encoder = _verify_export_encoders(ffmpeg_path)
    except MediaEngineUnavailable:
        raise HTTPException(status_code=503, detail="FFmpeg is unavailable.") from None

    work = None
    try:
        work = Path(tempfile.mkdtemp(prefix=".vfx-", dir=str(_temp_root())))
        output = work / "effect.mp4"
        args = _ffmpeg_base(ffmpeg_path) + [
            "-i", str(source_path),
            "-vf", vf,
            "-c:v", encoder,
            "-c:a", "copy",
            "-pix_fmt", "yuv420p",
            "-movflags", "+faststart",
            str(output),
        ]
        result = subprocess.run(
            args, capture_output=True, text=True,
            timeout=max(FFMPEG_TIMEOUT_SECONDS * 2, asset.duration_seconds * 4),
            check=False,
        )
        if result.returncode != 0 or not output.is_file() or output.stat().st_size == 0:
            logger.error("apply_effect failed: %s", result.stderr[-2000:])
            raise HTTPException(status_code=422, detail="FFmpeg could not apply the effect.") from None
        job_id = uuid.uuid4().hex
        output_dir = _media_root() / "exports" / job_id
        output_dir.mkdir(parents=True, exist_ok=True)
        final_output = output_dir / "effect.mp4"
        _move_into_place(output, final_output)
        return {
            "completed": True,
            "download_url": f"/vfx/effect/{job_id}/download",
            "job_id": job_id,
            "effect": request.effect,
        }
    except subprocess.TimeoutExpired:
        raise HTTPException(status_code=504, detail="Effect processing took too long.") from None
    except OSError:
        logger.exception("apply_effect failed")
        raise HTTPException(status_code=503, detail="FFmpeg could not start.") from None
    finally:
        if work is not None:
            shutil.rmtree(work, ignore_errors=True)


@app.get("/vfx/effect/{job_id}/download")
def download_vfx_effect(job_id: str):
    if not re.fullmatch(r"[0-9a-f]{32}", job_id):
        raise HTTPException(status_code=404, detail="VFX result not found.")
    path = _media_root() / "exports" / job_id / "effect.mp4"
    if not path.is_file():
        raise HTTPException(status_code=404, detail="VFX result not found.")
    return FileResponse(path, media_type="video/mp4", filename="effect.mp4")


# ---------------------------------------------------------------------------
# Automatic cinematic editing — lightweight local frame analysis
# ---------------------------------------------------------------------------

class AutoEditSegment(BaseModel):
    start_seconds: float = Field(ge=0)
    end_seconds: float = Field(gt=0)
    brightness: float = Field(ge=0, le=1)
    motion: float = Field(ge=0, le=1)
    score: float = Field(ge=0, le=1)
    reason: str = ""


class AutoEditAnalysis(BaseModel):
    asset_id: str
    duration_seconds: float
    segments: list[AutoEditSegment]


def _sample_frame_metrics(
    video_path: Path,
    ffmpeg_path: Path,
    duration_seconds: float,
    sample_fps: float = 2.0,
    sample_width: int = 160,
    sample_height: int = 90,
) -> list[tuple[float, float]]:
    """Sample frames and return (brightness, motion) per frame.

    Brightness and motion are computed from the grayscale (luma) plane of
    downscaled rawvideo frames, so no image-decoding library is required.
    Motion is the mean absolute pixel difference from the previous frame.
    """
    frame_size = sample_width * sample_height
    command = [
        str(ffmpeg_path),
        "-nostdin",
        "-hide_banner",
        "-loglevel",
        "error",
        "-y",
        "-protocol_whitelist",
        "file,pipe",
        "-i",
        str(video_path),
        "-vf",
        f"fps={sample_fps},scale={sample_width}:{sample_height}",
        "-f",
        "rawvideo",
        "-pix_fmt",
        "gray",
        "pipe:1",
    ]
    try:
        result = subprocess.run(
            command,
            capture_output=True,
            timeout=FFMPEG_TIMEOUT_SECONDS,
            check=False,
        )
    except subprocess.TimeoutExpired:
        raise MediaProcessingTimeout from None
    except OSError:
        raise MediaEngineUnavailable from None

    if result.returncode != 0 or not result.stdout:
        raise InvalidVideoFile

    num_frames = len(result.stdout) // frame_size
    if num_frames == 0:
        raise InvalidVideoFile

    brightness_values: list[float] = []
    for index in range(num_frames):
        frame = result.stdout[index * frame_size:(index + 1) * frame_size]
        brightness_values.append(sum(frame) / (frame_size * 255.0))

    metrics: list[tuple[float, float]] = []
    for index in range(num_frames):
        brightness = brightness_values[index]
        if index == 0:
            metrics.append((brightness, 0.0))
            continue
        prev_frame = result.stdout[(index - 1) * frame_size:index * frame_size]
        curr_frame = result.stdout[index * frame_size:(index + 1) * frame_size]
        motion = sum(
            abs(a - b) for a, b in zip(prev_frame, curr_frame)
        ) / (frame_size * 255.0)
        metrics.append((brightness, motion))

    return metrics


def _group_into_segments(
    metrics: list[tuple[float, float]],
    sample_fps: float,
    segment_duration_seconds: float,
    video_duration: float,
) -> list[dict[str, Any]]:
    """Group per-frame metrics into fixed-duration segments."""
    frames_per_segment = max(1, int(segment_duration_seconds * sample_fps))
    segments: list[dict[str, Any]] = []

    for seg_start in range(0, len(metrics), frames_per_segment):
        seg_end = min(seg_start + frames_per_segment, len(metrics))
        if seg_end - seg_start < 1:
            continue

        chunk = metrics[seg_start:seg_end]
        avg_brightness = sum(m[0] for m in chunk) / len(chunk)
        avg_motion = sum(m[1] for m in chunk) / len(chunk)

        start_time = seg_start / sample_fps
        end_time = min(seg_end / sample_fps, video_duration)
        if end_time <= start_time:
            continue

        segments.append(
            {
                "start_seconds": round(start_time, 3),
                "end_seconds": round(end_time, 3),
                "brightness": round(avg_brightness, 3),
                "motion": round(avg_motion, 3),
            }
        )

    return segments


def _score_segment(
    segment: dict[str, Any], style: str
) -> float:
    """Style-agnostic segment quality score (0-1, higher is better).

    Combines brightness (avoid under/over-exposed) and stability.
    Style-specific weighting is applied by the caller's planner.
    """
    brightness = segment["brightness"]
    motion = segment["motion"]
    # Prefer moderately lit, stable shots; penalize extremes.
    brightness_score = 1.0 - abs(brightness - 0.55) * 2
    brightness_score = max(0.0, min(1.0, brightness_score))
    stability_score = 1.0 - min(motion * 2, 1.0)
    return brightness_score * 0.5 + stability_score * 0.5


def _style_weight(style: str) -> dict[str, float]:
    """Return per-metric weights for each editing style."""
    weights = {
        "cinematic": {"brightness": 0.6, "motion": 0.4},
        "fast-paced": {"brightness": 0.3, "motion": 0.7},
        "documentary": {"brightness": 0.4, "motion": 0.6},
        "relaxed": {"brightness": 0.4, "motion": 0.6},
    }
    return weights.get(style, weights["cinematic"])


@app.get("/media/{asset_id}/analyze", response_model=AutoEditAnalysis)
def analyze_media(asset_id: str, style: str = "cinematic"):
    """Analyze a clip and return scored candidate segments for auto-editing.

    This is a deterministic, local analysis using ffprobe/ffmpeg frame
    sampling. No cloud service, paid API, or API key is required.
    """
    if style not in ("cinematic", "fast-paced", "documentary", "relaxed"):
        raise HTTPException(
            status_code=422,
            detail="Style must be one of: cinematic, fast-paced, documentary, relaxed.",
        )

    try:
        asset, source_path = _load_export_source(asset_id)
    except HTTPException:
        raise
    except Exception:
        logger.exception("Could not load media asset %s for analysis", asset_id)
        raise HTTPException(
            status_code=500, detail="Could not read the selected media item."
        ) from None

    try:
        ffmpeg_path = _media_engine_path("FFMPEG_PATH")
    except MediaEngineUnavailable:
        raise HTTPException(
            status_code=503,
            detail="FFmpeg is unavailable. Configure FFMPEG_PATH.",
        ) from None

    try:
        metrics = _sample_frame_metrics(
            source_path,
            ffmpeg_path,
            asset.duration_seconds,
        )
    except MediaEngineUnavailable:
        raise HTTPException(
            status_code=503,
            detail="FFmpeg is unavailable or required DLLs are missing.",
        ) from None
    except MediaProcessingTimeout:
        raise HTTPException(
            status_code=504,
            detail="Frame analysis timed out. Try a shorter video.",
        ) from None
    except InvalidVideoFile:
        raise HTTPException(
            status_code=422,
            detail="The selected video could not be analyzed.",
        ) from None

    segments = _group_into_segments(
        metrics,
        sample_fps=2.0,
        segment_duration_seconds=2.0,
        video_duration=asset.duration_seconds,
    )

    weights = _style_weight(style)
    for segment in segments:
        base = _score_segment(segment, style)
        brightness = segment["brightness"]
        motion = segment["motion"]
        # Style-weighted combination of brightness and stability.
        segment["score"] = round(
            base * weights["brightness"] + (1.0 - min(motion * 2, 1.0)) * weights["motion"],
            3,
        )
        segment["reason"] = _segment_reason(segment, style)

    return AutoEditAnalysis(
        asset_id=asset_id,
        duration_seconds=asset.duration_seconds,
        segments=[
            AutoEditSegment(
                start_seconds=segment["start_seconds"],
                end_seconds=segment["end_seconds"],
                brightness=segment["brightness"],
                motion=segment["motion"],
                score=segment["score"],
                reason=segment["reason"],
            )
            for segment in segments
        ],
    )


def _segment_reason(segment: dict[str, Any], style: str) -> str:
    brightness = segment["brightness"]
    motion = segment["motion"]
    if style == "fast-paced":
        if motion > 0.3:
            return "High-energy section with strong movement."
        return "Moderate activity suitable for a fast cut."
    if style == "cinematic":
        if brightness > 0.5 and motion < 0.2:
            return "Well-lit, stable cinematic shot."
        return "Balanced scene with consistent lighting."
    if style == "documentary":
        if motion < 0.2:
            return "Steady, informative segment."
        return "Clear subject with moderate movement."
    # relaxed
    if motion < 0.15:
        return "Calm, low-motion passage."
    return "Gentle scene suitable for a relaxed pace."



@app.post("/exports", response_model=ExportJob, status_code=202)
def create_export(
    request: CreateExportRequest,
    background_tasks: BackgroundTasks,
):
    if not request.clips or len(request.clips) > MAX_EXPORT_CLIPS:
        raise HTTPException(
            status_code=422,
            detail=f"Select between 1 and {MAX_EXPORT_CLIPS} clips to export.",
        )

    export_clips = []
    total_duration = 0.0
    for clip in request.clips:
        if (
            not math.isfinite(clip.start_seconds)
            or not math.isfinite(clip.end_seconds)
            or clip.end_seconds <= clip.start_seconds
        ):
            raise HTTPException(
                status_code=422,
                detail="Each clip must have a valid start and end trim range.",
            )

        asset, source_path = _load_export_source(clip.asset_id)
        is_still_clip = asset.video_codec == "still"
        if not is_still_clip and clip.end_seconds > asset.duration_seconds + 0.01:
            raise HTTPException(
                status_code=422,
                detail=f"The trim range for {asset.filename} exceeds its duration.",
            )
        if is_still_clip and clip.end_seconds > STILL_MAX_SECONDS + 0.01:
            raise HTTPException(
                status_code=422,
                detail=f"Still images can be displayed for up to {int(STILL_MAX_SECONDS)} seconds.",
            )

        clip_duration = clip.length  # after speed
        if clip_duration < 0.1:
            raise HTTPException(
                status_code=422,
                detail="Each selected clip must be at least 0.1 seconds long.",
            )
        if clip.reverse and clip.source_seconds > studio.MAX_REVERSE_SECONDS + 0.01:
            raise HTTPException(
                status_code=422,
                detail=(
                    f"Reversed clips can be up to {studio.MAX_REVERSE_SECONDS:g} seconds "
                    f"long; trim {asset.filename} first."
                ),
            )
        total_duration += clip_duration
        export_clips.append(
            {
                **clip.model_dump(),
                "source_path": source_path,
                "has_audio": asset.audio_codec is not None,
                "is_still": is_still_clip,
            }
        )

    if total_duration > MAX_EXPORT_DURATION_SECONDS:
        raise HTTPException(
            status_code=422,
            detail="The total export duration cannot exceed 10 minutes.",
        )

    movie_length = studio.movie_duration(request.clips)
    extras: dict[str, Any] = {
        "settings": request.settings.model_dump(),
        "cinematic": request.cinematic.model_dump(),
        "titles": [],
        "subtitles": [
            cue.model_dump()
            for cue in request.subtitles
            if cue.start_seconds < movie_length
        ],
    }
    for title in request.titles:
        if title.start_seconds >= movie_length:
            raise HTTPException(
                status_code=422,
                detail=(
                    f"The title '{title.text[:40]}' starts at {title.start_seconds:g}s, "
                    f"after the movie ends ({movie_length:.1f}s)."
                ),
            )
        extras["titles"].append(title.model_dump())
    if request.music is not None:
        audio, audio_path = _load_audio_source(request.music.audio_id)
        if request.music.start_seconds >= movie_length:
            raise HTTPException(
                status_code=422,
                detail="The music starts after the movie ends.",
            )
        if (
            request.music.end_seconds is not None
            and request.music.end_seconds <= request.music.start_seconds
        ):
            raise HTTPException(
                status_code=422,
                detail="The music must end after it starts.",
            )
        extras["music"] = request.music.model_dump()
        extras["music_path"] = str(audio_path)
        extras["music_duration"] = audio.duration_seconds

    try:
        ffmpeg_path = _media_engine_path("FFMPEG_PATH")
        _media_engine_path("FFPROBE_PATH")
        _verify_export_encoders(ffmpeg_path)
    except MediaEngineUnavailable:
        raise HTTPException(
            status_code=503,
            detail="Export requires FFmpeg with an H.264 encoder (libopenh264 or libx264), AAC and a configured FFprobe.",
        ) from None

    if not EXPORT_LOCK.acquire(blocking=False):
        raise HTTPException(
            status_code=409,
            detail="Another export is already running. Wait for it to finish.",
        )

    job_directory = None
    try:
        export_root = _media_root() / "exports"
        export_root.mkdir(parents=True, exist_ok=True)
        job_id = uuid.uuid4().hex
        job_directory = export_root / job_id
        job_directory.mkdir()
        now = datetime.now(timezone.utc)
        job = ExportJob(
            id=job_id,
            status="queued",
            progress_percent=0,
            created_at=now,
            updated_at=now,
        )
        job_path = job_directory / "job.json"
        _write_export_job(job_path, job.model_dump(mode="json"))
        (job_directory / "request.json").write_text(
            json.dumps(extras), encoding="utf-8"
        )
        background_tasks.add_task(
            _run_export_job,
            job_id,
            export_clips,
            total_duration,
        )
        return job
    except OSError:
        EXPORT_LOCK.release()
        if job_directory is not None and job_directory.exists():
            try:
                shutil.rmtree(job_directory)
            except OSError:
                logger.exception("Could not clean failed export setup")
        logger.exception("Could not create an export job")
        raise HTTPException(
            status_code=500,
            detail="Could not start the export. Check available disk space and try again.",
        ) from None


@app.get("/exports", response_model=list[ExportJob])
def list_exports():
    return _read_export_jobs()


@app.get("/exports/{job_id}", response_model=ExportJob)
def get_export_status(job_id: str):
    return _read_export_job(job_id)


@app.get("/exports/{job_id}/download")
def download_export(job_id: str):
    job = _read_export_job(job_id)
    if job.status != "completed":
        raise HTTPException(
            status_code=409,
            detail="This export is not ready to download.",
        )

    output_path = _export_job_path(job_id).parent / "output.mp4"
    if not output_path.is_file():
        raise HTTPException(status_code=404, detail="Export file not found.")
    return FileResponse(
        output_path,
        media_type="video/mp4",
        filename=f"MovieStudio-{job_id}.mp4",
    )


# ---------------------------------------------------------------------------
# Music library (audio files for background music)
# ---------------------------------------------------------------------------


def _audio_root() -> Path:
    return _media_root() / "audio"


def _probe_audio(audio_path: Path, ffprobe_path: Path) -> dict[str, Any]:
    try:
        result = subprocess.run(
            [
                str(ffprobe_path),
                "-v",
                "error",
                "-protocol_whitelist",
                "file,pipe",
                "-show_entries",
                "format=duration:stream=codec_type,codec_name,duration",
                "-of",
                "json",
                str(audio_path),
            ],
            capture_output=True,
            text=True,
            timeout=FFPROBE_TIMEOUT_SECONDS,
            check=False,
        )
    except subprocess.TimeoutExpired:
        raise MediaProcessingTimeout from None
    except OSError:
        raise MediaEngineUnavailable from None
    if result.returncode != 0:
        raise InvalidVideoFile
    try:
        return studio.audio_metadata_from_probe(json.loads(result.stdout))
    except (ValueError, TypeError):
        raise InvalidVideoFile from None


def _load_audio_source(audio_id: str) -> tuple[studio.AudioAsset, Path]:
    if not re.fullmatch(r"[0-9a-f]{32}", audio_id):
        raise HTTPException(status_code=422, detail="The selected music ID is invalid.")
    directory = _audio_root() / audio_id
    try:
        asset = studio.AudioAsset.model_validate_json(
            (directory / "metadata.json").read_text("utf-8")
        )
        source = directory / f"original{Path(asset.filename).suffix.lower()}"
        if asset.id != audio_id or not source.is_file():
            raise OSError("missing source")
        return asset, source
    except (OSError, ValueError):
        pass
    # Fall back to music pack tracks (identified by md5(filename)).
    track = music_pack.track_by_id(audio_id, music_pack.pack_dir())
    if track is not None and track.path.is_file():
        d = music_pack.as_audio_asset_dict(track, probe=False)
        asset = studio.AudioAsset.model_validate(d)
        return asset, track.path
    raise HTTPException(status_code=404, detail="The selected music was not found.")


@app.get("/audio", response_model=list[studio.AudioAsset])
def list_audio():
    root = _audio_root()
    assets = []
    if root.exists():
        for directory in root.iterdir():
            if not directory.is_dir() or not re.fullmatch(r"[0-9a-f]{32}", directory.name):
                continue
            try:
                assets.append(
                    studio.AudioAsset.model_validate_json(
                        (directory / "metadata.json").read_text("utf-8")
                    )
                )
            except (OSError, ValueError):
                logger.warning("Skipping unreadable audio item %s", directory.name)
    # Also return licensed music pack tracks (probe=True for accurate duration).
    for track in music_pack.licensed_tracks(music_pack.pack_dir()):
        try:
            assets.append(
                studio.AudioAsset.model_validate(
                    music_pack.as_audio_asset_dict(track, probe=True)
                )
            )
        except Exception:
            logger.warning("Skipping pack track %s", track.filename)
    return sorted(assets, key=lambda a: a.created_at, reverse=True)


class PackTrackInfo(BaseModel):
    id: str
    filename: str
    mood: str
    title: str
    licensed: bool
    licence: str | None = None
    attribution_required: str | None = None


@app.get("/music_pack", response_model=list[PackTrackInfo])
def list_music_pack():
    """All pack tracks with their mood and licence status.

    Tracks without a licence row have licensed=False and must not be used.
    """
    directory = music_pack.pack_dir()
    register = music_pack.load_register(directory)
    result = []
    for track in music_pack.scan_pack(directory):
        row = register.get(track.filename)
        result.append(
            PackTrackInfo(
                id=track.id,
                filename=track.filename,
                mood=track.mood,
                title=track.title,
                licensed=row is not None,
                licence=row.get("licence") if row else None,
                attribution_required=row.get("attribution_required") if row else None,
            )
        )
    return result


class RegisterRow(BaseModel):
    file: str
    source: str = ""
    licence: str = ""
    url: str = ""
    date_added: str = ""
    attribution_required: str = ""


class MusicPackRegister(BaseModel):
    rows: list[RegisterRow]
    blocked_tracks: list[str]


@app.get("/music_pack/register", response_model=MusicPackRegister)
def get_music_pack_register():
    """Licence register rows and filenames of tracks with no licence row."""
    directory = music_pack.pack_dir()
    register = music_pack.load_register(directory)
    all_tracks = music_pack.scan_pack(directory)
    blocked = [t.filename for t in all_tracks if t.filename not in register]
    rows = [
        RegisterRow(**{k: v for k, v in row.items() if k in RegisterRow.model_fields})
        for row in register.values()
    ]
    return MusicPackRegister(rows=rows, blocked_tracks=blocked)


@app.post("/audio", response_model=studio.AudioAsset, status_code=201)
async def upload_audio(file: UploadFile = File(...)):
    display_filename = _safe_display_filename(file.filename or "")
    extension = Path(display_filename).suffix.lower()
    if not display_filename or extension not in studio.SUPPORTED_AUDIO_EXTENSIONS:
        raise HTTPException(
            status_code=415,
            detail="Choose a supported audio file (MP3, WAV, M4A, AAC, OGG, FLAC or OPUS).",
        )
    try:
        ffprobe_path = _media_engine_path("FFPROBE_PATH")
    except MediaEngineUnavailable:
        raise HTTPException(
            status_code=503,
            detail="Media tools are unavailable. Configure FFPROBE_PATH and FFMPEG_PATH.",
        ) from None

    temporary_directory = None
    try:
        temporary_directory = Path(
            tempfile.mkdtemp(prefix=".upload-", dir=str(_temp_root()))
        )
        audio_path = temporary_directory / f"original{extension}"
        file_size = 0
        with audio_path.open("xb") as destination:
            while chunk := await file.read(1024 * 1024):
                file_size += len(chunk)
                if file_size > MAX_MEDIA_FILE_BYTES:
                    raise UploadTooLarge
                destination.write(chunk)
        if file_size == 0:
            raise InvalidVideoFile
        details = _probe_audio(audio_path, ffprobe_path)
        audio_id = uuid.uuid4().hex
        asset = studio.AudioAsset(
            id=audio_id,
            filename=display_filename,
            file_size_bytes=file_size,
            created_at=datetime.now(timezone.utc),
            **details,
        )
        (temporary_directory / "metadata.json").write_text(
            asset.model_dump_json(), encoding="utf-8"
        )
        root = _audio_root()
        root.mkdir(parents=True, exist_ok=True)
        _move_into_place(temporary_directory, root / audio_id)
        temporary_directory = None
        return asset
    except UploadTooLarge:
        raise HTTPException(status_code=413, detail="The audio file exceeds the 250 MB upload limit.") from None
    except MediaEngineUnavailable:
        raise HTTPException(status_code=503, detail="Media tools could not start.") from None
    except MediaProcessingTimeout:
        raise HTTPException(status_code=504, detail="Reading the audio file took too long.") from None
    except InvalidVideoFile:
        raise HTTPException(status_code=422, detail="The selected file is not a readable audio file.") from None
    except OSError:
        logger.exception("Could not store an uploaded audio file")
        raise HTTPException(status_code=500, detail="Could not store the audio file. Check disk space.") from None
    finally:
        await file.close()
        if temporary_directory is not None:
            shutil.rmtree(temporary_directory, ignore_errors=True)


@app.get("/audio/{audio_id}/file")
def serve_audio_file(audio_id: str):
    """Stream the original audio file so the browser preview can play it."""
    asset, source = _load_audio_source(audio_id)
    suffix = Path(asset.filename).suffix.lower()
    media_type_map = {
        ".mp3": "audio/mpeg",
        ".aac": "audio/aac",
        ".ogg": "audio/ogg",
        ".flac": "audio/flac",
        ".wav": "audio/wav",
        ".m4a": "audio/mp4",
        ".opus": "audio/ogg",
    }
    media_type = media_type_map.get(suffix, "audio/mpeg")
    return FileResponse(source, media_type=media_type)


# ---------------------------------------------------------------------------
# Saved projects (timeline, music, titles, settings) as JSON files on D:
# ---------------------------------------------------------------------------


@app.get("/projects", response_model=list[studio.ProjectSummary])
def list_projects():
    try:
        return studio.list_projects()
    except OSError:
        raise HTTPException(status_code=500, detail="The projects folder could not be read.") from None


@app.post("/projects", response_model=studio.ProjectSummary, status_code=201)
def create_project(request: studio.SaveProjectRequest):
    return _save_project(uuid.uuid4().hex, request)


@app.put("/projects/{project_id}", response_model=studio.ProjectSummary)
def update_project(project_id: str, request: studio.SaveProjectRequest):
    if not studio.PROJECT_ID.match(project_id):
        raise HTTPException(status_code=404, detail="Project not found.")
    return _save_project(project_id, request)


def _save_project(project_id: str, request: studio.SaveProjectRequest) -> studio.ProjectSummary:
    try:
        return studio.write_project(project_id, request)
    except ValueError:
        raise HTTPException(status_code=413, detail="The project is too large to save.") from None
    except OSError:
        logger.exception("Could not save project %s", project_id)
        raise HTTPException(status_code=500, detail="Could not save the project. Check disk space.") from None


@app.get("/projects/{project_id}")
def get_project(project_id: str):
    try:
        return studio.read_project(project_id)
    except FileNotFoundError:
        raise HTTPException(status_code=404, detail="Project not found.") from None
    except (OSError, ValueError):
        raise HTTPException(status_code=422, detail="The project file is damaged or not a Movie Studio project.") from None


# ---------------------------------------------------------------------------
# Subtitles: offline Whisper (whisper.cpp, free) and .srt download
# ---------------------------------------------------------------------------

WHISPER_LOCK = threading.Lock()
WHISPER_TIMEOUT_SECONDS = 30 * 60
SRT_MAX_AGE_SECONDS = 24 * 60 * 60


def _resolve_timeline(clips: list[studio.ExportClip]) -> list[dict[str, Any]]:
    if not clips or len(clips) > MAX_EXPORT_CLIPS:
        raise HTTPException(status_code=422, detail=f"Select between 1 and {MAX_EXPORT_CLIPS} clips.")
    resolved = []
    for clip in clips:
        if clip.end_seconds <= clip.start_seconds:
            raise HTTPException(status_code=422, detail="Each clip must have a valid start and end trim range.")
        asset, source_path = _load_export_source(clip.asset_id)
        if clip.end_seconds > asset.duration_seconds + 0.01:
            raise HTTPException(status_code=422, detail=f"The trim range for {asset.filename} exceeds its duration.")
        resolved.append(
            {
                **clip.model_dump(),
                "source_path": source_path,
                "has_audio": asset.audio_codec is not None,
            }
        )
    return resolved


@app.get("/subtitles/status")
def subtitles_status():
    paths = studio.whisper_paths()
    return {
        "available": paths is not None,
        "model": paths[1].name if paths else None,
        "message": (
            "Offline subtitles are ready."
            if paths
            else "Offline subtitles need whisper.cpp: set WHISPER_CLI_PATH and WHISPER_MODEL_PATH (see README)."
        ),
    }


@app.post("/subtitles/transcribe")
def transcribe_subtitles(request: studio.TranscribeRequest):
    """Make subtitles for the movie's sound with Whisper, offline on the CPU.
    Nothing is changed; the app shows the lines for editing first."""
    paths = studio.whisper_paths()
    if paths is None:
        raise HTTPException(status_code=503, detail=subtitles_status()["message"])
    cli_path, model_path = paths
    clips = _resolve_timeline(request.clips)
    if sum(c.length for c in request.clips) > MAX_EXPORT_DURATION_SECONDS:
        raise HTTPException(status_code=422, detail="Subtitles can be made for up to 10 minutes of video.")
    try:
        ffmpeg_path = _media_engine_path("FFMPEG_PATH")
    except MediaEngineUnavailable:
        raise HTTPException(status_code=503, detail="FFmpeg is unavailable. Configure FFMPEG_PATH.") from None
    if not WHISPER_LOCK.acquire(blocking=False):
        raise HTTPException(status_code=409, detail="Subtitles are already being made. Wait for them to finish.")
    work = None
    started = time.monotonic()
    try:
        work = Path(tempfile.mkdtemp(prefix=".work-", dir=str(_temp_root())))
        crossfades = studio.crossfade_lengths(request.clips)
        audio = subprocess.run(
            _ffmpeg_base(ffmpeg_path) + studio.transcription_audio_args(clips, crossfades, "speech.wav"),
            cwd=work, capture_output=True, text=True, timeout=FFMPEG_TIMEOUT_SECONDS * 5, check=False,
        )
        if audio.returncode != 0 or not (work / "speech.wav").is_file():
            logger.error("Subtitle audio failed: %s", audio.stderr[-2000:])
            raise HTTPException(status_code=422, detail="The clips' sound could not be prepared for subtitles.")
        whisper = subprocess.run(
            [
                str(cli_path), "-m", str(model_path), "-f", "speech.wav",
                "-l", request.language, "-t", str(max(1, min(4, os.cpu_count() or 2))),
                "-osrt", "-of", "speech", "-np",
            ],
            cwd=work, capture_output=True, text=True, encoding="utf-8", errors="replace",
            timeout=WHISPER_TIMEOUT_SECONDS, check=False,
        )
        srt_path = work / "speech.srt"
        if whisper.returncode != 0 or not srt_path.is_file():
            logger.error("Whisper failed: %s", whisper.stderr[-2000:])
            raise HTTPException(status_code=502, detail="Whisper could not make subtitles for this audio.")
        cues = studio.parse_srt(srt_path.read_text(encoding="utf-8", errors="replace"))
        return {
            "cues": [c.model_dump() for c in cues],
            "language": request.language,
            "model": model_path.name,
            "seconds_taken": round(time.monotonic() - started, 1),
        }
    except subprocess.TimeoutExpired:
        raise HTTPException(status_code=504, detail="Making subtitles took too long. Try a shorter movie.") from None
    except OSError:
        logger.exception("Subtitle job failed")
        raise HTTPException(status_code=503, detail="Whisper or FFmpeg could not start.") from None
    finally:
        if work is not None:
            shutil.rmtree(work, ignore_errors=True)
        WHISPER_LOCK.release()


def _srt_dir() -> Path:
    directory = _temp_root() / "srt"
    directory.mkdir(parents=True, exist_ok=True)
    now = time.time()
    for old in directory.glob("*.srt"):
        try:
            if now - old.stat().st_mtime > SRT_MAX_AGE_SECONDS:
                old.unlink()
        except OSError:
            pass
    return directory


@app.post("/subtitles/srt", status_code=201)
def create_srt(request: studio.SrtRequest):
    if not request.cues:
        raise HTTPException(status_code=422, detail="There are no subtitles to save.")
    file_id = uuid.uuid4().hex
    (_srt_dir() / f"{file_id}.srt").write_text(studio.to_srt(request.cues), encoding="utf-8")
    return {"id": file_id, "download_url": f"/subtitles/srt/{file_id}"}


@app.get("/subtitles/srt/{file_id}")
def download_srt(file_id: str):
    if not re.fullmatch(r"[0-9a-f]{32}", file_id):
        raise HTTPException(status_code=404, detail="Subtitle file not found.")
    path = _srt_dir() / f"{file_id}.srt"
    if not path.is_file():
        raise HTTPException(status_code=404, detail="Subtitle file not found.")
    return FileResponse(path, media_type="application/x-subrip", filename="MovieStudio-subtitles.srt")


# ── Voice synthesis (voice-stage1) ───────────────────────────────────────────

_DEFAULT_VOICE_ID = "en-US-AriaNeural"


class VoiceRequest(BaseModel):
    text: str = Field(min_length=1, max_length=2000)
    voice_id: str = _DEFAULT_VOICE_ID
    rate: str = "+0%"
    pitch: str = "+0Hz"


@app.get("/voice/voices")
def list_voices():
    """Return available TTS voices (no network call)."""
    from . import voice as _voice
    return {"voices": _voice.list_voices()}


@app.post("/voice/synthesise", status_code=201)
async def synthesise_voice(request: VoiceRequest):
    """Synthesise text → MP3 via Edge TTS. Returns a streaming audio response."""
    from . import voice as _voice
    try:
        path = await _voice.synthesise_edge(
            text=request.text,
            voice=request.voice_id,
            rate=request.rate,
            pitch=request.pitch,
        )
    except RuntimeError as exc:
        raise HTTPException(status_code=503, detail=str(exc))
    except Exception as exc:
        raise HTTPException(status_code=500, detail=f"TTS failed: {exc}")
    file_id = path.stem  # sha256 hash used as ID
    return {"id": file_id, "download_url": f"/voice/audio/{file_id}"}


@app.get("/voice/audio/{file_id}")
def get_voice_audio(file_id: str):
    """Stream synthesised MP3 by ID."""
    if not re.fullmatch(r"[0-9a-f]{64}", file_id):
        raise HTTPException(status_code=404, detail="Voice file not found.")
    from . import voice as _voice
    path = _voice.VOICE_CACHE_DIR / f"{file_id}.mp3"
    if not path.is_file():
        raise HTTPException(status_code=404, detail="Voice file not found.")
    return FileResponse(path, media_type="audio/mpeg", filename="voice.mp3")


# ---------------------------------------------------------------------------
# Pipeline endpoints  (story → plan → voice → merge)
# ---------------------------------------------------------------------------

@app.post("/pipeline/plan", status_code=201)
async def pipeline_plan(request: "PlanRequest"):
    """Story text → shot plan (Ollama or keyword fallback)."""
    from . import pipeline as _pipeline
    plan = await _pipeline.create_plan(_pipeline.PlanRequest(
        story=request.story,
        language=request.language,
        voice_gender=request.voice_gender,
        style=request.style,
    ))
    return plan.model_dump()


@app.post("/pipeline/voice/{plan_id}", status_code=200)
async def pipeline_voice(plan_id: str):
    """Generate Edge TTS audio for every shot in the plan."""
    from . import pipeline as _pipeline
    try:
        plan = await _pipeline.synthesise_voices(plan_id)
    except FileNotFoundError:
        raise HTTPException(status_code=404, detail="Plan not found.")
    return plan.model_dump()


@app.post("/pipeline/attach/{plan_id}", status_code=200)
def pipeline_attach(plan_id: str, body: dict):
    """Attach rendered video paths after Kaggle import.
    body: {"video_map": {"1": "/path/to/shot_001.mp4", ...}}
    """
    from . import pipeline as _pipeline
    video_map = {int(k): v for k, v in body.get("video_map", {}).items()}
    try:
        plan = _pipeline.attach_videos(plan_id, video_map)
    except FileNotFoundError:
        raise HTTPException(status_code=404, detail="Plan not found.")
    return plan.model_dump()


@app.post("/pipeline/merge/{plan_id}", status_code=201)
def pipeline_merge(plan_id: str, body: dict):
    """FFmpeg stitch: shots + voice + optional music → final MP4.
    body: {"music_path": null, "resolution": "720p", "aspect": "16:9"}
    """
    from . import pipeline as _pipeline
    req = _pipeline.MergeRequest(
        plan_id=plan_id,
        music_path=body.get("music_path"),
        resolution=body.get("resolution", "720p"),
        aspect=body.get("aspect", "16:9"),
    )
    try:
        out = _pipeline.merge_film(req)
    except FileNotFoundError:
        raise HTTPException(status_code=404, detail="Plan not found.")
    except ValueError as exc:
        raise HTTPException(status_code=400, detail=str(exc))
    return FileResponse(str(out), media_type="video/mp4", filename="film.mp4")


@app.get("/pipeline/status/{plan_id}")
def pipeline_status(plan_id: str):
    """Get plan status: how many shots have voice / video / ready to merge."""
    from . import pipeline as _pipeline
    try:
        status = _pipeline.get_status(plan_id)
    except FileNotFoundError:
        raise HTTPException(status_code=404, detail="Plan not found.")
    return status.model_dump()


@app.post("/pipeline/create", status_code=201)
async def pipeline_create(body: dict):
    """Convenience: plan + voice in one call. Returns plan with voice paths.
    body: {"story": "...", "language": "en", "voice_gender": "female",
           "style": "animated"}
    """
    from . import pipeline as _pipeline
    plan_req = _pipeline.PlanRequest(
        story=body.get("story", ""),
        language=body.get("language", "en"),
        voice_gender=body.get("voice_gender", "female"),
        style=body.get("style", "animated"),
    )
    plan = await _pipeline.create_plan(plan_req)
    plan = await _pipeline.synthesise_voices(plan.plan_id)
    return plan.model_dump()


# Pydantic models for the pipeline plan endpoint (defined here to keep
# pipeline.py import-free from FastAPI).
class PlanRequest(BaseModel):
    story: str = Field(min_length=5, max_length=10_000)
    language: str = "en"
    voice_gender: str = "female"
    style: str = "animated"
