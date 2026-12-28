export PATH=/usr/bin:/bin:/usr/sbin:/sbin:$PATH
PI_ORIG_MD5=7c5a33dba5bed1513c92f625037bb8ac
PI_ORIG_ALT_MD5=7f8f4ae00c95e6e73d2e4c5fda72453f
PI_NEW_MD5=43c7c8242cfe63bc817841938fc3270f
BK=/opt/backup/tv-root-kit/parseinfo.sh.orig
md5of() { md5sum "$1" 2>/dev/null | cut -d' ' -f1; }
is_orig_md5() { [ "$1" = "$PI_ORIG_MD5" ] || [ "$1" = "$PI_ORIG_ALT_MD5" ]; }
cur="$(md5of /opt/etc/parseinfo.sh)"
if is_orig_md5 "$cur"; then
  echo "parseinfo.sh is already the original (md5 $cur)"
  exit 0
fi
SRC=""
if [ -f "$BK" ] && is_orig_md5 "$(md5of "$BK")"; then SRC="$BK"; fi
if [ -z "$SRC" ] && [ -f /opt/certfix/parseinfo-orig.sh ] && is_orig_md5 "$(md5of /opt/certfix/parseinfo-orig.sh)"; then SRC=/opt/certfix/parseinfo-orig.sh; fi
if [ -z "$SRC" ] && [ -f "$BK" ]; then
  echo "WARNING: backup $BK is not a known original (md5 $(md5of "$BK")) - ignored"
fi
if [ -z "$SRC" ]; then
  echo "BOOT HOOK UNDO SKIPPED: no original parseinfo.sh available (backup missing/invalid and /opt/certfix missing)"
  exit 0
fi
cat "$SRC" > /opt/etc/parseinfo.sh
chmod 755 /opt/etc/parseinfo.sh; chown root:root /opt/etc/parseinfo.sh; chsmack -a _ /opt/etc/parseinfo.sh 2>/dev/null
echo "parseinfo.sh restored from $SRC (md5 $(md5of /opt/etc/parseinfo.sh))"
