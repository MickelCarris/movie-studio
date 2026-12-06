"""Kaggle automation for Movie Studio cloud render.

Auth priority (checked in order):
1. KAGGLE_API_TOKEN env var – plain new-style token (kaggle.com/settings) OR
   legacy JSON {"username":"...","key":"..."}
2. ~/.kaggle/access_token file  – plain token or legacy JSON
3. ~/.kaggle/kaggle.json        – legacy JSON

For new-style plain tokens kaggle 1.6+ reads KAGGLE_API_TOKEN natively;
this module leaves it in the environment and calls api.authenticate().

NEVER log the token or include it in request.json.
"""

from __future__ import annotations

import io
import json
import os
import shutil
import tempfile
import zipfile
from datetime import datetime, timedelta, timezone
from pathlib import Path
from typing import Any

KERNEL_SLUG = "movie-studio-render"


class StaleOutputError(ValueError):
    """Raised when the fetched output zip predates the most recent kernel push."""
# Minimum kaggle package version that is known to work reliably.
MIN_KAGGLE_VERSION = "1.5.12"


# ---------------------------------------------------------------------------
# Auth helpers
# ---------------------------------------------------------------------------


def _parse_cred_json(raw: str) -> dict[str, str] | None:
    """Return {"username": ..., "key": ...} if raw is valid Kaggle JSON, else None."""
    try:
        d = json.loads(raw)
        if (
            isinstance(d, dict)
            and isinstance(d.get("username"), str)
            and isinstance(d.get("key"), str)
            and d["username"].strip()
            and d["key"].strip()
        ):
            return {"username": d["username"].strip(), "key": d["key"].strip()}
    except (ValueError, TypeError):
        pass
    return None


def _installed_kaggle_version() -> str:
    try:
        import importlib.metadata  # noqa: PLC0415
        return importlib.metadata.version("kaggle")
    except Exception:
        return "unknown"


def _username_from_kernels(kernels) -> str | None:
    """Extract the username from the first item in a kernels_list response."""
    if not kernels:
        return None
    k = kernels[0]
    ref = getattr(k, "ref", None)
    if ref is None and isinstance(k, dict):
        ref = k.get("ref")
    if ref and "/" in str(ref):
        return str(ref).split("/")[0]
    return None


def check_auth() -> dict[str, Any]:
    """Return an auth-status dict suitable for the /render/kaggle/auth response.

    Success: {"found": True, "method": "...", "username": "...", "kaggle_version": "..."}
    Failure: {"found": False, "method": None, "instructions": "...", "kaggle_version": "..."}
    """
    kaggle_version = _installed_kaggle_version()

    # 1. KAGGLE_API_TOKEN env var
    token_env = os.environ.get("KAGGLE_API_TOKEN", "").strip()
    if token_env:
        creds = _parse_cred_json(token_env)
        if creds:
            # Legacy JSON format — no network call needed.
            return {
                "found": True,
                "method": "KAGGLE_API_TOKEN env var",
                "username": creds["username"],
                "kaggle_version": kaggle_version,
            }

        # Plain new-style token — verify with one harmless real API call.
        try:
            import kaggle  # noqa: PLC0415
            # KAGGLE_API_TOKEN stays in env; kaggle 1.6+ reads it natively.
            kaggle.api.authenticate()
            kernels = kaggle.api.kernels_list(mine=True, page_size=1)
            username = (
                _username_from_kernels(kernels)
                or os.environ.get("KAGGLE_USERNAME", "").strip()
                or None
            )
            return {
                "found": True,
                "method": "KAGGLE_API_TOKEN env var (new-style token)",
                "username": username or "(unknown — set KAGGLE_USERNAME env var to show it)",
                "kaggle_version": kaggle_version,
            }
        except Exception as exc:
            return {
                "found": False,
                "method": None,
                "kaggle_version": kaggle_version,
                "instructions": (
                    f"KAGGLE_API_TOKEN is set but authentication failed: {exc}. "
                    "Download a fresh token: kaggle.com → (avatar) → Settings → API → Create New Token."
                ),
            }

    # 2. File-based credentials
    for cred_path, label in (
        (Path.home() / ".kaggle" / "access_token", "~/.kaggle/access_token"),
        (Path.home() / ".kaggle" / "kaggle.json", "~/.kaggle/kaggle.json (legacy)"),
    ):
        if cred_path.is_file():
            try:
                raw = cred_path.read_text(encoding="utf-8").strip()
                creds = _parse_cred_json(raw)
                if creds:
                    return {
                        "found": True,
                        "method": label,
                        "username": creds["username"],
                        "kaggle_version": kaggle_version,
                    }
                if raw:
                    return {
                        "found": True,
                        "method": f"{label} (new-style token)",
                        "username": os.environ.get("KAGGLE_USERNAME", "").strip()
                            or "(unknown — set KAGGLE_USERNAME env var to show it)",
                        "kaggle_version": kaggle_version,
                    }
            except OSError:
                pass

    return {
        "found": False,
        "method": None,
        "kaggle_version": kaggle_version,
        "instructions": (
            "No Kaggle credentials found. Set KAGGLE_API_TOKEN to your token from "
            "kaggle.com → (avatar) → Settings → API → Create New Token.\n"
            "Windows (PowerShell): $env:KAGGLE_API_TOKEN = 'your-token-here'\n"
            "Or save your token to %USERPROFILE%\\.kaggle\\kaggle.json"
        ),
    }


def _load_credentials() -> tuple[str, str]:
    """Return (username, key) for legacy JSON credentials, or raise ValueError.

    Only handles JSON-format credentials; for plain tokens use _get_api() directly.
    """
    token_env = os.environ.get("KAGGLE_API_TOKEN", "").strip()
    if token_env:
        creds = _parse_cred_json(token_env)
        if creds:
            return creds["username"], creds["key"]
        # Plain token — cannot extract a username/key pair from it.
        raise ValueError(
            "KAGGLE_API_TOKEN is a new-style plain token; use _get_api() directly."
        )

    for cred_path in (
        Path.home() / ".kaggle" / "access_token",
        Path.home() / ".kaggle" / "kaggle.json",
    ):
        if cred_path.is_file():
            try:
                creds = _parse_cred_json(cred_path.read_text(encoding="utf-8"))
                if creds:
                    return creds["username"], creds["key"]
            except OSError:
                pass

    raise ValueError(
        "No Kaggle credentials. Set KAGGLE_API_TOKEN or save kaggle.json to ~/.kaggle/."
    )


def _get_api():
    """Return (api, username) authenticated and ready for Kaggle API calls."""
    token_env = os.environ.get("KAGGLE_API_TOKEN", "").strip()

    if token_env and _parse_cred_json(token_env) is None:
        # Plain new-style token — kaggle 1.6+ reads KAGGLE_API_TOKEN natively.
        # Keep it in env; remove legacy vars to avoid auth confusion.
        os.environ.pop("KAGGLE_KEY", None)
        import kaggle  # noqa: PLC0415
        kaggle.api.authenticate()
        # Discover username for kernel_ref; fall back to KAGGLE_USERNAME env var.
        username = os.environ.get("KAGGLE_USERNAME", "").strip()
        if not username:
            try:
                kernels = kaggle.api.kernels_list(mine=True, page_size=1)
                username = _username_from_kernels(kernels) or ""
            except Exception:
                pass
        return kaggle.api, username

    # Legacy JSON credentials path.
    username, key = _load_credentials()
    os.environ["KAGGLE_USERNAME"] = username
    os.environ["KAGGLE_KEY"] = key
    os.environ.pop("KAGGLE_API_TOKEN", None)
    import kaggle  # noqa: PLC0415
    kaggle.api.authenticate()
    return kaggle.api, username


# ---------------------------------------------------------------------------
# Kernel push
# ---------------------------------------------------------------------------


def _check_output_freshness(zip_path: Path, pushed_at_iso: str) -> None:
    """Raise StaleOutputError if the zip's newest entry predates the push.

    Assumes zip entry timestamps are UTC (standard on Linux/Kaggle). Allows
    2 minutes of clock-drift grace so a push at T and a Kaggle clock slightly
    behind T still passes when the output was genuinely produced after T.
    """
    try:
        push_ts = datetime.fromisoformat(pushed_at_iso.replace("Z", "+00:00"))
    except ValueError:
        return  # unparseable timestamp — skip the check rather than block

    max_entry_dt: datetime | None = None
    with zipfile.ZipFile(zip_path) as zf:
        for info in zf.infolist():
            if info.date_time[0] < 1980:
                continue  # dummy/unset timestamp
            dt = datetime(*info.date_time, tzinfo=timezone.utc)
            if max_entry_dt is None or dt > max_entry_dt:
                max_entry_dt = dt

    if max_entry_dt is None:
        return  # no datable entries — skip

    # 2-minute grace for Kaggle/laptop clock skew and queue startup time.
    if max_entry_dt < push_ts - timedelta(minutes=2):
        raise StaleOutputError(
            "blocked: output is from an older run — "
            "the newest file in the zip predates this render push "
            f"({max_entry_dt.strftime('%H:%M:%S')} UTC vs push at "
            f"{push_ts.strftime('%H:%M:%S')} UTC). "
            "Wait for the new render to complete before importing."
        )


def push_kernel(package_zip_bytes: bytes, title: str, shot_count: int) -> tuple[str, str]:
    """Build a kernel folder from the render package zip and push it to Kaggle.

    Returns (kernel_ref, pushed_at_iso) where pushed_at_iso is a UTC ISO-8601
    timestamp recorded just before the push call. Use pushed_at_iso with
    fetch_output() to detect stale output from earlier runs.
    Raises ValueError with a user-facing message on failure.
    """
    pushed_at = datetime.now(tz=timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")
    api, username = _get_api()
    kernel_ref = f"{username}/{KERNEL_SLUG}"

    with tempfile.TemporaryDirectory() as tmp:
        folder = Path(tmp)

        with zipfile.ZipFile(io.BytesIO(package_zip_bytes)) as zf:
            for name in ("render_shots_notebook.ipynb", "render_shots.py"):
                if name in zf.namelist():
                    (folder / name).write_bytes(zf.read(name))

        if not (folder / "render_shots_notebook.ipynb").is_file():
            raise ValueError(
                "The render package zip does not contain render_shots_notebook.ipynb."
            )

        metadata = {
            "id": kernel_ref,
            "title": KERNEL_SLUG,
            "code_file": "render_shots_notebook.ipynb",
            "language": "python",
            "kernel_type": "notebook",
            "is_private": True,
            "enable_gpu": True,
            "enable_internet": True,
            "dataset_sources": [],
            "competition_sources": [],
            "kernel_sources": [],
        }
        (folder / "kernel-metadata.json").write_text(
            json.dumps(metadata, indent=2), encoding="utf-8"
        )

        try:
            api.kernels_push(str(folder))
        except Exception as exc:
            msg = str(exc)
            # Surface common Kaggle refusal reasons clearly.
            if "phone" in msg.lower() or "verify" in msg.lower():
                raise ValueError(
                    "Kaggle requires phone verification to use the GPU. "
                    "Go to kaggle.com → Settings → Phone Verification."
                ) from None
            if "quota" in msg.lower() or "limit" in msg.lower():
                raise ValueError(
                    f"Kaggle quota exceeded: {msg}. Wait until your weekly GPU hours reset."
                ) from None
            if "forbidden" in msg.lower() or "403" in msg:
                raise ValueError(
                    f"Kaggle refused the push (403). Check your API key is current: {msg}"
                ) from None
            raise ValueError(f"Kaggle push failed: {msg}") from None

    return kernel_ref, pushed_at


# ---------------------------------------------------------------------------
# Status
# ---------------------------------------------------------------------------

# Map raw Kaggle status strings to our four canonical values.
_STATUS_MAP: dict[str, str] = {
    "complete": "complete",
    "succeeded": "complete",
    "error": "error",
    "failed": "error",
    "cancelacknowledged": "error",
    "cancelrequested": "error",
    "running": "running",
    "queued": "queued",
    "starting": "queued",
}


def _map_status(raw: str) -> str:
    return _STATUS_MAP.get(raw.lower(), "queued")


def _extract_field(response: Any, *names: str, default: str = "") -> str:
    if isinstance(response, dict):
        for name in names:
            val = response.get(name) or response.get(
                name.replace("_", "").lower()
            )
            if val is not None:
                return str(val)
        return default
    for name in names:
        for variant in (name, name.replace("_", ""), _camel(name)):
            val = getattr(response, variant, None)
            if val is not None:
                return str(val)
    return default


def _camel(snake: str) -> str:
    parts = snake.split("_")
    return parts[0] + "".join(p.capitalize() for p in parts[1:])


def _status_str(val: Any) -> str:
    """Convert a KernelWorkerStatus enum (or plain string) to a lowercase string."""
    if hasattr(val, "name"):
        # kaggle 1.8+ returns an enum; use its member name e.g. QUEUED → "queued"
        return val.name.lower()
    return str(val).lower()


def get_status(kernel_ref: str) -> dict[str, Any]:
    """Return {"status": "...", "message": "...", "shots_done": N|None, "shots_total": N|None}.

    status is one of: queued, running, complete, error.
    shots_done/total are None because Kaggle's status API does not expose real-time logs.
    """
    if "/" not in kernel_ref:
        return {
            "status": "error",
            "message": f"Invalid kernel_ref format: {kernel_ref!r}. Expected username/slug.",
            "shots_done": None,
            "shots_total": None,
        }

    try:
        api, _ = _get_api()
        # kaggle 1.8.4: kernels_status(kernel) where kernel is "username/slug"
        response = api.kernels_status(kernel_ref)
    except Exception as exc:
        return {
            "status": "error",
            "message": str(exc),
            "shots_done": None,
            "shots_total": None,
        }

    raw_status = _status_str(
        getattr(response, "status", None) or _extract_field(
            response, "render_status", "renderStatus", default="queued"
        )
    )
    mapped = _map_status(raw_status)
    failure = _extract_field(response, "failure_message", "failureMessage", "error_message")

    # Translate common Kaggle quota/hardware errors to plain English.
    message = failure
    if mapped == "error" and failure:
        lf = failure.lower()
        if "gpu" in lf and ("unavailable" in lf or "not available" in lf):
            message = "No GPU available. Enable GPU T4 in the notebook settings and try again."
        elif "phone" in lf or "verify" in lf:
            message = "Kaggle requires phone verification for GPU. Go to Settings → Phone Verification."
        elif "quota" in lf or "exceeded" in lf:
            message = f"Kaggle GPU quota exceeded: {failure}"

    return {
        "status": mapped,
        "message": message,
        "shots_done": None,
        "shots_total": None,
    }


# ---------------------------------------------------------------------------
# Fetch output
# ---------------------------------------------------------------------------


def fetch_output(
    kernel_ref: str,
    dest_dir: Path,
    pushed_at: str | None = None,
) -> Path:
    """Download the kernel output zip file into dest_dir and return its path.

    If pushed_at (UTC ISO-8601) is supplied, the zip's newest entry timestamp is
    compared against it. Raise StaleOutputError when the output predates the push
    by more than 2 minutes (clock-drift grace).
    Raises ValueError with a user-facing message if the kernel has no zip output.
    """
    api, _ = _get_api()

    with tempfile.TemporaryDirectory() as tmp:
        try:
            api.kernels_output(kernel=kernel_ref, path=tmp, quiet=True, force=True)
        except Exception as exc:
            raise ValueError(f"Could not download Kaggle output: {exc}") from None

        # The output directory contains the downloaded files.
        tmp_path = Path(tmp)
        # Copy render_log.txt alongside the zip for the caller to surface.
        log_src = tmp_path / "render_log.txt"
        if log_src.exists():
            shutil.copy2(log_src, dest_dir / "render_log.txt")

        for candidate in sorted(tmp_path.iterdir()):
            if candidate.suffix.lower() == ".zip":
                dest = dest_dir / candidate.name
                dest.parent.mkdir(parents=True, exist_ok=True)
                shutil.copy2(candidate, dest)
                if pushed_at:
                    _check_output_freshness(dest, pushed_at)
                return dest

    raise ValueError(
        f"No .zip file found in Kaggle output for {kernel_ref!r}. "
        "Make sure the render finished and produced movie_studio_render_output.zip."
    )


def fetch_log(kernel_ref: str) -> list[str]:
    """Download kernel output and return last 30 lines of render_log.txt.

    Returns an empty list if the log file is unavailable or any error occurs.
    Used for best-effort log display after a render completes or errors.
    """
    try:
        api, _ = _get_api()
    except Exception:
        return []
    with tempfile.TemporaryDirectory() as tmp:
        try:
            api.kernels_output(kernel=kernel_ref, path=tmp, quiet=True, force=True)
        except Exception:
            return []
        log_file = Path(tmp) / "render_log.txt"
        if not log_file.exists():
            return []
        lines = log_file.read_text(encoding="utf-8", errors="replace").splitlines()
        return lines[-30:]


# ---------------------------------------------------------------------------
# Local import (file already downloaded from Kaggle Output panel)
# ---------------------------------------------------------------------------

OUTPUT_ZIP_NAME = "movie_studio_render_output.zip"
_CLOCK_GRACE = timedelta(minutes=2)


def find_local_output(
    pushed_at_iso: str,
    package_id: str | None = None,
    extra_dirs: list[Path] | None = None,
) -> Path:
    """Find the newest ``movie_studio_render_output.zip`` the user downloaded.

    Search order: ``~/Downloads`` then every dir in *extra_dirs*.
    Only files whose mtime is at or after *pushed_at* (minus clock-grace) are
    considered — older files raise :class:`StaleOutputError`.
    If *package_id* is supplied the zip's manifest is opened and its
    ``package_id`` must match, otherwise :class:`ValueError` is raised.
    Raises :class:`FileNotFoundError` when nothing matching is found.
    """
    pushed_at = datetime.fromisoformat(pushed_at_iso.replace("Z", "+00:00"))
    cutoff = pushed_at - _CLOCK_GRACE

    search_dirs: list[Path] = []
    downloads = Path.home() / "Downloads"
    if downloads.is_dir():
        search_dirs.append(downloads)
    if extra_dirs:
        search_dirs.extend(d for d in extra_dirs if isinstance(d, Path) and d.is_dir())

    candidates: list[tuple[datetime, Path]] = []
    for d in search_dirs:
        try:
            entries = list(d.iterdir())
        except OSError:
            continue
        for f in entries:
            if f.name == OUTPUT_ZIP_NAME and f.is_file():
                mtime = datetime.fromtimestamp(f.stat().st_mtime, tz=timezone.utc)
                if mtime >= cutoff:
                    candidates.append((mtime, f))

    if not candidates:
        raise FileNotFoundError(
            f"No {OUTPUT_ZIP_NAME!r} found in the Downloads folder that was created after "
            f"the render started ({pushed_at.strftime('%H:%M')} UTC). "
            "Download it from the Kaggle Output panel first, then click Import again."
        )

    candidates.sort(key=lambda x: x[0], reverse=True)
    zip_path = candidates[0][1]

    if package_id:
        try:
            with zipfile.ZipFile(zip_path) as zf:
                if "manifest.json" not in zf.namelist():
                    raise ValueError(
                        "blocked: cannot verify this zip belongs to the current run "
                        "(no manifest.json inside). "
                        "Download from the Kaggle Output panel after this run completes."
                    )
                manifest = json.loads(zf.read("manifest.json"))
                zip_pkg = manifest.get("package_id")
                if not zip_pkg:
                    raise ValueError(
                        "blocked: zip manifest has no package_id — "
                        "cannot confirm it belongs to this run."
                    )
                if zip_pkg != package_id:
                    raise ValueError(
                        f"blocked: this zip belongs to a different run "
                        f"(package …{zip_pkg[-8:]} vs expected …{package_id[-8:]}). "
                        "Make sure you downloaded the right output file."
                    )
        except zipfile.BadZipFile:
            raise ValueError(
                "The zip file appears to be corrupt or incomplete. "
                "Try downloading it from Kaggle again."
            )

    return zip_path
