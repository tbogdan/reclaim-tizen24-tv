export PATH=/usr/bin:/bin:/usr/sbin:/sbin:$PATH
SRC=/opt/down/panels/apps/src
ORIG=/usr/apps/org.volt.apps/src_original
BK=/opt/backup/tv-root-kit
PATCH_APP_MD5=a09dae414c8a2c571da4b4bcaf3be21f
PATCH_DIST_MD5=827d85e8a0170088f57a1cddf0069672
md5of() { md5sum "$1" 2>/dev/null | cut -d' ' -f1; }
RESTORE=0
if [ -f "$SRC/app.js" ] && [ -f "$SRC/distribution.min.js" ] && \
   [ "$(md5of "$SRC/app.js")" = "$PATCH_APP_MD5" ] && [ "$(md5of "$SRC/distribution.min.js")" = "$PATCH_DIST_MD5" ]; then
  if [ -f "$ORIG/app.js" ] && [ -f "$ORIG/distribution.min.js" ]; then
    cp "$ORIG/app.js" "$SRC/app.js"
    cp "$ORIG/distribution.min.js" "$SRC/distribution.min.js"
    RESTORE=1
    echo "APPS PANEL RESTORED from $ORIG"
  fi
fi
if [ "$RESTORE" = "0" ] && [ -f "$BK/panel-app.js.orig" ] && [ -f "$BK/panel-distribution.min.js.orig" ]; then
  BA="$BK/panel-app.js.orig"; BD="$BK/panel-distribution.min.js.orig"
  OK=1
  if [ -f "$BA.md5" ]; then [ "$(md5of "$BA")" = "$(tr -d ' \t\r\n' < "$BA.md5" 2>/dev/null)" ] || OK=0; fi
  if [ -f "$BD.md5" ]; then [ "$(md5of "$BD")" = "$(tr -d ' \t\r\n' < "$BD.md5" 2>/dev/null)" ] || OK=0; fi
  if [ "$OK" = "1" ] && [ -d "$SRC" ] && ! [ -L "$SRC" ]; then
    cp "$BA" "$SRC/app.js"
    cp "$BD" "$SRC/distribution.min.js"
    chmod 755 "$SRC/app.js"; chmod 644 "$SRC/distribution.min.js"
    chown root:root "$SRC/app.js" "$SRC/distribution.min.js"
    chsmack -a _ "$SRC/app.js" "$SRC/distribution.min.js" 2>/dev/null
    RESTORE=1
    echo "APPS PANEL RESTORED from $BK backups"
  fi
fi
if [ "$RESTORE" = "0" ]; then
  echo "APPS PANEL UNDO SKIPPED: patched files not found with expected MD5 and no valid backup"
  exit 0
fi
echo "APPS PANEL UNDO DONE (app md5=$(md5of "$SRC/app.js") dist md5=$(md5of "$SRC/distribution.min.js"))"
