export PATH=/usr/bin:/bin:/usr/sbin:/sbin:$PATH
BK=/opt/backup/tv-root-kit
HDB=/opt/usr/apps/org.tizen.homedatacontrol-service/data/data.db
md5of() { md5sum "$1" 2>/dev/null | cut -d' ' -f1; }
changed=0
if [ -f "$BK/hdc-data.db.orig" ]; then
  cnt="$(sqlite3 "$HDB" ".timeout 5000" "select count(*) from table_home_data_disclaimer_info;" 2>/dev/null)"
  echo "HDC db rows now: ${cnt:-?}"
  if [ "${cnt:-x}" = "5" ]; then
    rm -f "$HDB.kitnew"
    cp -a "$HDB" "$HDB.kitnew"
    if sqlite3 "$HDB.kitnew" ".timeout 5000" ".restore '$BK/hdc-data.db.orig'" 2>&1; then
      rm -f "${HDB}.kitnew-journal" "${HDB}-journal"
      mv "$HDB.kitnew" "$HDB"
      echo "HDC db restored from backup via rename (rows now: $(sqlite3 "$HDB" ".timeout 5000" "select count(*) from table_home_data_disclaimer_info;" 2>/dev/null))"
      echo "note: restart the TV if the running HDC service still uses the old database"
      changed=1
    else
      rm -f "$HDB.kitnew" "${HDB}.kitnew-journal"
      echo "T&C DB UNDO FAILED: could not restore the backup copy"
    fi
  else
    echo "T&C DB UNDO SKIPPED: expected 5 kit-inserted rows, found ${cnt:-?} - left untouched"
  fi
else
  echo "T&C DB UNDO SKIPPED: no backup ($BK/hdc-data.db.orig missing)"
fi
if [ -f "$BK/vconf-tc.orig" ]; then
  getv() { /usr/bin/vconftool get "$1" 2>/dev/null | head -1; }
  while IFS='|' read -r key raw; do
    [ -z "$key" ] && continue
    key="$(printf '%s' "$key" | tr -d '\r')"
    typ="$(printf '%s' "$raw" | cut -d, -f2 | tr -d '\r')"
    val="$(printf '%s' "$raw" | cut -d, -f3- | tr -d '\r')"
    [ -z "$val" ] && { echo "vconf restore skipped (no previous value): $key"; continue; }
    [ -z "$typ" ] && typ=string
    if /usr/bin/vconftool set -t "$typ" -f "$key" "$val" >/dev/null 2>&1; then
      echo "vconf restored: $key = $val ($(getv "$key"))"
      changed=1
    else
      echo "vconf restore FAILED: $key = $val"
    fi
  done < "$BK/vconf-tc.orig"
else
  echo "T&C vconf UNDO SKIPPED: no backup ($BK/vconf-tc.orig missing)"
fi
[ "$changed" = 1 ] && echo "T&C patched values restored (T&C screen may reappear until the kit is applied again)"
exit 0
