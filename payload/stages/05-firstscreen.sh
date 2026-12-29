export PATH=/usr/bin:/bin:/usr/sbin:/sbin:$PATH
FS_DAO_ORIG_MD5=88060459b8ebd32e6417b1d8075dc197
FS_DAO_NEW_MD5=30098aaeabb99de824fe395a03c46e73
FS_DIST_ORIG_MD5=c8e8bf32c50f7056e46f734693c283d5
FS_DIST_NEW_MD5=565de3edfc624aabfb35a63cc8d6274d
P=/tmp/kit-payload
BK=/opt/backup/tv-root-kit
md5of() { md5sum "$1" 2>/dev/null | cut -d' ' -f1; }
is_mounted() { awk -v t="$1" '$2==t{f=1} END{exit !f}' /proc/mounts; }
DAO=/usr/apps/org.volt.firstscreen/bin/src_original/models/DAO.js
DIST=/usr/apps/org.volt.firstscreen/bin/src_original/distribution.min.js

# Generic, line-based suppression for another firmware: replace a messagePopup.show(...) call that
# follows the "Unable to connect to the Samsung server" errorMsg assignment with a safe empty
# statement. Everything else stays untouched. Idempotent (lines already marked are kept).
patch_fs_js() { # $1 src $2 out $3 count file
  awk -v counts="$3" '
  BEGIN { win=0; added=0; existing=0 }
  {
    line=$0
    if (index(line, "tv-fix suppressed") > 0) { existing++; win=0; print line; next }
    if (line ~ /^[ \t]*(\/\/|\*)/) { print line; next }
    if (win > 0 && index(line, "messagePopup.show") > 0) {
      match(line, /^[ \t]*/); ind=substr(line, 1, RLENGTH)
      print ind "/* tv-fix suppressed */;"
      added++; win=0; next
    }
    if (index(line, "TV_SID_UNABLE-CONNECT_SAMSUNG_SERVER_TRY_AGIN") > 0) win=5
    else if (win > 0) win--
    print line
  }
  END { print added, existing > counts }
  ' "$1" > "$2"
}

cur_dao="$(md5of "$DAO")"; cur_dist="$(md5of "$DIST")"
pay_dao="$(md5of $P/certfix/firstscreen/DAO.js)"; pay_dist="$(md5of $P/certfix/firstscreen/distribution.min.js)"
DAO_SRC=""; DIST_SRC=""; PATCH_KIND=""
if [ "$pay_dao" = "$FS_DAO_NEW_MD5" ] && [ "$pay_dist" = "$FS_DIST_NEW_MD5" ] && \
   { { [ "$cur_dao" = "$FS_DAO_ORIG_MD5" ] && [ "$cur_dist" = "$FS_DIST_ORIG_MD5" ]; } || \
     { [ "$cur_dao" = "$FS_DAO_NEW_MD5" ] && [ "$cur_dist" = "$FS_DIST_NEW_MD5" ]; }; }; then
  PATCH_KIND=known
  DAO_SRC="$P/certfix/firstscreen/DAO.js"
  DIST_SRC="$P/certfix/firstscreen/distribution.min.js"
elif [ -f "$DAO" ] && [ -f "$DIST" ]; then
  dm=$(grep -c 'tv-fix suppressed' "$DAO" 2>/dev/null || true)
  dm2=$(grep -c 'tv-fix suppressed' "$DIST" 2>/dev/null || true)
  if [ "${dm:-0}" -gt 0 ] && [ "${dm2:-0}" -gt 0 ]; then
    echo "firstscreen already patched (DAO markers=$dm DIST markers=$dm2) - nothing to do"
    exit 0
  fi
  TMPD=/tmp/kit-firstscreen
  rm -rf "$TMPD"; mkdir -p "$TMPD"
  patch_fs_js "$DAO" "$TMPD/DAO.js" "$TMPD/dao.count"
  patch_fs_js "$DIST" "$TMPD/distribution.min.js" "$TMPD/dist.count"
  a1="$(awk '{print $1}' "$TMPD/dao.count" 2>/dev/null)"; e1="$(awk '{print $2}' "$TMPD/dao.count" 2>/dev/null)"
  a2="$(awk '{print $1}' "$TMPD/dist.count" 2>/dev/null)"; e2="$(awk '{print $2}' "$TMPD/dist.count" 2>/dev/null)"
  if grep -q 'tv-fix suppressed' "$TMPD/DAO.js" && grep -q 'tv-fix suppressed' "$TMPD/distribution.min.js"; then
    PATCH_KIND=generic
    DAO_SRC="$TMPD/DAO.js"
    DIST_SRC="$TMPD/distribution.min.js"
    echo "firstscreen: generic patch matched (DAO added=$a1 existing=$e1; DIST added=$a2 existing=$e2)"
  else
    rm -rf "$TMPD"
    echo "FIRSTSCREEN PATCH SKIPPED: unexpected files (DAO=$cur_dao DIST=$cur_dist; no network-popup pattern found)"
    exit 0
  fi
else
  echo "FIRSTSCREEN PATCH SKIPPED: unexpected files or missing (DAO=$cur_dao DIST=$cur_dist)"
  exit 0
fi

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

save_backup() { # $1 current file, $2 backup file
  if [ ! -f "$2" ]; then
    cp "$1" "$2" 2>/dev/null || return 1
    md5of "$2" > "$2.md5" 2>/dev/null || true
  fi
  [ -s "$2" ] || return 1
  return 0
}

PERSISTED=0
if mount -o remount,rw / 2>/dev/null; then
  mkdir -p "$BK"
  if is_mounted "$DAO"; then umount "$DAO" 2>/dev/null || umount -l "$DAO" 2>/dev/null; fi
  if is_mounted "$DIST"; then umount "$DIST" 2>/dev/null || umount -l "$DIST" 2>/dev/null; fi
  sleep 1
  if [ "$PATCH_KIND" = "known" ]; then
    if [ "$(md5of "$DAO")" = "$FS_DAO_ORIG_MD5" ]; then save_backup "$DAO" "$BK/firstscreen-DAO.js.orig"; fi
    if [ "$(md5of "$DIST")" = "$FS_DIST_ORIG_MD5" ]; then save_backup "$DIST" "$BK/firstscreen-distribution.min.js.orig"; fi
  else
    save_backup "$DAO" "$BK/firstscreen-DAO.js.orig"
    save_backup "$DIST" "$BK/firstscreen-distribution.min.js.orig"
  fi
  # vdfs4 returns "Text file busy" when overwriting a file in place, so write a new file and
  # rename it over the original (atomic swap); keep the original permissions and label.
  cp "$DAO_SRC" "$DAO.kitnew" && mv "$DAO" "$DAO.kitorig" && mv "$DAO.kitnew" "$DAO"
  cp "$DIST_SRC" "$DIST.kitnew" && mv "$DIST" "$DIST.kitorig" && mv "$DIST.kitnew" "$DIST"
  chmod 777 "$DAO" "$DIST" 2>/dev/null; chown root:root "$DAO" "$DIST" 2>/dev/null
  chsmack -a _ "$DAO" "$DIST" 2>/dev/null
  sync
  if grep -q 'tv-fix suppressed' "$DAO" 2>/dev/null && grep -q 'tv-fix suppressed' "$DIST" 2>/dev/null; then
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
else
  echo "firstscreen: rootfs could not be remounted rw, falling back to bind mounts"
fi

if [ "$PERSISTED" != "1" ]; then
  mount --make-rprivate /opt 2>/dev/null || true
  mkdir -p /opt/certfix/firstscreen
  cp "$DAO_SRC" /opt/certfix/firstscreen/DAO.js
  cp "$DIST_SRC" /opt/certfix/firstscreen/distribution.min.js
  chsmack -a _ /opt/certfix/firstscreen /opt/certfix/firstscreen/* 2>/dev/null
  bind_fs() { [ -e "$2" ] || return 0; is_mounted "$2" || mount --bind "$1" "$2"; }
  bind_fs /opt/certfix/firstscreen/DAO.js "$DAO"
  bind_fs /opt/certfix/firstscreen/distribution.min.js "$DIST"
fi
[ "$PATCH_KIND" = "generic" ] && rm -rf /tmp/kit-firstscreen
echo "firstscreen patched: kind=$PATCH_KIND persisted=$PERSISTED suppressed=$(grep -c 'tv-fix suppressed' "$DAO" 2>/dev/null) DAO_md5=$(md5of "$DAO") DIST_md5=$(md5of "$DIST")"
