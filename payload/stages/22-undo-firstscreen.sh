export PATH=/usr/bin:/bin:/usr/sbin:/sbin:$PATH
DAO=/usr/apps/org.volt.firstscreen/bin/src_original/models/DAO.js
DIST=/usr/apps/org.volt.firstscreen/bin/src_original/distribution.min.js
B=/opt/backup/tv-root-kit
md5of() { md5sum "$1" 2>/dev/null | cut -d' ' -f1; }
is_mounted() { awk -v t="$1" '$2==t{f=1} END{exit !f}' /proc/mounts; }
for t in "$DAO" "$DIST"; do
  if is_mounted "$t"; then umount "$t" 2>/dev/null || umount -l "$t" 2>/dev/null; echo "unmounted $t"; fi
done
DAO_ORIG_MD5=88060459b8ebd32e6417b1d8075dc197
DIST_ORIG_MD5=c8e8bf32c50f7056e46f734693c283d5
if [ ! -f "$B/firstscreen-DAO.js.orig" ] || [ ! -f "$B/firstscreen-distribution.min.js.orig" ]; then
  echo "FIRSTSCREEN UNDO SKIPPED: original backups missing in $B"
  exit 0
fi
if [ "$(md5of "$B/firstscreen-DAO.js.orig")" != "$DAO_ORIG_MD5" ] || [ "$(md5of "$B/firstscreen-distribution.min.js.orig")" != "$DIST_ORIG_MD5" ]; then
  echo "FIRSTSCREEN UNDO SKIPPED: backup files do not match the original MD5"
  exit 0
fi
if mount -o remount,rw / 2>/dev/null; then
  cp "$B/firstscreen-DAO.js.orig" "$DAO.kitnew"
  cp "$B/firstscreen-distribution.min.js.orig" "$DIST.kitnew"
  mv "$DAO" "$DAO.undoold" && mv "$DAO.kitnew" "$DAO"
  mv "$DIST" "$DIST.undoold" && mv "$DIST.kitnew" "$DIST"
  chmod 777 "$DAO" "$DIST"; chown root:root "$DAO" "$DIST"; chsmack -a _ "$DAO" "$DIST" 2>/dev/null
  rm -f "$DAO.undoold" "$DIST.undoold"
  sync
  mount -o remount,ro / 2>/dev/null
  echo "firstscreen restored: DAO md5=$(md5of "$DAO") DIST md5=$(md5of "$DIST") (expected $DAO_ORIG_MD5 / $DIST_ORIG_MD5)"
else
  echo "FIRSTSCREEN UNDO FAILED: / could not be remounted rw"
fi
