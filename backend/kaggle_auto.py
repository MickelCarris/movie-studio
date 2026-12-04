"""Kaggle automation for Movie Studio cloud render.

New-token auth priority (checked in order):
1. KAGGLE_API_TOKEN env var – JSON {"username":"...","key":"..."}
2. ~/.kaggle/access_token file  – same JSON format (new token file name)
3. Legacy ~/.kaggle/kaggle.json – same JSON format

Requires the `kaggle` package (>=1.5.12). The package natively reads
KAGGLE_API_TOKEN in version 1.6+, but this module parses it for all versions
by setting KAGGLE_USERNAME / KAGGLE_KEY before calling api.authenticate().

NEVER log the key or include it in request.json.
"""

from __future__ import annotations

import io
import json
import os
import shutil
import tempfile
import zipfile
from pathlib import Path
from typing import Any

KERNEL_SLUG = "movie-studio-render"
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


def check_auth() -> dict[str, Any]:
    """Return an auth-status dict suitable for the /render/kaggle/auth response.

    Success: {"found": True, "method": "...", "username": "...", "kaggle_version": "..."}
    Failure: {"found": False, "method": None, "instructions": "...", "kaggle_version": "..."}
    """
    kaggle_version = _installed_kaggle_version()

    # 1. KAGGLE_API_TOKEN env var (new token style)
    token_env = os.environ.get("KAGGLE_API_TOKEN", "").strip()
    if token_env:
        creds = _parse_cred_json(token_env)
        if creds:
            return {
                "found": True,
                "method": "KAGGLE_API_TOKEN env var",
                "username": creds["username"],
                "kaggle_version": kaggle_version,
            }
        return {
            "found": False,
            "method": None,
            "kaggle_version": kaggle_version,
            "instructions": (
                "KAGGLE_API_TOKEN is set but is not valid Kaggle JSON. "
                'It must look like {"username":"you","key":"abc123..."}. '
                "Download a fresh token: kaggle.com → (avatar) → Settings → API → Create New Token."
            ),
        }

    # 2. ~/.kaggle/access_token (new file name, same JSON format)
    for cred_path, label in (
        (Path.home() / ".kaggle" / "access_token", "~/.kaggle/access_token"),
        (Path.home() / ".kaggle" / "kaggle.json", "~/.kaggle/kaggle.json (legacy)"),
    ):
        if cred_path.is_file():
            try:
                creds = _parse_cred_json(cred_path.read_text(encoding="utf-8"))
                if creds:
                    return {
                        "found": True,
                        "method": label,
                        "username": creds["username"],
                        "kaggle_version": kaggle_version,
                    }
            except OSError:
                pass

    return {
        "found": False,
        "method": None,
        "kaggle_version": kaggle_version,
        "instructions": (
            "No Kaggle credentials found. Set up in one of these ways:\n"
            "Option A (recommended): set the KAGGLE_API_TOKEN environment variable:\n"
            "  Windows (PowerShell): $env:KAGGLE_API_TOKEN = "
            "'{\"username\":\"you\",\"key\":\"abc123...\"}'\n"
            "Option B: save your kaggle.json to %USERPROFILE%\\.kaggle\\kaggle.json\n"
            "Download kaggle.json: kaggle.com → (avatar) → Settings → API → Create New Token"
        ),
    }


def _load_credentials() -> tuple[str, str]:
    """Return (username, key) from first available auth source, or raise ValueError."""
    token_env = os.environ.get("KAGGLE_API_TOKEN", "").strip()
    if token_env:
        creds = _parse_cred_json(token_env)
        if creds:
            return creds["username"], creds["key"]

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
    """Return (api, username) with env vars set for the kaggle package."""
    username, key = _load_credentials()
    # Set the env vars the kaggle package reads in all versions.
    # Clear KAGGLE_API_TOKEN so older package versions don't misparse it.
    os.environ["KAGGLE_USERNAME"] = username
    os.environ["KAGGLE_KEY"] = key
    os.environ.pop("KAGGLE_API_TOKEN", None)

    import kaggle  # noqa: PLC0415
    kaggle.api.authenticate()
    return kaggle.api, username


# ---------------------------------------------------------------------------
# Kernel push
# ---------------------------------------------------------------------------


def push_kernel(package_zip_bytes: bytes, title: str, shot_count: int) -> str:
    """Build a kernel folder from the render package zip and push it to Kaggle.

    Returns the kernel_ref string (e.g. "username/movie-studio-render").
    Raises ValueError with a user-facing message on failure.
    """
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

    return kernel_ref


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


def get_status(kernel_ref: str) -> dict[str, Any]:
    """Return {"status": "...", "message": "...", "shots_done": N|None, "shots_total": N|None}.

    status is one of: queued, running, complete, error.
    shots_done/total are None because Kaggle's status API does not expose real-time logs.
    """
    parts = kernel_ref.split("/", 1)
    if len(parts) != 2:
        return {
            "status": "error",
            "message": f"Invalid kernel_ref format: {kernel_ref!r}. Expected username/slug.",
            "shots_done": None,
            "shots_total": None,
        }
    username, slug = parts

    try:
        api, _ = _get_api()
        # Try kernel_status (1.5.x) then kernels_status (some versions).
        response = None
        for method_name in ("kernel_status", "kernels_status"):
            fn = getattr(api, method_name, None)
            if fn is not None:
                response = fn(user_name=username, kernel_slug=slug)
                break
        if response is None:
            raise AttributeError("kaggle api has no kernel_status or kernels_status method")
    except Exception as exc:
        return {
            "status": "error",
            "message": str(exc),
            "shots_done": None,
            "shots_total": None,
        }

    raw_status = _extract_field(
        response, "status", "render_status", "renderStatus", default="queued"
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


def fetch_output(kernel_ref: str, dest_dir: Path) -> Path:
    """Download the kernel output zip file into dest_dir and return its path.

    Raises ValueError with a user-facing message if the kernel has no zip output.
    """
    api, _ = _get_api()

    with tempfile.TemporaryDirectory() as tmp:
        try:
            api.kernels_output(kernel=kernel_ref, path=tmp, quiet=True, force=True)
        except Exception as exc:
            raise ValueError(f"Could not download Kaggle output: {exc}") from None

        # The output directory contains the downloaded files.
        for candidate in sorted(Path(tmp).iterdir()):
            if candidate.suffix.lower() == ".zip":
                dest = dest_dir / candidate.name
                dest.parent.mkdir(parents=True, exist_ok=True)
                shutil.copy2(candidate, dest)
                return dest

    raise ValueError(
        f"No .zip file found in Kaggle output for {kernel_ref!r}. "
        "Make sure the render finished and produced movie_studio_render_output.zip."
    )
