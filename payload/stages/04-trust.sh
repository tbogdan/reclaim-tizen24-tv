export PATH=/usr/bin:/bin:/usr/sbin:/sbin:$PATH
# md5 checksums from the TESTED firmware (T-HKMFKDEUC-1260.1)
FPL_ORIG_MD5=ddb7aec105f0fead54235c2a69ddf814
FPL_PREV_MD5=dead4dd571785385321874a9e08ad4b7
FPL_NEW_MD5=b2f5efcbdb0bd792bf74dc304d57fe1a
CA_BUNDLE_ORIG_MD5=e9a146d885528f321aa957c788a0ec1f
CA_BUNDLE_NEW_MD5=edb93c9f3331822e827572f6a44041f1
CA_PEM_ORIG_MD5=2e8daa7a98e2f9005c9a5f1bb0850f36
CA_PEM_ORIG2_MD5=d7b6d8bd52a4491ba459e4c9f2a29a0d
CA_PEM_NEW_MD5=69ea6a87afba5abe55fd23726f3494a9
P=/tmp/kit-payload
md5of() { md5sum "$1" 2>/dev/null | cut -d' ' -f1; }
is_mounted() { awk -v t="$1" '$2==t{f=1} END{exit !f}' /proc/mounts; }
bind_once() { [ -e "$1" ] && [ -e "$2" ] || { echo "bind SKIPPED (missing source/target): $1 -> $2"; return 0; }; is_mounted "$2" || mount --bind "$1" "$2"; }
# Add missing PEM certificates from $2 to the existing bundle $1, writing $3.
# Existing content is kept verbatim; only certificates whose base64 body is not already present
# are appended. Returns 0 if certs were added, 3 if none were missing, 2 on error.
merge_pem() {
  MERGE_ADD="$3.add"
  rm -f "$MERGE_ADD" "$3"
  awk -v add="$MERGE_ADD" '
  FILENAME == ARGV[1] {
    line=$0; sub(/\r$/, "", line)
    if (line == "-----BEGIN CERTIFICATE-----") { inblk=1; body=""; next }
    if (line == "-----END CERTIFICATE-----") {
      if (inblk) { seen[body]=1; n1++ }
      inblk=0; next
    }
    if (inblk) { t=line; gsub(/[[:space:]]/, "", t); body=body t }
    next
  }
  FILENAME == ARGV[2] {
    line=$0; sub(/\r$/, "", line)
    if (line == "-----BEGIN CERTIFICATE-----") { inblk=2; body=""; block=line "\n"; next }
    if (line == "-----END CERTIFICATE-----") {
      if (inblk == 2) {
        block=block line "\n"; n2++
        if (!(body in seen)) { printf "%s", block >> add; seen[body]=1; added++ }
      }
      inblk=0; next
    }
    if (inblk == 2) { block=block line "\n"; t=line; gsub(/[[:space:]]/, "", t); body=body t }
    next
  }
  END {
    if (n2 == 0) exit 2
    if (added == 0) exit 3
  }' "$1" "$2"
  rc=$?
  [ -f "$MERGE_ADD" ] || : > "$MERGE_ADD"
  cat "$1" > "$3" || { rm -f "$MERGE_ADD" "$3"; return 2; }
  if [ -s "$MERGE_ADD" ]; then
    printf '\n' >> "$3"
    cat "$MERGE_ADD" >> "$3"
  fi
  rm -f "$MERGE_ADD"
  return "$rc"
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
    FPL_OK=1
    echo "fingerprint_list: already mounted with the kit roots (md5 $CUR_FPL)"
  else
    echo "FINGERPRINT LIST SKIPPED: /usr/share/wrt-engine/fingerprint_list.xml is bind-mounted with unexpected content (md5 $CUR_FPL)"
  fi
elif [ "$CUR_FPL" = "$FPL_ORIG_MD5" ] || [ "$CUR_FPL" = "$FPL_PREV_MD5" ] || [ "$CUR_FPL" = "$FPL_NEW_MD5" ]; then
  if [ "$PAY_FPL" = "$FPL_NEW_MD5" ]; then
    cp -a "$P/certfix/fingerprint_list.xml" /opt/certfix/fingerprint_list.xml
    FPL_OK=1
    echo "fingerprint_list: recognized (md5 $CUR_FPL)"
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
      mv -f "$TMPF" /opt/certfix/fingerprint_list.xml
      chown root:root /opt/certfix/fingerprint_list.xml 2>/dev/null
      chmod 644 /opt/certfix/fingerprint_list.xml 2>/dev/null
      FPL_OK=1
      if [ "$rc" -eq 3 ]; then
        echo "fingerprint_list: kit/Tizen Studio roots already present (md5 $CUR_FPL)"
      else
        echo "fingerprint_list: added missing kit/Tizen Studio roots to existing file (old md5 $CUR_FPL, new md5 $(md5of /opt/certfix/fingerprint_list.xml))"
      fi
    else
      rm -f "$TMPF"
      echo "FINGERPRINT LIST SKIPPED: merged file verification failed"
    fi
  else
    rm -f "$TMPF"
    echo "FINGERPRINT LIST SKIPPED: existing /usr/share/wrt-engine/fingerprint_list.xml does not have the expected XML structure (md5 $CUR_FPL, awk rc=$rc)"
  fi
else
  echo "FINGERPRINT LIST SKIPPED: /usr/share/wrt-engine/fingerprint_list.xml missing"
fi

# ---- copy certfix payload that belongs to the trust/CA fix (firstscreen is a separate step) ----
mkdir -p /opt/certfix
cp -a "$P/certfix/tizen" "$P/certfix/ca" "$P/certfix/ca-certificate.crt" "$P/certfix/newcerts-links.txt" "$P/certfix/remount.txt" /opt/certfix/ 2>/dev/null
if [ "$FPL_OK" != "1" ]; then rm -f /opt/certfix/fingerprint_list.xml; fi
# Keep any existing firmware-specific trust roots: add them to our bind directory if they are not in the payload.
TIZEN_REAL=/usr/share/cert-svc/certs/code-signing/tizen
TIZEN_KIT=/opt/certfix/tizen
if [ -d "$TIZEN_REAL" ] && ! is_mounted "$TIZEN_REAL"; then
  for f in "$TIZEN_REAL"/*; do
    [ -f "$f" ] || continue
    b=${f##*/}
    if [ ! -e "$TIZEN_KIT/$b" ]; then
      cp "$f" "$TIZEN_KIT/$b" 2>/dev/null && chown root:root "$TIZEN_KIT/$b" 2>/dev/null && chmod 644 "$TIZEN_KIT/$b" 2>/dev/null
    fi
  done
fi
chsmack -a _ /opt/certfix /opt/certfix/tizen /opt/certfix/ca /opt/certfix/ca/newcerts 2>/dev/null
chsmack -a _ /opt/certfix/tizen/* /opt/certfix/ca/newcerts/* /opt/certfix/ca/ca.pem /opt/certfix/fingerprint_list.xml 2>/dev/null

BR=/opt/backup/tv-root-kit
mkdir -p "$BR"
# only keep a CA bundle backup whose MD5 is the known original; never keep a copy of the updated bundle
if [ "$(md5of "$BR/ca-certificate.crt.orig")" != "$CA_BUNDLE_ORIG_MD5" ]; then
  rm -f "$BR/ca-certificate.crt.orig"
  if [ "$(md5of /opt/share/ca-certificates/ca-certificate.crt)" = "$CA_BUNDLE_ORIG_MD5" ]; then
    cp /opt/share/ca-certificates/ca-certificate.crt "$BR/ca-certificate.crt.orig"
  fi
fi
[ -f "$BR/webappservice.db.orig" ] || cp /opt/dbspace/.webappservice.db "$BR/webappservice.db.orig"

# ---- CA stores update (add-only: the old roots stay) ----
# Why: the TV image is old; sites/apps using newer or rotated root CAs fail TLS (HTTPS errors in the
# browser and inside apps). We add the current roots to the OS store and to the web-engine bundle.
# Where:
#   /opt/share/ca-certificates/ca-certificate.crt  OS/gnutls CA bundle (192 -> 276 certs)
#   /opt/etc/ssl/certs/                            CApath dir (+84 symlinks -> /opt/certfix/ca/newcerts)
#   /usr/share/cert/ca.pem                         web-engine bundle, bind mount (273 -> 335 certs)
echo "CA update (add-only; old roots stay): OS bundle + CApath (/opt/etc/ssl/certs) + web-engine bundle (/usr/share/cert/ca.pem)"
BUNDLE=/opt/share/ca-certificates/ca-certificate.crt
CUR_BUNDLE="$(md5of "$BUNDLE")"
PAY_BUNDLE="$(md5of $P/certfix/ca-certificate.crt)"
if [ "$PAY_BUNDLE" = "$CA_BUNDLE_NEW_MD5" ]; then
  if [ "$CUR_BUNDLE" = "$CA_BUNDLE_NEW_MD5" ]; then
    echo "ca-certificate.crt: already the updated bundle"
  elif [ "$CUR_BUNDLE" = "$CA_BUNDLE_ORIG_MD5" ]; then
    cp "$P/certfix/ca-certificate.crt" "$BUNDLE"
    echo "ca-certificate.crt: updated, certs=$(grep -c '^-----BEGIN CERTIFICATE-----' "$BUNDLE")"
  elif [ -f "$BUNDLE" ]; then
    [ -f "$BR/ca-certificate.crt.before-kit" ] || cp "$BUNDLE" "$BR/ca-certificate.crt.before-kit"
    TMPM=/opt/share/ca-certificates/.ca-certificate.crt.kitnew
    merge_pem "$BUNDLE" "$P/certfix/ca-certificate.crt" "$TMPM"; rc=$?
    if [ "$rc" -eq 0 ] || [ "$rc" -eq 3 ]; then
      oldc=$(grep -c '^-----BEGIN CERTIFICATE-----' "$BUNDLE" 2>/dev/null || true)
      newc=$(grep -c '^-----BEGIN CERTIFICATE-----' "$TMPM" 2>/dev/null || true)
      payc=$(grep -c '^-----BEGIN CERTIFICATE-----' "$P/certfix/ca-certificate.crt" 2>/dev/null || true)
      if [ "$rc" -eq 3 ]; then
        rm -f "$TMPM"
        echo "ca-certificate.crt: other firmware, already contains all kit CA certs (md5 $CUR_BUNDLE, certs=$oldc)"
      elif [ "$newc" -ge "$payc" ] && [ "$newc" -ge "$oldc" ]; then
        mv -f "$TMPM" "$BUNDLE"
        chown root:root "$BUNDLE" 2>/dev/null; chmod 644 "$BUNDLE" 2>/dev/null; chsmack -a _ "$BUNDLE" 2>/dev/null
        echo "ca-certificate.crt: merged $((newc - oldc)) missing CA certs into existing bundle (old md5 $CUR_BUNDLE, new md5 $(md5of "$BUNDLE"), certs=$newc)"
      else
        rm -f "$TMPM"
        echo "CA BUNDLE SKIPPED: merged bundle verification failed (old=$oldc new=$newc payload=$payc)"
      fi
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
    [ -e "$link" ] || { ln -s "/opt/certfix/ca/newcerts/$name.pem" "$link" && n=$((n+1)); }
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
else
  echo "TRUST STORE SKIPPED: fingerprint_list.xml could not be prepared for this firmware - Tizen roots not mounted"
fi
CUR_CA_PEM="$(md5of /usr/share/cert/ca.pem)"
PAY_CA_PEM="$(md5of $P/certfix/ca/ca.pem)"
if [ "$PAY_CA_PEM" != "$CA_PEM_NEW_MD5" ]; then
  echo "CA.PEM SKIPPED: payload ca.pem corrupted (md5 $PAY_CA_PEM)"
elif [ "$CUR_CA_PEM" = "$CA_PEM_ORIG_MD5" ] || [ "$CUR_CA_PEM" = "$CA_PEM_ORIG2_MD5" ] || [ "$CUR_CA_PEM" = "$CA_PEM_NEW_MD5" ]; then
  bind_once /opt/certfix/ca/ca.pem /usr/share/cert/ca.pem
  echo "ca.pem: mounted kit bundle (certs=$(grep -c '^-----BEGIN CERTIFICATE-----' /usr/share/cert/ca.pem 2>/dev/null))"
elif [ -f /usr/share/cert/ca.pem ]; then
  TMPP=/opt/certfix/.ca.pem.kitnew
  merge_pem /usr/share/cert/ca.pem "$P/certfix/ca/ca.pem" "$TMPP"; rc=$?
  if [ "$rc" -eq 0 ] || [ "$rc" -eq 3 ]; then
    oldc=$(grep -c '^-----BEGIN CERTIFICATE-----' /usr/share/cert/ca.pem 2>/dev/null || true)
    newc=$(grep -c '^-----BEGIN CERTIFICATE-----' "$TMPP" 2>/dev/null || true)
    payc=$(grep -c '^-----BEGIN CERTIFICATE-----' "$P/certfix/ca/ca.pem" 2>/dev/null || true)
    if [ "$newc" -ge "$payc" ] && [ "$newc" -ge "$oldc" ]; then
      chown root:root "$TMPP" 2>/dev/null; chmod 644 "$TMPP" 2>/dev/null; chsmack -a _ "$TMPP" 2>/dev/null
      mv -f "$TMPP" /opt/certfix/ca/ca.pem
      chown root:root /opt/certfix/ca/ca.pem 2>/dev/null; chmod 644 /opt/certfix/ca/ca.pem 2>/dev/null; chsmack -a _ /opt/certfix/ca/ca.pem 2>/dev/null
      bind_once /opt/certfix/ca/ca.pem /usr/share/cert/ca.pem
      if [ "$rc" -eq 3 ]; then
        echo "ca.pem: other firmware, already contains all kit CA certs - existing bundle mounted (md5 $CUR_CA_PEM, certs=$newc)"
      else
        echo "ca.pem: merged $((newc - oldc)) missing CA certs into existing bundle (old md5 $CUR_CA_PEM, new md5 $(md5of /opt/certfix/ca/ca.pem), certs=$newc)"
      fi
    else
      rm -f "$TMPP"
      echo "CA.PEM SKIPPED: merged bundle verification failed (old=$oldc new=$newc payload=$payc)"
    fi
  else
    rm -f "$TMPP"
    echo "CA.PEM SKIPPED: existing /usr/share/cert/ca.pem is not a valid PEM bundle (md5 $CUR_CA_PEM, merge rc=$rc)"
  fi
else
  echo "CA.PEM SKIPPED: /usr/share/cert/ca.pem missing"
fi
if [ "$FPL_OK" = "1" ]; then
  bind_once /opt/certfix/fingerprint_list.xml /usr/share/wrt-engine/fingerprint_list.xml
else echo "NOTE: fingerprint_list not mounted (skipped)"; fi
echo "fingerprint flags: pub=$(grep -c FF:28:4A:58 /usr/share/wrt-engine/fingerprint_list.xml 2>/dev/null) partner=$(grep -c 4A:50:B0:B4 /usr/share/wrt-engine/fingerprint_list.xml 2>/dev/null) ca.pem_certs=$(grep -c BEGIN /usr/share/cert/ca.pem)"
