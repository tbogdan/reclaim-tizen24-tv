#!/bin/sh
# /opt/certfix/boot-fix.sh - root-kit boot hook (sourced at boot from /opt/etc/parseinfo.sh)
LOG=/opt/certfix/boot-fix.log
exec 2>>$LOG
echo "--- boot-fix $(date) ---" >> $LOG
# 1) re-attach trust store / CA bind mounts (volatile: /usr is read-only rootfs)
/bin/mount --bind /opt/certfix/tizen /usr/share/cert-svc/certs/code-signing/tizen
/bin/mount --bind /opt/certfix/fingerprint_list.xml /usr/share/wrt-engine/fingerprint_list.xml
/bin/mount --bind /opt/certfix/ca/ca.pem /usr/share/cert/ca.pem
# 1b) firstscreen sticky patches (suppress 'cannot connect to Samsung' popups)
/bin/mount --bind /opt/certfix/firstscreen/DAO.js /usr/apps/org.volt.firstscreen/bin/src_original/models/DAO.js
/bin/mount --bind /opt/certfix/firstscreen/distribution.min.js /usr/apps/org.volt.firstscreen/bin/src_original/distribution.min.js
# 2) drop stale SQLite journals (wrong SMACK labels can block apps)
/bin/rm -f /opt/dbspace/.pkgmgr_parser.db-journal /opt/dbspace/.webappservice.db-journal
# 3) freeze save_error_log (CPU hog): wait (max 8s) for it to appear, then SIGSTOP it
i=0
while [ $i -lt 8 ]; do
  found=0
  for c in /proc/[0-9]*/comm; do
    [ "$(/bin/cat "$c" 2>/dev/null)" = "save_error_log" ] || continue
    p=${c#/proc/}; p=${p%/comm}
    kill -STOP "$p" 2>/dev/null && echo "STOP save_error_log pid $p (try $i)" >> $LOG
    found=1
  done
  [ $found -eq 1 ] && break
  i=$((i+1))
  /bin/sleep 1
done
# 4) journal cleanup again (in case something recreated one during the wait)
/bin/rm -f /opt/dbspace/.pkgmgr_parser.db-journal /opt/dbspace/.webappservice.db-journal
exit 0
