export PATH=/usr/bin:/bin:/usr/sbin:/sbin:$PATH
for p in /proc/[0-9]*; do
  c="$(tr '\0' ' ' 2>/dev/null < "$p/cmdline")"
  case "$c" in *"/opt/certfix/debloat-watch.sh"*)
    kill -9 "${p#/proc/}" 2>/dev/null && echo "stopped debloat watcher pid ${p#/proc/}"
    ;;
  esac
done
# restore automatic-software-update vconf to its pre-kit value (boot-fix forced autoupdate=0).
# Removing the boot hook below stops the per-boot re-apply; restore the saved value here once.
FAIL=0
if [ -x /usr/bin/vconftool ]; then
  if valid_backup vconf-autoupdate.orig; then
    au_val="$(saved_vconf vconf-autoupdate.orig "$AU_KEY")"
    if set_vconf "$AU_KEY" "$au_val"; then
      echo "restored $AU_KEY=${au_val#*,}"
    else
      echo "AUTO-UPDATE UNDO FAILED: could not set $AU_KEY=${au_val#*,}. Run the undo again."
      FAIL=1
    fi
  elif have_backup vconf-autoupdate.orig && ! getv "$AU_KEY" | grep -q "^$AU_KEY,int,[1-9]"; then
    echo "AUTO-UPDATE UNDO FAILED: the saved value of automatic software update is damaged, so the kit cannot restore it. Turn it on in the TV menu (Support > Software Update > Auto Update), then run the undo again. To leave it off, run this on the TV first: rm /opt/backup/tv-root-kit/vconf-autoupdate.orig"
    FAIL=1
  fi
fi
if known_parseinfo /opt/etc/parseinfo.sh; then
  echo "parseinfo.sh is already the original (md5 $(md5of /opt/etc/parseinfo.sh))"
  exit $FAIL
fi
SRC="$(orig_parseinfo)"
if [ -s /opt/etc/parseinfo.sh ] && ! is_hook /opt/etc/parseinfo.sh && ! cut_hook; then
  echo "BOOT HOOK UNDO SKIPPED: current parseinfo.sh is not the kit wrapper (md5 $(md5of /opt/etc/parseinfo.sh)); left untouched"
  exit $FAIL
fi
if [ -z "$SRC" ]; then
  echo "BOOT HOOK UNDO FAILED: parseinfo.sh is the kit wrapper, not complete or missing, and there is no valid copy of the original; left unchanged. Put the original file of this firmware back at /opt/etc/parseinfo.sh, then run the undo again. For firmware T-HKMFKDEUC-1260.1 it is payload/certfix/parseinfo-orig.sh in the kit."
  if copy="$(spare_parseinfo)"; then
    fix=
    [ -e /opt/etc/parseinfo.sh ] || fix=" && chmod 755 /opt/etc/parseinfo.sh && chsmack -a _ /opt/etc/parseinfo.sh"
    echo "  $copy has no kit change, but the kit cannot confirm that it is complete. To use it, run this on the TV: cp $copy /opt/etc/parseinfo.sh$fix"
  fi
  exit 1
fi
if put_file "$SRC" /opt/etc/parseinfo.sh 755; then
  echo "parseinfo.sh restored from $SRC (md5 $(md5of /opt/etc/parseinfo.sh))"
  exit $FAIL
fi
echo "BOOT HOOK UNDO FAILED: could not write /opt/etc/parseinfo.sh; left unchanged. Run the undo again."
exit 1
