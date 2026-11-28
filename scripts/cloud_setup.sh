#!/usr/bin/env bash
# Cloud development setup for Movie Studio (Claude Code on the web, Linux).
# Installs Flutter (same 3.50 / Dart 3.14 line as the laptop), the backend's
# Python packages and a system FFmpeg. Safe to run again (skips what exists).
#
# Use as the environment's setup script, or run by hand:
#   bash movie-studio/scripts/cloud_setup.sh
set -euo pipefail

FLUTTER_VERSION="3.50.1"
FLUTTER_DIR="/opt/flutter"
REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

# 1. FFmpeg + FFprobe (Ubuntu build: libx264 instead of the laptop's libopenh264;
#    the backend picks whichever H.264 encoder exists).
if ! command -v ffmpeg >/dev/null 2>&1; then
  apt-get update -y && apt-get install -y --no-install-recommends ffmpeg
fi

# 2. Flutter SDK.
if [ ! -x "$FLUTTER_DIR/bin/flutter" ]; then
  curl -fsSL -o /tmp/flutter.tar.xz \
    "https://storage.googleapis.com/flutter_infra_release/releases/stable/linux/flutter_linux_${FLUTTER_VERSION}-stable.tar.xz"
  tar -xf /tmp/flutter.tar.xz -C /opt
  rm -f /tmp/flutter.tar.xz
fi
git config --global --add safe.directory "$FLUTTER_DIR"
ln -sf "$FLUTTER_DIR/bin/flutter" /usr/local/bin/flutter
ln -sf "$FLUTTER_DIR/bin/dart" /usr/local/bin/dart
"$FLUTTER_DIR/bin/flutter" config --no-analytics >/dev/null 2>&1 || true
"$FLUTTER_DIR/bin/dart" --disable-analytics >/dev/null 2>&1 || true

# 3. Backend Python packages.
pip install -q -r "$REPO_DIR/backend/requirements-dev.txt"

# 4. Dart packages.
(cd "$REPO_DIR" && "$FLUTTER_DIR/bin/flutter" pub get)

echo "Cloud setup done. For the real-FFmpeg tests: export FFMPEG_PATH=$(command -v ffmpeg) FFPROBE_PATH=$(command -v ffprobe)"
