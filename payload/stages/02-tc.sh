export PATH=/usr/bin:/bin:/usr/sbin:/sbin:$PATH
[ -f /tmp/kit-params.sh ] && . /tmp/kit-params.sh
# install.bat used to write kit-params.sh with CRLF; strip any CR before using these values
COUNTRY="$(printf '%s' "${COUNTRY:-}" | tr -d '\r')"
MODEL="$(printf '%s' "${MODEL:-}" | tr -d '\r')"
echo "country selected: ${COUNTRY:-<none>} model: ${MODEL:-<auto>}"
HDB=/opt/usr/apps/org.tizen.homedatacontrol-service/data/data.db
BK=/opt/backup/tv-root-kit
echo "HDC db: $HDB $([ -f $HDB ] && echo present || echo MISSING)"
# Columns used by payload/sql/hdc_disclaimer.sql (33 positional values). We build the INSERT
# with explicit column names so a compatible table with a different column order still works,
# and we skip entirely if any required column is missing.
REQ_COLS="id disorder displayWindow version title intro details button1 button2 button3 button4 button5 button6 button7 button8 button9 button10 isAgreed isAgreementPut countryCode isOnlyNotice isVisibleAtPnP isVisibleAtMenu isVisibleAtHotel agreeDependency isCheckVoiceRec isCheckUHDRM isCheckUHD isPPused isReverse hasRevised subLink isForSmartHub"
COL_LIST="$(printf '%s' "$REQ_COLS" | tr ' ' ',')"
SQL_TRANSFORM="s/INSERT INTO table_home_data_disclaimer_info VALUES(/INSERT INTO table_home_data_disclaimer_info ($COL_LIST) VALUES(/"
TC_OK=0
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
      else
        insert_sql() { # writes a transaction with explicit column names; $1 = db path, reads SQL to stdout
          echo ".timeout 5000"
          echo ".bail on"
          echo "BEGIN;"
          sed -e "s/__COUNTRY__/$COUNTRY/g" -e "$SQL_TRANSFORM" /tmp/kit-payload/sql/hdc_disclaimer.sql
          echo "COMMIT;"
        }
        echo "T&C rows missing -> inserting (country=$COUNTRY)"
        mkdir -p "$BK"
        [ -f "$BK/hdc-data.db.orig" ] || cp "$HDB" "$BK/hdc-data.db.orig"
        insert_sql "$HDB" | sqlite3 "$HDB" 2>/dev/null
        n="$(sqlite3 "$HDB" ".timeout 5000" "select count(*) from table_home_data_disclaimer_info;" 2>/dev/null)"
        if [ "$n" = "5" ]; then
          echo "T&C rows inserted (5)"
        else
          # The HDC service can hold a shared SQLite lock while the TV runs. Fall back to writing a
          # copy of the DB and atomically renaming it over the original (the running service keeps
          # its old open file until the TV restarts or reopens the HDC database).
          echo "HDC db is busy (rows=$n after direct write) - inserting into a copy and renaming it"
          rm -f "$HDB.kitnew"
          cp -a "$HDB" "$HDB.kitnew"
          sqlite3 "$HDB.kitnew" ".timeout 5000" "DELETE FROM table_home_data_disclaimer_info;" 2>/dev/null
          insert_sql "$HDB.kitnew" | sqlite3 "$HDB.kitnew" 2>&1
          rm -f "${HDB}.kitnew-journal"
          n2="$(sqlite3 "$HDB.kitnew" ".timeout 5000" "select count(*) from table_home_data_disclaimer_info;" 2>/dev/null)"
          if [ "$n2" = "5" ]; then
            rm -f "${HDB}-journal"
            mv "$HDB.kitnew" "$HDB"
            echo "T&C rows inserted via rename (5); restart the TV if Smart Hub still shows the old T&C screen"
          else
            rm -f "$HDB.kitnew"
            echo "T&C DB INSERT FAILED: row count=$n2 - left untouched"
            TC_OK=0
          fi
        fi
      fi
      rm -f /opt/usr/apps/org.tizen.homedatacontrol-service/data/data.db-journal
    fi
  fi
fi
if [ "$TC_OK" != "1" ]; then
  echo "T&C vconf NOT touched (database not compatible / not patched)"
  exit 0
fi
if [ ! -x /usr/bin/vconftool ]; then
  echo "T&C vconf SKIPPED: /usr/bin/vconftool not present on this firmware"
  exit 0
fi
getv() { /usr/bin/vconftool get "$1" 2>/dev/null | head -1; }
setv() {
  t="$1"; k="$2"; v="$3"
  [ -z "$v" ] && { echo "vconf skip (empty): $k"; return; }
  cur="$(getv "$k")"
  if [ "$cur" = "$k,$t,$v" ]; then echo "vconf ok: $k = $v"; else
    if /usr/bin/vconftool set -t "$t" -f "$k" "$v" >/dev/null 2>&1; then echo "vconf set: $k = $v ($t)"; else echo "vconf set FAILED: $k = $v ($t)"; fi; fi
}
if [ ! -f "$BK/vconf-tc.orig" ]; then
  mkdir -p "$BK"
  {
    echo "db/comss/modelid|$(getv db/comss/modelid)"
    echo "db/comss/countrycode|$(getv db/comss/countrycode)"
    echo "db/menu/smart_hub/homedatacontrol/defaultdisclaimeragree|$(getv db/menu/smart_hub/homedatacontrol/defaultdisclaimeragree)"
  } > "$BK/vconf-tc.orig"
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
