#!/bin/sh
# /opt/certfix/boot-fix.sh - root-kit boot hook (sourced at boot from /opt/etc/parseinfo.sh)
LOG=/opt/certfix/boot-fix.log
PATH=/usr/bin:/bin:/usr/sbin:/sbin:$PATH
export PATH
exec 2>>$LOG
echo "--- boot-fix $(date) ---" >> $LOG

FS_DAO=/usr/apps/org.volt.firstscreen/bin/src_original/models/DAO.js
FS_DIST=/usr/apps/org.volt.firstscreen/bin/src_original/distribution.min.js
FS_DAO_NEW_MD5=30098aaeabb99de824fe395a03c46e73

is_mounted() { awk -v t="$1" '$2==t{f=1} END{exit !f}' /proc/mounts; }
bind_once() { is_mounted "$2" || /bin/mount --bind "$1" "$2"; }
md5of() { md5sum "$1" 2>/dev/null | cut -d' ' -f1; }
kill_firstscreen() {
  p=""; cmd=""; pid=""
  for p in /proc/[0-9]*; do
    cmd="$(tr '\0' ' ' 2>/dev/null < "$p/cmdline")"
    case "$cmd" in *"/org.volt.firstscreen/bin/org.volt.firstscreen"*) pid="${p#/proc/}";; esac
  done
  [ -n "$pid" ] || return 0
  kill "$pid" 2>/dev/null
  i=0; while [ -d "/proc/$pid" ] && [ $i -lt 3 ]; do i=$((i+1)); /bin/sleep 1; done
  kill -9 "$pid" 2>/dev/null
  echo "stopped old firstscreen pid $pid (relaunches with patched files on next Home)" >> $LOG
}

# Keep our bind mounts private: the TV mounts /opt in a shared propagation peer group, and a bind
# mount created on top of a shared mount proliferates (there were >10k stacked mounts after a few
# boots). make-rprivate /opt stops propagation; bind_once stops stacking.
/bin/mount --make-rprivate /opt 2>/dev/null

# 1) re-attach trust store / CA bind mounts (volatile: /usr is read-only rootfs)
bind_once /opt/certfix/tizen /usr/share/cert-svc/certs/code-signing/tizen
bind_once /opt/certfix/fingerprint_list.xml /usr/share/wrt-engine/fingerprint_list.xml
bind_once /opt/certfix/ca/ca.pem /usr/share/cert/ca.pem
# 1b) firstscreen sticky patches (suppress 'cannot connect to Samsung' popups).
#     If 05-firstscreen persisted the patched files on the root filesystem, firstscreen loads them
#     from the start of boot and nothing has to be done here. Only if the rootfs still holds the
#     original file do we bind-mount the patched one and stop the firstscreen process that started
#     ~2 s into boot (before this hook ran), so the launcher starts it again with the patched files.
if [ "$(md5of "$FS_DAO")" != "$FS_DAO_NEW_MD5" ]; then
  bind_once /opt/certfix/firstscreen/DAO.js "$FS_DAO"
  bind_once /opt/certfix/firstscreen/distribution.min.js "$FS_DIST"
  kill_firstscreen
else
  echo "firstscreen patches persisted on rootfs - no mount/restart needed" >> $LOG
fi

# 2) drop stale SQLite journals (wrong SMACK labels can block apps)
/bin/rm -f /opt/dbspace/.pkgmgr_parser.db-journal /opt/dbspace/.webappservice.db-journal
# 3) freeze save_error_log (CPU hog)
#    First try synchronously: if it is already running it is stopped before anything can take the
#    boot hook's process group down. If it is not there yet, keep trying in the background for max 8s
#    so the boot itself is not blocked, then re-clean the journals once more.
found=0
for c in /proc/[0-9]*/comm; do
  [ "$(/bin/cat "$c" 2>/dev/null)" = "save_error_log" ] || continue
  p=${c#/proc/}; p=${p%/comm}
  kill -STOP "$p" 2>/dev/null && echo "STOP save_error_log pid $p (try 0)" >> $LOG
  found=1
done
if [ $found -eq 0 ]; then
  (
    i=1
    while [ $i -lt 8 ]; do
      f=0
      for c in /proc/[0-9]*/comm; do
        [ "$(/bin/cat "$c" 2>/dev/null)" = "save_error_log" ] || continue
        p=${c#/proc/}; p=${p%/comm}
        kill -STOP "$p" 2>/dev/null && echo "STOP save_error_log pid $p (try $i)" >> $LOG
        f=1
      done
      [ $f -eq 1 ] && break
      i=$((i+1))
      /bin/sleep 1
    done
    /bin/rm -f /opt/dbspace/.pkgmgr_parser.db-journal /opt/dbspace/.webappservice.db-journal
  ) &
  echo "$!" > /sys/fs/cgroup/systemd/cgroup.procs 2>/dev/null
fi
# 4) journal cleanup again (in case something recreated one during the wait)
/bin/rm -f /opt/dbspace/.pkgmgr_parser.db-journal /opt/dbspace/.webappservice.db-journal
exit 0
