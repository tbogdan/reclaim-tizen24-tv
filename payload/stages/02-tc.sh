export PATH=/usr/bin:/bin:/usr/sbin:/sbin:$PATH
[ -f /tmp/kit-params.sh ] && . /tmp/kit-params.sh
# install.bat used to write kit-params.sh with CRLF; strip any CR before using these values
COUNTRY="$(printf '%s' "${COUNTRY:-}" | tr -d '\r')"
MODEL="$(printf '%s' "${MODEL:-}" | tr -d '\r')"
echo "country selected: ${COUNTRY:-<none>} model: ${MODEL:-<auto>}"
HDB=/opt/usr/apps/org.tizen.homedatacontrol-service/data/data.db
BK=/opt/backup/tv-root-kit
echo "HDC db: $HDB $([ -f $HDB ] && echo present || echo MISSING)"
TC_OK=0
if [ -f "$HDB" ]; then
  sch="$(sqlite3 "$HDB" ".timeout 5000" ".schema table_home_data_disclaimer_info" 2>/dev/null)"
  if ! printf '%s' "$sch" | grep -q isAgreementPut || ! printf '%s' "$sch" | grep -q countryCode; then
    echo "T&C SKIPPED: unexpected table schema in HDC db (this firmware differs from the tested one)"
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
      echo "T&C rows missing -> inserting (country=$COUNTRY)"
      mkdir -p "$BK"
      [ -f "$BK/hdc-data.db.orig" ] || cp "$HDB" "$BK/hdc-data.db.orig"
      { echo ".timeout 5000"; sed "s/__COUNTRY__/$COUNTRY/g" /tmp/kit-payload/sql/hdc_disclaimer.sql; } | sqlite3 "$HDB" 2>/dev/null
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
        { echo ".timeout 5000"; sed "s/__COUNTRY__/$COUNTRY/g" /tmp/kit-payload/sql/hdc_disclaimer.sql; } | sqlite3 "$HDB.kitnew" 2>&1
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
if [ "$TC_OK" != "1" ]; then
  echo "T&C vconf NOT touched (database not compatible / not patched)"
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
  MODEL="$(/usr/bin/vconftool get db/comss/modelid 2>/dev/null | head -1 | cut -d, -f3)"
fi
[ -z "$MODEL" ] && MODEL="16_HAWKM_FHD"
setv string db/comss/modelid "$MODEL"
setv string db/comss/countrycode "$COUNTRY"
setv int db/menu/smart_hub/homedatacontrol/defaultdisclaimeragree 1
echo "vconf now: $(getv db/comss/modelid) | $(getv db/comss/countrycode) | $(getv db/menu/smart_hub/homedatacontrol/defaultdisclaimeragree)"
