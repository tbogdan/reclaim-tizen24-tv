export PATH=/usr/bin:/bin:/usr/sbin:/sbin:$PATH
FAIL=0
if [ -d /opt/usr/apps/FreeMyTVio ]; then
  if [ -x /usr/bin/wrt-installer ]; then
    rm -f /opt/dbspace/.pkgmgr_parser.db-journal
    out="$(/usr/bin/wrt-installer -un FreeMyTVio 2>&1)"; rc=$?
    echo "$out" | tail -1
    rm -f /opt/dbspace/.pkgmgr_parser.db-journal
    if [ "$rc" = 0 ]; then
      echo "removed leftover FreeMyTVio"
    else
      echo "FreeMyTVio removal FAILED (rc=$rc)"
      FAIL=1
    fi
  else
    echo "FreeMyTVio present but /usr/bin/wrt-installer missing - left untouched"
  fi
else
  echo "no FreeMyTVio leftover"
fi
# Suspend save_error_log now (it burns two CPU cores); boot-fix.sh re-stops it each
# boot, and 19-undo-debloat.sh sends SIGCONT to resume it.
for c in /proc/[0-9]*/comm; do
  [ "$(cat "$c" 2>/dev/null)" = "save_error_log" ] || continue
  p=${c#/proc/}; p=${p%/comm}
  kill -STOP "$p" 2>/dev/null && echo "STOP save_error_log pid $p"
done
exit $FAIL
