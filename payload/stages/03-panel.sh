export PATH=/usr/bin:/bin:/usr/sbin:/sbin:$PATH
# md5 checksums from the TESTED firmware (T-HKMFKDEUC-1260.1). Do not edit the TV files if they differ.
ORIG_APP_MD5=9cf612658bf62f91ad0f33a140cb6b53
ORIG_DIST_MD5=d536c2ae4f4518d10b07ac398fa18539
PATCH_APP_MD5=a09dae414c8a2c571da4b4bcaf3be21f
PATCH_DIST_MD5=827d85e8a0170088f57a1cddf0069672
SRC=/opt/down/panels/apps/src
ORIG=/usr/apps/org.volt.apps/src_original
cur_app=$(md5sum "$ORIG/app.js" 2>/dev/null | cut -d' ' -f1)
cur_dist=$(md5sum "$ORIG/distribution.min.js" 2>/dev/null | cut -d' ' -f1)
pay_app=$(md5sum /tmp/kit-payload/panel/app.js 2>/dev/null | cut -d' ' -f1)
pay_dist=$(md5sum /tmp/kit-payload/panel/distribution.min.js 2>/dev/null | cut -d' ' -f1)
if [ "$cur_app" != "$ORIG_APP_MD5" ] || [ "$cur_dist" != "$ORIG_DIST_MD5" ]; then
  echo "PANEL PATCH SKIPPED: original panel files differ from the tested firmware"
  echo "  app.js md5=$cur_app (expected $ORIG_APP_MD5)"
  echo "  distribution.min.js md5=$cur_dist (expected $ORIG_DIST_MD5)"
elif [ "$pay_app" != "$PATCH_APP_MD5" ] || [ "$pay_dist" != "$PATCH_DIST_MD5" ]; then
  echo "PANEL PATCH SKIPPED: payload files are corrupted (md5 mismatch)"
else
  if [ -L "$SRC" ]; then echo "panel src is symlink -> copy real dir"; rm -f "$SRC"; cp -a "$ORIG" "$SRC"; fi
  if [ ! -d "$SRC" ]; then mkdir -p "$(dirname "$SRC")"; cp -a "$ORIG" "$SRC"; fi
  cp /tmp/kit-payload/panel/app.js "$SRC/app.js"
  cp /tmp/kit-payload/panel/distribution.min.js "$SRC/distribution.min.js"
  chmod 755 "$SRC/app.js"; chmod 644 "$SRC/distribution.min.js"
  chown root:root "$SRC/app.js" "$SRC/distribution.min.js"
  chsmack -a _ "$SRC/app.js" "$SRC/distribution.min.js"
  echo "panel patched: isDeepLink=$(grep -c isDeepLink "$SRC/app.js") myappsRef=$(grep -c myapps "$SRC/distribution.min.js")"
  if sqlite3 /opt/dbspace/.webappservice.db ".timeout 5000" "UPDATE widgetinfo SET is_need_reset=0 WHERE is_need_reset=1;" 2>/dev/null; then
    echo "widgetinfo is_need_reset=0 done"
  else
    echo "widgetinfo is_need_reset: skipped (webappservice.db not compatible)"
  fi
  rm -f /opt/dbspace/.webappservice.db-journal
fi
