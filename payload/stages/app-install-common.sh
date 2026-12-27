export PATH=/usr/bin:/bin:/usr/sbin:/sbin:$PATH
# Shared app install body for stages 10/11/12. The installer appends this file after the PKG/APPID line
# of the selected stage and pushes the result as ONE script to the TV (no extra source on the TV).
rm -f /opt/dbspace/.pkgmgr_parser.db-journal
OUT=$(/usr/bin/wrt-installer -i /tmp/kit-app.wgt 2>&1)
RC=$?
printf '%s\n' "$OUT" | tail -2
rm -f /opt/dbspace/.pkgmgr_parser.db-journal
echo "WRT_RC=$RC"
if printf '%s\n' "$OUT" | grep -q "installation was successful"; then
  DUID="$(/usr/bin/vconftool get db/comss/hwduid 2>/dev/null | head -1 | cut -d, -f3)"
  [ -z "$DUID" ] && DUID="$(tr -cd 'A-Za-z0-9' < /opt/var/kdb/db/comss/hwduid 2>/dev/null)"
  echo "DUID read from TV: ${DUID:-<empty>}"
  if sed "s/__DUID__/$DUID/g" /tmp/kit-app.sql | sqlite3 /opt/dbspace/.webappservice.db; then
    echo "webappservice.db registration OK for $APPID"
  else
    echo "WARNING: webappservice.db registration FAILED for $APPID (sqlite3 rc=$?); app installed but may not show in panel"
  fi
  rm -f /opt/dbspace/.webappservice.db-journal
  ICON=/opt/usr/apps/$PKG/shared/res/$APPID.png
  for sub in FirstScreen Panel; do
    mkdir -p /opt/down/webappservice/apps_icon/$sub/$PKG
    chown app:app /opt/down/webappservice/apps_icon/$sub/$PKG
    chsmack -a org.tizen.webappservice /opt/down/webappservice/apps_icon/$sub/$PKG
  done
  for n in 250x250 167x94 217x122; do
    cp "$ICON" /opt/down/webappservice/apps_icon/FirstScreen/$PKG/$n.png
    chown app:app /opt/down/webappservice/apps_icon/FirstScreen/$PKG/$n.png
    chsmack -a org.tizen.webappservice /opt/down/webappservice/apps_icon/FirstScreen/$PKG/$n.png
  done
  cp "$ICON" /opt/down/webappservice/apps_icon/Panel/$PKG/298x298.png
  chown app:app /opt/down/webappservice/apps_icon/Panel/$PKG/298x298.png
  chsmack -a org.tizen.webappservice /opt/down/webappservice/apps_icon/Panel/$PKG/298x298.png
  echo "app $APPID installed + registered"
else
  echo "INSTALL FAILED for $APPID"
  echo "HINT 1: if the TV says invalid certification / no author certificates, the certificate trust step (04-trust) was not applied on the TV."
  echo "HINT 2: if an older copy is installed with a different author certificate, remove it first: /usr/bin/wrt-installer -un $PKG  (its settings are lost), then install again."
fi
