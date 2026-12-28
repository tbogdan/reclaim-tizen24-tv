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
bind_once() { is_mounted "$2" || mount --bind "$1" "$2"; }

# ---- evaluate compatibility BEFORE touching anything ----
CUR_FPL="$(md5of /usr/share/wrt-engine/fingerprint_list.xml)"
FPL_OK=0
if [ "$CUR_FPL" = "$FPL_ORIG_MD5" ] || [ "$CUR_FPL" = "$FPL_PREV_MD5" ] || [ "$CUR_FPL" = "$FPL_NEW_MD5" ]; then FPL_OK=1; echo "fingerprint_list: recognized (md5 $CUR_FPL)"; else echo "FINGERPRINT LIST PATCH SKIPPED: unexpected fingerprint_list.xml md5=$CUR_FPL"; fi
PAY_FPL="$(md5of $P/certfix/fingerprint_list.xml)"
[ "$PAY_FPL" = "$FPL_NEW_MD5" ] || { FPL_OK=0; echo "FINGERPRINT LIST PATCH SKIPPED: payload fingerprint_list.xml corrupted (md5 $PAY_FPL)"; }

# ---- copy certfix payload that belongs to the trust/CA fix (firstscreen is a separate step) ----
mkdir -p /opt/certfix
cp -a "$P/certfix/tizen" "$P/certfix/ca" "$P/certfix/ca-certificate.crt" "$P/certfix/boot-fix.sh" "$P/certfix/parseinfo-orig.sh" "$P/certfix/newcerts-links.txt" "$P/certfix/remount.txt" /opt/certfix/ 2>/dev/null
if [ "$FPL_OK" = "1" ]; then cp -a "$P/certfix/fingerprint_list.xml" /opt/certfix/fingerprint_list.xml; else rm -f /opt/certfix/fingerprint_list.xml; fi
chmod 755 /opt/certfix/boot-fix.sh /opt/certfix/parseinfo-orig.sh
chsmack -a _ /opt/certfix /opt/certfix/tizen /opt/certfix/ca 2>/dev/null
chsmack -a _ /opt/certfix/tizen/* /opt/certfix/ca/newcerts/* /opt/certfix/ca/ca.pem /opt/certfix/fingerprint_list.xml /opt/certfix/boot-fix.sh /opt/certfix/parseinfo-orig.sh 2>/dev/null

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
CUR_BUNDLE="$(md5of /opt/share/ca-certificates/ca-certificate.crt)"
PAY_BUNDLE="$(md5of $P/certfix/ca-certificate.crt)"
if [ "$PAY_BUNDLE" = "$CA_BUNDLE_NEW_MD5" ]; then
  if [ "$CUR_BUNDLE" = "$CA_BUNDLE_NEW_MD5" ]; then
    echo "ca-certificate.crt: already the updated bundle"
  elif [ "$CUR_BUNDLE" = "$CA_BUNDLE_ORIG_MD5" ]; then
    cp "$P/certfix/ca-certificate.crt" /opt/share/ca-certificates/ca-certificate.crt
    echo "ca-certificate.crt: updated, certs=$(grep -c BEGIN /opt/share/ca-certificates/ca-certificate.crt)"
  else
    echo "CA BUNDLE SKIPPED: this firmware's ca-certificate.crt differs from the tested one (md5 $CUR_BUNDLE) - left untouched"
  fi
else
  echo "CA BUNDLE SKIPPED: payload ca-certificate.crt corrupted (md5 $PAY_BUNDLE)"
fi

n=0
if [ -d /opt/etc/ssl/certs ]; then
  while read -r name; do
    [ -z "$name" ] && continue
    [ -e "/opt/etc/ssl/certs/$name" ] || { ln -s "/opt/certfix/ca/newcerts/$name.pem" "/opt/etc/ssl/certs/$name" && n=$((n+1)); }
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
  echo "TRUST STORE SKIPPED: fingerprint_list.xml does not match the tested firmware - Tizen roots not mounted"
fi
CUR_CA_PEM="$(md5of /usr/share/cert/ca.pem)"
PAY_CA_PEM="$(md5of $P/certfix/ca/ca.pem)"
if [ "$PAY_CA_PEM" != "$CA_PEM_NEW_MD5" ]; then
  echo "CA.PEM SKIPPED: payload ca.pem corrupted (md5 $PAY_CA_PEM)"
elif [ "$CUR_CA_PEM" = "$CA_PEM_ORIG_MD5" ] || [ "$CUR_CA_PEM" = "$CA_PEM_ORIG2_MD5" ] || [ "$CUR_CA_PEM" = "$CA_PEM_NEW_MD5" ]; then
  bind_once /opt/certfix/ca/ca.pem /usr/share/cert/ca.pem
else
  echo "CA.PEM SKIPPED: this firmware's /usr/share/cert/ca.pem differs from the tested one (md5 $CUR_CA_PEM) - not mounted"
fi
if [ "$FPL_OK" = "1" ]; then
  bind_once /opt/certfix/fingerprint_list.xml /usr/share/wrt-engine/fingerprint_list.xml
else echo "NOTE: fingerprint_list not mounted (skipped)"; fi
echo "fingerprint flags: pub=$(grep -c FF:28:4A:58 /usr/share/wrt-engine/fingerprint_list.xml 2>/dev/null) partner=$(grep -c 4A:50:B0:B4 /usr/share/wrt-engine/fingerprint_list.xml 2>/dev/null) ca.pem_certs=$(grep -c BEGIN /usr/share/cert/ca.pem)"
