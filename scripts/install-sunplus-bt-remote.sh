#!/bin/sh
# Sunplus BT remote support for SF8008 (any Enigma2 image, python2 or python3)
# Install:   sh install-sunplus-bt-remote.sh
# Uninstall: sh install-sunplus-bt-remote.sh uninstall

DAEMON=/usr/bin/sunplus-bt-remote.py
INITD=/etc/init.d/sunplus-bt-remote
UNIT=/etc/systemd/system/sunplus-bt-remote.service

[ "$(id -u)" = "0" ] || { echo "ERROR: run as root"; exit 1; }

is_systemd() { [ "$(cat /proc/1/comm 2>/dev/null)" = "systemd" ]; }

if [ "$1" = "uninstall" ]; then
  [ -x $INITD ] && $INITD stop
  if is_systemd; then
    systemctl stop sunplus-bt-remote 2>/dev/null
    systemctl disable sunplus-bt-remote 2>/dev/null
    rm -f $UNIT
  fi
  command -v update-rc.d >/dev/null 2>&1 && update-rc.d -f sunplus-bt-remote remove >/dev/null 2>&1
  rm -f /etc/rcS.d/S04sunplus-bt-remote $INITD $DAEMON
  echo "Uninstalled. Reboot to finish."
  exit 0
fi

find_py() {
  for p in python3 python python2 python2.7; do
    c=$(command -v $p 2>/dev/null) || continue
    if "$c" -c "import os,sys,struct,fcntl,time,glob" >/dev/null 2>&1; then
      echo "$c"
      return 0
    fi
  done
  return 1
}

PY=$(find_py)
if [ -z "$PY" ]; then
  echo "python not found, trying opkg..."
  opkg update >/dev/null 2>&1
  opkg install python3-core python3-fcntl python3-misc >/dev/null 2>&1 || \
    opkg install python-core python-fcntl python-misc >/dev/null 2>&1
  PY=$(find_py)
fi
[ -n "$PY" ] || { echo "ERROR: no usable python found"; exit 1; }
echo "python: $PY"

modprobe uinput 2>/dev/null
if [ ! -e /dev/uinput ] && [ ! -e /dev/input/uinput ] && [ ! -e /dev/misc/uinput ]; then
  mknod /dev/uinput c 10 223 2>/dev/null
fi
if [ ! -e /dev/uinput ] && [ ! -e /dev/input/uinput ] && [ ! -e /dev/misc/uinput ]; then
  echo "ERROR: uinput is not available in this kernel"
  exit 1
fi

[ -x $INITD ] && $INITD stop >/dev/null 2>&1

cat > $DAEMON <<'PYEOF'
#!/usr/bin/env python
# -*- coding: utf-8 -*-
import os, sys, struct, fcntl, time, glob

NAME = "dreambox advanced remote control"
FMT = 'llHHi'
SZ = struct.calcsize(FMT)
DEBUG = '-d' in sys.argv

SCAN = {
 0xff1ce3:116, 0xff08f7:113,
 0xff54ab:2, 0xff16e9:3, 0xff15ea:4, 0xff50af:5, 0xff12ed:6,
 0xff11ee:7, 0xff4cb3:8, 0xff0ef1:9, 0xff0df2:10, 0xff0cf3:11,
 0xff5aa5:377,
 0xff0ff0:115, 0xff45ba:114,
 0xff41be:364,
 0xff10ef:158,
 0xff56a9:398, 0xff57a8:399, 0xff1fe0:400, 0xff5ba4:401,
 0xff18e7:139, 0xff17e8:174,
 0xff1ae5:103, 0xff47b8:105, 0xff06f9:352, 0xff07f8:106, 0xff48b7:108,
 0xff42bd:381,
 0xff0af5:358,
 0xff53ac:393,
 0xff43bc:627,
 0xff09f6:168, 0xff05fa:208, 0xff01fe:207,
 0xff4bb4:412, 0xff4fb0:407, 0xff19e6:128,
 0xff5fa0:119,
 0xff58a7:167,
}
EXTRA = [107, 138, 142, 164, 227, 357, 373, 385, 387, 391, 402, 403,
         59, 60, 61, 62, 68, 365, 370, 388, 392]

def log(*a):
    if DEBUG:
        sys.stdout.write(" ".join([str(x) for x in a]) + "\n")
        sys.stdout.flush()

def readf(p):
    try:
        f = open(p)
        s = f.read().strip()
        f.close()
        return s
    except Exception:
        return ""

def find_dev():
    for d in sorted(glob.glob('/sys/class/input/event*')):
        base = d + '/device/'
        if readf(base + 'name') == NAME or readf(base + 'phys').startswith('hisiir'):
            return '/dev/input/' + os.path.basename(d)
    return None

def make_uinput():
    u = None
    for _ in range(120):
        for path in ('/dev/uinput', '/dev/input/uinput', '/dev/misc/uinput'):
            if os.path.exists(path):
                try:
                    u = os.open(path, os.O_WRONLY)
                    break
                except (OSError, IOError):
                    pass
        if u is not None:
            break
        try:
            os.mknod('/dev/uinput', 0o600 | 0o020000, os.makedev(10, 223))
        except Exception:
            pass
        time.sleep(1)
    if u is None:
        raise SystemExit("no uinput")
    fcntl.ioctl(u, 0x40045564, 1)
    for k in sorted(set(SCAN.values()) | set(EXTRA)):
        fcntl.ioctl(u, 0x40045565, k)
    dev = struct.pack('80sHHHHi', b'sunplus bt remote', 0x19, 1, 3, 1, 0)
    dev += b'\0' * (4 * 64 * 4)
    os.write(u, dev)
    fcntl.ioctl(u, 0x5501)
    return u

def send(u, t, c, v):
    os.write(u, struct.pack(FMT, 0, 0, t, c, v))

def key(u, code, val):
    send(u, 1, code, val)
    send(u, 0, 0, 0)

def handle(u, batch):
    scan = None
    for t, c, v in batch:
        if t == 4 and c == 4:
            scan = v
    code = None
    if scan is not None:
        code = SCAN.get(scan)
    if code:
        log("scan %06x -> %s" % (scan, code))
        key(u, code, 1)
        time.sleep(0.03)
        key(u, code, 0)
        for t, c, v in batch:
            if t == 1:
                log("ignored driver key", c, v)
        return
    if scan is not None:
        log("unknown scan %06x" % scan)
    for t, c, v in batch:
        if t == 1:
            log("passthrough key", c, v)
            key(u, c, v)

def main():
    u = make_uinput()
    while True:
        path = None
        for _ in range(120):
            path = find_dev()
            if path:
                break
            time.sleep(1)
        if not path:
            continue
        fd = os.open(path, os.O_RDONLY)
        try:
            fcntl.ioctl(fd, 0x40044590, 1)
        except (OSError, IOError) as e:
            log("grab failed", e)
        log("reading", path)
        batch = []
        try:
            while True:
                data = os.read(fd, SZ * 32)
                for i in range(0, len(data) - SZ + 1, SZ):
                    t, c, v = struct.unpack(FMT, data[i:i + SZ])[2:5]
                    if t == 0:
                        if batch:
                            handle(u, batch)
                        batch = []
                    else:
                        batch.append((t, c, v))
        except (OSError, IOError) as e:
            log("read error", e)
            try:
                os.close(fd)
            except Exception:
                pass
            time.sleep(1)

main()
PYEOF
chmod +x $DAEMON

cat > $INITD <<'INITEOF'
#!/bin/sh
PY=@PY@
DAEMON=/usr/bin/sunplus-bt-remote.py
PID=/var/run/sunplus-bt-remote.pid

do_stop() {
  if command -v start-stop-daemon >/dev/null 2>&1; then
    start-stop-daemon -K -p $PID >/dev/null 2>&1
  elif [ -f $PID ]; then
    kill $(cat $PID) 2>/dev/null
  fi
  rm -f $PID
}

do_start() {
  modprobe uinput 2>/dev/null
  if [ ! -e /dev/uinput ] && [ ! -e /dev/input/uinput ] && [ ! -e /dev/misc/uinput ]; then
    mknod /dev/uinput c 10 223 2>/dev/null
  fi
  if command -v start-stop-daemon >/dev/null 2>&1; then
    start-stop-daemon -S -b -m -p $PID -x $PY -- $DAEMON
  else
    $PY $DAEMON >/dev/null 2>&1 &
    echo $! > $PID
  fi
}

case "$1" in
  start) do_stop; do_start ;;
  stop) do_stop ;;
  restart) do_stop; sleep 1; do_start ;;
esac
exit 0
INITEOF
sed -i "s|@PY@|$PY|" $INITD
chmod +x $INITD

if is_systemd; then
  cat > $UNIT <<UNITEOF
[Unit]
Description=Sunplus BT remote
Before=enigma2.service
After=local-fs.target

[Service]
ExecStart=$PY $DAEMON
Restart=always

[Install]
WantedBy=multi-user.target
UNITEOF
  systemctl daemon-reload
  systemctl enable sunplus-bt-remote
  echo "boot: systemd unit installed"
else
  if command -v update-rc.d >/dev/null 2>&1; then
    update-rc.d -f sunplus-bt-remote remove >/dev/null 2>&1
    update-rc.d sunplus-bt-remote start 04 S . >/dev/null 2>&1
  fi
  if [ ! -e /etc/rcS.d/S04sunplus-bt-remote ] && [ -d /etc/rcS.d ]; then
    ln -sf ../init.d/sunplus-bt-remote /etc/rcS.d/S04sunplus-bt-remote
  fi
  if [ -e /etc/rcS.d/S04sunplus-bt-remote ]; then
    echo "boot: init script installed"
  else
    echo "WARNING: could not register boot script, add this line to /etc/rc.local before 'exit 0':"
    echo "  $INITD start"
  fi
fi

echo ""
echo "Done. Now run:  reboot"
