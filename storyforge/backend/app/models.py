from pydantic import BaseModel, Field
from typing import Optional

class ProjectCreate(BaseModel):
    title: str
    story: str
    language: str = "en"           # "en" or "ta"
    voice_gender: str = "female"   # "female" or "male"

class VoiceRequest(BaseModel):
    voice: str = "en-US-AriaNeural"
    rate: str = "+0%"
    pitch: str = "+0Hz"
    language: Optional[str] = None   # voice language: en ta hi ml te kn (None = project's)
    gender: Optional[str] = None     # "female" | "male" (None = project's)

class FinalizeRequest(BaseModel):
    music_path: Optional[str] = None
    add_subtitles: bool = True
    resolution: str = "720p"       # "480p" | "720p" | "1080p"
    aspect: str = "16:9"           # "16:9" | "9:16"

class Scene(BaseModel):
    scene_number: int
    narration: str
    visual_prompt: str
    mood: str = "neutral"
    duration_seconds: float = 5.0
    voice_path: Optional[str] = None      # per-shot voice MP3
    video_path: Optional[str] = None      # imported clip MP4
    subtitle_text: Optional[str] = None   # for SRT
    character: Optional[str] = None       # speaker name, None = plain narration
    expression: str = "neutral"           # the speaking character's facial expression this line

class CharacterProfile(BaseModel):
    """A character found in a dialogue-style story ("Name(Role): line").
    voice_id/rate/pitch are picked once (so the same character always sounds
    the same for the whole project); description is a fixed phrase repeated
    in every scene's visual_prompt so the render model is nudged toward the
    same look each time -- this helps but does NOT guarantee an identical
    face/body across independently-generated clips. reference_image_path is
    optional and experimental: see kaggle_auto.py / the render notebook for
    what it actually does (and does not) do with it."""
    name: str
    role: Optional[str] = None
    voice_id: Optional[str] = None
    voice_rate: str = "+0%"
    voice_pitch: str = "+0Hz"
    description: str = ""
    reference_image_path: Optional[str] = None

VOICE_MAP = {
    # Indian-language Edge TTS only ships one female + one male neural voice
    # each, so two same-gender characters in these languages can only be
    # told apart by pitch/rate (see planner.PITCH_RATE_VARIANTS), not a
    # genuinely different voice.
    "ta": {"female": "ta-IN-PallaviNeural", "male": "ta-IN-ValluvarNeural"},
    "en": {"female": "en-US-AriaNeural",    "male": "en-US-GuyNeural"},
    "hi": {"female": "hi-IN-SwaraNeural",   "male": "hi-IN-MadhurNeural"},
    "ml": {"female": "ml-IN-SobhanaNeural", "male": "ml-IN-MidhunNeural"},
    "te": {"female": "te-IN-ShrutiNeural",  "male": "te-IN-MohanNeural"},
    "kn": {"female": "kn-IN-SapnaNeural",   "male": "kn-IN-GaganNeural"},
}

# English has many more Edge TTS neural voices, so multiple characters of the
# same gender can get genuinely different voices instead of just pitch/rate
# tweaks on one voice.
EN_VOICE_POOL = {
    "female": ["en-US-AriaNeural", "en-US-JennyNeural", "en-US-SaraNeural",
               "en-US-NancyNeural", "en-US-MichelleNeural", "en-US-AmberNeural"],
    "male": ["en-US-GuyNeural", "en-US-DavisNeural", "en-US-TonyNeural",
             "en-US-JasonNeural", "en-US-EricNeural", "en-US-BrandonNeural"],
}
