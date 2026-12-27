export PATH=/usr/bin:/bin:/usr/sbin:/sbin:$PATH
if [ -d /opt/usr/apps/FreeMyTVio ]; then
  rm -f /opt/dbspace/.pkgmgr_parser.db-journal
  /usr/bin/wrt-installer -un FreeMyTVio 2>&1 | tail -1
  rm -f /opt/dbspace/.pkgmgr_parser.db-journal
  echo "removed leftover FreeMyTVio"
else
  echo "no FreeMyTVio leftover"
fi
for c in /proc/[0-9]*/comm; do
  [ "$(cat "$c" 2>/dev/null)" = "save_error_log" ] || continue
  p=${c#/proc/}; p=${p%/comm}
  kill -STOP "$p" 2>/dev/null && echo "STOP save_error_log pid $p"
done
