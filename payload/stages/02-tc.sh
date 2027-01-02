export PATH=/usr/bin:/bin:/usr/sbin:/sbin:$PATH
[ -f /tmp/kit-params.sh ] && . /tmp/kit-params.sh
# install.bat used to write kit-params.sh with CRLF; strip any CR before using these values
COUNTRY="$(printf '%s' "${COUNTRY:-}" | tr -d '\r')"
MODEL="$(printf '%s' "${MODEL:-}" | tr -d '\r')"
echo "country selected: ${COUNTRY:-<none>} model: ${MODEL:-<auto>}"
HDB=/opt/usr/apps/org.tizen.homedatacontrol-service/data/data.db
echo "HDC db: $HDB $([ -f $HDB ] && echo present || echo MISSING)"
# Columns used by payload/sql/hdc_disclaimer.sql (33 positional values). We build the INSERT
# with explicit column names so a compatible table with a different column order still works,
# and we skip entirely if any required column is missing.
REQ_COLS="id disorder displayWindow version title intro details button1 button2 button3 button4 button5 button6 button7 button8 button9 button10 isAgreed isAgreementPut countryCode isOnlyNotice isVisibleAtPnP isVisibleAtMenu isVisibleAtHotel agreeDependency isCheckVoiceRec isCheckUHDRM isCheckUHD isPPused isReverse hasRevised subLink isForSmartHub"
COL_LIST="$(printf '%s' "$REQ_COLS" | tr ' ' ',')"
SQL_TRANSFORM="s/INSERT INTO table_home_data_disclaimer_info VALUES(/INSERT INTO table_home_data_disclaimer_info ($COL_LIST) VALUES(/"
TC_OK=0
FAIL=0
if [ -f "$HDB" ]; then
  DB_COLS="$(sqlite3 "$HDB" ".timeout 5000" "PRAGMA table_info(table_home_data_disclaimer_info);" 2>/dev/null | awk -F'|' 'NF >= 2 { print $2 }')"
  if [ -z "$DB_COLS" ]; then
    echo "T&C SKIPPED: table_home_data_disclaimer_info missing or unreadable in HDC db"
  else
    missing=""
    for c in $REQ_COLS; do
      printf '%s\n' "$DB_COLS" | grep -qxF "$c" || missing="$missing $c"
    done
    if [ -n "$missing" ]; then
      echo "T&C SKIPPED: required columns missing in table_home_data_disclaimer_info:$missing"
    else
      TC_OK=1
      cnt="$(sqlite3 "$HDB" ".timeout 5000" "select count(*) from table_home_data_disclaimer_info;" 2>/dev/null)"
      echo "existing T&C rows: ${cnt:-?}"
      if [ "${cnt:-0}" -gt 0 ]; then
        echo "T&C rows already exist in DB - NOT modified"
        sqlite3 "$HDB" ".timeout 5000" "select id||','||isAgreed||','||isAgreementPut||','||countryCode from table_home_data_disclaimer_info order by disorder;" 2>/dev/null
      elif [ -z "$COUNTRY" ]; then
        echo "T&C SKIPPED: no country selected (COUNTRY empty)"
        TC_OK=0
      elif ! save_backup "$HDB" hdc-data.db.orig replace; then
        echo "T&C BACKUP FAILED: could not save a valid backup of $HDB; database left unchanged"
        valid_backup hdc-data.db.orig && [ "$(db_state "$HDB")" = damaged ] && echo "The database is damaged, but its backup is good: run the undo with step 8 (T&C), then install again."
        TC_OK=0
        FAIL=1
      else
        insert_sql() { # writes a transaction with explicit column names; $1 = db path, reads SQL to stdout
          echo ".timeout 5000"
          echo ".bail on"
          echo "BEGIN;"
          sed -e "s/__COUNTRY__/$COUNTRY/g" -e "$SQL_TRANSFORM" /tmp/kit-payload/sql/hdc_disclaimer.sql
          echo "COMMIT;"
        }
        echo "T&C rows missing -> inserting (country=$COUNTRY)"
        # after a failed write the database can need its journal
        insert_sql "$HDB" | sqlite3 "$HDB" 2>/dev/null && rm -f /opt/usr/apps/org.tizen.homedatacontrol-service/data/data.db-journal
        n="$(sqlite3 "$HDB" ".timeout 5000" "select count(*) from table_home_data_disclaimer_info;" 2>/dev/null)"
        if [ "$n" = "5" ]; then
          echo "T&C rows inserted (5)"
        else
          # The HDC service can hold a shared SQLite lock while the TV runs. Fall back to writing a
          # copy of the DB and atomically renaming it over the original (the running service keeps
          # its old open file until the TV restarts or reopens the HDC database).
          echo "HDC db is busy (rows=$n after direct write) - inserting into a copy and renaming it"
          rm -f "$HDB.kitnew" "$HDB.kitnew-journal"
          n2=""
          if cp -a "$HDB" "$HDB.kitnew"; then
            sqlite3 "$HDB.kitnew" ".timeout 5000" "DELETE FROM table_home_data_disclaimer_info;" 2>/dev/null
            insert_sql "$HDB.kitnew" | sqlite3 "$HDB.kitnew" 2>&1
            n2="$(sqlite3 "$HDB.kitnew" ".timeout 5000" "select count(*) from table_home_data_disclaimer_info;" 2>/dev/null)"
          fi
          if [ "$n2" = "5" ] && place_db "$HDB" && hdc_patched "$HDB"; then
            echo "T&C rows inserted via rename (5); if Smart Hub still shows the old T&C screen, unplug the TV from the mains, wait 10 seconds and plug it in"
          else
            rm -f "$HDB.kitnew" "$HDB.kitnew-journal"
            echo "T&C DB INSERT FAILED: row count=${n2:-?} - left untouched"
            TC_OK=0
            FAIL=1
          fi
        fi
      fi
    fi
  fi
fi
if [ "$TC_OK" != "1" ]; then
  echo "T&C vconf NOT touched (database not compatible / not patched)"
  exit $FAIL
fi
if [ ! -x /usr/bin/vconftool ]; then
  echo "T&C vconf SKIPPED: /usr/bin/vconftool not present on this firmware"
  exit 0
fi
setv() {
  t="$1"; k="$2"; v="$3"
  [ -z "$v" ] && { echo "vconf skip (empty): $k"; return; }
  if [ "$(getv "$k")" = "$k,$t,$v" ]; then echo "vconf ok: $k = $v"
  elif [ "$SAVED" = 0 ]; then echo "vconf NOT set (no valid backup): $k"; FAIL=1
  elif set_vconf "$k" "$t,$v"; then echo "vconf set: $k = $v ($t)"
  else echo "vconf set FAILED: $k = $v ($t)"; FAIL=1; fi
}
SAVED=1
if ! valid_backup vconf-tc.orig; then
  VTMP=/tmp/rkit-vconf
  for k in $VCONF_TC_KEYS; do
    cur="$(getv "$k")"
    case "$cur" in "$k,"*) ;; *) cur= ;; esac # no value
    echo "$k|$cur"
  done > "$VTMP"
  if ! save_backup "$VTMP" vconf-tc.orig; then
    echo "T&C BACKUP FAILED: could not save the vconf values; vconf left unchanged"
    SAVED=0
    FAIL=1
  fi
  rm -f "$VTMP"
fi
if [ -z "$MODEL" ]; then
  MODEL="$(getv db/comss/modelid | cut -d, -f3)"
fi
setv string db/comss/countrycode "$COUNTRY"
setv int db/menu/smart_hub/homedatacontrol/defaultdisclaimeragree 1
if [ -n "$MODEL" ]; then
  setv string db/comss/modelid "$MODEL"
else
  echo "vconf skip: model id unknown (not overriding db/comss/modelid)"
fi
echo "vconf now: $(getv db/comss/modelid) | $(getv db/comss/countrycode) | $(getv db/menu/smart_hub/homedatacontrol/defaultdisclaimeragree)"
exit $FAIL
