#!/bin/bash
# Rebuilds the backbox display firmware (needs PlatformIO) after its code or the table art changes.
# The version is a hash of the sources, so the Pi can tell when the display is out of date.
set -e
cd "$(dirname "$0")/.."
python3 tools/build_backbox_art.py
V="$(cat backbox/firmware/src/main.cpp backbox/firmware/src/render.h backbox/firmware/src/art.h | sha256sum | cut -c1-10)"
echo "#define FW_VERSION \"$V\"" > backbox/firmware/src/version.h
(cd backbox/firmware && pio run)
B=backbox/firmware/.pio/build/cyd
cp "$B/firmware.bin" backbox/firmware-app.bin            # the app alone: what the Pi flashes, at 0x10000
python3 ~/.platformio/packages/tool-esptoolpy/esptool.py --chip esp32 merge_bin -o backbox/saucer-panic-backbox.bin \
  --flash_mode dio --flash_size 4MB 0x1000 "$B/bootloader.bin" 0x8000 "$B/partitions.bin" \
  0xe000 ~/.platformio/packages/framework-arduinoespressif32/tools/partitions/boot_app0.bin 0x10000 "$B/firmware.bin" >/dev/null
echo "$V" > backbox/firmware.version
echo "backbox firmware $V"
