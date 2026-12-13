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
                             rate: str = "+0%", pitch: str = "+0Hz",
                             characters: list[dict] | None = None) -> list[dict]:
    """Generate per-shot voice files. Returns updated scenes list.

    If a scene has a "character" and that character has its own voice
    (dialogue-script projects), that voice/rate/pitch is used instead of the
    project-wide defaults, so each character keeps a consistent, distinct
    voice through the whole film."""
    char_by_name = {c["name"]: c for c in (characters or [])}
    for s in scenes:
        c = char_by_name.get(s.get("character")) if s.get("character") else None
        v = (c or {}).get("voice_id") or voice
        r = (c or {}).get("voice_rate") or rate
        p = (c or {}).get("voice_pitch") or pitch

        out = folder / "audio" / f"voice_{s['scene_number']:03d}.mp3"
        # Reuse a file only if it was made from the same text and voice;
        # otherwise (new language, edited narration, other voice) make it again.
        text = s.get("speech_text") or s.get("narration", "")
        key = f"{v}|{r}|{p}|{text}"
        if out.exists() and s.get("voice_key") == key:
            s["voice_path"] = str(out)
            continue
        try:
            out.unlink(missing_ok=True)
            await create_voice_for_scene(text, out, v, r, p)
            s["voice_path"] = str(out)
            s["voice_key"] = key
        except Exception as e:
            print(f"[voice] scene {s['scene_number']} failed: {e}")
            s["voice_path"] = None
            s.pop("voice_key", None)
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
        dur = float(s.get("duration_seconds", 5) or 5)
        shot = folder / "clips" / f"proc_scene_{int(s.get('scene_number', i)):03d}.mp4"
        if shot.exists():
            dur = _media_duration(shot) or dur   # match the assembled film
        start = _fmt_srt(t)
        end = _fmt_srt(t + dur)
        text = _clean_text(s.get("narration", ""))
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

_FONT_DIRS = ["/system/fonts", "/data/data/com.termux/files/usr/share/fonts",
              "/usr/share/fonts"]


def _find_font(text: str) -> str | None:
    """Pick a font file that can draw this text (Android ships Noto fonts in /system/fonts)."""
    tamil = any("\u0B80" <= ch <= "\u0BFF" for ch in text)
    patterns = (["NotoSansTamil*.ttf", "NotoSansTamil*.otf", "NotoSerifTamil*.ttf"] if tamil
                else ["Roboto-Regular.ttf", "DejaVuSans.ttf", "NotoSans-Regular.ttf", "*.ttf"])
    for pat in patterns:
        for d in _FONT_DIRS:
            root = Path(d)
            if not root.exists():
                continue
            hits = sorted(root.rglob(pat))
            if hits:
                return str(hits[0])
    return None


def _clean_text(text) -> str:
    """Narration without stray surrounding quotes from the AI planner."""
    return str(text or "").strip().strip('"\u201c\u201d\u2018\u2019\'`').strip()


def _wrap_lines(text: str, width: int = 42, max_lines: int = 3) -> str:
    words, lines, cur = text.split(), [], ""
    for w in words:
        if cur and len(cur) + 1 + len(w) > width:
            lines.append(cur)
            cur = w
        else:
            cur = f"{cur} {w}".strip()
    if cur:
        lines.append(cur)
    return "\n".join(lines[:max_lines])


def _media_duration(path: Path) -> float | None:
    probe = shutil.which("ffprobe") or "ffprobe"
    try:
        out = subprocess.run([probe, "-v", "error", "-show_entries", "format=duration",
                              "-of", "default=nw=1:nk=1", str(path)],
                             capture_output=True, text=True, timeout=60).stdout.strip()
        return float(out)
    except Exception:
        return None


def process_shot(clip: Path, voice: Path | None, scene: dict,
                 out: Path, resolution: str = "720p", aspect: str = "16:9") -> None:
    """Scale clip, add the scene's voice, burn in subtitle text.

    The clip is looped so the whole narration fits (Kaggle clips are ~6 s,
    narration can be longer). If drawing subtitles fails (e.g. no font), the
    shot is made again without them, so the voice is never lost."""
    res = {"720p": (1280, 720), "1080p": (1920, 1080), "480p": (854, 480)}
    w, h = res.get(resolution, (1280, 720))
    if aspect == "9:16":
        w, h = h, w
    ffmpeg = settings.ffmpeg_bin
    clip, out = clip.resolve(), out.resolve()
    base_vf = (f"scale={w}:{h}:force_original_aspect_ratio=decrease,"
               f"pad={w}:{h}:(ow-iw)/2:(oh-ih)/2,fps=24,format=yuv420p")

    # Length: the voice decides; otherwise the planned duration.
    # Length: at least the planned scene length (so short lines don't make
    # 2-second flashes), longer if the narration needs it.
    duration = float(scene.get("duration_seconds", 5) or 5)
    if voice and voice.exists():
        vd = _media_duration(voice)
        if vd:
            duration = max(duration, vd + 0.4)

    text = _clean_text(scene.get("narration", ""))
    font = _find_font(text) if text else None
    sub_vf = None
    if text and font:
        txt = out.with_suffix(".txt")
        txt.write_text(_wrap_lines(text), encoding="utf-8")
        font_size = max(18, h // 24)
        sub_vf = (f"drawtext=fontfile='{font}':textfile='{txt.as_posix()}'"
                  f":fontcolor=white:fontsize={font_size}:line_spacing=6"
                  f":box=1:boxcolor=black@0.6:boxborderw=10"
                  f":x=(w-text_w)/2:y=h-text_h-40")

    def build(vf: str) -> list:
        cmd = [ffmpeg, "-y", "-stream_loop", "-1", "-i", str(clip)]
        if voice and voice.exists():
            cmd += ["-i", str(voice.resolve()), "-map", "0:v", "-map", "1:a"]
        else:  # silent track so every shot has audio and concat works
            cmd += ["-f", "lavfi", "-i", "anullsrc=r=44100:cl=stereo",
                    "-map", "0:v", "-map", "1:a"]
        cmd += ["-vf", vf, "-t", f"{duration:.2f}",
                "-c:v", "libx264", "-preset", "veryfast", "-crf", "23",
                "-c:a", "aac", "-ar", "44100", "-ac", "2", str(out)]
        return cmd

    if sub_vf:
        try:
            run_cmd(build(f"{base_vf},{sub_vf}"))
            return
        except Exception as e:
            print(f"[assemble] subtitles failed for {clip.name}, retrying without: {e}")
    run_cmd(build(base_vf))

# ---------------------------------------------------------------------------
# Final assembly: concat processed shots + background music
# ---------------------------------------------------------------------------

def assemble(folder: Path, output: Path, music: Path | None = None) -> None:
    folder, output = folder.resolve(), output.resolve()
    clips = sorted((folder / "clips").glob("scene_*.mp4"))
    if not clips:
        raise RuntimeError("No scene clips imported yet. Import rendered clips from Kaggle first.")

    ffmpeg = settings.ffmpeg_bin
    scenes_data = _load_scenes_map(folder)
    processed = []
    for clip in clips:
        m = re.search(r"scene_(\d+)", clip.name)
        num = int(m.group(1)) if m else 0
        scene = scenes_data.get(num, {"duration_seconds": 5, "narration": ""})
        voice_f = folder / "audio" / f"voice_{num:03d}.mp3"
        out_p = folder / "clips" / f"proc_{clip.name}"
        # No silent fallback to the raw clip: a raw clip has no voice and a
        # different format, so the film would be wrong. Fail loudly instead.
        process_shot(clip, voice_f if voice_f.exists() else None, scene, out_p)
        processed.append(out_p)

    # Concat (absolute paths: the concat demuxer resolves relative ones
    # against the list file's folder)
    concat = folder / "concat.txt"
    concat.write_text("".join(f"file '{p.as_posix()}'\n" for p in processed), encoding="utf-8")
    silent = folder / "silent.mp4"
    run_cmd([ffmpeg, "-y", "-f", "concat", "-safe", "0", "-i", str(concat),
             "-c", "copy", "-movflags", "+faststart", str(silent)])

    # Mix background music
    if music and music.exists():
        run_cmd([
            ffmpeg, "-y",
            "-i", str(silent),
            "-stream_loop", "-1", "-i", str(music.resolve()),
            "-filter_complex",
            "[0:a]volume=1.0[va];[1:a]volume=0.15[mu];[va][mu]amix=inputs=2:duration=first:normalize=0[a]",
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
