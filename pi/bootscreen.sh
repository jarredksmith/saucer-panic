#!/bin/bash
# Makes the cabinet boot straight into the game behind a loading screen:
#   - no rainbow square, no scrolling boot text, no Raspberry Pi desktop
#   - pi/boot/splash_*.png with a loading bar while the Pi starts
#   - the game runs on its own (in "cage") instead of on top of the desktop
# usage:  bash pi/bootscreen.sh            picture turned the way the game turns itself (90)
#         bash pi/bootscreen.sh 270        if your game is turned the other way (or 0 for none)
#         bash pi/bootscreen.sh 90 --hide-bootloader    also hide the Pi's very first diagnostics screen
# Undo everything with:  bash pi/bootscreen_undo.sh
set -e
ROT="${1:-90}"
REPO="$(cd "$(dirname "$0")/.." && pwd)"
SRC="$REPO/pi/boot"
THEME=/usr/share/plymouth/themes/pinball
BK="$HOME/.pinball-boot-backup"
BOOT=/boot/firmware
[ -f "$BOOT/cmdline.txt" ] || BOOT=/boot
LDM=/etc/lightdm/lightdm.conf

if [ ! -f "$SRC/splash_$ROT.png" ]; then echo "Rotation must be 0, 90 or 270."; exit 1; fi
if [ ! -f "$BOOT/cmdline.txt" ]; then echo "Can't find cmdline.txt; this doesn't look like Raspberry Pi OS."; exit 1; fi
if [ ! -x "$REPO/pi/run.sh" ]; then bash "$REPO/pi/install.sh"; fi

# keep the originals the first time only, so undo always returns to how the Pi was
mkdir -p "$BK"
[ -f "$BK/cmdline.txt" ] || cp "$BOOT/cmdline.txt" "$BK/cmdline.txt"
[ -f "$BK/config.txt" ] || cp "$BOOT/config.txt" "$BK/config.txt"
if [ -f "$LDM" ] && [ ! -f "$BK/lightdm.conf" ]; then cp "$LDM" "$BK/lightdm.conf"; fi

echo "Installing the boot screen tools..."
sudo apt-get update -qq
sudo apt-get install -y plymouth plymouth-themes cage xwayland
[ -f "$BK/theme" ] || (plymouth-set-default-theme 2>/dev/null || sudo plymouth-set-default-theme) > "$BK/theme" || true

# 1. the loading picture and bar
sudo mkdir -p "$THEME"
sudo cp "$SRC/splash_$ROT.png" "$THEME/splash.png"
sudo cp "$SRC/fill.png" "$THEME/fill.png"
sed "s/@ROT@/$ROT/" "$SRC/pinball.script" | sudo tee "$THEME/pinball.script" >/dev/null
sudo tee "$THEME/pinball.plymouth" >/dev/null <<PLY
[Plymouth Theme]
Name=Pinball
Description=Loading screen for the pinball cabinet
ModuleName=script

[script]
ImageDir=$THEME
ScriptFile=$THEME/pinball.script
PLY

# 2. a quiet boot: no rainbow, no penguins, no text, no blinking cursor
sudo python3 - "$BOOT/cmdline.txt" <<'PY'
import sys
p = sys.argv[1]
words = open(p).read().split()
words = ["console=tty3" if w == "console=tty1" else w for w in words]
for w in ["quiet", "splash", "loglevel=3", "logo.nologo", "vt.global_cursor_default=0", "plymouth.ignore-serial-consoles"]:
    if w not in words:
        words.append(w)
open(p, "w").write(" ".join(words) + "\n")
PY
grep -q '^disable_splash=1' "$BOOT/config.txt" || echo 'disable_splash=1' | sudo tee -a "$BOOT/config.txt" >/dev/null

# 3. the game instead of the desktop
sudo tee /usr/local/bin/pinball-session >/dev/null <<SES
#!/bin/bash
# Runs the game with nothing else on the screen. It comes back if it is closed; if it cannot
# start at all, the desktop is put back for the next boot.
while true; do
  S=\$(date +%s)
  cage -s -- "$REPO/pi/run.sh"
  if [ \$(( \$(date +%s) - S )) -lt 15 ]; then break; fi
done
sudo -n cp "$BK/lightdm.conf" "$LDM" 2>/dev/null
SES
sudo chmod +x /usr/local/bin/pinball-session
sudo mkdir -p /usr/share/wayland-sessions
sudo tee /usr/share/wayland-sessions/pinball.desktop >/dev/null <<DESK
[Desktop Entry]
Name=Pinball
Comment=The pinball game on its own, without the desktop
Exec=/usr/local/bin/pinball-session
Type=Application
DESK
DESKTOP_OFF=no
if [ -f "$LDM" ] && grep -q '^autologin-session=' "$LDM"; then
  sudo sed -i 's/^autologin-session=.*/autologin-session=pinball/' "$LDM"
  DESKTOP_OFF=yes
fi

# 4. optional: the bootloader's own diagnostics screen, shown for a moment at power-on
if [ "$2" = "--hide-bootloader" ]; then
  if command -v rpi-eeprom-config >/dev/null; then
    [ -f "$BK/bootloader.conf" ] || sudo rpi-eeprom-config > "$BK/bootloader.conf"
    grep -v '^DISABLE_HDMI=' "$BK/bootloader.conf" > /tmp/pinball-bootloader.conf
    echo 'DISABLE_HDMI=1' >> /tmp/pinball-bootloader.conf
    sudo rpi-eeprom-config --apply /tmp/pinball-bootloader.conf
  else
    echo "rpi-eeprom-config is not installed, so the bootloader screen was left alone."
  fi
fi

echo "Building the boot image (this takes a minute)..."
sudo plymouth-set-default-theme -R pinball

echo
echo "Done. Restart to see it:  sudo reboot"
if [ "$DESKTOP_OFF" = "no" ]; then
  echo "NOTE: this Pi does not log in to the desktop through lightdm, so the desktop was left on."
  echo "      The loading screen will show, but the desktop will still appear before the game."
fi
echo "To go back to how it was:  bash $REPO/pi/bootscreen_undo.sh"
