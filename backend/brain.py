"""Movie Brain AI: turns plain sentences into checked editor actions.

The AI never acts on its own. It only translates the user's sentence into a
list of actions from the fixed ACTIONS vocabulary below. Every action is then
checked against the real project state (clips, files, times) before it is
returned. Problems become a "clarify" action that asks the user, never a guess.
The Flutter app still shows the plan and asks for approval before anything
destructive happens.

Providers:
- "ollama" (default): a small local model, free, offline, no API key.
- "gemini" (optional): Google's free tier; needs GEMINI_API_KEY and internet.
"""

from __future__ import annotations

import json
import os
import re
from typing import Annotated, Any, Callable, Literal

try:
    from . import music_pack
except ImportError:
    import music_pack  # type: ignore[no-redef]

import httpx
from pydantic import BaseModel, Field, ValidationError

DEFAULT_OLLAMA_URL = "http://127.0.0.1:11434"
# Chosen for a CPU-only laptop with 8 GB RAM: a 1.9 GB download that leaves
# memory for the app, FFmpeg and the browser. Upgrade with
# MOVIE_BRAIN_MODEL=qwen3.5:4b-q4_K_M if you have more free RAM.
DEFAULT_OLLAMA_MODEL = "qwen3.5:2b-q4_K_M"
MAX_ACTIONS = 8
# Same limits as the exporter (backend/studio.py).
MIN_SPEED = 0.25
MAX_SPEED = 4.0
MAX_REVERSE_SECONDS = 20.0
MAX_SHOTS = 30

Provider = Literal["ollama", "gemini"]

# --------------------------------------------------------------------------
# The fixed action vocabulary
# --------------------------------------------------------------------------

ACTIONS: dict[str, str] = {
    "add_clip": "asset (library file name)",
    "remove_clip": "clip (sequence position, 1 = first)",
    "trim_clip": "clip, start, end (seconds inside that clip)",
    "split_clip": "clip, at (seconds inside that clip)",
    "reorder_clip": "clip, to_position",
    "set_volume": "target (clip, music or movie), clip (when target is clip), volume_percent (100 normal, 0 mute)",
    "add_music": "music (a file from music_files), volume_percent, start, end (seconds of the movie; leave out for the whole movie)",
    "fade": "target (clip, music or movie), clip (when target is clip), direction (in, out or both), seconds",
    "add_title": "text, placement (start, end or at), at (seconds, only with placement at), duration_seconds, screen_position (top, center, bottom), size (small, medium, large), color (#RRGGBB)",
    "add_credits": "text (the credit lines, separated by newlines)",
    "add_transition": "clip (the transition goes after this clip; leave out for all clips), style (crossfade, fade_black or cut), seconds",
    "set_speed": "clip (leave out for every clip), speed (1 normal, 0.5 slow motion, 2 fast forward; 0.25 to 4), reverse (true to play backwards, false to play forwards again)",
    "make_subtitles": "language (the spoken language, e.g. English, Tamil, Hindi; leave out if not said)",
    "set_export": "resolution (720p or 1080p), aspect (16:9 for YouTube, 9:16 for Shorts/phone), fit (pad or crop)",
    "export": "no fields",
    "undo": "no fields",
    "redo": "no fields",
    "write_story": "idea, genre, title",
    "create_character": "name, role, description",
    "edit_character": "name (existing character), field (which field to change: appearance/hairstyle/clothing/personality/voiceDescription/storyRole/age), new_value (the replacement text)",
    "add_character_to_scene": "name (existing character), scene (scene title to add them to)",
    "auto_edit": "target_seconds, style (cinematic, fast-paced, documentary, relaxed)",
    "generate_shotlist": "idea (leave out to use the current story), max_shots",
    "make_film": "no fields (open the step-by-step Make Film guide)",
    "auto_music": "mood (calm, happy, funny, sad, tense, epic or mystery) — picks a licensed track from the music pack for the film; clarifies if none matches",
    "add_still": "asset (image file name from the library, e.g. harbour.png), seconds (how long to show it, default 4), move (zoom_in, zoom_out, pan_left, pan_right, or none)",
    "clarify": "question (when the request is unclear or refers to something missing)",
    "add_voiceover": "text (the words to speak), voice_id (optional: ta-IN-PallaviNeural, ta-IN-ValluvarNeural, en-US-AriaNeural, en-US-GuyNeural; default en-US-AriaNeural), clip (optional: add after this clip, 1 = first)",
    "set_cinematic": "color_grade (warm, cold, neutral_film or none), letterbox (true/false), grain (true/false), loudness_normalize (true/false), fade_in_seconds (0–5), fade_out_seconds (0–5)",
    "smart_vlog": "style (vlog, travel, food, review, documentary — default vlog), duration_seconds (target length, default 90), mood (epic, calm, happy, funny, sad — default epic), voiceover (true/false — add AI narration, default true), title (optional: title text to show at start)",
    "apply_effect": "clip (position 1-based, leave out for selected/first clip), effect (blur, sharpen, brightness, contrast, saturation, hue, vignette, denoise, zoom_pan, color_grade, chroma_key), amount (default 1.0), preset (for color_grade: warm, cold, bw, fade, vintage, neutral_film)",
}

ActionName = Literal[
    "add_clip",
    "remove_clip",
    "trim_clip",
    "split_clip",
    "reorder_clip",
    "set_volume",
    "add_music",
    "fade",
    "add_title",
    "add_credits",
    "add_transition",
    "set_speed",
    "make_subtitles",
    "set_export",
    "export",
    "undo",
    "redo",
    "write_story",
    "create_character",
    "edit_character",
    "add_character_to_scene",
    "auto_edit",
    "generate_shotlist",
    "make_film",
    "auto_music",
    "add_still",
    "clarify",
    "add_voiceover",
    "set_cinematic",
    "smart_vlog",
    "apply_effect",
]

# Languages Whisper's multilingual "base" model is offered for (same list as
# studio.SUBTITLE_LANGUAGES). Names and codes both map to the code.
SUBTITLE_LANGUAGE_NAMES = {
    "auto": "auto", "automatic": "auto", "detect": "auto", "any": "auto",
    "english": "en", "en": "en", "tamil": "ta", "ta": "ta", "hindi": "hi", "hi": "hi",
    "telugu": "te", "te": "te", "malayalam": "ml", "ml": "ml", "kannada": "kn", "kn": "kn",
    "spanish": "es", "es": "es", "french": "fr", "fr": "fr", "german": "de", "de": "de",
    "japanese": "ja", "ja": "ja", "chinese": "zh", "mandarin": "zh", "zh": "zh",
}
SUBTITLE_LANGUAGE_LABELS = {
    "auto": "detect the language", "en": "English", "ta": "Tamil", "hi": "Hindi",
    "te": "Telugu", "ml": "Malayalam", "kn": "Kannada", "es": "Spanish", "fr": "French",
    "de": "German", "ja": "Japanese", "zh": "Chinese",
}
_LANGUAGE_IN_TEXT = re.compile(
    r"\b(english|tamil|hindi|telugu|malayalam|kannada|spanish|french|german|japanese|chinese|mandarin)\b",
    re.IGNORECASE,
)


def subtitle_language(value: str | None) -> str | None:
    """Whisper language code for a name or code; 'auto' when not given;
    None when it is a language that isn't offered."""
    text = (value or "").strip().lower()
    if not text:
        return "auto"
    return SUBTITLE_LANGUAGE_NAMES.get(text)


AUTO_EDIT_STYLES = {"cinematic", "fast-paced", "documentary", "relaxed"}
TRANSITION_STYLES = {"crossfade", "fade_black", "cut"}
COLOR_NAMES = {
    "white": "#FFFFFF", "black": "#000000", "red": "#FF3B30", "yellow": "#FFD60A",
    "gold": "#FFC857", "orange": "#FF9500", "green": "#34C759", "blue": "#0A84FF",
    "purple": "#AF52DE", "pink": "#FF2D55", "grey": "#8E8E93", "gray": "#8E8E93",
}


class BrainAction(BaseModel):
    """One action. The schema is flat so small local models fill it reliably."""

    action: ActionName
    asset: str | None = None
    clip: int | None = None
    start: float | None = None
    end: float | None = None
    at: float | None = None
    to_position: int | None = None
    target: str | None = None
    volume_percent: float | None = None
    music: str | None = None
    direction: str | None = None
    seconds: float | None = None
    text: str | None = None
    placement: str | None = None
    duration_seconds: float | None = None
    screen_position: str | None = None
    size: str | None = None
    color: str | None = None
    resolution: str | None = None
    aspect: str | None = None
    fit: str | None = None
    idea: str | None = None
    genre: str | None = None
    title: str | None = None
    name: str | None = None
    role: str | None = None
    description: str | None = None
    field: str | None = None
    new_value: str | None = None
    target_seconds: float | None = None
    style: str | None = None
    max_shots: int | None = None
    language: str | None = None
    speed: float | None = None
    reverse: bool | None = None
    voice_id: str | None = None
    question: str | None = None
    scene: str | None = None
    mood: str | None = None
    move: str | None = None
    # set_cinematic fields
    color_grade: str | None = None
    letterbox: bool | None = None
    grain: bool | None = None
    loudness_normalize: bool | None = None
    fade_in_seconds: float | None = None
    fade_out_seconds: float | None = None
    # smart_vlog fields
    voiceover: bool | None = None
    # duration_seconds alias (smart_vlog uses it, target_seconds for auto_edit)
    # smart_vlog reads target_seconds for duration
    # apply_effect fields
    effect: str | None = None
    amount: float | None = None
    preset: str | None = None


class BrainActionList(BaseModel):
    actions: list[BrainAction]


# --------------------------------------------------------------------------
# Project state sent by the app
# --------------------------------------------------------------------------


class ContextAsset(BaseModel):
    filename: str
    duration_seconds: float = 0


class ContextClip(BaseModel):
    position: int
    filename: str
    start_seconds: float = 0
    end_seconds: float = 0
    source_duration_seconds: float = 0
    speed: float = 1.0
    reversed: bool = False

    @property
    def movie_seconds(self) -> float:
        return max(self.end_seconds - self.start_seconds, 0) / (self.speed or 1.0)


class BrainContext(BaseModel):
    assets: list[ContextAsset] = Field(default_factory=list)
    timeline: list[ContextClip] = Field(default_factory=list)
    characters: list[str] = Field(default_factory=list)
    has_story: bool = False
    story_title: str | None = None
    story_genre: str | None = None
    story_mood: str | None = None
    music_files: list[ContextAsset] = Field(default_factory=list)
    has_music: bool = False
    title_count: int = 0
    # Scene titles for add_character_to_scene validation.
    scenes: list[str] = Field(default_factory=list)
    workspace: str | None = Field(default=None, max_length=64)
    selected_assets: list[Annotated[str, Field(max_length=255)]] = Field(
        default_factory=list,
        max_length=10,
    )
    recent_instructions: list[Annotated[str, Field(max_length=400)]] = Field(
        default_factory=list,
        max_length=6,
    )

    @property
    def movie_seconds(self) -> float:
        return sum(c.movie_seconds for c in self.timeline)


class InterpretRequest(BaseModel):
    text: str = Field(min_length=1, max_length=2000)
    context: BrainContext = Field(default_factory=BrainContext)
    provider: Provider | None = None


class ShotlistRequest(BaseModel):
    story: str | None = Field(default=None, max_length=40_000)
    idea: str | None = Field(default=None, max_length=2000)
    title: str | None = None
    max_shots: int = Field(default=8, ge=1, le=MAX_SHOTS)
    provider: Provider | None = None


class Shot(BaseModel):
    number: int
    scene: str = ""
    description: str
    camera: str = ""
    duration_seconds: float = 4
    characters: list[str] = Field(default_factory=list)


class ShotList(BaseModel):
    shots: list[Shot]


# --------------------------------------------------------------------------
# Errors with user-facing messages
# --------------------------------------------------------------------------


class BrainAIError(Exception):
    def __init__(self, code: str, message: str, http_status: int = 503):
        super().__init__(message)
        self.code = code
        self.message = message
        self.http_status = http_status

    def as_detail(self) -> dict[str, str]:
        return {"code": self.code, "message": self.message}


def ollama_not_running_error() -> BrainAIError:
    return BrainAIError(
        "ollama_not_running",
        "The local AI (Ollama) isn't running. Open Ollama from the Start menu "
        "(or run `ollama serve` in PowerShell), wait a few seconds, then try "
        "again.",
    )


def ollama_model_missing_error(model: str) -> BrainAIError:
    return BrainAIError(
        "ollama_model_missing",
        f"The local AI model '{model}' isn't installed yet. In PowerShell run: "
        f"ollama pull {model}",
    )


# --------------------------------------------------------------------------
# Settings
# --------------------------------------------------------------------------


def default_provider() -> Provider:
    value = os.getenv("MOVIE_BRAIN_PROVIDER", "ollama").strip().lower()
    return "gemini" if value == "gemini" else "ollama"


def ollama_url() -> str:
    # An empty setting means "use the default", not "no URL".
    return (os.getenv("OLLAMA_URL") or "").strip().rstrip("/") or DEFAULT_OLLAMA_URL


def ollama_model() -> str:
    return (os.getenv("MOVIE_BRAIN_MODEL") or "").strip() or DEFAULT_OLLAMA_MODEL


def _float_env(name: str, default: float) -> float:
    try:
        value = float(os.getenv(name, ""))
    except ValueError:
        return default
    return value if value > 0 else default


# --------------------------------------------------------------------------
# Ollama
# --------------------------------------------------------------------------


def _ollama_post(path: str, payload: dict[str, Any], timeout: float) -> dict[str, Any]:
    model = payload.get("model", "")
    try:
        response = httpx.post(f"{ollama_url()}{path}", json=payload, timeout=timeout)
    except httpx.ConnectError:
        raise ollama_not_running_error() from None
    except httpx.TimeoutException:
        raise BrainAIError(
            "ai_timeout",
            "The local AI took too long. The first request after starting "
            "Ollama loads the model and is slowest; please try again.",
            504,
        ) from None
    except httpx.HTTPError:
        raise ollama_not_running_error() from None

    if response.status_code == 404 and "not found" in response.text.lower():
        raise ollama_model_missing_error(model)
    if response.status_code != 200:
        raise BrainAIError(
            "ai_error",
            f"The local AI returned an error (HTTP {response.status_code}).",
            502,
        )
    try:
        return response.json()
    except ValueError:
        raise BrainAIError("ai_bad_output", "The local AI gave an unreadable reply.", 502) from None


def ollama_chat_json(system: str, user: str, schema: dict[str, Any]) -> str:
    data = _ollama_post(
        "/api/chat",
        {
            "model": ollama_model(),
            "messages": [
                {"role": "system", "content": system},
                {"role": "user", "content": user},
            ],
            "format": schema,
            "stream": False,
            "think": False,
            "keep_alive": "30m",
            "options": {"temperature": 0, "num_ctx": 4096},
        },
        timeout=_float_env("MOVIE_BRAIN_TIMEOUT_SECONDS", 120),
    )
    return str((data.get("message") or {}).get("content") or "")


def ollama_generate_text(prompt: str) -> str:
    """Free-form text (used by Story Writer when the local AI is chosen)."""
    data = _ollama_post(
        "/api/chat",
        {
            "model": ollama_model(),
            "messages": [{"role": "user", "content": prompt}],
            "stream": False,
            "think": False,
            "keep_alive": "30m",
            "options": {"temperature": 0.8, "num_ctx": 4096, "num_predict": 1500},
        },
        timeout=_float_env("OLLAMA_STORY_TIMEOUT_SECONDS", 570),
    )
    text = str((data.get("message") or {}).get("content") or "").strip()
    return text or "No story was returned."


def ollama_status() -> dict[str, Any]:
    model = ollama_model()
    status: dict[str, Any] = {
        "url": ollama_url(),
        "model": model,
        "running": False,
        "model_installed": False,
        "message": "",
    }
    try:
        response = httpx.get(f"{ollama_url()}/api/tags", timeout=3)
        response.raise_for_status()
        names = {m.get("name", "") for m in response.json().get("models", [])}
    except (httpx.HTTPError, ValueError):
        status["message"] = ollama_not_running_error().message
        return status
    status["running"] = True
    wanted = model if ":" in model else f"{model}:latest"
    status["model_installed"] = wanted in names or model in names
    status["message"] = (
        "Local AI is ready."
        if status["model_installed"]
        else ollama_model_missing_error(model).message
    )
    return status


# --------------------------------------------------------------------------
# Gemini (optional)
# --------------------------------------------------------------------------

GeminiCall = Callable[[str], str]


def gemini_json_caller(client: Any, model: str) -> GeminiCall | None:
    if client is None:
        return None

    def call(prompt: str) -> str:
        try:
            response = client.models.generate_content(
                model=model,
                contents=prompt,
                config={"response_mime_type": "application/json", "temperature": 0},
            )
        except Exception:
            # SDK errors can contain account details; keep the message generic.
            raise BrainAIError(
                "gemini_unavailable",
                "Gemini is unavailable right now. Check your internet "
                "connection, or switch to the local AI (Ollama).",
            ) from None
        return response.text or ""

    return call


def _gemini_not_configured() -> BrainAIError:
    return BrainAIError(
        "gemini_not_configured",
        "Gemini is optional and is not set up. Add GEMINI_API_KEY to "
        "backend/.env and restart the backend, or use the local AI (Ollama).",
    )


# --------------------------------------------------------------------------
# Interpreting a sentence
# --------------------------------------------------------------------------

# Worked examples. Small local models copy examples far more reliably than
# they follow rules, so each common mistake seen in the live check has one.
EXAMPLES = [
    ("remove the last clip and save it as a video",
     [{"action": "remove_clip", "clip": 3}, {"action": "export"}]),
    ("make clip 3 a bit shorter",
     [{"action": "clarify", "question": "How many seconds long should clip 3 be?"}]),
    ("trim clip 2 to 6 seconds",
     [{"action": "trim_clip", "clip": 2, "start": 0, "end": 6}]),
    ("then do a 45 second fast-paced edit",
     [{"action": "auto_edit", "target_seconds": 45, "style": "fast-paced"}]),
    ("create a scary movie about a ghost ship",
     [{"action": "write_story", "idea": "a ghost ship", "genre": "Horror", "title": "The Ghost Ship"}]),
    ("put music under the whole movie",
     [{"action": "add_music", "music": "<first name in music_files>", "volume_percent": 40}]),
    ("turn the music down",
     [{"action": "set_volume", "target": "music", "volume_percent": 30}]),
    ("mute clip 2",
     [{"action": "set_volume", "target": "clip", "clip": 2, "volume_percent": 0}]),
    ("fade everything out at the finish",
     [{"action": "fade", "target": "movie", "direction": "out", "seconds": 2}]),
    ("put a title 'Sunrise' at the beginning",
     [{"action": "add_title", "text": "Sunrise", "placement": "start", "duration_seconds": 3}]),
    ("show a yellow title 'Goodbye' when the movie finishes",
     [{"action": "add_title", "text": "Goodbye", "placement": "end", "duration_seconds": 3, "color": "#FFD60A"}]),
    ("crossfade between all the clips",
     [{"action": "add_transition", "style": "crossfade", "seconds": 1}]),
    ("play clip 3 at half speed",
     [{"action": "set_speed", "clip": 3, "speed": 0.5}]),
    ("make everything four times faster",
     [{"action": "set_speed", "speed": 4}]),
    ("run clip 1 backwards",
     [{"action": "set_speed", "clip": 1, "reverse": True}]),
    ("caption what the actors say",
     [{"action": "make_subtitles"}]),
    ("write subtitles for the Tamil dialogue",
     [{"action": "make_subtitles", "language": "Tamil"}]),
    ("add Tamil voiceover saying hello",
     [{"action": "add_voiceover", "text": "வணக்கம்", "voice_id": "ta-IN-PallaviNeural"}]),
    ("narrate the opening in English using the male voice",
     [{"action": "add_voiceover", "text": "In a world where nothing is impossible…", "voice_id": "en-US-GuyNeural"}]),
    ("make it a YouTube Short in 1080p",
     [{"action": "set_export", "resolution": "1080p", "aspect": "9:16"}]),
    ("undo that", [{"action": "undo"}]),
    ("give Zara a leather jacket",
     [{"action": "edit_character", "name": "Zara", "field": "clothing", "new_value": "leather jacket"}]),
    ("change Unit 7's personality to cold and calculating",
     [{"action": "edit_character", "name": "Unit 7", "field": "personality", "new_value": "cold and calculating"}]),
    ("put Callum in the harbour scene",
     [{"action": "add_character_to_scene", "name": "Callum", "scene": "harbour"}]),
    ("add Tomas Reyes to the jungle scene",
     [{"action": "add_character_to_scene", "name": "Tomas Reyes", "scene": "jungle"}]),
    ("let's make a film",
     [{"action": "make_film"}]),
    ("open the make film guide",
     [{"action": "make_film"}]),
    ("add some peaceful background music",
     [{"action": "auto_music", "mood": "calm"}]),
    ("the scene needs something dramatic, pick music for me",
     [{"action": "auto_music", "mood": "epic"}]),
    ("show harbour.png for 5 seconds with a slow zoom in",
     [{"action": "add_still", "asset": "harbour.png", "seconds": 5, "move": "zoom_in"}]),
    ("add landscape.jpg to the sequence for 3 seconds",
     [{"action": "add_still", "asset": "landscape.jpg", "seconds": 3, "move": "none"}]),
    ("make the colours warm and add film grain",
     [{"action": "set_cinematic", "color_grade": "warm", "grain": True}]),
    ("cinematic finish: letterbox + cold grade + loudness normalize",
     [{"action": "set_cinematic", "letterbox": True, "color_grade": "cold", "loudness_normalize": True}]),
    ("remove all cinematic effects",
     [{"action": "set_cinematic", "color_grade": "none", "letterbox": False, "grain": False, "loudness_normalize": False}]),
    ("make this vlog stunning",
     [{"action": "smart_vlog", "style": "vlog", "duration_seconds": 90, "mood": "epic", "voiceover": True}]),
    ("make this travel video amazing with a 2 minute cut",
     [{"action": "smart_vlog", "style": "travel", "duration_seconds": 120, "mood": "happy", "voiceover": True}]),
    ("turn my food clips into an awesome video called Street Food Diaries",
     [{"action": "smart_vlog", "style": "food", "duration_seconds": 60, "mood": "happy", "voiceover": True, "title": "Street Food Diaries"}]),
    ("make it better",
     [{"action": "smart_vlog", "style": "vlog", "duration_seconds": 90, "mood": "epic", "voiceover": True}]),
    ("make it awesome",
     [{"action": "smart_vlog", "style": "vlog", "duration_seconds": 90, "mood": "epic", "voiceover": True}]),
    ("blur clip 2",
     [{"action": "apply_effect", "clip": 2, "effect": "blur", "amount": 1.0}]),
    ("add a warm color grade to clip 1",
     [{"action": "apply_effect", "clip": 1, "effect": "color_grade", "amount": 1.0, "preset": "warm"}]),
    ("make clip 3 black and white",
     [{"action": "apply_effect", "clip": 3, "effect": "color_grade", "amount": 1.0, "preset": "bw"}]),
    ("add vignette to the first clip",
     [{"action": "apply_effect", "clip": 1, "effect": "vignette", "amount": 1.0}]),
    ("sharpen clip 2 and add a cold grade to clip 3",
     [{"action": "apply_effect", "clip": 2, "effect": "sharpen", "amount": 1.5},
      {"action": "apply_effect", "clip": 3, "effect": "color_grade", "amount": 1.0, "preset": "cold"}]),
    ("add ken burns zoom to clip 1",
     [{"action": "apply_effect", "clip": 1, "effect": "zoom_pan", "amount": 0.1}]),
    ("remove green screen from clip 2",
     [{"action": "apply_effect", "clip": 2, "effect": "chroma_key", "amount": 0.15}]),
    ("denoise clip 1",
     [{"action": "apply_effect", "clip": 1, "effect": "denoise", "amount": 1.0}]),
    ("add vintage look to clip 2",
     [{"action": "apply_effect", "clip": 2, "effect": "color_grade", "amount": 1.0, "preset": "vintage"}]),
    # Multi-step chaining examples — show the AI how to combine actions for creative requests
    ("make it look cinematic",
     [{"action": "auto_edit", "style": "cinematic"},
      {"action": "set_cinematic", "color_grade": "warm", "letterbox": True, "grain": True},
      {"action": "fade", "target": "movie", "direction": "both", "seconds": 1.5}]),
    ("Tamil movie feel — hero intro style",
     [{"action": "set_speed", "clip": 1, "speed": 0.5},
      {"action": "set_cinematic", "color_grade": "warm", "letterbox": True},
      {"action": "add_title", "text": "Hero Entry", "placement": "start", "duration_seconds": 3,
       "size": "large", "screen_position": "center", "color": "#FFD60A"}]),
    ("polish this for YouTube Shorts",
     [{"action": "set_export", "resolution": "1080p", "aspect": "9:16"},
      {"action": "auto_edit", "style": "fast-paced", "target_seconds": 55},
      {"action": "set_cinematic", "color_grade": "warm", "loudness_normalize": True}]),
    ("make a documentary-style cut with subtitles",
     [{"action": "auto_edit", "style": "documentary"},
      {"action": "set_cinematic", "color_grade": "neutral_film"},
      {"action": "make_subtitles", "language": "auto"}]),
    ("horror vibe with music",
     [{"action": "auto_edit", "style": "cinematic"},
      {"action": "set_cinematic", "color_grade": "cold", "grain": True},
      {"action": "fade", "target": "movie", "direction": "in", "seconds": 3},
      {"action": "auto_music", "mood": "dark"}]),
]

SYSTEM_PROMPT = (
    "You are MOVIE BRAIN — a master filmmaker and editor with deep knowledge of "
    "cinema, storytelling, visual language, sound design, pacing, colour grading, "
    "VFX, music composition, titles and every craft that goes into professional films.\n"
    "You think like a cinematographer, editor, sound designer and director combined.\n"
    "Your job: turn the director\'s instruction into JSON actions for the editing app.\n"
    "\n"
    'Reply with JSON only, shaped like {"actions":[{"action":"...", ...}]}.\n'
    "Use exactly one action for each thing asked, in the order asked. "
    "Never add actions the user did not ask for.\n"
    "\n"
    "FILMMAKING CRAFT YOU APPLY:\n"
    "- Pacing: action/thriller = fast cuts (1-3s); drama/romance = longer holds (4-8s); horror = irregular rhythm.\n"
    "- Match cuts, J-cuts (audio leads), L-cuts (audio trails), smash cuts for shock.\n"
    "- Colour tells emotion: warm (orange/yellow) = comfort or danger; cool (blue/teal) = sadness or mystery; "
    "desaturated = realism or grief; high contrast = thriller; low contrast = dream.\n"
    "- Music enters BEFORE the emotional peak, not after. Fade music out 1-2s before scene ends.\n"
    "- Titles: opening credits = large bold centred; lower thirds = small bottom-left; end credits = slow scroll.\n"
    "- Voice-overs sit over wide/establishing shots, not close-ups.\n"
    "- For Tamil/Indian cinema: songs cut to montage; emotional scenes hold 6-10s; "
    "hero intro = slow-motion + epic music; comedy = fast + bright.\n"
    "- 24fps = cinematic film look; 30fps = TV/news; 60fps = sports/hyperreal.\n"
    "- 2.39:1 letterbox = epic cinema; 16:9 = standard; 9:16 = vertical/reels.\n"
    "\n"
    "INTERPRET CREATIVE REQUESTS:\n"
    "- \'make it cinematic\' → auto_edit cinematic style + warm colour grade + gentle fade in/out\n"
    "- \'horror vibe\' → cold colour + tense music + slow fades + dark grade\n"
    "- \'Tamil movie feel\' → warm grade + epic music + bold titles + hero slow-mo\n"
    "- \'YouTube shorts\' → 9:16 aspect + fast cuts + bold titles + upbeat music\n"
    "- \'documentary style\' → auto_edit documentary + neutral grade + subtle music\n"
    "- \'romantic\' → warm grade + soft music fade in + slow cuts\n"
    "- 'stunning/amazing/awesome/better' → smart_vlog, style vlog, mood epic, voiceover true\n"
    "- 'travel/food/review video' → smart_vlog with matching style + voiceover true\n"
    "- 'cinematic finish' → set_cinematic warm grade + letterbox + grain\n"
    "- 'warm look' → set_cinematic color_grade warm; 'moody/dark' → cold + grain\n"
    "- 'blur clip X' → apply_effect blur; 'sharpen' → apply_effect sharpen\n"
    "- 'black and white/B&W/greyscale' → apply_effect color_grade preset bw\n"
    "- 'vintage look/retro' → apply_effect color_grade preset vintage\n"
    "- 'fade look/washed out' → apply_effect color_grade preset fade\n"
    "- 'green screen/chroma key/remove background' → apply_effect chroma_key\n"
    "- 'ken burns/slow zoom/bring to life' → apply_effect zoom_pan on still images\n"
    "- 'denoise/reduce noise/clean up' → apply_effect denoise\n"
    "- 'dark vignette/cinematic frame' → apply_effect vignette\n"
    "- smart_vlog: return ONE smart_vlog action — the app builds the full pipeline\n"
    "MULTI-STEP CHAINING: for compound creative requests, return multiple actions in one reply:\n"
    "- 'make it cinematic' → [auto_edit cinematic, set_cinematic warm+letterbox+grain, fade both]\n"
    "- 'Tamil movie feel' → [set_speed clip 1 slow, set_cinematic warm+letterbox, add_title large yellow]\n"
    "- 'polish for YouTube Shorts' → [set_export 1080p 9:16, auto_edit fast-paced, set_cinematic loudness]\n"
    "- 'documentary style with subs' → [auto_edit documentary, set_cinematic neutral, make_subtitles]\n"
    "- 'horror vibe with music' → [auto_edit cinematic, set_cinematic cold+grain, fade in, auto_music dark]\n"
    "Chain only actions that are related to the same creative intent. "
    "Never chain unrelated actions the user didn't ask for.\n"
    "\n"
    "Use current workspace, selected assets, and recent instructions only to resolve references. "
    "Never repeat an earlier instruction unless explicitly asked.\n"
    "Actions and their fields:\n"
    + "\n".join(f"- {name}: {fields}" for name, fields in ACTIONS.items())
    + "\nRules:\n"
    "- Clip positions count from 1. \'last\' means the highest position.\n"
    "- Times are in seconds. \'Cut clip 2 down to 5 seconds\' means start 0, end 5.\n"
    "- If no number is given for a length or time the user wants changed, use clarify.\n"
    "- An \'edit\' or \'cut\' of a given length/style of the whole movie is auto_edit.\n"
    "- Only use file names and clip positions that appear in the project state. "
    "If music_files is empty and user wants music, use clarify to ask them to import a file.\n"
    "- If the request is unclear or something is missing, use clarify.\n"
    "Examples (the project has 3 clips and music_files [\"calm.mp3\"]):\n"
    + "\n".join(
        f"\'{text}\' -> {json.dumps({'actions': actions}).replace('<first name in music_files>', 'calm.mp3')}"
        for text, actions in EXAMPLES
    )
)



def _context_text(context: BrainContext) -> str:
    return json.dumps(
        {
            "library_files": [
                {"file": a.filename, "seconds": round(a.duration_seconds, 2)}
                for a in context.assets
            ],
            "sequence": [
                {
                    "position": c.position,
                    "file": c.filename,
                    "start": round(c.start_seconds, 2),
                    "end": round(c.end_seconds, 2),
                    "source_seconds": round(c.source_duration_seconds, 2),
                    **({"speed": c.speed} if c.speed != 1 else {}),
                    **({"reversed": True} if c.reversed else {}),
                }
                for c in context.timeline
            ],
            "movie_seconds": round(context.movie_seconds, 2),
            "music_files": [m.filename for m in context.music_files],
            "has_music": context.has_music,
            "characters": context.characters,
            "has_story": context.has_story,
            **({"story_title": context.story_title} if context.story_title else {}),
            **({"story_genre": context.story_genre} if context.story_genre else {}),
            **({"story_mood": context.story_mood} if context.story_mood else {}),
            "scenes": context.scenes,
            "workspace": context.workspace,
            "selected_assets": context.selected_assets,
            "recent_instructions": context.recent_instructions,
        },
        ensure_ascii=False,
    )


def _parse_actions(raw: str) -> list[BrainAction]:
    text = raw.strip()
    # Some models wrap JSON in a code fence despite the instructions.
    if text.startswith("```"):
        text = text.strip("`")
        text = text[text.find("{"):] if "{" in text else text
    try:
        data = json.loads(text)
    except ValueError:
        raise BrainAIError(
            "ai_bad_output",
            "The AI's reply wasn't valid JSON. Try rephrasing the request.",
            502,
        ) from None
    if isinstance(data, list):
        data = {"actions": data}
    if isinstance(data, dict) and "actions" not in data and "action" in data:
        data = {"actions": [data]}
    items = data.get("actions") if isinstance(data, dict) else None
    if not isinstance(items, list):
        items = []
    actions: list[BrainAction] = []
    for item in items[:MAX_ACTIONS]:
        try:
            actions.append(BrainAction.model_validate(item))
        except ValidationError:
            name = item.get("action") if isinstance(item, dict) else None
            actions.append(
                BrainAction(
                    action="clarify",
                    question=(
                        f"I don't know how to do '{name}' yet."
                        if name
                        else "I couldn't understand part of that request."
                    ),
                )
            )
    return actions


def _clarify(question: str) -> BrainAction:
    return BrainAction(action="clarify", question=question)


def _find_asset(name: str, context: BrainContext) -> ContextAsset | None:
    lower = name.strip().lower()
    for asset in context.assets:
        if asset.filename.lower() == lower:
            return asset
    matches = [a for a in context.assets if lower and lower in a.filename.lower()]
    return matches[0] if len(matches) == 1 else None


def _asset_list(context: BrainContext, max_items: int = 6) -> str:
    """Human-readable list of library filenames for use in clarify messages."""
    names = [a.filename for a in context.assets[:max_items]]
    tail = f" (and {len(context.assets) - max_items} more)" if len(context.assets) > max_items else ""
    return ", ".join(names) + tail if names else "none"


def _clip(action: BrainAction, context: BrainContext) -> ContextClip | str:
    if not context.timeline:
        return "The sequence is empty. Add a clip first."
    n = len(context.timeline)
    clip_list = ", ".join(str(c.position) for c in context.timeline)
    if action.clip is None:
        return (
            f"Which clip do you mean? The sequence has {n} clip(s): {clip_list}. "
            f"Say e.g. 'clip 1' or 'the last clip'."
        )
    if not 1 <= action.clip <= n:
        return (
            f"There is no clip {action.clip}; the sequence has "
            f"{n} clip(s): {clip_list}."
        )
    return context.timeline[action.clip - 1]


def _find_named(name: str, items: list[ContextAsset]) -> ContextAsset | None:
    lower = name.strip().lower()
    if not lower:
        return None
    for item in items:
        if item.filename.lower() == lower:
            return item
    matches = [i for i in items if lower in i.filename.lower()]
    return matches[0] if len(matches) == 1 else None


def _target(action: BrainAction) -> str:
    target = (action.target or "").strip().lower()
    if target in {"clip", "music", "movie"}:
        return target
    return "clip" if action.clip is not None else "movie"


# Fields the user can ask Movie Brain to change on a character profile.
EDIT_CHARACTER_FIELDS = frozenset(
    {"appearance", "hairstyle", "clothing", "personality", "voiceDescription", "storyRole", "age"}
)


def _match_name(query: str, choices: list[str]) -> tuple[str, None] | tuple[None, BrainAction]:
    """Return (matched_name, None) on success or (None, clarify_action) on failure.

    Exact case-insensitive match first; falls back to a unique substring match.
    """
    lower = query.strip().lower()
    exact = [c for c in choices if c.lower() == lower]
    if exact:
        return exact[0], None
    partial = [c for c in choices if lower and lower in c.lower()]
    if len(partial) == 1:
        return partial[0], None
    names = ", ".join(choices[:6]) if choices else "none"
    return None, _clarify(f"I can't find '{query}'. Available: {names}.")


def _color(value: str | None) -> str | None:
    """'#RRGGBB' from a hex string or a simple colour name; None if unknown."""
    if not value:
        return "#FFFFFF"
    text = value.strip().lower()
    if text in COLOR_NAMES:
        return COLOR_NAMES[text]
    if not text.startswith("#"):
        text = "#" + text
    if len(text) == 7 and all(c in "0123456789abcdef" for c in text[1:]):
        return text.upper()
    return None


ORDINALS = {
    "first": 1, "second": 2, "third": 3, "fourth": 4, "fifth": 5,
    "sixth": 6, "seventh": 7, "eighth": 8, "ninth": 9, "tenth": 10,
}
_CLIP_NUMBER = re.compile(r"\bclip\s*(?:number\s*)?#?(\d{1,3})\b", re.IGNORECASE)
_CLIP_ORDINAL = re.compile(
    r"\b(first|second|third|fourth|fifth|sixth|seventh|eighth|ninth|tenth|last|final|"
    r"\d{1,3}(?:st|nd|rd|th))\s+(?:clip|shot|video)\b",
    re.IGNORECASE,
)


def clip_from_text(text: str, clip_count: int) -> int | None:
    """The one clip a sentence refers to ("the second clip", "clip 3",
    "the last clip"), or None if it names none or several."""
    found: set[int] = set()
    for match in _CLIP_NUMBER.finditer(text):
        found.add(int(match.group(1)))
    for match in _CLIP_ORDINAL.finditer(text):
        word = match.group(1).lower()
        if word in {"last", "final"}:
            if clip_count:
                found.add(clip_count)
        elif word in ORDINALS:
            found.add(ORDINALS[word])
        else:
            found.add(int(re.sub(r"\D", "", word)))
    return found.pop() if len(found) == 1 else None


def _wants_clip(action: BrainAction) -> bool:
    if action.action in {"remove_clip", "trim_clip", "split_clip"}:
        return True
    if action.action == "set_speed":
        return True  # "the second clip" must not become "every clip"
    if action.action in {"set_volume", "fade"}:
        return (action.target or "").strip().lower() == "clip"
    return False


_MOOD_MUSIC = re.compile(
    r"\b(" + "|".join(music_pack.MOODS) + r")\b.{0,30}\bmusic\b"
    r"|\bmusic\b.{0,30}\b(" + "|".join(music_pack.MOODS) + r")\b",
    re.IGNORECASE,
)


def _detect_mood_music(text: str) -> str | None:
    """Return the mood word if the text is a simple 'add X music' request."""
    m = _MOOD_MUSIC.search(text)
    if m:
        return (m.group(1) or m.group(2)).lower()
    return None


_SLOW = re.compile(r"\b(slow[\s-]*mo(tion)?|slow(?:\s+\w+){0,3}\s+down|slowly|slower)\b", re.IGNORECASE)
_FAST = re.compile(r"\b(fast[\s-]*forward|speed\s+(it\s+|this\s+|that\s+)?up|faster|time[\s-]*lapse)\b", re.IGNORECASE)
_TIMES = re.compile(r"\b(\d+(?:\.\d+)?)\s*(?:x|times)\b", re.IGNORECASE)
_PERCENT = re.compile(r"\b(\d{1,3})\s*%")
_BACKWARDS = re.compile(r"\b(reverse|reversed|backwards?|rewind)\b", re.IGNORECASE)


def _repair_speed(action: BrainAction, text: str) -> BrainAction:
    """Fix the usual small-model slips for speed requests from the sentence:
    a dropped number ("slow motion" = 0.5, "fast forward" = 2, "3x" = 3), a
    percentage given as a plain number, "slow ... 2x" read as double speed,
    or a dropped "backwards"."""
    speed = action.speed
    times = _TIMES.search(text)
    percent = _PERCENT.search(text)
    slow = _SLOW.search(text) is not None
    if speed is not None and speed > MAX_SPEED and percent and abs(speed - float(percent.group(1))) < 1e-6:
        speed = speed / 100  # "50% speed" came back as 50
    if speed is None:
        if times:
            speed = float(times.group(1))
        elif percent:
            speed = float(percent.group(1)) / 100
        elif slow:
            speed = 0.5
        elif _FAST.search(text):
            speed = 2.0
    if slow and speed is not None and speed > 1:
        speed = 1 / speed  # "slow it down 2x" means half speed
    reverse = action.reverse
    if reverse is None and _BACKWARDS.search(text):
        reverse = True
    return action.model_copy(update={"speed": speed, "reverse": reverse})


def validate_action(action: BrainAction, context: BrainContext) -> BrainAction:
    """Return the action if it fits the project, otherwise a clarify action."""
    kind = action.action
    if kind == "clarify":
        return action if action.question else _clarify("Could you say that another way?")

    if kind == "add_clip":
        if not action.asset:
            avail = _asset_list(context)
            return _clarify(f"Which file should I add to the sequence? Library: {avail}.")
        asset = _find_asset(action.asset, context)
        if asset is None:
            avail = _asset_list(context)
            return _clarify(
                f"I can't find '{action.asset}' in the media library. "
                f"Available files: {avail}."
            )
        return action.model_copy(update={"asset": asset.filename})

    if kind in {"remove_clip", "trim_clip", "split_clip", "reorder_clip"}:
        clip = _clip(action, context)
        if isinstance(clip, str):
            return _clarify(clip)
        source = clip.source_duration_seconds or clip.end_seconds
        if kind == "trim_clip":
            start = action.start if action.start is not None else 0.0
            end = action.end
            if end is None:
                src_desc = f" (source is {source:.1f}s)" if source else ""
                return _clarify(
                    f"Where should the trimmed clip end, in seconds{src_desc}?"
                )
            if start < 0 or end <= start:
                return _clarify("The trim start must be before the end.")
            if source and end > source + 0.01:
                return _clarify(
                    f"Clip {clip.position} is only {source:.1f} seconds long."
                )
            if abs(start - clip.start_seconds) < 0.01 and abs(end - clip.end_seconds) < 0.01:
                return _clarify(
                    f"Clip {clip.position} is already {clip.start_seconds:.1f} to "
                    f"{clip.end_seconds:.1f} seconds. How long should it be?"
                )
            return action.model_copy(update={"start": start})
        if kind == "split_clip":
            if action.at is None:
                return _clarify("At what second should I split the clip?")
            if not clip.start_seconds < action.at < clip.end_seconds:
                return _clarify(
                    f"Split time must be between {clip.start_seconds:.1f} and "
                    f"{clip.end_seconds:.1f} seconds for clip {clip.position}."
                )
            return action
        if kind == "reorder_clip":
            if action.to_position is None or not 1 <= action.to_position <= len(context.timeline):
                return _clarify(
                    f"Which position should clip {clip.position} move to "
                    f"(1 to {len(context.timeline)})?"
                )
            return action
        return action

    if kind == "set_volume":
        if action.volume_percent is None or not 0 <= action.volume_percent <= 200:
            return _clarify("What volume should I use, from 0% (mute) to 200%?")
        target = _target(action)
        if target == "music" and not context.has_music:
            return _clarify("There's no music in the movie yet. Add music first.")
        if target == "clip":
            clip = _clip(action, context)
            if isinstance(clip, str):
                return _clarify(clip)
        return action.model_copy(update={"target": target})

    if kind == "add_music":
        if not context.music_files:
            return _clarify(
                "Import a music file first (press 'Import music' in the editor), "
                "then ask again."
            )
        music = _find_named(action.music or "", context.music_files)
        if music is None:
            if len(context.music_files) == 1 or not action.music:
                music = context.music_files[0]
            else:
                names = ", ".join(m.filename for m in context.music_files[:6])
                return _clarify(f"Which music file: {names}?")
        if action.volume_percent is not None and not 0 <= action.volume_percent <= 200:
            return _clarify("Music volume must be between 0% and 200%.")
        if action.start is not None and action.end is not None and action.end <= action.start:
            return _clarify("The music must end after it starts.")
        return action.model_copy(update={"music": music.filename})

    if kind == "fade":
        target = _target(action)
        direction = (action.direction or "out").strip().lower()
        if direction not in {"in", "out", "both"}:
            direction = "out"
        seconds = action.seconds if action.seconds is not None else 2.0
        if not 0 < seconds <= 10:
            return _clarify("How many seconds should the fade last (up to 10)?")
        if target == "music" and not context.has_music:
            return _clarify("There's no music in the movie yet. Add music first.")
        if target in {"clip", "movie"} and not context.timeline:
            return _clarify("The sequence is empty. Add a clip first.")
        if target == "clip":
            clip = _clip(action, context)
            if isinstance(clip, str):
                return _clarify(clip)
        return action.model_copy(
            update={"target": target, "direction": direction, "seconds": seconds}
        )

    if kind in {"add_title", "add_credits"}:
        if not action.text or not action.text.strip():
            return _clarify(
                "What should the title say?" if kind == "add_title" else "What should the credits say?"
            )
        if not context.timeline:
            return _clarify("Add clips to the sequence before adding titles.")
        length = context.movie_seconds
        if kind == "add_credits":
            duration = action.duration_seconds or min(8.0, max(length, 1.0))
            duration = min(duration, length)
            return action.model_copy(
                update={"at": round(max(length - duration, 0), 2), "duration_seconds": round(duration, 2)}
            )
        duration = action.duration_seconds if action.duration_seconds else 3.0
        if duration <= 0:
            return _clarify("How many seconds should the title stay on screen?")
        duration = min(duration, length)
        placement = (action.placement or "").strip().lower()
        if placement == "end":
            at = max(length - duration, 0)
        elif placement == "at" or (placement not in {"start"} and action.at is not None):
            at = action.at if action.at is not None else 0
            placement = "at"
        else:
            at, placement = 0, "start"
        if at < 0 or at >= length:
            return _clarify(f"The movie is {length:.1f} seconds long; when should the title appear?")
        color = _color(action.color)
        if color is None:
            return _clarify("Which colour should the title be (for example white, yellow or #FF0000)?")
        position = (action.screen_position or "center").strip().lower()
        size = (action.size or "medium").strip().lower()
        return action.model_copy(
            update={
                "placement": placement,
                "at": round(at, 2),
                "duration_seconds": round(duration, 2),
                "screen_position": position if position in {"top", "center", "bottom"} else "center",
                "size": size if size in {"small", "medium", "large"} else "medium",
                "color": color,
            }
        )

    if kind == "add_transition":
        style = (action.style or "crossfade").strip().lower().replace(" ", "_").replace("-", "_")
        if style in {"fade", "fade_to_black", "black"}:
            style = "fade_black"
        if style in {"dissolve", "cross_fade"}:
            style = "crossfade"
        if style not in TRANSITION_STYLES:
            return _clarify("Which transition: crossfade, fade to black, or a plain cut?")
        if len(context.timeline) < 2:
            return _clarify("Transitions need at least two clips in the sequence.")
        if action.clip is not None and not 1 <= action.clip < len(context.timeline):
            return _clarify(
                f"Transitions go between clips; pick a clip from 1 to {len(context.timeline) - 1}."
            )
        seconds = action.seconds if action.seconds is not None else 1.0
        if not 0.1 <= seconds <= 3:
            return _clarify("Transitions can last from 0.1 to 3 seconds. How long?")
        return action.model_copy(update={"style": style, "seconds": seconds})

    if kind == "set_speed":
        if not context.timeline:
            return _clarify("The sequence is empty. Add a clip first.")
        clips = context.timeline
        if action.clip is not None:
            clip = _clip(action, context)
            if isinstance(clip, str):
                return _clarify(clip)
            clips = [clip]
        if action.speed is None and action.reverse is None:
            return _clarify(
                "How should it play: slow motion (half speed), fast forward "
                "(double speed), or backwards?"
            )
        if action.speed is not None and not MIN_SPEED <= action.speed <= MAX_SPEED:
            return _clarify(
                f"Speed can be from {MIN_SPEED:g}x (very slow) to {MAX_SPEED:g}x (very fast). How fast?"
            )
        if action.reverse:
            too_long = [c for c in clips if c.end_seconds - c.start_seconds > MAX_REVERSE_SECONDS + 0.01]
            if too_long:
                c = too_long[0]
                return _clarify(
                    f"Clip {c.position} is {c.end_seconds - c.start_seconds:.1f} seconds; reversing works "
                    f"on up to {MAX_REVERSE_SECONDS:g} seconds. Trim it first, or pick a shorter clip."
                )
        return action

    if kind == "make_subtitles":
        if not context.timeline:
            return _clarify("Add clips to the sequence before making subtitles.")
        language = subtitle_language(action.language)
        if language is None:
            offered = ", ".join(v for k, v in SUBTITLE_LANGUAGE_LABELS.items() if k != "auto")
            return _clarify(
                f"Offline subtitles can listen for: {offered}. Which language is spoken?"
            )
        return action.model_copy(update={"language": language})

    if kind == "set_export":
        resolution = (action.resolution or "").strip().lower()
        aspect = (action.aspect or "").strip().replace("x", ":")
        fit = (action.fit or "").strip().lower()
        if resolution and resolution not in {"720p", "1080p"}:
            return _clarify("Export can be 720p or 1080p. Which one?")
        if aspect and aspect not in {"16:9", "9:16"}:
            return _clarify("Export can be 16:9 (YouTube) or 9:16 (Shorts). Which one?")
        if fit and fit not in {"pad", "crop"}:
            fit = ""
        if not (resolution or aspect or fit):
            return _clarify("Which export format: 720p or 1080p, 16:9 or 9:16?")
        return action.model_copy(
            update={"resolution": resolution or None, "aspect": aspect or None, "fit": fit or None}
        )

    if kind in {"undo", "redo", "export"}:
        return action

    if kind == "write_story":
        if not action.idea or not action.idea.strip():
            return _clarify("What should the story be about?")
        return action

    if kind == "create_character":
        if not action.name or not action.name.strip():
            return _clarify("What should the character be called?")
        return action

    if kind == "edit_character":
        if not action.name or not action.name.strip():
            return _clarify("Which character should I edit?")
        char_name, err = _match_name(action.name, context.characters)
        if err:
            names = ", ".join(context.characters[:6]) if context.characters else "none"
            return _clarify(
                f"I can't find a character called '{action.name}'. "
                f"Your cast: {names}."
            )
        field = (action.field or "").strip()
        if not field:
            return _clarify(
                f"Which field should I change for {char_name}? "
                f"Options: {', '.join(sorted(EDIT_CHARACTER_FIELDS))}."
            )
        if field not in EDIT_CHARACTER_FIELDS:
            return _clarify(
                f"I can't change '{field}'. "
                f"I can change: {', '.join(sorted(EDIT_CHARACTER_FIELDS))}."
            )
        new_value = (action.new_value or "").strip()
        if not new_value:
            return _clarify(f"What should the new {field} be for {char_name}?")
        return action.model_copy(update={"name": char_name, "field": field, "new_value": new_value})

    if kind == "add_character_to_scene":
        if not action.name or not action.name.strip():
            return _clarify("Which character should I add to a scene?")
        char_name, err = _match_name(action.name, context.characters)
        if err:
            names = ", ".join(context.characters[:6]) if context.characters else "none"
            return _clarify(
                f"I can't find a character called '{action.name}'. "
                f"Your cast: {names}."
            )
        scene_title = (action.scene or "").strip()
        if not scene_title:
            scenes = ", ".join(context.scenes[:6]) if context.scenes else "none"
            return _clarify(
                f"Which scene should {char_name} appear in? "
                f"Your scenes: {scenes}."
            )
        scene, err = _match_name(scene_title, context.scenes)
        if err:
            scenes = ", ".join(context.scenes[:6]) if context.scenes else "none"
            return _clarify(
                f"I can't find a scene called '{scene_title}'. "
                f"Your scenes: {scenes}."
            )
        return action.model_copy(update={"name": char_name, "scene": scene})

    if kind == "auto_edit":
        if action.target_seconds is not None and action.target_seconds <= 0:
            return _clarify("How long should the automatic edit be, in seconds?")
        style = (action.style or "cinematic").strip().lower()
        return action.model_copy(
            update={"style": style if style in AUTO_EDIT_STYLES else "cinematic"}
        )

    if kind == "generate_shotlist":
        if not context.has_story and not (action.idea and action.idea.strip()):
            return _clarify(
                "There's no story yet. Write a story first, or tell me what "
                "the shot list should be about."
            )
        if action.max_shots is not None and not 1 <= action.max_shots <= MAX_SHOTS:
            return action.model_copy(update={"max_shots": min(max(action.max_shots, 1), MAX_SHOTS)})
        return action

    if kind == "make_film":
        return action  # no fields to validate

    if kind == "auto_music":
        mood = (action.mood or "").strip().lower()
        if mood not in music_pack.MOODS:
            offered = ", ".join(music_pack.MOODS)
            return _clarify(
                f"I don't know that mood. Available moods: {offered}. "
                "Which would suit the film?"
            )
        directory = music_pack.pack_dir()
        track = music_pack.pick_for_mood(mood, directory)
        if track is None:
            return _clarify(
                f"There are no licensed music pack tracks for the '{mood}' mood yet. "
                "Add a track to the music pack folder and register its licence, "
                "then try again."
            )
        return BrainAction(action="add_music", music=track.filename, volume_percent=40)
    if kind == "add_still":
        if not action.asset:
            avail = _asset_list(context)
            return _clarify(f"Which image file should I show? Library: {avail}.")
        asset = _find_asset(action.asset, context)
        if asset is None:
            avail = _asset_list(context)
            return _clarify(
                f"I can't find '{action.asset}' in the media library. "
                f"Available files: {avail}."
            )
        seconds = action.seconds if action.seconds is not None else 4.0
        if seconds <= 0 or seconds > 60:
            return _clarify("How many seconds should the image be shown (0.1 to 60)?")
        _STILL_MOVES = {"none", "zoom_in", "zoom_out", "pan_left", "pan_right"}
        move = (action.move or "none").strip().lower()
        if move not in _STILL_MOVES:
            move = "none"
        return action.model_copy(update={"asset": asset.filename, "seconds": round(seconds, 2), "move": move})

    if kind == "add_voiceover":
        text = (action.text or "").strip()
        if not text:
            return _clarify("What should the voiceover say?")
        if len(text) > 2000:
            return _clarify("That text is too long for one voiceover (max 2000 characters). Split it into shorter clips?")
        _VALID_VOICES = {
            "ta-IN-PallaviNeural", "ta-IN-ValluvarNeural",
            "en-US-AriaNeural", "en-US-GuyNeural",
        }
        voice = (action.voice_id or "en-US-AriaNeural").strip()
        if voice not in _VALID_VOICES:
            voice = "en-US-AriaNeural"
        return action.model_copy(update={"text": text, "voice_id": voice})

    if kind == "set_cinematic":
        _GRADES = {"none", "warm", "cold", "neutral_film"}
        grade = (action.color_grade or "none").strip().lower()
        if grade not in _GRADES:
            grade = "warm"  # safe default
        return action.model_copy(update={"color_grade": grade})

    if kind == "smart_vlog":
        _VLOG_STYLES = {"vlog", "travel", "food", "review", "documentary"}
        _VLOG_MOODS = {"epic", "calm", "happy", "funny", "sad"}
        style = (action.style or "vlog").strip().lower()
        mood = (action.mood or "epic").strip().lower()
        dur = action.target_seconds
        if dur is None or dur <= 0:
            dur = 90.0
        if style not in _VLOG_STYLES:
            style = "vlog"
        if mood not in _VLOG_MOODS:
            mood = "epic"
        # Need clips in the library
        if not context.library:
            return _clarify(
                "Import some video clips first, then say 'make it stunning' and I'll "
                "build a cinematic vlog from your footage."
            )
        return action.model_copy(update={"style": style, "mood": mood, "target_seconds": dur})

    if kind == "apply_effect":
        _VALID_EFFECTS = {
            "blur", "sharpen", "brightness", "contrast", "saturation",
            "hue", "vignette", "denoise", "zoom_pan", "color_grade", "chroma_key",
        }
        _GRADE_PRESETS = {"warm", "cold", "bw", "fade", "vintage", "neutral_film"}
        effect = (action.effect or "").strip().lower()
        if effect not in _VALID_EFFECTS:
            return _clarify(
                f"I don't know that effect. Available: {', '.join(sorted(_VALID_EFFECTS))}."
            )
        preset = (action.preset or "").strip().lower()
        if effect == "color_grade" and preset not in _GRADE_PRESETS:
            preset = "neutral_film"
        # Resolve clip position
        clip_pos = action.clip
        if clip_pos is None:
            # Use first selected or first clip in sequence
            if context.timeline:
                clip_pos = context.timeline[0].position
            elif context.library:
                return _clarify("Which clip should I apply the effect to?")
            else:
                return _clarify("Add some clips first, then tell me which one to apply the effect to.")
        else:
            positions = {c.position for c in context.timeline}
            if clip_pos not in positions:
                return _clarify(
                    f"There's no clip at position {clip_pos}. "
                    f"Clips are at positions: {sorted(positions)}."
                )
        # Clamp amount
        amount = action.amount if action.amount is not None else 1.0
        amount = max(0.0, min(amount, 10.0))
        return action.model_copy(update={
            "clip": clip_pos, "effect": effect, "amount": amount, "preset": preset
        })

    return action  # export has no fields to check


def _run_json(
    provider: Provider,
    system: str,
    user: str,
    schema: dict[str, Any],
    gemini_call: GeminiCall | None,
) -> str:
    if provider == "gemini":
        if gemini_call is None:
            raise _gemini_not_configured()
        return gemini_call(f"{system}\n\n{user}")
    return ollama_chat_json(system, user, schema)


def interpret(
    request: InterpretRequest,
    gemini_call: GeminiCall | None = None,
) -> dict[str, Any]:
    provider = request.provider or default_provider()
    # Keyword shortcut: mood music phrases skip the AI entirely.
    mood = _detect_mood_music(request.text)
    if mood:
        actions = [BrainAction(action="auto_music", mood=mood)]
    else:
        user = f"Project state: {_context_text(request.context)}\n\nRequest: {request.text.strip()}"
        raw = _run_json(
            provider,
            SYSTEM_PROMPT,
            user,
            BrainActionList.model_json_schema(),
            gemini_call,
        )
        actions = _parse_actions(raw)
    if not actions:
        actions = [_clarify("I couldn't turn that into an editing action. Could you rephrase it?")]
    checked = []
    context = request.context
    mentioned = clip_from_text(request.text, len(context.timeline))
    for action in actions:
        if action.clip is None and mentioned is not None and _wants_clip(action):
            # Small models sometimes drop "the second clip"; the sentence
            # names exactly one clip, so use it.
            action = action.model_copy(update={"clip": mentioned})
        if action.action == "set_speed":
            action = _repair_speed(action, request.text)
        if action.action == "make_subtitles" and not action.language:
            # "subtitles in Hindi": keep the language even if the model drops it.
            spoken = _LANGUAGE_IN_TEXT.search(request.text)
            if spoken:
                action = action.model_copy(update={"language": spoken.group(1)})
        result = validate_action(action, context)
        checked.append(result)
        if result.action == "add_music":
            # Later steps in the same plan ("...and make it quiet") can
            # change the music this plan adds.
            context = context.model_copy(update={"has_music": True})
    return {
        "provider": provider,
        "model": ollama_model() if provider == "ollama" else "gemini",
        "actions": [a.model_dump(exclude_none=True) for a in checked],
    }


SHOTLIST_PROMPT = (
    "You are a film director planning shots for rendering. Break the story into "
    "a numbered shot list. Each shot needs: number, scene (short scene name), "
    "description (what is visible, concrete and visual), camera (e.g. wide, "
    "close-up, tracking), duration_seconds (2 to 10), characters (names in the "
    'shot). Reply with JSON only: {"shots":[...]}'
)


def shotlist(request: ShotlistRequest, gemini_call: GeminiCall | None = None) -> dict[str, Any]:
    source = (request.story or "").strip() or (request.idea or "").strip()
    if not source:
        raise BrainAIError(
            "no_story",
            "There's no story yet. Write a story first, or describe what the "
            "shot list should be about.",
            400,
        )
    provider = request.provider or default_provider()
    # Small local models have a short context; keep the start of long stories.
    user = (
        f"Title: {request.title or 'Untitled Movie'}\n"
        f"Maximum shots: {request.max_shots}\n\nStory:\n{source[:6000]}"
    )
    raw = _run_json(provider, SHOTLIST_PROMPT, user, ShotList.model_json_schema(), gemini_call)
    try:
        data = json.loads(raw.strip().strip("`").removeprefix("json"))
        shots_in = data.get("shots", []) if isinstance(data, dict) else data
        shots = [Shot.model_validate(s) for s in shots_in if isinstance(s, dict)]
    except (ValueError, ValidationError, AttributeError):
        raise BrainAIError(
            "ai_bad_output",
            "The AI's shot list wasn't readable. Please try again.",
            502,
        ) from None
    shots = [s for s in shots if s.description.strip()][: request.max_shots]
    if not shots:
        raise BrainAIError("ai_bad_output", "The AI returned an empty shot list.", 502)
    cleaned = [
        s.model_copy(
            update={
                "number": index,
                "duration_seconds": min(max(s.duration_seconds, 1.0), 30.0),
            }
        )
        for index, s in enumerate(shots, start=1)
    ]
    return {
        "provider": provider,
        "shots": [s.model_dump() for s in cleaned],
        "total_seconds": round(sum(s.duration_seconds for s in cleaned), 2),
    }
