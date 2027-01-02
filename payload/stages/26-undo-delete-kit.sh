export PATH=/usr/bin:/bin:/usr/sbin:/sbin:$PATH
DELETE="rm -rf /opt/certfix /opt/backup/tv-root-kit"
keep() { # $1 reason
  echo "KIT DELETE SKIPPED: $1 (kept /opt/certfix and /opt/backup/tv-root-kit). To delete them anyway, run this on the TV: $DELETE"
  exit 0
}
hook_in_use && keep "the boot hook is still installed in $PI_LIVE, or its original is not back; undo the boot hook first"
for t in "$TIZEN_REAL" "$FPL_REAL" "$PEM_REAL" "$DAO" "$DIST"; do
  is_mounted "$t" && keep "$t is still mounted; undo trust/firstscreen first"
done
# a backup is deleted only when a comparison shows that the live file does not need it
need() { # $1 backup name, $2 what to undo first
  f="$(live_of "$1")"
  redundant "$1" "$f" || keep "$f is missing, not complete, changed by the kit or not the saved original $1; undo $2 first"
}
need parseinfo.sh.orig "the boot hook"
need firstscreen-DAO.js.orig "firstscreen"
need firstscreen-distribution.min.js.orig "firstscreen"
need panel-app.js.orig "the Apps panel"
need panel-distribution.min.js.orig "the Apps panel"
need ca-certificate.crt.orig "the trust store"
need ca-certificate.crt.before-kit "the trust store"
need hdc-data.db.orig "the T&C"
need webappservice.db.orig "the webappservice database"
if [ -x /usr/bin/vconftool ]; then
  for k in $VCONF_TC_KEYS; do
    old="$(saved_vconf vconf-tc.orig "$k")" && [ -n "$old" ] && [ "$(getv "$k")" != "$k,$old" ] && keep "$k is not the saved value; undo the T&C first"
  done
  old="$(saved_vconf vconf-autoupdate.orig "$AU_KEY")" && [ "$(getv "$AU_KEY")" != "$AU_KEY,$old" ] && keep "$AU_KEY is not the saved value; undo the boot hook first"
fi
LEFT="$(certfix_left; backup_left)"
if [ -n "$LEFT" ]; then
  echo "No live file holds the content of these files. To delete one of them, run its command on the TV:"
  printf '%s\n' "$LEFT" | sed "s/.*/  rm -rf '&'/"
  keep "the kit folders hold files that can be the only copy"
fi
if ! $DELETE; then
  echo "KIT DELETE FAILED: could not delete everything in /opt/certfix and /opt/backup/tv-root-kit"
  exit 1
fi
echo "removed /opt/certfix and /opt/backup/tv-root-kit (kit leftovers)"
