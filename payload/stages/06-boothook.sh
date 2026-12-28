export PATH=/usr/bin:/bin:/usr/sbin:/sbin:$PATH
PI_ORIG_MD5=7c5a33dba5bed1513c92f625037bb8ac
PI_ORIG_ALT_MD5=7f8f4ae00c95e6e73d2e4c5fda72453f
PI_NEW_MD5=43c7c8242cfe63bc817841938fc3270f
P=/tmp/kit-payload
BK=/opt/backup/tv-root-kit
md5of() { md5sum "$1" 2>/dev/null | cut -d' ' -f1; }
is_orig_md5() { [ "$1" = "$PI_ORIG_MD5" ] || [ "$1" = "$PI_ORIG_ALT_MD5" ]; }
cur_pi="$(md5of /opt/etc/parseinfo.sh)"
pay_pi="$(md5of $P/parseinfo.sh)"
mkdir -p "$BK"
# keep a real original parseinfo.sh in the backup; never accept a previous wrapper as the original
if ! is_orig_md5 "$(md5of "$BK/parseinfo.sh.orig")"; then
  if is_orig_md5 "$cur_pi"; then
    cat /opt/etc/parseinfo.sh > "$BK/parseinfo.sh.orig"
  elif is_orig_md5 "$(md5of "$P/certfix/parseinfo-orig.sh")"; then
    cat "$P/certfix/parseinfo-orig.sh" > "$BK/parseinfo.sh.orig"
  fi
fi
if [ "$pay_pi" != "$PI_NEW_MD5" ]; then
  echo "BOOT HOOK SKIPPED: payload parseinfo.sh corrupted (md5 $pay_pi)"
elif is_orig_md5 "$cur_pi"; then
  cp "$P/parseinfo.sh" /opt/etc/parseinfo.sh
  chmod 755 /opt/etc/parseinfo.sh; chown root:root /opt/etc/parseinfo.sh; chsmack -a _ /opt/etc/parseinfo.sh 2>/dev/null
  echo "parseinfo.sh replaced by awk wrapper (original backed up in /opt/backup/tv-root-kit/parseinfo.sh.orig)"
  /bin/systemctl start AT-HUB.service >/dev/null 2>&1
  sleep 1
  echo "boot-fix log tail:"; tail -3 /opt/certfix/boot-fix.log 2>/dev/null
elif [ "$cur_pi" = "$PI_NEW_MD5" ]; then
  echo "parseinfo.sh already replaced (boot hook installed)"
  /bin/systemctl start AT-HUB.service >/dev/null 2>&1
  sleep 1
  echo "boot-fix log tail:"; tail -3 /opt/certfix/boot-fix.log 2>/dev/null
else
  echo "BOOT HOOK SKIPPED: /opt/etc/parseinfo.sh differs from the tested firmware (md5 $cur_pi); automatic re-apply at boot not installed"
fi
