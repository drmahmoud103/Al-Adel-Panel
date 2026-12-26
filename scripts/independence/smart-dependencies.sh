#!/bin/sh
echo "=========================================="
echo "   Al-Adel Smart Dependency Installer"
echo "=========================================="

PY_VER=$(python3 --version 2>/dev/null || python --version 2>/dev/null)
echo "[INFO] Python: ${PY_VER:-unknown}"

AVAIL_KB=$(df -k / 2>/dev/null | awk 'NR==2 {print $4}')
if [ -n "$AVAIL_KB" ] && [ "$AVAIL_KB" -lt 15360 ]; then
  echo "[WARN] Low root free space (${AVAIL_KB} KB). Consider cleaning space or using external storage."
fi

echo "[INFO] Updating opkg feeds..."
opkg update >/dev/null 2>&1 || opkg update

INSTALLED_CACHE=$(opkg list-installed 2>/dev/null | awk '{print $1}')

is_installed() {
  echo "$INSTALLED_CACHE" | grep -qx "$1"
}

can_install() {
  opkg info "$1" 2>/dev/null | grep -q "^Package:"
}

install_pkg() {
  PKG="$1"
  if is_installed "$PKG"; then
    echo "[ OK ] $PKG already installed"
    return 0
  fi
  if ! can_install "$PKG"; then
    echo "[SKIP] $PKG not available in current image feeds"
    return 0
  fi
  echo "[INFO] Installing $PKG ..."
  if opkg install "$PKG" >/dev/null 2>&1; then
    echo "[ OK ] $PKG installed"
  else
    echo "[WARN] Failed installing $PKG (continuing)"
  fi
}

PKGS="
wget
curl
bzip2
binutils
unrar
zip
xz
zstd
perl-module-io-zlib
libc6
libgcc1
libstdc++6
alsa-conf
alsa-state
alsa-plugins
alsa-utils
alsa-utils-aplay
libasound2
libusb-1.0-0
libxml2
libxslt
duktape
astra-sm
dvbsnoop
ffmpeg
rtmpdump
gstreamer1.0-plugins-base
gstreamer1.0-plugins-good
gstreamer1.0-plugins-bad
gstreamer1.0-plugins-ugly
exteplayer3
gstplayer
enigma2-plugin-systemplugins-serviceapp
enigma2-plugin-extensions-e2iplayer-deps
livestreamersrv
python3-core
python3-json
python3-twisted-web
python3-pillow
openvpn
transmission
transmission-client
"

for p in $PKGS; do
  install_pkg "$p"
done

echo "=========================================="
echo "[DONE] Smart Dependency check completed."
echo "=========================================="
exit 0
