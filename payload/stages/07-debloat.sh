export PATH=/usr/bin:/bin:/usr/sbin:/sbin:$PATH
for c in /proc/[0-9]*/comm; do
  [ "$(cat "$c" 2>/dev/null)" = "save_error_log" ] || continue
  p=${c#/proc/}; p=${p%/comm}
  kill -STOP "$p" 2>/dev/null && echo "STOP save_error_log pid $p"
done
