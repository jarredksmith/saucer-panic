#!/bin/bash
# Brings the backbox display's firmware up to date over its USB cable. pi/play.sh runs this
# before every game; it does nothing unless a display is plugged in and is out of date.
#   backbox_update.sh           update if needed
#   backbox_update.sh --force   flash regardless
REPO="$(cd "$(dirname "$0")/.." && pwd)"
APP="$REPO/backbox/firmware-app.bin"
WANT="$(cat "$REPO/backbox/firmware.version" 2>/dev/null)"
PORT="$(ls /dev/ttyUSB* /dev/ttyACM* 2>/dev/null | head -1)"
[ -n "$PORT" ] && [ -f "$APP" ] && [ -n "$WANT" ] || exit 0
if [ "$1" != "--force" ]; then
  HAVE="$(timeout 12 python3 "$REPO/pi/backbox_bridge.py" --port "$PORT" version 2>/dev/null)"
  [ "$HAVE" = "$WANT" ] && exit 0
  echo "Backbox display has firmware '${HAVE:-unknown}', the game wants '$WANT'."
fi
TOOL=""
for t in esptool esptool.py; do command -v "$t" >/dev/null 2>&1 && TOOL="$t" && break; done
if [ -z "$TOOL" ] && python3 -m esptool version >/dev/null 2>&1; then TOOL="python3 -m esptool"; fi
if [ -z "$TOOL" ]; then
  echo "Installing the flashing tool (one time)..."
  sudo -n apt-get install -y esptool >/dev/null 2>&1
  for t in esptool esptool.py; do command -v "$t" >/dev/null 2>&1 && TOOL="$t" && break; done
fi
if [ -z "$TOOL" ]; then
  echo "Could not install esptool, so the backbox was not updated. Run:  sudo apt install esptool"
  exit 0
fi
echo "Updating the backbox display (about a minute)..."
# --no-stub talks to the chip's built-in loader. The esptool package in Raspberry Pi OS is missing
# the helper program it would otherwise upload first, so this is the way that works everywhere.
flash() { timeout 240 $TOOL --chip esp32 --port "$PORT" --baud "$1" $2 write_flash 0x10000 "$APP"; }
if flash 460800 --no-stub || flash 115200 --no-stub || flash 460800 ""; then
  echo "Backbox display updated."
else
  echo "The update did not go through. The game will start anyway; the display keeps its old firmware."
  echo "If this keeps happening, hold the BOOT button on the display while this runs:  $REPO/pi/backbox_update.sh --force"
fi
exit 0
