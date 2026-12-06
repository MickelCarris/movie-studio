"""Free Cloud Render on Kaggle: shot list -> render package -> import shots.

Flow:
1. The app sends its shot list; build_package() returns a zip with a single
   self-contained script (render_shots.py) that has the shots embedded.
2. The user runs that script on Kaggle with the free T4 GPU (paste it into a
   notebook, or push it with the Kaggle CLI). It renders each shot with the
   open Wan2.1 1.3B text-to-video model and writes
   /kaggle/working/movie_studio_render_output.zip.
3. The user downloads that zip and imports it; read_render_zip() checks it
   strictly before any shot reaches the media library.

No paid service and no API key are needed (a free Kaggle account with phone
verification is needed for GPU and internet in notebooks).
"""

from __future__ import annotations

import io
import json
import re
import shutil
import uuid
import zipfile
from datetime import datetime, timezone
from pathlib import Path
from typing import Any

from pydantic import BaseModel, Field

RENDER_FORMAT = "movie-studio-render/1"
OUTPUT_ZIP_NAME = "movie_studio_render_output.zip"
DEFAULT_MODEL_ID = "Wan-AI/Wan2.1-T2V-1.3B-Diffusers"
MAX_RENDER_SHOTS = 30
MAX_SHOT_FILE_BYTES = 250_000_000
MAX_TOTAL_IMPORT_BYTES = 2_000_000_000
SHOT_FILE_PATTERN = re.compile(r"^shots/shot_(\d{3})\.mp4$")

# Style presets: each maps to (style_text, negative_prompt).
STYLE_PRESETS: dict[str, tuple[str, str]] = {
    "animated": (
        "2D animation, cel-shaded, vibrant colors, smooth motion, studio quality, "
        "expressive characters, warm lighting",
        "realistic, photographic, live action, blurry, low quality, artifacts, "
        "watermark, text, subtitles, extra limbs",
    ),
    "realistic": (
        "cinematic, photorealistic, natural light, sharp detail, 4K, "
        "professional cinematography, filmic",
        "blurry, low quality, distorted face, extra limbs, watermark, text, "
        "subtitles, jpeg artifacts, static frame, animated, cartoon",
    ),
}


class RenderShot(BaseModel):
    number: int = Field(ge=1, le=999)
    description: str = Field(min_length=1, max_length=2000)
    scene: str = ""
    camera: str = ""
    duration_seconds: float = Field(default=4, gt=0, le=30)
    characters: list[str] = Field(default_factory=list)


class RenderSettings(BaseModel):
    """Defaults chosen to fit the free Kaggle T4 (16 GB, no bf16)."""

    model_id: str = DEFAULT_MODEL_ID
    width: int = Field(default=832, ge=256, le=1280)
    height: int = Field(default=480, ge=256, le=720)
    fps: int = Field(default=16, ge=8, le=30)
    steps: int = Field(default=30, ge=4, le=60)
    guidance: float = Field(default=5.0, ge=1, le=15)
    max_seconds_per_shot: float = Field(default=5, gt=0, le=10)
    seed: int = 42
    # style_preset controls style and negative_prompt unless those are set explicitly.
    # "animated" (default) generates cel-shaded animation; "realistic" generates
    # live-action-style video.
    style_preset: str = Field(default="animated", max_length=40)
    style: str = Field(default="", max_length=300)
    negative_prompt: str = Field(default="", max_length=500)
    # Stop starting new shots after this many minutes (Kaggle sessions end
    # at 12 hours); already finished shots are still packaged.
    time_budget_minutes: int = Field(default=600, ge=10, le=700)


class RenderPackageRequest(BaseModel):
    title: str = Field(default="Untitled Movie", max_length=200)
    shots: list[RenderShot] = Field(min_length=1, max_length=MAX_RENDER_SHOTS)
    settings: RenderSettings = Field(default_factory=RenderSettings)
    # Character sheets keyed by character name; prepended to their shot prompts.
    character_sheets: dict[str, str] = Field(default_factory=dict)


class RenderImportError(Exception):
    """A user-facing reason why a render zip was rejected."""


def slugify(text: str, fallback: str = "movie") -> str:
    slug = re.sub(r"[^a-z0-9]+", "-", text.lower()).strip("-")
    return slug[:40] or fallback


def character_sheet(profile: dict[str, Any]) -> str:
    """Compact one-line character description for shot prompts.

    Takes a CharacterProfile-shaped dict (name, age, genderPresentation,
    storyRole, appearance, clothing, hairstyle, personality, voiceDescription).
    Returns the same compact text the Flutter CharacterProfile.characterSheet
    getter produces, so render prompts stay consistent with the app.
    """
    name = (profile.get("name") or "").strip()
    age = (profile.get("age") or "").strip()
    gender = (profile.get("genderPresentation") or "").strip()
    role = (profile.get("storyRole") or "").strip()
    appearance = (profile.get("appearance") or "").strip()
    clothing = (profile.get("clothing") or "").strip()
    hairstyle = (profile.get("hairstyle") or "").strip()
    personality = (profile.get("personality") or "").strip()
    voice = (profile.get("voiceDescription") or "").strip()

    parts = [f"{name} ({age}, {gender})" if name else ""]
    if role:
        parts.append(role)
    if appearance:
        parts.append(f"Appearance: {appearance}")
    if clothing:
        parts.append(f"Outfit: {clothing}")
    if hairstyle:
        parts.append(f"Hair: {hairstyle}")
    if personality:
        parts.append(f"Personality: {personality}")
    if voice:
        parts.append(f"Voice: {voice}")
    return ". ".join(p for p in parts if p)


# --------------------------------------------------------------------------
# The script that runs on Kaggle
# --------------------------------------------------------------------------

RENDER_SCRIPT_TEMPLATE = r'''"""Movie Studio - Kaggle Cloud Render script (generated by Movie Studio).

How to run (free):
  1. kaggle.com -> Create -> New Notebook.
  2. Settings (right panel): Accelerator = GPU T4 x1, Internet = On.
     (Needs a phone-verified Kaggle account.)
  3. Paste this whole file into one cell and run it.
     To test quickly without the GPU model, first run with DRY_RUN = True.
  4. When it finishes, download movie_studio_render_output.zip from the
     Output panel (/kaggle/working) and import it in Movie Studio.
If the session stops early, run it again: finished shots are kept and skipped.
"""

import json
import os
import subprocess
import sys
import time
import traceback
import zipfile

PACKAGE = json.loads(__PACKAGE_JSON__)
DRY_RUN = os.environ.get("MOVIE_STUDIO_DRY_RUN", "0") == "1" or "--dry-run" in sys.argv
# DRY_RUN = True   # <- uncomment to test the round trip without the GPU model

SETTINGS = PACKAGE["settings"]
WORK = "/kaggle/working" if os.path.isdir("/kaggle/working") else os.path.abspath("render_output")
SHOT_DIR = os.path.join(WORK, "shots")
OUTPUT_ZIP = os.path.join(WORK, "__OUTPUT_ZIP_NAME__")
LOG_FILE = os.path.join(WORK, "render_log.txt")
# Keep model weights out of /kaggle/working (20 GB limit).
os.environ.setdefault("HF_HOME", "/kaggle/temp")
NEGATIVE = SETTINGS.get("negative_prompt") or (
    "blurry, low quality, distorted face, extra limbs, watermark, text, "
    "subtitles, jpeg artifacts, static frame"
)


def log(message):
    line = time.strftime("[%H:%M:%S] ") + message
    print(line, flush=True)
    try:
        with open(LOG_FILE, "a", encoding="utf-8") as _lf:
            _lf.write(line + "\n")
    except OSError:
        pass


def pip_install(*packages):
    subprocess.check_call([sys.executable, "-m", "pip", "install", "-q", *packages])


def frames_for(seconds):
    # Wan needs 4k+1 frames; keep shots short so a T4 finishes in time.
    seconds = min(float(seconds), float(SETTINGS["max_seconds_per_shot"]))
    n = int(round(seconds * SETTINGS["fps"]))
    n = max(17, min(81, n))
    return ((n - 1) // 4) * 4 + 1


def prompt_for(shot):
    parts = []
    # Prepend the character sheet for each named character (Stage B).
    character_sheets = PACKAGE.get("character_sheets", {})
    for char_name in shot.get("characters", []):
        sheet = character_sheets.get(char_name)
        if sheet:
            parts.append(f"Character {char_name}: {sheet}")
    parts.append(shot["description"].strip().rstrip("."))
    if shot.get("camera"):
        parts.append(shot["camera"] + " shot")
    if shot.get("scene"):
        parts.append("scene: " + shot["scene"])
    if shot.get("characters"):
        parts.append("featuring " + ", ".join(shot["characters"]))
    if SETTINGS.get("style"):
        parts.append(SETTINGS["style"])
    return ". ".join(parts)


def shot_path(shot):
    return os.path.join(SHOT_DIR, "shot_%03d.mp4" % shot["number"])


def render_dry_run(shots):
    pip_install("imageio[ffmpeg]")
    import imageio_ffmpeg
    ffmpeg = imageio_ffmpeg.get_ffmpeg_exe()
    results = []
    for shot in shots:
        path = shot_path(shot)
        seconds = (frames_for(shot["duration_seconds"]) - 1) / SETTINGS["fps"]
        if not os.path.exists(path):
            subprocess.check_call([
                ffmpeg, "-y", "-loglevel", "error",
                "-f", "lavfi", "-i",
                "testsrc2=s=%dx%d:r=%d:d=%.3f" % (SETTINGS["width"], SETTINGS["height"], SETTINGS["fps"], seconds),
                "-c:v", "libx264", "-pix_fmt", "yuv420p", path,
            ])
        log("dry run: shot %d placeholder ready" % shot["number"])
        results.append({"seconds": seconds})
    return results


def render_with_model(shots):
    import torch
    if not torch.cuda.is_available():
        raise SystemExit("No GPU found. In the notebook settings choose Accelerator: GPU T4 x1, then run again.")
    pip_install("diffusers>=0.33", "transformers", "accelerate", "ftfy", "sentencepiece", "imageio[ffmpeg]")
    import numpy as np
    from diffusers import AutoencoderKLWan, WanPipeline
    from diffusers.utils import export_to_video

    log("loading model " + SETTINGS["model_id"] + " (first time downloads ~15 GB) ...")
    # T4 has no bfloat16: transformer in float16, VAE in float32 for stability.
    vae = AutoencoderKLWan.from_pretrained(SETTINGS["model_id"], subfolder="vae", torch_dtype=torch.float32)
    pipe = WanPipeline.from_pretrained(SETTINGS["model_id"], vae=vae, torch_dtype=torch.float16)
    pipe.enable_model_cpu_offload()
    try:
        pipe.vae.enable_tiling()
    except Exception:
        pass

    started = time.time()
    budget = SETTINGS["time_budget_minutes"] * 60
    results = []
    for shot in shots:
        path = shot_path(shot)
        frames = frames_for(shot["duration_seconds"])
        if os.path.exists(path):
            log("shot %d already rendered, skipping" % shot["number"])
            results.append({"seconds": (frames - 1) / SETTINGS["fps"]})
            continue
        if time.time() - started > budget:
            log("time budget reached; packaging the shots finished so far")
            results.append(None)
            continue
        log("rendering shot %d/%d (%d frames): %s" % (shot["number"], len(shots), frames, prompt_for(shot)[:90]))
        generator = torch.Generator("cpu").manual_seed(int(SETTINGS["seed"]) + shot["number"])
        output = pipe(
            prompt=prompt_for(shot),
            negative_prompt=NEGATIVE,
            height=SETTINGS["height"],
            width=SETTINGS["width"],
            num_frames=frames,
            guidance_scale=SETTINGS["guidance"],
            num_inference_steps=SETTINGS["steps"],
            generator=generator,
        ).frames[0]
        array = np.asarray(output, dtype="float32")
        warning = None
        if not np.isfinite(array).all() or float(np.nanmax(array)) < 0.02:
            warning = "frames look black or invalid (fp16 issue); try fewer steps or another seed"
        export_to_video(output, path, fps=SETTINGS["fps"])
        results.append({"seconds": (frames - 1) / SETTINGS["fps"], "warning": warning})
        torch.cuda.empty_cache()
    return results


def main():
    os.makedirs(SHOT_DIR, exist_ok=True)
    shots = PACKAGE["shots"]
    log("%d shots, %s" % (len(shots), "DRY RUN (placeholders)" if DRY_RUN else "model render"))
    results = render_dry_run(shots) if DRY_RUN else render_with_model(shots)

    manifest = {
        "format": "__RENDER_FORMAT__",
        "package_id": PACKAGE["package_id"],
        "title": PACKAGE["title"],
        "model": "dry-run" if DRY_RUN else SETTINGS["model_id"],
        "dry_run": DRY_RUN,
        "shots": [],
    }
    with zipfile.ZipFile(OUTPUT_ZIP, "w", zipfile.ZIP_STORED) as archive:
        for shot, result in zip(shots, results):
            path = shot_path(shot)
            if result is None or not os.path.exists(path):
                continue
            name = "shots/shot_%03d.mp4" % shot["number"]
            archive.write(path, name)
            entry = {"number": shot["number"], "file": name, "seconds": result["seconds"],
                     "prompt": prompt_for(shot)}
            if result.get("warning"):
                entry["warning"] = result["warning"]
            manifest["shots"].append(entry)
        archive.writestr("manifest.json", json.dumps(manifest, indent=2))
    log("done: %d of %d shots in %s" % (len(manifest["shots"]), len(shots), OUTPUT_ZIP))
    log("Download it from the Output panel and use 'Import rendered shots' in Movie Studio.")


try:
    main()
except Exception as _exc:
    _msg = "RENDER ERROR: " + "".join(traceback.format_exception(type(_exc), _exc, _exc.__traceback__))
    print(_msg, flush=True)
    try:
        with open(LOG_FILE, "a", encoding="utf-8") as _lf:
            _lf.write(_msg)
    except OSError:
        pass
    raise
'''


README_TEMPLATE = """Movie Studio - Kaggle Cloud Render package
===========================================
Title: {title}
Shots: {count} (about {seconds:.0f} seconds of video)
Model: {model}

Option A - Kaggle website (easiest)
  1. Sign in at https://www.kaggle.com (free). Verify your phone number in
     Settings so notebooks can use the GPU and the internet.
  2. Create > New Notebook.
  3. In the right panel: Accelerator = GPU T4 x1, Internet = On.
  4. Open render_shots.py from this package, copy everything, paste it into
     the first cell and press Run. (Optional: first set DRY_RUN = True near
     the top to test the round trip in about a minute.)
  5. Rendering takes several minutes per shot. When it says "done", open the
     Output panel and download movie_studio_render_output.zip.
  6. In Movie Studio: Movie Brain panel > shot list > Import rendered shots,
     and pick that zip. The shots appear in your media library.

Option B - Kaggle command line (optional)
  pip install kaggle, put your kaggle.json token in %USERPROFILE%\\.kaggle,
  edit kernel-metadata.json (replace YOUR_KAGGLE_USERNAME), then in this
  folder run:
      kaggle kernels push -p .
      kaggle kernels status YOUR_KAGGLE_USERNAME/movie-studio-render
      kaggle kernels output YOUR_KAGGLE_USERNAME/movie-studio-render -p output

Free GPU time on Kaggle is limited per week; the script keeps finished
shots, so you can run it again to continue.
"""


def _apply_preset(settings: RenderSettings) -> RenderSettings:
    """Fill style and negative_prompt from the preset when not set explicitly."""
    preset = STYLE_PRESETS.get(settings.style_preset, STYLE_PRESETS["animated"])
    style = settings.style.strip() or preset[0]
    negative = settings.negative_prompt.strip() or preset[1]
    return settings.model_copy(update={"style": style, "negative_prompt": negative})


def _make_notebook(script: str) -> str:
    """Return a Jupyter notebook JSON that runs the render script.

    Cell 1 (preflight): prints Python/torch/CUDA/disk info and fails fast if
    there is no GPU.  Torch is pre-installed on Kaggle; we do not pin or
    reinstall it here.
    Cell 2: the self-contained render script.
    """
    preflight_lines = [
        "# Movie Studio – Kaggle Cloud Render notebook\n",
        "# Run All to render all shots. GPU T4 must be enabled.\n",
        "# If the session stops early, Run All again: finished shots are skipped.\n",
        "import os, sys, shutil\n",
        "\n",
        "# Keep model cache out of /kaggle/working (20 GB limit).\n",
        "os.environ.setdefault('HF_HOME', '/kaggle/temp')\n",
        "\n",
        "print(f'Python {sys.version}')\n",
        "try:\n",
        "    import torch\n",
        "    print(f'torch {torch.__version__}')\n",
        "    if not torch.cuda.is_available():\n",
        "        raise SystemExit(\n",
        "            'PREFLIGHT FAILED: No GPU detected. '\n",
        "            'Enable Accelerator: GPU T4 x1 in Notebook settings and Run All again.'\n",
        "        )\n",
        "    print(f'CUDA {torch.version.cuda}, GPU: {torch.cuda.get_device_name(0)}')\n",
        "    mem_gb = torch.cuda.get_device_properties(0).total_memory / 1e9\n",
        "    print(f'GPU memory: {mem_gb:.1f} GB')\n",
        "except ImportError:\n",
        "    raise SystemExit('PREFLIGHT FAILED: torch is not available.')\n",
        "\n",
        "work = '/kaggle/working' if os.path.isdir('/kaggle/working') else '.'\n",
        "tmp  = '/kaggle/temp'    if os.path.isdir('/kaggle/temp')    else '.'\n",
        "_, _, free_work = shutil.disk_usage(work)\n",
        "_, _, free_tmp  = shutil.disk_usage(tmp)\n",
        "print(f'Disk free: {work} {free_work/1e9:.1f} GB  |  {tmp} {free_tmp/1e9:.1f} GB')\n",
        "print('Preflight OK')\n",
    ]
    notebook = {
        "nbformat": 4,
        "nbformat_minor": 5,
        "metadata": {
            "kernelspec": {"display_name": "Python 3", "language": "python", "name": "python3"},
            "language_info": {"name": "python"},
        },
        "cells": [
            {
                "cell_type": "code",
                "id": "preflight",
                "execution_count": None,
                "metadata": {},
                "outputs": [],
                "source": preflight_lines,
            },
            {
                "cell_type": "code",
                "id": "render",
                "execution_count": None,
                "metadata": {},
                "outputs": [],
                "source": script.splitlines(keepends=True),
            },
        ],
    }
    return json.dumps(notebook, indent=2)


def build_package(request: RenderPackageRequest) -> tuple[str, bytes]:
    """Return (package_id, zip bytes) for a render request."""
    package_id = uuid.uuid4().hex
    shots = sorted(request.shots, key=lambda s: s.number)
    numbers = [s.number for s in shots]
    if len(set(numbers)) != len(numbers):
        raise ValueError("Shot numbers must be unique.")
    settings = _apply_preset(request.settings)
    package = {
        "package_id": package_id,
        "title": request.title,
        "created_at": datetime.now(timezone.utc).isoformat(),
        "settings": settings.model_dump(),
        "shots": [s.model_dump() for s in shots],
        "character_sheets": request.character_sheets,
    }
    script = (
        RENDER_SCRIPT_TEMPLATE.replace("__PACKAGE_JSON__", json.dumps(json.dumps(package)))
        .replace("__OUTPUT_ZIP_NAME__", OUTPUT_ZIP_NAME)
        .replace("__RENDER_FORMAT__", RENDER_FORMAT)
    )
    notebook = _make_notebook(script)
    metadata = {
        "id": "YOUR_KAGGLE_USERNAME/movie-studio-render",
        "title": "movie-studio-render",
        "code_file": "render_shots.py",
        "language": "python",
        "kernel_type": "script",
        "is_private": True,
        "enable_gpu": True,
        "enable_internet": True,
        "dataset_sources": [],
        "competition_sources": [],
        "kernel_sources": [],
    }
    readme = README_TEMPLATE.format(
        title=request.title,
        count=len(shots),
        seconds=sum(min(s.duration_seconds, settings.max_seconds_per_shot) for s in shots),
        model=settings.model_id,
    )
    buffer = io.BytesIO()
    with zipfile.ZipFile(buffer, "w", zipfile.ZIP_DEFLATED) as archive:
        archive.writestr("render_shots.py", script)
        archive.writestr("render_shots_notebook.ipynb", notebook)
        archive.writestr("kernel-metadata.json", json.dumps(metadata, indent=2))
        archive.writestr("shotlist.json", json.dumps(package, indent=2))
        archive.writestr("README.txt", readme)
    return package_id, buffer.getvalue()


# --------------------------------------------------------------------------
# Importing the rendered shots
# --------------------------------------------------------------------------


def read_render_zip(zip_path: Path, extract_dir: Path) -> tuple[dict[str, Any], list[tuple[dict[str, Any], Path]]]:
    """Validate a render output zip and extract its shots into extract_dir.

    Returns (manifest, [(shot_entry, extracted_file)]). Raises
    RenderImportError with a user-facing reason when the zip is unsafe or
    not a Movie Studio render.
    """
    try:
        archive = zipfile.ZipFile(zip_path)
    except (zipfile.BadZipFile, OSError):
        raise RenderImportError("That file isn't a zip. Choose movie_studio_render_output.zip.") from None

    with archive:
        try:
            manifest_info = archive.getinfo("manifest.json")
        except KeyError:
            raise RenderImportError("This zip has no manifest.json, so it isn't a Movie Studio render.") from None
        if manifest_info.file_size > 1_000_000:
            raise RenderImportError("manifest.json is too large.")
        try:
            manifest = json.loads(archive.read(manifest_info).decode("utf-8"))
        except (ValueError, UnicodeDecodeError):
            raise RenderImportError("manifest.json is unreadable.") from None
        if not isinstance(manifest, dict) or manifest.get("format") != RENDER_FORMAT:
            raise RenderImportError("This zip isn't in the Movie Studio render format.")
        entries = manifest.get("shots")
        if not isinstance(entries, list) or not entries:
            raise RenderImportError("The render contains no shots.")
        if len(entries) > MAX_RENDER_SHOTS:
            raise RenderImportError(f"Too many shots (max {MAX_RENDER_SHOTS}).")

        total = 0
        extracted: list[tuple[dict[str, Any], Path]] = []
        seen: set[str] = set()
        extract_dir.mkdir(parents=True, exist_ok=True)
        for entry in entries:
            name = entry.get("file") if isinstance(entry, dict) else None
            # Only exact "shots/shot_NNN.mp4" names: blocks ../ and absolute paths.
            if not isinstance(name, str) or not SHOT_FILE_PATTERN.match(name) or name in seen:
                raise RenderImportError(f"Unexpected file in manifest: {name!r}")
            seen.add(name)
            try:
                info = archive.getinfo(name)
            except KeyError:
                raise RenderImportError(f"{name} is listed but missing from the zip.") from None
            if info.file_size > MAX_SHOT_FILE_BYTES:
                raise RenderImportError(f"{name} is larger than 250 MB.")
            total += info.file_size
            if total > MAX_TOTAL_IMPORT_BYTES:
                raise RenderImportError("The render is larger than 2 GB in total.")
            target = extract_dir / Path(name).name
            with archive.open(info) as source, target.open("wb") as destination:
                # Copy with a hard cap in case the header lies about the size.
                copied = 0
                while chunk := source.read(1024 * 1024):
                    copied += len(chunk)
                    if copied > MAX_SHOT_FILE_BYTES:
                        raise RenderImportError(f"{name} is larger than 250 MB.")
                    destination.write(chunk)
            extracted.append((entry, target))
    return manifest, extracted


def clean_dir(path: Path) -> None:
    shutil.rmtree(path, ignore_errors=True)
