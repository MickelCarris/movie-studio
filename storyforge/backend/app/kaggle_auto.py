"""Kaggle kernel automation for StoryForge AI.

Flow:
1. POST /api/projects/{pid}/kaggle/start
   - Saves render_request.json as a Kaggle dataset
   - Pushes the render notebook as a kernel
   - Returns kernel_ref
2. GET  /api/projects/{pid}/kaggle/status
   - Returns kernel run status (queued / running / complete / error)
3. POST /api/projects/{pid}/kaggle/fetch
   - Downloads rendered clips from kernel output
   - Imports them into the project (scene_001.mp4 etc.)

Requires ~/.kaggle/kaggle.json  (username + key).
"""
import base64
import json
import os
import shutil
import subprocess
import tempfile
import time
import zipfile
from pathlib import Path

NOTEBOOK_PATH = Path(__file__).parent.parent.parent / "kaggle" / "storyforge_render.ipynb"


def _kaggle_creds_ok() -> bool:
    creds = Path.home() / ".kaggle" / "kaggle.json"
    return creds.exists()


def _run(cmd: list[str], cwd=None) -> tuple[int, str, str]:
    r = subprocess.run(cmd, capture_output=True, text=True, cwd=cwd)
    return r.returncode, r.stdout.strip(), r.stderr.strip()


def kaggle_start(pid: str, project_data: dict, project_folder: Path) -> dict:
    """Push render_request + notebook to Kaggle. Returns kernel_ref."""
    if not _kaggle_creds_ok():
        raise RuntimeError("~/.kaggle/kaggle.json not found. Add Kaggle credentials first.")

    # Read kaggle username from creds
    creds = json.loads((Path.home() / ".kaggle" / "kaggle.json").read_text())
    username = creds["username"]

    # 1. Write render_request.json
    rr_path = project_folder / "render_request.json"
    rr_data = {
        "project_id": pid,
        "title": project_data["title"],
        "language": project_data.get("language", "en"),
        "models": {
            "primary": "THUDM/CogVideoX-5b",
            "fallback": "Wan-AI/Wan2.1-T2V-1.3B-Diffusers",
        },
        "scenes": project_data["scenes"],
    }
    rr_path.write_text(json.dumps(rr_data, ensure_ascii=False, indent=2), encoding="utf-8")

    # 2. Create / update Kaggle dataset with render_request.json
    dataset_slug = f"storyforge-{pid[:8].lower()}"
    dataset_id = f"{username}/{dataset_slug}"

    with tempfile.TemporaryDirectory() as tmpdir:
        tmp = Path(tmpdir)
        shutil.copy(rr_path, tmp / "render_request.json")

        # dataset-metadata.json
        meta = {
            "title": f"StoryForge {pid[:8]}",
            "id": dataset_id,
            "licenses": [{"name": "other"}],
        }
        (tmp / "dataset-metadata.json").write_text(json.dumps(meta), encoding="utf-8")

        # Try update first, create if not exists
        code, out, err = _run(["kaggle", "datasets", "version", "-p", str(tmp),
                                "-m", "render_request update", "--dir-mode", "zip"], cwd=tmpdir)
        if code != 0:
            code, out, err = _run(["kaggle", "datasets", "create", "-p", str(tmp),
                                   "--dir-mode", "zip"], cwd=tmpdir)
            if code != 0:
                raise RuntimeError(f"Kaggle dataset upload failed: {err or out}")

    # Give Kaggle a moment to process
    time.sleep(3)

    # 3. Push kernel (notebook)
    kernel_slug = f"storyforge-render-{pid[:8].lower()}"
    kernel_ref = f"{username}/{kernel_slug}"

    with tempfile.TemporaryDirectory() as tmpdir:
        tmp = Path(tmpdir)

        # Copy notebook
        nb_src = NOTEBOOK_PATH
        if not nb_src.exists():
            raise RuntimeError(f"Notebook not found at {nb_src}")
        # Embed the job in the notebook so it doesn't depend on the dataset mount
        nb = json.loads(nb_src.read_text(encoding="utf-8"))
        job_b64 = base64.b64encode(
            json.dumps(rr_data, ensure_ascii=False).encode("utf-8")).decode("ascii")
        placeholder = "EMBEDDED_JOB_B64 = ''"
        embedded = False
        for cell in nb.get("cells", []):
            src = "".join(cell.get("source", []))
            if placeholder in src:
                src = src.replace(placeholder, f"EMBEDDED_JOB_B64 = '{job_b64}'")
                cell["source"] = src.splitlines(keepends=True)
                embedded = True
        if not embedded:
            raise RuntimeError("Render notebook is missing the EMBEDDED_JOB_B64 placeholder")
        (tmp / "storyforge_render.ipynb").write_text(
            json.dumps(nb, ensure_ascii=False), encoding="utf-8")

        # kernel-metadata.json
        kernel_meta = {
            "id": kernel_ref,
            "title": f"StoryForge Render {pid[:8]}",
            "code_file": "storyforge_render.ipynb",
            "language": "python",
            "kernel_type": "notebook",
            "is_private": "true",
            "enable_gpu": "true",
            "enable_internet": "true",
            "dataset_sources": [dataset_id],
            "competition_sources": [],
            "kernel_sources": [],
        }
        (tmp / "kernel-metadata.json").write_text(json.dumps(kernel_meta), encoding="utf-8")

        code, out, err = _run(["kaggle", "kernels", "push", "-p", str(tmp)], cwd=tmpdir)
        if code != 0:
            raise RuntimeError(f"Kaggle kernel push failed: {err or out}")

    return {"kernel_ref": kernel_ref, "dataset_id": dataset_id}


def kaggle_status(kernel_ref: str) -> dict:
    """Return kernel run status."""
    if not _kaggle_creds_ok():
        raise RuntimeError("~/.kaggle/kaggle.json not found.")
    code, out, err = _run(["kaggle", "kernels", "status", kernel_ref])
    if code != 0:
        raise RuntimeError(f"Status check failed: {err or out}")
    # Output: "username/slug has status \"running\""
    status = "unknown"
    for s in ("complete", "running", "queued", "error", "cancelAcknowledged"):
        if s.lower() in out.lower():
            status = s
            break
    return {"kernel_ref": kernel_ref, "status": status, "raw": out}


def kaggle_fetch(kernel_ref: str, project_folder: Path) -> list[str]:
    """Download kernel output and return list of imported clip paths."""
    if not _kaggle_creds_ok():
        raise RuntimeError("~/.kaggle/kaggle.json not found.")

    clips_dir = project_folder / "clips"
    clips_dir.mkdir(parents=True, exist_ok=True)

    with tempfile.TemporaryDirectory() as tmpdir:
        tmp = Path(tmpdir)
        code, out, err = _run(["kaggle", "kernels", "output", kernel_ref,
                                "-p", str(tmp)])
        if code != 0:
            raise RuntimeError(f"Output download failed: {err or out}")

        # Extract any zips
        for z in tmp.rglob("*.zip"):
            with zipfile.ZipFile(z) as zf:
                zf.extractall(tmp)

        # Find scene_*.mp4 files
        imported = []
        for mp4 in sorted(tmp.rglob("scene_*.mp4")):
            dest = clips_dir / mp4.name
            shutil.copy(mp4, dest)
            imported.append(mp4.name)

    return imported
