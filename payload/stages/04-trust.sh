export PATH=/usr/bin:/bin:/usr/sbin:/sbin:$PATH
# md5 checksums from the TESTED firmware (T-HKMFKDEUC-1260.1)
FPL_ORIG_MD5=ddb7aec105f0fead54235c2a69ddf814
FPL_PREV_MD5=dead4dd571785385321874a9e08ad4b7
FPL_NEW_MD5=b2f5efcbdb0bd792bf74dc304d57fe1a
CA_PEM_ORIG_MD5=2e8daa7a98e2f9005c9a5f1bb0850f36
CA_PEM_ORIG2_MD5=d7b6d8bd52a4491ba459e4c9f2a29a0d
CA_PEM_NEW_MD5=69ea6a87afba5abe55fd23726f3494a9
P=/tmp/kit-payload
FAIL=0
bind_once() { [ -e "$1" ] && [ -e "$2" ] || { echo "bind SKIPPED (missing source/target): $1 -> $2"; return 0; }; is_mounted "$2" || mount --bind "$1" "$2" || { echo "TRUST STORE FAILED: could not mount $1 over $2"; FAIL=1; return 1; }; }
# The boot hook mounts /opt/certfix/ca/ca.pem when it exists, so it may only stay there when this
# stage mounts it. A file that is mounted now is left alone.
drop_ca_pem() { is_mounted /usr/share/cert/ca.pem || rm -f /opt/certfix/ca/ca.pem; }
TMPP=/opt/certfix/.ca.pem.kitnew
place_ca_pem() { # rename the finished $TMPP to /opt/certfix/ca/ca.pem
  chown root:root "$TMPP" 2>/dev/null; chmod 644 "$TMPP" 2>/dev/null; chsmack -a _ "$TMPP" 2>/dev/null
  sync
  mv -f "$TMPP" /opt/certfix/ca/ca.pem && sync
}
kit_copy_failed() { # $1 what could not be copied
  # the boot hook mounts these when they exist; remove partial copies that are not mounted now
  drop_ca_pem
  is_mounted /usr/share/cert-svc/certs/code-signing/tizen || rm -rf /opt/certfix/tizen
  is_mounted /usr/share/wrt-engine/fingerprint_list.xml || rm -f /opt/certfix/fingerprint_list.xml
  echo "TRUST STORE FAILED: could not copy $1 to /opt/certfix. Run the installer again before you unplug the TV from the mains."
  exit 1
}
# Number of distinct certificates in $1. The kit bundle has duplicates, and merge_pem skips them.
distinct_certs() {
  awk '{ gsub(/[[:space:]]/, "") }
  /^-----BEGINCERTIFICATE-----$/ { inblk=1; body=""; next }
  /^-----ENDCERTIFICATE-----$/ { if (inblk && !(body in seen)) { seen[body]=1; n++ }; inblk=0; next }
  inblk { body=body $0 }
  END { print n+0 }' "$1"
}

# ---- evaluate compatibility BEFORE touching anything ----
CUR_FPL="$(md5of /usr/share/wrt-engine/fingerprint_list.xml)"
PAY_FPL="$(md5of $P/certfix/fingerprint_list.xml)"
FPL_OK=0
FPL_DEV='62:7D:A8:A0:3C:E9:50:6E:AE:E8:8B:3B:C1:7B:4F:C3:AD:0D:42:CC'
FPL_PUB='FF:28:4A:58:FD:AC:63:D5:10:98:00:33:47:43:5C:23:63:43:3C:F0'
FPL_PRT='4A:50:B0:B4:37:5B:62:D8:BA:36:26:13:02:98:8E:70:BB:EF:58:BC'
FPL_KIT='69:98:CD:60:02:65:78:1A:17:C7:0B:F4:06:DB:04:01:00:4D:72:3A'
mkdir -p /opt/certfix
if is_mounted /usr/share/wrt-engine/fingerprint_list.xml; then
  if grep -q "$FPL_DEV" /usr/share/wrt-engine/fingerprint_list.xml 2>/dev/null \
     && grep -q "$FPL_KIT" /usr/share/wrt-engine/fingerprint_list.xml 2>/dev/null; then
    # the boot hook needs the file in /opt/certfix; when it is gone, copy it back from the mount
    if [ -f /opt/certfix/fingerprint_list.xml ]; then
      FPL_OK=1
    elif cp /usr/share/wrt-engine/fingerprint_list.xml /opt/certfix/.fingerprint_list.new \
       && [ "$(md5of /opt/certfix/.fingerprint_list.new)" = "$CUR_FPL" ] \
       && mv -f /opt/certfix/.fingerprint_list.new /opt/certfix/fingerprint_list.xml; then
      chown root:root /opt/certfix/fingerprint_list.xml 2>/dev/null
      chmod 644 /opt/certfix/fingerprint_list.xml 2>/dev/null
      FPL_OK=1
    else
      rm -f /opt/certfix/.fingerprint_list.new
      echo "FINGERPRINT LIST FAILED: could not write /opt/certfix/fingerprint_list.xml"
      FAIL=1
    fi
    [ "$FPL_OK" != 1 ] || echo "fingerprint_list: already mounted with the kit roots (md5 $CUR_FPL)"
  else
    echo "FINGERPRINT LIST SKIPPED: /usr/share/wrt-engine/fingerprint_list.xml is bind-mounted with unexpected content (md5 $CUR_FPL)"
  fi
elif [ "$CUR_FPL" = "$FPL_ORIG_MD5" ] || [ "$CUR_FPL" = "$FPL_PREV_MD5" ] || [ "$CUR_FPL" = "$FPL_NEW_MD5" ]; then
  if [ "$PAY_FPL" = "$FPL_NEW_MD5" ]; then
    if put_file "$P/certfix/fingerprint_list.xml" /opt/certfix/fingerprint_list.xml 644; then
      FPL_OK=1
      echo "fingerprint_list: recognized (md5 $CUR_FPL)"
    else
      echo "FINGERPRINT LIST FAILED: could not copy it to /opt/certfix"
      FAIL=1
    fi
  else
    echo "FINGERPRINT LIST SKIPPED: payload fingerprint_list.xml corrupted (md5 $PAY_FPL)"
  fi
elif [ -f /usr/share/wrt-engine/fingerprint_list.xml ]; then
  # Other firmware: keep its own entries and add only the missing kit/Tizen Studio root
  # fingerprints (add-only; never replace the existing file).
  TMPF=/opt/certfix/.fingerprint_list.new
  rm -f "$TMPF"
  awk \
    -v fdev="$FPL_DEV" -v fpub="$FPL_PUB" -v fprt="$FPL_PRT" -v fkit="$FPL_KIT" '
    function add(fp, comment) {
      print "        <FingerprintSHA1>" fp "</FingerprintSHA1><!-- " comment " -->"
      added++
    }
    BEGIN { added=0; opens=0; closes=0; cur=""; hasroot=0; ddev=0; dpub=0; dprt=0; sdev=0; spub=0; sprt=0; skit=0 }
    {
      line=$0
      if (index(line, "<CertificateSet") > 0) hasroot=1
      if (line ~ /<CertificateDomain/ && index(line, "name=\"") > 0) {
        dom=line; sub(/^.*name="/, "", dom); sub(/".*$/, "", dom); cur=dom; opens++
      } else if (index(line, "</CertificateDomain>") > 0) {
        closes++
        if (cur == "tizen-developer") {
          ddev=1
          if (!sdev) { add(fdev, "kit_dev_root.pem"); sdev=1 }
        } else if (cur == "tizen-public") {
          dpub=1
          if (!spub) { add(fpub, "tizen_studio_root_public.pem"); spub=1 }
        } else if (cur == "tizen-partner") {
          dprt=1
          if (!sprt) { add(fprt, "tizen_studio_root_partner.pem"); sprt=1 }
          if (!skit) { add(fkit, "kit_partner_root.pem"); skit=1 }
        }
        cur=""
      } else if (cur == "tizen-developer" && index(line, fdev) > 0) { sdev=1 }
      else if (cur == "tizen-public" && index(line, fpub) > 0) { spub=1 }
      else if (cur == "tizen-partner" && index(line, fprt) > 0) { sprt=1 }
      else if (cur == "tizen-partner" && index(line, fkit) > 0) { skit=1 }
      print line
    }
    END {
      if (!hasroot || opens == 0 || opens != closes || !ddev || !dpub || !dprt) exit 2
      if (added == 0) exit 3
    }' /usr/share/wrt-engine/fingerprint_list.xml > "$TMPF"
  rc=$?
  if [ "$rc" -eq 0 ] || [ "$rc" -eq 3 ]; then
    if grep -q "$FPL_DEV" "$TMPF" && grep -q "$FPL_PUB" "$TMPF" \
       && grep -q "$FPL_PRT" "$TMPF" && grep -q "$FPL_KIT" "$TMPF"; then
      if ! mv -f "$TMPF" /opt/certfix/fingerprint_list.xml; then
        rm -f "$TMPF"
        echo "FINGERPRINT LIST FAILED: could not write /opt/certfix/fingerprint_list.xml"
        FAIL=1
      else
        chown root:root /opt/certfix/fingerprint_list.xml 2>/dev/null
        chmod 644 /opt/certfix/fingerprint_list.xml 2>/dev/null
        FPL_OK=1
      fi
      if [ "$FPL_OK" != 1 ]; then
        :
      elif [ "$rc" -eq 3 ]; then
        echo "fingerprint_list: kit/Tizen Studio roots already present (md5 $CUR_FPL)"
      else
        echo "fingerprint_list: added missing kit/Tizen Studio roots to existing file (old md5 $CUR_FPL, new md5 $(md5of /opt/certfix/fingerprint_list.xml))"
      fi
    else
      rm -f "$TMPF"
      echo "FINGERPRINT LIST FAILED: the merged file is damaged; left unchanged"
      FAIL=1
    fi
  else
    rm -f "$TMPF"
    echo "FINGERPRINT LIST SKIPPED: existing /usr/share/wrt-engine/fingerprint_list.xml does not have the expected XML structure (md5 $CUR_FPL, awk rc=$rc)"
  fi
else
  echo "FINGERPRINT LIST SKIPPED: /usr/share/wrt-engine/fingerprint_list.xml missing"
fi

# ---- copy certfix payload that belongs to the trust/CA fix (firstscreen is a separate step) ----
# ca.pem is not copied here: the last part of this stage writes it only when it can be mounted
mkdir -p /opt/certfix/ca
chmod 755 /opt/certfix/ca 2>/dev/null
TIZEN_KIT=/opt/certfix/tizen
# The folder behind this mount is gone: unmount it, so the firmware roots can be read again below.
if is_mounted "$TIZEN_REAL" && [ ! -d "$TIZEN_KIT" ]; then
  unmount_all "$TIZEN_REAL" || {
    echo "TRUST STORE FAILED: could not unmount the old $TIZEN_REAL"
    FAIL=1
  }
fi
cp -a "$P/certfix/tizen" /opt/certfix/ 2>/dev/null && cp -a "$P/certfix/ca/newcerts" /opt/certfix/ca/ 2>/dev/null || kit_copy_failed "the kit files"
for f in ca-certificate.crt newcerts-links.txt remount.txt; do
  put_file "$P/certfix/$f" "/opt/certfix/$f" 644 2>/dev/null || kit_copy_failed "$f"
done
if [ "$FPL_OK" != "1" ]; then
  rm -f /opt/certfix/fingerprint_list.xml
  # boot-fix.sh mounts this folder when it exists
  is_mounted "$TIZEN_REAL" || rm -rf /opt/certfix/tizen
fi
# Keep any existing firmware-specific trust roots: add them to our bind directory if they are not in the payload.
if [ -d "$TIZEN_REAL" ] && [ -d "$TIZEN_KIT" ] && ! is_mounted "$TIZEN_REAL"; then
  for f in "$TIZEN_REAL"/*; do
    [ -f "$f" ] || continue
    b=${f##*/}
    if [ ! -e "$TIZEN_KIT/$b" ]; then
      cp "$f" "$TIZEN_KIT/$b" 2>/dev/null || kit_copy_failed "the firmware root $b"
      chown root:root "$TIZEN_KIT/$b" 2>/dev/null; chmod 644 "$TIZEN_KIT/$b" 2>/dev/null
    fi
  done
fi
chsmack -a _ /opt/certfix /opt/certfix/tizen /opt/certfix/ca /opt/certfix/ca/newcerts 2>/dev/null
chsmack -a _ /opt/certfix/tizen/* /opt/certfix/ca/newcerts/* /opt/certfix/fingerprint_list.xml 2>/dev/null

sync
BUNDLE_BACKUP_FAILED=0
if [ "$(md5of "$CA_BUNDLE")" = "$CA_BUNDLE_ORIG_MD5" ] && ! save_backup "$CA_BUNDLE" ca-certificate.crt.orig; then
  echo "CA BUNDLE FAILED: could not save a valid backup of ca-certificate.crt; left unchanged"
  BUNDLE_BACKUP_FAILED=1
  FAIL=1
fi
if [ -s /opt/dbspace/.webappservice.db ] && ! save_backup /opt/dbspace/.webappservice.db webappservice.db.orig; then
  echo "BACKUP FAILED: could not save a valid backup of webappservice.db"
  FAIL=1
fi

# ---- CA stores update (add-only: the old roots stay) ----
# Why: the TV image is old; sites/apps using newer or rotated root CAs fail TLS (HTTPS errors in the
# browser and inside apps). We add the current roots to the OS store and to the web-engine bundle.
# Where:
#   /opt/share/ca-certificates/ca-certificate.crt  OS/gnutls CA bundle (192 -> 276 certs)
#   /opt/etc/ssl/certs/                            CApath dir (+84 symlinks -> /opt/certfix/ca/newcerts)
#   /usr/share/cert/ca.pem                         web-engine bundle, bind mount (273 -> 335 certs)
echo "CA update (add-only; old roots stay): OS bundle + CApath (/opt/etc/ssl/certs) + web-engine bundle (/usr/share/cert/ca.pem)"
BUNDLE="$CA_BUNDLE"
TMPM=/opt/share/ca-certificates/.ca-certificate.crt.kitnew
place_bundle() { # rename the finished $TMPM over the bundle; on failure the bundle stays as it was
  chown root:root "$TMPM" 2>/dev/null; chmod 644 "$TMPM" 2>/dev/null; chsmack -a _ "$TMPM" 2>/dev/null
  new="$(md5of "$TMPM")"
  sync
  mv -f "$TMPM" "$BUNDLE" && sync && [ "$(md5of "$BUNDLE")" = "$new" ]
}
CUR_BUNDLE="$(md5of "$BUNDLE")"
PAY_BUNDLE="$(md5of $P/certfix/ca-certificate.crt)"
if [ "$PAY_BUNDLE" = "$CA_BUNDLE_NEW_MD5" ]; then
  if [ "$CUR_BUNDLE" = "$CA_BUNDLE_NEW_MD5" ]; then
    echo "ca-certificate.crt: already the updated bundle"
  elif [ "$(ca_state)" = cut-before-kit ]; then
    echo "CA BUNDLE FAILED: $BUNDLE is not complete; left unchanged. First run the undo with step 6 (Trust store + CA update), then install again."
    FAIL=1
  elif [ "$CUR_BUNDLE" = "$CA_BUNDLE_ORIG_MD5" ] || cut_copy "$BUNDLE" "$P/certfix/ca-certificate.crt"; then
    # a cut kit bundle loses nothing here, because the whole one starts with the same content
    if [ "$CUR_BUNDLE" != "$CA_BUNDLE_ORIG_MD5" ] && ! valid_backup ca-certificate.crt.orig; then
      # the kit bundle starts with the original of the tested firmware
      OLD=/tmp/rkit-ca-orig
      awk 'NR<=4839' "$P/certfix/ca-certificate.crt" > "$OLD"
      if ! cut_copy "$OLD" "$BUNDLE"; then
        # a shorter file can come from other firmware
        valid_backup ca-certificate.crt.before-kit || echo "NOTE: $BUNDLE was not complete, so the original bundle could not be saved"
      elif ! save_backup "$OLD" ca-certificate.crt.orig; then
        echo "CA BUNDLE FAILED: could not save a valid backup of ca-certificate.crt; left unchanged. Run the installer again."
        BUNDLE_BACKUP_FAILED=1
        FAIL=1
      fi
      rm -f "$OLD"
    fi
    if [ "$BUNDLE_BACKUP_FAILED" = 1 ]; then
      :
    elif cp "$P/certfix/ca-certificate.crt" "$TMPM" && [ "$(md5of "$TMPM")" = "$CA_BUNDLE_NEW_MD5" ] && place_bundle; then
      echo "ca-certificate.crt: updated, certs=$(grep -c '^-----BEGIN CERTIFICATE-----' "$BUNDLE")"
    else
      rm -f "$TMPM"
      echo "CA BUNDLE FAILED: could not write $BUNDLE; left unchanged"
      FAIL=1
    fi
  elif [ -f "$BUNDLE" ]; then
    merge_pem "$BUNDLE" "$P/certfix/ca-certificate.crt" "$TMPM"; rc=$?
    if [ "$rc" -eq 0 ] && ! save_backup "$BUNDLE" ca-certificate.crt.before-kit; then
      rm -f "$TMPM"
      rc=5
    fi
    if [ "$rc" -eq 0 ] || [ "$rc" -eq 3 ]; then
      oldc=$(grep -c '^-----BEGIN CERTIFICATE-----' "$BUNDLE" 2>/dev/null || true)
      newc=$(grep -c '^-----BEGIN CERTIFICATE-----' "$TMPM" 2>/dev/null || true)
      payc=$(distinct_certs "$P/certfix/ca-certificate.crt")
      if [ "$rc" -eq 3 ]; then
        rm -f "$TMPM"
        echo "ca-certificate.crt: other firmware, already contains all kit CA certs (md5 $CUR_BUNDLE, certs=$oldc)"
      elif [ "$newc" -ge "$payc" ] && [ "$newc" -ge "$oldc" ]; then
        if place_bundle; then
          echo "ca-certificate.crt: merged $((newc - oldc)) missing CA certs into existing bundle (old md5 $CUR_BUNDLE, new md5 $(md5of "$BUNDLE"), certs=$newc)"
        else
          rm -f "$TMPM"
          echo "CA BUNDLE FAILED: could not write $BUNDLE; left unchanged"
          FAIL=1
        fi
      else
        rm -f "$TMPM"
        echo "CA BUNDLE FAILED: the merged bundle is damaged (old=$oldc new=$newc payload=$payc); left unchanged"
        FAIL=1
      fi
    elif [ "$rc" -eq 5 ]; then
      echo "CA BUNDLE FAILED: could not save a valid backup of ca-certificate.crt; left unchanged. First run the undo with step 6 (Trust store + CA update), then install again."
      FAIL=1
    elif [ "$rc" -eq 4 ]; then
      echo "CA BUNDLE FAILED: could not write the merged bundle; left unchanged"
      FAIL=1
    else
      rm -f "$TMPM"
      echo "CA BUNDLE SKIPPED: existing bundle is not a valid PEM bundle (md5 $CUR_BUNDLE, merge rc=$rc)"
    fi
  else
    echo "CA BUNDLE SKIPPED: $BUNDLE missing"
  fi
else
  echo "CA BUNDLE SKIPPED: payload ca-certificate.crt corrupted (md5 $PAY_BUNDLE)"
fi

n=0
if [ -d /opt/etc/ssl/certs ]; then
  while read -r name; do
    [ -z "$name" ] && continue
    link="/opt/etc/ssl/certs/$name"
    if [ ! -e "$link" ] && [ ! -L "$link" ]; then
      if ln -s "/opt/certfix/ca/newcerts/$name.pem" "$link"; then n=$((n+1)); else echo "CApath FAILED: could not create $link"; FAIL=1; fi
    fi
    # Apps can only follow links labelled "_"; label old kit links too, so a rerun repairs them.
    if [ -L "$link" ]; then
      case "$(readlink "$link")" in
        /opt/certfix/ca/newcerts/*) chsmack -a _ "$link" 2>/dev/null ;;
      esac
    fi
  done < "$P/certfix/newcerts-links.txt"
  echo "CApath symlinks added now: $n ; total entries: $(ls /opt/etc/ssl/certs | wc -l)"
else
  echo "CApath SKIPPED: /opt/etc/ssl/certs not present on this firmware"
fi

# ---- mounts (only verified pieces) ----
mount --make-rprivate /opt 2>/dev/null || true
if [ "$FPL_OK" = "1" ]; then
  bind_once /opt/certfix/tizen /usr/share/cert-svc/certs/code-signing/tizen
elif is_mounted "$TIZEN_REAL"; then
  echo "TRUST STORE SKIPPED: fingerprint_list.xml could not be prepared for this firmware - the Tizen roots stay mounted from an earlier run"
else
  echo "TRUST STORE SKIPPED: fingerprint_list.xml could not be prepared for this firmware - Tizen roots not mounted"
fi
CUR_CA_PEM="$(md5of /usr/share/cert/ca.pem)"
PAY_CA_PEM="$(md5of $P/certfix/ca/ca.pem)"
if [ "$PAY_CA_PEM" != "$CA_PEM_NEW_MD5" ]; then
  drop_ca_pem
  echo "CA.PEM SKIPPED: payload ca.pem corrupted (md5 $PAY_CA_PEM)"
elif [ "$CUR_CA_PEM" = "$CA_PEM_ORIG_MD5" ] || [ "$CUR_CA_PEM" = "$CA_PEM_ORIG2_MD5" ] || [ "$CUR_CA_PEM" = "$CA_PEM_NEW_MD5" ]; then
  pem_mounted=0; is_mounted /usr/share/cert/ca.pem && pem_mounted=1
  if { [ "$pem_mounted" = 1 ] && [ -f /opt/certfix/ca/ca.pem ]; } ||
     { cp "$P/certfix/ca/ca.pem" "$TMPP" && [ "$(md5of "$TMPP")" = "$CA_PEM_NEW_MD5" ] && place_ca_pem; }; then
    if ! bind_once /opt/certfix/ca/ca.pem /usr/share/cert/ca.pem; then
      : # bind_once printed the reason
    elif [ "$pem_mounted" = 1 ] && [ "$CUR_CA_PEM" != "$CA_PEM_NEW_MD5" ]; then
      echo "CA.PEM SKIPPED: another file is mounted over /usr/share/cert/ca.pem (md5 $CUR_CA_PEM)"
    else
      echo "ca.pem: mounted kit bundle (certs=$(grep -c '^-----BEGIN CERTIFICATE-----' /usr/share/cert/ca.pem 2>/dev/null))"
    fi
  else
    rm -f "$TMPP"
    drop_ca_pem
    echo "CA.PEM FAILED: could not copy the kit bundle to /opt/certfix/ca; the file in use now stays in use"
    FAIL=1
  fi
elif [ -f /usr/share/cert/ca.pem ]; then
  merge_pem /usr/share/cert/ca.pem "$P/certfix/ca/ca.pem" "$TMPP"; rc=$?
  if [ "$rc" -eq 0 ] || [ "$rc" -eq 3 ]; then
    oldc=$(grep -c '^-----BEGIN CERTIFICATE-----' /usr/share/cert/ca.pem 2>/dev/null || true)
    newc=$(grep -c '^-----BEGIN CERTIFICATE-----' "$TMPP" 2>/dev/null || true)
    payc=$(distinct_certs "$P/certfix/ca/ca.pem")
    if [ "$newc" -ge "$payc" ] && [ "$newc" -ge "$oldc" ]; then
      if ! place_ca_pem; then
        rm -f "$TMPP"
        drop_ca_pem
        echo "CA.PEM FAILED: could not write /opt/certfix/ca/ca.pem; the file in use now stays in use"
        FAIL=1
      elif ! bind_once /opt/certfix/ca/ca.pem /usr/share/cert/ca.pem; then
        : # bind_once printed the reason
      elif [ "$rc" -eq 3 ]; then
        echo "ca.pem: other firmware, already contains all kit CA certs - existing bundle mounted (md5 $CUR_CA_PEM, certs=$newc)"
      else
        echo "ca.pem: merged $((newc - oldc)) missing CA certs into existing bundle (old md5 $CUR_CA_PEM, new md5 $(md5of /opt/certfix/ca/ca.pem), certs=$newc)"
      fi
    else
      rm -f "$TMPP"
      drop_ca_pem
      echo "CA.PEM FAILED: the merged bundle is damaged (old=$oldc new=$newc payload=$payc); the file in use now stays in use"
      FAIL=1
    fi
  elif [ "$rc" -eq 4 ]; then
    drop_ca_pem
    echo "CA.PEM FAILED: could not write the merged bundle; left unchanged"
    FAIL=1
  else
    rm -f "$TMPP"
    drop_ca_pem
    echo "CA.PEM SKIPPED: existing /usr/share/cert/ca.pem is not a valid PEM bundle (md5 $CUR_CA_PEM, merge rc=$rc)"
  fi
else
  drop_ca_pem
  echo "CA.PEM SKIPPED: /usr/share/cert/ca.pem missing"
fi
if [ "$FPL_OK" = "1" ]; then
  bind_once /opt/certfix/fingerprint_list.xml /usr/share/wrt-engine/fingerprint_list.xml
else echo "NOTE: fingerprint_list not mounted (skipped)"; fi
echo "fingerprint flags: pub=$(grep -c FF:28:4A:58 /usr/share/wrt-engine/fingerprint_list.xml 2>/dev/null) partner=$(grep -c 4A:50:B0:B4 /usr/share/wrt-engine/fingerprint_list.xml 2>/dev/null) ca.pem_certs=$(grep -c BEGIN /usr/share/cert/ca.pem)"
exit $FAIL
