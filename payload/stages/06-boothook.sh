export PATH=/usr/bin:/bin:/usr/sbin:/sbin:$PATH
PI_ORIG_MD5=7c5a33dba5bed1513c92f625037bb8ac
PI_NEW_MD5=43c7c8242cfe63bc817841938fc3270f
P=/tmp/kit-payload
md5of() { md5sum "$1" 2>/dev/null | cut -d' ' -f1; }
cur_pi="$(md5of /opt/etc/parseinfo.sh)"
pay_pi="$(md5of $P/parseinfo.sh)"
mkdir -p /opt/backup/tv-root-kit
[ -f /opt/backup/tv-root-kit/parseinfo.sh.orig ] || cp /opt/etc/parseinfo.sh /opt/backup/tv-root-kit/parseinfo.sh.orig
if [ "$pay_pi" != "$PI_NEW_MD5" ]; then
  echo "BOOT HOOK SKIPPED: payload parseinfo.sh corrupted (md5 $pay_pi)"
elif [ "$cur_pi" = "$PI_ORIG_MD5" ]; then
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
