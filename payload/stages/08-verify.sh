export PATH=/usr/bin:/bin:/usr/sbin:/sbin:$PATH
cnt() { [ -r "$1" ] || { echo 0; return; }; grep -c "$2" "$1" 2>/dev/null; return 0; }
# Count kit CApath links (plus the newcerts directory) not labelled "_". Each path is read with and
# without -L, because only one of the two shows the label of the link itself.
bad_labels() {
  command -v chsmack >/dev/null 2>&1 || { echo "unknown (chsmack missing)"; return 0; }
  [ -d /opt/certfix/ca/newcerts ] || { echo "unknown (newcerts missing)"; return 0; }
  bad=0
  for l in /opt/certfix/ca/newcerts /opt/etc/ssl/certs/*; do
    if [ "$l" != /opt/certfix/ca/newcerts ]; then
      [ -L "$l" ] || continue
      case "$(readlink "$l")" in /opt/certfix/ca/newcerts/*) ;; *) continue ;; esac
    fi
    case "$(chsmack "$l" 2>/dev/null)" in *' access="_"'*) ;; *) bad=$((bad+1)); continue ;; esac
    case "$(chsmack -L "$l" 2>/dev/null)" in *' access="_"'*) ;; *' access='*) bad=$((bad+1)) ;; esac
  done
  echo "$bad"
}
echo "id: $(id)"
echo "fingerprint: pub=$(cnt /usr/share/wrt-engine/fingerprint_list.xml 'FF:28:4A:58') partner=$(cnt /usr/share/wrt-engine/fingerprint_list.xml '4A:50:B0:B4')"
echo "kit roots: dev=$(cnt /usr/share/wrt-engine/fingerprint_list.xml '62:7D:A8:A0') partner=$(cnt /usr/share/wrt-engine/fingerprint_list.xml '69:98:CD:60') pems=$(ls /usr/share/cert-svc/certs/code-signing/tizen/kit_*.pem 2>/dev/null | wc -l)"
echo "ca.pem certs: $(cnt /usr/share/cert/ca.pem '^-----BEGIN CERTIFICATE-----')  ca-certificate.crt certs: $(cnt /opt/share/ca-certificates/ca-certificate.crt '^-----BEGIN CERTIFICATE-----')"
echo "CApath entries: $(ls /opt/etc/ssl/certs 2>/dev/null | wc -l)"
echo "CApath kit links/newcerts dir not labelled _: $(bad_labels) (0 expected)"
echo "partner root pem: $([ -f /usr/share/cert-svc/certs/code-signing/tizen/tizen_studio_root_partner.pem ] && echo present || echo MISSING)"
echo "parseinfo.sh: $([ -r /opt/etc/parseinfo.sh ] && head -1 /opt/etc/parseinfo.sh || echo MISSING)"
echo "boot-fix log: $([ -r /opt/certfix/boot-fix.log ] && tail -2 /opt/certfix/boot-fix.log | tr '\n' ' ' || echo MISSING)"
echo "pkgmgr journal: $([ -f /opt/dbspace/.pkgmgr_parser.db-journal ] && echo present || echo absent)"
echo "wascmd app count: $(/usr/bin/wascmd -l 2>/dev/null | grep -c app_id)"
echo "save_error_log state: $(for c in /proc/[0-9]*/comm; do [ "$(cat $c 2>/dev/null)" = save_error_log ] && { p=${c#/proc/}; p=${p%/comm}; awk '{print $3}' /proc/$p/stat; }; done)"
echo "panel patch: isDeepLink=$(cnt /opt/down/panels/apps/src/app.js isDeepLink) myappsRef=$(cnt /opt/down/panels/apps/src/distribution.min.js myapps)"
echo "firstscreen patch: DAO=$(cnt /usr/apps/org.volt.firstscreen/bin/src_original/models/DAO.js 'tv-fix suppressed') DIST=$(cnt /usr/apps/org.volt.firstscreen/bin/src_original/distribution.min.js 'tv-fix suppressed')"
echo "hdc rows: $(sqlite3 /opt/usr/apps/org.tizen.homedatacontrol-service/data/data.db 'select count(*) from table_home_data_disclaimer_info;' 2>/dev/null)"
echo "vconf: $(/usr/bin/vconftool get db/comss/modelid 2>/dev/null | head -1) / $(/usr/bin/vconftool get db/comss/countrycode 2>/dev/null | head -1)"
