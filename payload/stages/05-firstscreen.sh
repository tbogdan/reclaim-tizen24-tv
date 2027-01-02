export PATH=/usr/bin:/bin:/usr/sbin:/sbin:$PATH
FS_DAO_NEW_MD5=30098aaeabb99de824fe395a03c46e73
FS_DIST_NEW_MD5=565de3edfc624aabfb35a63cc8d6274d
P=/tmp/kit-payload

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

bind_fs() { [ -e "$2" ] || return 0; is_mounted "$2" || mount --bind "$1" "$2" || { echo "FIRSTSCREEN PATCH FAILED: could not mount $1 over $2"; return 1; }; }
save_fs() { # $1 live file, $2 backup name; sets why when there is no good backup of $1
  # a file that is already patched on / is not the original, so it is not saved
  fs_patched "$1" || save_backup "$1" "$2" replace && return
  if valid_backup "$2" && cut_live "$1" "$2"; then
    why="$1 is not complete, but its backup is good (run the undo with step 5 (first screen), then install again)"
  else
    why="${why:-could not back up the original files}"
  fi
}
PERSISTED=0
if mount -o remount,rw / 2>/dev/null; then
  dao_mounted=0; dist_mounted=0
  if is_mounted "$DAO"; then dao_mounted=1; fi
  if is_mounted "$DIST"; then dist_mounted=1; fi
  why=""
  if unmount_all "$DAO" && unmount_all "$DIST"; then
    sleep 1
    save_fs "$DAO" firstscreen-DAO.js.orig
    save_fs "$DIST" firstscreen-distribution.min.js.orig
  else
    why="could not unmount the earlier patch (restart the TV, then run the installer again)"
  fi
  if [ -n "$why" ]; then
    mount -o remount,ro / 2>/dev/null
    # mount the patched files of an earlier run again
    active=1
    mount --make-rprivate /opt 2>/dev/null || true
    if [ "$dao_mounted" = 1 ]; then bind_fs /opt/certfix/firstscreen/DAO.js "$DAO" || active=0; fi
    if [ "$dist_mounted" = 1 ]; then bind_fs /opt/certfix/firstscreen/distribution.min.js "$DIST" || active=0; fi
    if [ "$active" = 1 ]; then
      echo "FIRSTSCREEN PATCH FAILED: $why; left unchanged"
    else
      echo "FIRSTSCREEN PATCH FAILED: $why, and the earlier patch is not active now. Run the installer again."
    fi
    exit 1
  fi
  # vdfs4 returns "Text file busy" when overwriting a file in place, so write a new file and
  # rename it over the original (atomic swap). The new file starts as a copy of the original, which
  # keeps the permissions; only its content is replaced.
  cp -p "$DAO" "$DAO.kitnew" && cat "$DAO_SRC" > "$DAO.kitnew" && same_file "$DAO_SRC" "$DAO.kitnew" && sync && mv "$DAO" "$DAO.kitorig" && mv "$DAO.kitnew" "$DAO"
  cp -p "$DIST" "$DIST.kitnew" && cat "$DIST_SRC" > "$DIST.kitnew" && same_file "$DIST_SRC" "$DIST.kitnew" && sync && mv "$DIST" "$DIST.kitorig" && mv "$DIST.kitnew" "$DIST"
  chown root:root "$DAO" "$DIST" 2>/dev/null
  chsmack -a _ "$DAO" "$DIST" 2>/dev/null
  sync
  if same_file "$DAO_SRC" "$DAO" && same_file "$DIST_SRC" "$DIST"; then
    rm -f "$DAO.kitorig" "$DIST.kitorig"
    PERSISTED=1
    echo "firstscreen patched and persisted on / (rootfs); backups in /opt/backup/tv-root-kit/"
  else
    put_back=1
    if [ -f "$DAO.kitorig" ]; then mv "$DAO.kitorig" "$DAO" || put_back=0; fi
    if [ -f "$DIST.kitorig" ]; then mv "$DIST.kitorig" "$DIST" || put_back=0; fi
    rm -f "$DAO.kitnew" "$DIST.kitnew"
    if [ "$put_back" != 1 ]; then
      mount -o remount,ro / 2>/dev/null
      echo "FIRSTSCREEN PATCH FAILED: could not put the original files back; backups in /opt/backup/tv-root-kit"
      exit 1
    fi
    echo "firstscreen: rootfs write verification failed, falling back to bind mounts"
  fi
  mount -o remount,ro / 2>/dev/null
else
  echo "firstscreen: rootfs could not be remounted rw, falling back to bind mounts"
fi

if [ "$PERSISTED" != "1" ]; then
  mount --make-rprivate /opt 2>/dev/null || true
  mkdir -p /opt/certfix/firstscreen
  if ! { put_file "$DAO_SRC" /opt/certfix/firstscreen/DAO.js 644 && put_file "$DIST_SRC" /opt/certfix/firstscreen/distribution.min.js 644; }; then
    # the boot hook mounts these files when they exist, so no partial copy may stay
    rm -f /opt/certfix/firstscreen/DAO.js /opt/certfix/firstscreen/distribution.min.js
    echo "FIRSTSCREEN PATCH FAILED: could not copy the patched files to /opt/certfix/firstscreen"
    exit 1
  fi
  chsmack -a _ /opt/certfix/firstscreen /opt/certfix/firstscreen/* 2>/dev/null
  mounted=1
  bind_fs /opt/certfix/firstscreen/DAO.js "$DAO" || mounted=0
  bind_fs /opt/certfix/firstscreen/distribution.min.js "$DIST" || mounted=0
  if [ "$mounted" = 1 ] && ! { same_file "$DAO_SRC" "$DAO" && same_file "$DIST_SRC" "$DIST"; }; then
    echo "FIRSTSCREEN PATCH FAILED: the patched files are not active. Restart the TV, then run the installer again."
    mounted=0
  fi
fi
[ "$PATCH_KIND" = "generic" ] && rm -rf /tmp/kit-firstscreen
[ "$PERSISTED" = 1 ] || [ "$mounted" = 1 ] || exit 1
echo "firstscreen patched: kind=$PATCH_KIND persisted=$PERSISTED suppressed=$(grep -c 'tv-fix suppressed' "$DAO" 2>/dev/null) DAO_md5=$(md5of "$DAO") DIST_md5=$(md5of "$DIST")"
