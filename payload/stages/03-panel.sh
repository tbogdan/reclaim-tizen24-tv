export PATH=/usr/bin:/bin:/usr/sbin:/sbin:$PATH
SRC=/opt/down/panels/apps/src
ORIG=/usr/apps/org.volt.apps/src_original

# General widgetinfo re-enable: clears the WAS "is_need_reset" flag on EVERY row that has it set.
# Apps preinstalled after a factory reset (e.g. Netflix/YouTube) are filtered out by WAS while
# is_need_reset=1; this query has no per-app IDs, so it works for any app set/firmware schema that
# has the widgetinfo table and the is_need_reset column. is_hidden is deliberately NOT touched:
# that is a separate intentional-hide flag (system/ad/stub or user-hidden apps).
reenable_widgetinfo() {
  DB=/opt/dbspace/.webappservice.db
  if [ ! -f "$DB" ]; then echo "widgetinfo reenable skipped: $DB missing"; return 0; fi
  if ! sqlite3 "$DB" ".timeout 5000" "PRAGMA table_info(widgetinfo);" 2>/dev/null | awk -F'|' '$2=="is_need_reset"{f=1} END{exit !f}'; then
    echo "widgetinfo reenable skipped: table/column is_need_reset missing"
    return 0
  fi
  if out="$(sqlite3 "$DB" ".timeout 5000" "UPDATE widgetinfo SET is_need_reset=0 WHERE is_need_reset=1; SELECT changes();" 2>/dev/null)" && [ -n "$out" ]; then
    rm -f /opt/dbspace/.webappservice.db-journal # only now: after a failed write the database can need it
    n="$(printf '%s\n' "$out" | tail -n 1 | tr -d '\r ')"
    echo "widgetinfo reenable done: is_need_reset=0 for ${n:-?} row(s) (general query, all matching apps)"
  else
    echo "WIDGETINFO REENABLE FAILED: could not update $DB (not compatible or locked). Run the installer again."
    return 1
  fi
}

# Choose the unpatched source: factory original if present, otherwise current src copy.
SRC_APP=""; SRC_DIST=""
if [ -f "$ORIG/app.js" ] && [ -f "$ORIG/distribution.min.js" ]; then
  SRC_APP="$ORIG/app.js"; SRC_DIST="$ORIG/distribution.min.js"
elif [ -f "$SRC/app.js" ] && [ -f "$SRC/distribution.min.js" ]; then
  SRC_APP="$SRC/app.js"; SRC_DIST="$SRC/distribution.min.js"
else
  echo "PANEL PATCH SKIPPED: panel files not found (neither $ORIG nor $SRC has app.js/distribution.min.js)"
  reenable_widgetinfo
  exit $?
fi
cur_app="$(md5of "$SRC_APP")"; cur_dist="$(md5of "$SRC_DIST")"
pay_app="$(md5of /tmp/kit-payload/panel/app.js)"; pay_dist="$(md5of /tmp/kit-payload/panel/distribution.min.js)"

NEW_APP=""; NEW_DIST=""; PATCH_KIND=""
if [ "$cur_app" = "$ORIG_APP_MD5" ] && [ "$cur_dist" = "$ORIG_DIST_MD5" ]; then
  if [ "$pay_app" = "$PATCH_APP_MD5" ] && [ "$pay_dist" = "$PATCH_DIST_MD5" ]; then
    PATCH_KIND=known
    NEW_APP=/tmp/kit-payload/panel/app.js
    NEW_DIST=/tmp/kit-payload/panel/distribution.min.js
  else
    echo "PANEL PATCH SKIPPED: payload files are corrupted (md5 mismatch)"
    reenable_widgetinfo
    exit $?
  fi
else
  # Another firmware: try the same targeted, line-based patches on its own files only.
  TMPD=/tmp/kit-panel
  rm -rf "$TMPD"; mkdir -p "$TMPD"
  cat > "$TMPD/app.awk" <<'AWKEOF'
BEGIN { c_start=0; c_load=0; c_deep=0 }
{
  line=$0
  if (line ~ /^[ \t]*var startView[ \t]*=/) {
    if (line !~ /myapps/) {
      match(line, /^[ \t]*/); ind=substr(line, 1, RLENGTH)
      print ind "var startView = \"myapps\";"
      c_start++; next
    }
    print line; next
  }
  if (line ~ /if \(true === loadingPopup\.createFlag\)/) {
    match(line, /^[ \t]*/); ind=substr(line, 1, RLENGTH)
    print ind "if (false && true === loadingPopup.createFlag) {"
    c_load++; next
  }
  if (line ~ /^[ \t]*startApp\(true\);[ \t\r]*$/) {
    match(line, /^[ \t]*/); ind=substr(line, 1, RLENGTH)
    print ind "Volt.isDeepLink = true;"
    print ind "try { startApp(true); } catch (eSA) { Volt.log(\"[app.js] startApp exception: \" + eSA); }"
    c_deep++; next
  }
  print line
}
END { print c_start, c_load, c_deep > counts }
AWKEOF
  cat > "$TMPD/dist.awk" <<'AWKEOF'
BEGIN { inMenu=0; inShow=0; prev=""; c_fail=0; c_sync=0; c_hdr=0; c_menu=0; c_focus=0 }
{
  line=$0
  if (line ~ /showFailRestHeaderPopup:[ \t]*function[ \t]*\(errCode\)[ \t]*\{/ && line !~ /return;/) {
    sub(/\{/, "{ return;", line); c_fail++
  }
  if (line !~ /return false/ && line ~ /isNeedSync:[ \t]*function[ \t]*\(\)[ \t]*\{/) {
    sub(/\{/, "{ return false;", line); c_sync++
  }
  if (line ~ /MSGBOX_TYPE_SET_HEADER_FAIL/ && line ~ /showMessage/ && line ~ /\);[ \t\r]*$/) {
    match(line, /^[ \t]*/); ind=substr(line, 1, RLENGTH)
    print ind "/* kit: suppressed SET_HEADER_FAIL popup */;"
    c_hdr++; prev=line; next
  }
  if (line ~ /menuChanged:[ \t]*function/) inMenu=1
  if (inMenu && line ~ /Backbone\.history\.navigate\(sRoute,/) {
    if (prev !~ /sRoute === 'whatsnew'/) {
      match(line, /^[ \t]*/); ind=substr(line, 1, RLENGTH)
      print ind "try { if (sRoute === 'whatsnew') { sRoute = 'myapps'; } } catch (dbgE) {}"
      c_menu++
    }
    inMenu=0
  }
  if (line ~ /Volt\.log\('\[MyAppsView\] show'\);/) inShow=1
  print line
  if (inShow && line ~ /^[ \t]*this\.renderContent\(\);[ \t\r]*$/) {
    if (focus_done == 0) {
      match(line, /^[ \t]*/); ind=substr(line, 1, RLENGTH)
      print ind "if (this.gridListView && this.gridListView.widget) {"
      print ind "    try {"
      print ind "        this.gridListView.widget.custom = { focusable: true };"
      print ind "        this.gridListView.widget.setFocusItemIndex(0, 0);"
      print ind "        if (this.gridListView.gridListControl) {"
      print ind "            this.gridListView.gridListControl.enableFocus();"
      print ind "            this.gridListView.gridListControl.setFocus();"
      print ind "        }"
      print ind "        if (typeof this.gridListView.onFocus === 'function') {"
      print ind "            this.gridListView.onFocus();"
      print ind "        }"
      print ind "        Volt.Nav.focus(this.gridListView.widget);"
      print ind "    } catch (e) { Volt.log('[MyAppsView] focus patch err ' + e); }"
      print ind "}"
      c_focus++
    }
    inShow=0
  }
  prev=line
}
END { print c_fail, c_sync, c_hdr, c_menu, c_focus > counts }
AWKEOF
  FOCUS_DONE=0
  if grep -q 'MyAppsView. focus patch err' "$SRC_DIST" 2>/dev/null; then FOCUS_DONE=1; fi
  awk -v counts="$TMPD/app.count" -f "$TMPD/app.awk" "$SRC_APP" > "$TMPD/app.js"
  awk -v counts="$TMPD/dist.count" -v focus_done="$FOCUS_DONE" -f "$TMPD/dist.awk" "$SRC_DIST" > "$TMPD/distribution.min.js"
  set -- $(cat "$TMPD/app.count" 2>/dev/null)
  a_start="${1:-0}"; a_load="${2:-0}"; a_deep="${3:-0}"
  set -- $(cat "$TMPD/dist.count" 2>/dev/null)
  d_fail="${1:-0}"; d_sync="${2:-0}"; d_hdr="${3:-0}"; d_menu="${4:-0}"; d_focus="${5:-0}"
  total=$(( ${a_start:-0} + ${a_load:-0} + ${a_deep:-0} + ${d_fail:-0} + ${d_sync:-0} + ${d_hdr:-0} + ${d_menu:-0} + ${d_focus:-0} ))
  if [ "$total" -eq 0 ]; then
    dm_app=$(grep -c 'isDeepLink' "$SRC_APP" 2>/dev/null || true)
    dm_dist=$(grep -c 'myapps' "$SRC_DIST" 2>/dev/null || true)
    rm -rf "$TMPD"
    echo "PANEL PATCH SKIPPED: no known panel patterns matched (app md5=$cur_app dist md5=$cur_dist; isDeepLink=$dm_app myapps=$dm_dist)"
    reenable_widgetinfo
    exit $?
  fi
  if [ ! -s "$TMPD/app.js" ] || [ ! -s "$TMPD/distribution.min.js" ]; then
    rm -rf "$TMPD"
    echo "PANEL PATCH SKIPPED: generic patch produced an empty file"
    reenable_widgetinfo
    exit $?
  fi
  PATCH_KIND=generic
  NEW_APP="$TMPD/app.js"
  NEW_DIST="$TMPD/distribution.min.js"
  echo "panel: generic targeted patch matched (app startView=$a_start loadGate=$a_load deepLink=$a_deep; dist popup=$d_fail sync=$d_sync headerFail=$d_hdr menuRedirect=$d_menu focus=$d_focus)"
fi

# Keep the original panel files for undo. A valid backup is replaced only by an unpatched file from the
# panel folder: that file is newer than the backup.
save_panel() { # $1 file, $2 backup name
  mode=
  case "$1" in "$SRC"/*) panel_patched "$1" || mode=replace ;; esac
  save_backup "$1" "$2" $mode && return 0
  valid_backup "$2" && cut_live "$1" "$2" && echo "$1 is not complete, but its backup is good: run the undo with step 7 (Apps panel), then install again."
  return 1
}
if ! save_panel "$SRC_APP" panel-app.js.orig || ! save_panel "$SRC_DIST" panel-distribution.min.js.orig; then
  echo "APPS PANEL PATCH FAILED: could not save a valid backup of the original panel files; left unchanged"
  exit 1
fi
# Ensure SRC is a real directory with a copy of ORIG (the original may be a symlink target).
FROM="$ORIG"; [ -d "$ORIG" ] || FROM="$SRC/."
if [ -L "$SRC" ] || [ ! -d "$SRC" ]; then
  mkdir -p "$(dirname "$SRC")"
  rm -rf "$SRC.kitnew"
  if ! cp -a "$FROM" "$SRC.kitnew" || ! sync || ! rm -f "$SRC"; then
    rm -rf "$SRC.kitnew"
    echo "APPS PANEL PATCH FAILED: could not prepare $SRC"
    exit 1
  fi
  if ! mv "$SRC.kitnew" "$SRC"; then
    echo "APPS PANEL PATCH FAILED: could not put the new folder in place. Run this on the TV, then install again: mv $SRC.kitnew $SRC"
    exit 1
  fi
fi
write_panel() { # $1 new app.js, $2 new distribution.min.js; when this fails, both old files stay
  A="$SRC/app.js"; D="$SRC/distribution.min.js"
  rm -f "$A.kitorig"
  if cp "$1" "$A.kitnew" && [ "$(md5of "$A.kitnew")" = "$(md5of "$1")" ] &&
     cp "$2" "$D.kitnew" && [ "$(md5of "$D.kitnew")" = "$(md5of "$2")" ] &&
     { [ ! -e "$A" ] || ln "$A" "$A.kitorig"; }; then
    chmod 755 "$A.kitnew"; chmod 644 "$D.kitnew"
    chown root:root "$A.kitnew" "$D.kitnew"
    chsmack -a _ "$A.kitnew" "$D.kitnew" 2>/dev/null
    sync
    if mv -f "$A.kitnew" "$A"; then
      if mv -f "$D.kitnew" "$D"; then rm -f "$A.kitorig"; sync; return 0; fi
      if [ ! -e "$A.kitorig" ]; then
        rm -f "$A"
      elif ! mv -f "$A.kitorig" "$A"; then
        rm -f "$D.kitnew"
        echo "APPS PANEL PATCH FAILED: could not write $D or put the old app.js back. Run this on the TV: mv -f $A.kitorig $A"
        return 1
      fi
    fi
  fi
  rm -f "$A.kitnew" "$D.kitnew" "$A.kitorig"
  echo "APPS PANEL PATCH FAILED: could not write $SRC; left unchanged"
  return 1
}
if ! keep_copy "$SRC/app.js" panel-app.js.orig "$NEW_APP" || ! keep_copy "$SRC/distribution.min.js" panel-distribution.min.js.orig "$NEW_DIST"; then
  echo "APPS PANEL PATCH FAILED: could not save a copy of the current panel files; left unchanged"
  exit 1
fi
write_panel "$NEW_APP" "$NEW_DIST" || exit 1
if ! same_file "$NEW_APP" "$SRC/app.js" || ! same_file "$NEW_DIST" "$SRC/distribution.min.js"; then
  echo "APPS PANEL PATCH FAILED: the files in $SRC are not the new ones"
  exit 1
fi
echo "panel patched ($PATCH_KIND): isDeepLink=$(grep -c isDeepLink "$SRC/app.js") myappsRef=$(grep -c myapps "$SRC/distribution.min.js")"
reenable_widgetinfo; rc=$?
if [ "$PATCH_KIND" = "generic" ]; then rm -rf /tmp/kit-panel; fi
exit $rc
