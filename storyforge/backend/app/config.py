from pydantic_settings import BaseSettings, SettingsConfigDict

class Settings(BaseSettings):
    app_name: str = "StoryForge AI"
    storage_dir: str = "storage"
    ollama_url: str = "http://127.0.0.1:11434"
    ollama_model: str = "qwen3.5:2b-q4_K_M"   # matches user's installed model
    wav2lip_dir: str = ""
    wav2lip_checkpoint: str = ""
    ffmpeg_bin: str = "ffmpeg"
    model_config = SettingsConfigDict(env_file=".env", extra="ignore")

settings = Settings()
