export PATH=/usr/bin:/bin:/usr/sbin:/sbin:$PATH
SRC=/opt/down/panels/apps/src
ORIG=/usr/apps/org.volt.apps/src_original
PATCH_APP_MD5=a09dae414c8a2c571da4b4bcaf3be21f
PATCH_DIST_MD5=827d85e8a0170088f57a1cddf0069672
cur_app=$(md5sum "$SRC/app.js" 2>/dev/null | cut -d' ' -f1)
cur_dist=$(md5sum "$SRC/distribution.min.js" 2>/dev/null | cut -d' ' -f1)
if [ "$cur_app" != "$PATCH_APP_MD5" ] || [ "$cur_dist" != "$PATCH_DIST_MD5" ]; then
  echo "APPS PANEL UNDO SKIPPED: patched files not found with the expected MD5 (app=$cur_app dist=$cur_dist)"
  exit 0
fi
if [ ! -f "$ORIG/app.js" ] || [ ! -f "$ORIG/distribution.min.js" ]; then
  echo "APPS PANEL UNDO SKIPPED: originals missing in $ORIG"
  exit 0
fi
cp "$ORIG/app.js" "$SRC/app.js"
cp "$ORIG/distribution.min.js" "$SRC/distribution.min.js"
chmod 755 "$SRC/app.js"; chmod 644 "$SRC/distribution.min.js"
chown root:root "$SRC/app.js" "$SRC/distribution.min.js"
chsmack -a _ "$SRC/app.js" "$SRC/distribution.min.js" 2>/dev/null
echo "APPS PANEL RESTORED from $ORIG (app md5=$(md5sum "$SRC/app.js" | cut -d' ' -f1))"
