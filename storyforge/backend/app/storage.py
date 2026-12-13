import json, uuid
from pathlib import Path
from .config import settings

def _root() -> Path:
    p = Path(settings.storage_dir).resolve()
    p.mkdir(parents=True, exist_ok=True)
    return p

def project_dir(pid: str) -> Path:
    d = _root() / pid
    for sub in ("audio", "clips", "assets", "subtitles"):
        (d / sub).mkdir(parents=True, exist_ok=True)
    return d

def new_project(title: str, story: str, language: str, voice_gender: str) -> dict:
    pid = uuid.uuid4().hex
    data = {
        "id": pid, "title": title, "story": story,
        "language": language, "voice_gender": voice_gender,
        "scenes": [], "scene_engine": None, "characters": [],
    }
    save_project(pid, data)
    return data

def load_project(pid: str) -> dict:
    path = _root() / pid / "project.json"
    if not path.exists():
        raise FileNotFoundError(f"Project {pid} not found")
    return json.loads(path.read_text("utf-8"))

def save_project(pid: str, data: dict) -> None:
    project_dir(pid)   # ensure dirs exist
    path = _root() / pid / "project.json"
    path.write_text(json.dumps(data, indent=2, ensure_ascii=False), encoding="utf-8")

def save_json(path: Path, data: dict) -> None:
    path.write_text(json.dumps(data, indent=2, ensure_ascii=False), encoding="utf-8")
