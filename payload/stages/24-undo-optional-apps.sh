export PATH=/usr/bin:/bin:/usr/sbin:/sbin:$PATH
FAIL=0
DB=/opt/dbspace/.webappservice.db
for spec in "StremioK01:StremioK01.StremioK" "Tzn24MedPl:Tzn24MedPl.Player" "InetSpd001:InetSpd001.TV"; do
  pkg="${spec%%:*}"; appid="${spec##*:}"
  if [ -d /opt/usr/apps/$pkg ]; then
    rm -f /opt/dbspace/.pkgmgr_parser.db-journal
    out="$(/usr/bin/wrt-installer -un "$pkg" 2>&1)"; rc=$?
    echo "$out" | tail -1
    rm -f /opt/dbspace/.pkgmgr_parser.db-journal
    if [ "$rc" != 0 ]; then
      echo "uninstall FAILED (rc=$rc): $appid - registration and icons kept"
      FAIL=1
      continue
    fi
  else
    echo "not installed: $appid"
  fi
  ok=1
  if [ -f "$DB" ]; then
    if out="$(sqlite3 "$DB" ".timeout 5000" "DELETE FROM widgetinfo WHERE id='$pkg';" 2>&1)"; then
      # after a failed write the database can need its journal
      rm -f /opt/dbspace/.webappservice.db-journal
    else
      # without the table there is no registration to delete
      case "$out" in *"no such table"*) ;; *) echo "registration delete FAILED: $appid: $out"; ok=0 ;; esac
    fi
  fi
  rm -rf /opt/down/webappservice/apps_icon/FirstScreen/$pkg /opt/down/webappservice/apps_icon/Panel/$pkg || { echo "icon delete FAILED: $appid"; ok=0; }
  if [ "$ok" = 1 ]; then echo "cleaned registration/icons: $appid"; else FAIL=1; fi
done
exit $FAIL
