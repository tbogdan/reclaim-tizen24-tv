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
AU_KEY=db/menu/support/softwareupdate/autoupdate
AU_BAK=/opt/backup/tv-root-kit/vconf-autoupdate.orig
if [ -x /usr/bin/vconftool ] && [ -f "$AU_BAK" ]; then
  au_val="$(awk -F, 'NR==1{print $3}' "$AU_BAK" 2>/dev/null | tr -d ' \t\r\n')"
  case "$au_val" in
    [0-9]*) /usr/bin/vconftool set -t int -f "$AU_KEY" "$au_val" && echo "restored $AU_KEY=$au_val" ;;
    *) echo "autoupdate restore skipped: no numeric value in $AU_BAK" ;;
  esac
fi
PI_ORIG_MD5=7c5a33dba5bed1513c92f625037bb8ac
PI_ORIG_ALT_MD5=7f8f4ae00c95e6e73d2e4c5fda72453f
PI_NEW_MD5=43c7c8242cfe63bc817841938fc3270f
BK=/opt/backup/tv-root-kit/parseinfo.sh.orig
BKM="$BK.md5"
md5of() { md5sum "$1" 2>/dev/null | cut -d' ' -f1; }
is_orig_md5() { [ "$1" = "$PI_ORIG_MD5" ] || [ "$1" = "$PI_ORIG_ALT_MD5" ]; }
cur="$(md5of /opt/etc/parseinfo.sh)"
if is_orig_md5 "$cur"; then
  echo "parseinfo.sh is already the original (md5 $cur)"
  exit 0
fi
if [ "$cur" != "$PI_NEW_MD5" ]; then
  echo "BOOT HOOK UNDO SKIPPED: current parseinfo.sh is not the kit wrapper (md5 $cur); left untouched"
  exit 0
fi
SRC=""
if [ -f "$BK" ]; then
  bm="$(md5of "$BK")"
  if [ -f "$BKM" ]; then
    rec="$(tr -d ' \t\r\n' < "$BKM" 2>/dev/null)"
    if [ -n "$rec" ] && [ "$bm" = "$rec" ] && [ "$bm" != "$PI_NEW_MD5" ]; then
      SRC="$BK"
    else
      echo "WARNING: backup $BK does not match $BKM ($bm != $rec) - ignored"
    fi
  elif is_orig_md5 "$bm" || [ "$bm" != "$PI_NEW_MD5" ]; then
    SRC="$BK"
  fi
fi
if [ -z "$SRC" ] && [ -f /opt/certfix/parseinfo-orig.sh ]; then
  pm="$(md5of /opt/certfix/parseinfo-orig.sh)"
  if [ -n "$pm" ] && [ "$pm" != "$PI_NEW_MD5" ] && [ -s /opt/certfix/parseinfo-orig.sh ]; then
    SRC=/opt/certfix/parseinfo-orig.sh
  fi
fi
if [ -z "$SRC" ]; then
  echo "BOOT HOOK UNDO SKIPPED: no valid original parseinfo.sh backup available"
  exit 0
fi
cat "$SRC" > /opt/etc/parseinfo.sh
chmod 755 /opt/etc/parseinfo.sh; chown root:root /opt/etc/parseinfo.sh; chsmack -a _ /opt/etc/parseinfo.sh 2>/dev/null
echo "parseinfo.sh restored from $SRC (md5 $(md5of /opt/etc/parseinfo.sh))"
