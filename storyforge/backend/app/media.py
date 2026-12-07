"""Voice synthesis, subtitle generation, FFmpeg assembly."""
from __future__ import annotations
import subprocess, shutil, re
from pathlib import Path
from .config import settings

def run_cmd(args: list, timeout: int = 300):
    p = subprocess.run(args, capture_output=True, text=True, timeout=timeout)
    if p.returncode:
        raise RuntimeError((p.stderr or p.stdout)[-3000:])
    return p.stdout

# ---------------------------------------------------------------------------
# Per-shot voice synthesis
# ---------------------------------------------------------------------------

async def create_voice_for_scene(text: str, output: Path, voice: str,
                                  rate: str = "+0%", pitch: str = "+0Hz") -> None:
    """Generate Edge TTS MP3 for a single scene narration."""
    import edge_tts
    output.parent.mkdir(parents=True, exist_ok=True)
    await edge_tts.Communicate(text, voice, rate=rate, pitch=pitch).save(str(output))

async def create_all_voices(scenes: list[dict], folder: Path, voice: str,
                             rate: str = "+0%", pitch: str = "+0Hz") -> list[dict]:
    """Generate per-shot voice files. Returns updated scenes list."""
    for s in scenes:
        out = folder / "audio" / f"voice_{s['scene_number']:03d}.mp3"
        if out.exists():
            s["voice_path"] = str(out)
            continue
        try:
            await create_voice_for_scene(s["narration"], out, voice, rate, pitch)
            s["voice_path"] = str(out)
        except Exception as e:
            print(f"[voice] scene {s['scene_number']} failed: {e}")
            s["voice_path"] = None
    return scenes

# ---------------------------------------------------------------------------
# Subtitle SRT generation
# ---------------------------------------------------------------------------

def build_srt(scenes: list[dict], folder: Path) -> Path:
    """Build SRT from scene narrations + durations."""
    srt = folder / "subtitles" / "subtitles.srt"
    srt.parent.mkdir(parents=True, exist_ok=True)
    lines = []
    t = 0.0
    for i, s in enumerate(scenes, 1):
        dur = float(s.get("duration_seconds", 5))
        start = _fmt_srt(t)
        end = _fmt_srt(t + dur)
        text = s.get("narration", "")
        # Wrap at 42 chars
        wrapped = _wrap(text, 42)
        lines.append(f"{i}\n{start} --> {end}\n{wrapped}\n")
        t += dur
    srt.write_text("\n".join(lines), encoding="utf-8")
    return srt

def _fmt_srt(seconds: float) -> str:
    h = int(seconds // 3600)
    m = int((seconds % 3600) // 60)
    s = int(seconds % 60)
    ms = int((seconds - int(seconds)) * 1000)
    return f"{h:02d}:{m:02d}:{s:02d},{ms:03d}"

def _wrap(text: str, width: int) -> str:
    words = text.split()
    lines, cur = [], []
    for w in words:
        if sum(len(x) + 1 for x in cur) + len(w) > width:
            lines.append(" ".join(cur))
            cur = [w]
        else:
            cur.append(w)
    if cur:
        lines.append(" ".join(cur))
    return "\n".join(lines)

# ---------------------------------------------------------------------------
# Per-shot processing: add voice + subtitles overlay to each clip
# ---------------------------------------------------------------------------

def process_shot(clip: Path, voice: Path | None, scene: dict,
                 out: Path, resolution: str = "720p", aspect: str = "16:9") -> None:
    """Scale clip, embed voice audio, overlay subtitle text."""
    res = {"720p": (1280, 720), "1080p": (1920, 1080), "480p": (854, 480)}
    w, h = res.get(resolution, (1280, 720))
    if aspect == "9:16":
        w, h = h, w

    ffmpeg = settings.ffmpeg_bin
    vf = f"scale={w}:{h}:force_original_aspect_ratio=decrease,pad={w}:{h}:(ow-iw)/2:(oh-ih)/2"

    # Add subtitle drawtext
    text = scene.get("narration", "")
    safe = text.replace("'", "\\'").replace(":", "\\:").replace("\\", "\\\\")[:120]
    font_size = max(18, h // 22)
    sub_vf = (
        f"drawtext=text='{safe}':fontcolor=white:fontsize={font_size}"
        f":box=1:boxcolor=black@0.6:boxborderw=6"
        f":x=(w-text_w)/2:y=h-text_h-30"
    )
    full_vf = f"{vf},{sub_vf}"

    cmd = [ffmpeg, "-y", "-i", str(clip)]
    if voice and voice.exists():
        cmd += ["-i", str(voice)]
        cmd += [
            "-filter_complex",
            f"[0:v]{full_vf}[v];[1:a]aresample=44100[a]",
            "-map", "[v]", "-map", "[a]",
        ]
    else:
        cmd += ["-vf", full_vf]

    cmd += ["-c:v", "libx264", "-c:a", "aac", "-t", str(scene.get("duration_seconds", 5)),
            "-shortest", str(out)]
    run_cmd(cmd)

# ---------------------------------------------------------------------------
# Final assembly: concat processed shots + background music
# ---------------------------------------------------------------------------

def assemble(folder: Path, output: Path, music: Path | None = None) -> None:
    clips = sorted((folder / "clips").glob("scene_*.mp4"))
    if not clips:
        raise RuntimeError("No scene clips imported yet. Import rendered clips from Kaggle first.")

    ffmpeg = settings.ffmpeg_bin

    # Process each shot (scale + voice + subtitles)
    processed = []
    scenes_data = _load_scenes_map(folder)
    for clip in clips:
        m = re.search(r"scene_(\d+)", clip.name)
        num = int(m.group(1)) if m else 0
        scene = scenes_data.get(num, {"duration_seconds": 5, "narration": ""})
        voice_f = folder / "audio" / f"voice_{num:03d}.mp3"
        out_p = folder / "clips" / f"proc_{clip.name}"
        try:
            process_shot(clip, voice_f if voice_f.exists() else None, scene, out_p)
            processed.append(out_p)
        except Exception:
            processed.append(clip)   # fallback: use raw clip

    # Concat
    concat = folder / "concat.txt"
    concat.write_text("".join(f"file '{p.as_posix()}'\n" for p in processed), encoding="utf-8")
    silent = folder / "silent.mp4"
    run_cmd([ffmpeg, "-y", "-f", "concat", "-safe", "0", "-i", str(concat), "-c", "copy", str(silent)])

    # Mix background music
    if music and music.exists():
        run_cmd([
            ffmpeg, "-y",
            "-i", str(silent),
            "-stream_loop", "-1", "-i", str(music),
            "-filter_complex",
            "[0:a]volume=1.0[va];[1:a]volume=0.15[mu];[va][mu]amix=inputs=2:duration=first[a]",
            "-map", "0:v", "-map", "[a]",
            "-c:v", "copy", "-c:a", "aac", "-shortest",
            "-movflags", "+faststart", str(output),
        ])
    else:
        shutil.copy(silent, output)

def _load_scenes_map(folder: Path) -> dict[int, dict]:
    import json
    proj_file = folder.parent / folder.name / "project.json"
    # project.json is one level up in storage/<pid>/
    # folder IS storage/<pid>
    proj_file = folder / "project.json"
    if not proj_file.exists():
        return {}
    data = json.loads(proj_file.read_text("utf-8"))
    return {s["scene_number"]: s for s in data.get("scenes", [])}
