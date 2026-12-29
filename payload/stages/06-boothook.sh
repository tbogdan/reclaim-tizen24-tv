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

if [ "$pay_pi" != "$PI_NEW_MD5" ]; then
  echo "BOOT HOOK SKIPPED: payload parseinfo.sh corrupted (md5 $pay_pi)"
  exit 0
fi
if [ ! -f "$P/certfix/boot-fix.sh" ]; then
  echo "BOOT HOOK SKIPPED: payload boot-fix.sh missing"
  exit 0
fi

GENERIC=0
if [ "$cur_pi" != "$PI_NEW_MD5" ]; then
  if [ ! -f /opt/etc/parseinfo.sh ] || [ ! -s /opt/etc/parseinfo.sh ]; then
    echo "BOOT HOOK SKIPPED: /opt/etc/parseinfo.sh missing/empty"
    exit 0
  fi
  first="$(head -1 /opt/etc/parseinfo.sh 2>/dev/null || true)"
  case "$first" in
    '#!'*) ;;
    *) echo "BOOT HOOK SKIPPED: /opt/etc/parseinfo.sh is not a script (does not start with #!); left untouched"; exit 0 ;;
  esac
  if printf '%s' "$first" | grep -q 'awk' || grep -q '/opt/certfix/parseinfo-orig.sh' /opt/etc/parseinfo.sh 2>/dev/null; then
    echo "BOOT HOOK SKIPPED: /opt/etc/parseinfo.sh already looks like an awk boot-hook wrapper (not ours); left untouched"
    exit 0
  fi
  if ! is_orig_md5 "$cur_pi"; then
    GENERIC=1
    echo "boot hook: wrapping this firmware's /opt/etc/parseinfo.sh (md5 $cur_pi; original kept in /opt/certfix/parseinfo-orig.sh)"
  fi
fi

mkdir -p /opt/certfix "$BK"
cp "$P/certfix/boot-fix.sh" /opt/certfix/boot-fix.sh
chown root:root /opt/certfix/boot-fix.sh 2>/dev/null
chmod 755 /opt/certfix/boot-fix.sh 2>/dev/null
chsmack -a _ /opt/certfix/boot-fix.sh 2>/dev/null

if [ "$cur_pi" != "$PI_NEW_MD5" ]; then
  if [ "$GENERIC" = "1" ]; then
    cp /opt/etc/parseinfo.sh /opt/certfix/parseinfo-orig.sh || { echo "BOOT HOOK SKIPPED: could not save /opt/certfix/parseinfo-orig.sh"; exit 0; }
    cp /opt/etc/parseinfo.sh "$BK/parseinfo.sh.orig" 2>/dev/null
    printf '%s\n' "$cur_pi" > "$BK/parseinfo.sh.orig.md5"
  elif [ -f "$P/certfix/parseinfo-orig.sh" ]; then
    cp "$P/certfix/parseinfo-orig.sh" /opt/certfix/parseinfo-orig.sh || { echo "BOOT HOOK SKIPPED: could not copy payload parseinfo-orig.sh"; exit 0; }
    if ! is_orig_md5 "$(md5of "$BK/parseinfo.sh.orig")"; then
      cp "$P/certfix/parseinfo-orig.sh" "$BK/parseinfo.sh.orig" 2>/dev/null
    fi
  else
    echo "BOOT HOOK SKIPPED: payload parseinfo-orig.sh missing"
    exit 0
  fi
  if [ ! -f /opt/certfix/parseinfo-orig.sh ] || [ ! -s /opt/certfix/parseinfo-orig.sh ]; then
    echo "BOOT HOOK SKIPPED: /opt/certfix/parseinfo-orig.sh missing/empty; original parseinfo.sh left unchanged"
    exit 0
  fi
  chown root:root /opt/certfix/parseinfo-orig.sh 2>/dev/null
  chmod 755 /opt/certfix/parseinfo-orig.sh 2>/dev/null
  chsmack -a _ /opt/certfix/parseinfo-orig.sh 2>/dev/null
  cp "$P/parseinfo.sh" /opt/etc/parseinfo.sh
  chmod 755 /opt/etc/parseinfo.sh; chown root:root /opt/etc/parseinfo.sh; chsmack -a _ /opt/etc/parseinfo.sh 2>/dev/null
  echo "parseinfo.sh replaced by awk wrapper (original backed up in /opt/backup/tv-root-kit/parseinfo.sh.orig and /opt/certfix/parseinfo-orig.sh)"
  /bin/systemctl start AT-HUB.service >/dev/null 2>&1
  sleep 1
  echo "boot-fix log tail:"; tail -3 /opt/certfix/boot-fix.log 2>/dev/null
else
  if [ ! -f /opt/certfix/parseinfo-orig.sh ] || [ ! -s /opt/certfix/parseinfo-orig.sh ]; then
    echo "NOTE: parseinfo.sh is already the kit wrapper but /opt/certfix/parseinfo-orig.sh is missing; undo will need /opt/backup/tv-root-kit/parseinfo.sh.orig"
  fi
  echo "parseinfo.sh already replaced (boot hook installed)"
  /bin/systemctl start AT-HUB.service >/dev/null 2>&1
  sleep 1
  echo "boot-fix log tail:"; tail -3 /opt/certfix/boot-fix.log 2>/dev/null
fi
