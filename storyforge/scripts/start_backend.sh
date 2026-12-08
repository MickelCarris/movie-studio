#!/data/data/com.termux/files/usr/bin/bash
# Start the StoryForge backend in the background if it isn't running yet.
# Safe to run any number of times. Used by Termux:Boot (phone start-up)
# and by ~/.bashrc (opening Termux, e.g. from the app's "Start backend" button).

REPO="${STORYFORGE_REPO:-$HOME/movie-studio}"
PORT="${STORYFORGE_PORT:-8000}"
LOG="$HOME/backend.log"

# Already running? Nothing to do.
if curl -s -m 2 "http://127.0.0.1:$PORT/" >/dev/null 2>&1; then
  exit 0
fi

# Get the latest code when online (fast-forward only; never blocks start-up).
if [ -d "$REPO/.git" ]; then
  timeout 20 git -C "$REPO" pull -q --ff-only origin feature/storyforge-pipeline >/dev/null 2>&1 || true
fi

cd "$REPO/storyforge/backend" || { echo "StoryForge: $REPO/storyforge/backend not found" >&2; exit 1; }
nohup python -m uvicorn app.main:app --host 0.0.0.0 --port "$PORT" > "$LOG" 2>&1 &

# Wait up to 20 s for it to answer, so callers know it's up.
for _ in $(seq 1 20); do
  sleep 1
  if curl -s -m 2 "http://127.0.0.1:$PORT/" >/dev/null 2>&1; then
    exit 0
  fi
done
echo "StoryForge backend did not start; see $LOG" >&2
exit 1
