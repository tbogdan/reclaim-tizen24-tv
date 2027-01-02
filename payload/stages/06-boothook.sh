export PATH=/usr/bin:/bin:/usr/sbin:/sbin:$PATH
P=/tmp/kit-payload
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
    echo "BOOT HOOK SKIPPED: /opt/etc/parseinfo.sh is missing or empty. Run the undo with the boot hook step to restore it from its backup, then install again."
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
  if ! known_parseinfo /opt/etc/parseinfo.sh; then
    GENERIC=1
    if { saved="$(orig_parseinfo)" && ! same_file "$saved" /opt/etc/parseinfo.sh; } || saved="$(longer_parseinfo)"; then
      echo "BOOT HOOK FAILED: /opt/etc/parseinfo.sh differs from the original that the kit saved ($saved); left unchanged. Do one of these on the TV, then install again."
      old="$(free_old "$(free_old "$saved")")" # the mv lines below use the first free name
      echo "  to use the saved original: [ ! -e $old ] && cp /opt/etc/parseinfo.sh $old && sync && cp $saved /opt/etc/parseinfo.sh"
      echo "    (the current file is kept as $old)"
      echo "  to keep the current file, run each of these:"
      if [ -e "$PI_COPY" ]; then
        new="$(free_old "$PI_COPY")"
        echo "    [ ! -e $new ] && mv $PI_COPY $new"
      fi
      if have_backup parseinfo.sh.orig; then
        new="$(free_old /opt/backup/tv-root-kit/parseinfo.sh.orig)"
        echo "    [ ! -e $new ] && mv /opt/backup/tv-root-kit/parseinfo.sh.orig $new"
      fi
      exit 1
    fi
    echo "boot hook: wrapping this firmware's /opt/etc/parseinfo.sh (md5 $cur_pi; original kept in /opt/certfix/parseinfo-orig.sh)"
  fi
fi

mkdir -p /opt/certfix
put_file "$P/certfix/boot-fix.sh" /opt/certfix/boot-fix.sh 755 || { echo "BOOT HOOK FAILED: could not copy boot-fix.sh to /opt/certfix; parseinfo.sh left unchanged"; exit 1; }

if [ "$cur_pi" != "$PI_NEW_MD5" ]; then
  keep=replace
  [ "$GENERIC" = 1 ] && keep=""
  keep_copy "$PI_COPY" parseinfo.sh.orig /opt/etc/parseinfo.sh &&
    put_file /opt/etc/parseinfo.sh "$PI_COPY" 755 || { echo "BOOT HOOK FAILED: could not save $PI_COPY; parseinfo.sh left unchanged"; exit 1; }
  save_backup /opt/etc/parseinfo.sh parseinfo.sh.orig $keep || { echo "BOOT HOOK FAILED: could not back up parseinfo.sh; left unchanged"; exit 1; }
  put_file "$P/parseinfo.sh" /opt/etc/parseinfo.sh 755 || { echo "BOOT HOOK FAILED: could not write /opt/etc/parseinfo.sh; left unchanged"; exit 1; }
  echo "parseinfo.sh replaced by awk wrapper (original backed up in /opt/backup/tv-root-kit/parseinfo.sh.orig and /opt/certfix/parseinfo-orig.sh)"
  /bin/systemctl start AT-HUB.service >/dev/null 2>&1
  sleep 1
  echo "boot-fix log tail:"; tail -3 /opt/certfix/boot-fix.log 2>/dev/null
else
  # the boot runs this copy
  if ! saved="$(orig_parseinfo)"; then
    echo "NOTE: parseinfo.sh is already the kit wrapper, but no valid copy of the original exists; the undo of the boot hook will need one"
  elif ! same_file "$saved" "$PI_COPY" && ! { keep_copy "$PI_COPY" parseinfo.sh.orig "$saved" && put_file "$saved" "$PI_COPY" 755; }; then
    echo "BOOT HOOK FAILED: could not write $PI_COPY"
    exit 1
  fi
  echo "parseinfo.sh already replaced (boot hook installed)"
  /bin/systemctl start AT-HUB.service >/dev/null 2>&1
  sleep 1
  echo "boot-fix log tail:"; tail -3 /opt/certfix/boot-fix.log 2>/dev/null
fi
# tail returns non-zero when there is no log yet; that is not a failure
exit 0
