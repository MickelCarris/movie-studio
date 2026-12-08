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

VOICE_MAP = {
    "ta": {"female": "ta-IN-PallaviNeural", "male": "ta-IN-ValluvarNeural"},
    "en": {"female": "en-US-AriaNeural",    "male": "en-US-GuyNeural"},
    "hi": {"female": "hi-IN-SwaraNeural",   "male": "hi-IN-MadhurNeural"},
    "ml": {"female": "ml-IN-SobhanaNeural", "male": "ml-IN-MidhunNeural"},
    "te": {"female": "te-IN-ShrutiNeural",  "male": "te-IN-MohanNeural"},
    "kn": {"female": "kn-IN-SapnaNeural",   "male": "kn-IN-GaganNeural"},
}
