export PATH=/usr/bin:/bin:/usr/sbin:/sbin:$PATH
HDB=/opt/usr/apps/org.tizen.homedatacontrol-service/data/data.db
changed=0
FAIL=0
STATE="$(db_state "$HDB")"
cnt=
[ "$STATE" = ok ] && cnt="$(hdc_rows "$HDB")"
echo "HDC db: $STATE, rows now: ${cnt:-?}"
if [ "$STATE" = unknown ]; then
  echo "T&C DB UNDO FAILED: the database cannot be read now (another program can be using it); left untouched. Restart the TV, then run the undo again."
  FAIL=1
elif [ "$STATE" = ok ] && [ -z "$cnt" ]; then
  echo "T&C DB UNDO SKIPPED: the database has no T&C table - left untouched"
elif [ "$cnt" = 0 ]; then
  echo "T&C DB UNDO SKIPPED: the database has no T&C rows"
elif [ -n "$cnt" ] && ! hdc_patched "$HDB"; then
  echo "T&C DB UNDO SKIPPED: expected the 5 kit-inserted rows, found $cnt other rows - left untouched"
elif valid_backup hdc-data.db.orig && [ -d "${HDB%/*}" ]; then
  if restore_db hdc-data.db.orig "$HDB" && [ "$(hdc_rows "$HDB")" = 0 ]; then
    echo "HDC db restored from backup via rename (rows now: $(hdc_rows "$HDB"))"
    changed=1
  else
    echo "T&C DB UNDO FAILED: could not restore the backup copy"
    FAIL=1
  fi
elif [ -n "$cnt" ]; then
  # no valid backup, but the 5 rows are exactly the ones that the kit inserted
  if cp -a "$HDB" "$HDB.kitnew" && sqlite3 "$HDB.kitnew" ".timeout 5000" "DELETE FROM table_home_data_disclaimer_info where $HDC_KIT_ROWS;" 2>/dev/null &&
     [ "$(hdc_rows "$HDB.kitnew")" = 0 ] && place_db "$HDB" && [ "$(hdc_rows "$HDB")" = 0 ]; then
    echo "HDC db: no valid backup - the 5 kit rows were deleted instead"
    changed=1
  else
    rm -f "$HDB.kitnew"
    echo "T&C DB UNDO FAILED: no valid backup, and the kit rows could not be deleted"
    FAIL=1
  fi
elif [ "$STATE" = damaged ] || { have_backup hdc-data.db.orig && [ -d "${HDB%/*}" ]; }; then
  echo "T&C DB UNDO FAILED: the database is $STATE, and there is no valid backup. Put a whole copy of it back at $HDB, then run the undo again."
  FAIL=1
else
  echo "T&C DB UNDO SKIPPED: no database and no backup"
fi
[ "$changed" = 1 ] && echo "note: if the running HDC service still uses the old database, unplug the TV from the mains, wait 10 seconds and plug it in"
if ! have_backup vconf-tc.orig; then
  echo "T&C vconf UNDO SKIPPED: no backup (vconf-tc.orig missing)"
elif [ ! -x /usr/bin/vconftool ]; then
  echo "T&C vconf UNDO SKIPPED: /usr/bin/vconftool not present on this firmware"
else
  # without a checksum, each whole line is used; with a wrong checksum, none
  USABLE=1; VFAIL=0
  saved_sum vconf-tc.orig >/dev/null && ! valid_backup vconf-tc.orig && USABLE=0
  new="$(free_old "$BK/vconf-tc.orig")"
  for key in $VCONF_TC_KEYS; do
    cur="$(getv "$key")"
    if [ "$USABLE" = 0 ] || ! old="$(saved_vconf vconf-tc.orig "$key")"; then
      echo "NOTE: no usable saved value for $key (now: ${cur:-not set}). Set it by hand, then run this on the TV and run the undo again: [ ! -e $new ] && mv $BK/vconf-tc.orig $new"
      VFAIL=1
    elif [ -z "$old" ]; then
      case "$cur" in
        "$key,"*) echo "vconf restore FAILED: $key had no value before the kit. Run this on the TV, then run the undo again: vconftool unset $key"; VFAIL=1 ;;
        *) echo "vconf ok: $key has no value, as before the kit" ;;
      esac
    elif [ "$cur" = "$key,$old" ]; then
      echo "vconf ok: $key = ${old#*,} (already the original)"
    elif set_vconf "$key" "$old"; then
      echo "vconf restored: $key = ${old#*,}"
      changed=1
    else
      echo "vconf restore FAILED: $key = ${old#*,}"
      VFAIL=1
    fi
  done
  [ "$VFAIL" = 1 ] && { echo "T&C vconf UNDO FAILED: not every value is restored"; FAIL=1; }
fi
if [ "$changed" = 1 ] && [ "$FAIL" = 0 ]; then
  echo "T&C patched values restored (T&C screen may reappear until the kit is applied again)"
elif [ "$changed" = 1 ]; then
  echo "T&C: some values are restored, but not all; see the FAILED lines above"
fi
exit $FAIL
