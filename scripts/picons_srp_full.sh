#!/bin/sh
# Picons SRP full (220x132 / 190x102, light on transparent) - safer installer written for Al-Adel Panel.
# - picks external storage when available, otherwise the internal flash
# - checks free space first, downloads over verified https
# - keeps your old picon folder as a backup instead of deleting it
URL="${PICON_URL:-https://github.com/picons/picons/releases/download/2026-10-25--00-12-17/srp-full.220x132-190x102.light.on.transparent_2026-10-25--00-12-17.hardlink.tar.xz}"
NEED_MB="${PICON_NEED_MB:-700}"
LINK="${PICON_LINK:-/usr/share/enigma2/picon}"
BASE="${PICON_BASE:-}"
if [ -z "$BASE" ]; then
  for d in /media/hdd /media/usb /media/mmc; do
    [ -d "$d" ] && [ -w "$d" ] && BASE="$d" && break
  done
  [ -z "$BASE" ] && BASE=/usr/share/enigma2
fi
echo "Storage: $BASE"
FREE_MB=$(df -Pk "$BASE" 2>/dev/null | awk 'NR==2{print int($4/1024)}')
[ -n "$FREE_MB" ] && [ "$FREE_MB" -lt "$NEED_MB" ] && { echo "Not enough free space: ${FREE_MB} MB free, ${NEED_MB} MB needed. Connect a USB/HDD and try again."; exit 1; }
mkdir -p "$BASE/picon" || exit 1
TMP="$BASE/picons_download.tar.xz"
rm -f "$TMP"
echo "Downloading picons (large file, please wait)..."
if ! wget -q -O "$TMP" "$URL"; then
  curl -fsSL -o "$TMP" "$URL" || { echo "FAILED: download error"; rm -f "$TMP"; exit 1; }
fi
[ -s "$TMP" ] || { echo "FAILED: empty download"; rm -f "$TMP"; exit 1; }
echo "Extracting..."
tar -xJf "$TMP" -C "$BASE/picon" --strip-components=1 || { echo "FAILED: extract error"; rm -f "$TMP"; exit 1; }
rm -f "$TMP"
if [ "$BASE/picon" != "$LINK" ]; then
  if [ -e "$LINK" ] && [ ! -L "$LINK" ]; then
    BK="$LINK.backup.$(date +%Y%m%d%H%M%S)"
    mv "$LINK" "$BK" && echo "Old picons kept in: $BK"
  fi
  ln -sfn "$BASE/picon" "$LINK"
fi
sync
echo "Picons installed in $BASE/picon. Restart the GUI to see them."
exit 0
