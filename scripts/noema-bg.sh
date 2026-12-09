#!/bin/sh
# One supervisor inside the long-lived proot. Do not run this from `alpine -c`.
mkdir -p /var/log /root/dashboard/noema-voice-state /root/.nomadnetwork/storage/pages /etc/reticulum/storage/identities
PY=/root/NOEMA-RNSGate-FULL/.venv/bin/python3

for p in $(ps | awk '/python3 dashboard\/app.py/ && !/awk/ {print $1}'); do
  kill "$p" 2>/dev/null || true
done

i=0
while [ "$i" -lt 20 ]; do
  "$PY" -c 'import urllib.request; urllib.request.urlopen("http://127.0.0.1:8081/api/version", timeout=1)' >/dev/null 2>&1 || break
  i=$((i+1))
  sleep 1
done

i2pd --service --conf=/etc/i2pd/i2pd.conf --tunconf=/var/lib/i2pd/tunnels.conf --datadir=/var/lib/i2pd --log=file --logfile=/var/log/i2pd.log &
mosquitto -p 1883 >>/var/log/mosquitto.log 2>&1 &

cd /root/NOEMA-RNSGate-FULL
. .venv/bin/activate
python3 dashboard/app.py >>/var/log/dashboard.log 2>&1 &

i=0
while [ "$i" -lt 90 ]; do
  "$PY" -c 'import urllib.request; urllib.request.urlopen("http://127.0.0.1:8081/api/version", timeout=2)' >/dev/null 2>&1 && break
  i=$((i+1))
  sleep 1
done
sleep 3

if [ ! -f /root/.nomadnetwork/config ]; then
  nomadnet --daemon --rnsconfig /root/.reticulum >>/var/log/nomadnet-init.log 2>&1 &
  np=$!
  sleep 8
  kill "$np" 2>/dev/null || true
  sleep 1
fi
if [ -f /root/.nomadnetwork/config ]; then
  sed -i 's/^enable_node = [Nn]o/enable_node = yes/' /root/.nomadnetwork/config
  sed -i 's/^node_name = None/node_name = NOEMA Phone/' /root/.nomadnetwork/config
fi

nomadnet --daemon --rnsconfig /root/.reticulum >>/var/log/nomadnet.log 2>&1 &
python3 -u /root/lxmf-tools/noema_lxmf_bridge.py >>/var/log/lxmf-bridge.log 2>&1 &
noema-voice-server --config /root/dashboard/noema-voice-server.json --configdir /root/.reticulum --statedir /root/dashboard/noema-voice-state >>/var/log/noema-voice.log 2>&1 &

if ! ps | grep -q "[r]Browser.py"; then
  ( cd /root/rBrowser && python3 rBrowser.py >>/var/log/rbrowser.log 2>&1 ) &
fi
if ! ps | grep -q "[w]ardrive_bot.py"; then
  python3 -u /root/NOEMA-RNSGate-FULL/wardrive/bot/wardrive_bot.py >>/var/log/wardrive-bot.log 2>&1 &
fi
if ! ps | grep -q "[m]ap_server.py"; then
  ( cd /root/NOEMA-RNSGate-FULL/wardrive/map && python3 map_server.py >>/var/log/wardrive-map.log 2>&1 ) &
fi
if ! ps | grep -q "[r]adio_lxst.py"; then
  ( cd /root/NOEMA-RNSGate-FULL/radio-lxst && python3 radio_lxst.py --settings /root/dashboard/noema-radio/settings.json --rnsconfig /root/.reticulum >>/var/log/noema-radio.log 2>&1 ) &
fi

wait
