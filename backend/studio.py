"""Editing features on top of the basic export: music, per-clip volume and
fades, titles and credits, transitions, YouTube presets, and saved projects.

Everything here is plain FFmpeg (free, offline). The functions that build
FFmpeg arguments are pure so they can be tested without running FFmpeg.
"""

from __future__ import annotations

import json
import os
import re
from datetime import datetime, timezone
from pathlib import Path
from typing import Any, Literal

from pydantic import BaseModel, Field, field_validator

SUPPORTED_AUDIO_EXTENSIONS = {".mp3", ".wav", ".m4a", ".aac", ".ogg", ".oga", ".flac", ".opus", ".wma"}
MAX_TITLES = 30
MAX_TITLE_CHARS = 400
MAX_FADE_SECONDS = 10.0
MAX_TRANSITION_SECONDS = 3.0
MAX_PROJECT_BYTES = 2_000_000
EXPORT_FPS = 24
MIN_SPEED = 0.25
MAX_SPEED = 4.0
# FFmpeg's reverse filters hold every frame of the clip in memory (about
# 1.5 GB for 20 s at 1080p), so reversed clips are limited on the 8 GB laptop.
MAX_REVERSE_SECONDS = 20.0

# --------------------------------------------------------------------------
# Export request
# --------------------------------------------------------------------------

Transition = Literal["cut", "crossfade", "fade_black"]
Resolution = Literal["720p", "1080p"]
Aspect = Literal["16:9", "9:16"]
Fit = Literal["pad", "crop"]


class ExportClip(BaseModel):
    asset_id: str
    start_seconds: float = Field(ge=0)
    end_seconds: float = Field(gt=0)
    volume_percent: float = Field(default=100, ge=0, le=200)
    muted: bool = False
    fade_in_seconds: float = Field(default=0, ge=0, le=MAX_FADE_SECONDS)
    fade_out_seconds: float = Field(default=0, ge=0, le=MAX_FADE_SECONDS)
    # How this clip joins the NEXT clip. Ignored on the last clip.
    transition: Transition = "cut"
    transition_seconds: float = Field(default=0.5, ge=0.1, le=MAX_TRANSITION_SECONDS)
    # Playback speed (0.5 = slow motion, 2 = fast forward) and reverse.
    speed: float = Field(default=1.0, ge=MIN_SPEED, le=MAX_SPEED)
    reverse: bool = False
    # Track index for multi-track support (0 = first track)
    track_index: int = 0

    @property
    def source_seconds(self) -> float:
        return self.end_seconds - self.start_seconds

    @property
    def length(self) -> float:
        """Seconds this clip lasts in the finished movie (after speed)."""
        return output_seconds(self.start_seconds, self.end_seconds, self.speed)


def output_seconds(start: float, end: float, speed: float = 1.0) -> float:
    return (end - start) / (speed or 1.0)


def atempo_chain(speed: float) -> list[str]:
    """atempo filters for a speed; each step kept within 0.5-2.0, which every
    FFmpeg version accepts. Pitch is preserved."""
    parts: list[str] = []
    remaining = speed
    while remaining < 0.5 - 1e-9:
        parts.append("atempo=0.5")
        remaining /= 0.5
    while remaining > 2.0 + 1e-9:
        parts.append("atempo=2.0")
        remaining /= 2.0
    if abs(remaining - 1.0) > 1e-9:
        parts.append(f"atempo={remaining:.6g}")
    return parts


class ExportMusic(BaseModel):
    audio_id: str
    start_seconds: float = Field(default=0, ge=0)  # movie time the music starts
    end_seconds: float | None = Field(default=None, gt=0)  # None = end of movie
    volume_percent: float = Field(default=60, ge=0, le=200)
    fade_in_seconds: float = Field(default=0, ge=0, le=MAX_FADE_SECONDS)
    fade_out_seconds: float = Field(default=2, ge=0, le=MAX_FADE_SECONDS)
    loop: bool = True


HEX_COLOR = re.compile(r"^#[0-9a-fA-F]{6}$")


class ExportTitle(BaseModel):
    text: str = Field(min_length=1, max_length=MAX_TITLE_CHARS)
    start_seconds: float = Field(default=0, ge=0)
    duration_seconds: float = Field(default=3, gt=0, le=120)
    position: Literal["top", "center", "bottom"] = "center"
    size: Literal["small", "medium", "large"] = "medium"
    color: str = "#FFFFFF"
    fade_seconds: float = Field(default=0.5, ge=0, le=5)
    kind: Literal["title", "credits"] = "title"

    @field_validator("color")
    @classmethod
    def _check_color(cls, value: str) -> str:
        if not HEX_COLOR.match(value):
            raise ValueError("Colour must look like #FFFFFF.")
        return value.upper()

    @field_validator("text")
    @classmethod
    def _check_text(cls, value: str) -> str:
        cleaned = "".join(ch for ch in value if ch.isprintable() or ch == "\n").strip()
        if not cleaned:
            raise ValueError("Title text is empty.")
        return cleaned


class ExportSettings(BaseModel):
    resolution: Resolution = "720p"
    aspect: Aspect = "16:9"
    fit: Fit = "pad"


class ExportTrack(BaseModel):
    id: int
    type: Literal["video", "audio"] = "video"
    name: str = ""
    muted: bool = False
    solo: bool = False
    volume: float = Field(default=1.0, ge=0.0, le=2.0)


class StudioExportRequest(BaseModel):
    clips: list[ExportClip]
    music: ExportMusic | None = None
    titles: list[ExportTitle] = Field(default_factory=list, max_length=MAX_TITLES)
    settings: ExportSettings = Field(default_factory=ExportSettings)
    # Burned into the picture when present (edit them before exporting).
    subtitles: list["SubtitleCue"] = Field(default_factory=list, max_length=2000)
    # Multi-track support (optional for backward compatibility)
    tracks: list[ExportTrack] = Field(default_factory=list)


# --------------------------------------------------------------------------
# Presets
# --------------------------------------------------------------------------


def frame_size(settings: ExportSettings) -> tuple[int, int]:
    short = 720 if settings.resolution == "720p" else 1080
    long = 1280 if settings.resolution == "720p" else 1920
    return (long, short) if settings.aspect == "16:9" else (short, long)


def video_bitrate(settings: ExportSettings) -> str:
    return "3M" if settings.resolution == "720p" else "6M"


def scale_filter(settings: ExportSettings) -> str:
    """Fit any source into the frame: 'pad' adds bars, 'crop' fills and trims
    the edges (centred, so the middle of the picture stays safe)."""
    width, height = frame_size(settings)
    if settings.fit == "crop":
        fit = (
            f"scale={width}:{height}:force_original_aspect_ratio=increase,"
            f"crop={width}:{height}"
        )
    else:
        fit = (
            f"scale={width}:{height}:force_original_aspect_ratio=decrease,"
            f"pad={width}:{height}:(ow-iw)/2:(oh-ih)/2"
        )
    return f"{fit},setsar=1,fps={EXPORT_FPS},format=yuv420p"


# --------------------------------------------------------------------------
# Per-clip audio and video effects
# --------------------------------------------------------------------------


def effective_fades(clips: list[ExportClip]) -> list[tuple[float, float]]:
    """(fade_in, fade_out) per clip, including fade-to-black transitions,
    clamped so fades never overlap inside a short clip."""
    fades = []
    for index, clip in enumerate(clips):
        fade_in = clip.fade_in_seconds
        fade_out = clip.fade_out_seconds
        if index > 0 and clips[index - 1].transition == "fade_black":
            fade_in = max(fade_in, clips[index - 1].transition_seconds / 2)
        if index < len(clips) - 1 and clip.transition == "fade_black":
            fade_out = max(fade_out, clip.transition_seconds / 2)
        duration = clip.length
        total = fade_in + fade_out
        if total > duration and total > 0:
            scale = duration / total
            fade_in, fade_out = fade_in * scale, fade_out * scale
        fades.append((round(fade_in, 3), round(fade_out, 3)))
    return fades


def clip_video_filter(
    settings: ExportSettings,
    duration: float,
    fade_in: float,
    fade_out: float,
    speed: float = 1.0,
    reverse: bool = False,
) -> str:
    """duration is the clip's length in the movie (after speed)."""
    parts = [scale_filter(settings)]
    if reverse:
        parts.append("reverse")
    if abs(speed - 1.0) > 1e-9:
        # New timestamps, then back to a constant frame rate (slow motion
        # repeats frames, fast forward drops them).
        parts.append(f"setpts=(PTS-STARTPTS)/{speed:.6g}")
        parts.append(f"fps={EXPORT_FPS}")
    if fade_in > 0:
        parts.append(f"fade=t=in:st=0:d={fade_in:.3f}")
    if fade_out > 0:
        parts.append(f"fade=t=out:st={max(duration - fade_out, 0):.3f}:d={fade_out:.3f}")
    return ",".join(parts)


def clip_audio_filter(clip: ExportClip, duration: float, fade_in: float, fade_out: float) -> str:
    volume = 0.0 if clip.muted else clip.volume_percent / 100
    parts = ["aresample=48000"]
    if clip.reverse:
        parts.append("areverse")
    parts += atempo_chain(clip.speed)
    parts.append(f"volume={volume:.3f}")
    if fade_in > 0:
        parts.append(f"afade=t=in:st=0:d={fade_in:.3f}")
    if fade_out > 0:
        parts.append(f"afade=t=out:st={max(duration - fade_out, 0):.3f}:d={fade_out:.3f}")
    parts.append("apad")
    return ",".join(parts)


# --------------------------------------------------------------------------
# Joining clips: plain cuts (fast copy) or crossfades (re-encode)
# --------------------------------------------------------------------------


def needs_crossfade(clips: list[ExportClip]) -> bool:
    return any(c.transition == "crossfade" for c in clips[:-1])


def crossfade_lengths(clips: list[ExportClip]) -> list[float]:
    """Crossfade length into the next clip (0 for cuts / fade to black),
    limited to just under half of the shorter neighbouring clip."""
    lengths = []
    for index, clip in enumerate(clips[:-1]):
        if clip.transition != "crossfade":
            lengths.append(0.0)
            continue
        nxt = clips[index + 1]
        shortest = min(clip.length, nxt.length)
        lengths.append(round(min(clip.transition_seconds, shortest * 0.45), 3))
    return lengths


def movie_duration(clips: list[ExportClip]) -> float:
    total = sum(c.length for c in clips)
    return total - sum(crossfade_lengths(clips))


def join_filter(durations: list[float], crossfades: list[float]) -> str:
    """filter_complex joining inputs 0..n-1 (all normalised alike)."""
    parts = []
    for index in range(len(durations)):
        parts.append(f"[{index}:v]settb=AVTB,fps={EXPORT_FPS}[v{index}]")
        parts.append(f"[{index}:a]asettb=AVTB[a{index}]")
    video, audio = "v0", "a0"
    length = durations[0]
    for index in range(1, len(durations)):
        fade = crossfades[index - 1]
        out_v, out_a = f"vj{index}", f"aj{index}"
        if fade > 0:
            parts.append(
                f"[{video}][v{index}]xfade=transition=fade:duration={fade:.3f}:"
                f"offset={max(length - fade, 0):.3f}[{out_v}]"
            )
            parts.append(f"[{audio}][a{index}]acrossfade=d={fade:.3f}[{out_a}]")
            length += durations[index] - fade
        else:
            parts.append(f"[{video}][{audio}][v{index}][a{index}]concat=n=2:v=1:a=1[{out_v}][{out_a}]")
            length += durations[index]
        video, audio = out_v, out_a
    parts.append(f"[{video}]null[vout]")
    parts.append(f"[{audio}]anull[aout]")
    return ";".join(parts)


def group_clips_by_track(clips: list[ExportClip]) -> dict[int, list[ExportClip]]:
    """Group clips by their track_index."""
    from collections import defaultdict
    grouped = defaultdict(list)
    for clip in clips:
        grouped[clip.track_index].append(clip)
    return {k: sorted(v, key=lambda c: (c.start_seconds, c.asset_id)) for k, v in grouped.items()}


def track_sequence_duration(clips: list[ExportClip]) -> float:
    """Duration of clips on a single track (sequential, with crossfades)."""
    if not clips:
        return 0.0
    return movie_duration(clips)


def multi_track_video_filter(
    tracks: list[ExportTrack],
    clips_by_track: dict[int, list[ExportClip]],
    settings: ExportSettings,
    fades_by_track: dict[int, list[tuple[float, float]]],
    crossfades_by_track: dict[int, list[float]],
) -> str:
    """
    Build filter_complex for multi-track video compositing.
    Video tracks are overlaid in track order (higher index = on top).
    """
    if not tracks:
        return ""

    video_tracks = [t for t in tracks if t.type == "video"]
    if not video_tracks:
        return ""

    parts = []
    # First, build sequence for each video track
    track_outputs = {}
    input_index = 0

    for track in video_tracks:
        track_clips = clips_by_track.get(track.id, [])
        if not track_clips:
            continue

        # Build join filter for this track
        durations = [c.length for c in track_clips]
        crossfades = crossfades_by_track.get(track.id, [])
        fades = fades_by_track.get(track.id, [])

        for i, clip in enumerate(track_clips):
            parts.append(f"[{input_index}:v]settb=AVTB,fps={EXPORT_FPS}[v{input_index}]")
            parts.append(f"[{input_index}:a]asettb=AVTB[a{input_index}]")
            input_index += 1

        if len(durations) == 1:
            track_v = f"v0"
            track_a = f"a0"
            if fades and fades[0][0] > 0:
                parts.append(f"[v0]fade=t=in:st=0:d={fades[0][0]:.3f}[v0f]")
                track_v = "v0f"
            if fades and fades[0][1] > 0:
                dur = durations[0]
                parts.append(f"[{track_v}]fade=t=out:st={max(dur - fades[0][1], 0):.3f}:d={fades[0][1]:.3f}[v0fo]")
                track_v = "v0fo"
        else:
            # Join clips in this track
            track_v, track_a = "v0", "a0"
            length = durations[0]
            for i in range(1, len(durations)):
                fade = crossfades[i - 1] if i - 1 < len(crossfades) else 0
                out_v, out_a = f"vj{i}", f"aj{i}"
                if fade > 0:
                    parts.append(
                        f"[{track_v}][v{i}]xfade=transition=fade:duration={fade:.3f}:"
                        f"offset={max(length - fade, 0):.3f}[{out_v}]"
                    )
                    parts.append(f"[{track_a}][a{i}]acrossfade=d={fade:.3f}[{out_a}]")
                    length += durations[i] - fade
                else:
                    parts.append(f"[{track_v}][{track_a}][v{i}][a{i}]concat=n=2:v=1:a=1[{out_v}][{out_a}]")
                    length += durations[i]
                track_v, track_a = out_v, out_a

        track_outputs[track.id] = (track_v, track_a, track)

    # Now overlay video tracks (bottom to top)
    video_track_ids = sorted([t.id for t in video_tracks], reverse=True)  # bottom first
    if not video_track_ids:
        return ""

    base_v, base_a, base_track = track_outputs[video_track_ids[0]]
    current_v = base_v

    for track_id in video_track_ids[1:]:
        if track_id not in track_outputs:
            continue
        overlay_v, overlay_a, overlay_track = track_outputs[track_id]
        if overlay_track.muted:
            continue  # Skip muted video tracks
        new_v = f"voverlay{track_id}"
        # Apply track volume to overlay
        vol = overlay_track.volume
        if vol != 1.0:
            # Volume doesn't affect video, but we track it for audio
            pass
        parts.append(f"[{current_v}][{overlay_v}]overlay[ {new_v}]")
        current_v = new_v

    parts.append(f"[{current_v}]null[vout]")

    # Audio mixing for video tracks + audio tracks
    audio_inputs = []
    for track_id, (track_v, track_a, track) in track_outputs.items():
        if track.muted:
            continue
        if track.solo:
            # If any track is solo, only solo tracks play
            pass
        audio_inputs.append((track_a, track.volume))

    # Add audio tracks
    audio_tracks = [t for t in tracks if t.type == "audio"]
    for track in audio_tracks:
        track_clips = clips_by_track.get(track.id, [])
        if not track_clips:
            continue
        # Audio tracks already processed as video tracks above (they have both v and a)
        if track.id in track_outputs:
            track_v, track_a, track_obj = track_outputs[track.id]
            if track_obj.muted:
                continue
            audio_inputs.append((track_a, track_obj.volume))

    # Build amix for audio
    if audio_inputs:
        for i, (a_label, vol) in enumerate(audio_inputs):
            if vol != 1.0:
                parts.append(f"[{a_label}]volume={vol:.3f}[a{i}vol]")
                audio_inputs[i] = (f"a{i}vol", 1.0)
        a_labels = "][".join(a for a, _ in audio_inputs)
        parts.append(f"[{a_labels}]amix=inputs={len(audio_inputs)}:duration=longest:normalize=0:dropout_transition=0[aout]")
    else:
        parts.append("anullsrc[aout]")

    return ";".join(parts)


# --------------------------------------------------------------------------
# Low-res preview proxies (for the editor's live preview player)
# --------------------------------------------------------------------------

PROXY_MAX_SIDE = 640  # 640x360 for 16:9 sources, 360x640 for phone video
PROXY_FPS = 15
PROXY_KEYFRAME_SECONDS = 1  # a keyframe every second keeps seeking quick
# Reversing holds every frame in memory: 60 s at 640x360 is about 300 MB.
MAX_REVERSE_PROXY_SECONDS = 60.0


def proxy_args(source: str, output: str, encoder: str, has_audio: bool, reverse: bool = False) -> list[str]:
    """FFmpeg arguments (after the program name) for a small, easy-to-decode
    preview copy of a whole video: at most 640 px, 15 fps, H.264 with a
    keyframe every second, mono AAC. Optionally reversed (for previewing
    reversed clips)."""
    video = [
        f"scale={PROXY_MAX_SIDE}:{PROXY_MAX_SIDE}:force_original_aspect_ratio=decrease:force_divisible_by=2",
        f"fps={PROXY_FPS}",
        "format=yuv420p",
    ]
    if reverse:
        video.append("reverse")
    args = ["-threads", "1", "-filter_threads", "1", "-i", source, "-map", "0:v:0", "-vf", ",".join(video)]
    if encoder == "libx264":
        # Baseline-like settings that decode cheaply on old laptops and phones.
        args += ["-c:v", "libx264", "-preset", "veryfast", "-tune", "fastdecode", "-crf", "30"]
    else:
        args += ["-c:v", encoder, "-b:v", "600k"]
    args += ["-g", str(PROXY_FPS * PROXY_KEYFRAME_SECONDS), "-threads:v", "1"]
    if has_audio:
        audio = ["aresample=44100"] + (["areverse"] if reverse else [])
        args += ["-map", "0:a:0", "-af", ",".join(audio), "-c:a", "aac", "-b:a", "64k", "-ac", "1"]
    else:
        args += ["-an"]
    return args + ["-movflags", "+faststart", output]


# --------------------------------------------------------------------------
# Titles and music (final pass over the joined movie)
# --------------------------------------------------------------------------

TITLE_SIZE = {"small": 0.045, "medium": 0.07, "large": 0.1}
CREDITS_SIZE = 0.045


def _alpha_expression(start: float, end: float, fade: float) -> str:
    if fade <= 0:
        return "1"
    fade = min(fade, (end - start) / 2)
    return (
        f"if(lt(t,{start:.3f}),0,if(lt(t,{start + fade:.3f}),(t-{start:.3f})/{fade:.3f},"
        f"if(lt(t,{end - fade:.3f}),1,if(lt(t,{end:.3f}),({end:.3f}-t)/{fade:.3f},0))))"
    )


# Average width of a bold Arial character as a share of the font size.
CHAR_WIDTH = 0.6


def title_font_size(title: ExportTitle, frame_width: int, frame_height: int) -> int:
    """Size from the frame's short side (so 9:16 Shorts are not oversized),
    shrunk until the longest line fits in 90% of the width."""
    short_side = min(frame_width, frame_height)
    share = CREDITS_SIZE if title.kind == "credits" else TITLE_SIZE[title.size]
    size = short_side * share * (1.4 if frame_height > frame_width else 1.0)
    longest = max((len(line) for line in title.text.splitlines()), default=1)
    fit = frame_width * 0.9 / (max(longest, 1) * CHAR_WIDTH)
    return max(12, int(min(size, fit)))


def title_filter(
    title: ExportTitle,
    index: int,
    frame_height: int,
    font_file: str | None,
    frame_width: int | None = None,
) -> str:
    """drawtext for one title. The text is read from title_<index>.txt in the
    work folder, so no user text ever has to be escaped into the filter."""
    start = title.start_seconds
    end = start + title.duration_seconds
    if title.kind == "credits":
        size = title_font_size(title, frame_width or frame_height * 16 // 9, frame_height)
        # Scroll from below the frame to above it over the duration.
        y = f"h-(t-{start:.3f})/{title.duration_seconds:.3f}*(h+text_h)"
    else:
        size = title_font_size(title, frame_width or frame_height * 16 // 9, frame_height)
        y = {
            "top": "h*0.08",
            "center": "(h-text_h)/2",
            "bottom": "h*0.88-text_h",
        }[title.position]
    options = [
        f"textfile=title_{index}.txt",
        "reload=0",
        f"fontsize={size}",
        f"fontcolor=0x{title.color[1:]}",
        "line_spacing=8",
        "text_align=C",
        "x=(w-text_w)/2",
        f"y={y}",
        "shadowcolor=black@0.7",
        "shadowx=2",
        "shadowy=2",
        f"alpha='{_alpha_expression(start, end, title.fade_seconds if title.kind == 'title' else 0)}'",
        f"enable='between(t,{start:.3f},{end:.3f})'",
    ]
    if font_file:
        options.insert(0, f"fontfile={font_file}")
    return "drawtext=" + ":".join(options)


def music_filter(music: ExportMusic, movie_length: float, music_length: float) -> tuple[str, float]:
    """Filter for input 1 (the music) producing [m]; returns (filter, seconds
    of music actually placed). The caller loops the input if music.loop."""
    start = min(music.start_seconds, movie_length)
    end = min(music.end_seconds or movie_length, movie_length)
    span = max(end - start, 0.0)
    if not music.loop:
        span = min(span, music_length)
    fade_in = min(music.fade_in_seconds, span / 2)
    fade_out = min(music.fade_out_seconds, span / 2)
    delay_ms = int(round(start * 1000))
    parts = [
        f"atrim=0:{span:.3f}",
        "asetpts=N/SR/TB",
        "aresample=48000",
        "aformat=channel_layouts=stereo",
        f"volume={music.volume_percent / 100:.3f}",
    ]
    if fade_in > 0:
        parts.append(f"afade=t=in:st=0:d={fade_in:.3f}")
    if fade_out > 0:
        parts.append(f"afade=t=out:st={max(span - fade_out, 0):.3f}:d={fade_out:.3f}")
    if delay_ms > 0:
        parts.append(f"adelay={delay_ms}|{delay_ms}")
    return f"[1:a]{','.join(parts)}[m]", span


def final_pass_filter(
    titles: list[ExportTitle],
    music: ExportMusic | None,
    movie_length: float,
    music_length: float,
    frame_height: int,
    font_file: str | None,
    subtitle_filter: str | None = None,
    frame_width: int | None = None,
) -> str:
    parts = []
    video_chain = ([subtitle_filter] if subtitle_filter else []) + [
        title_filter(t, i, frame_height, font_file, frame_width) for i, t in enumerate(titles)
    ]
    parts.append(f"[0:v]{','.join(video_chain) if video_chain else 'null'}[vout]")
    if music is not None:
        music_part, _ = music_filter(music, movie_length, music_length)
        parts.append(music_part)
        parts.append("[0:a][m]amix=inputs=2:duration=first:normalize=0:dropout_transition=0[aout]")
    else:
        parts.append("[0:a]anull[aout]")
    return ";".join(parts)


def find_font_file() -> Path | None:
    """A TrueType font for titles. Windows always has Arial; on other systems
    FFmpeg's fontconfig default is used."""
    configured = os.getenv("MOVIE_TITLE_FONT", "").strip()
    candidates = [Path(configured)] if configured else []
    windows = Path(os.environ.get("WINDIR", r"C:\Windows")) / "Fonts"
    candidates += [windows / "arialbd.ttf", windows / "arial.ttf", windows / "segoeui.ttf"]
    candidates += [Path("/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf")]
    for candidate in candidates:
        if candidate.is_file():
            return candidate
    return None


# --------------------------------------------------------------------------
# Music library (audio files)
# --------------------------------------------------------------------------


class AudioAsset(BaseModel):
    id: str
    filename: str
    file_size_bytes: int
    duration_seconds: float
    audio_codec: str
    created_at: datetime


def audio_metadata_from_probe(probe: dict[str, Any]) -> dict[str, Any]:
    """Pick duration and codec out of ffprobe JSON; ValueError if no audio."""
    streams = probe.get("streams") or []
    audio = next((s for s in streams if s.get("codec_type") == "audio"), None)
    if audio is None or not audio.get("codec_name"):
        raise ValueError("no audio stream")
    duration = float((probe.get("format") or {}).get("duration") or audio.get("duration") or 0)
    if not duration > 0:
        raise ValueError("no duration")
    return {"duration_seconds": round(duration, 3), "audio_codec": str(audio["codec_name"])}


# --------------------------------------------------------------------------
# Saved projects (JSON files on D:)
# --------------------------------------------------------------------------

PROJECT_ID = re.compile(r"^[0-9a-f]{32}$")


def projects_root() -> Path:
    """Saved projects folder. MOVIE_PROJECTS_DIR, else D:\\MovieStudio\\projects
    when a D: drive exists, else next to the media library."""
    configured = os.getenv("MOVIE_PROJECTS_DIR", "").strip()
    if configured:
        root = Path(configured).expanduser()
        if not root.is_absolute():
            raise OSError("MOVIE_PROJECTS_DIR must be an absolute path")
    elif os.name == "nt" and Path("D:/").exists():
        root = Path("D:/MovieStudio/projects")
    else:
        root = Path.home() / "Videos" / "MovieStudio" / "projects"
    root.mkdir(parents=True, exist_ok=True)
    return root.resolve()


class ProjectSummary(BaseModel):
    id: str
    name: str
    updated_at: datetime
    clip_count: int = 0


class SaveProjectRequest(BaseModel):
    name: str = Field(min_length=1, max_length=120)
    project: dict[str, Any]


def project_path(project_id: str) -> Path:
    if not PROJECT_ID.match(project_id):
        raise FileNotFoundError(project_id)
    return projects_root() / f"{project_id}.json"


def write_project(project_id: str, request: SaveProjectRequest) -> ProjectSummary:
    data = {
        "format": "movie-studio-project/1",
        "id": project_id,
        "name": request.name.strip(),
        "updated_at": datetime.now(timezone.utc).isoformat(),
        "project": request.project,
    }
    text = json.dumps(data, ensure_ascii=False, indent=1)
    if len(text.encode("utf-8")) > MAX_PROJECT_BYTES:
        raise ValueError("project too large")
    path = project_path(project_id)
    temporary = path.with_name(f".{project_id}.tmp")
    temporary.write_text(text, encoding="utf-8")
    os.replace(temporary, path)
    return summary_of(data)


def summary_of(data: dict[str, Any]) -> ProjectSummary:
    project = data.get("project") or {}
    clips = project.get("timeline") if isinstance(project, dict) else None
    return ProjectSummary(
        id=data["id"],
        name=data.get("name") or "Untitled",
        updated_at=data["updated_at"],
        clip_count=len(clips) if isinstance(clips, list) else 0,
    )


def read_project(project_id: str) -> dict[str, Any]:
    data = json.loads(project_path(project_id).read_text("utf-8"))
    if not isinstance(data, dict) or data.get("format") != "movie-studio-project/1":
        raise ValueError("not a project file")
    return data


def list_projects() -> list[ProjectSummary]:
    summaries = []
    for path in projects_root().glob("*.json"):
        if not PROJECT_ID.match(path.stem):
            continue
        try:
            summaries.append(summary_of(read_project(path.stem)))
        except (OSError, ValueError, KeyError):
            continue  # skip unreadable files rather than hiding all projects
    return sorted(summaries, key=lambda s: s.updated_at, reverse=True)


# --------------------------------------------------------------------------
# Subtitles: offline Whisper (whisper.cpp) and SRT
# --------------------------------------------------------------------------

MAX_SUBTITLES = 2000
SUBTITLE_LANGUAGES = {"auto", "en", "ta", "hi", "te", "ml", "kn", "es", "fr", "de", "ja", "zh"}


class SubtitleCue(BaseModel):
    start_seconds: float = Field(ge=0)
    end_seconds: float = Field(gt=0)
    text: str = Field(min_length=1, max_length=500)

    @field_validator("text")
    @classmethod
    def _clean(cls, value: str) -> str:
        cleaned = " ".join(value.replace("\r", " ").split())
        if not cleaned:
            raise ValueError("Subtitle text is empty.")
        return cleaned


class TranscribeRequest(BaseModel):
    clips: list[ExportClip]
    language: str = "auto"

    @field_validator("language")
    @classmethod
    def _language(cls, value: str) -> str:
        value = value.strip().lower()
        if value not in SUBTITLE_LANGUAGES:
            raise ValueError("Unsupported language.")
        return value


class SrtRequest(BaseModel):
    cues: list[SubtitleCue] = Field(max_length=MAX_SUBTITLES)


def whisper_paths() -> tuple[Path, Path] | None:
    """whisper-cli.exe and the model: WHISPER_CLI_PATH / WHISPER_MODEL_PATH,
    else the D:/Tools/whisper install. None if either is missing."""
    cli = os.getenv("WHISPER_CLI_PATH", "").strip()
    model = os.getenv("WHISPER_MODEL_PATH", "").strip()
    cli_path = Path(cli) if cli else Path(r"D:\Tools\whisper\bin\Release\whisper-cli.exe")
    model_path = Path(model) if model else Path(r"D:\Tools\whisper\models\ggml-base.bin")
    if cli_path.is_file() and model_path.is_file():
        return cli_path, model_path
    return None


def transcription_audio_args(clips: list[dict[str, Any]], crossfades: list[float], output: str) -> list[str]:
    """FFmpeg arguments (after the program name) that build the movie's
    soundtrack as 16 kHz mono WAV, with the same trims and crossfades as the
    export, so subtitle times match the finished movie."""
    args: list[str] = []
    for clip in clips:
        source = clip["end_seconds"] - clip["start_seconds"]
        if clip["has_audio"]:
            args += ["-ss", f"{clip['start_seconds']:.6f}", "-t", f"{source:.6f}", "-i", str(clip["source_path"])]
        else:
            args += ["-f", "lavfi", "-t", f"{source:.6f}", "-i", "anullsrc=channel_layout=mono:sample_rate=16000"]
    parts = []
    for index, clip in enumerate(clips):
        speed = clip.get("speed", 1.0) or 1.0
        duration = output_seconds(clip["start_seconds"], clip["end_seconds"], speed)
        effects = ["aresample=16000", "aformat=channel_layouts=mono"]
        if clip.get("reverse"):
            effects.append("areverse")
        effects += atempo_chain(speed)
        effects += ["apad", f"atrim=0:{duration:.6f}"]
        parts.append(f"[{index}:a]{','.join(effects)}[a{index}]")
    current = "a0"
    for index in range(1, len(clips)):
        out = f"j{index}"
        fade = crossfades[index - 1]
        if fade > 0:
            parts.append(f"[{current}][a{index}]acrossfade=d={fade:.3f}[{out}]")
        else:
            parts.append(f"[{current}][a{index}]concat=n=2:v=0:a=1[{out}]")
        current = out
    parts.append(f"[{current}]anull[out]")
    return args + ["-filter_complex", ";".join(parts), "-map", "[out]", "-c:a", "pcm_s16le", output]


_SRT_TIME = re.compile(r"(\d+):(\d{2}):(\d{2})[,.](\d{3})")


def _srt_seconds(text: str) -> float:
    match = _SRT_TIME.search(text)
    if not match:
        raise ValueError("bad time")
    h, m, s, ms = (int(g) for g in match.groups())
    return h * 3600 + m * 60 + s + ms / 1000


def parse_srt(text: str) -> list[SubtitleCue]:
    cues = []
    for block in re.split(r"\r?\n\s*\r?\n", text.strip()):
        lines = [line for line in block.splitlines() if line.strip()]
        timing = next((i for i, line in enumerate(lines) if "-->" in line), None)
        if timing is None:
            continue
        start_text, end_text = lines[timing].split("-->", 1)
        words = " ".join(lines[timing + 1:]).strip()
        if not words or words in {"[BLANK_AUDIO]", "(silence)"}:
            continue
        try:
            start, end = _srt_seconds(start_text), _srt_seconds(end_text)
        except ValueError:
            continue
        if end > start:
            cues.append(SubtitleCue(start_seconds=round(start, 3), end_seconds=round(end, 3), text=words))
    return cues[:MAX_SUBTITLES]


def _srt_time(seconds: float) -> str:
    total_ms = int(round(seconds * 1000))
    h, rest = divmod(total_ms, 3_600_000)
    m, rest = divmod(rest, 60_000)
    s, ms = divmod(rest, 1000)
    return f"{h:02d}:{m:02d}:{s:02d},{ms:03d}"


def to_srt(cues: list[SubtitleCue]) -> str:
    ordered = sorted(cues, key=lambda c: c.start_seconds)
    return "".join(
        f"{i}\n{_srt_time(c.start_seconds)} --> {_srt_time(c.end_seconds)}\n{c.text}\n\n"
        for i, c in enumerate(ordered, start=1)
    )


def subtitles_filter(frame_height: int) -> str:
    """Burn subs.srt (in the work folder) with readable boxed white text."""
    size = 18 if frame_height <= 1280 else 16
    style = (
        f"FontName=Arial,FontSize={size},PrimaryColour=&H00FFFFFF,"
        "BackColour=&H80000000,BorderStyle=3,Outline=1,Shadow=0,MarginV=28"
    )
    return f"subtitles=subs.srt:fontsdir=fonts:force_style='{style}'"


StudioExportRequest.model_rebuild()
