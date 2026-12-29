export PATH=/usr/bin:/bin:/usr/sbin:/sbin:$PATH
P=/tmp/kit-payload
CERT=/opt/certfix
WATCHER_MD5=b248246d6afc92ba5cf2604aa134c72e
md5of() { md5sum "$1" 2>/dev/null | cut -d' ' -f1; }
if [ ! -f "$P/certfix/debloat-watch.sh" ]; then
  echo "EXTENDED DEBLOAT SKIPPED: payload debloat-watch.sh missing"
  exit 0
fi
if [ "$(md5of "$P/certfix/debloat-watch.sh")" != "$WATCHER_MD5" ]; then
  echo "EXTENDED DEBLOAT SKIPPED: payload debloat-watch.sh md5 mismatch ($(md5of "$P/certfix/debloat-watch.sh"))"
  exit 0
fi
mkdir -p "$CERT" /opt/backup/tv-root-kit
if [ ! -f "$CERT/boot-fix.sh" ] && [ -f "$P/certfix/boot-fix.sh" ]; then
  cp "$P/certfix/boot-fix.sh" "$CERT/boot-fix.sh"
  chown root:root "$CERT/boot-fix.sh" 2>/dev/null
  chmod 755 "$CERT/boot-fix.sh" 2>/dev/null
  chsmack -a _ "$CERT/boot-fix.sh" 2>/dev/null
fi
if [ -f "$CERT/debloat-watch.sh" ] && [ "$(md5of "$CERT/debloat-watch.sh")" != "$WATCHER_MD5" ]; then
  mkdir -p /opt/backup/tv-root-kit
  cp -a "$CERT/debloat-watch.sh" /opt/backup/tv-root-kit/debloat-watch.sh.before-kit 2>/dev/null
fi
cp "$P/certfix/debloat-watch.sh" "$CERT/.debloat-watch.tmp" || exit 1
chown root:root "$CERT/.debloat-watch.tmp" 2>/dev/null
chmod 755 "$CERT/.debloat-watch.tmp" 2>/dev/null
chsmack -a _ "$CERT/.debloat-watch.tmp" 2>/dev/null
mv -f "$CERT/.debloat-watch.tmp" "$CERT/debloat-watch.sh"
# 06-boothook.sh starts AT-HUB, whose parseinfo run can call boot-fix.sh a few seconds later.
# Let it finish first so it does not start a second watcher alongside ours.
i=0
while [ $i -lt 8 ] && /bin/systemctl is-active --quiet AT-HUB.service 2>/dev/null; do
  sleep 1
  i=$((i+1))
done
running=0
for p in /proc/[0-9]*; do
  c="$(tr '\0' ' ' 2>/dev/null < "$p/cmdline")"
  case "$c" in *"/opt/certfix/debloat-watch.sh"*) running=1;; esac
done
if [ "$running" = "1" ]; then
  echo "debloat-watch already running"
else
  if command -v setsid >/dev/null 2>&1; then
    setsid /bin/bash -c ". $CERT/debloat-watch.sh" >/dev/null 2>&1 < /dev/null &
  else
    /bin/bash -c ". $CERT/debloat-watch.sh" >/dev/null 2>&1 < /dev/null &
  fi
  WPID=$!
  echo "$WPID" > /sys/fs/cgroup/systemd/cgroup.procs 2>/dev/null
  # Let setsid() run in the child before the sdb stage/session ends, otherwise the watcher is
  # killed with the session before it can detach.
  sleep 1
  echo "debloat-watch started pid $WPID (runs ~170 s; the boot hook re-starts it every boot)"
fi
echo "debloat-watch installed: $CERT/debloat-watch.sh (md5 $WATCHER_MD5)"
