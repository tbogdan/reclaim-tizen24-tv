export PATH=/usr/bin:/bin:/usr/sbin:/sbin:$PATH
P=/tmp/kit-payload
md5of() { md5sum "$1" 2>/dev/null | cut -d' ' -f1; }
is_mounted() { awk -v t="$1" '$2==t{f=1} END{exit !f}' /proc/mounts; }
for t in /usr/share/cert-svc/certs/code-signing/tizen /usr/share/wrt-engine/fingerprint_list.xml /usr/share/cert/ca.pem; do
  if is_mounted "$t"; then
    umount "$t" 2>/dev/null || umount -l "$t" 2>/dev/null
    echo "unmounted $t"
  fi
done
CA_BUNDLE_ORIG_MD5=e9a146d885528f321aa957c788a0ec1f
b=/opt/backup/tv-root-kit/ca-certificate.crt.orig
b2=/opt/backup/tv-root-kit/ca-certificate.crt.before-kit
if [ -f "$b" ]; then
  if [ "$(md5of "$b")" = "$CA_BUNDLE_ORIG_MD5" ]; then
    cp "$b" /opt/share/ca-certificates/ca-certificate.crt
    echo "ca-certificate.crt restored (md5 $(md5of /opt/share/ca-certificates/ca-certificate.crt))"
  else
    echo "WARNING: ca-certificate.crt.orig is not the original bundle (md5 $(md5of "$b")) - ignored; the OS CA bundle is left as is (the CA update is add-only, old roots stay)"
  fi
elif [ -f "$b2" ]; then
  cp "$b2" /opt/share/ca-certificates/ca-certificate.crt
  chown root:root /opt/share/ca-certificates/ca-certificate.crt 2>/dev/null
  chmod 644 /opt/share/ca-certificates/ca-certificate.crt 2>/dev/null
  chsmack -a _ /opt/share/ca-certificates/ca-certificate.crt 2>/dev/null
  echo "ca-certificate.crt restored from before-kit backup (md5 $(md5of /opt/share/ca-certificates/ca-certificate.crt))"
else
  echo "ca-certificate.crt backup missing - left as is"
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
        /opt/certfix/ca/newcerts/*) rm -f "$link" && n=$((n+1)) ;;
      esac
    fi
  done < "$LIST"
fi
echo "CApath symlinks removed: $n"
FS_IN_USE=0
for t in /usr/apps/org.volt.firstscreen/bin/src_original/models/DAO.js /usr/apps/org.volt.firstscreen/bin/src_original/distribution.min.js; do
  is_mounted "$t" && FS_IN_USE=1
done
if [ "$FS_IN_USE" = 1 ]; then
  echo "WARNING: firstscreen is still bind-mounted from /opt/certfix - undo firstscreen first; /opt/certfix kept"
elif [ -d /opt/certfix ]; then
  rm -rf /opt/certfix && echo "removed /opt/certfix"
fi
echo "trust undo done: fingerprint_list=$(md5of /usr/share/wrt-engine/fingerprint_list.xml) ca.pem=$(md5of /usr/share/cert/ca.pem)"
