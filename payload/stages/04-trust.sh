export PATH=/usr/bin:/bin:/usr/sbin:/sbin:$PATH
# md5 checksums from the TESTED firmware (T-HKMFKDEUC-1260.1)
FPL_ORIG_MD5=ddb7aec105f0fead54235c2a69ddf814
FPL_PREV_MD5=dead4dd571785385321874a9e08ad4b7
FPL_NEW_MD5=b2f5efcbdb0bd792bf74dc304d57fe1a
P=/tmp/kit-payload
md5of() { md5sum "$1" 2>/dev/null | cut -d' ' -f1; }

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

mkdir -p /opt/backup/tv-root-kit
[ -f /opt/backup/tv-root-kit/ca-certificate.crt.orig ] || cp /opt/share/ca-certificates/ca-certificate.crt /opt/backup/tv-root-kit/ca-certificate.crt.orig
[ -f /opt/backup/tv-root-kit/webappservice.db.orig ] || cp /opt/dbspace/.webappservice.db /opt/backup/tv-root-kit/webappservice.db.orig

cp "$P/certfix/ca-certificate.crt" /opt/share/ca-certificates/ca-certificate.crt
echo "ca-certificate.crt certs: $(grep -c BEGIN /opt/share/ca-certificates/ca-certificate.crt)"

n=0
while read -r name; do
  [ -z "$name" ] && continue
  [ -e "/opt/etc/ssl/certs/$name" ] || { ln -s "/opt/certfix/ca/newcerts/$name.pem" "/opt/etc/ssl/certs/$name" && n=$((n+1)); }
done < "$P/certfix/newcerts-links.txt"
echo "CApath symlinks added now: $n ; total entries: $(ls /opt/etc/ssl/certs | wc -l)"

# ---- mounts (only verified pieces) ----
mount --bind /opt/certfix/tizen /usr/share/cert-svc/certs/code-signing/tizen
mount --bind /opt/certfix/ca/ca.pem /usr/share/cert/ca.pem
if [ "$FPL_OK" = "1" ]; then
  mount --bind /opt/certfix/fingerprint_list.xml /usr/share/wrt-engine/fingerprint_list.xml
else echo "NOTE: fingerprint_list not mounted (skipped)"; fi
echo "fingerprint flags: pub=$(grep -c FF:28:4A:58 /usr/share/wrt-engine/fingerprint_list.xml 2>/dev/null) partner=$(grep -c 4A:50:B0:B4 /usr/share/wrt-engine/fingerprint_list.xml 2>/dev/null) ca.pem_certs=$(grep -c BEGIN /usr/share/cert/ca.pem)"
