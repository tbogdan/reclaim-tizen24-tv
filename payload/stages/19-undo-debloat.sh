export PATH=/usr/bin:/bin:/usr/sbin:/sbin:$PATH
n=0
for c in /proc/[0-9]*/comm; do
  [ "$(cat "$c" 2>/dev/null)" = "save_error_log" ] || continue
  p=${c#/proc/}; p=${p%/comm}
  kill -CONT "$p" 2>/dev/null && { echo "CONT save_error_log pid $p"; n=$((n+1)); }
done
echo "save_error_log resumed: $n process(es) (the boot hook stops it again after the next boot unless the hook was undone)"
echo "note: the removed leftover test app FreeMyTVio is not restored"
exit 0
