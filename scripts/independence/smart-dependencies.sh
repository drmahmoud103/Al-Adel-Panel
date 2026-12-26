#!/bin/sh
echo "=========================================="
echo "   Al-Adel Smart Dependency Installer"
echo "=========================================="

PY_BIN=""
PY_PREFIX=""
if command -v python3 >/dev/null 2>&1; then
  PY_BIN="python3"
  PY_PREFIX="python3-"
elif command -v python >/dev/null 2>&1; then
  PY_BIN="python"
  PY_PREFIX="python-"
fi

PY_VER="none"
if [ -n "$PY_BIN" ]; then
  PY_VER=$("$PY_BIN" --version 2>&1 | tr -d '\r')
fi
echo "[INFO] Python Interpreter: ${PY_BIN:-missing} ($PY_VER)"

AVAIL_KB=$(df -k / 2>/dev/null | awk 'NR==2 {print $4}')
if [ -n "$AVAIL_KB" ] && [ "$AVAIL_KB" -lt 15360 ]; then
  echo "[WARN] Low root free space (${AVAIL_KB} KB)."
fi

echo "[INFO] Updating opkg feeds..."
opkg update >/dev/null 2>&1 || opkg update

INSTALLED_LIST=$(opkg list-installed 2>/dev/null | awk '{print $1}')
INSTALLED_CNT=0
NOW_CNT=0
FAILED_CNT=0

is_installed() {
  echo "$INSTALLED_LIST" | grep -qx "$1"
}

can_install() {
  opkg info "$1" 2>/dev/null | grep -q "^Package:"
}

install_pkg() {
  PKG="$1"
  if is_installed "$PKG"; then
    echo "[ OK ] $PKG already installed"
    INSTALLED_CNT=$((INSTALLED_CNT + 1))
    return 0
  fi
  if ! can_install "$PKG"; then
    echo "[SKIP] $PKG not in feeds"
    return 0
  fi
  echo "[INFO] Installing $PKG ..."
  if opkg install "$PKG" >/dev/null 2>&1; then
    echo "[ OK ] $PKG installed"
    NOW_CNT=$((NOW_CNT + 1))
    INSTALLED_LIST=$(printf "%s\n%s\n" "$INSTALLED_LIST" "$PKG")
  else
    echo "[WARN] Failed installing $PKG"
    FAILED_CNT=$((FAILED_CNT + 1))
  fi
}

SYS_PKGS="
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
openvpn
transmission
transmission-client
libavcodec62
libavcodec63
libavformat62
libavformat63
"

for p in $SYS_PKGS; do
  install_pkg "$p"
done

if [ -n "$PY_PREFIX" ]; then
  PY_SUFFIXES="
core
json
twisted-web
pillow
backports-lzma
beautifulsoup4
certifi
chardet
cfscrape
codecs
compression
cryptography
dateutil
difflib
fuzzywuzzy
future
futures3
html
image
js2py
levenshtein
lxml
mmap
misc
mechanize
multiprocessing
netclient
netserver
pkgutil
pycurl
pycryptodome
pydoc
pyexecjs
pyopenssl
rarfile
pysocks
requests
requests-cache
shell
sqlite3
six
treq
transmission-rpc
unixadmin
urllib3
xmlrpc
zoneinfo
"
  for s in $PY_SUFFIXES; do
    install_pkg "${PY_PREFIX}${s}"
  done
  install_pkg "libpython3.14-1.0"
else
  echo "[WARN] No Python interpreter found; skipping Python packages."
fi

echo "=========================================="
echo "Already Installed : $INSTALLED_CNT"
echo "Installed Now     : $NOW_CNT"
echo "Failed            : $FAILED_CNT"
echo "=========================================="
echo "[DONE] Smart Dependency Installer finished."
exit 0
