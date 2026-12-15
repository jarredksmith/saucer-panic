#!/bin/bash
# Starts the game from the prebuilt pack (dist/saucer-panic.pck). Nothing is imported on the Pi.
REPO="$(cd "$(dirname "$0")/.." && pwd)"
BIN="$(ls "$HOME"/godot/Godot_v*_linux.arm64 2>/dev/null | sort -V | tail -1)"
if [ -z "$BIN" ]; then echo "Godot is missing. Run:  bash $REPO/pi/install.sh"; exit 1; fi
cd "$HOME"
exec "$BIN" --main-pack "$REPO/dist/saucer-panic.pck" "$@"
