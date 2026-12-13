#!/data/data/com.termux/files/usr/bin/bash
# One-time setup: start the StoryForge backend whenever Termux is opened
# (the app's "Start backend" button opens Termux). The backend stops by
# itself after 15 idle minutes when no Kaggle render is running.
# Safe to run again.

SCRIPT="$HOME/movie-studio/storyforge/scripts/start_backend.sh"
chmod +x "$SCRIPT"

# (No start on phone boot: the backend runs only while the app needs it.)
rm -f "$HOME/.termux/boot/storyforge.sh"

# Opening Termux (fallback path -- see below for the normal, invisible path)
MARK="# storyforge-autostart"
touch "$HOME/.bashrc"
if ! grep -q "$MARK" "$HOME/.bashrc"; then
  printf '\n%s\n( bash "%s" >/dev/null 2>&1 & )\n' "$MARK" "$SCRIPT" >> "$HOME/.bashrc"
fi

# Lets the app start the backend via Termux's RUN_COMMAND service
# (background, no Termux UI) instead of having to open Termux every time.
# See https://github.com/termux/termux-app/wiki/RUN_COMMAND-Intent and
# mobile/lib/backend.dart's startBackendInBackground(). Still falls back to
# opening Termux above if the app's RUN_COMMAND permission isn't granted in
# Android's settings, or on an older Termux without RUN_COMMAND.
PROPS="$HOME/.termux/termux.properties"
mkdir -p "$HOME/.termux"
touch "$PROPS"
if ! grep -q '^allow-external-apps *= *true' "$PROPS"; then
  printf '\nallow-external-apps = true\n' >> "$PROPS"
  echo "Added allow-external-apps = true to $PROPS"
fi
termux-reload-settings 2>/dev/null || true

echo "OK: the backend starts whenever Termux opens, and the StoryForge app"
echo "can also start it invisibly via RUN_COMMAND (grant it the permission"
echo "if/when Android asks)."
