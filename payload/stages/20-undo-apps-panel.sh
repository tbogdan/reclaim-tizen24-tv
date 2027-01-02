export PATH=/usr/bin:/bin:/usr/sbin:/sbin:$PATH
SRC=/opt/down/panels/apps/src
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
        echo "APPS PANEL UNDO FAILED: could not write $D or put the old app.js back. Run this on the TV: mv -f $A.kitorig $A"
        return 1
      fi
    fi
  fi
  rm -f "$A.kitnew" "$D.kitnew" "$A.kitorig"
  echo "APPS PANEL UNDO FAILED: could not write $SRC; left unchanged"
  return 1
}
A="$SRC/app.js"; D="$SRC/distribution.min.js"
OA="$PANEL_ORIG/app.js"; OD="$PANEL_ORIG/distribution.min.js"; FROM="$PANEL_ORIG"
if [ ! -s "$OA" ] || [ ! -s "$OD" ] || panel_patched "$OA" || panel_patched "$OD"; then
  FROM="$BK backups"
  OA="$(backup_path panel-app.js.orig)" && OD="$(backup_path panel-distribution.min.js.orig)" || FROM=
fi
if { [ -n "$FROM" ] && same_file "$OA" "$A" && same_file "$OD" "$D"; } ||
   { [ "$(md5of "$A")" = "$ORIG_APP_MD5" ] && [ "$(md5of "$D")" = "$ORIG_DIST_MD5" ]; }; then
  echo "APPS PANEL UNDO SKIPPED: the panel files are already the original"
  exit 0
fi
if ! panel_patched "$A" && ! panel_patched "$D" &&
   { [ -L "$SRC" ] || { ! have_backup panel-app.js.orig && ! have_backup panel-distribution.min.js.orig; } ||
     { [ -z "$FROM" ] && ! may_replace "$A" panel-app.js.orig panel_patched && ! may_replace "$D" panel-distribution.min.js.orig panel_patched; }; }; then
  echo "APPS PANEL UNDO SKIPPED: the kit did not change the panel files"
  exit 0
fi
if [ -z "$FROM" ]; then
  echo "APPS PANEL UNDO FAILED: no factory files and no valid backup; left unchanged"
  unproven() { # $1 live file, $2 backup name
    may_replace "$1" "$2" panel_patched || return 0
    if ! copy="$(spare_backup "$2")"; then
      echo "  $1 is patched, not complete or missing, and no copy of it is left. Put the original file of this firmware back at this path, then run the undo again."
      return 0
    fi
    pre= fix=
    [ -d "$SRC" ] || pre="mkdir -p $SRC && "
    [ -e "$1" ] || fix=" && chmod 644 $1 && chsmack -a _ $1"
    echo "  $copy has no kit change, but the kit cannot confirm that it is complete. To use it, run this on the TV: ${pre}cp $copy $1$fix"
  }
  unproven "$A" panel-app.js.orig
  unproven "$D" panel-distribution.min.js.orig
  exit 1
fi
if [ "$FROM" != "$PANEL_ORIG" ]; then
  # the backups can be older than the panel files: keep a file that the kit did not change
  KEPT=0
  keep_newer() { # $1 live file, $2 backup name; true when the live file stays
    may_replace "$1" "$2" panel_patched && return 1
    KEPT=$((KEPT+1))
    same_as_backup "$2" "$1" && return 0
    echo "NOTE: the kit did not change $1, so it is left as it is. An older original is in $BK/$2"
  }
  if keep_newer "$A" panel-app.js.orig; then OA="$A"; fi
  if keep_newer "$D" panel-distribution.min.js.orig; then OD="$D"; fi
  if [ "$KEPT" = 2 ]; then
    echo "APPS PANEL UNDO SKIPPED: the kit did not change the panel files"
    exit 0
  fi
fi
mkdir -p "$SRC"
if ! keep_copy "$A" panel-app.js.orig "$OA" || ! keep_copy "$D" panel-distribution.min.js.orig "$OD"; then
  echo "APPS PANEL UNDO FAILED: could not save a copy of the current panel files; left unchanged"
  exit 1
fi
write_panel "$OA" "$OD" || exit 1
if ! same_file "$OA" "$SRC/app.js" || ! same_file "$OD" "$SRC/distribution.min.js"; then
  echo "APPS PANEL UNDO FAILED: the files in $SRC are not the original ones"
  exit 1
fi
echo "APPS PANEL RESTORED from $FROM"
echo "APPS PANEL UNDO DONE (app md5=$(md5of "$SRC/app.js") dist md5=$(md5of "$SRC/distribution.min.js"))"
