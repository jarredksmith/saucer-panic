#!/bin/bash
# Puts the Pi's boot back the way it was before pi/bootscreen.sh.
BK="$HOME/.pinball-boot-backup"
BOOT=/boot/firmware
[ -f "$BOOT/cmdline.txt" ] || BOOT=/boot
if [ ! -f "$BK/cmdline.txt" ]; then echo "Nothing to undo (no backup in $BK)."; exit 1; fi
sudo cp "$BK/cmdline.txt" "$BOOT/cmdline.txt"
sudo cp "$BK/config.txt" "$BOOT/config.txt"
[ -f "$BK/lightdm.conf" ] && sudo cp "$BK/lightdm.conf" /etc/lightdm/lightdm.conf
[ -f "$BK/bootloader.conf" ] && sudo rpi-eeprom-config --apply "$BK/bootloader.conf"
sudo rm -f /usr/share/wayland-sessions/pinball.desktop /usr/local/bin/pinball-session
OLD="$(cat "$BK/theme" 2>/dev/null)"
sudo plymouth-set-default-theme -R "${OLD:-pix}" 2>/dev/null || sudo plymouth-set-default-theme -R details
sudo rm -rf /usr/share/plymouth/themes/pinball
echo "Back to the original boot. Restart with:  sudo reboot"
