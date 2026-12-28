export PATH=/usr/bin:/bin:/usr/sbin:/sbin:$PATH
[ -f /tmp/kit-params.sh ] && . /tmp/kit-params.sh
COUNTRY="${COUNTRY:-}"
MODEL="${MODEL:-}"
echo "country selected: ${COUNTRY:-<none>} model: ${MODEL:-<auto>}"
HDB=/opt/usr/apps/org.tizen.homedatacontrol-service/data/data.db
echo "HDC db: $HDB $([ -f $HDB ] && echo present || echo MISSING)"
TC_OK=0
if [ -f "$HDB" ]; then
  sch="$(sqlite3 "$HDB" ".schema table_home_data_disclaimer_info" 2>/dev/null)"
  if ! printf '%s' "$sch" | grep -q isAgreementPut || ! printf '%s' "$sch" | grep -q countryCode; then
    echo "T&C SKIPPED: unexpected table schema in HDC db (this firmware differs from the tested one)"
  else
    TC_OK=1
    cnt="$(sqlite3 "$HDB" "select count(*) from table_home_data_disclaimer_info;" 2>/dev/null)"
    echo "existing T&C rows: ${cnt:-?}"
    if [ "${cnt:-0}" -gt 0 ]; then
      echo "T&C rows already exist in DB - NOT modified"
      sqlite3 "$HDB" "select id||','||isAgreed||','||isAgreementPut||','||countryCode from table_home_data_disclaimer_info order by disorder;" 2>/dev/null
    elif [ -z "$COUNTRY" ]; then
      echo "T&C SKIPPED: no country selected (COUNTRY empty)"
      TC_OK=0
    else
      echo "T&C rows missing -> inserting (country=$COUNTRY)"
      sed "s/__COUNTRY__/$COUNTRY/g" /tmp/kit-payload/sql/hdc_disclaimer.sql | sqlite3 "$HDB" && echo "T&C rows inserted (5)"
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
    /usr/bin/vconftool set -t "$t" "$k" "$v" >/dev/null 2>&1; echo "vconf set: $k = $v ($t)"; fi
}
if [ -z "$MODEL" ]; then
  MODEL="$(/usr/bin/vconftool get db/comss/modelid 2>/dev/null | head -1 | cut -d, -f3)"
fi
[ -z "$MODEL" ] && MODEL="16_HAWKM_FHD"
setv string db/comss/modelid "$MODEL"
setv string db/comss/countrycode "$COUNTRY"
setv int db/menu/smart_hub/homedatacontrol/defaultdisclaimeragree 1
echo "vconf now: $(getv db/comss/modelid) | $(getv db/comss/countrycode) | $(getv db/menu/smart_hub/homedatacontrol/defaultdisclaimeragree)"
