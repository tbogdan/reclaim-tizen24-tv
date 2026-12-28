export PATH=/usr/bin:/bin:/usr/sbin:/sbin:$PATH
PI_NEW_MD5=43c7c8242cfe63bc817841938fc3270f
md5of() { md5sum "$1" 2>/dev/null | cut -d' ' -f1; }
is_mounted() { awk -v t="$1" '$2==t{f=1} END{exit !f}' /proc/mounts; }
if [ "$(md5of /opt/etc/parseinfo.sh)" = "$PI_NEW_MD5" ]; then
  echo "KIT DELETE SKIPPED: the boot hook is still installed in /opt/etc/parseinfo.sh; undo the boot hook first (kept /opt/certfix and /opt/backup/tv-root-kit)"
  exit 0
fi
for t in /usr/share/cert-svc/certs/code-signing/tizen /usr/share/wrt-engine/fingerprint_list.xml /usr/share/cert/ca.pem /usr/apps/org.volt.firstscreen/bin/src_original/models/DAO.js /usr/apps/org.volt.firstscreen/bin/src_original/distribution.min.js; do
  if is_mounted "$t"; then
    echo "KIT DELETE SKIPPED: $t is still mounted; undo trust/firstscreen first"
    exit 0
  fi
done
rm -rf /opt/certfix /opt/backup/tv-root-kit
echo "removed /opt/certfix and /opt/backup/tv-root-kit (kit leftovers)"
