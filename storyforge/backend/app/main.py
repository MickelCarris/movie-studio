"""StoryForge AI — FastAPI backend.

Endpoints
---------
POST /api/projects                  Create project
POST /api/projects/{pid}/scenes     AI scene plan
POST /api/projects/{pid}/voice      Generate per-shot voices (Edge TTS)
GET  /api/projects/{pid}/render-request   Download render_request.json for Kaggle
POST /api/projects/{pid}/clips/import     Import rendered MP4 clip (scene N)
POST /api/projects/{pid}/music      Upload background music
POST /api/projects/{pid}/lipsync    Wav2Lip lipsync (optional)
POST /api/projects/{pid}/finalize   FFmpeg assemble → final MP4
GET  /api/projects/{pid}/download   Download final MP4
GET  /api/projects/{pid}/subtitles  Download SRT
GET  /api/projects/{pid}/status     Project status (how many clips imported)
GET  /api/projects/{pid}/youtube-check   YT safety check
GET  /api/projects               List all projects
"""
import shutil
from pathlib import Path
from fastapi import FastAPI, HTTPException, UploadFile, File, Form
from fastapi.responses import FileResponse
from fastapi.middleware.cors import CORSMiddleware
from .config import settings
from .models import ProjectCreate, VoiceRequest, FinalizeRequest, VOICE_MAP
from .storage import new_project, project_dir, load_project, save_project, save_json
from .planner import make_scenes, assign_character_voices
from .media import create_all_voices, assemble, build_srt, run_cmd

app = FastAPI(title=settings.app_name, version="1.0.0")

app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],
    allow_methods=["*"],
    allow_headers=["*"],
)

# ---------------------------------------------------------------------------
# Project
# ---------------------------------------------------------------------------

@app.get("/")
def root():
    return {"app": settings.app_name, "status": "ready", "docs": "/docs"}

@app.get("/api/projects")
def list_projects():
    from .storage import _root
    root = _root()
    projects = []
    for pid_dir in sorted(root.iterdir(), key=lambda p: p.stat().st_mtime, reverse=True):
        pf = pid_dir / "project.json"
        if pf.exists():
            import json
            d = json.loads(pf.read_text("utf-8"))
            clips = len(list((pid_dir / "clips").glob("scene_*.mp4")))
            projects.append({
                "id": d["id"], "title": d["title"],
                "language": d.get("language", "en"),
                "scenes_total": len(d.get("scenes", [])),
                "clips_imported": clips,
                "has_final": (pid_dir / "final_video.mp4").exists(),
            })
    return projects

@app.post("/api/projects", status_code=201)
def create_project(req: ProjectCreate):
    return new_project(req.title, req.story, req.language, req.voice_gender)

# ---------------------------------------------------------------------------
# Scenes
# ---------------------------------------------------------------------------

@app.post("/api/projects/{pid}/scenes")
async def split_scenes(pid: str):
    data = load_project(pid)
    scenes, characters, engine = await make_scenes(data["story"], data["language"])
    # Re-running the planner (e.g. after editing the story) shouldn't throw
    # away a reference image someone already uploaded for a character with
    # the same name.
    old_by_name = {c["name"]: c for c in data.get("characters", [])}
    for c in characters:
        old = old_by_name.get(c["name"])
        if old and old.get("reference_image_path"):
            c["reference_image_path"] = old["reference_image_path"]
    data["scenes"] = scenes
    data["characters"] = characters
    data["scene_engine"] = engine
    save_project(pid, data)
    return {"project_id": pid, "engine": engine, "scenes": scenes, "characters": characters}

# ---------------------------------------------------------------------------
# Voice — per shot
# ---------------------------------------------------------------------------

@app.post("/api/projects/{pid}/voice")
async def voice(pid: str, req: VoiceRequest):
    data = load_project(pid)
    if not data.get("scenes"):
        raise HTTPException(400, "Split story into scenes first")

    # Voice language + gender: chosen in the app, else the project's.
    lang = req.language or data.get("voice_language") or data.get("language", "en")
    gender = req.gender or data.get("voice_gender", "female")
    if lang not in VOICE_MAP:
        raise HTTPException(400, f"Unsupported voice language: {lang}")
    if gender not in ("female", "male"):
        gender = "female"
    # "auto" or default → pick from language + gender
    if req.voice in ("auto", "en-US-AriaNeural", "", None):
        voice_id = VOICE_MAP[lang][gender]
    else:
        voice_id = req.voice

    # What the voice says: the narration, translated if it is in another
    # language. Narration text and subtitles are not changed. All
    # translations are done before any audio, so a failure changes nothing.
    import httpx
    from .translate import translate, detect_lang, TranslationError, LANGUAGE_NAMES
    async with httpx.AsyncClient() as client:
        for s in data["scenes"]:
            narration = s.get("narration", "")
            src = detect_lang(narration)
            if src == lang:
                s["speech_text"] = narration
            elif not (s.get("speech_src") == narration and s.get("speech_lang") == lang
                      and s.get("speech_text")):
                try:
                    s["speech_text"] = await translate(narration, src, lang, client)
                except TranslationError as e:
                    raise HTTPException(
                        502, f"Translation to {LANGUAGE_NAMES.get(lang, lang)} failed "
                             f"(scene {s.get('scene_number')}): {e}. Voice not changed.")
            s["speech_src"], s["speech_lang"] = narration, lang

    # Per-character voices (dialogue-script projects) are reassigned to
    # whatever voice *language* is currently chosen here, so a Tamil-written
    # script played with the English voice option doesn't end up with
    # characters still speaking in Tamil voice ids. Name/role/description/
    # reference image are kept; only voice_id/rate/pitch are recomputed.
    if data.get("characters"):
        data["characters"] = assign_character_voices(data["characters"], lang)

    folder = project_dir(pid)
    try:
        updated_scenes = await create_all_voices(
            data["scenes"], folder, voice_id, req.rate, req.pitch,
            characters=data.get("characters"),
        )
    except Exception as e:
        raise HTTPException(500, f"Voice generation failed: {e}")

    data["scenes"] = updated_scenes
    data["voice_id"] = voice_id
    data["voice_language"] = lang
    data["voice_gender"] = gender
    save_project(pid, data)
    done = sum(1 for s in updated_scenes if s.get("voice_path"))
    return {
        "status": "done",
        "voice": voice_id,
        "scenes_voiced": done,
        "total": len(updated_scenes),
    }

# ---------------------------------------------------------------------------
# Render request for Kaggle
# ---------------------------------------------------------------------------

@app.get("/api/projects/{pid}/render-request")
def render_request(pid: str):
    data = load_project(pid)
    if not data.get("scenes"):
        raise HTTPException(400, "Create scenes first")
    folder = project_dir(pid)
    path = folder / "render_request.json"
    save_json(path, {
        "project_id": pid,
        "title": data["title"],
        "language": data["language"],
        "models": {
            "primary": "THUDM/CogVideoX-5b",
            "fallback": "Wan-AI/Wan2.1-T2V-1.3B-Diffusers",
        },
        "scenes": data["scenes"],
        "characters": data.get("characters", []),
    })
    return FileResponse(path, filename="render_request.json", media_type="application/json")

# ---------------------------------------------------------------------------
# Clip import (after Kaggle renders)
# ---------------------------------------------------------------------------

@app.post("/api/projects/{pid}/clips/import")
async def import_clip(pid: str,
                      scene_number: int = Form(...),
                      file: UploadFile = File(...)):
    if Path(file.filename or "").suffix.lower() != ".mp4":
        raise HTTPException(400, "Upload an MP4 file")
    folder = project_dir(pid)
    target = folder / "clips" / f"scene_{scene_number:03d}.mp4"
    with target.open("wb") as f:
        shutil.copyfileobj(file.file, f)

    # Update scene record
    data = load_project(pid)
    for s in data.get("scenes", []):
        if s["scene_number"] == scene_number:
            s["video_path"] = str(target)
    save_project(pid, data)

    total = len(data.get("scenes", []))
    imported = len(list((folder / "clips").glob("scene_*.mp4")))
    return {
        "imported": target.name,
        "clips_imported": imported,
        "clips_total": total,
        "ready_to_finalize": imported >= total,
    }

# ---------------------------------------------------------------------------
# Project status
# ---------------------------------------------------------------------------

@app.get("/api/projects/{pid}/status")
def project_status(pid: str):
    data = load_project(pid)
    folder = project_dir(pid)
    total = len(data.get("scenes", []))
    imported = len(list((folder / "clips").glob("scene_*.mp4")))
    voiced = sum(1 for s in data.get("scenes", []) if s.get("voice_path"))
    return {
        "project_id": pid,
        "title": data["title"],
        "language": data.get("language", "en"),
        "voice_language": data.get("voice_language") or data.get("language", "en"),
        "voice_gender": data.get("voice_gender", "female"),
        "total_scenes": total,
        "scenes_voiced": voiced,
        "clips_imported": imported,
        "has_final": (folder / "final_video.mp4").exists(),
        "ready_to_finalize": imported >= total and total > 0,
        "scene_engine": data.get("scene_engine"),
        "characters": data.get("characters", []),
    }

# ---------------------------------------------------------------------------
# Background music upload
# ---------------------------------------------------------------------------

@app.post("/api/projects/{pid}/music")
async def upload_music(pid: str, file: UploadFile = File(...)):
    suffix = Path(file.filename or "").suffix.lower()
    if suffix not in {".mp3", ".wav", ".m4a", ".aac", ".ogg"}:
        raise HTTPException(400, "Unsupported audio format")
    folder = project_dir(pid)
    target = folder / "assets" / f"background{suffix}"
    with target.open("wb") as f:
        shutil.copyfileobj(file.file, f)
    data = load_project(pid)
    data["music_path"] = str(target.relative_to(folder))
    save_project(pid, data)
    return {"music": str(target.relative_to(folder))}

# ---------------------------------------------------------------------------
# Wav2Lip lipsync (optional — needs Wav2Lip installed)
# ---------------------------------------------------------------------------

@app.post("/api/projects/{pid}/lipsync")
async def lipsync(pid: str,
                  face_video: UploadFile = File(...),
                  audio_file: UploadFile = File(...)):
    if not settings.wav2lip_dir or not settings.wav2lip_checkpoint:
        raise HTTPException(
            501,
            "Wav2Lip not configured. Set WAV2LIP_DIR and WAV2LIP_CHECKPOINT in .env. "
            "Review Wav2Lip licence before use."
        )
    folder = project_dir(pid)
    face = folder / "assets" / "face_input.mp4"
    audio = folder / "audio" / "lipsync_input.wav"
    out = folder / "assets" / "lipsync_output.mp4"
    with face.open("wb") as f:
        shutil.copyfileobj(face_video.file, f)
    with audio.open("wb") as f:
        shutil.copyfileobj(audio_file.file, f)
    try:
        run_cmd([
            "python",
            str(Path(settings.wav2lip_dir) / "inference.py"),
            "--checkpoint_path", settings.wav2lip_checkpoint,
            "--face", str(face),
            "--audio", str(audio),
            "--outfile", str(out),
        ])
    except Exception as e:
        raise HTTPException(500, f"Wav2Lip failed: {e}")
    return {
        "output": str(out.relative_to(folder)),
        "note": "Lip sync applied. Review output for quality.",
    }

# ---------------------------------------------------------------------------
# Finalize
# ---------------------------------------------------------------------------

@app.post("/api/projects/{pid}/finalize")
async def finalize(pid: str, req: FinalizeRequest = FinalizeRequest()):
    folder = project_dir(pid)
    data = load_project(pid)

    # Find background music
    music = None
    mp = data.get("music_path")
    if mp:
        candidate = (folder / mp).resolve()
        if folder in candidate.parents and candidate.exists():
            music = candidate

    out = folder / "final_video.mp4"
    try:
        assemble(folder, out, music)
    except RuntimeError as e:
        raise HTTPException(400, str(e))
    except Exception as e:
        raise HTTPException(500, str(e))

    # Build SRT
    if req.add_subtitles and data.get("scenes"):
        try:
            build_srt(data["scenes"], folder)
        except Exception:
            pass   # subtitles optional

    return {
        "status": "complete",
        "download": f"/api/projects/{pid}/download",
        "subtitles": f"/api/projects/{pid}/subtitles",
        "file_size_mb": round(out.stat().st_size / 1_048_576, 1),
    }

# ---------------------------------------------------------------------------
# Download
# ---------------------------------------------------------------------------

@app.get("/api/projects/{pid}/download")
def download(pid: str):
    out = project_dir(pid) / "final_video.mp4"
    if not out.exists():
        raise HTTPException(404, "Final video not ready. Run /finalize first.")
    title = load_project(pid).get("title", "storyforge")
    safe = "".join(c for c in title if c.isalnum() or c in " _-")[:40].strip()
    return FileResponse(out, filename=f"{safe or 'film'}.mp4", media_type="video/mp4")

@app.get("/api/projects/{pid}/subtitles")
def download_srt(pid: str):
    srt = project_dir(pid) / "subtitles" / "subtitles.srt"
    if not srt.exists():
        raise HTTPException(404, "Subtitles not generated yet. Run /finalize first.")
    return FileResponse(srt, filename="subtitles.srt", media_type="text/plain")

# ---------------------------------------------------------------------------
# Kaggle auto-render
# ---------------------------------------------------------------------------

@app.get("/api/kaggle/check")
def kaggle_check():
    """Check if Kaggle credentials exist on this device."""
    from pathlib import Path
    creds = Path.home() / ".kaggle" / "kaggle.json"
    if creds.exists():
        import json
        try:
            d = json.loads(creds.read_text())
            return {"configured": True, "username": d.get("username", "?")}
        except Exception:
            return {"configured": False, "error": "kaggle.json unreadable"}
    return {"configured": False, "error": "~/.kaggle/kaggle.json not found"}


@app.post("/api/projects/{pid}/kaggle/start")
async def kaggle_start(pid: str):
    """Push render_request + notebook to Kaggle and start GPU kernel."""
    from .kaggle_auto import kaggle_start as _start
    data = load_project(pid)
    if not data.get("scenes"):
        raise HTTPException(400, "Create scenes first")
    folder = project_dir(pid)
    try:
        result = _start(pid, data, folder)
    except RuntimeError as e:
        raise HTTPException(400, str(e))
    # Save kernel_ref in project
    import time as _time
    data["kaggle_kernel_ref"] = result["kernel_ref"]
    data["kaggle_dataset_id"] = result["dataset_id"]
    data["kaggle_started_at"] = _time.time()
    data["kaggle_state"] = "queued"
    data["kaggle_fetched"] = False
    data.pop("kaggle_error", None)
    save_project(pid, data)
    _start_watcher(pid)
    return {
        "status": "started",
        "kernel_ref": result["kernel_ref"],
        "dataset_id": result["dataset_id"],
        "message": "Kaggle kernel started. Poll /kaggle/status to track progress.",
    }


@app.get("/api/projects/{pid}/kaggle/status")
def kaggle_status(pid: str):
    """Poll Kaggle kernel run status."""
    from .kaggle_auto import kaggle_status as _status
    data = load_project(pid)
    kernel_ref = data.get("kaggle_kernel_ref")
    if not kernel_ref:
        raise HTTPException(400, "No Kaggle kernel started for this project. Run /kaggle/start first.")
    if data.get("kaggle_state") == "error" and data.get("kaggle_error"):
        return {"kernel_ref": kernel_ref, "status": "error",
                "detail": data["kaggle_error"], "fetched": False, "clips_imported": 0}
    try:
        result = _status(kernel_ref)
    except RuntimeError as e:
        raise HTTPException(400, str(e))
    import time as _time
    started = data.get("kaggle_started_at")
    result["elapsed_seconds"] = int(_time.time() - started) if started else None
    result["fetched"] = bool(data.get("kaggle_fetched"))
    result["clips_imported"] = len(list((project_dir(pid) / "clips").glob("scene_*.mp4")))
    return result


def _import_clips(pid: str, kernel_ref: str) -> list:
    """Download kernel output, attach clips to scenes, mark fetched."""
    from .kaggle_auto import kaggle_fetch as _fetch
    folder = project_dir(pid)
    imported_names = _fetch(kernel_ref, folder)
    data = load_project(pid)
    clips_dir = folder / "clips"
    for name in imported_names:
        try:
            n = int(name.replace("scene_", "").replace(".mp4", ""))
        except ValueError:
            continue
        for s in data.get("scenes", []):
            if s["scene_number"] == n:
                s["video_path"] = str(clips_dir / name)
    data["kaggle_fetched"] = True
    save_project(pid, data)
    return imported_names


_watchers: set = set()


def _wake_lock(on: bool) -> None:
    """Keep the phone awake only while a Kaggle render is being watched
    (Termux's own wake lock; does nothing outside Termux)."""
    import shutil, subprocess
    cmd = "termux-wake-lock" if on else "termux-wake-unlock"
    if shutil.which(cmd):
        try:
            subprocess.run([cmd], timeout=15)
        except Exception:
            pass


def _start_watcher(pid: str) -> None:
    """Background thread: poll Kaggle every 60 s, import clips when complete.
    Runs inside the backend, so it keeps going when the app is closed."""
    import threading, time
    if pid in _watchers:
        return
    _watchers.add(pid)

    def run():
        from .kaggle_auto import kaggle_status as _status
        _wake_lock(True)
        missing = 0
        try:
            for _ in range(12 * 60):  # up to 12 h (Kaggle session limit)
                data = load_project(pid)
                ref = data.get("kaggle_kernel_ref")
                if not ref or data.get("kaggle_fetched"):
                    return
                try:
                    st = _status(ref)["status"]
                    missing = 0
                except Exception as e:
                    print(f"[kaggle-watch {pid[:8]}] status check failed: {e}")
                    # The notebook doesn't exist on Kaggle (push failed):
                    # report it instead of waiting forever.
                    if "404" in str(e) or "not found" in str(e).lower():
                        missing += 1
                        if missing >= 3:
                            d = load_project(pid)
                            d["kaggle_state"] = "error"
                            d["kaggle_error"] = ("The render notebook was not found on Kaggle, "
                                                 "so it never started. Press Start Render again.")
                            save_project(pid, d)
                            return
                    time.sleep(60)
                    continue
                if st != data.get("kaggle_state"):
                    data["kaggle_state"] = st
                    save_project(pid, data)
                    print(f"[kaggle-watch {pid[:8]}] {st}")
                if st == "complete":
                    try:
                        names = _import_clips(pid, ref)
                        print(f"[kaggle-watch {pid[:8]}] imported {names}")
                    except Exception as e:
                        d = load_project(pid)
                        d["kaggle_error"] = f"Import failed: {e}"
                        save_project(pid, d)
                        print(f"[kaggle-watch {pid[:8]}] import failed: {e}")
                    return
                if st in ("error", "cancelAcknowledged"):
                    return
                time.sleep(60)
        finally:
            _watchers.discard(pid)
            if not _watchers:
                _wake_lock(False)

    threading.Thread(target=run, daemon=True).start()


# ---------------------------------------------------------------------------
# Stop when idle: the backend only needs to run while the app is used or a
# Kaggle render is being watched. Opening the app starts it again ("Start
# backend"), and any unfinished render is picked up then (_resume_watchers).
# ---------------------------------------------------------------------------
import os as _os, signal as _signal, threading as _threading, time as _time

IDLE_MINUTES = float(_os.getenv("STORYFORGE_IDLE_MINUTES", "15"))
_last_request = _time.time()


@app.middleware("http")
async def _touch_last_request(request, call_next):
    global _last_request
    _last_request = _time.time()
    return await call_next(request)


def _idle_should_stop(now: float | None = None) -> bool:
    if IDLE_MINUTES <= 0:          # 0 = never stop
        return False
    now = _time.time() if now is None else now
    return not _watchers and (now - _last_request) > IDLE_MINUTES * 60


@app.on_event("startup")
def _start_idle_shutdown():
    def loop():
        while True:
            _time.sleep(60)
            if _idle_should_stop():
                print(f"[idle] no app requests for {IDLE_MINUTES:g} min and no render "
                      "running: stopping backend", flush=True)
                _os.kill(_os.getpid(), _signal.SIGTERM)   # normal uvicorn shutdown
                return
    _threading.Thread(target=loop, daemon=True).start()


@app.on_event("startup")
def _resume_watchers():
    """After a backend restart, keep watching any unfinished Kaggle renders."""
    import json
    from .storage import _root
    for d in _root().iterdir():
        pf = d / "project.json"
        if not pf.exists():
            continue
        try:
            data = json.loads(pf.read_text("utf-8"))
        except Exception:
            continue
        if (data.get("kaggle_kernel_ref") and not data.get("kaggle_fetched")
                and data.get("kaggle_state") not in ("error", "cancelAcknowledged")):
            _start_watcher(data["id"])


@app.post("/api/projects/{pid}/kaggle/fetch")
async def kaggle_fetch(pid: str):
    """Download rendered clips from completed Kaggle kernel output."""
    from .kaggle_auto import kaggle_status as _status
    data = load_project(pid)
    kernel_ref = data.get("kaggle_kernel_ref")
    if not kernel_ref:
        raise HTTPException(400, "No Kaggle kernel started for this project.")
    # Verify complete
    try:
        st = _status(kernel_ref)
    except RuntimeError as e:
        raise HTTPException(400, str(e))
    if st["status"] != "complete":
        raise HTTPException(400, f"Kernel not complete yet: {st['status']}")
    folder = project_dir(pid)
    try:
        imported_names = _import_clips(pid, kernel_ref)
    except RuntimeError as e:
        raise HTTPException(400, str(e))
    data = load_project(pid)
    clips_dir = folder / "clips"
    for name in imported_names:
        try:
            n = int(name.replace("scene_", "").replace(".mp4", ""))
        except ValueError:
            continue
        for s in data.get("scenes", []):
            if s["scene_number"] == n:
                s["video_path"] = str(clips_dir / name)
    save_project(pid, data)
    total = len(data.get("scenes", []))
    return {
        "imported": imported_names,
        "clips_imported": len(imported_names),
        "clips_total": total,
        "ready_to_finalize": len(imported_names) >= total,
    }


# ---------------------------------------------------------------------------
# YouTube check
# ---------------------------------------------------------------------------

@app.get("/api/projects/{pid}/youtube-check")
def youtube_check(pid: str):
    data = load_project(pid)
    folder = project_dir(pid)
    warnings = []
    if not data.get("scenes"):
        warnings.append("No scene plan found — run /scenes first.")
    total = len(data.get("scenes", []))
    imported = len(list((folder / "clips").glob("scene_*.mp4")))
    if imported < total:
        warnings.append(f"Only {imported}/{total} clips imported — film is incomplete.")
    if not (folder / "final_video.mp4").exists():
        warnings.append("Final MP4 not yet assembled — run /finalize first.")
    warnings += [
        "✅ Confirm you own or have permission for all music, images, footage, and face footage.",
        "✅ Add YouTube disclosure for AI-generated / synthetic content where required.",
        "✅ Manually review: violence, dangerous acts, hate, harassment, sexual content, child safety.",
        "✅ Check advertiser-suitability guidelines before monetising.",
        "⚠️  This is NOT an official YouTube review and cannot guarantee approval or monetisation.",
    ]
    return {
        "status": "review_required",
        "ready": imported >= total and total > 0,
        "warnings": warnings,
        "is_official_youtube_review": False,
    }
