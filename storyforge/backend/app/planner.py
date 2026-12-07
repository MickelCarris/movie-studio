"""Story → scene plan. Tries Ollama first, falls back to sentence split."""
import json, re
import httpx
from .config import settings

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
                f"{style}, {language} animated short film style. Scene: {s}. "
                "Expressive characters, coherent background, studio Ghibli-inspired lighting, "
                "smooth animation, 2D cinematic look."
            ),
            "mood": mood,
            "duration_seconds": round(dur, 1),
        })
    return result

async def make_scenes(story: str, language: str) -> tuple[list[dict], str]:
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
                })
            if scenes:
                return scenes, "ollama"
    except Exception:
        pass
    return _split_fallback(story, language), "keyword-fallback"
