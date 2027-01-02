export PATH=/usr/bin:/bin:/usr/sbin:/sbin:$PATH
STILL=0
for t in "$DAO" "$DIST"; do
  is_mounted "$t" || continue
  if unmount_all "$t"; then echo "unmounted $t"; else echo "FIRSTSCREEN UNDO FAILED: could not unmount $t. Restart the TV, then run the undo again."; STILL=1; fi
done
[ "$STILL" = 0 ] || exit 1
# boot-fix.sh mounts these copies again at the next boot, so they must go before any early exit below
FSC=/opt/certfix/firstscreen
if ! rm -f "$FSC/DAO.js" "$FSC/distribution.min.js"; then
  echo "FIRSTSCREEN UNDO FAILED: could not remove the patched files in $FSC"
  exit 1
fi
rmdir "$FSC" 2>/dev/null
RESTORE=""
check_fs() { # $1 live file, $2 backup name
  if valid_backup "$2"; then
    same_as_backup "$2" "$1" && return
    if may_replace "$1" "$2" fs_patched; then
      RESTORE="$RESTORE $2"
    else
      echo "NOTE: the kit did not change $1, so it is left as it is. An older original is in $BK/$2"
    fi
  elif fs_patched "$1" || cut_live "$1" "$2" || { [ ! -s "$1" ] && have_backup "$2"; }; then
    echo "FIRSTSCREEN UNDO FAILED: $1 is patched, not complete or missing, and there is no valid backup of it. Run mount -o remount,rw / on the TV, put the original file from the firmware back at this path and run mount -o remount,ro / there. Then run the undo again."
    STILL=1
  fi
}
check_fs "$DAO" firstscreen-DAO.js.orig
check_fs "$DIST" firstscreen-distribution.min.js.orig
[ "$STILL" = 0 ] || exit 1
if [ -z "$RESTORE" ]; then
  echo "FIRSTSCREEN UNDO SKIPPED: files already match the original backups, or were not patched"
  exit 0
fi
if ! mount -o remount,rw / 2>/dev/null; then
  echo "FIRSTSCREEN UNDO FAILED: / could not be remounted rw"
  exit 1
fi
live_of() { case "$1" in firstscreen-DAO*) echo "$DAO" ;; *) echo "$DIST" ;; esac; }
# vdfs4 returns "Text file busy" for a write in place, so write new files and rename them
COPIED=1
for n in $RESTORE; do
  t="$(live_of "$n")"
  # a copy of the live file keeps its permissions; only its content is replaced
  if [ -e "$t" ]; then cp -p "$t" "$t.kitnew"; else : > "$t.kitnew" && chmod 644 "$t.kitnew"; fi &&
    cat "$(backup_path "$n")" > "$t.kitnew" && same_as_backup "$n" "$t.kitnew" || COPIED=0
done
if [ "$COPIED" = 0 ]; then
  rm -f "$DAO.kitnew" "$DIST.kitnew"
  mount -o remount,ro / 2>/dev/null
  echo "FIRSTSCREEN UNDO FAILED: could not copy the backups to /; left unchanged. Run the undo again."
  exit 1
fi
sync
for n in $RESTORE; do
  t="$(live_of "$n")"
  if same_as_backup "$n" "$t.kitnew"; then
    # a missing file is restored too; if the second rename fails, put the current file back
    { [ ! -e "$t" ] || mv "$t" "$t.undoold"; } && { mv "$t.kitnew" "$t" || { [ ! -e "$t.undoold" ] || mv "$t.undoold" "$t"; }; }
  fi
  rm -f "$t.kitnew"
  chown root:root "$t"; chsmack -a _ "$t" 2>/dev/null
  if same_as_backup "$n" "$t"; then
    rm -f "$t.undoold"
  else
    echo "FIRSTSCREEN UNDO FAILED: could not restore $t. Run the undo again."
    STILL=1
  fi
done
sync
mount -o remount,ro / 2>/dev/null
[ "$STILL" = 0 ] || exit 1
echo "firstscreen restored: DAO md5=$(md5of "$DAO") DIST md5=$(md5of "$DIST")"
