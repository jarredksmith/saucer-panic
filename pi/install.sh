#!/bin/bash
# Sets up Saucer Panic on a Raspberry Pi 4 running 64-bit Raspberry Pi OS (desktop).
# Run from inside the cloned repo:  bash pi/install.sh
set -e
VER=4.8-stable
REPO="$(cd "$(dirname "$0")/.." && pwd)"
BIN="$HOME/godot/Godot_v${VER}_linux.arm64"

if [ "$(uname -m)" != "aarch64" ]; then
  echo "This needs the 64-bit Raspberry Pi OS (uname -m should say aarch64)."; exit 1
fi
mkdir -p "$HOME/godot"
if [ ! -x "$BIN" ]; then
  echo "Downloading Godot $VER..."
  wget -q --show-progress -O /tmp/godot.zip \
    "https://github.com/godotengine/godot/releases/download/${VER}/Godot_v${VER}_linux.arm64.zip"
  unzip -o -q /tmp/godot.zip -d "$HOME/godot"
  chmod +x "$BIN"
fi
rm -rf "$REPO/.godot"
echo "Importing game assets (first time takes a minute)..."
"$BIN" --headless --path "$REPO" --import >/dev/null 2>&1 || true

cat > "$REPO/pi/run.sh" <<RUN
#!/bin/bash
# Re-import the game files whenever the repo has changed (for example after "git pull").
NOW="\$(git -C "$REPO" rev-parse HEAD 2>/dev/null)"
if [ "\$NOW" != "\$(cat "$REPO/.godot/imported_at" 2>/dev/null)" ]; then
  "$BIN" --headless --path "$REPO" --import >/dev/null 2>&1
  echo "\$NOW" > "$REPO/.godot/imported_at"
fi
exec "$BIN" --path "$REPO" "\$@"
RUN
chmod +x "$REPO/pi/run.sh"

mkdir -p "$HOME/.config/autostart"
cat > "$HOME/.config/autostart/saucer-panic.desktop" <<DESK
[Desktop Entry]
Type=Application
Name=Saucer Panic
Exec=$REPO/pi/run.sh
DESK
echo "Done. Start it now with:  $REPO/pi/run.sh"
echo "It will also start by itself the next time the Pi boots to the desktop."
