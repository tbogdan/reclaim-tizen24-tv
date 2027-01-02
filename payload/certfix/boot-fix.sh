#!/bin/sh
# /opt/certfix/boot-fix.sh - root-kit boot hook (sourced at boot from /opt/etc/parseinfo.sh)
LOG=/opt/certfix/boot-fix.log
PATH=/usr/bin:/bin:/usr/sbin:/sbin:$PATH
export PATH
# kit-trim-begin
# Keep the log small: above 256 KB keep the last 200 lines. Writing back into the same file keeps
# its owner, mode and SMACK label. Errors are ignored so the boot hook always runs.
if [ -f "$LOG" ] && [ "$(wc -c < "$LOG" 2>/dev/null || echo 0)" -gt 262144 ] 2>/dev/null; then
  tail -n 200 "$LOG" > "$LOG.tmp" 2>/dev/null && cat "$LOG.tmp" > "$LOG" 2>/dev/null
  rm -f "$LOG.tmp" 2>/dev/null
fi
# kit-trim-end
exec 2>>$LOG
echo "--- boot-fix $(date) ---" >> $LOG

FS_DAO=/usr/apps/org.volt.firstscreen/bin/src_original/models/DAO.js
FS_DIST=/usr/apps/org.volt.firstscreen/bin/src_original/distribution.min.js
FS_DAO_NEW_MD5=30098aaeabb99de824fe395a03c46e73

is_mounted() { awk -v t="$1" '$2==t{f=1} END{exit !f}' /proc/mounts; }
bind_once() {
  [ -e "$1" ] || { echo "bind source missing: $1" >> $LOG; return 0; }
  [ -e "$2" ] || { echo "bind target missing: $2" >> $LOG; return 0; }
  is_mounted "$2" || /bin/mount --bind "$1" "$2"
}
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
#    Only when the trust payload is present (the boot hook can also be used without the trust step).
if [ -d /opt/certfix/tizen ]; then
  bind_once /opt/certfix/tizen /usr/share/cert-svc/certs/code-signing/tizen
fi
if [ -f /opt/certfix/fingerprint_list.xml ]; then
  bind_once /opt/certfix/fingerprint_list.xml /usr/share/wrt-engine/fingerprint_list.xml
fi
if [ -f /opt/certfix/ca/ca.pem ]; then
  bind_once /opt/certfix/ca/ca.pem /usr/share/cert/ca.pem
fi
# 1b) firstscreen sticky patches (suppress 'cannot connect to Samsung' popups).
#     If 05-firstscreen persisted the patched files on the root filesystem, firstscreen loads them
#     from the start of boot and nothing has to be done here. Only if the rootfs still holds the
#     original file do we bind-mount the patched one and stop the firstscreen process that started
#     ~2 s into boot (before this hook ran), so the launcher starts it again with the patched files.
if [ "$(md5of "$FS_DAO")" = "$FS_DAO_NEW_MD5" ] || grep -q 'tv-fix suppressed' "$FS_DAO" 2>/dev/null; then
  echo "firstscreen patches persisted on rootfs - no mount/restart needed" >> $LOG
elif [ -f /opt/certfix/firstscreen/DAO.js ] && [ -f /opt/certfix/firstscreen/distribution.min.js ]; then
  bind_once /opt/certfix/firstscreen/DAO.js "$FS_DAO"
  bind_once /opt/certfix/firstscreen/distribution.min.js "$FS_DIST"
  kill_firstscreen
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
  # reparent out of the parseinfo/AT-HUB cgroup so this background cleaner survives AT-HUB exit
  echo "$!" > /sys/fs/cgroup/systemd/cgroup.procs 2>/dev/null
fi
# 4) journal cleanup again (in case something recreated one during the wait)
/bin/rm -f /opt/dbspace/.pkgmgr_parser.db-journal /opt/dbspace/.webappservice.db-journal

# 4b) keep automatic software update off (an OTA firmware update re-locks root and wipes the kit)
#     Re-applied every boot because a factory reset or firmware event can flip it back on. Only
#     db/menu/support/softwareupdate/autoupdate is forced off; db/menu/support/softwareupdate/enabled
#     is left as-is, so a manual update can still be started from the menu if the user wants one.
#     The original value is saved once to /opt/backup/tv-root-kit/vconf-autoupdate.orig so
#     23-undo-boothook can restore it.
if [ -x /usr/bin/vconftool ]; then
  AU_KEY=db/menu/support/softwareupdate/autoupdate
  AU_BAK=/opt/backup/tv-root-kit/vconf-autoupdate.orig
  AU_CUR="$(/usr/bin/vconftool get "$AU_KEY" 2>/dev/null | head -1)"
  if [ -n "$AU_CUR" ]; then
    # a saved line without its end was cut; replace it only while the value is not the 0 from below
    AU_SAVE=0
    if [ ! -f "$AU_BAK" ]; then AU_SAVE=1
    elif ! IFS= read -r AU_OLD < "$AU_BAK"; then
      case "$AU_CUR" in *,int,0) : ;; *) AU_SAVE=1 ;; esac
    fi
    if [ "$AU_SAVE" = 1 ]; then
      mkdir -p /opt/backup/tv-root-kit
      # without the saved value the undo step could not restore it, so try again at the next boot
      { printf '%s\n' "$AU_CUR" > "$AU_BAK.kitnew" && sync && mv -f "$AU_BAK.kitnew" "$AU_BAK" && sync && IFS= read -r AU_OLD < "$AU_BAK" && [ "$AU_OLD" = "$AU_CUR" ]; } || { rm -f "$AU_BAK.kitnew"; echo "$AU_KEY left unchanged: could not save its value" >> $LOG; AU_CUR=; }
    fi
    case "$AU_CUR" in
      *,int,0|"") : ;;  # already off, or the value could not be saved
      *) /usr/bin/vconftool set -t int -f "$AU_KEY" 0 && echo "forced $AU_KEY=0" >> $LOG ;;
    esac
  fi
fi

# 5) optional bounded debloat watcher (only if installed by the extended-debloat step)
WATCHER_MD5=b248246d6afc92ba5cf2604aa134c72e
watcher_running() {
  for p in /proc/[0-9]*; do
    c="$(tr '\0' ' ' 2>/dev/null < "$p/cmdline")"
    case "$c" in *"/opt/certfix/debloat-watch.sh"*) return 0;; esac
  done
  return 1
}
if [ -f /opt/certfix/debloat-watch.sh ]; then
  if [ "$(md5of /opt/certfix/debloat-watch.sh)" = "$WATCHER_MD5" ]; then
    if watcher_running; then
      echo "debloat-watch already running" >> $LOG
    else
      if command -v setsid >/dev/null 2>&1; then
        setsid /bin/bash -c ". /opt/certfix/debloat-watch.sh" >/dev/null 2>&1 < /dev/null &
      else
        /bin/bash -c ". /opt/certfix/debloat-watch.sh" >/dev/null 2>&1 < /dev/null &
      fi
      WPID=$!
      # Leave parseinfo/AT-HUB cgroup so systemd does not kill the watcher when AT-HUB exits
      echo "$WPID" > /sys/fs/cgroup/systemd/cgroup.procs 2>/dev/null
      # Give setsid time to run before this hook returns and the caller's process group goes away
      /bin/sleep 1
      echo "started debloat-watch pid $WPID" >> $LOG
    fi
  else
    echo "debloat-watch md5 mismatch (expected $WATCHER_MD5) - not started" >> $LOG
  fi
fi

exit 0
