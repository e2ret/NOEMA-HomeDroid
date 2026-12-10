#!/system/bin/sh
# Run this from the HomeDroid Phone shell ($), outside alpine.
# It starts one proot without --kill-on-exit and with /dev/shm, then /root/noema-bg.sh.
# libproot.so is taken from the HomeDroid process maps. A live alpine session is not required.

# Short names in the SSH home, so the next start is `sh noema-start.sh`.
_home=/data/user/0/dev.homedroid/files/home
if [ -f "$0" ]; then
  _src=$(CDPATH= cd -- "$(dirname "$0")" && pwd)/$(basename "$0")
  case "$_src" in
    "$_home/noema-start.sh"|"/data/data/dev.homedroid/files/home/noema-start.sh") ;;
    *)
      cp "$0" "$_home/noema-start.sh"
      chmod 755 "$_home/noema-start.sh"
      ;;
  esac
  _stop=$(CDPATH= cd -- "$(dirname "$0")" && pwd)/noema-stop.sh
  case "$_stop" in
    "$_home/noema-stop.sh"|"/data/data/dev.homedroid/files/home/noema-stop.sh") ;;
    *)
      if [ -f "$_stop" ]; then
        cp "$_stop" "$_home/noema-stop.sh"
        chmod 755 "$_home/noema-stop.sh"
      fi
      ;;
  esac
fi

# /proc cmdline is the full argv. `ps -o args` on a narrow terminal cuts the line,
# and the grep then matches itself or misses /root/noema-bg.sh at the end.
_has_bg=0
for c in /proc/[0-9]*/cmdline; do
  if tr '\0' ' ' <"$c" 2>/dev/null | grep -q '/root/noema-bg.sh'; then
    _has_bg=1
    break
  fi
done
if [ "$_has_bg" -eq 1 ]; then
  echo "noema-bg.sh is already running. Leave it."
  exit 0
fi

root=/data/user/0/dev.homedroid/files/alpine
if [ ! -d "$root" ]; then
  root=/data/data/dev.homedroid/files/alpine
fi

libdir=$(grep -h '/data/app/dev.homedroid-' /proc/[0-9]*/maps 2>/dev/null | sed -n 's/.*\(\/data\/app\/dev\.homedroid-[^ ]*\/lib\/arm64\)\/.*/\1/p' | head -n 1)
proot=$libdir/libproot.so

if [ ! -x "$proot" ]; then
  for c in /proc/[0-9]*/cmdline; do
    line=$(tr '\0' ' ' <"$c" 2>/dev/null)
    case "$line" in
      *libproot.so*'/files/alpine'*)
        libdir=$(printf '%s\n' "$line" | sed -n 's/.*\(\/data\/app\/dev\.homedroid-[^ ]*\/lib\/arm64\).*/\1/p')
        proot=$libdir/libproot.so
        got=$(printf '%s\n' "$line" | sed -n 's/.* -r \([^ ]*\) .*/\1/p')
        if [ -n "$got" ]; then
          root=$got
        fi
        break
        ;;
    esac
  done
fi

if [ ! -x "$proot" ] || [ ! -d "$root" ]; then
  echo "libproot.so not found. Open the HomeDroid app, then run this again from the Phone shell."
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
