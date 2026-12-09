#!/system/bin/sh
# Stop NOEMA. Does not touch HomeDroid's filex proot or the SSH server.
ps -o pid,args | while read pid rest; do
  case "$rest" in
    *"/root/noema-bg.sh"*|*"/root/noema-extra.sh"*|*"/root/noema-dash.sh"*)
      kill "$pid" 2>/dev/null && echo "stopped $pid"
      ;;
  esac
done
sleep 1
ps -o pid,args | while read pid rest; do
  case "$rest" in
    *dashboard/app.py*|*noema_lxmf_bridge.py*|*nomadnet*|*noema-voice-server*|*rBrowser.py*|*wardrive_bot.py*|*map_server.py*|*radio_lxst.py*|*"i2pd --service"*|*"mosquitto -p 1883"*)
      kill "$pid" 2>/dev/null && echo "stopped $pid"
      ;;
  esac
done
