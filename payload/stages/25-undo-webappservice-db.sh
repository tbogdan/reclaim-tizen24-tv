export PATH=/usr/bin:/bin:/usr/sbin:/sbin:$PATH
DB=/opt/dbspace/.webappservice.db
CLEAR="DELETE FROM widgetinfo WHERE $WAS_KIT_IDS;"
if valid_backup webappservice.db.orig; then
  if same_as_backup webappservice.db.orig "$DB" && [ "$(was_rows "$DB")" = 0 ]; then
    echo "WEBAPPSERVICE DB UNDO SKIPPED: the database is already the original"
    exit 0
  fi
  # without kit rows in the backup there is nothing to clear; its table can even be missing
  [ "$(was_rows "$(backup_path webappservice.db.orig)")" = 0 ] && CLEAR=
  if restore_db webappservice.db.orig "$DB" "$CLEAR" && [ "$(was_rows "$DB")" = 0 ]; then
    echo "webappservice.db restored from backup ($(wc -c < "$DB") bytes); kit app rows cleared"
    exit 0
  fi
  echo "WEBAPPSERVICE DB UNDO FAILED: could not restore the backup. Run the undo again."
  exit 1
fi
rows=
db_ok "$DB" && rows="$(was_rows "$DB")" # a cut database can hide its last rows
if [ "$rows" = 0 ] || { [ ! -s "$DB" ] && ! have_backup webappservice.db.orig; }; then
  echo "WEBAPPSERVICE DB UNDO SKIPPED: no kit app rows in the database, and no valid backup"
  exit 0
fi
# no valid backup: remove only the rows of the kit apps, in a copy
if [ -n "$rows" ] && cp -a "$DB" "$DB.kitnew" && sqlite3 "$DB.kitnew" ".timeout 5000" "$CLEAR" 2>/dev/null && place_db "$DB" && [ "$(was_rows "$DB")" = 0 ]; then
  echo "webappservice.db: kit app rows cleared (no valid backup to restore)"
  exit 0
fi
rm -f "$DB.kitnew" "$DB.kitnew-journal"
echo "WEBAPPSERVICE DB UNDO FAILED: $DB is missing or damaged, or the kit app rows could not be removed, and there is no valid backup. Restart the TV, then run the undo again."
exit 1
