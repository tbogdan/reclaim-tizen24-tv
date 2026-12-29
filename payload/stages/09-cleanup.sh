export PATH=/usr/bin:/bin:/usr/sbin:/sbin:$PATH
# Cleanup after a normal run. Only kit-owned temporary paths are touched; user data / other
# backups are never removed. The kit keeps ONE small backup directory: /opt/backup/tv-root-kit.
rm -rf /tmp/kit-payload /tmp/kit-panel /tmp/kit-firstscreen /tmp/kit-app.wgt /tmp/kit-app.sql /tmp/kit-payload.tgz /tmp/kit-params.sh 2>/dev/null
rm -f /tmp/fsp-DAO.js /tmp/fsp-DIST.js /tmp/fs2.log /tmp/fs_out.log /tmp/tvshot.png /tmp/tvshot.b64 /tmp/boot-fix.new 2>/dev/null
rm -f /opt/certfix/.DS_Store /opt/certfix/._* /opt/certfix/tizen/.DS_Store /opt/certfix/tizen/._* /opt/certfix/ca/.DS_Store /opt/certfix/ca/._* /opt/certfix/ca/newcerts/.DS_Store /opt/certfix/ca/newcerts/._* /opt/certfix/firstscreen/.DS_Store /opt/certfix/firstscreen/._* 2>/dev/null
rm -f /tmp/rkit-run.awk 2>/dev/null
if [ -d /opt/backup/tv-root-kit ]; then
  echo "cleanup: TV temp files removed; single backup kept: /opt/backup/tv-root-kit ($(du -sk /opt/backup/tv-root-kit 2>/dev/null | awk '{print $1}') KB)"
else
  echo "cleanup: TV temp files removed; no backup directory present"
fi
rm -f /tmp/rkit-stage.sh
