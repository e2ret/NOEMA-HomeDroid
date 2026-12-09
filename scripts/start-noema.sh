#!/system/bin/sh
# Run this from the HomeDroid SSH prompt, outside alpine.
# It starts one proot without --kill-on-exit and with /dev/shm, then /root/noema-bg.sh.

# Short names in the SSH home, so the next start is `sh noema-start.sh`.
_home=/data/user/0/dev.homedroid/files/home
if [ -f "$0" ]; then
  cp "$0" "$_home/noema-start.sh"
  chmod 755 "$_home/noema-start.sh"
  _stop=$(CDPATH= cd -- "$(dirname "$0")" && pwd)/noema-stop.sh
  if [ -f "$_stop" ]; then
    cp "$_stop" "$_home/noema-stop.sh"
    chmod 755 "$_home/noema-stop.sh"
  fi
fi

if ps -o args | grep -q '[s]h /root/noema-bg.sh'; then
  echo "noema-bg.sh is already running. Leave it."
  exit 0
fi

line=$(ps -o args | grep 'libproot.so' | grep -- '--kill-on-exit' | grep '/files/alpine' | head -n 1)
if [ -z "$line" ]; then
  echo "HomeDroid proot is not in ps. From this SSH prompt run: alpine"
  echo "Wait until the Alpine prompt appears, leave that session open, and run this script from a second SSH."
  exit 1
fi

proot=$(printf '%s\n' "$line" | awk '{print $1}')
root=$(printf '%s\n' "$line" | sed -n 's/.* -r \([^ ]*\) .*/\1/p')
case "$proot" in
  /*) libdir=$(dirname "$proot") ;;
  *)
    libdir=$(printf '%s\n' "$line" | sed -n 's/.* -b \(\/data\/app\/[^ ]*\/lib\/arm64\) .*/\1/p')
    proot="$libdir/libproot.so"
    ;;
esac

if [ ! -x "$proot" ] || [ -z "$root" ] || [ ! -d "$root" ]; then
  echo "could not parse proot from:"
  echo "$line"
  exit 1
fi
if [ ! -f "$libdir/libproot-loader.so" ]; then
  echo "missing $libdir/libproot-loader.so"
  exit 1
fi
for f in loadavg stat uptime version vmstat meminfo; do
  if [ ! -f "$root/.homedroid/proc/$f" ]; then
    echo "missing $root/.homedroid/proc/$f"
    exit 1
  fi
done
if [ ! -f "$root/root/noema-bg.sh" ]; then
  echo "missing $root/root/noema-bg.sh. Run configure.sh inside alpine first."
  exit 1
fi

mkdir -p "$root/root/shm"
chmod 1777 "$root/root/shm"

export PROOT_LOADER="$libdir/libproot-loader.so"
export PROOT_LOADER_32="$libdir/libproot-loader32.so"
export PROOT_TMP_DIR=/data/user/0/dev.homedroid/cache

log="$root/root/noema-bg.outer.log"
# Do not bind .homedroid/proc/meminfo. That file is a frozen snapshot.
setsid "$proot" -0 --link2symlink \
  -r "$root" -w /root \
  -b /dev \
  -b "$root/root/shm:/dev/shm" \
  -b /proc -b /sys \
  -b "$root/.homedroid/proc/loadavg:/proc/loadavg" \
  -b "$root/.homedroid/proc/stat:/proc/stat" \
  -b "$root/.homedroid/proc/uptime:/proc/uptime" \
  -b "$root/.homedroid/proc/version:/proc/version" \
  -b "$root/.homedroid/proc/vmstat:/proc/vmstat" \
  -b /data/user/0/dev.homedroid/files/home:/mnt/homedroid \
  -b /system -b /apex -b /vendor -b /product \
  -b "$libdir" \
  /usr/bin/env -i \
    HOME=/root USER=root LANG=C.UTF-8 TERM=xterm-256color TMPDIR=/tmp \
    PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin \
  /bin/sh /root/noema-bg.sh >"$log" 2>&1 </dev/null &

echo "started $!"
echo "proot $proot"
echo "log $log"
