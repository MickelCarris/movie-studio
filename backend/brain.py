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
from typing import Any, Callable, Literal

import httpx
from pydantic import BaseModel, Field, ValidationError

DEFAULT_OLLAMA_URL = "http://127.0.0.1:11434"
# Chosen for a CPU-only laptop with 8 GB RAM: a 1.9 GB download that leaves
# memory for the app, FFmpeg and the browser. Upgrade with
# MOVIE_BRAIN_MODEL=qwen3.5:4b-q4_K_M if you have more free RAM.
DEFAULT_OLLAMA_MODEL = "qwen3.5:2b-q4_K_M"
MAX_ACTIONS = 8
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
    "set_volume": "clip (leave out for the whole movie), volume_percent (100 normal, 0 mute)",
    "add_music": "music (file name or description), volume_percent",
    "add_title": "text, at (seconds into the movie), duration_seconds",
    "export": "no fields",
    "write_story": "idea, genre, title",
    "create_character": "name, role, description",
    "auto_edit": "target_seconds, style (cinematic, fast-paced, documentary, relaxed)",
    "generate_shotlist": "idea (leave out to use the current story), max_shots",
    "clarify": "question (when the request is unclear or refers to something missing)",
}

ActionName = Literal[
    "add_clip",
    "remove_clip",
    "trim_clip",
    "split_clip",
    "reorder_clip",
    "set_volume",
    "add_music",
    "add_title",
    "export",
    "write_story",
    "create_character",
    "auto_edit",
    "generate_shotlist",
    "clarify",
]

AUTO_EDIT_STYLES = {"cinematic", "fast-paced", "documentary", "relaxed"}


class BrainAction(BaseModel):
    """One action. The schema is flat so small local models fill it reliably."""

    action: ActionName
    asset: str | None = None
    clip: int | None = None
    start: float | None = None
    end: float | None = None
    at: float | None = None
    to_position: int | None = None
    volume_percent: float | None = None
    music: str | None = None
    text: str | None = None
    duration_seconds: float | None = None
    idea: str | None = None
    genre: str | None = None
    title: str | None = None
    name: str | None = None
    role: str | None = None
    description: str | None = None
    target_seconds: float | None = None
    style: str | None = None
    max_shots: int | None = None
    question: str | None = None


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


class BrainContext(BaseModel):
    assets: list[ContextAsset] = Field(default_factory=list)
    timeline: list[ContextClip] = Field(default_factory=list)
    characters: list[str] = Field(default_factory=list)
    has_story: bool = False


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

SYSTEM_PROMPT = (
    "You turn a movie maker's request into JSON actions for a video editing app.\n"
    'Reply with JSON only, shaped like {"actions":[{"action":"...", ...}]}.\n'
    "Use one action for each thing the user asks for, in the order asked.\n"
    "Actions and their fields:\n"
    + "\n".join(f"- {name}: {fields}" for name, fields in ACTIONS.items())
    + "\nClip positions count from 1. 'last' means the highest position.\n"
    "Times are in seconds. 'Cut clip 2 down to 5 seconds' means start 0, end 5.\n"
    "Only use file names and clip positions that appear in the project state. "
    "If the request is unclear or something is missing, use clarify.\n"
    "Example: 'remove the last clip and save it as a video' with 3 clips -> "
    '{"actions":[{"action":"remove_clip","clip":3},{"action":"export"}]}'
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
                }
                for c in context.timeline
            ],
            "characters": context.characters,
            "has_story": context.has_story,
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


def _clip(action: BrainAction, context: BrainContext) -> ContextClip | str:
    if not context.timeline:
        return "The sequence is empty. Add a clip first."
    if action.clip is None:
        return "Which clip do you mean? Say e.g. 'clip 2' or 'the last clip'."
    if not 1 <= action.clip <= len(context.timeline):
        return (
            f"There is no clip {action.clip}; the sequence has "
            f"{len(context.timeline)} clip(s)."
        )
    return context.timeline[action.clip - 1]


def validate_action(action: BrainAction, context: BrainContext) -> BrainAction:
    """Return the action if it fits the project, otherwise a clarify action."""
    kind = action.action
    if kind == "clarify":
        return action if action.question else _clarify("Could you say that another way?")

    if kind == "add_clip":
        if not action.asset:
            return _clarify("Which file should I add to the sequence?")
        asset = _find_asset(action.asset, context)
        if asset is None:
            return _clarify(f"I can't find '{action.asset}' in the media library.")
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
                return _clarify("Where should the trimmed clip end, in seconds?")
            if start < 0 or end <= start:
                return _clarify("The trim start must be before the end.")
            if source and end > source + 0.01:
                return _clarify(
                    f"Clip {clip.position} is only {source:.1f} seconds long."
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
        if action.clip is not None:
            clip = _clip(action, context)
            if isinstance(clip, str):
                return _clarify(clip)
        return action

    if kind == "add_music":
        if not action.music:
            return _clarify("Which music should I add?")
        if action.volume_percent is not None and not 0 <= action.volume_percent <= 200:
            return _clarify("Music volume must be between 0% and 200%.")
        return action

    if kind == "add_title":
        if not action.text or not action.text.strip():
            return _clarify("What should the title say?")
        if action.at is not None and action.at < 0:
            return _clarify("The title start time can't be negative.")
        if action.duration_seconds is not None and action.duration_seconds <= 0:
            return _clarify("How many seconds should the title stay on screen?")
        return action

    if kind == "write_story":
        if not action.idea or not action.idea.strip():
            return _clarify("What should the story be about?")
        return action

    if kind == "create_character":
        if not action.name or not action.name.strip():
            return _clarify("What should the character be called?")
        return action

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
    checked = [validate_action(a, request.context) for a in actions]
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
