export PATH=/usr/bin:/bin:/usr/sbin:/sbin:$PATH
w=0
FAIL=0
for p in /proc/[0-9]*; do
  c="$(tr '\0' ' ' 2>/dev/null < "$p/cmdline")"
  case "$c" in *"/opt/certfix/debloat-watch.sh"*)
    kill -9 "${p#/proc/}" 2>/dev/null && { echo "stopped debloat watcher pid ${p#/proc/}"; w=$((w+1)); }
    ;;
  esac
done
if [ -f /opt/certfix/debloat-watch.sh ]; then
  if rm -f /opt/certfix/debloat-watch.sh; then
    echo "removed /opt/certfix/debloat-watch.sh"
  else
    echo "DEBLOAT UNDO FAILED: could not remove /opt/certfix/debloat-watch.sh"
    FAIL=1
  fi
fi
n=0
for c in /proc/[0-9]*/comm; do
  [ "$(cat "$c" 2>/dev/null)" = "save_error_log" ] || continue
  p=${c#/proc/}; p=${p%/comm}
  kill -CONT "$p" 2>/dev/null && { echo "CONT save_error_log pid $p"; n=$((n+1)); }
done
echo "save_error_log resumed: $n process(es) (the boot hook stops it again after the next boot unless the hook was undone)"
echo "note: removed bloat apps won't be restored"
exit $FAIL
