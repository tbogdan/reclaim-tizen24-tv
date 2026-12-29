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
BDAO="$B/firstscreen-DAO.js.orig"
BDIST="$B/firstscreen-distribution.min.js.orig"
if [ ! -f "$BDAO" ] || [ ! -f "$BDIST" ]; then
  echo "FIRSTSCREEN UNDO SKIPPED: original backups missing in $B"
  exit 0
fi
OK=0
if [ "$(md5of "$BDAO")" = "$DAO_ORIG_MD5" ] && [ "$(md5of "$BDIST")" = "$DIST_ORIG_MD5" ]; then
  OK=1
elif [ -f "$BDAO.md5" ] && [ -f "$BDIST.md5" ]; then
  r1="$(tr -d ' \t\r\n' < "$BDAO.md5" 2>/dev/null)"
  r2="$(tr -d ' \t\r\n' < "$BDIST.md5" 2>/dev/null)"
  if [ "$(md5of "$BDAO")" = "$r1" ] && [ "$(md5of "$BDIST")" = "$r2" ] && \
     ! grep -q 'tv-fix suppressed' "$BDAO" 2>/dev/null && ! grep -q 'tv-fix suppressed' "$BDIST" 2>/dev/null; then
    OK=1
  fi
fi
if [ "$OK" != "1" ]; then
  echo "FIRSTSCREEN UNDO SKIPPED: backup files do not match the recorded original checksums"
  exit 0
fi
if [ "$(md5of "$DAO")" = "$(md5of "$BDAO")" ] && [ "$(md5of "$DIST")" = "$(md5of "$BDIST")" ]; then
  echo "FIRSTSCREEN UNDO SKIPPED: files already match the original backups"
  exit 0
fi
if mount -o remount,rw / 2>/dev/null; then
  cp "$BDAO" "$DAO.kitnew"
  cp "$BDIST" "$DIST.kitnew"
  mv "$DAO" "$DAO.undoold" && mv "$DAO.kitnew" "$DAO"
  mv "$DIST" "$DIST.undoold" && mv "$DIST.kitnew" "$DIST"
  chmod 777 "$DAO" "$DIST"; chown root:root "$DAO" "$DIST"; chsmack -a _ "$DAO" "$DIST" 2>/dev/null
  rm -f "$DAO.undoold" "$DIST.undoold"
  sync
  mount -o remount,ro / 2>/dev/null
  echo "firstscreen restored: DAO md5=$(md5of "$DAO") DIST md5=$(md5of "$DIST")"
else
  echo "FIRSTSCREEN UNDO FAILED: / could not be remounted rw"
fi
