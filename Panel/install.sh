#!/bin/sh
# Al-Adel Panel installer - detects the receiver CPU, downloads the right package, verifies SHA-256, installs.
# Usage: wget -qO- https://raw.githubusercontent.com/USER/REPO/main/panel/install.sh | sh -s -- USER REPO
# Usage: ... | sh -s -- USER REPO [gui|reboot|none] [BRANCH]
#   gui    (default) restart the Enigma2 GUI automatically after installing
#   reboot            reboot the whole receiver automatically
#   none              do not restart
GH_USER="${1:-YOUR_USER}"; GH_REPO="${2:-enigma2-addons}"; BRANCH="main"; RESTART="gui"
for a in "$3" "$4"; do
  case "$a" in
    gui|reboot|none) RESTART="$a" ;;
    "") ;;
    *) BRANCH="$a" ;;
  esac
done
RAW="https://raw.githubusercontent.com/$GH_USER/$GH_REPO/$BRANCH"
BASE="$RAW/panel"
T=/tmp/aladel_install; rm -rf "$T"; mkdir -p "$T"

[ "$GH_USER" = "YOUR_USER" ] && { echo "ERROR: pass your GitHub user and repo name."; exit 1; }
PY="$(command -v python3 || command -v python)"
[ -z "$PY" ] && { echo "ERROR: Python not found on this image."; exit 1; }

fetch() { wget -q -O "$2" "$1" 2>/dev/null || wget -q --no-check-certificate -O "$2" "$1" 2>/dev/null || curl -fsSL -o "$2" "$1" 2>/dev/null; }

# ---- CPU detection: opkg architectures first (most accurate), then uname ----
ARCHS="$(opkg print-architecture 2>/dev/null | awk '/^arch/{print $2}' | tr '\n' ' ')"
UN="$(uname -m)"
case "$ARCHS" in
  *aarch64*|*arm64*|*cortexa53*|*cortexa72*) ARCH=aarch64 ;;
  *armv7*|*armv6*|*cortex*|*arm*)            ARCH=armv7 ;;
  *mips*)                                    ARCH=mips ;;
  *sh4*)                                     ARCH=sh4 ;;
  *) case "$UN" in
       aarch64|arm64) ARCH=aarch64 ;;
       arm*)          ARCH=armv7 ;;
       mips*)         ARCH=mips ;;
       sh4)           ARCH=sh4 ;;
       *)             ARCH=unknown ;;
     esac ;;
esac
echo "Detected CPU: $ARCH  (uname: $UN | opkg: $ARCHS)"

fetch "$BASE/panel.json" "$T/panel.json" || { echo "ERROR: cannot download panel.json"; exit 1; }
SEL="$($PY - "$T/panel.json" "$ARCH" << 'PY'
import json, sys
d = json.load(open(sys.argv[1])); f = d.get("files", {})
e = f.get(sys.argv[2]) or f.get("all")
print((e["file"] + " " + e["sha256"] + " " + d.get("version", "")) if e else "")
PY
)"
[ -z "$SEL" ] && { echo "ERROR: no package for CPU '$ARCH'."; exit 1; }
FILE="$(echo $SEL | cut -d' ' -f1)"; SHA="$(echo $SEL | cut -d' ' -f2)"; VER="$(echo $SEL | cut -d' ' -f3)"
echo "Package: $FILE (v$VER)"

fetch "$BASE/$FILE" "$T/$FILE" || { echo "ERROR: download failed"; exit 1; }
echo "$SHA  $T/$FILE" | sha256sum -c - >/dev/null 2>&1 || { echo "SECURITY: hash mismatch - aborted"; rm -rf "$T"; exit 1; }
echo "Hash verified."

opkg install --force-reinstall --force-downgrade "$T/$FILE" || { echo "ERROR: opkg install failed"; exit 1; }
[ -f /etc/aladel_panel.conf ] || echo "{\"index_url\": \"$RAW/addons.json\"}" > /etc/aladel_panel.conf
rm -rf "$T"
echo "Al-Adel Panel installed."
sync
case "$RESTART" in
  gui)    echo "Restarting the GUI in 3 seconds..."; sleep 3; killall -9 enigma2 ;;
  reboot) echo "Rebooting the receiver in 3 seconds..."; sleep 3; reboot ;;
  *)      echo "No restart requested. Restart the GUI yourself: init 4 && init 3" ;;
esac
