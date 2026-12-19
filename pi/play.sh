#!/bin/bash
# Starts the game from the prebuilt pack (dist/saucer-panic.pck). Nothing is imported on the Pi.
REPO="$(cd "$(dirname "$0")/.." && pwd)"
BIN="$(ls "$HOME"/godot/Godot_v*_linux.arm64 2>/dev/null | sort -V | tail -1)"
if [ -z "$BIN" ]; then echo "Godot is missing. Run:  bash $REPO/pi/install.sh"; exit 1; fi
# Bring the backbox display up to date first (does nothing if it is current or not plugged in).
"$REPO/pi/backbox_update.sh"
# The backbox display, if one is plugged in, gets its scores through this helper.
python3 "$REPO/pi/backbox_bridge.py" >/dev/null 2>&1 &
BRIDGE=$!
cd "$HOME"
# Everything after the "--" reaches the game itself (for example --fps or --aa=2).
"$BIN" --main-pack "$REPO/dist/saucer-panic.pck" -- "$@"
kill "$BRIDGE" 2>/dev/null
