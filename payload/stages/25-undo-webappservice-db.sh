export PATH=/usr/bin:/bin:/usr/sbin:/sbin:$PATH
B=/opt/backup/tv-root-kit/webappservice.db.orig
if [ ! -f "$B" ] || [ ! -s "$B" ]; then echo "WEBAPPSERVICE DB UNDO SKIPPED: backup missing"; exit 0; fi
DB=/opt/dbspace/.webappservice.db
rm -f "$DB-journal"
if ! sqlite3 "$DB" ".timeout 5000" ".restore '$B'" >/dev/null 2>&1; then
  echo "webappservice.db is busy - restoring via copy and rename"
  rm -f "$DB.kitnew"
  cp -a "$DB" "$DB.kitnew"
  sqlite3 "$DB.kitnew" ".timeout 5000" ".restore '$B'" 2>&1
  rm -f "$DB.kitnew-journal"
  mv "$DB.kitnew" "$DB"
fi
rm -f "$DB-journal"
sqlite3 "$DB" ".timeout 5000" "DELETE FROM widgetinfo WHERE id IN ('StremioK01','Tzn24MedPl','InetSpd001');" 2>/dev/null
rm -f "$DB-journal"
echo "webappservice.db restored from backup ($(wc -c < "$DB") bytes); kit app rows cleared"
