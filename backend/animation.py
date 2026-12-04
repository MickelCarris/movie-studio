"""Cutout 2D animation engine for AI Movie Studio.

Renders scene specs (JSON) into MP4 using Pillow (frame drawing) + FFmpeg
(encoding). No downloaded assets — all art is drawn with shapes at runtime.

Scene spec JSON format:
  {
    "duration": 10,          # seconds (1–60)
    "fps": 12,               # 8 or 12 (default) or 24
    "background": {"type": "sky|room|street", ...palette overrides},
    "characters": [
      {"id": "kittu", "position": [0.3, 0.6], "scale": 1.0, "facing": "right"}
    ],
    "timeline": {
      "kittu": [
        {"action": "idle",    "start": 0.0, "end": 3.0},
        {"action": "walk_to", "start": 3.0, "end": 6.0, "x": 0.7, "y": 0.6},
        {"action": "wave",    "start": 6.0, "end": 8.0},
        {"action": "talk",    "start": 8.0, "end": 10.0},
        {"action": "emote",   "start": 4.0, "end": 5.0, "emotion": "happy"},
        {"action": "jump",    "start": 2.0, "end": 3.0},
        {"action": "look",    "start": 1.0, "end": 2.0, "direction": "right"},
      ]
    },
    "camera": {"type": "static|pan|zoom", "from_x": 0, "to_x": 0, "from_scale": 1, "to_scale": 1}
  }

Character ids resolve against three built-in sample characters (kittu, meena,
vada) or against a CutoutCharacterSpec JSON saved on the character profile.
"""
from __future__ import annotations

import io
import json
import math
import os
import shutil
import subprocess
import tempfile
import time
import uuid
from dataclasses import dataclass, field
from pathlib import Path
from typing import Any

try:
    from PIL import Image, ImageDraw
    _PILLOW_OK = True
except ImportError:
    _PILLOW_OK = False

# ---------------------------------------------------------------------------
# Scene spec models
# ---------------------------------------------------------------------------

VALID_FPS = {8, 12, 24}
VALID_BACKGROUND_TYPES = {"sky", "room", "street"}
VALID_ACTIONS = {"idle", "walk_to", "look", "jump", "wave", "talk", "emote"}
VALID_EMOTIONS = {"happy", "sad", "angry", "surprised"}
VALID_CAMERA_TYPES = {"static", "pan", "zoom"}
VALID_DIRECTIONS = {"left", "right", "up"}

MAX_DURATION = 60
MAX_CHARACTERS = 6


class SceneValidationError(ValueError):
    pass


def _require(condition: bool, message: str) -> None:
    if not condition:
        raise SceneValidationError(message)


def validate_scene_spec(spec: dict[str, Any]) -> None:
    """Raise SceneValidationError with a clear message if the spec is invalid."""
    _require(isinstance(spec, dict), "Scene spec must be a JSON object.")

    duration = spec.get("duration")
    _require(isinstance(duration, (int, float)) and 0 < duration <= MAX_DURATION,
             f"duration must be a number between 0 and {MAX_DURATION} seconds.")

    fps = spec.get("fps", 12)
    _require(fps in VALID_FPS, f"fps must be one of {sorted(VALID_FPS)}.")

    bg = spec.get("background", {})
    _require(isinstance(bg, dict), "background must be an object.")
    bg_type = bg.get("type", "sky")
    _require(bg_type in VALID_BACKGROUND_TYPES,
             f"background.type must be one of {sorted(VALID_BACKGROUND_TYPES)}.")

    characters = spec.get("characters", [])
    _require(isinstance(characters, list), "characters must be a list.")
    _require(len(characters) <= MAX_CHARACTERS,
             f"Maximum {MAX_CHARACTERS} characters per scene.")
    char_ids = set()
    for i, ch in enumerate(characters):
        _require(isinstance(ch, dict), f"characters[{i}] must be an object.")
        cid = ch.get("id")
        _require(isinstance(cid, str) and cid.strip(),
                 f"characters[{i}].id must be a non-empty string.")
        _require(cid not in char_ids, f"Duplicate character id '{cid}'.")
        char_ids.add(cid)
        pos = ch.get("position", [0.5, 0.6])
        _require(isinstance(pos, list) and len(pos) == 2 and
                 all(isinstance(v, (int, float)) for v in pos),
                 f"characters[{i}].position must be [x, y] floats.")
        scale = ch.get("scale", 1.0)
        _require(isinstance(scale, (int, float)) and 0.1 <= scale <= 3.0,
                 f"characters[{i}].scale must be between 0.1 and 3.0.")
        facing = ch.get("facing", "right")
        _require(facing in {"left", "right"},
                 f"characters[{i}].facing must be 'left' or 'right'.")

    timeline = spec.get("timeline", {})
    _require(isinstance(timeline, dict), "timeline must be an object.")
    for cid, actions in timeline.items():
        _require(cid in char_ids,
                 f"timeline references unknown character '{cid}'.")
        _require(isinstance(actions, list),
                 f"timeline['{cid}'] must be a list.")
        for j, act in enumerate(actions):
            _require(isinstance(act, dict),
                     f"timeline['{cid}'][{j}] must be an object.")
            aname = act.get("action")
            _require(aname in VALID_ACTIONS,
                     f"timeline['{cid}'][{j}].action '{aname}' is not valid; "
                     f"choose from {sorted(VALID_ACTIONS)}.")
            start = act.get("start", 0)
            end = act.get("end", duration)
            _require(isinstance(start, (int, float)) and isinstance(end, (int, float)),
                     f"timeline['{cid}'][{j}] start/end must be numbers.")
            _require(0 <= start < end <= duration,
                     f"timeline['{cid}'][{j}] start/end out of range (0–{duration}).")
            if aname == "walk_to":
                x = act.get("x")
                y = act.get("y")
                _require(isinstance(x, (int, float)) and isinstance(y, (int, float)),
                         f"walk_to['{cid}'][{j}] requires x and y floats.")
            if aname == "emote":
                emotion = act.get("emotion", "happy")
                _require(emotion in VALID_EMOTIONS,
                         f"emote['{cid}'][{j}].emotion must be one of {sorted(VALID_EMOTIONS)}.")
            if aname == "look":
                direction = act.get("direction", "right")
                _require(direction in VALID_DIRECTIONS,
                         f"look['{cid}'][{j}].direction must be one of {sorted(VALID_DIRECTIONS)}.")

    camera = spec.get("camera", {"type": "static"})
    _require(isinstance(camera, dict), "camera must be an object.")
    cam_type = camera.get("type", "static")
    _require(cam_type in VALID_CAMERA_TYPES,
             f"camera.type must be one of {sorted(VALID_CAMERA_TYPES)}.")


# ---------------------------------------------------------------------------
# Built-in character specs  (original designs — not lookalikes of any known character)
# ---------------------------------------------------------------------------
# Each spec defines body_shape, head_shape, skin_color, eye_style, mouth_set,
# hair_style, outfit_color, accent_color, third_color, accessory.

BUILTIN_CHARACTERS: dict[str, dict[str, Any]] = {
    "kittu": {
        "name": "Kittu",
        "body_shape": "slim",
        "head_shape": "circle",
        "skin_color": (255, 210, 170),    # warm peach-orange
        "eye_style": "wide",
        "mouth_set": "cat",
        "hair_style": "cat_ears",          # cat ears on top
        "outfit_color": (255, 120, 50),    # orange top
        "pants_color": (80, 60, 40),       # brown pants
        "accent_color": (255, 210, 0),     # yellow accent
        "third_color": (255, 255, 255),
        "accessory": "tail",
        "blush": True,
        "tail_color": (255, 190, 140),
    },
    "meena": {
        "name": "Meena",
        "body_shape": "slim",
        "head_shape": "oval",
        "skin_color": (210, 165, 110),    # warm brown
        "eye_style": "almond",
        "mouth_set": "human",
        "hair_style": "long",
        "outfit_color": (140, 60, 180),    # purple
        "pants_color": (40, 40, 80),       # dark navy
        "accent_color": (255, 100, 160),   # pink accent
        "third_color": (240, 240, 255),
        "accessory": "glasses",
        "blush": False,
        "hair_color": (40, 20, 10),
    },
    "vada": {
        "name": "Vada",
        "body_shape": "round",
        "head_shape": "round",             # extra-round
        "skin_color": (240, 190, 80),      # golden yellow
        "eye_style": "round",
        "mouth_set": "round",
        "hair_style": "puff",
        "outfit_color": (60, 160, 70),     # green
        "pants_color": (40, 100, 50),      # dark green
        "accent_color": (255, 160, 0),     # orange accent
        "third_color": (255, 255, 200),
        "accessory": "none",
        "blush": True,
    },
}

# ---------------------------------------------------------------------------
# Easing helpers
# ---------------------------------------------------------------------------

def _ease_in_out(t: float) -> float:
    """Smooth cosine ease-in-out for t in [0, 1]."""
    return 0.5 - 0.5 * math.cos(math.pi * t)


def _clamp(value: float, lo: float, hi: float) -> float:
    return max(lo, min(hi, value))


# ---------------------------------------------------------------------------
# Character state at a given time
# ---------------------------------------------------------------------------

@dataclass
class CharacterState:
    x: float = 0.5           # 0–1 canvas fraction
    y: float = 0.6
    scale: float = 1.0
    facing: float = 1.0      # 1 = right, -1 = left
    anim: str = "idle"
    anim_phase: float = 0.0  # 0–1 within current action
    # Mouth shape index (0=closed,1=open,2=wide,3=O,4=E,5=smile)
    mouth: int = 0
    # Blink state: 0=open, 1=blinking
    blink: float = 0.0
    # Breathing offset (small y push)
    breathe: float = 0.0
    # Arm angle for wave
    arm_angle: float = 0.0
    # Leg phase for walk
    leg_phase: float = 0.0
    # Vertical jump offset
    jump_y: float = 0.0
    # Emote
    emote: str = ""
    emote_phase: float = 0.0
    # Look direction offset
    eye_offset_x: float = 0.0


def _mouth_for_talk(t: float, anim_phase: float) -> int:
    """Cycle mouth shapes during talk animation.
    Uses a simple pattern: 0→2→3→1→0 at ~4 Hz."""
    cycle = (t * 4) % 1.0
    if cycle < 0.2:
        return 0  # closed
    elif cycle < 0.4:
        return 2  # wide
    elif cycle < 0.6:
        return 3  # O
    elif cycle < 0.8:
        return 1  # open
    else:
        return 4  # E


def compute_character_state(
    t: float,
    duration: float,
    spec: dict[str, Any],
    actions: list[dict[str, Any]],
    seed: int = 0,
) -> CharacterState:
    """Compute character state at time t."""
    pos = spec.get("position", [0.5, 0.6])
    state = CharacterState(
        x=float(pos[0]),
        y=float(pos[1]),
        scale=float(spec.get("scale", 1.0)),
        facing=1.0 if spec.get("facing", "right") == "right" else -1.0,
    )

    # Apply walk positions first (they update base x,y)
    # We track the last walk endpoint before time t.
    for action in actions:
        if action.get("action") == "walk_to":
            if action.get("end", 0) <= t:
                state.x = float(action.get("x", state.x))
                state.y = float(action.get("y", state.y))

    # Find the active action at time t
    active = None
    for action in sorted(actions, key=lambda a: a.get("start", 0)):
        start = float(action.get("start", 0))
        end = float(action.get("end", duration))
        if start <= t < end:
            active = action
            anim_phase = (t - start) / max(end - start, 0.001)
            state.anim = action.get("action", "idle")
            state.anim_phase = _ease_in_out(anim_phase)

            if state.anim == "walk_to":
                # Interpolate position from previous endpoint to this one
                # Find previous endpoint
                prev_x, prev_y = float(pos[0]), float(pos[1])
                for prev_action in actions:
                    if prev_action.get("action") == "walk_to":
                        if prev_action.get("end", 0) <= start:
                            prev_x = float(prev_action.get("x", prev_x))
                            prev_y = float(prev_action.get("y", prev_y))
                tgt_x = float(action.get("x", state.x))
                tgt_y = float(action.get("y", state.y))
                raw_phase = (t - start) / max(end - start, 0.001)
                ep = _ease_in_out(raw_phase)
                state.x = prev_x + (tgt_x - prev_x) * ep
                state.y = prev_y + (tgt_y - prev_y) * ep
                state.facing = 1.0 if tgt_x >= prev_x else -1.0
                state.leg_phase = t * 6.0  # leg cycle

            elif state.anim == "wave":
                state.arm_angle = math.sin(t * 8.0) * 0.6 + 0.5

            elif state.anim == "jump":
                raw_phase = (t - start) / max(end - start, 0.001)
                state.jump_y = -math.sin(math.pi * raw_phase) * 0.08

            elif state.anim == "talk":
                state.mouth = _mouth_for_talk(t, anim_phase)

            elif state.anim == "emote":
                state.emote = action.get("emotion", "happy")
                state.emote_phase = state.anim_phase

            elif state.anim == "look":
                direction = action.get("direction", "right")
                if direction == "left":
                    state.eye_offset_x = -3.0
                elif direction == "right":
                    state.eye_offset_x = 3.0
                else:
                    state.eye_offset_x = 0.0

            break

    # Idle breathing: subtle sine wave
    state.breathe = math.sin(t * 1.8 + seed * 1.1) * 0.004

    # Blinking: blink every 3 seconds, lasts 0.15 s
    blink_cycle = (t + seed * 1.3) % 3.0
    state.blink = 1.0 if blink_cycle < 0.15 else 0.0

    # Idle arm sway
    if state.anim in {"idle", "look"}:
        state.arm_angle = math.sin(t * 1.0 + seed * 0.7) * 0.08

    return state


# ---------------------------------------------------------------------------
# Drawing helpers
# ---------------------------------------------------------------------------

def _hex(rgb: tuple[int, int, int]) -> str:
    return "#{:02X}{:02X}{:02X}".format(*rgb)


def _shade(rgb: tuple[int, int, int], factor: float) -> tuple[int, int, int]:
    return tuple(int(_clamp(c * factor, 0, 255)) for c in rgb)  # type: ignore


def _lerp_color(a: tuple, b: tuple, t: float) -> tuple:
    return tuple(int(a[i] + (b[i] - a[i]) * t) for i in range(3))  # type: ignore


MOUTH_SHAPES = ["closed", "open", "wide", "O", "E", "smile"]


def _draw_background(
    draw: "ImageDraw.ImageDraw",
    w: int,
    h: int,
    bg: dict[str, Any],
) -> None:
    bg_type = bg.get("type", "sky")

    if bg_type == "sky":
        sky_top = bg.get("sky_top", (100, 180, 255))
        sky_bot = bg.get("sky_bot", (180, 220, 255))
        ground = bg.get("ground", (100, 185, 100))
        horizon = int(h * 0.62)
        # Sky gradient (approximate with bands)
        for row in range(horizon):
            t = row / max(horizon - 1, 1)
            color = _lerp_color(sky_top, sky_bot, t)
            draw.line([(0, row), (w, row)], fill=color)
        # Ground
        draw.rectangle([0, horizon, w, h], fill=ground)
        # Ground stripe
        draw.rectangle([0, horizon, w, horizon + max(4, h // 60)],
                       fill=_shade(ground, 0.85))
        # Simple sun
        sun_r = max(20, w // 20)
        draw.ellipse([w - sun_r * 3, sun_r // 2, w - sun_r, sun_r * 1.5],
                     fill=(255, 240, 100))
        # Simple clouds
        for cx, cy, cr in [(int(w * 0.2), int(h * 0.1), max(18, w // 24)),
                           (int(w * 0.6), int(h * 0.08), max(14, w // 30))]:
            draw.ellipse([cx - cr, cy - cr // 2, cx + cr, cy + cr // 2],
                         fill=(255, 255, 255, 230))
            draw.ellipse([cx - cr // 2, cy - cr, cx + cr // 2, cy],
                         fill=(255, 255, 255, 230))

    elif bg_type == "room":
        wall = bg.get("wall", (230, 215, 200))
        floor_color = bg.get("floor", (170, 140, 110))
        horizon = int(h * 0.6)
        draw.rectangle([0, 0, w, horizon], fill=wall)
        draw.rectangle([0, horizon, w, h], fill=floor_color)
        # Baseboard
        draw.rectangle([0, horizon - max(4, h // 60), w, horizon + max(4, h // 60)],
                       fill=_shade(floor_color, 0.8))
        # Window
        ww = max(60, w // 6)
        wx = int(w * 0.75)
        wy = int(h * 0.1)
        draw.rectangle([wx, wy, wx + ww, wy + int(ww * 1.2)],
                       fill=(190, 230, 255), outline=_shade(wall, 0.6), width=max(2, w // 200))
        draw.line([(wx + ww // 2, wy), (wx + ww // 2, wy + int(ww * 1.2))],
                  fill=_shade(wall, 0.6), width=max(1, w // 300))
        draw.line([(wx, wy + int(ww * 0.6)), (wx + ww, wy + int(ww * 0.6))],
                  fill=_shade(wall, 0.6), width=max(1, w // 300))

    elif bg_type == "street":
        sky_color = bg.get("sky", (100, 160, 220))
        road_color = bg.get("road", (90, 90, 90))
        pavement = bg.get("pavement", (160, 150, 140))
        horizon = int(h * 0.55)
        draw.rectangle([0, 0, w, horizon], fill=sky_color)
        draw.rectangle([0, horizon, w, h], fill=pavement)
        road_top = int(h * 0.58)
        road_w = int(w * 0.6)
        road_x = (w - road_w) // 2
        draw.rectangle([road_x, road_top, road_x + road_w, h], fill=road_color)
        # Road lines
        line_w = max(3, w // 120)
        for lx in range(road_x + road_w // 4, road_x + road_w, road_w // 4):
            draw.rectangle([lx - line_w // 2, road_top + int(h * 0.05),
                             lx + line_w // 2, h], fill=(220, 220, 180))
        # Building silhouettes
        for bx, bw, bh in [(int(w * 0.0), int(w * 0.15), int(h * 0.45)),
                           (int(w * 0.17), int(w * 0.1), int(h * 0.35)),
                           (int(w * 0.73), int(w * 0.12), int(h * 0.4)),
                           (int(w * 0.87), int(w * 0.13), int(h * 0.5))]:
            building_color = _shade(sky_color, 0.65)
            draw.rectangle([bx, horizon - bh, bx + bw, horizon],
                           fill=building_color)
            # Windows
            win_rows = max(2, bh // 20)
            win_cols = max(1, bw // 15)
            for wr in range(win_rows):
                for wc in range(win_cols):
                    wx = bx + wc * (bw // win_cols) + 3
                    wy = horizon - bh + wr * (bh // win_rows) + 3
                    wsize = max(3, bw // (win_cols * 3))
                    draw.rectangle([wx, wy, wx + wsize, wy + wsize],
                                   fill=(255, 240, 180, 180))


def _rotated_offset(dx: float, dy: float, angle: float) -> tuple[float, float]:
    cos_a, sin_a = math.cos(angle), math.sin(angle)
    return dx * cos_a - dy * sin_a, dx * sin_a + dy * cos_a


def _draw_character(
    draw: "ImageDraw.ImageDraw",
    cspec: dict[str, Any],
    state: CharacterState,
    w: int,
    h: int,
    px: float,  # canvas x fraction after camera
    py: float,  # canvas y fraction after camera
) -> None:
    if not _PILLOW_OK:
        return

    # Base pixel position (feet)
    bx = int(px * w)
    by = int((py + state.jump_y + state.breathe) * h)

    # Scale in pixels relative to canvas height
    unit = int(h * 0.12 * state.scale)  # reference unit

    skin = cspec.get("skin_color", (220, 180, 130))
    outfit = cspec.get("outfit_color", (100, 100, 200))
    pants = cspec.get("pants_color", (40, 40, 100))
    accent = cspec.get("accent_color", (255, 200, 0))
    hair_color = cspec.get("hair_color", (40, 20, 10))
    is_round = cspec.get("body_shape") == "round"
    head_round = cspec.get("head_shape") in {"round", "circle"}
    eye_style = cspec.get("eye_style", "round")
    mouth_set = cspec.get("mouth_set", "human")
    hair_style = cspec.get("hair_style", "short")
    accessory = cspec.get("accessory", "none")
    has_blush = cspec.get("blush", False)
    tail_color = cspec.get("tail_color", skin)

    facing = state.facing  # 1 = right, -1 = left

    # Body proportions
    if is_round:
        body_w = int(unit * 1.1)
        body_h = int(unit * 1.1)
        head_r = int(unit * 0.65)
        leg_h = int(unit * 0.6)
    else:
        body_w = int(unit * 0.75)
        body_h = int(unit * 1.0)
        head_r = int(unit * 0.55)
        leg_h = int(unit * 0.75)

    # Feet position → bottom of body
    feet_y = by
    body_top = feet_y - leg_h - body_h
    body_cx = bx
    head_cy = body_top - head_r + int(unit * 0.1)

    # === Tail (behind, draw first) ===
    if accessory == "tail":
        tail_base_x = body_cx + int(-facing * body_w * 0.4)
        tail_base_y = feet_y - int(body_h * 0.5)
        tail_tip_x = tail_base_x + int(-facing * unit * 0.8)
        tail_tip_y = tail_base_y - int(unit * 0.5) + int(math.sin(state.leg_phase) * unit * 0.15)
        for i in range(5):
            t = i / 4
            tx = int(tail_base_x + (tail_tip_x - tail_base_x) * t)
            ty = int(tail_base_y + (tail_tip_y - tail_base_y) * t)
            r = max(2, int(unit * 0.12 * (1 - t * 0.5)))
            draw.ellipse([tx - r, ty - r, tx + r, ty + r], fill=tail_color)
        # Tip puff
        draw.ellipse([tail_tip_x - int(unit * 0.1), tail_tip_y - int(unit * 0.1),
                      tail_tip_x + int(unit * 0.1), tail_tip_y + int(unit * 0.1)],
                     fill=(255, 255, 255))

    # === Legs ===
    leg_offset = int(body_w * 0.25)
    for side in (-1, 1):
        lx = body_cx + side * leg_offset
        swing = math.sin(state.leg_phase + side * math.pi) * int(unit * 0.18) if state.anim == "walk_to" else 0
        draw.rectangle([lx - int(unit * 0.12), feet_y - leg_h + int(swing),
                        lx + int(unit * 0.12), feet_y], fill=pants)
        # Shoe
        shoe_w = int(unit * 0.18)
        shoe_x = lx + int(facing * shoe_w * 0.3) + int(swing * 0.5)
        draw.ellipse([shoe_x - shoe_w, feet_y - int(unit * 0.1),
                      shoe_x + shoe_w, feet_y + int(unit * 0.08)],
                     fill=_shade(pants, 0.7))

    # === Body ===
    bx1 = body_cx - body_w // 2
    bx2 = body_cx + body_w // 2
    by1 = body_top
    by2 = feet_y - leg_h
    draw.ellipse([bx1, by1, bx2, by2], fill=outfit)
    # Outfit detail stripe
    stripe_y = by1 + (by2 - by1) // 3
    draw.rectangle([bx1 + 2, stripe_y, bx2 - 2, stripe_y + max(2, (by2 - by1) // 6)],
                   fill=accent)

    # === Arms ===
    shoulder_y = body_top + int(body_h * 0.25)
    for side in (-1, 1):
        arm_base_x = body_cx + side * (body_w // 2 - 2)
        base_angle = math.pi / 2  # hanging down

        # Wave arm: only the right arm (facing * side > 0)
        if state.anim == "wave" and side * facing > 0:
            ang = -math.pi / 4 - state.arm_angle * math.pi / 2
        else:
            ang = base_angle + state.arm_angle * 0.3 * side

        arm_len = int(unit * 0.65)
        ex = arm_base_x + int(math.sin(ang) * arm_len * side)
        ey = shoulder_y + int(math.cos(ang) * arm_len)
        draw.line([(arm_base_x, shoulder_y), (ex, ey)],
                  fill=outfit, width=max(3, unit // 5))
        # Hand
        hand_r = max(4, unit // 7)
        draw.ellipse([ex - hand_r, ey - hand_r, ex + hand_r, ey + hand_r],
                     fill=skin)

    # === Head ===
    if head_round:
        draw.ellipse([head_cy - head_r + int(head_r * 0.0) - head_r,
                      head_cy - head_r,
                      head_cy - head_r + head_r * 2,
                      head_cy + head_r], fill=skin)
        # Re-draw as proper centered circle
        draw.ellipse([body_cx - head_r, head_cy - head_r,
                      body_cx + head_r, head_cy + head_r], fill=skin)
    else:  # oval
        oval_w = int(head_r * 0.9)
        oval_h = int(head_r * 1.1)
        draw.ellipse([body_cx - oval_w, head_cy - oval_h,
                      body_cx + oval_w, head_cy + oval_h], fill=skin)
        head_r = max(oval_w, oval_h)

    # Neck
    neck_w = max(4, int(unit * 0.12))
    draw.rectangle([body_cx - neck_w, head_cy + int(head_r * 0.7),
                    body_cx + neck_w, body_top + int(unit * 0.1)],
                   fill=skin)

    # === Hair / Ears ===
    hair_dark = cspec.get("hair_color", _shade(skin, 0.5))
    if hair_style == "cat_ears":
        # Cat ears
        ear_base = int(head_r * 0.5)
        for side in (-1, 1):
            ex0 = body_cx + side * int(head_r * 0.55)
            ey0 = head_cy - int(head_r * 0.7)
            pts = [(ex0, ey0), (ex0 + side * ear_base, ey0 - ear_base),
                   (ex0 + side * int(ear_base * 0.1), ey0 - int(ear_base * 0.1))]
            draw.polygon(pts, fill=skin)
            # Inner ear
            pts_in = [(ex0 + side * int(ear_base * 0.2), ey0 - int(ear_base * 0.2)),
                      (ex0 + side * int(ear_base * 0.7), ey0 - int(ear_base * 0.7)),
                      (ex0 + side * int(ear_base * 0.2), ey0 - int(ear_base * 0.2))]
            draw.polygon(pts_in, fill=accent)
        # Spiky fringe
        for spk in range(-2, 3):
            sx = body_cx + spk * int(head_r * 0.3)
            sy = head_cy - int(head_r * 0.65)
            draw.polygon([(sx - 4, sy), (sx, sy - int(head_r * 0.4)), (sx + 4, sy)],
                         fill=hair_dark)

    elif hair_style == "long":
        # Long hair: rectangle down each side
        hw = int(head_r * 0.3)
        hlen = int(head_r * 1.6)
        for side in (-1, 1):
            hx = body_cx + side * int(head_r * 0.65)
            draw.rectangle([hx - hw, head_cy - int(head_r * 0.8),
                             hx + hw, head_cy + hlen], fill=hair_dark)
        # Top hair
        draw.ellipse([body_cx - head_r, head_cy - head_r,
                      body_cx + head_r, head_cy - int(head_r * 0.3)],
                     fill=hair_dark)

    elif hair_style == "puff":
        # Round puff on top
        puff_r = int(head_r * 0.65)
        draw.ellipse([body_cx - puff_r, head_cy - head_r - puff_r + int(head_r * 0.2),
                      body_cx + puff_r, head_cy - int(head_r * 0.3)],
                     fill=hair_dark)

    elif hair_style == "short":
        # Short hair cap
        draw.ellipse([body_cx - head_r, head_cy - head_r,
                      body_cx + head_r, head_cy - int(head_r * 0.4)],
                     fill=hair_dark)

    # === Eyes ===
    eye_y = head_cy - int(head_r * 0.1)
    eye_sep = int(head_r * 0.38)
    ex_off = int(state.eye_offset_x * facing)

    for side in (-1, 1):
        ex = body_cx + side * int(eye_sep * facing) + ex_off
        ey = eye_y

        if state.blink > 0.5:
            # Blink: draw a horizontal line
            draw.line([(ex - int(head_r * 0.12), ey),
                       (ex + int(head_r * 0.12), ey)],
                      fill=(30, 20, 10), width=max(2, unit // 10))
        else:
            if eye_style == "wide":
                er = int(head_r * 0.16)
                draw.ellipse([ex - er, ey - er, ex + er, ey + er],
                             fill=(255, 255, 255))
                pr = int(er * 0.55)
                draw.ellipse([ex - pr + int(facing * 1), ey - pr,
                               ex + pr + int(facing * 1), ey + pr],
                             fill=(30, 20, 10))
                # Shine
                draw.ellipse([ex + int(pr * 0.3), ey - int(pr * 0.4),
                               ex + int(pr * 0.6), ey - int(pr * 0.1)],
                             fill=(255, 255, 255))
            elif eye_style == "almond":
                er_w = int(head_r * 0.17)
                er_h = int(head_r * 0.11)
                draw.ellipse([ex - er_w, ey - er_h, ex + er_w, ey + er_h],
                             fill=(255, 255, 255))
                draw.ellipse([ex - er_h, ey - er_h, ex + er_h, ey + er_h],
                             fill=(40, 20, 10))
            else:  # round
                er = int(head_r * 0.14)
                draw.ellipse([ex - er, ey - er, ex + er, ey + er],
                             fill=(30, 20, 10))
                draw.ellipse([ex + 1, ey - int(er * 0.5),
                               ex + int(er * 0.5), ey], fill=(255, 255, 255))

    # === Mouth ===
    mouth_shape = state.mouth
    mx = body_cx
    my = head_cy + int(head_r * 0.38)
    mw = int(head_r * 0.3)

    if mouth_set == "cat":
        # Cat mouth: W shape
        if mouth_shape in {0, 4, 5}:  # closed / E / smile
            mid_dip = int(head_r * 0.06) if mouth_shape == 5 else 0
            draw.line([(mx - mw, my), (mx, my + mid_dip), (mx + mw, my)],
                      fill=(30, 20, 10), width=max(2, unit // 10))
        else:
            open_h = {1: int(head_r * 0.1), 2: int(head_r * 0.2), 3: int(head_r * 0.18)}.get(mouth_shape, 0)
            draw.arc([mx - mw, my - open_h // 2, mx + mw, my + open_h],
                     start=0, end=180, fill=(30, 20, 10), width=max(2, unit // 10))
    else:
        # Human / round mouth
        if mouth_shape == 0:  # closed
            draw.line([(mx - mw, my), (mx + mw, my)],
                      fill=(30, 20, 10), width=max(2, unit // 10))
        elif mouth_shape == 5:  # smile
            draw.arc([mx - mw, my - int(head_r * 0.08), mx + mw, my + int(head_r * 0.12)],
                     start=0, end=180, fill=(30, 20, 10), width=max(2, unit // 10))
        elif mouth_shape == 3:  # O
            or_ = int(head_r * 0.12)
            draw.ellipse([mx - or_, my - or_, mx + or_, my + or_],
                         outline=(30, 20, 10), width=max(2, unit // 10))
        else:
            open_h = {1: int(head_r * 0.1), 2: int(head_r * 0.22), 4: int(head_r * 0.08)}.get(mouth_shape, 0)
            draw.arc([mx - mw, my - open_h // 2, mx + mw, my + open_h],
                     start=0, end=180, fill=(30, 20, 10), width=max(2, unit // 10))
            if mouth_shape == 2:
                # Show teeth
                draw.rectangle([mx - int(mw * 0.5), my, mx + int(mw * 0.5), my + open_h // 2],
                               fill=(255, 255, 255))

    # === Blush ===
    if has_blush:
        blush_r = int(head_r * 0.15)
        blush_color = (255, 160, 160, 120)
        for side in (-1, 1):
            bx_ = body_cx + side * int(eye_sep * facing * 1.5)
            by_ = eye_y + int(head_r * 0.22)
            draw.ellipse([bx_ - blush_r, by_ - blush_r // 2,
                          bx_ + blush_r, by_ + blush_r // 2],
                         fill=(255, 160, 160))

    # === Glasses ===
    if accessory == "glasses":
        g_w = int(head_r * 0.18)
        g_h = int(head_r * 0.14)
        g_sep = int(eye_sep * facing * 1.0)
        g_y = eye_y
        g_color = (60, 50, 40)
        for side in (-1, 1):
            gx = body_cx + side * g_sep
            draw.rectangle([gx - g_w, g_y - g_h, gx + g_w, g_y + g_h],
                           outline=g_color, width=max(1, unit // 15))
        # Bridge
        draw.line([(body_cx - int(eye_sep * 0.3), g_y),
                   (body_cx + int(eye_sep * 0.3), g_y)],
                  fill=g_color, width=max(1, unit // 20))

    # === Emote bubble ===
    if state.emote and state.emote_phase > 0.1:
        emote_symbols = {
            "happy": "♪", "sad": "...", "angry": "!!", "surprised": "?!",
        }
        symbol = emote_symbols.get(state.emote, "?")
        bubble_x = body_cx + int(facing * head_r * 1.2)
        bubble_y = head_cy - head_r - int(unit * 0.4)
        br = int(unit * 0.35)
        draw.ellipse([bubble_x - br, bubble_y - br, bubble_x + br, bubble_y + br],
                     fill=(255, 255, 255), outline=(180, 180, 180), width=max(1, unit // 15))
        # Tail
        draw.polygon([
            (bubble_x - int(br * 0.3), bubble_y + int(br * 0.7)),
            (bubble_x + int(br * 0.3), bubble_y + int(br * 0.7)),
            (body_cx + int(facing * head_r * 0.3), head_cy - int(head_r * 0.5)),
        ], fill=(255, 255, 255))
        # Text (draw as rectangle proxy since PIL may lack the glyph)
        emote_colors = {
            "happy": (50, 200, 50),
            "sad": (100, 100, 200),
            "angry": (220, 50, 50),
            "surprised": (220, 150, 0),
        }
        ec = emote_colors.get(state.emote, (100, 100, 100))
        dot_r = max(2, int(br * 0.15))
        for di, (ddx, ddy) in enumerate([(-int(br * 0.35), 0), (0, 0), (int(br * 0.35), 0)]):
            if state.emote == "angry" and di == 0:
                # Exclamation marks
                draw.rectangle([bubble_x + ddx - 2, bubble_y + ddy - int(br * 0.4),
                                 bubble_x + ddx + 2, bubble_y + ddy + int(br * 0.1)], fill=ec)
                draw.ellipse([bubble_x + ddx - 2, bubble_y + ddy + int(br * 0.2),
                               bubble_x + ddx + 2, bubble_y + ddy + int(br * 0.35)], fill=ec)
                break
            elif state.emote == "happy":
                draw.arc([bubble_x - int(br * 0.5), bubble_y - int(br * 0.3),
                          bubble_x + int(br * 0.5), bubble_y + int(br * 0.5)],
                         start=0, end=180, fill=ec, width=max(2, dot_r))
                break
            else:
                draw.ellipse([bubble_x + ddx - dot_r, bubble_y + ddy - dot_r,
                               bubble_x + ddx + dot_r, bubble_y + ddy + dot_r], fill=ec)


# ---------------------------------------------------------------------------
# Camera transform
# ---------------------------------------------------------------------------

def _apply_camera(
    camera: dict[str, Any],
    t: float,
    duration: float,
    x: float,
    y: float,
) -> tuple[float, float, float]:
    """Return (canvas_x, canvas_y, scale) after camera transform."""
    cam_type = camera.get("type", "static")
    progress = t / max(duration, 0.001)

    if cam_type == "pan":
        from_x = float(camera.get("from_x", 0.0))
        to_x = float(camera.get("to_x", 0.0))
        offset_x = from_x + (to_x - from_x) * _ease_in_out(progress)
        return x - offset_x, y, 1.0

    if cam_type == "zoom":
        from_scale = float(camera.get("from_scale", 1.0))
        to_scale = float(camera.get("to_scale", 1.5))
        scale = from_scale + (to_scale - from_scale) * _ease_in_out(progress)
        # Zoom around center (0.5, 0.5)
        cx = 0.5 + (x - 0.5) * scale
        cy = 0.5 + (y - 0.5) * scale
        return cx, cy, scale

    return x, y, 1.0


# ---------------------------------------------------------------------------
# Frame renderer
# ---------------------------------------------------------------------------

def render_frame(
    spec: dict[str, Any],
    t: float,
    width: int,
    height: int,
    character_specs: dict[str, dict[str, Any]],
) -> "Image.Image":
    if not _PILLOW_OK:
        raise RuntimeError("Pillow is required for animation rendering.")

    img = Image.new("RGB", (width, height), (0, 0, 0))
    draw = ImageDraw.Draw(img, "RGBA")

    duration = float(spec.get("duration", 10))
    bg = spec.get("background", {"type": "sky"})
    camera = spec.get("camera", {"type": "static"})

    _draw_background(draw, width, height, bg)

    # Sort characters by y position (farther back = smaller y = drawn first)
    char_defs = spec.get("characters", [])
    timeline = spec.get("timeline", {})

    char_states: list[tuple[dict[str, Any], CharacterState]] = []
    for i, ch in enumerate(char_defs):
        cid = ch.get("id", "")
        cspec = character_specs.get(cid, BUILTIN_CHARACTERS.get(cid, {}))
        actions = timeline.get(cid, [])
        state = compute_character_state(t, duration, ch, actions, seed=i)
        cam_x, cam_y, _ = _apply_camera(camera, t, duration, state.x, state.y)
        char_states.append((cspec, state, cam_x, cam_y))

    # Draw back to front (sort by canvas y)
    char_states.sort(key=lambda x: x[3])  # sort by cam_y ascending = farther back

    for entry in char_states:
        cspec, state, cam_x, cam_y = entry
        _draw_character(draw, cspec, state, width, height, cam_x, cam_y)

    return img


# ---------------------------------------------------------------------------
# Full scene render (frames + FFmpeg)
# ---------------------------------------------------------------------------

def render_scene(
    spec: dict[str, Any],
    output_path: Path,
    ffmpeg_path: str,
    h264_encoder: str,
    width: int,
    height: int,
    fps: int,
    character_specs: dict[str, dict[str, Any]] | None = None,
    progress_callback=None,
) -> dict[str, Any]:
    """Render a scene spec to MP4. Returns timing stats."""
    if not _PILLOW_OK:
        raise RuntimeError("Pillow is not installed. Run: pip install Pillow")

    duration = float(spec.get("duration", 10))
    total_frames = int(math.ceil(duration * fps))
    char_specs = character_specs or {}
    ss_factor = 2  # 2× supersampling

    start_time = time.monotonic()
    frames_dir = output_path.parent / f".frames-{uuid.uuid4().hex[:8]}"
    frames_dir.mkdir(parents=True, exist_ok=True)

    try:
        for frame_idx in range(total_frames):
            t = frame_idx / fps
            frame = render_frame(
                spec, t, width * ss_factor, height * ss_factor, char_specs
            )
            # Downscale to output resolution
            frame = frame.resize((width, height), Image.LANCZOS)
            frame_path = frames_dir / f"frame_{frame_idx:06d}.png"
            frame.save(frame_path, "PNG")

            if progress_callback:
                progress_callback(frame_idx + 1, total_frames)

        # Encode with FFmpeg
        cmd = [
            ffmpeg_path,
            "-y",
            "-framerate", str(fps),
            "-i", str(frames_dir / "frame_%06d.png"),
            "-c:v", h264_encoder,
            "-pix_fmt", "yuv420p",
            "-crf", "23",
            "-preset", "fast" if h264_encoder == "libx264" else "",
            "-movflags", "+faststart",
            str(output_path),
        ]
        # Remove empty preset arg for libopenh264
        cmd = [c for c in cmd if c]

        result = subprocess.run(
            cmd,
            capture_output=True,
            timeout=300,
        )
        if result.returncode != 0:
            raise RuntimeError(
                f"FFmpeg failed: {result.stderr.decode('utf-8', errors='replace')[:500]}"
            )

    finally:
        shutil.rmtree(frames_dir, ignore_errors=True)

    elapsed = time.monotonic() - start_time
    sps = duration / max(elapsed, 0.001)  # seconds of video per second of render time
    return {
        "total_frames": total_frames,
        "elapsed_seconds": round(elapsed, 2),
        "seconds_per_second": round(sps, 2),
        "output_path": str(output_path),
    }


# ---------------------------------------------------------------------------
# Job store (in-memory, same pattern as export jobs)
# ---------------------------------------------------------------------------

ANIMATION_JOBS: dict[str, dict[str, Any]] = {}


def _new_job(spec: dict[str, Any], mode: str) -> str:
    job_id = uuid.uuid4().hex
    ANIMATION_JOBS[job_id] = {
        "id": job_id,
        "status": "queued",
        "progress_frames": 0,
        "total_frames": 0,
        "error": None,
        "output_path": None,
        "spec": spec,
        "mode": mode,
        "created_at": time.time(),
        "elapsed_seconds": None,
        "seconds_per_second": None,
    }
    return job_id


def get_job(job_id: str) -> dict[str, Any] | None:
    return ANIMATION_JOBS.get(job_id)


def _resolve_dimensions(mode: str, spec: dict[str, Any]) -> tuple[int, int, int]:
    if mode == "preview":
        return 320, 180, spec.get("fps", 12) if spec.get("fps", 12) <= 12 else 8
    # Final: 720p default
    fps = spec.get("fps", 12)
    return 1280, 720, fps
