"""Story → scene plan. Tries Ollama first, falls back to sentence split.

Also handles dialogue-script stories, e.g.:
    Steve(Father): Hey Alex, where have you been?
    Alex(son): That's none of your business dad. (Angrily)
Each matching line becomes its own shot, attributed to a character, with the
character's own voice and a facial-expression cue pulled from a trailing
"(Mood)" tag (or guessed from the line's wording if there's no tag).
"""
import json, re
import httpx
from .config import settings
from .models import VOICE_MAP, EN_VOICE_POOL

# ---------------------------------------------------------------------------
# Dialogue-script parsing (character, voice, expression)
# ---------------------------------------------------------------------------

# "Name(Role): line text"  -- role is required so we don't misread ordinary
# sentences that happen to contain a colon.
DIALOGUE_LINE_RE = re.compile(
    r"^\s*([A-Za-z][A-Za-z'\- ]{0,30}?)\s*\(([^)]{1,40})\)\s*:\s*(.+?)\s*$"
)
TRAILING_PAREN_RE = re.compile(r"\(([^)]{1,40})\)\s*$")

# Adverbs/adjectives used as stage directions -> one normalized expression.
EXPRESSION_WORDS = {
    "angry": "angry", "angrily": "angry", "anger": "angry", "furious": "angry",
    "furiously": "angry", "shouting": "angry", "yelling": "angry", "snapping": "angry",
    "sad": "sad", "sadly": "sad", "crying": "sad", "tearfully": "sad", "sobbing": "sad",
    "happy": "happy", "happily": "happy", "joyfully": "happy", "cheerfully": "happy",
    "laughing": "happy", "smiling": "happy", "warmly": "happy",
    "scared": "afraid", "afraid": "afraid", "fearfully": "afraid", "nervously": "afraid",
    "nervous": "afraid", "anxiously": "afraid", "worried": "afraid",
    "surprised": "surprised", "shocked": "surprised", "astonished": "surprised",
    "startled": "surprised",
    "calm": "calm", "calmly": "calm", "gently": "calm", "softly": "calm",
    "quietly": "calm", "whispering": "calm",
    "confident": "determined", "confidently": "determined", "determined": "determined",
    "firmly": "determined", "sternly": "determined", "seriously": "determined",
    "excited": "excited", "excitedly": "excited",
    "sarcastically": "sarcastic", "sarcastic": "sarcastic", "mockingly": "sarcastic",
}

# Broad scene-mood -> facial-expression fallback, used only when a dialogue
# line has no "(Mood)" tag at all.
_MOOD_TO_EXPRESSION = {
    "sad": "sad", "action": "determined", "suspense": "afraid",
    "happy": "happy", "surprise": "surprised", "calm": "calm",
}

MALE_HINTS = {"father", "dad", "son", "brother", "uncle", "grandpa", "grandfather",
              "man", "boy", "husband", "king", "prince", "mr", "sir", "boyfriend"}
FEMALE_HINTS = {"mother", "mom", "daughter", "sister", "aunt", "grandma",
                 "grandmother", "woman", "girl", "wife", "queen", "princess",
                 "mrs", "miss", "madam", "girlfriend"}

# Indian-language Edge TTS has only one voice per gender, so same-gender
# characters are told apart by pitch/rate instead of a different voice id.
PITCH_RATE_VARIANTS = [
    ("+0%", "+0Hz"), ("-6%", "-20Hz"), ("+6%", "+20Hz"),
    ("-10%", "+15Hz"), ("+10%", "-15Hz"), ("-4%", "+30Hz"),
]


def _normalize_name(name: str) -> str:
    return re.sub(r"\s+", " ", name).strip()


def _guess_gender(role: str | None) -> str | None:
    if not role:
        return None
    low = role.lower()
    if any(h in low for h in MALE_HINTS):
        return "male"
    if any(h in low for h in FEMALE_HINTS):
        return "female"
    return None


def _extract_expression(text: str) -> tuple[str, str | None]:
    """Strip a trailing "(Mood)" tag from a dialogue line if we recognise it.
    Returns (clean_text, expression_or_None)."""
    m = TRAILING_PAREN_RE.search(text)
    if m:
        tag = m.group(1).strip().lower()
        if tag in EXPRESSION_WORDS:
            return text[: m.start()].rstrip(), EXPRESSION_WORDS[tag]
    return text, None


def _character_description(name: str, role: str | None) -> str:
    """Deterministic, always-available fallback description. Reused verbatim
    in every scene featuring this character so the render model at least has
    the same words to work from each time -- this nudges consistency, it
    does not guarantee it (each clip is still generated independently).

    Also asks for a visible name tag on the character's clothing, as a
    fallback identifier: if the model drifts on face/body between shots (it
    will, sometimes), the viewer can still tell who's who from the tag --
    IF the model renders the text legibly, which text-to-video diffusion
    models are known to be unreliable at. Cheap to ask for either way."""
    who = f"{name}, the {role}" if role else name
    return (f"{who} -- wearing a visible name tag/badge pinned to their chest "
            f"reading \"{name}\" in clear bold letters; keep this character's "
            f"face, hairstyle, build and outfit the same as in this "
            f"character's other shots")


def assign_character_voices(characters: list[dict], language: str) -> list[dict]:
    """Fill in voice_id/voice_rate/voice_pitch for each character so the same
    name always sounds the same for the whole project."""
    pool = VOICE_MAP.get(language, VOICE_MAP["en"])
    en_pool = EN_VOICE_POOL if language == "en" else None
    used_en = {"female": 0, "male": 0}
    used_variant = {"female": 0, "male": 0}
    # alternate unknown-gender characters so they don't all default female
    next_default = ["female", "male"]
    i = 0
    out = []
    for c in characters:
        gender = _guess_gender(c.get("role")) or next_default[i % 2]
        i += 1
        if en_pool:
            idx = used_en[gender] % len(en_pool[gender])
            voice_id = en_pool[gender][idx]
            used_en[gender] += 1
            rate, pitch = "+0%", "+0Hz"
        else:
            voice_id = pool[gender]
            idx = used_variant[gender] % len(PITCH_RATE_VARIANTS)
            rate, pitch = PITCH_RATE_VARIANTS[idx]
            used_variant[gender] += 1
        out.append({
            **c,
            "voice_id": voice_id,
            "voice_rate": rate,
            "voice_pitch": pitch,
            "description": c.get("description") or _character_description(c["name"], c.get("role")),
        })
    return out


def parse_dialogue_script(story: str, language: str):
    """If the story is written as "Name(Role): line" dialogue, parse it
    deterministically (no Ollama needed, so it can't rename characters or
    drop a voice/expression tag). Returns None if no dialogue line is found,
    so a plain-prose story falls through to the normal Ollama/keyword path
    unchanged."""
    raw_lines = [l for l in story.splitlines() if l.strip()]
    if not raw_lines:
        return None

    registry: dict[str, dict] = {}
    rows = []
    for line in raw_lines:
        m = DIALOGUE_LINE_RE.match(line)
        if not m:
            rows.append({"character": None, "text": line.strip(), "expression": None})
            continue
        name = _normalize_name(m.group(1))
        role = m.group(2).strip()
        clean_text, expression = _extract_expression(m.group(3).strip())
        if name not in registry:
            registry[name] = {"name": name, "role": role or None}
        rows.append({"character": name, "text": clean_text, "expression": expression})

    if not registry:
        return None

    characters = assign_character_voices(list(registry.values()), language)
    char_by_name = {c["name"]: c for c in characters}

    scenes = []
    for i, row in enumerate(rows, 1):
        text = row["text"]
        expression = row["expression"] or (
            _MOOD_TO_EXPRESSION.get(_detect_mood(text), "neutral") if row["character"] else "neutral"
        )
        dur = max(3.0, min(10.0, 3.0 + len(text.split()) / 2.5))
        if row["character"]:
            c = char_by_name[row["character"]]
            other = next((n for n in char_by_name if n != c["name"] and n.lower() in text.lower()), None)
            prompt = (
                f"{c['description']}. {c['name']} speaking with a {expression} expression"
                + (f", {char_by_name[other]['description']} also present in the scene" if other else "")
                + f". Scene: \"{text}\". Animated short film style, expressive characters, "
                  "coherent background, studio Ghibli-inspired lighting, smooth animation, 2D cinematic look."
            )
        else:
            mood = _detect_mood(text)
            prompt = (
                f"Cinematic animated scene, {mood} mood. Scene: {text}. "
                "Expressive characters, coherent background, studio Ghibli-inspired lighting, "
                "smooth animation, 2D cinematic look."
            )
        scenes.append({
            "scene_number": i,
            "narration": text,
            "visual_prompt": prompt,
            "mood": _detect_mood(text),
            "duration_seconds": round(dur, 1),
            "character": row["character"],
            "expression": expression,
        })
    return scenes, characters

SYSTEM = (
    "You are a storyboard assistant for animated short films. "
    "Return ONLY valid JSON — no markdown, no explanation:\n"
    '{"scenes":[{"narration":"...","visual_prompt":"detailed cinematic description",'
    '"mood":"...","duration_seconds":5}]}\n'
    "Rules: 3-8 scenes. duration 3-10s. mood one of: calm, happy, sad, action, suspense, surprise. "
    "visual_prompt must describe: setting, characters appearance, lighting, camera angle, animation style."
)

def _detect_mood(text: str) -> str:
    low = text.lower()
    for mood, words in [
        ("sad",      ["sad","cry","loss","grief","tears","alone","வலி","கண்ணீர்"]),
        ("action",   ["fight","run","chase","battle","danger","fast","போர்","ஓட்டம்"]),
        ("suspense", ["mystery","dark","shadow","fear","horror","unknown","இருள்"]),
        ("happy",    ["happy","joy","laugh","celebrate","fun","smile","மகிழ்","சிரி"]),
        ("surprise", ["surprise","shock","reveal","sudden","twist","அதிர்ச்சி"]),
    ]:
        if any(w in low for w in words):
            return mood
    return "calm"

def _split_fallback(story: str, language: str) -> list[dict]:
    sentences = [s.strip() for s in re.split(r'(?<=[.!?।\n])\s*', story) if len(s.strip()) >= 3]
    if not sentences:
        sentences = [story.strip()]
    result = []
    for i, s in enumerate(sentences[:20], 1):
        mood = _detect_mood(s)
        style = {
            "sad":      "Melancholic soft-light animated scene",
            "action":   "High-energy dynamic animated shot",
            "suspense": "Tense atmospheric animated scene with dramatic shadows",
            "happy":    "Warm bright cheerful animated scene",
            "surprise": "Dramatic reveal animated shot",
            "calm":     "Serene natural-light animated scene",
        }.get(mood, "Cinematic animated scene")
        dur = max(3.0, min(10.0, 3.0 + len(s.split()) / 2.5))
        result.append({
            "scene_number": i,
            "narration": s,
            "visual_prompt": (
                f"{style}, animated short film style. Scene: {s}. "
                "Expressive characters, coherent background, studio Ghibli-inspired lighting, "
                "smooth animation, 2D cinematic look."
            ),
            "mood": mood,
            "duration_seconds": round(dur, 1),
            "character": None,
            "expression": "neutral",
        })
    return result

async def make_scenes(story: str, language: str) -> tuple[list[dict], list[dict], str]:
    """Returns (scenes, characters, engine). characters is [] for a plain
    (non-dialogue) story."""
    # Dialogue script ("Name(Role): line") is parsed deterministically first
    # -- it carries exact character/voice/expression info that an LLM could
    # paraphrase or drop, and it works with zero Ollama/network dependency.
    dialogue = parse_dialogue_script(story, language)
    if dialogue is not None:
        scenes, characters = dialogue
        return scenes, characters, "dialogue-script"

    prompt = f"{SYSTEM}\nLanguage: {language}\nStory:\n{story}"
    try:
        async with httpx.AsyncClient(timeout=90) as client:
            r = await client.post(
                f"{settings.ollama_url}/api/generate",
                json={"model": settings.ollama_model, "prompt": prompt,
                      "stream": False, "format": "json"},
            )
            r.raise_for_status()
            raw = r.json().get("response", "")
            obj = json.loads(raw)
            scenes_raw = obj.get("scenes", [])
            scenes = []
            for i, s in enumerate(scenes_raw, 1):
                scenes.append({
                    "scene_number": i,
                    "narration": str(s.get("narration", ""))[:600],
                    "visual_prompt": str(s.get("visual_prompt", "Animated cinematic scene"))[:800],
                    "mood": s.get("mood", "calm") if s.get("mood") in
                        ["calm","happy","sad","action","suspense","surprise"] else "calm",
                    "duration_seconds": max(3.0, min(10.0, float(s.get("duration_seconds", 5)))),
                    "character": None,
                    "expression": "neutral",
                })
            if scenes:
                return scenes, [], "ollama"
    except Exception:
        pass
    return _split_fallback(story, language), [], "keyword-fallback"
