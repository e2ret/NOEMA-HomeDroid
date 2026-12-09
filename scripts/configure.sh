#!/bin/sh
# Run inside Alpine: alpine, then sh /root/noema-homedroid/configure.sh
# Files only. The panel is started later by start-noema.sh from the SSH prompt.
set -e
HERE=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
SRC=/root/NOEMA-RNSGate-FULL

if [ ! -f "$SRC/dashboard/app.py" ]; then
  echo "clone missing. From this Alpine prompt:"
  echo "  apk add --no-cache git"
  echo "  git clone https://github.com/e2ret/NOEMA-RNSGate-FULL.git $SRC"
  exit 1
fi

apk add --no-cache bash git python3 py3-pip py3-virtualenv i2pd mosquitto ffmpeg

if [ ! -x "$SRC/.venv/bin/python3" ]; then
  python3 -m venv "$SRC/.venv"
fi
# shellcheck disable=SC1091
. "$SRC/.venv/bin/activate"
pip install -U pip
if ! pip install cbor2; then
  pip install 'cbor2<5.5'
fi
pip install \
  rns lxmf lxmfy flask paho-mqtt nomadnet pytz requests geopy pexpect maxminddb waitress
pip install bleak || echo "bleak skipped"
pip install --force-reinstall --no-deps "$SRC/noema-voice"
pip install 'lxst>=0.6.1' numpy psutil

mkdir -p /etc/reticulum/storage/identities /etc/noema /root/lxmf-tools \
  /root/dashboard/noema-voice-state /root/dashboard/noema-radio \
  /root/.reticulum/storage /root/.nomadnetwork/storage/pages /var/lib/i2pd /var/log

if [ ! -f /root/rBrowser/rBrowser.py ]; then
  rm -rf /root/rBrowser
  cp -a "$SRC/rBrowser" /root/rBrowser
fi
cp -f "$SRC/lxmf-tools/noema_lxmf_bridge.py" /root/lxmf-tools/noema_lxmf_bridge.py

if [ ! -f /etc/reticulum/wardrive_bot.json ]; then
  cp "$SRC/wardrive/config/wardrive_bot.json" /etc/reticulum/wardrive_bot.json
fi
if [ ! -f /etc/reticulum/wardrive_map.json ]; then
  cp "$SRC/wardrive/config/wardrive_map.json" /etc/reticulum/wardrive_map.json
fi
if [ ! -f /root/dashboard/noema-radio/settings.json ]; then
  cp "$SRC/config/noema-radio-settings.json" /root/dashboard/noema-radio/settings.json
fi
if [ ! -f /root/dashboard/noema-voice-server.json ]; then
  if [ -f "$SRC/config/noema-voice-server.json" ]; then
    cp "$SRC/config/noema-voice-server.json" /root/dashboard/noema-voice-server.json
  else
    cp "$SRC/noema-voice/server.noema.json" /root/dashboard/noema-voice-server.json
  fi
fi

if [ ! -f /etc/noema/bridge.cfg ]; then
  cat > /etc/noema/bridge.cfg << 'EOF'
[lxmf]
display_name = LXMF Bridge

[mqtt]
host = 127.0.0.1
port = 1883
client_id = noema_lxmf_bridge
username =
password =

[topics]
send     = message/lxmf/send
receive  = message/lxmf/receive
state    = message/lxmf/rm_state
power    = message/lxmf/power
rm_power = message/lxmf/rm_power
EOF
fi

if [ ! -f /root/.nomadnetwork/storage/pages/index.mu ]; then
  cat > /root/.nomadnetwork/storage/pages/index.mu << 'EOF'
> NOEMA Phone

`c`fNOEMA Phone`f

TCP port 4242
EOF
fi

python3 - << 'PY'
from pathlib import Path
p = Path("/root/.reticulum/config")
template = """[reticulum]
  enable_transport = No
  share_instance = Yes
  shared_instance_port = 37428
  instance_control_port = 37429
  panic_on_interface_error = No

[interfaces]

  [[Default Interface]]
    type = AutoInterface
    enabled = yes

  [[TCP]]
    type = TCPServerInterface
    enabled = true
    port = 4242
    listen_ip = 0.0.0.0

[stamps]
destination_value = 25
destination_cost = 23.5
pr_value = 15.8
pr_cost = 15.8
"""
stamps = """[stamps]
destination_value = 25
destination_cost = 23.5
pr_value = 15.8
pr_cost = 15.8
"""
if not p.exists():
    p.write_text(template)
    print("wrote", p)
else:
    text = p.read_text()
    kept = []
    skip = False
    for line in text.splitlines(keepends=True):
        if line.startswith("[") and not line.startswith("[["):
            skip = line.startswith("[stamps]")
        if not skip:
            kept.append(line)
    body = "".join(kept).rstrip() + "\n\n" + stamps
    if body != text:
        p.write_text(body)
        print("stamps rewritten", p)
    else:
        print("stamps unchanged", p)
    if "[[TCP]]" not in text and "TCPServerInterface" not in text:
        print("TCP 4242 is not in the existing config. Add a [[TCP]] block under [interfaces] before starting.")
PY

tun=/var/lib/i2pd/tunnels.conf
touch "$tun"
if ! grep -q '^\[reticulum\]' "$tun"; then
  cat >> "$tun" << 'EOF'

[reticulum]
type = server
host = 127.0.0.1
port = 4242
keys = reticulum.dat
EOF
  echo "i2p tunnel appended"
fi

python3 "$HERE/patch-dashboard.py" "$SRC/dashboard/app.py"
"$SRC/.venv/bin/python3" -m py_compile "$SRC/dashboard/app.py"
cp -f "$HERE/noema-bg.sh" /root/noema-bg.sh
chmod 755 /root/noema-bg.sh

echo
echo "files are in place. Exit alpine."
echo "From the SSH prompt, outside alpine, run start-noema.sh"
