export PATH=/usr/bin:/bin:/usr/sbin:/sbin:$PATH
for spec in "StremioK01:StremioK01.StremioK" "Tzn24MedPl:Tzn24MedPl.Player" "InetSpd001:InetSpd001.TV"; do
  pkg="${spec%%:*}"; appid="${spec##*:}"
  if [ -d /opt/usr/apps/$pkg ]; then
    rm -f /opt/dbspace/.pkgmgr_parser.db-journal
    /usr/bin/wrt-installer -un "$pkg" 2>&1 | tail -1
    rm -f /opt/dbspace/.pkgmgr_parser.db-journal
  else
    echo "not installed: $appid"
  fi
  sqlite3 /opt/dbspace/.webappservice.db ".timeout 5000" "DELETE FROM widgetinfo WHERE id='$pkg';" 2>/dev/null
  rm -f /opt/dbspace/.webappservice.db-journal
  rm -rf /opt/down/webappservice/apps_icon/FirstScreen/$pkg /opt/down/webappservice/apps_icon/Panel/$pkg
  echo "cleaned registration/icons: $appid"
done
