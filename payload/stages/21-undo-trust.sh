export PATH=/usr/bin:/bin:/usr/sbin:/sbin:$PATH
P=/tmp/kit-payload
FAIL=0
for t in "$TIZEN_REAL" "$FPL_REAL" "$PEM_REAL"; do
  if is_mounted "$t"; then
    if ! unmount_all "$t"; then
      echo "TRUST UNDO FAILED: could not unmount $t; the files in /opt/certfix were kept. Restart the TV, then run the trust undo again"
      exit 1
    fi
    echo "unmounted $t"
  fi
done
O=ca-certificate.crt.orig
B=ca-certificate.crt.before-kit
CUR="$(md5of "$CA_BUNDLE")"
STATE="$(ca_state)"
FROM=
case "$STATE" in
  merged|has-kit-certs) ORDER="$B" ;; # this bundle came from before-kit, and .orig does not hold its own certificates
  cut-before-kit) ORDER="$B $O" ;;
  *) ORDER="$O $B" ;;
esac
if [ "$STATE" = original ]; then
  echo "ca-certificate.crt: already the original (md5 $CUR)"
elif [ "$STATE" = other ]; then
  echo "ca-certificate.crt: not changed by the kit - left as is (md5 $CUR)"
elif [ "$STATE" = missing ] && ! have_backup "$O" && ! have_backup "$B"; then
  echo "ca-certificate.crt: missing, and the kit saved no backup - left as is"
elif [ "$STATE" = unknown ]; then
  echo "CA BUNDLE UNDO FAILED: there is no kit bundle to compare $CA_BUNDLE with; left as is. Run the undo again from the PC, with step 6 (Trust store + CA update)."
  FAIL=1
else
  for x in $ORDER; do
    [ -z "$FROM" ] && valid_backup "$x" && FROM="$x"
  done
  if [ -z "$FROM" ]; then
    echo "CA BUNDLE UNDO FAILED: $CA_BUNDLE is missing, not complete or changed by the kit, and there is no valid backup; left as is (the CA update is add-only, old roots stay). Put the original file of this firmware back at this path, then run the undo again. For firmware T-HKMFKDEUC-1260.1 it is the first 4839 lines of payload/certfix/ca-certificate.crt in the kit."
    if [ "$STATE" = kit ]; then
      new="$(free_old "$CA_BUNDLE")"
      echo "  On that firmware, run this on the TV: awk 'NR<=4839' $CA_BUNDLE > $new && chmod 644 $new && chsmack -a _ $new && mv -f $new $CA_BUNDLE"
    fi
    FAIL=1
  elif { [ "$STATE" != has-kit-certs ] || keep_copy "$CA_BUNDLE" "$FROM"; } && restore_backup "$FROM" "$CA_BUNDLE" 644; then
    echo "ca-certificate.crt restored from $FROM (md5 $(md5of "$CA_BUNDLE"))"
  else
    echo "CA BUNDLE UNDO FAILED: could not restore $CA_BUNDLE from $FROM; the current bundle and the backup were kept. Run the undo again."
    FAIL=1
  fi
fi
LIST=/opt/certfix/newcerts-links.txt
[ -f "$LIST" ] || LIST="$P/certfix/newcerts-links.txt"
n=0
if [ -d /opt/etc/ssl/certs ] && [ -f "$LIST" ]; then
  while read -r name; do
    [ -z "$name" ] && continue
    link="/opt/etc/ssl/certs/$name"
    if [ -L "$link" ]; then
      tgt="$(readlink "$link")"
      case "$tgt" in
        /opt/certfix/ca/newcerts/*)
          if rm -f "$link"; then n=$((n+1)); else echo "TRUST UNDO FAILED: could not remove $link"; FAIL=1; fi ;;
      esac
    fi
  done < "$LIST"
fi
echo "CApath symlinks removed: $n"
FS_IN_USE=0
for t in "$DAO" "$DIST"; do
  is_mounted "$t" && FS_IN_USE=1
done
IN_USE=0
hook_in_use && IN_USE=1
LEFT="$(certfix_left backup)"
if [ "$IN_USE" = 1 ] || [ -n "$LEFT" ] || [ "$FAIL" = 1 ]; then
  # The boot hook runs parseinfo-orig.sh and boot-fix.sh from this folder at every boot, and a later
  # undo needs ca-certificate.crt to check the backup and newcerts-links.txt to find the links. Remove only the trust files, so the boot hook
  # does not mount them again.
  if ! rm -rf /opt/certfix/tizen /opt/certfix/ca /opt/certfix/fingerprint_list.xml \
     /opt/certfix/remount.txt /opt/certfix/.ca.pem.kitnew /opt/certfix/.fingerprint_list.new ||
     { [ "$FAIL" = 0 ] && ! rm -f /opt/certfix/ca-certificate.crt /opt/certfix/newcerts-links.txt; }; then
    echo "TRUST UNDO FAILED: could not remove the trust files from /opt/certfix"
    FAIL=1
  elif [ "$IN_USE" = 1 ]; then
    echo "NOTE: removed the trust files, but kept /opt/certfix: the boot hook in /opt/etc/parseinfo.sh still needs it. To remove the folder, undo the boot hook, then run the trust undo again."
  elif [ -n "$LEFT" ]; then
    echo "NOTE: removed the trust files, but kept /opt/certfix: no other file holds the content of the files below. To delete them, run these commands on the TV, then run the trust undo again."
    for f in $LEFT; do echo "  rm $f"; done
  else
    echo "NOTE: removed the trust files, but kept /opt/certfix: a step above failed, and the next trust undo needs it"
  fi
elif [ "$FS_IN_USE" = 1 ]; then
  echo "WARNING: firstscreen is still bind-mounted from /opt/certfix - undo firstscreen first; /opt/certfix kept"
elif [ -d /opt/certfix ]; then
  if rm -rf /opt/certfix; then
    echo "removed /opt/certfix"
  else
    echo "TRUST UNDO FAILED: could not remove /opt/certfix"
    FAIL=1
  fi
fi
if [ "$FAIL" = 0 ]; then state=done; else state="not complete"; fi
echo "trust undo $state: fingerprint_list=$(md5of /usr/share/wrt-engine/fingerprint_list.xml) ca.pem=$(md5of /usr/share/cert/ca.pem)"
exit $FAIL
