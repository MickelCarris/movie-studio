#!/data/data/com.termux/files/usr/bin/bash
# One-time setup: start the StoryForge backend whenever Termux is opened
# (the app's "Start backend" button opens Termux). The backend stops by
# itself after 15 idle minutes when no Kaggle render is running.
# Safe to run again.

SCRIPT="$HOME/movie-studio/storyforge/scripts/start_backend.sh"
chmod +x "$SCRIPT"

# (No start on phone boot: the backend runs only while the app needs it.)
rm -f "$HOME/.termux/boot/storyforge.sh"

# Opening Termux
MARK="# storyforge-autostart"
touch "$HOME/.bashrc"
if ! grep -q "$MARK" "$HOME/.bashrc"; then
  printf '\n%s\n( bash "%s" >/dev/null 2>&1 & )\n' "$MARK" "$SCRIPT" >> "$HOME/.bashrc"
fi

echo "OK: the backend starts whenever Termux opens (app: Start backend)."
