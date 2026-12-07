import os

class Settings:
    app_name: str = "StoryForge AI"
    storage_dir: str = os.getenv("STORYFORGE_STORAGE", "storage")
    ollama_url: str = os.getenv("OLLAMA_URL", "http://127.0.0.1:11434")
    ollama_model: str = os.getenv("OLLAMA_MODEL", "qwen3.5:2b-q4_K_M")
    wav2lip_dir: str = os.getenv("WAV2LIP_DIR", "")
    wav2lip_checkpoint: str = os.getenv("WAV2LIP_CHECKPOINT", "")
    ffmpeg_bin: str = os.getenv("FFMPEG_BIN", "ffmpeg")

settings = Settings()
