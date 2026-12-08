#!/data/data/com.termux/files/usr/bin/bash
# One-time setup: start the StoryForge backend automatically
#   1. when the phone boots (needs the Termux:Boot app from F-Droid, opened once)
#   2. whenever Termux is opened (the app's "Start backend" button opens Termux)
# Safe to run again.

SCRIPT="$HOME/movie-studio/storyforge/scripts/start_backend.sh"
chmod +x "$SCRIPT"

# 1. Termux:Boot
mkdir -p "$HOME/.termux/boot"
cat > "$HOME/.termux/boot/storyforge.sh" << EOF
#!/data/data/com.termux/files/usr/bin/bash
sleep 15   # give the network a moment after boot
bash "$SCRIPT"
EOF
chmod +x "$HOME/.termux/boot/storyforge.sh"

# 2. Opening Termux
MARK="# storyforge-autostart"
touch "$HOME/.bashrc"
if ! grep -q "$MARK" "$HOME/.bashrc"; then
  printf '\n%s\n( bash "%s" >/dev/null 2>&1 & )\n' "$MARK" "$SCRIPT" >> "$HOME/.bashrc"
fi

echo "OK: backend will start on phone boot and whenever Termux opens."
echo "For start on phone boot: install Termux:Boot from F-Droid and open it once."
