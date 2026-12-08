"""Free text translation for the voice track (MyMemory, no key needed).

Only the words the voice speaks are translated; the narration text and the
subtitles stay as written. Anonymous use allows about 5,000 characters a day.
"""
import html
import re

import httpx

MYMEMORY_URL = "https://api.mymemory.translated.net/get"

# Unicode blocks of the Indian scripts we support; anything else counts as English.
_SCRIPTS = {
    "hi": ("ऀ", "ॿ"),
    "ta": ("஀", "௿"),
    "te": ("ఀ", "౿"),
    "kn": ("ಀ", "೿"),
    "ml": ("ഀ", "ൿ"),
}

LANGUAGE_NAMES = {"en": "English", "ta": "Tamil", "hi": "Hindi",
                  "ml": "Malayalam", "te": "Telugu", "kn": "Kannada"}


class TranslationError(RuntimeError):
    pass


def detect_lang(text: str) -> str:
    """Language of the text from its script (Indian scripts), else English."""
    counts = {code: sum(1 for ch in text if lo <= ch <= hi)
              for code, (lo, hi) in _SCRIPTS.items()}
    best = max(counts, key=counts.get)
    return best if counts[best] > 0 else "en"


def _chunks(text: str, limit: int = 450) -> list[str]:
    """MyMemory accepts up to 500 bytes-ish per request: split on sentences."""
    if len(text) <= limit:
        return [text]
    parts, cur = [], ""
    for sentence in re.split(r"(?<=[.!?।])\s+", text):
        if cur and len(cur) + 1 + len(sentence) > limit:
            parts.append(cur)
            cur = sentence
        else:
            cur = f"{cur} {sentence}".strip()
    if cur:
        parts.append(cur)
    return parts


async def translate(text: str, src: str, dst: str, client: httpx.AsyncClient) -> str:
    if src == dst or not text.strip():
        return text
    out = []
    for part in _chunks(text):
        try:
            r = await client.get(MYMEMORY_URL, params={"q": part, "langpair": f"{src}|{dst}"},
                                 timeout=30)
            d = r.json()
        except Exception as e:
            raise TranslationError(f"translation service not reachable ({e.__class__.__name__})")
        status = str(d.get("responseStatus", r.status_code))
        result = html.unescape(((d.get("responseData") or {}).get("translatedText") or "").strip())
        if status != "200" or d.get("quotaFinished") or "MYMEMORY WARNING" in result.upper() or not result:
            raise TranslationError(str(d.get("responseDetails") or result or f"status {status}")[:200])
        # A non-English target must come back in that script (MyMemory sometimes
        # echoes the source when it has no match).
        if dst != "en" and detect_lang(result) != dst:
            raise TranslationError(f"no {LANGUAGE_NAMES.get(dst, dst)} translation returned")
        out.append(result)
    return " ".join(out)
