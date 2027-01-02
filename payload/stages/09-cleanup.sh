export PATH=/usr/bin:/bin:/usr/sbin:/sbin:$PATH
# Cleanup after a normal run. Removes only the kit's own temporary paths. Also sets owner root and
# removes group/other write access on the two kit folders, and removes that write access from
# /opt/backup itself. User data / other backups are never removed.
# The kit keeps ONE small backup directory: /opt/backup/tv-root-kit.
rm -rf /tmp/kit-payload /tmp/kit-panel /tmp/kit-firstscreen /tmp/kit-app.wgt /tmp/kit-app.sql /tmp/kit-payload.tgz /tmp/kit-params.sh 2>/dev/null
rm -f /tmp/fsp-DAO.js /tmp/fsp-DIST.js /tmp/fs2.log /tmp/fs_out.log /tmp/tvshot.png /tmp/tvshot.b64 /tmp/boot-fix.new 2>/dev/null
rm -f /opt/certfix/.DS_Store /opt/certfix/._* /opt/certfix/tizen/.DS_Store /opt/certfix/tizen/._* /opt/certfix/ca/.DS_Store /opt/certfix/ca/._* /opt/certfix/ca/newcerts/.DS_Store /opt/certfix/ca/newcerts/._* /opt/certfix/firstscreen/.DS_Store /opt/certfix/firstscreen/._* 2>/dev/null
rm -f /tmp/rkit-run.awk /tmp/rkit-vconf /tmp/rkit-ca-check /tmp/rkit-ca-check.old /tmp/rkit-ca-check.add /tmp/rkit-ca-check.old.add /tmp/kit-ca-certificate.crt 2>/dev/null
# The stages run with umask 0000 and copied files keep the packing computer's uid, so any process
# could replace the scripts root runs at boot and the backups undo restores. Symlinks are not followed.
kit=
for d in /opt/certfix /opt/backup/tv-root-kit; do
  if [ -d "$d" ] && [ ! -L "$d" ]; then
    chown -hR root:root "$d" 2>/dev/null
    chmod -R go-w "$d" 2>/dev/null
    kit="$kit $d"
  fi
done
# The parent holds the backup folder, so it must not be writable either; its other contents are left as is.
if [ -d /opt/backup/tv-root-kit ] && [ ! -L /opt/backup ]; then
  chmod go-w /opt/backup 2>/dev/null
fi
if [ -n "$kit" ]; then
  echo "cleanup: kit folders tightened; files still writable by others: $(find $kit ! -type l -perm -0002 2>/dev/null | wc -l | tr -d ' ')"
fi
if [ -d /opt/backup/tv-root-kit ]; then
  echo "cleanup: TV temp files removed; single backup kept: /opt/backup/tv-root-kit ($(du -sk /opt/backup/tv-root-kit 2>/dev/null | awk '{print $1}') KB)"
else
  echo "cleanup: TV temp files removed; no backup directory present"
fi
rm -f /tmp/rkit-stage.sh
