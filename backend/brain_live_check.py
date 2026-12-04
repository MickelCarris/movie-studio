"""Try Movie Brain's real AI on plain sentences and show what it understood.

Needs Ollama running with the model pulled (see MORNING_REPORT.md). Run from
the project folder:

    python backend\\brain_live_check.py
    python backend\\brain_live_check.py --provider gemini   (optional, online)

Nothing is edited: this only asks the AI to interpret and prints the checked
actions and how long each sentence took.
"""

from __future__ import annotations

import argparse
import sys
import time
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))

from backend import brain  # noqa: E402

SENTENCES = [
    "write a story about a robot who learns to paint",
    "Please write a story about a lost dog",
    "Can you make me a short horror film about a haunted house?",
    "I want a character called Maya, a brave pilot",
    "Write a sci-fi story about a robot, create a character for it, then make a 30-second cinematic edit",
    "cut the first clip down to 5 seconds",
    "make the second clip shorter",
    "remove the last clip",
    "put clip 2 before clip 1",
    "save my movie as a video file",
    "add some background music",
    "split the first clip at 4 seconds and put a title that says The End at the end",
]

# Stage 2/3 features (audio, titles, export). Scored separately.
NEW_SENTENCES = [
    "add the piano music quietly",
    "lower the music",
    "fade out at the end",
    "mute the second clip",
    "add a title 'The Lost Dog' at the start",
    "add end credits: Directed by Karthik",
    "crossfade between the clips",
    "export it for YouTube Shorts",
]

# Cloud session 2026-11-27 features (subtitles action, speed). Scored separately.
LATEST_SENTENCES = [
    "add subtitles",
    "make subtitles in English",
    "make the second clip slow motion",
    "speed up the first clip 2x",
    "play the last clip in reverse",
    "make clip 2 half speed and add subtitles in Hindi",
]

# cutout-stage1 features (animate, make_scene). Scored separately.
ANIMATE_SENTENCES = [
    "animate kittu and meena in a sunny park for 8 seconds",
    "make a funny animated scene with vada in a room",
]

CONTEXT = brain.BrainContext.model_validate(
    {
        "assets": [
            {"filename": "beach.mp4", "duration_seconds": 12},
            {"filename": "city.mov", "duration_seconds": 8},
            {"filename": "forest.mp4", "duration_seconds": 20},
        ],
        "timeline": [
            {"position": 1, "filename": "beach.mp4", "start_seconds": 0, "end_seconds": 12, "source_duration_seconds": 12},
            {"position": 2, "filename": "city.mov", "start_seconds": 0, "end_seconds": 8, "source_duration_seconds": 8},
            {"position": 3, "filename": "forest.mp4", "start_seconds": 0, "end_seconds": 20, "source_duration_seconds": 20},
        ],
        "characters": [],
        "has_story": False,
        "music_files": [{"filename": "calm_piano.mp3", "duration_seconds": 95}],
        "has_music": True,
    }
)


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--provider", choices=["ollama", "gemini"], default="ollama")
    parser.add_argument("--set", choices=["original", "new", "latest", "all"], default="all")
    args = parser.parse_args()

    gemini_call = None
    if args.provider == "gemini":
        from backend import main as backend_main

        gemini_call = backend_main._brain_gemini_call()
    else:
        status = brain.ollama_status()
        print(f"Ollama: running={status['running']} model={status['model']} installed={status['model_installed']}")
        if not status["model_installed"]:
            print(status["message"])
            return 1

    total = 0.0
    sentences = {
        "original": SENTENCES,
        "new": NEW_SENTENCES,
        "latest": LATEST_SENTENCES,
        "all": SENTENCES + NEW_SENTENCES + LATEST_SENTENCES,
    }[args.set]
    for sentence in sentences:
        started = time.perf_counter()
        try:
            result = brain.interpret(
                brain.InterpretRequest(text=sentence, context=CONTEXT, provider=args.provider),
                gemini_call=gemini_call,
            )
            actions = result["actions"]
        except brain.BrainAIError as error:
            actions = [{"error": error.message}]
        seconds = time.perf_counter() - started
        total += seconds
        print(f"\n[{seconds:5.1f}s] {sentence}")
        for action in actions:
            print(f"         -> {action}")
    print(f"\nTotal {total:.0f}s, average {total / len(sentences):.1f}s per sentence.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
