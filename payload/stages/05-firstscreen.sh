export PATH=/usr/bin:/bin:/usr/sbin:/sbin:$PATH
FS_DAO_ORIG_MD5=88060459b8ebd32e6417b1d8075dc197
FS_DAO_NEW_MD5=30098aaeabb99de824fe395a03c46e73
FS_DIST_ORIG_MD5=c8e8bf32c50f7056e46f734693c283d5
FS_DIST_NEW_MD5=565de3edfc624aabfb35a63cc8d6274d
P=/tmp/kit-payload
md5of() { md5sum "$1" 2>/dev/null | cut -d' ' -f1; }
is_mounted() { awk -v t="$1" '$2==t{f=1} END{exit !f}' /proc/mounts; }
bind_once() { is_mounted "$2" || mount --bind "$1" "$2"; }
DAO=/usr/apps/org.volt.firstscreen/bin/src_original/models/DAO.js
DIST=/usr/apps/org.volt.firstscreen/bin/src_original/distribution.min.js
cur_dao="$(md5of "$DAO")"; cur_dist="$(md5of "$DIST")"
pay_dao="$(md5of $P/certfix/firstscreen/DAO.js)"; pay_dist="$(md5of $P/certfix/firstscreen/distribution.min.js)"
if [ "$pay_dao" != "$FS_DAO_NEW_MD5" ] || [ "$pay_dist" != "$FS_DIST_NEW_MD5" ]; then
  echo "FIRSTSCREEN PATCH SKIPPED: payload files corrupted (DAO=$pay_dao DIST=$pay_dist)"
elif { [ "$cur_dao" = "$FS_DAO_ORIG_MD5" ] && [ "$cur_dist" = "$FS_DIST_ORIG_MD5" ]; } || { [ "$cur_dao" = "$FS_DAO_NEW_MD5" ] && [ "$cur_dist" = "$FS_DIST_NEW_MD5" ]; }; then
  # If a firstscreen process is already running with the old code, stop it first: it keeps the JS
  # files mapped ("Text file busy"), and a fresh instance must reload the patched files anyway.
  fs_pid=""
  for p in /proc/[0-9]*; do
    cmd="$(tr '\0' ' ' 2>/dev/null < "$p/cmdline")"
    case "$cmd" in *"/org.volt.firstscreen/bin/org.volt.firstscreen"*) fs_pid="${p#/proc/}";; esac
  done
  if [ -n "$fs_pid" ]; then
    kill "$fs_pid" 2>/dev/null; i=0
    while [ -d "/proc/$fs_pid" ] && [ $i -lt 3 ]; do i=$((i+1)); sleep 1; done
    kill -9 "$fs_pid" 2>/dev/null
    sleep 1
    echo "firstscreen stopped (was pid $fs_pid); it relaunches with the patched files on next Home"
  fi
  # 1) Preferred: persist the patched files on the real root filesystem, so org.volt.firstscreen
  #    loads them from the first millisecond of every boot (it starts ~2 s into boot, before
  #    AT-HUB.service runs the boot hook). / is vdfs4 ro by default; remount rw, write, remount ro.
  PERSISTED=0
  if mount -o remount,rw / 2>/dev/null; then
    mkdir -p /opt/backup/tv-root-kit
    if is_mounted "$DAO"; then umount "$DAO" 2>/dev/null || umount -l "$DAO" 2>/dev/null; fi
    if is_mounted "$DIST"; then umount "$DIST" 2>/dev/null || umount -l "$DIST" 2>/dev/null; fi
    sleep 1
    # save the real rootfs originals (not a mounted view) once, before overwriting
    if [ ! -f /opt/backup/tv-root-kit/firstscreen-DAO.js.orig ] && [ "$(md5of "$DAO")" = "$FS_DAO_ORIG_MD5" ]; then
      cat "$DAO" > /opt/backup/tv-root-kit/firstscreen-DAO.js.orig
    fi
    if [ ! -f /opt/backup/tv-root-kit/firstscreen-distribution.min.js.orig ] && [ "$(md5of "$DIST")" = "$FS_DIST_ORIG_MD5" ]; then
      cat "$DIST" > /opt/backup/tv-root-kit/firstscreen-distribution.min.js.orig
    fi
    # vdfs4 returns "Text file busy" when overwriting a file in place, so write a new file and
    # rename it over the original (atomic swap); keep the original permissions and label.
    cp "$P/certfix/firstscreen/DAO.js" "$DAO.kitnew" && mv "$DAO" "$DAO.kitorig" && mv "$DAO.kitnew" "$DAO"
    cp "$P/certfix/firstscreen/distribution.min.js" "$DIST.kitnew" && mv "$DIST" "$DIST.kitorig" && mv "$DIST.kitnew" "$DIST"
    chmod 777 "$DAO" "$DIST" 2>/dev/null; chown root:root "$DAO" "$DIST" 2>/dev/null
    chsmack -a _ "$DAO" "$DIST" 2>/dev/null
    sync
    if [ "$(md5of "$DAO")" = "$FS_DAO_NEW_MD5" ] && [ "$(md5of "$DIST")" = "$FS_DIST_NEW_MD5" ]; then
      rm -f "$DAO.kitorig" "$DIST.kitorig"
      PERSISTED=1
      echo "firstscreen patched and persisted on / (rootfs); backups in /opt/backup/tv-root-kit/"
    else
      [ -f "$DAO.kitorig" ] && mv "$DAO.kitorig" "$DAO"
      [ -f "$DIST.kitorig" ] && mv "$DIST.kitorig" "$DIST"
      rm -f "$DAO.kitnew" "$DIST.kitnew"
      echo "firstscreen: rootfs write verification failed, falling back to bind mounts"
    fi
    mount -o remount,ro / 2>/dev/null
  fi
  # 2) Fallback (or for the running session): bind-mount the patched files
  if [ "$PERSISTED" != "1" ]; then
    mount --make-rprivate /opt 2>/dev/null || true
    mkdir -p /opt/certfix/firstscreen
    cp -a "$P/certfix/firstscreen/." /opt/certfix/firstscreen/
    chsmack -a _ /opt/certfix/firstscreen /opt/certfix/firstscreen/* 2>/dev/null
    bind_once /opt/certfix/firstscreen/DAO.js "$DAO"
    bind_once /opt/certfix/firstscreen/distribution.min.js "$DIST"
  fi
  echo "firstscreen patched: persisted=$PERSISTED suppressed=$(grep -c 'tv-fix suppressed' "$DAO") DAO_md5=$(md5of "$DAO") DIST_md5=$(md5of "$DIST")"
else
  echo "FIRSTSCREEN PATCH SKIPPED: unexpected files (DAO=$cur_dao DIST=$cur_dist)"
fi
