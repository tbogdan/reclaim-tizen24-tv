export PATH=/usr/bin:/bin:/usr/sbin:/sbin:$PATH
FS_DAO_ORIG_MD5=88060459b8ebd32e6417b1d8075dc197
FS_DAO_NEW_MD5=30098aaeabb99de824fe395a03c46e73
FS_DIST_ORIG_MD5=c8e8bf32c50f7056e46f734693c283d5
FS_DIST_NEW_MD5=565de3edfc624aabfb35a63cc8d6274d
P=/tmp/kit-payload
md5of() { md5sum "$1" 2>/dev/null | cut -d' ' -f1; }
is_mounted() { awk -v t="$1" '$2==t{f=1} END{exit !f}' /proc/mounts; }
bind_once() { is_mounted "$2" || mount --bind "$1" "$2"; }
DAO=/usr/apps/org.volt.firstscreen/bin/src_original/models/DAO.js
DIST=/usr/apps/org.volt.firstscreen/bin/src_original/distribution.min.js
cur_dao="$(md5of "$DAO")"; cur_dist="$(md5of "$DIST")"
pay_dao="$(md5of $P/certfix/firstscreen/DAO.js)"; pay_dist="$(md5of $P/certfix/firstscreen/distribution.min.js)"
if [ "$pay_dao" != "$FS_DAO_NEW_MD5" ] || [ "$pay_dist" != "$FS_DIST_NEW_MD5" ]; then
  echo "FIRSTSCREEN PATCH SKIPPED: payload files corrupted (DAO=$pay_dao DIST=$pay_dist)"
elif { [ "$cur_dao" = "$FS_DAO_ORIG_MD5" ] && [ "$cur_dist" = "$FS_DIST_ORIG_MD5" ]; } || { [ "$cur_dao" = "$FS_DAO_NEW_MD5" ] && [ "$cur_dist" = "$FS_DIST_NEW_MD5" ]; }; then
  mkdir -p /opt/certfix/firstscreen
  cp -a "$P/certfix/firstscreen/." /opt/certfix/firstscreen/
  chsmack -a _ /opt/certfix/firstscreen /opt/certfix/firstscreen/* 2>/dev/null
  bind_once /opt/certfix/firstscreen/DAO.js "$DAO"
  bind_once /opt/certfix/firstscreen/distribution.min.js "$DIST"
  echo "firstscreen patched: suppressed=$(grep -c 'tv-fix suppressed' "$DAO") DAO_md5=$(md5of "$DAO") DIST_md5=$(md5of "$DIST")"
else
  echo "FIRSTSCREEN PATCH SKIPPED: unexpected files (DAO=$cur_dao DIST=$cur_dist)"
fi
