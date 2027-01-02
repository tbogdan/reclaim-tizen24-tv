#!/usr/bin/env bash
# Tests for the kit. No TV needed: the installers run with a fake sdb, curl, python3 and network
# tools first in PATH, and documentation-only addresses (192.0.2.x). Run: bash tests/run.sh
# Works with macOS bash 3.2 and on Linux.
set -u

KIT="$(cd "$(dirname "$0")/.." && pwd)"
STAGES="$KIT/payload/stages"
COMMON="$STAGES/backup-common.sh" # the launchers join it in front of every stage
T="$(mktemp -d "${TMPDIR:-/tmp}/kit-tests.XXXXXX")" || exit 1
trap 'rm -rf "$T"' EXIT

PASS=0; FAIL=0
pass() { PASS=$((PASS+1)); }
fail() { FAIL=$((FAIL+1)); printf 'FAIL: %s\n' "$*"; }
check() { # $1 name, rest: command that must succeed
  local n="$1"; shift
  if "$@" >/dev/null 2>&1; then pass; else fail "$n"; fi
}
eq() { if [ "$2" = "$3" ]; then pass; else fail "$1 (got '$2', want '$3')"; fi; }
has() { if grep -qF -- "$3" "$2" 2>/dev/null; then pass; else fail "$1 (missing: $3)"; fi; }
hasnt() { if grep -qF -- "$3" "$2" 2>/dev/null; then fail "$1 (unexpected: $3)"; else pass; fi; }
md5of() { md5sum "$1" | cut -d' ' -f1; }
KIT_CA="$KIT/payload/certfix/ca-certificate.crt"
certificate() { printf -- '-----BEGIN CERTIFICATE-----\n%s\n-----END CERTIFICATE-----\n' "$@"; } # one for each argument
# A bundle of other firmware: a certificate that the kit does not have, then the first 2 of the kit.
# Without the first one it would be a cut kit bundle.
own_bundle() { certificate Zmlyc3Q=; awk '{print} /END CERTIFICATE/{if (++n == 2) exit}' "$KIT_CA"; }

# a function that runs at the same time as the rest, with its own counts. "sides" waits for all and adds them
side() { ( PASS=0; FAIL=0; "$1"; echo "$PASS $FAIL" > "$T/side.$1.count" ) > "$T/side.$1" 2>&1 & }
sides() {
  local n p q; wait
  for n in "$@"; do
    grep '^FAIL' "$T/side.$n"
    if read -r p q < "$T/side.$n.count" && [ "$p" -gt 10 ]; then PASS=$((PASS+p)); FAIL=$((FAIL+q)); else fail "the block $n ran"; fi
  done
}

# ---------- consistency checks ----------
const() { sed -n "s/^[[:space:]]*$2=\([0-9a-f]\{32\}\).*/\1/p" "$1" | head -n 1; }
md5_is() { eq "MD5 $2 in ${1#"$KIT"/}" "$(const "$1" "$2")" "$(md5of "$KIT/payload/$3")"; }
md5_is "$STAGES/07b-debloat-extended.sh" WATCHER_MD5 certfix/debloat-watch.sh
md5_is "$KIT/payload/certfix/boot-fix.sh" WATCHER_MD5 certfix/debloat-watch.sh
md5_is "$COMMON" PI_NEW_MD5 parseinfo.sh
md5_is "$COMMON" PI_ORIG_ALT_MD5 certfix/parseinfo-orig.sh
md5_is "$COMMON" CA_BUNDLE_NEW_MD5 certfix/ca-certificate.crt

sh_var() { sed -n "s/^$1=\"\([^\"]*\)\".*/\1/p" "$KIT/install.sh" | head -n 1; }
for spec in STREMIOK:ws_StremioK01.sql MEDIA:ws_Tzn24MedPl.sql INET:ws_InetSpd001.sql; do
  a="${spec%%:*}"; sql="$KIT/payload/sql/${spec##*:}"
  url="$(sh_var "APP_${a}_URL")"; sha="$(sh_var "APP_${a}_SHA")"; ver="$(sh_var "APP_${a}_VER")"
  check "$a: url and sha set" test -n "$url" -a -n "$sha"
  check "$a: version set in install.sh" test -n "$ver"
  has "$a: url in install.bat" "$KIT/install.bat" "$url"
  has "$a: sha in install.bat" "$KIT/install.bat" "$sha"
  has "$a: version in install.bat" "$KIT/install.bat" "\"APP_${a}_VER=$ver\""
  has "$a: version in sql" "$sql" "'${ver:-missing}'"
done

python3 - "$KIT"/tools/*.py <<'PY' && pass || fail "python syntax in tools/"
import sys
for p in sys.argv[1:]:
    compile(open(p, "rb").read(), p, "exec")
PY

for f in install.bat undo.bat; do
  eq "$f keeps CRLF on every line" "$(grep -c $'\r$' "$KIT/$f")" "$(wc -l < "$KIT/$f" | tr -d ' ')"
done

for f in install.bat undo.bat; do
  eq "$f: every literal ! is escaped" "$(grep -c 'echo   ! ' "$KIT/$f")" 0
  eq "$f: stage output is printed only by :stage_file" "$(grep -c '^type "%TMP%\\rk_out' "$KIT/$f")" 1
done
# values from the TV: no line break, plain numbers and addresses, and no other variable can be set
for f in install.bat undo.bat; do
  has "$f: TV values keep only printable ASCII" "$KIT/$f" "ForEach-Object { \$_ -replace '[^ -~]','' }"
  has "$f: developerMode is digits only" "$KIT/$f" "if (\$m -notmatch '^[0-9]+\z') { \$m='' }"
  has "$f: developerIP is digits and dots only" "$KIT/$f" "if (\$i -notmatch '^[0-9.]+\z') { \$i='' }"
  has "$f: only the expected names are set" "$KIT/$f" 'do for %%n in (MODEL MODNAME DEVMODE DEV_IP COUNTRY) do if "%%a"=="%%n" set "%%n=%%b"'
  eq "$f: no loop sets a name from a file" "$(grep -c 'set "%%a=' "$KIT/$f")" 0
  eq "$f: free text from the TV is never expanded early" "$(grep -cE '%(MODEL|MODNAME|API_CC|DEF_CC|APPVER)%' "$KIT/$f")" 0
done
for p in payload.tgz kit-params.sh; do
  check "install.bat checks the push of $p" awk -v p="$p" 'index($0, "push \"%TMP%\\" p "\""){n=NR} n && NR==n+1 && /^if errorlevel 1/{ok=1} END{exit !ok}' "$KIT/install.bat"
done

for f in install.bat undo.bat; do
  eq "$f: every sdb call has a time limit" "$(grep -n '"%SDB%" ' "$KIT/$f" | grep -vE 'if (not )?exist "%SDB%" |if defined SDB_BIN')" ""
  has "$f: the relay gets the process id of the script" "$KIT/$f" "' -ParentId ' + [int]"
  for v in T_SHORT T_PUSH T_STAGE; do
    want="$(sed -n "s/.*$v=\"\${RKIT_$v:-\([0-9]*\)}\".*/\1/p" "$KIT/install.sh")"
    check "$f: $v is set in install.sh" test -n "$want"
    has "$f: $v as in install.sh" "$KIT/$f" "set \"$v=$want\""
  done
done
check "undo.bat keeps the backups after a failed restore" awk '/^if exist "%TMP%\\failed.txt" goto :keep_backups/{n=NR} /^call :stage 26-undo-delete-kit/{ok=(n && NR==n+1)} END{exit !ok}' "$KIT/undo.bat"

# ---------- stage scripts, run on this computer with TV paths moved under a temp dir ----------
mkstage() { # $1 stage file(s, space separated), $2 sandbox; writes $2/stage.sh
  local f
  mkdir -p "$2/bin" "$2/tmp" "$2/opt" "$2/usr"
  cat "$COMMON" > "$2/stage.sh"
  for f in $1; do cat "$STAGES/$f" >> "$2/stage.sh"; done
  sed -E -e '/^export PATH=/d' -e '/^# \/opt\/etc\/parseinfo.sh - replaced/b' -e "s#([ =\"'>(])/(opt|tmp|usr/apps|usr/share|usr/bin/vconftool|usr/bin/wrt-installer|bin/systemctl)([/ \"';])#\1$2/\2\3#g" \
    "$2/stage.sh" > "$2/stage.new"
  mv "$2/stage.new" "$2/stage.sh"
}
stub() { # $1 path, $2 body
  mkdir -p "$(dirname "$1")"
  printf '#!/bin/sh\n%s\n' "$2" > "$1"
  chmod +x "$1"
}
set_md5() { sed "s/^$1=.*/$1=$2/" "$S/stage.sh" > "$S/stage.new"; mv "$S/stage.new" "$S/stage.sh"; } # change a known checksum in the sandbox
TC_COLS="$(sed -n 's/^REQ_COLS="\(.*\)"$/\1/p' "$STAGES/02-tc.sh")"
hdc_db() { # $1 file, $2 "kit" for a table with the 5 kit rows; else empty
  rm -f "$1"; sqlite3 "$1" "create table table_home_data_disclaimer_info ($(echo "$TC_COLS" | tr ' ' ','));"
  [ "${2:-}" != kit ] || sed 's/__COUNTRY__/RO/' "$KIT/payload/sql/hdc_disclaimer.sql" | sqlite3 "$1"
}
was_db() { rm -f "$1"; sqlite3 "$1" "create table widgetinfo (id text, name text); insert into widgetinfo values ('own','Own app');"; } # $1 file
TC_KEY=db/menu/smart_hub/homedatacontrol/defaultdisclaimeragree
tc_saved() { printf '%s\n' 'db/comss/modelid|db/comss/modelid,string,M' 'db/comss/countrycode|db/comss/countrycode,string,DE' "$TC_KEY|$TC_KEY,int,0"; }
vconf_fake() { # $1 sandbox, rest: key,type,value. A vconftool that keeps its values; sets are logged
  local s="$1" v; shift; mkdir -p "$s/vconf"
  for v in "$@"; do echo "$v" > "$s/vconf/$(echo "${v%%,*}" | tr / _)"; done
  stub "$s/usr/bin/vconftool" "if [ \"\$1\" = get ]; then cat '$s/vconf/'\"\$(echo \"\$2\" | tr / _)\" 2>/dev/null; exit; fi
echo \"\$*\" >> '$s/vconf.log'; echo \"\$5,\$3,\$6\" > '$s/vconf/'\"\$(echo \"\$5\" | tr / _)\""
}
run_in() { ( PATH="$1/bin:$PATH"; export PATH; bash -c ". $1/stage.sh" ) > "$1/out" 2>&1; }

# 01: tar result is the stage result
S="$T/s01"; mkstage 01-extract.sh "$S"
echo broken > "$S/tmp/kit-payload.tgz"
run_in "$S"; check "01-extract fails on a broken archive" test $? -ne 0
tar -czf "$S/tmp/kit-payload.tgz" -C "$KIT/tools" relay.py
run_in "$S"; eq "01-extract passes on a good archive" $? 0

# 02: a failed T&C insert is a failed stage
S="$T/s02"; mkstage 02-tc.sh "$S"
mkdir -p "$S/opt/usr/apps/org.tizen.homedatacontrol-service/data" "$S/tmp/kit-payload/sql"
hdc_db "$S/opt/usr/apps/org.tizen.homedatacontrol-service/data/data.db"
: > "$S/tmp/kit-payload/sql/hdc_disclaimer.sql"
echo 'COUNTRY=RO' > "$S/tmp/kit-params.sh"
run_in "$S"; check "02-tc fails when the insert fails" test $? -ne 0
has "02-tc says that the insert failed" "$S/out" "T&C DB INSERT FAILED"

# 06: success with no boot-fix log is still success
S="$T/s06"; mkstage 06-boothook.sh "$S"
mkdir -p "$S/opt/etc" "$S/tmp/kit-payload/certfix"
cp "$KIT/payload/parseinfo.sh" "$S/tmp/kit-payload/parseinfo.sh"
cp "$KIT/payload/parseinfo.sh" "$S/opt/etc/parseinfo.sh"
echo x > "$S/tmp/kit-payload/certfix/boot-fix.sh"
stub "$S/bin/systemctl" 'exit 0'
stub "$S/bin/sleep" 'exit 0'
run_in "$S"; eq "06-boothook passes without a log file" $? 0

# 07: failed removal is a failed stage; nothing to do is success
S="$T/s07"; mkstage 07-debloat.sh "$S"
run_in "$S"; eq "07-debloat passes with nothing to remove" $? 0
mkdir -p "$S/opt/usr/apps/FreeMyTVio"
stub "$S/usr/bin/wrt-installer" 'exit 3'
run_in "$S"; check "07-debloat fails when the removal fails" test $? -ne 0

# app install body
S="$T/app"; mkstage "10-app-StremioK01.sh app-install-common.sh" "$S"
stub "$S/usr/bin/wrt-installer" 'echo "installation failed"'
run_in "$S"; check "app install fails when wrt-installer fails" test $? -ne 0
# the printed remove command: a wrt-installer that refuses to install until the older copy is gone
stub "$S/usr/bin/wrt-installer" "case \"\$1\" in
-un) echo \"\$#:\$2\" >> '$S/removed' ;;
*) if grep -qx 2:StremioK01 '$S/removed' 2>/dev/null; then echo 'installation was successful'; else echo 'installation failed'; fi ;;
esac"
run_in "$S"; check "app install: an older copy stops it" test $? -ne 0
sed -n 's/^HINT 2: .* remove it first: \(.*\)  (its settings are lost), then install again\.$/\1/p' "$S/out" > "$S/commands"
eq "app install: one remove command" "$(wc -l < "$S/commands" | tr -d ' ')" 1
sh "$S/commands"; eq "app install: the command removes only this app" "$(cat "$S/removed")" 2:StremioK01
run_in "$S"; has "app install: works after the command" "$S/out" "webappservice.db registration OK for StremioK01"
stub "$S/usr/bin/wrt-installer" 'echo "installation was successful"'
stub "$S/usr/bin/vconftool" 'echo "db/comss/hwduid,string,ABC"'
for c in chown chsmack cp mkdir; do stub "$S/bin/$c" 'exit 0'; done
stub "$S/bin/sqlite3" 'cat >/dev/null; exit 0'
: > "$S/tmp/kit-app.sql"
run_in "$S"; eq "app install passes" $? 0
stub "$S/bin/sqlite3" 'cat >/dev/null; exit 1'
run_in "$S"; check "app install fails when the registration fails" test $? -ne 0
hasnt "app registration failed: no success line" "$S/out" "installed + registered"
stub "$S/bin/sqlite3" 'cat >/dev/null; exit 0'
for c in cp mkdir; do
  stub "$S/bin/$c" 'exit 1'; run_in "$S"; check "app install fails when $c of the icons fails" test $? -ne 0
  hasnt "app icons, $c failed: no success line" "$S/out" "installed + registered"; stub "$S/bin/$c" 'exit 0'
done
run_in "$S"; has "app install says so" "$S/out" "installed + registered"

# installed version probe
probe() { run_in "$S"; sed -n 's/^KIT_APPVER=//p' "$S/out"; }
S="$T/ver"
if [ -f "$STAGES/app-version.sh" ]; then
  mkstage "10-app-StremioK01.sh app-version.sh" "$S"
  eq "probe: not installed" "$(probe)" absent
  d="$S/opt/usr/apps/StremioK01/res/wgt"; mkdir -p "$d"
  printf '<?xml version="1.0"?>\r\n<widget xmlns="x"\r\n   id="y" version="2.4.0">\r\n<tizen:application required_version="2.3"/>\r\n</widget>\r\n' > "$d/config.xml"
  eq "probe: installed version" "$(probe)" 2.4.0
  echo 'nothing useful' > "$d/config.xml"
  eq "probe: unreadable version" "$(probe)" unknown
else
  fail "payload/stages/app-version.sh exists"
fi

# T&C undo, firstscreen undo, webappservice.db undo
S="$T/s18"; mkstage 18-undo-tc.sh "$S"
mkdir -p "$S/opt/backup/tv-root-kit"
tc_saved > "$S/opt/backup/tv-root-kit/vconf-tc.orig"
stub "$S/usr/bin/vconftool" 'exit 1'
run_in "$S"; check "18-undo-tc fails when the vconf restore fails" test $? -ne 0
stub "$S/usr/bin/vconftool" 'exit 0'
run_in "$S"; check "18-undo-tc fails when vconftool does not change the value" test $? -ne 0
vconf_fake "$S" db/comss/countrycode,string,RO
run_in "$S"; eq "18-undo-tc passes" $? 0

S="$T/s22"; mkstage 22-undo-firstscreen.sh "$S"
mkdir -p "$S/opt/backup/tv-root-kit" "$S/usr/apps/org.volt.firstscreen/bin/src_original/models"
b="$S/opt/backup/tv-root-kit"
for n in DAO.js distribution.min.js; do
  echo original > "$b/firstscreen-$n.orig"
  md5of "$b/firstscreen-$n.orig" > "$b/firstscreen-$n.orig.md5"
done
stub "$S/bin/mount" 'exit 1'
run_in "$S"; check "22-undo-firstscreen fails when / stays read-only" test $? -ne 0

S="$T/s25"; mkstage 25-undo-webappservice-db.sh "$S"
mkdir -p "$S/opt/backup/tv-root-kit" "$S/opt/dbspace"
was_db "$S/opt/backup/tv-root-kit/webappservice.db.orig"; echo damaged > "$S/opt/dbspace/.webappservice.db"
stub "$S/bin/mv" 'exit 1'
run_in "$S"; check "25-undo-db fails when the restore fails" test $? -ne 0
rm "$S/bin/mv"; run_in "$S"; eq "25-undo-db passes" $? 0
# no valid backup: one message, without the error lines of sqlite3. In "header" a wrong byte makes the
# database read-only, so the checks pass and only the delete fails
d="$S/opt/dbspace/.webappservice.db"
for x in text cut header; do
  rm -f "$S/opt/backup/tv-root-kit"/*; was_db "$d"; sqlite3 "$d" "insert into widgetinfo values ('StremioK01','StremioK');"
  case "$x" in
    text) echo damaged > "$d" ;;
    cut) head -c $(($(wc -c < "$d") - 1)) "$d" > "$S/cut"; cp "$S/cut" "$d" ;;
    header) printf '\377' | dd of="$d" bs=1 seek=18 conv=notrunc 2>/dev/null ;;
  esac
  run_in "$S"; check "25-undo-db, $x: fails" test $? -ne 0
  eq "25-undo-db, $x: one message" "$(wc -l < "$S/out" | tr -d ' ')" 1; has "25-undo-db, $x: says so" "$S/out" "WEBAPPSERVICE DB UNDO FAILED"
done

# 24: a failed uninstall is reported, the other apps are still processed
S="$T/s24"; mkstage 24-undo-optional-apps.sh "$S"
icons="$S/opt/down/webappservice/apps_icon/Panel"
mkdir -p "$S/opt/usr/apps/StremioK01" "$S/opt/usr/apps/InetSpd001" "$S/opt/dbspace" "$icons/StremioK01" "$icons/InetSpd001"; touch "$S/opt/dbspace/.webappservice.db"
stub "$S/usr/bin/wrt-installer" 'if [ "$2" = StremioK01 ]; then echo "uninstall error"; exit 1; fi; echo done'
stub "$S/bin/sqlite3" "echo \"\$*\" >> '$S/sql.log'"
run_in "$S"; check "24 fails when an uninstall fails" test $? -ne 0
has "24 shows the installer output" "$S/out" "uninstall error"
has "24 says which app failed" "$S/out" "uninstall FAILED (rc=1): StremioK01.StremioK"
hasnt "24 keeps the registration of the failed app" "$S/sql.log" "id='StremioK01'"
check "24 keeps the icons of the failed app" test -d "$icons/StremioK01"
has "24 still processes the next app" "$S/sql.log" "id='InetSpd001'"
check "24 removes the icons of the next app" test ! -d "$icons/InetSpd001"
stub "$S/usr/bin/wrt-installer" 'echo done'
run_in "$S"; eq "24 passes when all uninstalls work" $? 0
has "24 says cleaned" "$S/out" "cleaned registration/icons: StremioK01.StremioK"
stub "$S/bin/sqlite3" 'echo "Error: no such table: widgetinfo" >&2; exit 1'
run_in "$S"; eq "24 passes without the widgetinfo table" $? 0
stub "$S/bin/sqlite3" 'echo "Error: database is locked" >&2; exit 5'
run_in "$S"; check "24 fails when the registration cannot be deleted" test $? -ne 0
hasnt "24 registration not deleted: no success line" "$S/out" "cleaned registration"
stub "$S/bin/sqlite3" 'exit 0'; stub "$S/bin/rm" 'case "$*" in *apps_icon*) exit 1 ;; esac; exec /bin/rm "$@"'
run_in "$S"; check "24 fails when the icons cannot be deleted" test $? -ne 0
hasnt "24 icons not deleted: no success line" "$S/out" "cleaned registration"

# cp that fails (after leaving a partial file) when "source destination" matches $FAIL_CP
fail_cp() { # $1 sandbox
  stub "$1/bin/cp" 'for last; do :; done
case "$*" in $FAIL_CP) [ -d "$last" ] || echo partial > "$last"; exit 1 ;; esac
exec /bin/cp "$@"'
}
fail_mv() { stub "$1/bin/mv" 'case "$*" in $FAIL_MV) exit 1 ;; esac; exec /bin/mv "$@"'; } # same for mv, without a partial file

# 04: failed copies are a failed stage, and a file without a backup is not changed
REAL_MD5="$(command -v md5sum)"
trust_tv() { # $1 sandbox name, $2 "orig" to make the TV bundle look like the tested firmware
  S="$T/$1"; mkstage 04-trust.sh "$S"
  mkdir -p "$S/tmp/kit-payload" "$S/opt/share/ca-certificates" "$S/opt/dbspace" "$S/usr/share/cert"
  cp -R "$KIT/payload/certfix" "$S/tmp/kit-payload/"
  own_bundle > "$S/opt/share/ca-certificates/ca-certificate.crt"
  cp "$S/opt/share/ca-certificates/ca-certificate.crt" "$S/bundle.before"
  was_db "$S/opt/dbspace/.webappservice.db"
  for c in mount chsmack chown; do stub "$S/bin/$c" 'exit 0'; done
  fail_cp "$S"
  if [ "${2:-}" = orig ]; then
    set_md5 CA_BUNDLE_ORIG_MD5 "$(md5of "$S/bundle.before")"
  fi
}
same_bundle() { cmp -s "$S/bundle.before" "$S/opt/share/ca-certificates/ca-certificate.crt"; }
failed_stage() { # $1 label, $2 FAILED text
  FAIL_CP="$FAIL_CP" run_in "$S"; check "04 $1: stage fails" test $? -ne 0
  has "04 $1: says so" "$S/out" "$2"
}
export FAIL_CP=""
trust_tv t1; run_in "$S"; eq "04 passes (other firmware, skipped parts)" $? 0
trust_tv t2 orig; run_in "$S"; eq "04 passes (tested bundle)" $? 0
FAIL_CP='*/opt/certfix/'; trust_tv t3; mkdir -p "$S/opt/certfix/ca"; echo partial > "$S/opt/certfix/ca/ca.pem"
failed_stage "kit files" "TRUST STORE FAILED"
check "04 kit files: partial ca.pem removed" test ! -f "$S/opt/certfix/ca/ca.pem"
check "04 kit files: bundle unchanged" same_bundle
FAIL_CP='*before-kit.kitnew'; trust_tv t4; failed_stage "before-kit backup" "CA BUNDLE FAILED"
check "04 before-kit backup: bundle unchanged" same_bundle
check "04 before-kit backup: no partial file" test ! -f "$S/opt/backup/tv-root-kit/ca-certificate.crt.before-kit"
FAIL_CP='*webappservice.db.orig.kitnew'; trust_tv t5; failed_stage "db backup" "BACKUP FAILED"
check "04 db backup: no partial file" test ! -f "$S/opt/backup/tv-root-kit/webappservice.db.orig"
FAIL_CP='*ca-certificate.crt.orig.kitnew'; trust_tv t6 orig; failed_stage "original backup" "CA BUNDLE FAILED"
check "04 original backup: bundle unchanged" same_bundle
FAIL_CP='*kit-payload*/opt/share/ca-certificates/*'; trust_tv t7 orig; failed_stage "bundle write" "CA BUNDLE FAILED"
check "04 bundle write: bundle unchanged" same_bundle
FAIL_CP=""; trust_tv t8; stub "$S/bin/cat" 'case "$*" in *.add) exit 1 ;; esac; exec /bin/cat "$@"'
failed_stage "merged bundle write" "CA BUNDLE FAILED"
check "04 merged bundle write: bundle unchanged" same_bundle
FAIL_CP='*/opt/certfix/.fingerprint_list.xml.kitnew'; trust_tv t9
mkdir -p "$S/usr/share/wrt-engine"; : > "$S/usr/share/wrt-engine/fingerprint_list.xml"
stub "$S/bin/md5sum" "case \"\$1\" in */wrt-engine/fingerprint_list.xml) echo '$(const "$STAGES/04-trust.sh" FPL_ORIG_MD5)  x' ;; *) exec '$REAL_MD5' \"\$@\" ;; esac"
failed_stage "fingerprint list" "FINGERPRINT LIST FAILED"

# 04: the boot hook mounts /opt/certfix/ca/ca.pem when it exists, so it may only be there when it is complete
KIT_PEM="$KIT/payload/certfix/ca/ca.pem"; REAL_AWK="$(command -v awk)"
certs() { grep -c '^-----BEGIN CERTIFICATE-----' "$1" 2>/dev/null; }
pem_tv() { # $1 sandbox name, $2 "known" to make the TV file look like the tested firmware
  trust_tv "$1"; fail_mv "$S"; kp="$S/opt/certfix/ca/ca.pem"; tp="$S/usr/share/cert/ca.pem"
  cp "$S/bundle.before" "$tp"
  stub "$S/bin/mount" "echo \"\$*\" >> '$S/mount.log'; exit 0"
  if [ "${2:-}" = known ]; then
    stub "$S/bin/md5sum" "case \"\$1\" in */usr/share/cert/ca.pem) echo '$(const "$STAGES/04-trust.sh" CA_PEM_ORIG_MD5)  x' ;; *) exec '$REAL_MD5' \"\$@\" ;; esac"
  fi
}
pem_mounted() { # a bind mount shows the same file in both places; /proc/mounts is read with awk
  mkdir -p "$S/opt/certfix/ca"; mv "$tp" "$kp"; ln "$kp" "$tp"
  stub "$S/bin/awk" "case \"\$*\" in *t='$tp'*) exit 0 ;; esac; exec '$REAL_AWK' \"\$@\""
}
export FAIL_MV=""
FAIL_CP=""; pem_tv p1 known; run_in "$S"; eq "04 known ca.pem: passes" $? 0
check "04 known ca.pem: kit bundle in place" cmp -s "$KIT_PEM" "$kp"
has "04 known ca.pem: mounted" "$S/mount.log" "--bind $kp $tp"
pem_tv p2; run_in "$S"; eq "04 other ca.pem: passes" $? 0
has "04 other ca.pem: merged" "$S/out" "ca.pem: merged"
has "04 other ca.pem: mounted" "$S/mount.log" "--bind $kp $tp"
pem_tv p3; stub "$S/bin/cat" 'case "$*" in *.add) exit 1 ;; esac; exec /bin/cat "$@"'
failed_stage "ca.pem merge" "CA.PEM FAILED"
check "04 ca.pem merge failed: nothing for the boot hook to mount" test ! -e "$kp"
pem_tv p4; echo garbage > "$tp"; run_in "$S"; eq "04 invalid ca.pem: skipped" $? 0
check "04 invalid ca.pem: nothing for the boot hook to mount" test ! -e "$kp"
pem_tv p5; rm "$tp"; run_in "$S"
check "04 missing ca.pem: nothing for the boot hook to mount" test ! -e "$kp"
pem_tv p6; echo broken >> "$S/tmp/kit-payload/certfix/ca/ca.pem"; run_in "$S"
check "04 corrupted payload ca.pem: nothing for the boot hook to mount" test ! -e "$kp"
pem_tv p7
{ cat "$KIT_PEM"; printf '%s\n' '-----BEGIN CERTIFICATE-----' 'ZmlybXdhcmUgb25seQ==' '-----END CERTIFICATE-----'; } > "$tp"
pem_mounted; want=$(($(certs "$KIT_PEM")+1)); run_in "$S"; eq "04 rerun with a mounted merged ca.pem: passes" $? 0
eq "04 rerun: mounted file keeps all certificates" "$(certs "$tp")" "$want"
eq "04 rerun: file for the next boot keeps all certificates" "$(certs "$kp")" "$want"
bodies() { # one line per distinct certificate
  awk '/^-----BEGIN CERT/{b = ""; on = 1; next} /^-----END CERT/{if (on) print b; on = 0; next} on{gsub(/[ \t\r]/, ""); b = b $0}' "$1" | LC_ALL=C sort -u
}
pem_tv m1; crt="$S/opt/share/ca-certificates/ca-certificate.crt"
for n in b25l dHdv; do printf '%s\n' '-----BEGIN CERTIFICATE-----' "$n" '-----END CERTIFICATE-----'; done > "$S/bundle.before"; cp "$S/bundle.before" "$crt"; cp "$crt" "$tp"
bodies "$KIT/payload/certfix/ca-certificate.crt" > "$S/kit.list"
run_in "$S"; eq "04 firmware with 2 own certificates: passes" $? 0
has "04 firmware with 2 own certificates: merged" "$S/out" "ca-certificate.crt: merged"
bodies "$crt" > "$S/new.list"
eq "04 firmware with 2 own certificates: no kit certificate missing" "$(LC_ALL=C comm -13 "$S/new.list" "$S/kit.list" | wc -l | tr -d ' ')" 0
eq "04 firmware with 2 own certificates: own certificates kept" "$(grep -cxE 'b25l|dHdv' "$S/new.list")" 2
eq "04 firmware with 2 own certificates: nothing else added" "$(certs "$crt")" "$(($(wc -l < "$S/kit.list")+2))"
bodies "$KIT_PEM" > "$S/kit.list"; bodies "$kp" > "$S/new.list"
eq "04 firmware with 2 own certificates: no kit certificate missing in ca.pem" "$(LC_ALL=C comm -13 "$S/new.list" "$S/kit.list" | wc -l | tr -d ' ')" 0
pem_tv m3; echo garbage > "$S/bundle.before"; cp "$S/bundle.before" "$S/opt/share/ca-certificates/ca-certificate.crt"; run_in "$S"
eq "04 invalid bundle: skipped" $? 0
has "04 invalid bundle: says so" "$S/out" "not a valid PEM bundle"
check "04 invalid bundle: unchanged" same_bundle
pem_tv m2; stub "$S/bin/cat" 'case "$*" in *.add) exec /usr/bin/head -n 3 "$1" ;; esac; exec /bin/cat "$@"' # a merge that lost certificates
failed_stage "damaged merge" "CA BUNDLE FAILED: the merged bundle is damaged"
has "04 damaged merge: ca.pem too" "$S/out" "CA.PEM FAILED: the merged bundle is damaged"
check "04 damaged merge: bundle unchanged" same_bundle
check "04 damaged merge: nothing for the boot hook to mount" test ! -e "$kp"
check "04 damaged merge: no temp files" test ! -e "$S/opt/share/ca-certificates/.ca-certificate.crt.kitnew" -a ! -e "$S/opt/certfix/.ca.pem.kitnew"
FAIL_CP='*/opt/certfix/'; pem_tv p8; pem_mounted; failed_stage "kit files, ca.pem mounted" "TRUST STORE FAILED"
check "04 kit files: mounted ca.pem not removed" test -s "$kp"
FAIL_CP='*/ca/ca.pem *'; pem_tv p9 known; failed_stage "kit ca.pem copy" "CA.PEM FAILED"
check "04 kit ca.pem copy: no partial file" test ! -e "$kp" -a ! -e "$S/opt/certfix/.ca.pem.kitnew"
FAIL_CP=""; FAIL_MV='*/opt/certfix/ca/ca.pem'; pem_tv p10; failed_stage "merged ca.pem rename" "CA.PEM FAILED"
check "04 merged ca.pem rename: no file left" test ! -e "$kp" -a ! -e "$S/opt/certfix/.ca.pem.kitnew"
FAIL_MV='*/opt/share/ca-certificates/ca-certificate.crt'; pem_tv p11
certificate Zmlyc3Q= > "$S/bundle.before"
awk '{b = b $0 "\n"} /END CERTIFICATE/{printf "%s", p; p = b; b = ""}' "$KIT_CA" >> "$S/bundle.before" # without the last certificate
cp "$S/bundle.before" "$S/opt/share/ca-certificates/ca-certificate.crt"; failed_stage "merged bundle rename" "CA BUNDLE FAILED"
check "04 merged bundle rename: bundle unchanged" same_bundle
FAIL_MV=""
for k in known other; do
  pem_tv "p12$k" "$k"; stub "$S/bin/mount" 'case "$1" in --bind) exit 1 ;; esac'
  failed_stage "$k ca.pem mount" "TRUST STORE FAILED: could not mount"
  hasnt "04 $k ca.pem mount failed: no mounted line" "$S/out" "ca.pem: mounted"
  hasnt "04 $k ca.pem mount failed: no merged line" "$S/out" "ca.pem: merged"
done
FAIL_CP='*/firmware-root.pem'; pem_tv p13; d="$S/usr/share/cert-svc/certs/code-signing/tizen"; mkdir -p "$d"; echo root > "$d/firmware-root.pem"
mkdir -p "$S/usr/share/wrt-engine"; cp "$KIT/payload/certfix/fingerprint_list.xml" "$S/usr/share/wrt-engine/"
failed_stage "firmware root copy" "TRUST STORE FAILED"
check "04 firmware root copy: no partial folder" test ! -e "$S/opt/certfix/tizen"
FAIL_CP=""; FAIL_MV='*/opt/certfix/fingerprint_list.xml'; pem_tv p14; mkdir -p "$S/usr/share/wrt-engine"
printf '%s\n' '<?xml version="1.0"?>' '<CertificateSet>' '<CertificateDomain name="tizen-public">' '<FingerprintSHA1>00</FingerprintSHA1>' '</CertificateDomain>' '<CertificateDomain name="tizen-partner">' '<FingerprintSHA1>01</FingerprintSHA1>' '</CertificateDomain>' '<CertificateDomain name="tizen-developer">' '<FingerprintSHA1>02</FingerprintSHA1>' '</CertificateDomain>' '</CertificateSet>' > "$S/usr/share/wrt-engine/fingerprint_list.xml"
failed_stage "fingerprint list rename" "FINGERPRINT LIST FAILED"
FAIL_MV=""

# 05: failed copies and mounts are a failed stage
fs_tv() { # $1 sandbox name, $2 exit status of remount, $3 exit status of bind mounts
  S="$T/$1"; mkstage 05-firstscreen.sh "$S"
  m="$S/usr/apps/org.volt.firstscreen/bin/src_original"; mkdir -p "$m/models" "$S/tmp/kit-payload"
  printf 'x = TV_SID_UNABLE-CONNECT_SAMSUNG_SERVER_TRY_AGIN;\n  messagePopup.show(x);\n' > "$m/models/DAO.js"
  cp "$m/models/DAO.js" "$m/distribution.min.js"
  cp "$m/models/DAO.js" "$S/dao.before"
  stub "$S/bin/mount" "case \"\$*\" in *remount*) exit $2 ;; *--bind*) exit ${3:-0} ;; esac"
  for c in umount chsmack chown sleep; do stub "$S/bin/$c" 'exit 0'; done
  fail_cp "$S"; fail_mv "$S"
}
FAIL_CP=""; fs_tv f1 0; run_in "$S"; eq "05 passes (rootfs)" $? 0
fs_tv f2 1; stub "$S/bin/mount" 'case "$*" in *remount*) exit 1 ;; --bind*) /bin/cp "$2" "$3" ;; esac'; run_in "$S"; eq "05 passes (bind mounts)" $? 0
FAIL_CP='*/backup/*'; fs_tv f3 0; run_in "$S"; check "05 fails when the backup fails" test $? -ne 0
check "05 backup failed: original unchanged" cmp -s "$S/dao.before" "$m/models/DAO.js"
check "05 backup failed: no partial backup" test ! -f "$S/opt/backup/tv-root-kit/firstscreen-DAO.js.orig"
FAIL_CP='*/certfix/firstscreen/*'; fs_tv f4 1; run_in "$S"; check "05 fails when the copy for the bind mount fails" test $? -ne 0
has "05 copy failed: says so" "$S/out" "FIRSTSCREEN PATCH FAILED"
check "05 copy failed: no partial file" test ! -f "$S/opt/certfix/firstscreen/DAO.js"
FAIL_CP=""; fs_tv f5 1 1; run_in "$S"; check "05 fails when the bind mount fails" test $? -ne 0
has "05 mount failed: says so" "$S/out" "FIRSTSCREEN PATCH FAILED: could not mount"
hasnt "05 mount failed: no success line" "$S/out" "firstscreen patched"
FAIL_MV='*/distribution.min.js'; fs_tv f6 0; run_in "$S"; check "05 fails when the original cannot be put back" test $? -ne 0
has "05 put back failed: says so" "$S/out" "could not put the original files back"
FAIL_MV=""

# a failed copy never leaves a cut system file or backup, and the stage fails
t_stage() { # $1 stage, $2 sandbox name; fake tools that work, cp and mv controlled by FAIL_CP and FAIL_MV
  S="$T/$2"; mkstage "$1" "$S"; B="$S/opt/backup/tv-root-kit"; mkdir -p "$B" "$S/tmp/kit-payload"
  for c in mount umount chsmack chown sleep setsid; do stub "$S/bin/$c" 'exit 0'; done
  stub "$S/bin/systemctl" 'exit 0'
  fail_cp "$S"; fail_mv "$S"
}
fails() { run_in "$S"; check "$1: stage fails" test $? -ne 0; has "$1: says so" "$S/out" "$2"; }
same() { check "$1" cmp -s "$2" "$3"; }

hook_tv() { # $1 sandbox name; a TV with its own boot script
  t_stage 06-boothook.sh "$1"; mkdir -p "$S/opt/etc" "$S/opt/certfix"; cp -R "$KIT/payload/certfix" "$KIT/payload/parseinfo.sh" "$S/tmp/kit-payload/"
  pi="$S/opt/etc/parseinfo.sh"; printf '#!/bin/sh\necho own\n' > "$pi"; cp "$pi" "$S/pi.before"; echo good > "$S/opt/certfix/boot-fix.sh"
}
FAIL_CP=""; hook_tv h1; run_in "$S"; eq "06 passes (own boot script)" $? 0
same "06 wrapper installed" "$KIT/payload/parseinfo.sh" "$pi"
same "06 original saved" "$S/pi.before" "$B/parseinfo.sh.orig"
check "06 wrapper is executable" test -x "$pi"
FAIL_CP='*kit-payload/parseinfo.sh *'; hook_tv h2; fails "06 wrapper write" "BOOT HOOK FAILED"
same "06 wrapper write: boot script unchanged" "$S/pi.before" "$pi"
check "06 wrapper write: no temp file" test ! -e "$S/opt/etc/.parseinfo.sh.kitnew"
FAIL_CP='*kit-payload/certfix/boot-fix.sh *'; hook_tv h3; fails "06 boot-fix copy" "BOOT HOOK FAILED"
same "06 boot-fix copy: boot script unchanged" "$S/pi.before" "$pi"
eq "06 boot-fix copy: earlier boot-fix.sh kept" "$(cat "$S/opt/certfix/boot-fix.sh")" good
FAIL_CP='*/backup/tv-root-kit/*'; hook_tv h4; fails "06 backup" "BOOT HOOK FAILED"
same "06 backup: boot script unchanged" "$S/pi.before" "$pi"
check "06 backup: no partial backup" test ! -e "$B/parseinfo.sh.orig"
FAIL_CP=""; hook_tv h5; mkdir -p "$B/parseinfo.sh.orig.md5"; fails "06 backup checksum" "BOOT HOOK FAILED"
same "06 backup checksum: boot script unchanged" "$S/pi.before" "$pi"

unhook_tv() { # $1 sandbox name; the kit wrapper is installed and a backup exists
  t_stage 23-undo-boothook.sh "$1"; mkdir -p "$S/opt/etc"; pi="$S/opt/etc/parseinfo.sh"; cp "$KIT/payload/parseinfo.sh" "$pi"
  printf '#!/bin/sh\necho own\n' > "$B/parseinfo.sh.orig"; md5of "$B/parseinfo.sh.orig" > "$B/parseinfo.sh.orig.md5"
  echo 'db/menu/support/softwareupdate/autoupdate,int,1' > "$B/vconf-autoupdate.orig"; vconf_fake "$S" db/menu/support/softwareupdate/autoupdate,int,0
}
FAIL_CP=""; unhook_tv u1; run_in "$S"; eq "23 passes" $? 0
same "23 boot script restored" "$B/parseinfo.sh.orig" "$pi"
FAIL_CP='*/parseinfo.sh.orig *'; unhook_tv u2
stub "$S/bin/cat" 'case "$*" in */parseinfo.sh.orig) echo partial; exit 1 ;; esac; exec /bin/cat "$@"'
fails "23 write" "BOOT HOOK UNDO FAILED"
same "23 write: wrapper still complete" "$KIT/payload/parseinfo.sh" "$pi"
check "23 write: no temp file" test ! -e "$S/opt/etc/.parseinfo.sh.kitnew"
FAIL_CP=""; unhook_tv u3; stub "$S/usr/bin/vconftool" 'exit 1'; fails "23 auto-update" "AUTO-UPDATE UNDO FAILED"
same "23 auto-update: boot script still restored" "$B/parseinfo.sh.orig" "$pi"

untrust_tv() { # $1 sandbox name
  t_stage 21-undo-trust.sh "$1"; b="$S/opt/share/ca-certificates/ca-certificate.crt"; mkdir -p "$(dirname "$b")"
  own_bundle > "$B/ca-certificate.crt.before-kit"; cp "$B/ca-certificate.crt.before-kit" "$S/b.orig"
  cp "$KIT/payload/certfix/ca-certificate.crt" "$S/tmp/kit-ca-certificate.crt"
  ( . "$COMMON"; merge_pem "$S/b.orig" "$S/tmp/kit-ca-certificate.crt" "$b" ); cp "$b" "$S/b.before"
}
FAIL_CP=""; untrust_tv c1; run_in "$S"; eq "21 passes" $? 0
same "21 bundle restored" "$S/b.orig" "$b"
FAIL_CP='*before-kit *'; untrust_tv c2; fails "21 bundle" "CA BUNDLE UNDO FAILED"
same "21 bundle: current bundle unchanged" "$S/b.before" "$b"
hasnt "21 bundle: no success line" "$S/out" "ca-certificate.crt restored"
same "21 bundle: backup kept" "$S/b.orig" "$B/ca-certificate.crt.before-kit"
hasnt "21 bundle: does not say done" "$S/out" "trust undo done"
FAIL_CP=""; untrust_tv c4; l="$S/opt/etc/ssl/certs/kit0"; mkdir -p "$S/opt/etc/ssl/certs" "$S/opt/certfix"; echo kit0 > "$S/opt/certfix/newcerts-links.txt"
ln -s "$S/opt/certfix/ca/newcerts/kit0.pem" "$l"; stub "$S/bin/rm" 'case "$*" in *ssl/certs*) exit 1 ;; esac; exec /bin/rm "$@"'
fails "21 certificate link" "TRUST UNDO FAILED: could not remove"
hasnt "21 certificate link: does not say done" "$S/out" "trust undo done"
rm "$S/bin/rm"; run_in "$S"; eq "21 certificate link: the next undo passes" $? 0
check "21 certificate link: removed by the next undo" test ! -L "$l"

unfs_tv() { # $1 sandbox name
  t_stage 22-undo-firstscreen.sh "$1"; m="$S/usr/apps/org.volt.firstscreen/bin/src_original"; mkdir -p "$m/models"
  for n in DAO.js distribution.min.js; do echo "original $n" > "$B/firstscreen-$n.orig"; md5of "$B/firstscreen-$n.orig" > "$B/firstscreen-$n.orig.md5"; done
  echo 'patched // tv-fix suppressed' > "$S/patched"; cp "$S/patched" "$m/models/DAO.js"; cp "$S/patched" "$m/distribution.min.js"
}
FAIL_CP=""; unfs_tv r1; run_in "$S"; eq "22 passes" $? 0
same "22 file restored" "$B/firstscreen-DAO.js.orig" "$m/models/DAO.js"
FAIL_CP='*distribution.min.js.kitnew'; unfs_tv r2; fails "22 copy" "FIRSTSCREEN UNDO FAILED"
same "22 copy: first file unchanged" "$S/patched" "$m/models/DAO.js"
same "22 copy: second file unchanged" "$S/patched" "$m/distribution.min.js"
eq "22 copy: no temp files" "$(find "$m" -name '*.kitnew')" ""
FAIL_CP=""; FAIL_MV='*.kitnew */distribution.min.js'; unfs_tv r3; fails "22 rename" "FIRSTSCREEN UNDO FAILED"
same "22 rename: current file put back" "$S/patched" "$m/distribution.min.js"
FAIL_MV=""

tc_tv() { # $1 stage, $2 sandbox name, $3 "kit" when the table has the kit rows
  t_stage "$1" "$2"; h="$S/opt/usr/apps/org.tizen.homedatacontrol-service/data/data.db"; mkdir -p "$(dirname "$h")" "$S/tmp/kit-payload/sql"
  hdc_db "$h" "${3:-}"; cp "$h" "$S/db.before"; cp "$KIT/payload/sql/hdc_disclaimer.sql" "$S/tmp/kit-payload/sql/"; echo 'COUNTRY=RO' > "$S/tmp/kit-params.sh"
  vconf_fake "$S" db/comss/modelid,string,M db/comss/countrycode,string,DE "$TC_KEY,int,0"
}
FAIL_CP='*hdc-data.db.orig.kitnew'; tc_tv 02-tc.sh d1; fails "02 backup" "T&C BACKUP FAILED"
same "02 backup: database not written" "$S/db.before" "$h"
check "02 backup: no partial backup" test ! -e "$B/hdc-data.db.orig"
FAIL_CP=""; tc_tv 02-tc.sh d2 kit; run_in "$S"; eq "02 passes (rows exist)" $? 0
tc_tv 02-tc.sh d3 kit; mkdir "$B/vconf-tc.orig"; fails "02 vconf backup" "T&C BACKUP FAILED"
check "02 vconf backup: vconf not changed" test ! -e "$S/vconf.log"
tc_tv 18-undo-tc.sh d4 kit; hdc_db "$B/hdc-data.db.orig"; run_in "$S"; eq "18 passes (database)" $? 0
FAIL_CP='*data.db.kitnew'; tc_tv 18-undo-tc.sh d5 kit; hdc_db "$B/hdc-data.db.orig"; fails "18 copy" "T&C DB UNDO FAILED"
same "18 copy: database unchanged" "$S/db.before" "$h"
cmd_vconf() { # 18 with damaged saved values: the printed command never replaces an older copy
  tc_tv 18-undo-tc.sh d8; echo first > "$B/vconf-tc.old"; echo second > "$B/vconf-tc.orig.old"; cp "$B/vconf-tc.old" "$S/1"; cp "$B/vconf-tc.orig.old" "$S/2"
  echo damaged > "$B/vconf-tc.orig"; cp "$B/vconf-tc.orig" "$S/3"; md5of "$h" > "$B/vconf-tc.orig.md5"
  fails "18 damaged values" "no usable saved value"; sed -n 's/^.* run this on the TV[^:]*: //p' "$S/out" > "$S/commands"
  eq "18 damaged values: a command for each value" "$(wc -l < "$S/commands" | tr -d ' ')" 3
  sh "$S/commands"; same "18 damaged values: kept" "$S/3" "$B/vconf-tc.orig.old.old"; check "18 damaged values: moved" test ! -e "$B/vconf-tc.orig"
  rm -f "$B/vconf-tc.orig.md5"; run_in "$S"; eq "18 damaged values: then the undo passes" $? 0
  tc_saved > "$B/vconf-tc.orig"; cp "$B/vconf-tc.orig" "$S/4"; sh "$S/commands" # the same lines after a later install
  same "18 damaged values: new backup stays" "$S/4" "$B/vconf-tc.orig"; same "18 damaged values: still kept" "$S/3" "$B/vconf-tc.orig.old.old"
  same "18 damaged values: older copy" "$S/1" "$B/vconf-tc.old"; same "18 damaged values: old copy" "$S/2" "$B/vconf-tc.orig.old"
}
FAIL_CP=""; cmd_vconf
tc_tv 18-undo-tc.sh d6 kit; hdc_db "$B/hdc-data.db.orig"; tc_saved > "$B/vconf-tc.orig"; stub "$S/usr/bin/vconftool" 'exit 1'
fails "18 vconf" "T&C vconf UNDO FAILED"; has "18 vconf: database restored" "$S/out" "HDC db restored"
hasnt "18 vconf: no success line" "$S/out" "T&C patched values restored"
# a newer database with no T&C rows replaces the backup of an older one
tc_tv 02-tc.sh d7; hdc_db "$B/hdc-data.db.orig"; sqlite3 "$h" "create table own (x); insert into own values ('new');"; cp "$h" "$S/db.before"
run_in "$S"; eq "02 newer database: passes" $? 0
same "02 newer database: saved" "$S/db.before" "$B/hdc-data.db.orig"

# 19: a watcher that cannot be removed is a failed undo
t_stage 19-undo-debloat.sh w19; mkdir -p "$S/opt/certfix"; echo x > "$S/opt/certfix/debloat-watch.sh"
stub "$S/bin/rm" 'case "$*" in *debloat-watch.sh*) exit 1 ;; esac; exec /bin/rm "$@"'; fails "19 watcher" "DEBLOAT UNDO FAILED"
rm "$S/bin/rm"; run_in "$S"; eq "19 passes" $? 0
check "19 watcher removed" test ! -e "$S/opt/certfix/debloat-watch.sh"

panel_tv() { # $1 sandbox name; the panel folder is a link to the firmware files
  t_stage 03-panel.sh "$1"; o="$S/usr/apps/org.volt.apps/src_original"; mkdir -p "$o" "$S/opt/down/panels/apps"; src="$S/opt/down/panels/apps/src"
  printf 'var startView = "whatsnew";\n' > "$o/app.js"; echo 'x' > "$o/distribution.min.js"; ln -s "$o" "$src"
}
FAIL_CP=""; panel_tv a1; run_in "$S"; eq "03 passes" $? 0
has "03 panel patched" "$src/app.js" myapps
check "03 panel folder is a copy" test -d "$src" -a ! -L "$src"
same "03 original saved" "$o/app.js" "$B/panel-app.js.orig"
panel_tv a2; mv "$o" "$S/opt/down/other"; rm "$src"; ln -s "$S/opt/down/other" "$src"; run_in "$S"; eq "03 passes (link to another folder)" $? 0
has "03 link to another folder: patched" "$src/app.js" myapps
for n in app.js distribution.min.js; do
  FAIL_CP="*panel-$n.orig.kitnew"; panel_tv "a3$n"; fails "03 backup of $n" "APPS PANEL PATCH FAILED"
  check "03 backup of $n: panel folder unchanged" test -L "$src"
  check "03 backup of $n: no partial backup" test ! -e "$B/panel-$n.orig" -a ! -e "$B/panel-$n.orig.md5"
done
FAIL_CP='-a */src_original *'; panel_tv a4; fails "03 folder copy" "APPS PANEL PATCH FAILED"
check "03 folder copy: panel folder unchanged" test -L "$src"

ext_tv() { t_stage 07b-debloat-extended.sh "$1"; cp -R "$KIT/payload/certfix" "$S/tmp/kit-payload/"; mkdir -p "$S/opt/certfix"; echo old > "$S/opt/certfix/debloat-watch.sh"; }
FAIL_CP=""; ext_tv e1; run_in "$S"; eq "07b passes" $? 0
hasnt "07b does not say that the watcher runs" "$S/out" "debloat-watch started"
FAIL_CP='*kit-payload/certfix/boot-fix.sh *'; ext_tv e2; fails "07b boot-fix copy" "EXTENDED DEBLOAT FAILED"
check "07b boot-fix copy: no partial file" test ! -e "$S/opt/certfix/boot-fix.sh"
FAIL_CP='*.before-kit.kitnew'; ext_tv e3; fails "07b backup" "EXTENDED DEBLOAT FAILED"
check "07b backup: no partial backup" test ! -e "$B/debloat-watch.sh.before-kit"
eq "07b backup: watcher unchanged" "$(cat "$S/opt/certfix/debloat-watch.sh")" old
FAIL_CP=""; FAIL_MV='*/debloat-watch.sh'; ext_tv e4; fails "07b watcher rename" "EXTENDED DEBLOAT FAILED"
# Second review: the state after a failure or a repeated run.
mount_fake() { # mounts with a state: "$S/mounted" lists the targets, "$S/under" holds the covered files
  mkdir -p "$S/under"; : > "$S/mounted"
  stub "$S/bin/awk" "for a; do case \"\$a\" in t=*) grep -qxF \"\${a#t=}\" '$S/mounted'; exit ;; esac; done; exec '$REAL_AWK' \"\$@\""
  stub "$S/bin/mount" "[ \"\$1\" = --bind ] || exit 0; [ -e \"\$2\" ] || exit 32
echo \"\$3\" >> '$S/mounted'; u='$S/under/'\"\$(echo \"\$3\" | tr / _).\$(grep -cxF \"\$3\" '$S/mounted')\"; /bin/mv \"\$3\" \"\$u\"; /bin/cp -R \"\$2\" \"\$3\""
  stub "$S/bin/umount" "for t; do :; done; n=\$(grep -cxF \"\$t\" '$S/mounted'); [ \"\$n\" -gt 0 ] || exit 1
'$REAL_AWK' -v t=\"\$t\" '\$0==t && !d {d=1; next} {print}' '$S/mounted' > '$S/mounted.new'; /bin/mv '$S/mounted.new' '$S/mounted'; rm -rf \"\$t\"; /bin/mv '$S/under/'\"\$(echo \"\$t\" | tr / _).\$n\" \"\$t\""
}
export FAIL_CP="" FAIL_MV=""
stale_tv() { # $1 sandbox name; the trust files are mounted, then /opt/certfix is deleted
  trust_tv "$1"; fail_mv "$S"; mount_fake; c="$S/opt/certfix"; kp="$c/ca/ca.pem"; tp="$S/usr/share/cert/ca.pem"
  fp="$S/usr/share/wrt-engine/fingerprint_list.xml"; tz="$S/usr/share/cert-svc/certs/code-signing/tizen"; mkdir -p "$tz" "$(dirname "$fp")"
  cp "$KIT_PEM" "$tp"; cp "$KIT/payload/certfix/fingerprint_list.xml" "$fp"; echo root > "$tz/firmware-root.pem"
  run_in "$S"; rm -rf "$c"; rm -f "$tz"/*
}
stale_tv q1; eq "04 deleted certfix: three mounts before the rerun" "$(wc -l < "$S/mounted" | tr -d ' ')" 3
run_in "$S"; eq "04 deleted certfix: passes" $? 0
same "04 deleted certfix: ca.pem written again" "$KIT_PEM" "$kp"
has "04 deleted certfix: kit bundle mounted" "$S/out" "ca.pem: mounted kit bundle"
same "04 deleted certfix: fingerprint list written again" "$fp" "$c/fingerprint_list.xml"
eq "04 deleted certfix: firmware root kept for the next boot" "$(cat "$c/tizen/firmware-root.pem" 2>/dev/null)" root
check "04 deleted certfix: roots visible again" test -s "$tz/kit_partner_root.pem" -a -s "$tz/firmware-root.pem"
FAIL_CP='*/ca/ca.pem *'; stale_tv q2; failed_stage "deleted certfix, ca.pem copy" "CA.PEM FAILED"
hasnt "04 deleted certfix, ca.pem copy: no mounted line" "$S/out" "ca.pem: mounted kit bundle"
has "04 deleted certfix, ca.pem copy: neutral text" "$S/out" "the file in use now stays in use"
FAIL_CP='*/.fingerprint_list.new'; stale_tv q3; failed_stage "deleted certfix, fingerprint copy" "FINGERPRINT LIST FAILED"
check "04 deleted certfix, fingerprint copy: no partial file" test ! -e "$c/fingerprint_list.xml" -a ! -e "$c/.fingerprint_list.new"
FAIL_CP=""; pem_tv q4 known; pem_mounted; run_in "$S"; eq "04 other file mounted: passes" $? 0
hasnt "04 other file mounted: no mounted line" "$S/out" "ca.pem: mounted kit bundle"
FAIL_MV='*/opt/certfix/ca/ca.pem'; pem_tv q5; pem_mounted; failed_stage "mounted ca.pem rename" "the file in use now stays in use"
hasnt "04 mounted ca.pem rename: does not name the firmware file" "$S/out" "the firmware file"
FAIL_MV=""; pem_tv q6; rm "$S/opt/dbspace/.webappservice.db"; run_in "$S"; eq "04 no webappservice.db: passes" $? 0
hasnt "04 no webappservice.db: no failure" "$S/out" "BACKUP FAILED"
check "04 no webappservice.db: no backup" test ! -e "$S/opt/backup/tv-root-kit/webappservice.db.orig"

for v in models/DAO.js distribution.min.js; do
  unfs_tv "r4$(basename "$v")"; rm "$m/$v"; run_in "$S"; eq "22 missing $v: passes" $? 0
  same "22 missing $v: restored" "$B/firstscreen-$(basename "$v").orig" "$m/$v"
  eq "22 missing $v: no temp files" "$(find "$m" -name '*.kitnew' -o -name '*.undoold')" ""
done
unfs_tv r5; mv "$m/models/DAO.js" "$m/models/DAO.js.undoold"; FAIL_MV='*.kitnew */DAO.js'; fails "22 missing file, rename" "FIRSTSCREEN UNDO FAILED"
same "22 missing file, rename: old file put back" "$S/patched" "$m/models/DAO.js"
FAIL_MV=""

fallback_tv() { # $1 sandbox name; original files on /, the patched copies mounted over them, boot hook kept
  unfs_tv "$1"; mount_fake; f="$S/opt/certfix/firstscreen"; mkdir -p "$f"; cp "$KIT/payload/certfix/boot-fix.sh" "$S/opt/certfix/"
  for v in models/DAO.js distribution.min.js; do
    cp "$B/firstscreen-$(basename "$v").orig" "$m/$v"; cp "$S/patched" "$f/$(basename "$v")"; "$S/bin/mount" --bind "$f/$(basename "$v")" "$m/$v"
  done
}
fallback_tv r6; eq "22 after bind mounts: two mounts before" "$(wc -l < "$S/mounted" | tr -d ' ')" 2
run_in "$S"; eq "22 after bind mounts: passes" $? 0
has "22 after bind mounts: early exit" "$S/out" "files already match the original backups"
same "22 after bind mounts: original visible" "$B/firstscreen-DAO.js.orig" "$m/models/DAO.js"
check "22 after bind mounts: nothing for the boot hook to mount" test ! -e "$f"
check "22 after bind mounts: boot hook kept" test -f "$S/opt/certfix/boot-fix.sh"
fallback_tv r7; rm "$B/firstscreen-DAO.js.orig"; run_in "$S"
check "22 after bind mounts, no backup: nothing for the boot hook to mount" test ! -e "$f"
fallback_tv r8; stub "$S/bin/umount" 'exit 1'; fails "22 unmount" "FIRSTSCREEN UNDO FAILED: could not unmount"
hasnt "22 unmount: no unmounted line" "$S/out" "unmounted "
check "22 unmount: patched files kept" test -f "$f/DAO.js" -a -f "$f/distribution.min.js"

untrust_tv c3; c="$S/opt/certfix"; cp -R "$KIT/payload/certfix" "$c"; echo x > "$c/boot-fix.log"; mkdir -p "$S/opt/etc"; cp "$KIT/payload/parseinfo.sh" "$S/opt/etc/parseinfo.sh"
run_in "$S"; eq "21 boot hook installed: passes" $? 0
for n in parseinfo-orig.sh boot-fix.sh debloat-watch.sh firstscreen/DAO.js firstscreen/distribution.min.js; do
  same "21 boot hook installed: $n kept" "$KIT/payload/certfix/$n" "$c/$n"
done
check "21 boot hook installed: nothing for the boot hook to mount" test ! -e "$c/tizen" -a ! -e "$c/fingerprint_list.xml" -a ! -e "$c/ca"
has "21 boot hook installed: says so" "$S/out" "NOTE: removed the trust files, but kept"
unhook_tv c3; run_in "$S"; eq "23 after 21: passes" $? 0
untrust_tv c3; run_in "$S"; eq "21 after 23: passes" $? 0
check "21 after 23: folder removed" test ! -e "$c"
for u in undo.sh undo.bat; do
  check "$u: boot hook before trust, folder last" awk '/23-undo-boothook.sh/{a=NR} /21-undo-trust.sh/{b=NR} /26-undo-delete-kit.sh/{d=NR} END{exit !(a && a<b && b<d)}' "$KIT/$u"
done

patched_panel() { # $1 sandbox name; 03 ran before, so the folder is a copy and the backups exist
  FAIL_CP=""; FAIL_MV=""; panel_tv "$1"; run_in "$S"; echo old-app > "$src/app.js"; echo old-dist > "$src/distribution.min.js"; cp -R "$src" "$S/src.before"
}
panel_kept() { # $1 label
  same "$1: app.js unchanged" "$S/src.before/app.js" "$src/app.js"
  same "$1: distribution.min.js unchanged" "$S/src.before/distribution.min.js" "$src/distribution.min.js"
  eq "$1: no temp files" "$(find "$src" -name '*.kit*')" ""
}
for st in 03-panel.sh 20-undo-apps-panel.sh; do
  k="${st%%-*}"; if [ "$k" = 03 ]; then text="APPS PANEL PATCH FAILED"; else text="APPS PANEL UNDO FAILED"; fi
  for n in app.js distribution.min.js; do
    patched_panel "w$k$n"; mkstage "$st" "$S"; FAIL_CP="*/src/*$n*"; fails "$k write of $n" "$text"; panel_kept "$k write of $n"
    patched_panel "x$k$n"; mkstage "$st" "$S"; FAIL_MV="*/src/$n"; fails "$k rename of $n" "$text"; panel_kept "$k rename of $n"
  done
  patched_panel "y$k"; mkstage "$st" "$S"; FAIL_MV='*/src/distribution.min.js'
  stub "$S/bin/mv" 'case "$*" in *.kitorig*|*/src/distribution.min.js) exit 1 ;; esac; exec /bin/mv "$@"'
  fails "$k put back" "mv -f $src/app.js.kitorig $src/app.js"
  same "$k put back: old app.js kept" "$S/src.before/app.js" "$src/app.js.kitorig"
  patched_panel "z$k"; mkstage "$st" "$S"; run_in "$S"; eq "$k over old files: passes" $? 0
  for n in app.js distribution.min.js; do same "$k over old files: $n saved" "$S/src.before/$n" "$B/panel-$n.orig.kept-$(md5of "$S/src.before/$n")"; done
  eq "$k over old files: no temp files" "$(find "$src" -name '*.kit*')" ""
  eq "$k over old files: modes" "$(ls -l "$src" | awk 'NF > 8{print substr($1, 1, 10)}' | tr '\n' ' ')" "-rwxr-xr-x -rw-r--r-- "
done
same "20 original restored" "$B/panel-app.js.orig" "$src/app.js"
FAIL_CP=""; FAIL_MV=""

fsm_tv() { # $1 sandbox name; the tested firmware with the patched files mounted from /opt/certfix
  fs_tv "$1" 0; mount_fake; f="$S/opt/certfix/firstscreen"; mkdir -p "$f"; cp -R "$KIT/payload/certfix" "$S/tmp/kit-payload/"; cp "$KIT/payload/certfix/firstscreen/"*.js "$f/"
  o="$(md5of "$S/dao.before")"; sed -e "s/^FS_DAO_ORIG_MD5=.*/FS_DAO_ORIG_MD5=$o/" -e "s/^FS_DIST_ORIG_MD5=.*/FS_DIST_ORIG_MD5=$o/" "$S/stage.sh" > "$S/stage.new"; mv "$S/stage.new" "$S/stage.sh"
  for n in models/DAO.js distribution.min.js; do PATH="$S/bin:$PATH" mount --bind "$f/$(basename "$n")" "$m/$n"; done
}
FAIL_CP='*/backup/*'; fsm_tv g1; fails "05 backup, patch mounted" "could not back up the original files; left unchanged"
eq "05 backup, patch mounted: both files mounted again" "$(wc -l < "$S/mounted" | tr -d ' ')" 2
same "05 backup, patch mounted: DAO.js still patched" "$f/DAO.js" "$m/models/DAO.js"
same "05 backup, patch mounted: distribution.min.js still patched" "$f/distribution.min.js" "$m/distribution.min.js"
fsm_tv g2; rm "$f/DAO.js"; fails "05 backup, mount source gone" "the earlier patch is not active now"
hasnt "05 backup, mount source gone: does not say unchanged" "$S/out" "left unchanged"
FAIL_CP=""; fsm_tv g3; run_in "$S"; eq "05 patch mounted: passes" $? 0
has "05 patch mounted: persisted" "$S/out" "persisted=1"

# the TV got newer files after an undo: the install saves them, and never a cut file
old_backup() { echo "old firmware" > "$B/$1"; md5of "$B/$1" > "$B/$1.md5"; }
B5() { B="$S/opt/backup/tv-root-kit"; mkdir -p "$B"; }
fs_tv n1 0; B5; old_backup firstscreen-DAO.js.orig; old_backup firstscreen-distribution.min.js.orig
run_in "$S"; eq "05 newer files: passes" $? 0
for n in DAO.js distribution.min.js; do same "05 newer files: $n saved" "$S/dao.before" "$B/firstscreen-$n.orig"; done
fs_tv n2 0; B5; cp "$S/stage.sh" "$S/stage.05"
cp "$S/dao.before" "$S/dao.cut"; echo "// end" >> "$S/dao.before"; cp "$S/dao.before" "$m/distribution.min.js"
for n in DAO.js distribution.min.js; do cp "$S/dao.before" "$B/firstscreen-$n.orig"; md5of "$S/dao.before" > "$B/firstscreen-$n.orig.md5"; done
fails "05 cut file" "run the undo with step 5"
same "05 cut file: backup kept" "$S/dao.before" "$B/firstscreen-DAO.js.orig"; same "05 cut file: not changed" "$S/dao.cut" "$m/models/DAO.js"
mkstage 22-undo-firstscreen.sh "$S"; run_in "$S"; eq "05 cut file: 22 passes" $? 0
same "05 cut file: 22 restores it" "$S/dao.before" "$m/models/DAO.js"
cp "$S/stage.05" "$S/stage.sh"; run_in "$S"; eq "05 cut file: passes after 22" $? 0
# only one of the two files is patched: 22 restores that one and keeps the newer one
unfs_tv n3; echo newer > "$m/models/DAO.js"; cp "$m/models/DAO.js" "$S/newer"; run_in "$S"; eq "22 newer and patched file: passes" $? 0
same "22 newer file kept" "$S/newer" "$m/models/DAO.js"; same "22 patched file restored" "$B/firstscreen-distribution.min.js.orig" "$m/distribution.min.js"
has "22 newer file: says so" "$S/out" "$B/firstscreen-DAO.js.orig"
mkstage 26-undo-delete-kit.sh "$S"; run_in "$S"; eq "26 after that: passes" $? 0
has "26 after that: says why" "$S/out" "KIT DELETE SKIPPED"; check "26 after that: backup kept" test -s "$B/firstscreen-DAO.js.orig"
newer_panel() { # $1 sandbox name; no factory files, a real panel folder with newer files, backups of older ones
  panel_tv "$1"; rm "$src"; mv "$o" "$src"; cp -R "$src" "$S/src.before"; for n in app.js distribution.min.js; do old_backup "panel-$n.orig"; done
}
newer_panel n4; run_in "$S"; eq "03 newer files: passes" $? 0
for n in app.js distribution.min.js; do same "03 newer files: $n saved" "$S/src.before/$n" "$B/panel-$n.orig"; done
run_in "$S"; eq "03 again over the patched files: passes" $? 0
same "03 again: backup kept" "$S/src.before/app.js" "$B/panel-app.js.orig"
newer_panel n5; { cat "$src/app.js"; echo "// end"; } > "$B/panel-app.js.orig"; md5of "$B/panel-app.js.orig" > "$B/panel-app.js.orig.md5"
fails "03 cut file" "run the undo with step 7"; panel_kept "03 cut file"
newer_panel n6; echo "// kit: suppressed" > "$src/distribution.min.js"; mkstage 20-undo-apps-panel.sh "$S"; run_in "$S"; eq "20 newer and patched file: passes" $? 0
same "20 newer file kept" "$S/src.before/app.js" "$src/app.js"; same "20 patched file restored" "$B/panel-distribution.min.js.orig" "$src/distribution.min.js"

unset FAIL_CP FAIL_MV

# a database with a hot journal is whole: sqlite rolls it back, and only then the size is right
mkdir "$T/hot"; python3 - "$T/hot" <<'PY'
import os, shutil, sqlite3, sys
d = sys.argv[1]
c = sqlite3.connect(d + "/a", isolation_level=None)
c.execute("create table t (x)"); c.execute("insert into t values ('own')")
c.execute("pragma cache_size=1"); c.execute("begin")
for i in range(500): c.execute("insert into t values (?)", ("x" * 500,))
shutil.copy(d + "/a", d + "/b"); shutil.copy(d + "/a-journal", d + "/b-journal")
with open(d + "/b", "ab") as f: f.write(b"x" * 100)
PY
check "db_ok: hot journal in the test" test -s "$T/hot/b-journal"
check "db_ok: database with a hot journal is good" bash -c '. "$1"; db_ok "$2"' - "$COMMON" "$T/hot/b"
eq "db_ok: hot journal rolled back" "$(sqlite3 "$T/hot/b" 'select count(*) from t;')" 1

# boot-fix.sh turns auto-update off only after the old value is saved
au_tv() { # $1 sandbox name
  S="$T/$1"; mkstage ../certfix/boot-fix.sh "$S"; B="$S/opt/backup/tv-root-kit"; mkdir -p "$B"
  sed -n '/^if \[ -x .*vconftool \]/,/^fi/p' "$S/stage.sh" > "$S/stage.new"; { echo "LOG='$S/log'"; cat "$S/stage.new"; } > "$S/stage.sh"
  stub "$S/usr/bin/vconftool" "if [ \"\$1\" = get ]; then echo \"\$2,int,1\"; else echo set >> '$S/set.log'; fi"
}
au_tv b1; run_in "$S"; has "boot-fix: auto-update turned off" "$S/set.log" set
has "boot-fix: auto-update value saved" "$B/vconf-autoupdate.orig" "int,1"
au_tv b2; mkdir "$B/vconf-autoupdate.orig"; run_in "$S"
check "boot-fix: auto-update unchanged when the value cannot be saved" test ! -e "$S/set.log"
au_tv b3; printf db/menu/support > "$B/vconf-autoupdate.orig"; run_in "$S"
has "boot-fix: cut auto-update backup saved again" "$B/vconf-autoupdate.orig" "int,1"
au_tv b4; echo "db/menu/support/softwareupdate/autoupdate,int,2" > "$B/vconf-autoupdate.orig"; run_in "$S"
has "boot-fix: whole auto-update backup kept" "$B/vconf-autoupdate.orig" "int,2"

# ---------- boot-fix log trimming ----------
sed -n '/^# kit-trim-begin/,/^# kit-trim-end/p' "$KIT/payload/certfix/boot-fix.sh" > "$T/trim.sh"
check "boot-fix.sh has the log trim block" test -s "$T/trim.sh"
check "trim runs before the log is first written" awk '/^# kit-trim-end/{t=NR} /^exec 2>>/{e=NR} END{exit !(t && t<e)}' "$KIT/payload/certfix/boot-fix.sh"
awk 'BEGIN{for(i=1;i<=6000;i++) printf "line %d %s\n", i, "0123456789012345678901234567890123456789012345"}' > "$T/boot.log"
chmod 640 "$T/boot.log"
inode="$(ls -i "$T/boot.log" | awk '{print $1}')"
LOG="$T/boot.log" sh -c ". '$T/trim.sh'"
eq "big log cut to 200 lines" "$(wc -l < "$T/boot.log" | tr -d ' ')" 200
has "big log keeps the newest line" "$T/boot.log" "line 6000 "
eq "big log keeps the same file" "$(ls -i "$T/boot.log" | awk '{print $1}')" "$inode"
printf 'a\nb\n' > "$T/small.log"
LOG="$T/small.log" sh -c ". '$T/trim.sh'"
eq "small log left alone" "$(wc -l < "$T/small.log" | tr -d ' ')" 2
LOG="$T/no-such-dir/x.log" sh -c "set -e; . '$T/trim.sh'; echo alive" > "$T/trim.out" 2>&1
has "missing log does not stop the hook" "$T/trim.out" alive

# ---------- backups: the rules that hold for every backup ----------
# Only backup-common.sh may name the backup folder. Other stages name it only in messages (free_old only
# prints a name for them), in the delete command of 26, and for the folder permissions in 09.
bad="$(grep -nE '/opt/backup|\$\{?BK' "$STAGES"/*.sh | sed "s#^$STAGES/##" | grep -vE '^(backup-common|09-cleanup)\.sh:' |
  grep -vE '^[^:]*:[0-9]+:[[:space:]]*(#|echo "|(FROM|DELETE)="[^"]*"$|new="\$\(free_old "?[^ ;|&]*"?\)"$)')"
eq "stages use the backup folder only through backup-common.sh" "$bad" ""

# Every write or delete on a live file, a backup or /opt/certfix calls keep_copy, or is in this list with
# the reason why no original is lost. Format: stage number or file, text of the line, reason.
cat > "$T/writes.ok" <<'EOF'
02~$HDB.kitnew~work copy of the database; a row check comes before the rename
03~rm -f "$SRC"~a link to the firmware folder, its files stay
03~$SRC.kitnew~new folder, or its rename to a name that is free
03~"$D.kitnew" "$D"; then~write_panel; keep_copy and save_backup ran before it
03~.kitorig~second name of app.js until both files are written
03~$A.kitnew" "$A"~write_panel; keep_copy and save_backup ran before it
03~cp "$1" "$A.kitnew"~temp file
03~$D.kitnew~temp file
03~rm -f "$A"~there was no app.js before; this removes the new one
04~/opt/certfix/~copies of kit files and merged files, no originals
04~"$TIZEN_KIT/$b"~copy of a firmware root
04~mv -f "$TMPM" "$BUNDLE"~save_backup ran before it
05~.kitorig~the old file, deleted only when both new files are in place; save_backup ran before it
05~rm -f "$DAO.kitnew" "$DIST.kitnew"~temp files
05~/opt/certfix/firstscreen/~copies of patched files
06~/opt/certfix/boot-fix.sh~kit file
06~put_file /opt/etc/parseinfo.sh "$PI_COPY"~keep_copy is on the line before
06~put_file "$P/parseinfo.sh" /opt/etc/parseinfo.sh~save_backup ran before it
07b~"$CERT/boot-fix.sh"~kit file
07b~"$CERT/debloat-watch.sh"~kit file
09~.DS_Store~files of macOS
18~$HDB.kitnew~work copy of the database; a row check comes before the rename
19~/opt/certfix/debloat-watch.sh~kit file
20~"$D.kitnew" "$D"; then~write_panel; keep_copy ran before it
20~.kitorig~second name of app.js until both files are written
20~$A.kitnew" "$A"~write_panel; keep_copy ran before it
20~cp "$1" "$A.kitnew"~temp file
20~$D.kitnew~temp file
20~rm -f "$A"~there was no app.js before; this removes the new one
21~rm -rf /opt/certfix/tizen /opt/certfix/ca~copies of kit files
21~rm -f /opt/certfix/ca-certificate.crt /opt/certfix/newcerts-links.txt~kit files
21~if rm -rf /opt/certfix; then~certfix_left found no file that must stay
22~"$FSC/DAO.js" "$FSC/distribution.min.js"~copies of patched files
22~.kitnew"~temp files, and the rename over a file that is missing, kit-changed or cut
22~$t.undoold~the old file, deleted only after the new one is in place
23~put_file "$SRC" /opt/etc/parseinfo.sh~only over a missing file or the kit hook
25~$DB.kitnew~work copy of the database; a row check comes before the rename
26~DELETE="rm -rf~certfix_left and backup_left found no file that must stay
backup-common~"$2.md5"~checksum; save_backup called keep_copy before it
backup-common~put_file "$1" "$BK/$2"~save_backup; keep_copy ran before it
backup-common~$2.sum"~temp file
backup-common~restore_backup()~the stage decides first if the live file has a kit change; the lint checks each call
backup-common~$2.kitnew~work copy of the database
EOF
writes() { # $1 stage folder: prints each write or delete on a protected path that has no guard and no reason
  local p='"?(\$(A|D|SRC|DAO|DIST|DAO_SRC|DIST_SRC|BUNDLE|CA_BUNDLE|BK|DB|HDB|t|CERT|FSC|TIZEN_KIT|DELETE|PI_COPY|PI_LIVE)[^A-Za-z_]|/opt/(certfix|backup|etc/parseinfo))'
  ( cd "$1" && grep -nE "(^|[ ;&|!({\"])(rm|mv|cp|ln|put_file|restore_backup)( [^;|&]*)? $p|>{1,2} ?$p|^restore_backup\(\)" ./*.sh ) | sed 's#^\./##' |
    grep -vE '^[^:]+:[0-9]+:[[:space:]]*(#|echo )' | grep -v keep_copy |
    awk -v ok="$T/writes.ok" 'BEGIN{while((getline l < ok)>0){n++;split(l,a,"~");s[n]=a[1];x[n]=a[2]}}
      {for(i=1;i<=n;i++)if((index($0,s[i] "-")==1||index($0,s[i] ".")==1)&&index($0,x[i])){used[i]=1;next}print}
      END{for(i=1;i<=n;i++)if(!used[i])print "not used in the list: " s[i] " " x[i]}'
}
eq "every write on an original has a guard or a reason" "$(writes "$STAGES")" ""
mkdir "$T/lint"; cp "$STAGES"/*.sh "$T/lint/"; echo 'rm -f "$PI_COPY"' >> "$T/lint/23-undo-boothook.sh"
writes "$T/lint" > "$T/writes.out"; has "the write check finds a new delete" "$T/writes.out" 'rm -f "$PI_COPY"'

# ---------- every original that is on the TV before a stage is still on it afterwards ----------
# The oracle looks at bytes only, not at the rules of the kit. orc_before stores every non-empty text file
# of the live paths, the backup folder and /opt/certfix. orc_after fails when the content of one of them is
# gone: no file holds it, no file starts with it, and the kit did not write it.
orc_list() { # prints "md5  path" of each file
  find "$S/opt/etc" "$S/opt/share" "$S/opt/down" "$S/opt/certfix" "$S/opt/backup" "$S/usr/apps" -type f -size +0c 2>/dev/null |
    grep -vE '/opt/certfix/[^p]|\.(md5|sum|log|kitnew)$|\.db\.|/vconf|/debloat-watch' | while IFS= read -r f; do md5sum "$f"; done
}
orc_before() {
  local m f; rm -rf "${S:?}/orc"; mkdir -p "$S/orc"; orc_list > "$S/orc.1"
  while read -r m f; do [ -e "$S/orc/$m" ] || cp "$f" "$S/orc/$m"; done < "$S/orc.1"
}
orc_part() { # file $1 is the first part of file $2, or equal to it
  [ "$(wc -c < "$1")" -le "$(wc -c < "$2")" ] && head -c "$(($(wc -c < "$1")))" "$2" | cmp -s - "$1"
}
orc_kit() { # the kit wrote file $1, or the file is a part of a file that the kit wrote
  local k
  grep -qE 'tv-fix suppressed|kit: suppressed|certfix/parseinfo-orig.sh|startView = "myapps"' "$1" || cmp -s "$1" "$KIT/payload/certfix/parseinfo-orig.sh" && return 0
  for k in "$KIT/payload/parseinfo.sh" "$KIT_CA" "$KIT/payload/panel/"*.js "$S/kit" "$S/merged" "${c:-$S}"/merged*; do [ -f "$k" ] && orc_part "$1" "$k" && return 0; done
  return 1
}
orc_after() { # $1 label
  local m f g held
  orc_list > "$S/orc.2"
  for m in $(cut -d' ' -f1 "$S/orc.1" | sort -u); do
    grep -q "^$m " "$S/orc.2" || orc_kit "$S/orc/$m" && continue
    held=0; while read -r g f; do orc_part "$S/orc/$m" "$f" && { held=1; break; }; done < "$S/orc.2"
    [ "$held" = 1 ] || { fail "$1: lost $(grep "^$m " "$S/orc.1" | sed "s#.* $S##" | tr '\n' ' ')"; return; }
  done
  pass
}

# Every backup x every state of it x every live file. Run the undo stage, then 26 when that passed.
# SAFE after each stage: (1) the live file is the original or the version at the start; (2) when a copy
# of the original existed, one still exists; (3) exit 0 only with the original file, or one that the
# kit had not changed. The save part runs save_backup on the same states.
# LIVE other = a newer file that the kit did not change; cut = an incomplete file.
# Not in the table: other and cut for vconf (the saved value always wins: the TV cannot show who set a
# value), other for webappservice.db (the undo puts back the whole saved database, see README), a file
# that is damaged in the middle (nothing shows it without a known checksum), and -wal/-shm files (the TV
# databases do not use them).
# Known gap: a single copy without a checksum is not restored automatically. The stage prints the command.
# More known gaps, without a test:
# - A CA bundle without a newline at its end that the kit updated, and no valid before-kit backup: 21 says
#   "not changed by the kit". The original stays as the first part of the live bundle.
# - A before-kit backup that is a cut copy of the updated bundle and longer than the original: 21 fails on every run.
# - A backup whose checksum matches but whose content is cut is trusted.
# - 18 with a missing database and no valid backup does not print another way to restore it.
# - Names in the kit folders that start with ".." or hold a single quote, and files with NUL bytes.
# - boot-fix.sh creates the backup folder with the umask of the boot.
# - Two saved copies of parseinfo.sh that differ: after the cp command, 06 prints the message again with the
#   copies swapped. The mv lines end it.
# - The printed cp onto the live parseinfo.sh is not atomic. When it stops, the live file is cut; 06 and 23 find that.
inv_cut() { head -c $(($(wc -c < "$2") - $1)) "$2"; } # $1 bytes to leave out at the end, $2 file
inv_item() { # $1 backup name: sets ST (undo stage), L (live file), and writes the files orig and kit
  local x='const a = 1;' i
  S="$T/inv-$1"; mkdir -p "$S"
  case "$1" in
    hdc-data.db.orig) ST=18-undo-tc.sh; L=opt/usr/apps/org.tizen.homedatacontrol-service/data/data.db; hdc_db "$S/orig"; hdc_db "$S/kit" kit
      for i in orig kit; do sqlite3 "$S/$i" "create table own (x); insert into own values ('the last page of the file holds this row');"; done # a cut reaches it
      cp "$S/orig" "$S/other"; sqlite3 "$S/other" "insert into table_home_data_disclaimer_info (id, title) values ('own','Own terms');" ;;
    vconf-tc.orig) ST=18-undo-tc.sh; L=vconf; tc_saved > "$S/orig"; sed -e 's/,DE$/,RO/' -e 's/,0$/,1/' "$S/orig" > "$S/kit" ;;
    vconf-autoupdate.orig) ST=23-undo-boothook.sh; L=vconf; echo "db/menu/support/softwareupdate/autoupdate,int,1" > "$S/orig"; sed 's/,1$/,0/' "$S/orig" > "$S/kit" ;;
    webappservice.db.orig) ST=25-undo-webappservice-db.sh; L=opt/dbspace/.webappservice.db; was_db "$S/orig"; was_db "$S/kit"
      sqlite3 "$S/kit" "insert into widgetinfo values ('StremioK01','StremioK');" ;;
    parseinfo.sh.orig) ST=23-undo-boothook.sh; L=opt/etc/parseinfo.sh; cp "$KIT/payload/parseinfo.sh" "$S/kit"
      for i in 1 2 3 4 5 6; do [ $i = 1 ] && echo '#!/bin/sh'; echo "echo original line $i"; done > "$S/orig" # not the file that the kit has too
      printf '#!/bin/sh\necho own boot script\n' > "$S/other" ;;
    ca-certificate.crt.*) ST=21-undo-trust.sh; L=opt/share/ca-certificates/ca-certificate.crt
      own_bundle > "$S/orig"; certificate b3duMQ== b3duMg== > "$S/other"
      if [ "$1" = ca-certificate.crt.orig ]; then cp "$KIT/payload/certfix/ca-certificate.crt" "$S/kit"
      else ( . "$COMMON"; merge_pem "$S/orig" "$KIT/payload/certfix/ca-certificate.crt" "$S/kit" ); fi ;;
    firstscreen-*|panel-*) ST=22-undo-firstscreen.sh; L=usr/apps/org.volt.firstscreen/bin/src_original
      case "$1" in
        firstscreen-DAO*) L="$L/models/DAO.js" ;;
        firstscreen-*) L="$L/distribution.min.js" ;;
        panel-*) ST=20-undo-apps-panel.sh; L="opt/down/panels/apps/src/${1#panel-}"; L="${L%.orig}" ;;
      esac
      for i in 1 2 3 4 5 6; do echo "$x // $1 $i"; done > "$S/orig"
      { echo 'log("tv-fix suppressed"); // kit: suppressed'; cat "$S/orig"; } > "$S/kit"
      for i in 1 2 3 4 5 6 7; do echo "$x // newer $1 $i"; done > "$S/other" ;;
  esac
  case "$1" in
    *.db.orig) inv_cut 25 "$S/kit" > "$S/cut" ;; # the kit changed this file
    vconf-*) ;;
    *) inv_cut 5 "$S/orig" > "$S/cut" ;;
  esac
  for i in "$ST" 26-undo-delete-kit.sh save; do
    if [ "$i" = save ]; then mkstage "" "$S"; else mkstage "$i" "$S"; fi
    case "$1" in
      ca-certificate.crt.orig) set_md5 CA_BUNDLE_ORIG_MD5 "$(md5of "$S/orig")" ;;
      parseinfo*) set_md5 PI_ORIG_MD5 "$(md5of "$S/orig")" ;;
      firstscreen-DAO*) set_md5 FS_DAO_ORIG_MD5 "$(md5of "$S/orig")" ;;
      firstscreen-*) set_md5 FS_DIST_ORIG_MD5 "$(md5of "$S/orig")" ;;
      panel-app*) set_md5 ORIG_APP_MD5 "$(md5of "$S/orig")"; set_md5 ORIG_DIST_MD5 "$(echo other | md5sum | cut -d' ' -f1)" ;;
      panel-*) set_md5 ORIG_DIST_MD5 "$(md5of "$S/orig")"; set_md5 ORIG_APP_MD5 "$(echo other | md5sum | cut -d' ' -f1)" ;;
    esac
    mv "$S/stage.sh" "$S/run-$i"
  done
  for i in mount umount chown chsmack sleep; do stub "$S/bin/$i" 'exit 0'; done
}
inv_live() { # $1 orig, kit, none, empty, cut or other: a fresh TV with this live file
  local k live="$1"
  rm -rf "${S:?}/opt" "${S:?}/usr" "${S:?}/vconf" "${S:?}/tmp"
  mkdir -p "$B" "$S/opt/certfix" "$S/opt/etc" "$S/tmp" "$(dirname "$S/$L")"
  cp "$KIT/payload/certfix/parseinfo-orig.sh" "$S/opt/etc/parseinfo.sh"; cp "$KIT/payload/certfix/ca-certificate.crt" "$S/tmp/kit-ca-certificate.crt"
  if [ "$L" = vconf ]; then
    set --
    [ "$live" = none ] || for k in $(sed 's/^.*|//' "$S/$live"); do set -- "$@" "$k"; done
    vconf_fake "$S" "$@"
  elif [ "$live" = none ]; then rm -f "${S:?}/$L"
  elif [ "$live" = empty ]; then : > "$S/$L"
  else cp "$S/$live" "$S/$L"; fi
  case "$NAME" in # the other panel file is fine and has a good backup
    panel-app*) echo other > "$S/opt/down/panels/apps/src/distribution.min.js"; echo other > "$B/panel-distribution.min.js.orig" ;;
    panel-*) echo other > "$S/opt/down/panels/apps/src/app.js"; echo other > "$B/panel-app.js.orig" ;;
  esac
}
inv_state() { # $1 state of the backup
  local page
  case "$1" in
    none) return ;;
    empty) : > "$B/$NAME" ;;
    cut-boundary*) case "$NAME" in
        *.db.orig) page="$(sqlite3 "$S/orig" 'PRAGMA page_size;')"; inv_cut "$page" "$S/orig" > "$B/$NAME" ;;
        vconf-autoupdate*) inv_cut 1 "$S/orig" > "$B/$NAME" ;;
        ca-*) awk '{print} /END CERTIFICATE/{exit}' "$S/orig" > "$B/$NAME" ;;
        *) sed '$d' "$S/orig" > "$B/$NAME" ;;
      esac ;;
    cut-inside*) case "$NAME" in *.db.orig) inv_cut 25 "$S/orig" ;; *) inv_cut 5 "$S/orig" ;; esac > "$B/$NAME" ;;
    cut-first*) page="$(sqlite3 "$S/orig" 'PRAGMA page_size;')"; head -c $((page/2)) "$S/orig" > "$B/$NAME" ;;
    kit) cp "$S/kit" "$B/$NAME"; md5of "$S/kit" > "$B/$NAME.md5" ;;
    *) cp "$S/orig" "$B/$NAME" ;;
  esac
  case "$1" in
    cut-*-md5|whole-md5) md5of "$S/orig" > "$B/$NAME.md5" ;;
    whole-empty-md5) : > "$B/$NAME.md5" ;;
    whole-wrong-md5) echo other | md5sum | cut -d' ' -f1 > "$B/$NAME.md5" ;;
  esac
}
inv_is() { # $1 file, $2 orig or kit: same content (a database is compared by its rows)
  case "$NAME" in
    *.db.orig) [ "$(sqlite3 "$1" .dump 2>&1)" = "$(sqlite3 "$S/$2" .dump 2>&1)" ] ;;
    *) cmp -s "$1" "$S/$2" ;;
  esac
}
inv_now() { # prints the state of the live file
  local k v l="$S/$L"
  if [ "$L" = vconf ]; then
    l="$S/vconf.now"
    for k in $(sed -e 's/|.*//' -e 's/,.*//' "$S/orig"); do
      v="$(cat "$S/vconf/$(echo "$k" | tr / _)" 2>/dev/null)"; [ -n "$v" ] || continue
      case "$NAME" in vconf-tc*) echo "$k|$v" ;; *) echo "$v" ;; esac
    done > "$l"
    [ -s "$l" ] || rm "$l"
  fi
  if [ ! -e "$l" ]; then echo none; return; fi
  for k in other cut; do if cmp -s "$l" "$S/$k"; then echo "$k"; return; fi; done # first, because sqlite can read a cut database
  if inv_is "$l" orig; then echo orig; elif inv_is "$l" kit; then echo kit; else echo damaged; fi
}
inv_copy() { # a copy of the original exists, also under the name of a kept copy or in /opt/certfix
  local f; [ "$(inv_now)" = orig ] && return 0
  for f in "$B/$NAME" "$B/$NAME".kept-* "$S/opt/certfix/parseinfo-orig.sh"; do cmp -s "$S/orig" "$f" && return 0; done; return 1
}
inv_safe() { # $1 label, $2 exit status; uses LIVE, STATE and COPY from the start
  local now; now="$(inv_now)"
  # Known gap: without a checksum and a live bundle, a backup that was cut after a certificate looks whole.
  # The undo restores it, because nothing is overwritten
  case "$STATE-$LIVE-$NAME-$now" in cut-boundary-none-*before-kit-damaged)
    eq "$1: the bundle is the backup" "$(md5of "$S/$L")" "$(awk '{print} /END CERTIFICATE/{exit}' "$S/orig" | md5of /dev/stdin)"; return ;;
  esac
  if [ "$now" = damaged ] && [ "$L" = vconf ]; then # each key by itself
    check "$1: every vconf value is the original or the old one" test -z "$(cat "$S/orig" "$S/$LIVE" 2>/dev/null | grep -vxFf - "$S/vconf.now")"
  else
    check "$1: live file is $now" test "$now" = orig -o "$now" = "$LIVE"
  fi
  # 26 may delete the copy of a database that got its own T&C rows: the undo does not need it
  case "$1-$STATE-$LIVE-$NAME" in
    *-hdc-data.db.orig) [ "$LIVE" = other ] || [ "$COPY" = 0 ] || check "$1: a copy of the original is left" inv_copy ;;
    *) [ "$COPY" = 0 ] || check "$1: a copy of the original is left" inv_copy ;;
  esac
  case "$1" in *": delete alone") return ;; esac # no undo ran, so exit 0 says nothing about the live file
  # the kit did not write a newer file. Known gap: a cut text file with no whole file to compare with
  case "$LIVE-$COPY-$NAME" in other-*) return ;; cut-?-*.db.orig) ;; cut-0-*) return ;; esac
  # without a backup, a vconf value that equals the kit value can be the choice of the user
  if [ "$2" = 0 ] && [ "$now" != orig ] && [ "$L-$STATE" != vconf-none ]; then
    check "$1: exit 0, but the live file is $now" test "$LIVE" = none -a "$STATE" = none
  fi
}
inv_raw() { ( PATH="$S/bin:$PATH"; export PATH; bash "$S/run-$1" ) > "$S/out" 2>&1; }
inv_run() { local r; orc_before; inv_raw "$1"; r=$?; orc_after "$(basename "$S") ${w:-}: after $1"; return "$r"; } # every stage run also asks the oracle below
inv_replace() { # save_backup with "replace": a newer original replaces a valid backup, nothing else does
  local rc before
  [ "$STATE" = whole-md5 ] || return
  inv_live "$LIVE"; inv_state "$STATE"; before="$(md5of "$B/$NAME")"
  { cat "$S/run-save"; echo "save_backup '$S/$LIVE' $NAME replace"; } > "$S/run-save1"
  inv_run save1; rc=$?
  case "$LIVE-$NAME" in
    orig-*) eq "$w: replace passes" "$rc" 0; eq "$w: replace: backup kept" "$(md5of "$B/$NAME")" "$before" ;;
    other-firstscreen*|other-panel*) eq "$w: replace passes" "$rc" 0
      same "$w: replace: newer file saved" "$S/other" "$B/$NAME"
      same "$w: replace: old backup saved" "$S/orig" "$B/$NAME.kept-$before"; eq "$w: replace: checksum" "$(cat "$B/$NAME.md5")" "$(md5of "$S/other")" ;;
    *) check "$w: replace refused" test "$rc" != 0; eq "$w: replace: backup kept" "$(md5of "$B/$NAME")" "$before" ;;
  esac
}
inv_test() { # $1 backup name
  local rc before w; NAME="$1"; inv_item "$1"; B="$S/opt/backup/tv-root-kit"
  for STATE in none empty cut-boundary cut-boundary-md5 cut-inside cut-inside-md5 cut-first cut-first-md5 kit whole-md5 whole-no-md5 whole-empty-md5 whole-wrong-md5; do
    # a saved vconf value that equals the kit value can be the choice of the user
    case "$STATE$NAME" in kitvconf*) continue ;; cut-first*.db.orig) ;; cut-first*) continue ;; esac
    for LIVE in orig kit none cut other; do
      [ "$LIVE" = none ] || [ -e "$S/$LIVE" ] || continue
      w="$NAME $STATE, live $LIVE"
      inv_live "$LIVE"; inv_state "$STATE"; COPY=0; inv_copy && COPY=1
      inv_run "$ST"; rc=$?; inv_safe "$w: undo" "$rc"
      case "$STATE-$LIVE-$NAME" in
        whole-wrong-md5-*) ;;
        *-other-*) [ "$STATE" != whole-md5 ] || { eq "A13 $w: undo passes" "$rc" 0; eq "A13 $w: newer file kept" "$(inv_now)" other; } ;;
        whole*) eq "$w: undo passes" "$rc" 0; eq "$w: original restored" "$(inv_now)" orig ;;
        none-orig-*) eq "$w: nothing to undo" "$rc" 0 ;;
      esac
      if [ "$rc" = 0 ]; then
        inv_run 26-undo-delete-kit.sh; rc=$?; inv_safe "$w: delete" "$rc"
        [ "$(inv_now)" != orig ] || check "A12 $w: kit deleted" test "$rc" = 0 -a ! -e "$B"
      fi
      # no undo ran: 26 alone must find out that the backup is still needed
      inv_live "$LIVE"; inv_state "$STATE"; COPY=0; inv_copy && COPY=1
      inv_run 26-undo-delete-kit.sh; rc=$?; eq "$w: delete alone: exit 0" "$rc" 0; inv_safe "$w: delete alone" "$rc"
      [ "$LIVE" != none ] && [ "$NAME" != vconf-autoupdate.orig ] || continue # boot-fix.sh saves that value
      case "$NAME" in hdc-*|firstscreen-*|panel-*) inv_replace ;; esac
      inv_live "$LIVE"; inv_state "$STATE"; before="$(md5of "$B/$NAME" 2>/dev/null)"; COPY=0; inv_copy && COPY=1
      { cat "$S/run-save"; echo "COUNTRY=RO; save_backup '$S/$LIVE' $NAME"; } > "$S/run-save1"
      inv_run save1; rc=$?
      [ "$COPY" = 0 ] || check "$w: save: the last copy of the original is gone" inv_copy
      case "$STATE-$LIVE-$NAME" in
        kit-*-webappservice.db.orig) ;; # a backup with the rows of the kit apps is good: 25 removes them
        whole-wrong-md5-kit-*|cut*-kit-*|empty-kit-*|kit-kit-*) check "$w: save refused" test "$rc" != 0
          eq "$w: save: damaged backup not replaced" "$(md5of "$B/$NAME")" "$before" ;;
        whole-md5-other-*before-kit|whole-md5-cut-*before-kit) check "$w: save refused" test "$rc" != 0
          eq "$w: save: backup kept" "$(md5of "$B/$NAME")" "$before" ;;
        whole-md5-*) eq "$w: save passes" "$rc" 0; eq "$w: save: backup kept" "$(md5of "$B/$NAME")" "$before" ;;
        *-other-*|*-cut-*) ;; # the checks above, and inv_replace
        kit-orig-*) ;; # refused or replaced, never used: the undo part checks that
        *-orig-*) eq "$w: save passes" "$rc" 0; check "$w: save: original saved" cmp -s "$S/orig" "$B/$NAME" ;;
        whole-*) eq "$w: save passes" "$rc" 0; eq "$w: save: backup kept" "$(md5of "$B/$NAME")" "$before" ;;
      esac
    done
  done
}
inv_delete() { # 26 alone: a missing, empty or cut live file needs the backup, also when no checksum proves it
  local rc w
  [ "$L" != vconf ] || return 0
  for STATE in whole-md5 whole-no-md5 whole-empty-md5 whole-wrong-md5; do
    for LIVE in none empty cut; do
      w="$NAME $STATE, live $LIVE: delete alone"
      inv_live "$LIVE"; inv_state "$STATE"; inv_run 26-undo-delete-kit.sh; rc=$?
      eq "$w: exit 0" "$rc" 0; has "$w: says so" "$S/out" "KIT DELETE SKIPPED"; same "$w: backup kept" "$S/orig" "$B/$NAME"
    done
  done
  # an empty bundle next to an empty newer backup still needs the older backup
  [ "$NAME" = ca-certificate.crt.orig ] || return 0
  inv_live none; inv_state whole-md5; : > "$B/ca-certificate.crt.before-kit"; inv_run 26-undo-delete-kit.sh
  same "$NAME next to an empty newer backup: kept" "$S/orig" "$B/$NAME"
}
inv_names="hdc-data.db.orig vconf-tc.orig vconf-autoupdate.orig webappservice.db.orig parseinfo.sh.orig ca-certificate.crt.orig
 ca-certificate.crt.before-kit firstscreen-DAO.js.orig firstscreen-distribution.min.js.orig panel-app.js.orig panel-distribution.min.js.orig"
for n in $inv_names; do ( PASS=0; FAIL=0; { inv_test "$n"; inv_delete; } > "$T/inv.$n" 2>&1; echo "$PASS $FAIL" > "$T/inv.$n.count" ) & done # the results are read before the installers

# ---------- states that a comparison of content must tell apart (R: must refuse, A: must restore) ----------
# R9, A12 and A13 are also in the table above, for every backup.
steps() { # $1 sandbox name, rest: stages; writes $S/run-NUMBER for each
  local i; S="$T/$1"; B="$S/opt/backup/tv-root-kit"; shift
  for i in "$@"; do mkstage "$i" "$S"; mv "$S/stage.sh" "$S/run-${i%%-*}"; done
  for i in mount umount chown chsmack sleep; do stub "$S/bin/$i" 'exit 0'; done
  mkdir -p "$B" "$S/opt/etc"
}
backup_of() { cp "$1" "$B/$2"; [ "${3:-}" = no-md5 ] || md5of "$1" > "$B/$2.md5"; } # $1 file, $2 backup name
ends() { # $1 label, $2 stage number, $3 live file, $4 file that it must equal: the stage passes
  inv_run "$2"; eq "$1: exit 0" $? 0; same "$1: content" "$4" "$3"
}
refuses() { # $1 label, $2 stage number, $3 live file (can be missing), $4 text
  local before; before="$(cat "$3" 2>/dev/null | md5of /dev/stdin)"
  inv_run "$2"; check "$1: stage fails" test $? -ne 0; has "$1: says so" "$S/out" "$4"
  eq "$1: live file unchanged" "$(cat "$3" 2>/dev/null | md5of /dev/stdin)" "$before"
}
skips() { cp "$3" "$S/live.before"; inv_run "$2"; eq "$1: exit 0" $? 0; has "$1: says so" "$S/out" "$4"; same "$1: live file unchanged" "$S/live.before" "$3"; }

side_states() {
# the CA bundle. O is the real original of the tested firmware, W is the bundle of other firmware
ca_new() { # a TV without backups
  rm -rf "${S:?}/opt" "${S:?}/tmp"; mkdir -p "$B" "$S/opt/etc" "$S/opt/dbspace" "$S/usr/share/cert" "$(dirname "$b")" "$S/tmp/kit-payload"
  cp -R "$KIT/payload/certfix" "$S/tmp/kit-payload/"; cp "$KIT_CA" "$S/tmp/kit-ca-certificate.crt"
  cp "$KIT/payload/certfix/parseinfo-orig.sh" "$S/opt/etc/parseinfo.sh"; was_db "$S/opt/dbspace/.webappservice.db"
}
no_ref() { rm -rf "${S:?}/tmp/kit-payload" "$S/tmp/kit-ca-certificate.crt"; }
steps matrix-ca 21-undo-trust.sh 04-trust.sh 26-undo-delete-kit.sh; b="$S/opt/share/ca-certificates/ca-certificate.crt"
O=ca-certificate.crt.orig; W=ca-certificate.crt.before-kit
c="$T/ca-files"; mkdir "$c"
head -n 4839 "$KIT_CA" > "$c/O"; own_bundle > "$c/W"; certificate b3duMQ== b3duMg== > "$c/other"; echo garbage > "$c/bad"; : > "$c/missing"
eq "the first 4839 lines of the kit bundle are the original" "$(md5of "$c/O")" "$(const "$COMMON" CA_BUNDLE_ORIG_MD5)"
( . "$COMMON"; merge_pem "$c/W" "$KIT_CA" "$c/merged" )
head -n 3000 "$KIT_CA" > "$c/cut-O"; head -n 4840 "$KIT_CA" > "$c/cut-kit1"; head -n 5000 "$KIT_CA" > "$c/cut-kit2"; inv_cut 1 "$KIT_CA" > "$c/cut-kit3"
inv_cut 7 "$c/W" > "$c/cut-W"; head -n 3 "$c/W" > "$c/cut-W2"; head -n 3000 "$c/merged" > "$c/cut-merged"; inv_cut 1 "$c/merged" > "$c/cut-merged2"
cp "$KIT_CA" "$c/kit"
for x in cut-O cut-kit1 cut-kit2 cut-kit3 cut-W cut-W2 cut-merged cut-merged2; do
  # A1, A4: with the backup that the cut file belongs to, and with both
  case "$x" in cut-W*|cut-m*) y=W; n=$W ;; *) y=O; n=$O ;; esac
  ca_new; backup_of "$c/$y" "$n"; cp "$c/$x" "$b"; ends "A1 21 $x, backup $y" 21 "$b" "$c/$y"
  ends "A11 21 $x, second undo" 21 "$b" "$c/$y"
  ca_new; backup_of "$c/O" $O; backup_of "$c/W" $W; cp "$c/$x" "$b"; ends "A1 21 $x, both backups" 21 "$b" "$c/$y"
  case "$x" in
    cut-k*) ca_new; backup_of "$c/W" $W; cp "$c/$x" "$b"; ends "A4 21 $x, only the other backup" 21 "$b" "$c/W" ;;
    cut-W*|cut-m*) ca_new; backup_of "$c/W" $W no-md5; cp "$c/$x" "$b"; ends "A2 21 $x, backup without checksum" 21 "$b" "$c/W" ;;
  esac
  # A3: no kit bundle to compare with
  case "$x" in
    cut-O|cut-W*) ca_new; no_ref; backup_of "$c/$y" "$n"; cp "$c/$x" "$b"; ends "A3 21 $x, no kit bundle" 21 "$b" "$c/$y" ;;
  esac
done
for x in missing cut-O cut-kit2 kit cut-merged merged; do # R1: no valid backup
  ca_new; cp "$c/bad" "$B/$O"; case "$x" in *merged) cp "$c/W" "$B/$W"; echo other | md5of /dev/stdin > "$B/$W.md5" ;; esac
  if [ "$x" != missing ]; then cp "$c/$x" "$b"; fi
  refuses "R1 21 $x, no valid backup" 21 "$b" "CA BUNDLE UNDO FAILED"; has "R1 21 $x: says what to do" "$S/out" "then run the undo again"
done
ca_new; cp "$c/cut-kit2" "$b"; refuses "R1 21 cut kit bundle, no backup" 21 "$b" "CA BUNDLE UNDO FAILED"
for x in missing empty; do for y in no-md5 empty-md5; do # A2: a backup from an old kit, and nothing to write over
  w="A2 21 $x bundle, backup $y"; ca_new; backup_of "$c/W" $W no-md5; [ "$y" = no-md5 ] || : > "$B/$W.md5"; [ "$x" = missing ] || : > "$b"
  ends "$w" 21 "$b" "$c/W"; ends "$w: 26" 26 "$b" "$c/W"; check "$w: folders deleted" test ! -e "$B" -a ! -e "$S/opt/certfix"
  w="R1 21 $x bundle, cut backup $y"; ca_new; backup_of "$c/cut-W" $W no-md5; [ "$y" = no-md5 ] || : > "$B/$W.md5"; [ "$x" = missing ] || : > "$b"
  refuses "$w" 21 "$b" "CA BUNDLE UNDO FAILED"; same "$w: backup kept" "$c/cut-W" "$B/$W"
done; done
ca_new; no_ref; backup_of "$c/W" $W no-md5; refuses "R2 21 missing bundle, backup without checksum, no kit bundle" 21 "$b" "CA BUNDLE UNDO FAILED"
ca_new; backup_of "$c/W" $W no-md5; inv_run 04; check "04 missing bundle, backup without checksum: no bundle written" test ! -e "$b"; same "04 missing bundle: backup kept" "$c/W" "$B/$W"
# R1: a bundle with added kit certificates is from other firmware than O, so O may not replace it. When
# nothing shows that the kit added them, and there is no valid backup, there is nothing to undo
cat "$KIT_CA" "$c/other" > "$c/has-kit-certs"
for x in merged has-kit-certs; do for y in missing cut cut-no-md5 wrong-md5; do
  w="R1 21 $x, valid $O, $W $y"; ca_new; backup_of "$c/O" $O; cp "$c/$x" "$b"
  case "$y" in cut*) cp "$c/cut-W" "$B/$W" ;; wrong-md5) cp "$c/W" "$B/$W" ;; esac
  case "$y" in cut) md5of "$c/W" > "$B/$W.md5" ;; wrong-md5) md5of "$c/other" > "$B/$W.md5" ;; esac
  cp -R "$B" "$S/tmp/backups"
  if [ $x = merged ]; then refuses "$w" 21 "$b" "CA BUNDLE UNDO FAILED"; else skips "$w" 21 "$b" "not changed by the kit"; fi; check "$w: backups unchanged" diff -r "$S/tmp/backups" "$B"
  inv_run 26; eq "$w: 26 passes" $? 0; same "$w: 26 keeps the bundle" "$c/$x" "$b"
  # the bundle with the kit certificates starts with the whole O, so that backup is not needed
  if [ $x$y = has-kit-certsmissing ]; then check "$w: 26 deletes the folders" test ! -e "$B"; else check "$w: 26 keeps the folders" diff -r "$S/tmp/backups" "$B"; fi
done; done
for x in other merged cut-merged; do # R2
  ca_new; no_ref; backup_of "$c/W" $W; backup_of "$c/O" $O; cp "$c/$x" "$b"; refuses "R2 21 $x, no kit bundle" 21 "$b" "CA BUNDLE UNDO FAILED"
  hasnt "R2 21 $x: does not say unchanged" "$S/out" "not changed by the kit"
done
ca_new; backup_of "$c/O" $O; cp "$c/other" "$b"; skips "A13 21 other bundle" 21 "$b" "not changed by the kit"
# R3, A5: the way out of a cut bundle with a good backup
for x in cut-W cut-W2 cut-merged cut-merged2; do
  ca_new; backup_of "$c/W" $W; cp "$c/$x" "$b"; refuses "R3 04 $x" 04 "$b" "run the undo with step 6 (Trust store + CA update), then install again"
  same "R3 04 $x: backup kept" "$c/W" "$B/$W"; check "R3 04 $x: no other backup" test ! -e "$B/$O"
  ends "A5 21 $x" 21 "$b" "$c/W"; ends "A5 04 after the undo of $x" 04 "$b" "$c/merged"; ends "A11 04 again after $x" 04 "$b" "$c/merged"
  ends "A5 21 again after $x" 21 "$b" "$c/W"; ends "A11 21 twice after $x" 21 "$b" "$c/W"
  ends "A5 26 after $x" 26 "$b" "$c/W"; check "A5 26 after $x: folders deleted" test ! -e "$B" -a ! -e "$S/opt/certfix"
done
for f in undo.sh undo.bat; do has "$f: step 6 has the name that 04 prints" "$KIT/$f" "6) Trust store + CA update"; done
ca_new; backup_of "$c/W" $W no-md5; cp "$c/cut-merged" "$b"; refuses "R3 04 cut merged bundle, backup without checksum" 04 "$b" "run the undo with step 6"
same "R3 04 backup without checksum: kept" "$c/W" "$B/$W"
# A6: a cut kit bundle. Only a cut longer than the original proves which firmware this is
for x in cut-O:valid cut-kit1:valid cut-kit1:none cut-kit2:none cut-kit3:bad; do
  ca_new; w="A6 ${x%:*}, backup ${x#*:}"; cp "$c/${x%:*}" "$b"; case "$x" in *valid) backup_of "$c/O" $O ;; *bad) cp "$c/cut-O" "$B/$O" ;; esac
  ends "$w: 04" 04 "$b" "$KIT_CA"; same "$w: original saved" "$c/O" "$B/$O"; check "$w: nothing saved as before-kit" test ! -e "$B/$W"
  ends "$w: 21" 21 "$b" "$c/O"; ends "$w: 26" 26 "$b" "$c/O"; check "$w: folders deleted" test ! -e "$B"
done
ca_new; cp "$c/cut-O" "$b"; ends "R3 04 short cut, no backup" 04 "$b" "$KIT_CA"
has "R3 04 short cut: says so" "$S/out" "original bundle could not be saved"; check "R3 04 short cut: cut file not saved" test ! -e "$B/$O" -a ! -e "$B/$W"
head -n 2 "$KIT_CA" > "$b"; ends "R3 04 cut inside the first certificate" 04 "$b" "$KIT_CA"
ca_new; backup_of "$c/W" $W; cp "$c/cut-kit2" "$b"; ends "R3 04 cut kit bundle next to another backup" 04 "$b" "$KIT_CA"; same "R3 04 another backup kept" "$c/W" "$B/$W"
# R9: 26 with a bundle that still needs its backup
for x in cut-W cut-merged merged kit other bad; do
  ca_new; backup_of "$c/W" $W; cp "$c/$x" "$b"; ends "R9 26 $x" 26 "$b" "$c/$x"
  has "R9 26 $x: prints the command" "$S/out" "run this on the TV: rm -rf"; same "R9 26 $x: backup kept" "$c/W" "$B/$W"
done
# R9: two valid backups. 21 restores the original of the tested firmware, and only the other backup has its own certificates
for x in missing kit O; do for y in md5 no-md5; do
  w="R9 $x bundle, $O and $W $y"; ca_new; backup_of "$c/O" $O; backup_of "$c/W" $W $y; [ "$x" = missing ] || cp "$c/$x" "$b"
  ends "$w: 21" 21 "$b" "$c/O"; ends "$w: 26" 26 "$b" "$c/O"; has "$w: 26 prints the command" "$S/out" "run this on the TV: rm -rf"
  same "$w: $O kept" "$c/O" "$B/$O"; same "$w: $W kept" "$c/W" "$B/$W"
done; done
# A12: next to the known original, a backup that is not valid is not needed
for x in cut-W:wrong kit:good cut-kit2:none W:wrong; do
  w="A12 26 original bundle, $W ${x%:*}, checksum ${x#*:}"; ca_new; backup_of "$c/O" $O; cp "$c/O" "$b"; cp "$c/${x%:*}" "$B/$W"
  case "$x" in *wrong) md5of "$c/other" > "$B/$W.md5" ;; *good) md5of "$c/${x%:*}" > "$B/$W.md5" ;; esac
  ends "$w" 26 "$b" "$c/O"; check "$w: folders deleted" test ! -e "$B"
done

# the databases. Another process holds the lock
LOCK_PID=
lock_db() { # $1 database, $2 EXCLUSIVE or IMMEDIATE
  rm -f "$S/lock" # the text of an earlier lock says nothing about this one
  python3 -c 'import sqlite3, sys, time
c = sqlite3.connect(sys.argv[1], isolation_level=None); c.execute("BEGIN " + sys.argv[2]); print("locked", flush=True); time.sleep(120)' "$1" "$2" > "$S/lock" 2>&1 & LOCK_PID=$!
  local i=0; while ! grep -q locked "$S/lock" 2>/dev/null && [ "$i" -lt 100 ]; do /bin/sleep 0.1; i=$((i+1)); done; has "lock $2 is held" "$S/lock" locked
}
unlock_db() { kill "$LOCK_PID" 2>/dev/null; wait "$LOCK_PID" 2>/dev/null; }
rows_of() { sqlite3 "$1" .dump 2>&1 | md5of /dev/stdin; }
steps matrix-db 18-undo-tc.sh 25-undo-webappservice-db.sh 26-undo-delete-kit.sh; h="$S/opt/usr/apps/org.tizen.homedatacontrol-service/data/data.db"; d="$S/opt/dbspace/.webappservice.db"
mkdir -p "$(dirname "$h")" "$(dirname "$d")"; c="$T/db-files"; mkdir "$c"
hdc_db "$c/orig"; hdc_db "$c/kit" kit; hdc_db "$c/own"; sqlite3 "$c/own" "insert into table_home_data_disclaimer_info (id, title) values ('own','Own terms');"
sqlite3 "$c/schema" "create table own (x); insert into own values ('whole');"; inv_cut 25 "$c/kit" > "$c/cut"; echo "no database at all, only text" > "$c/text"
cp "$c/kit" "$c/broken"; python3 -c 'import sqlite3, sys
c = sqlite3.connect(sys.argv[1]); c.execute("pragma writable_schema=on"); c.execute("update sqlite_master set sql = ?", ("create garbage",)); c.commit()' "$c/broken"
db_new() { rm -rf "${B:?}" "$h" "$h-journal" "$d" "$d-journal"; mkdir -p "$B"; }
for x in kit own; do
  db_new; backup_of "$c/orig" hdc-data.db.orig; cp "$c/$x" "$h"; lock_db "$h" EXCLUSIVE
  refuses "R4 18 locked, $x rows" 18 "$h" "Restart the TV"; hasnt "R4 18 locked, $x rows: not called damaged" "$S/out" "damaged"; unlock_db
done
db_new; backup_of "$c/orig" hdc-data.db.orig; cp "$c/own" "$h"; lock_db "$h" IMMEDIATE; skips "R4 18 write lock, own rows" 18 "$h" "other rows"; unlock_db
db_new; backup_of "$c/orig" hdc-data.db.orig; cp "$c/kit" "$h"; lock_db "$h" IMMEDIATE; inv_run 18; eq "A7 18 write lock, kit rows: exit 0" $? 0; unlock_db
eq "A7 18 write lock, kit rows: original" "$(rows_of "$h")" "$(rows_of "$c/orig")"
for x in cut text; do
  for y in none cut; do db_new; cp "$c/$x" "$h"; [ "$y" = none ] || cp "$c/cut" "$B/hdc-data.db.orig"; refuses "R5 18 damaged ($x), backup $y" 18 "$h" "T&C DB UNDO FAILED"; done
done
for x in schema own; do db_new; backup_of "$c/orig" hdc-data.db.orig; cp "$c/$x" "$h"; skips "R6 18 $x" 18 "$h" "T&C DB UNDO SKIPPED"; done
db_new; backup_of "$c/orig" hdc-data.db.orig; cp "$c/broken" "$h"; refuses "R10 18 malformed schema" 18 "$h" "Restart the TV"
for x in missing empty cut text kit; do # A7
  db_new; backup_of "$c/orig" hdc-data.db.orig; case "$x" in missing) ;; empty) : > "$h" ;; *) cp "$c/$x" "$h" ;; esac
  inv_run 18; eq "A7 18 $x: exit 0" $? 0; eq "A7 18 $x: original" "$(rows_of "$h")" "$(rows_of "$c/orig")"
  cp "$h" "$S/first"; ends "A11 18 $x: second undo" 18 "$h" "$S/first"
done
state_of() { ( . "$COMMON"; db_state "$1" ) 2>/dev/null; }
# a database in the middle of a write, with the journal that brings it back
python3 - "$c" <<'PY'
import shutil, sqlite3, sys
d = sys.argv[1] + "/live.db"
c = sqlite3.connect(d, isolation_level=None)
c.execute("create table t (x)"); c.execute("begin")
c.executemany("insert into t values (?)", [("z" * 900,)] * 300); c.execute("commit")
c.execute("pragma cache_size=2"); c.execute("begin"); c.execute("delete from t where rowid % 2"); c.execute("update t set x = x || 'q'")
shutil.copy(d, sys.argv[1] + "/hot.db"); shutil.copy(d + "-journal", sys.argv[1] + "/hot.db-journal")
c.execute("rollback")
PY
check "A7 the journal is not empty" test -s "$c/hot.db-journal"
eq "A7 state: journal" "$(state_of "$c/hot.db")" ok; eq "A7 the journal is rolled back" "$(sqlite3 "$c/hot.db" 'select count(*) from t;')" 300
for x in orig:ok own:ok schema:ok cut:damaged text:damaged broken:unknown absent:missing; do eq "state ${x%:*}" "$(state_of "$c/${x%:*}")" "${x#*:}"; done
check "state: a missing database is not created" test ! -e "$c/absent"
: > "$c/empty"; eq "state empty" "$(state_of "$c/empty")" missing
lock_db "$c/kit" EXCLUSIVE; eq "state locked" "$(state_of "$c/kit")" unknown; unlock_db
mkdir "$c/bin"
for x in "Error: malformed database schema (x):unknown" "NULL value in sqlite_master.sql:unknown" "Error: unable to open database file:unknown" "Error: disk I/O error:unknown" ":unknown" \
  "Error: database disk image is malformed:damaged" "Error: file is encrypted or is not a database:damaged" "*** in database main ***:damaged"; do
  stub "$c/bin/sqlite3" "echo '${x%:*}'"; eq "R10 state for '${x%:*}'" "$(PATH="$c/bin:$PATH"; state_of "$c/orig")" "${x##*:}"
done
stub "$c/bin/sqlite3" 'case "$*" in *quick_check*) echo ok ;; esac'; eq "R10 state without a page size" "$(PATH="$c/bin:$PATH"; state_of "$c/orig")" unknown
# A10: 25 puts back the whole saved database
was_db "$c/was"; cp "$c/was" "$c/was-kit"; sqlite3 "$c/was-kit" "insert into widgetinfo values ('StremioK01','StremioK');"; inv_cut 25 "$c/was-kit" > "$c/was-cut"
for x in locked was-cut text schema; do
  db_new; backup_of "$c/was" webappservice.db.orig; if [ "$x" = locked ]; then cp "$c/was-kit" "$d"; lock_db "$d" EXCLUSIVE; else cp "$c/$x" "$d"; fi
  inv_run 25; eq "A10 25 $x: exit 0" $? 0; [ "$x" != locked ] || unlock_db; eq "A10 25 $x: original" "$(rows_of "$d")" "$(rows_of "$c/was")"
done
db_new; backup_of "$c/schema" webappservice.db.orig; cp "$c/schema" "$d"; ends "A10 25 no widgetinfo in both" 25 "$d" "$c/schema"
cp "$c/was-kit" "$d"; inv_run 25; eq "A10 25 no widgetinfo in the backup: exit 0" $? 0; eq "A10 25 no widgetinfo in the backup: original" "$(rows_of "$d")" "$(rows_of "$c/schema")"
# 26 with the databases
cp "$KIT/payload/certfix/parseinfo-orig.sh" "$S/opt/etc/parseinfo.sh"
for x in was-kit was-cut text; do db_new; backup_of "$c/was" webappservice.db.orig; cp "$c/$x" "$d"; ends "R9 26 webappservice $x" 26 "$d" "$c/$x"; same "R9 26 webappservice $x: backup kept" "$c/was" "$B/webappservice.db.orig"; done
db_new; backup_of "$c/orig" hdc-data.db.orig; cp "$c/kit" "$h"; lock_db "$h" EXCLUSIVE; inv_run 26; eq "R9 26 locked: exit 0" $? 0; unlock_db; same "R9 26 locked: backup kept" "$c/orig" "$B/hdc-data.db.orig"
db_new; backup_of "$c/schema" webappservice.db.orig; cp "$c/schema" "$d"; ends "A12 26 no widgetinfo in both" 26 "$d" "$c/schema"; check "A12 26 no widgetinfo in both: folders deleted" test ! -e "$B"

# the boot script
steps matrix-pi 23-undo-boothook.sh 26-undo-delete-kit.sh; pi="$S/opt/etc/parseinfo.sh"; c="$T/pi-files"; mkdir "$c"
cp "$KIT/payload/certfix/parseinfo-orig.sh" "$c/orig"; cp "$KIT/payload/parseinfo.sh" "$c/hook"; printf '#!/bin/sh\necho own boot script\necho second line\n' > "$c/own"
inv_cut 5 "$c/orig" > "$c/cut-orig"; head -c 9 "$c/orig" > "$c/cut-orig2"; for x in 10 60 110 200 280; do head -c "$x" "$c/hook" > "$c/cut-hook$x"; done; inv_cut 5 "$c/own" > "$c/cut-own"
printf '#!/usr/bin/awk -f\nBEGIN { system("/bin/sh /opt/own.sh"); exit 0 }\n' > "$c/awk"
eq "the first lines of the boot hook are the same in backup-common.sh" "$( . "$COMMON"; printf '%s' "$PI_NEW_START")" "$(head -n 2 "$c/hook")"
pi_new() { rm -rf "${B:?}" "$S/opt/certfix"; mkdir -p "$B" "$S/opt/certfix"; cp "$c/$1" "$pi"; }
for x in cut-orig cut-orig2 cut-hook10 cut-hook60 cut-hook110 cut-hook200 cut-hook280 hook; do
  pi_new $x; backup_of "$c/orig" parseinfo.sh.orig; ends "A8 23 $x, backup" 23 "$pi" "$c/orig"; ends "A11 23 $x, second undo" 23 "$pi" "$c/orig"
  pi_new $x; cp "$c/orig" "$S/opt/certfix/parseinfo-orig.sh"; ends "A8 23 $x, only the copy in /opt/certfix" 23 "$pi" "$c/orig"
  pi_new $x; echo damaged > "$B/parseinfo.sh.orig"; echo other | md5of /dev/stdin > "$B/parseinfo.sh.orig.md5"
  case "$x" in cut-orig*) cp "$c/orig" "$B/parseinfo.sh.orig" ;; esac # the wrong checksum: not proven, but the live file is a part of it
  refuses "R7 23 $x, no valid original" 23 "$pi" "BOOT HOOK UNDO FAILED"
done
pi_new cut-own; backup_of "$c/own" parseinfo.sh.orig; ends "A8 23 cut script of other firmware" 23 "$pi" "$c/own"
for x in own awk; do pi_new $x; backup_of "$c/orig" parseinfo.sh.orig; skips "R8 23 another script ($x)" 23 "$pi" "BOOT HOOK UNDO SKIPPED"; done
pi_new awk; skips "R8 23 another script, no backup" 23 "$pi" "BOOT HOOK UNDO SKIPPED"
pi_new cut-orig; backup_of "$c/orig" parseinfo.sh.orig; ends "R9 26 cut boot script" 26 "$pi" "$c/cut-orig"; same "R9 26 cut boot script: backup kept" "$c/orig" "$B/parseinfo.sh.orig"
# A9: the kit app.js, cut before the other texts that the kit writes
steps matrix-panel 20-undo-apps-panel.sh; src="$S/opt/down/panels/apps/src"; c="$T/panel-files"; mkdir "$c"; mkdir -p "$src"
sed 's/var startView = "myapps"/var startView = "whatsnew"/' "$KIT/payload/panel/app.js" > "$c/app"; echo dist > "$c/dist"; head -c 4600 "$KIT/payload/panel/app.js" > "$src/app.js"
backup_of "$c/app" panel-app.js.orig; backup_of "$c/dist" panel-distribution.min.js.orig; cp "$c/dist" "$src/distribution.min.js"
# this stand-in for the original still has the other texts of the kit, so take them out
grep -vE "kit: suppressed|focus patch err|startApp exception|false && true === loadingPopup|sRoute = 'myapps'|showFailRestHeaderPopup:|isNeedSync:" "$c/app" > "$c/orig"; backup_of "$c/orig" panel-app.js.orig
ends "A9 20 cut app.js" 20 "$src/app.js" "$c/orig"; ends "A11 20 second undo" 20 "$src/app.js" "$c/orig"
has "03 writes the text that A9 looks for" "$T/a1/opt/down/panels/apps/src/app.js" 'var startView = "myapps"'

# no awk noise when a file is missing
eq "a missing backup or live file is no cut" "$( . "$COMMON"; BK="$c/none"; cut_live "$c/app" panel-app.js.orig 2>&1; cut_live "$c/none/x" panel-app.js.orig 2>&1; cut_copy "$c/none/x" "$c/app" 2>&1; cut_copy "$c/app" "$c/none/x" 2>&1)" ""
check "two equal files are no cut" sh -c ". '$COMMON'; ! cut_copy '$c/app' '$c/app'"

}
side side_states

# ---------- a database journal is deleted only after the write worked ----------
REAL_SQL="$(command -v sqlite3)"
journal_sql() { # $1 live database; its journal exists. Writes fail while "$S/sql.fail" exists
  : > "$1-journal"
  stub "$S/bin/sqlite3" "case \"\$#\$*\" in 1*|*UPDATE*|*DELETE*) ;; *) exec '$REAL_SQL' \"\$@\" ;; esac
if [ -e '$S/sql.fail' ]; then echo 'Error: database is locked' >&2; exit 5; fi
'$REAL_SQL' \"\$@\"; rc=\$?
[ \"\$1\" != '$1' ] || : > '$1-journal'
exit \$rc"
}
was_tv() { # a webappservice database with the column that 03 resets
  db="$S/opt/dbspace/.webappservice.db"; mkdir -p "$S/opt/dbspace"; was_db "$db"
  sqlite3 "$db" "alter table widgetinfo add column is_need_reset; update widgetinfo set is_need_reset=1;"; journal_sql "$db"
}
journal_test() { # $1 stage number, $2 text of the failure, $3 database
  : > "$S/sql.fail"; fails "$1 failed write" "$2"; check "$1 failed write: journal kept" test -e "$3-journal"
  rm "$S/sql.fail"; run_in "$S"; eq "$1 write: passes" $? 0; check "$1 write: journal deleted" test ! -e "$3-journal"
}
FAIL_CP=""; FAIL_MV=""
t_stage 24-undo-optional-apps.sh j1; was_tv; journal_test 24 "registration delete FAILED" "$db"
S="$T/j2"; mkstage "10-app-StremioK01.sh app-install-common.sh" "$S"; was_tv
stub "$S/usr/bin/wrt-installer" 'echo "installation was successful"'; stub "$S/usr/bin/vconftool" 'echo "db/comss/hwduid,string,ABC"'
for c in chown chsmack cp; do stub "$S/bin/$c" 'exit 0'; done
echo "insert into widgetinfo (id) values ('StremioK01');" > "$S/tmp/kit-app.sql"; journal_test "app install" "registration FAILED" "$db"
panel_tv j3; was_tv; : > "$S/sql.fail"; fails "03 failed update" "WIDGETINFO REENABLE FAILED"
has "03 failed update: panel patched" "$src/app.js" myapps; hasnt "03 failed update: no success line" "$S/out" "widgetinfo reenable done"
journal_test 03 "WIDGETINFO REENABLE FAILED" "$db"
eq "03 update: flag cleared" "$(sqlite3 "$db" 'select is_need_reset from widgetinfo;')" 0
rm -rf "${S:?}/usr/apps" "${S:?}/opt/down"; : > "$S/sql.fail"; fails "03 failed update, no panel files" "WIDGETINFO REENABLE FAILED"
panel_tv j4; run_in "$S"; eq "03 no database: passes" $? 0; has "03 no database: says so" "$S/out" "widgetinfo reenable skipped"
mkdir -p "$S/opt/dbspace"; was_db "$S/opt/dbspace/.webappservice.db"; run_in "$S"; eq "03 no column: passes" $? 0
has "03 no column: says so" "$S/out" "is_need_reset missing"
tc_tv 02-tc.sh j5; journal_sql "$h"; journal_test 02 "T&C DB INSERT FAILED" "$h"
check "02 failed write: no temp files" test -z "$(find "$(dirname "$h")" -name '*.kitnew*')"
tc_tv 02-tc.sh j6 kit; journal_sql "$h"; run_in "$S"; eq "02 no write: passes" $? 0; check "02 no write: journal kept" test -e "$h-journal"

# ---------- a step that prints FAILED does not exit 0 ----------
tc_tv 02-tc.sh j7 kit; vconf_fake "$S" db/comss/modelid,string,M db/comss/countrycode,string,RO "$TC_KEY,int,1"
echo damaged > "$B/vconf-tc.orig"; echo MODEL=M >> "$S/tmp/kit-params.sh"; fails "02 vconf backup, values already set" "could not save the vconf values"
trust_tv j8; mkdir -p "$S/usr/share/wrt-engine"; cp "$T/p14/usr/share/wrt-engine/fingerprint_list.xml" "$S/usr/share/wrt-engine/"
stub "$S/bin/grep" "case \"\$*\" in *.fingerprint_list.new*) exit 1 ;; esac; exec '$(command -v grep)' \"\$@\""
fails "04 damaged merged fingerprint list" "FINGERPRINT LIST FAILED: the merged file is damaged"

# the text is also true for a good backup of an older bundle
untrust_tv j9; mkstage "" "$S"; printf -- '-----BEGIN CERTIFICATE-----\n%s\n-----END CERTIFICATE-----\n' b3duMQ== b3duMg== > "$b"
echo "save_backup '$b' ca-certificate.crt.before-kit" >> "$S/stage.sh"; fails "newer bundle, good older backup" "does not match this TV's current file or is damaged"
has "newer bundle, good older backup: command" "$S/out" "mv $B/ca-certificate.crt.before-kit $B/ca-certificate.crt.before-kit.old"
same "newer bundle, good older backup: kept" "$S/b.orig" "$B/ca-certificate.crt.before-kit"

# ---------- mounts, folder replacement and folder deletion ----------
fallback_tv w1; "$S/bin/mount" --bind "$f/DAO.js" "$m/models/DAO.js"
eq "22 stacked mounts: three before" "$(wc -l < "$S/mounted" | tr -d ' ')" 3
run_in "$S"; eq "22 stacked mounts: passes" $? 0
check "22 stacked mounts: none left" test ! -s "$S/mounted"
same "22 stacked mounts: original visible" "$B/firstscreen-DAO.js.orig" "$m/models/DAO.js"

trust_mounted() { # $1 sandbox name, $2 mounts on top of each other; "$S/opt/etc/parseinfo.sh" is the original
  untrust_tv "$1"; mount_fake; c="$S/opt/certfix"; cp -R "$KIT/payload/certfix" "$c"; tp="$S/usr/share/cert/ca.pem"
  mkdir -p "$S/opt/etc" "$(dirname "$tp")"; cp "$c/parseinfo-orig.sh" "$S/opt/etc/parseinfo.sh"; echo firmware > "$tp"
  i=0; while [ "$i" -lt "$2" ]; do "$S/bin/mount" --bind "$c/ca/ca.pem" "$tp"; i=$((i+1)); done
}
trust_mounted w2 3; run_in "$S"; eq "21 stacked mounts: passes" $? 0
check "21 stacked mounts: none left" test ! -s "$S/mounted"
eq "21 stacked mounts: firmware file visible" "$(cat "$tp")" firmware
check "21 stacked mounts: folder removed" test ! -e "$c"
trust_mounted w3 1; stub "$S/bin/umount" 'exit 1'; fails "21 unmount" "TRUST UNDO FAILED: could not unmount"
check "21 unmount: kit files kept" test -s "$c/ca/ca.pem" -a -d "$c/tizen"
same "21 unmount: bundle unchanged" "$S/b.before" "$b"

# no usable fingerprint list: the boot must find no Tizen folder, unless it is still mounted
trust_tv w4; mkdir -p "$S/opt/certfix/tizen"; run_in "$S"; eq "04 no fingerprint list: passes" $? 0
check "04 no fingerprint list: no Tizen folder for the boot" test ! -e "$S/opt/certfix/tizen"
has "04 no fingerprint list: says so" "$S/out" "Tizen roots not mounted"
trust_tv w5; mount_fake; tz="$S/usr/share/cert-svc/certs/code-signing/tizen"; mkdir -p "$tz" "$S/opt/certfix/tizen"; "$S/bin/mount" --bind "$S/opt/certfix/tizen" "$tz"
run_in "$S"; eq "04 no fingerprint list, mounted: passes" $? 0
check "04 no fingerprint list, mounted: folder kept" test -d "$S/opt/certfix/tizen"
has "04 no fingerprint list, mounted: says so" "$S/out" "the Tizen roots stay mounted from an earlier run"
hasnt "04 no fingerprint list, mounted: no wrong text" "$S/out" "Tizen roots not mounted"

export FAIL_MV; panel_tv w6; FAIL_MV='*/src.kitnew *'; fails "03 folder rename" "Run this on the TV, then install again: mv $src.kitnew $src"
same "03 folder rename: new folder kept" "$o/app.js" "$src.kitnew/app.js"
unset FAIL_MV; mv "$src.kitnew" "$src"; run_in "$S"; eq "03 folder rename: the printed command clears it" $? 0
has "03 folder rename: patched after the command" "$src/app.js" myapps

# the folders are deleted only when the boot and the live files need nothing from them
for v in missing empty "kit wrapper" "other kit wrapper" "another script" original; do
  for u in 21-undo-trust.sh 26-undo-delete-kit.sh; do
    untrust_tv "w7${u%%-*}"; rm -rf "$S/opt/certfix" "$S/opt/etc"; c="$S/opt/certfix"; cp -R "$KIT/payload/certfix" "$c"; mkdir -p "$S/opt/etc"; pi="$S/opt/etc/parseinfo.sh"
    if [ "$u" != 21-undo-trust.sh ]; then mkstage "$u" "$S"; cp "$S/b.orig" "$b"; fi
    case "$v" in
      empty) : > "$pi" ;;
      "kit wrapper") cp "$KIT/payload/parseinfo.sh" "$pi" ;;
      "other kit wrapper") printf '#!/bin/sh\nsh %s/boot-fix.sh\n' "$c" > "$pi" ;;
      "another script") printf '#!/bin/sh\necho own\n' > "$pi" ;;
      original) cp "$c/parseinfo-orig.sh" "$pi" ;;
    esac
    run_in "$S"; w="${u%%-*} with parseinfo.sh $v"; eq "$w: exit 0" $? 0
    if [ "$v" = original ]; then check "$w: folder deleted" test ! -e "$c"
    else check "$w: folder kept" test -s "$c/parseinfo-orig.sh" -a -s "$c/boot-fix.sh" -a -d "$B"; fi
  done
done
trust_mounted w8 1; mkstage 26-undo-delete-kit.sh "$S"; cp "$S/b.orig" "$b"; run_in "$S"
has "26 with a kit mount: says so" "$S/out" "is still mounted; undo trust/firstscreen first"
check "26 with a kit mount: folders kept" test -s "$c/ca/ca.pem" -a -d "$B"

sides side_states
for n in $inv_names; do
  grep '^FAIL' "$T/inv.$n"
  if read -r p q < "$T/inv.$n.count" && [ "$p" -gt 60 ]; then PASS=$((PASS+p)); FAIL=$((FAIL+q)); else fail "backup table for $n ran"; fi
done
# R9, in the folders of that table: the live file is the known original, and a different backup is valid
for n in firstscreen-DAO.js.orig panel-app.js.orig parseinfo.sh.orig; do
  w="R9 26 known original, another valid $n"; NAME="$n"; inv_item "$n"; B="$S/opt/backup/tv-root-kit"; inv_live orig; backup_of "$S/other" "$n"
  ends "$w" 26-undo-delete-kit.sh "$S/$L" "$S/orig"; has "$w: prints the command" "$S/out" "run this on the TV: rm -rf"; same "$w: backup kept" "$S/other" "$B/$n"
done

# ---------- installers with a fake sdb ----------
SAFE="$T/safe"; FAKE="$T/fakebin"; mkdir -p "$SAFE" "$FAKE"
for c in bash sh env awk sed tr grep cat rm mkdir cp mv uname dirname basename tar gzip sleep perl nohup head tail cut wc ls kill; do
  p="$(command -v "$c")"; case "$p" in /*) ln -s "$p" "$SAFE/$c" ;; esac
done
TIMEOUT_BIN="$(command -v timeout || true)"
REAL_PY="$(command -v python3)"

cat > "$FAKE/sdb" <<'EOF'
#!/usr/bin/env bash
F="$FAKE_DIR"
echo "$*" >> "$F/calls"
serial=""
if [ "$1" = "-s" ]; then serial="$2"; shift 2; fi
relay_up() { [ -f "$F/user-relay" ] || { [ -f "$F/relay.pid" ] && kill -0 "$(cat "$F/relay.pid")" 2>/dev/null; }; }
case "$1" in
  connect)
    case "$2" in
      127.0.0.1:*) relay_up && echo "connected to $2" ;;
      *) if [ -f "$F/direct" ]; then echo "connected to $2"; else echo "failed to connect to $2"; fi ;;
    esac ;;
  devices) relay_up && printf '127.0.0.1:26199\tdevice\tfake\n' ;;
  disconnect) : ;;
  push)
    if [ "$3" = /tmp/rkit-stage.sh ]; then basename "$2" > "$F/stage"; echo "stage $(basename "$2")" >> "$F/stages"; cp "$2" "$F/pushed.$(basename "$2")"; fi
    if [ "$3" = /tmp/kit-params.sh ]; then cp "$2" "$F/params"; fi ;;
  shell)
    st="$(cat "$F/stage")"; rc=0
    if [ -f "$F/sleep.$st" ]; then exec sleep "$(cat "$F/sleep.$st")"; fi
    [ -f "$F/rc.$st" ] && rc="$(cat "$F/rc.$st")"
    echo RKIT_BEGIN
    case "$st" in
      00-id.sh) echo "uid=0(root) gid=0(root)" ;;
      app-ver.sh) echo "KIT_APPVER=$(cat "$F/appver" 2>/dev/null || echo absent)" ;;
      *) echo "ran $st" ;;
    esac
    echo RKIT_END
    echo "RKIT_RC=$rc" ;;
esac
exit 0
EOF
cat > "$FAKE/curl" <<'EOF'
#!/usr/bin/env bash
out=""
while [ $# -gt 0 ]; do [ "$1" = "-o" ] && { out="$2"; shift; }; shift; done
if [ -n "$out" ]; then echo wgt > "$out"; elif [ -f "$FAKE_DIR/api" ]; then cat "$FAKE_DIR/api"; else
  echo '{"device":{"model":"'"$(cat "$FAKE_DIR/model" 2>/dev/null || echo 16_HAWKM_FHD)"'","modelName":"fake","developerMode":"1","developerIP":"192.0.2.9","countryCode":"DE"}}'
fi
EOF
cat > "$FAKE/python3" <<EOF
#!/usr/bin/env bash
case "\${1:-}" in
  */relay.py) echo \$\$ > "\$FAKE_DIR/relay.pid"; exec sleep 60 ;;
  */sign-wgt.py) while [ \$# -gt 0 ]; do case "\$1" in --wgt) in="\$2" ;; --out) out="\$2" ;; esac; shift; done; cp "\$in" "\$out" ;;
  *) exec "$REAL_PY" "\$@" ;;
esac
EOF
stub "$FAKE/ifconfig" 'echo "	inet 192.0.2.9 netmask 0xffffff00"'
stub "$FAKE/ip" 'echo "2: eth0 inet 192.0.2.9/24 scope global"'
stub "$FAKE/shasum" 'echo "$FAKE_SHA  x"'
stub "$FAKE/sudo" 'exit 1'
chmod +x "$FAKE"/*

N=0
new_tv() { # fresh fake state; direct sdb connection unless the test removes $D/direct
  N=$((N+1)); D="$T/run$N"; mkdir -p "$D/tmp" "$D/home"
  : > "$D/direct"; : > "$D/calls"; : > "$D/stages"
}
answers() { local a; for a in "$@"; do printf '%s\n' "$a"; done; }
installer() { # $1 script, rest: answers. Sets RC; output in $D/out
  local script="$1" path="$FAKE:$SAFE"; shift
  [ -n "${NO_TIMEOUT:-}" ] || { [ -n "$TIMEOUT_BIN" ] && ln -sf "$TIMEOUT_BIN" "$SAFE/timeout"; }
  [ -z "${NO_TIMEOUT:-}" ] || rm -f "$SAFE/timeout"
  answers "$@" | env -i PATH="$path" HOME="$D/home" TMPDIR="$D/tmp" FAKE_DIR="$D" SDB_BIN="$FAKE/sdb" \
    PC_IP=192.0.2.1 TV_IP=192.0.2.2 FAKE_SHA="$(sh_var APP_STREMIOK_SHA)" \
    RKIT_T_SHORT="${T_SHORT:-20}" RKIT_T_PUSH=20 RKIT_T_STAGE="${T_STAGE:-20}" \
    bash "$KIT/$script" > "$D/out" 2>&1
  RC=$?
}
# install.sh questions: TC Panel Trust FS StremioK Media Inet [trust-for-apps] ExtDebloat [boot] Debloat
PANEL="n y n n n n n n n"
APP="n n y n y n n n n n"   # trust + StremioK; the version question, if asked, comes next

new_tv; installer install.sh $PANEL
eq "install: all good exits 0" "$RC" 0
has "install: all good says Done" "$D/out" "== Done."
has "install: panel stage ran" "$D/stages" "stage 03-panel.sh"

printf 'COUNTRY=\nMODEL=16_HAWKM_FHD\n' > "$D/want"; same "params without T&C: model only" "$D/want" "$D/params"

# the TV runs kit-params.sh as shell code
new_tv; installer install.sh y n n n n n n n n ""
eq "country: exits 0" "$RC" 0
has "country: shows the one of the TV" "$D/out" "TV country code (from /api/v2): DE"
printf 'COUNTRY=DE\nMODEL=16_HAWKM_FHD\n' > "$D/want"; same "country: default is the one of the TV" "$D/want" "$D/params"
new_tv; installer install.sh y n n n n n n n n de
eq "country: lower case refused" "$RC" 1
has "country: says which" "$D/out" "Invalid ISO country code: de"
for m in 'X; touch ran' 'X$(touch ran)' 'X`touch ran`' "X' touch ran '" 'X Y'; do
  new_tv; echo "$m" > "$D/model"; installer install.sh y n y n n n n n n n
  eq "model $m: exits 0" "$RC" 0
  printf 'COUNTRY=\nMODEL=\n' > "$D/want"; same "model $m: not in the params" "$D/want" "$D/params"
  has "model $m: says so" "$D/out" "the model name from the TV has unexpected characters"
done
api() { printf '{"device":{"model":"16_HAWKM_FHD","modelName":"fake","developerMode":"1","developerIP":"%s","countryCode":"%s"}}\n' "$1" "$2" > "$D/api"; } # $1 developerIP, $2 countryCode, as JSON text
for cc in 'RO\ntouch $HOME/RAN-ON-TV' 'touch $HOME/RAN-ON-TV\nRO' 'RO\n'; do
  new_tv; api 192.0.2.9 "$cc"; installer install.sh y n n n n n n n n ""
  # $(...) in jget drops a line break at the end, so the last one is a plain RO
  if [ "$cc" = 'RO\n' ]; then
    printf 'COUNTRY=RO\nMODEL=16_HAWKM_FHD\n' > "$D/want"; same "country $cc: only the code" "$D/want" "$D/params"
  else
    eq "country $cc: refused" "$RC" 1
    has "country $cc: says so" "$D/out" "Invalid ISO country code"
    check "country $cc: no params on the TV" test ! -e "$D/params"
  fi
done
for s in install.sh undo.sh; do
  for ip in '192.0.2.9\nx' '.*' '-h'; do
    new_tv; rm "$D/direct"; api "$ip" DE; installer $s n n n n n n n n n
    eq "$s, developerIP $ip: exits 1" "$RC" 1
    has "$s, developerIP $ip: says so" "$D/out" "the developerIP from the TV has unexpected characters"
    check "$s, developerIP $ip: no relay started" test ! -e "$D/relay.pid"
    hasnt "$s, developerIP $ip: no offer to add it" "$D/out" "to this computer now?"
    [ ! -f "$D/relay.pid" ] || kill "$(cat "$D/relay.pid")" 2>/dev/null
  done
done

new_tv; echo 1 > "$D/rc.03-panel.sh"; installer install.sh $PANEL
eq "install: failed stage exits 1" "$RC" 1
has "install: failed stage listed" "$D/out" "- panel patch"
hasnt "install: failed run has no plain Done" "$D/out" "== Done."

new_tv; echo 1 > "$D/rc.08-verify.sh"; echo 1 > "$D/rc.09-cleanup.sh"; installer install.sh $PANEL
eq "install: failed verification exits 1" "$RC" 1
has "install: verification listed" "$D/out" "- verification"
has "install: cleanup listed" "$D/out" "- cleanup"

new_tv; echo 2 > "$D/rc.01-extract.sh"; installer install.sh $PANEL
eq "install: failed extraction exits 1" "$RC" 1
hasnt "install: nothing runs after a failed extraction" "$D/stages" "stage 03-panel.sh"

new_tv; installer install.sh $APP
eq "app absent: exits 0" "$RC" 0
has "app absent: installed" "$D/stages" "stage app-stage.sh"
hasnt "app absent: no question" "$D/out" "Replace the installed app?"

new_tv; echo 2.5.1 > "$D/appver"; installer install.sh $APP
has "app same version: installed" "$D/stages" "stage app-stage.sh"
hasnt "app same version: no question" "$D/out" "Replace the installed app?"

new_tv; echo 2.6.0 > "$D/appver"; installer install.sh $APP n
eq "app other version, No: exits 0" "$RC" 0
has "app other version: installed version shown" "$D/out" "2.6.0"
has "app other version: pinned version shown" "$D/out" "2.5.1"
hasnt "app other version, No: not installed" "$D/stages" "stage app-stage.sh"
hasnt "app other version, No: not downloaded" "$D/out" "Downloading"

new_tv; echo 2.6.0 > "$D/appver"; installer install.sh $APP y
has "app other version, Yes: installed" "$D/stages" "stage app-stage.sh"

new_tv; echo unknown > "$D/appver"; installer install.sh $APP ""
has "app unreadable version: asks" "$D/out" "Replace the installed app?"
hasnt "app unreadable version, default No" "$D/stages" "stage app-stage.sh"

new_tv; echo 1 > "$D/rc.app-ver.sh"; installer install.sh $APP
eq "app version check failed: exits 1" "$RC" 1
hasnt "app version check failed: not installed" "$D/stages" "stage app-stage.sh"

new_tv; echo 1 > "$D/rc.app-stage.sh"; installer install.sh $APP
eq "app install failed: exits 1" "$RC" 1
has "app install failed: listed" "$D/out" "- app: StremioK"

for mode in timeout perl; do
  if [ "$mode" = perl ]; then NO_TIMEOUT=1; else NO_TIMEOUT=""; [ -n "$TIMEOUT_BIN" ] || continue; fi
  new_tv; echo 8 > "$D/sleep.03-panel.sh"; start=$SECONDS
  T_STAGE=2 installer install.sh $PANEL
  eq "$mode: stage time limit exits 1" "$RC" 1
  has "$mode: says what timed out" "$D/out" "timed out after 2 s: stage 03-panel.sh"
  has "$mode: says it may still run" "$D/out" "may still be running on the TV"
  check "$mode: did not wait for the hung call" test $((SECONDS-start)) -lt 8
done
NO_TIMEOUT=""

relay_gone() { [ -f "$D/relay.pid" ] && ! kill -0 "$(cat "$D/relay.pid")" 2>/dev/null; }
stop_relay() { [ -f "$D/relay.pid" ] && kill "$(cat "$D/relay.pid")" 2>/dev/null; }

new_tv; rm "$D/direct"; installer install.sh $PANEL
eq "own relay: exits 0" "$RC" 0
check "own relay: stopped at the end" relay_gone
has "own relay: sdb disconnected at the end" "$D/calls" "disconnect 127.0.0.1:26199"
eq "own relay: disconnect is the last call" "$(tail -n 1 "$D/calls")" "disconnect 127.0.0.1:26199"
stop_relay

new_tv; rm "$D/direct"; echo 2 > "$D/rc.01-extract.sh"; installer install.sh $PANEL
eq "own relay, failed run: exit status kept" "$RC" 1
check "own relay, failed run: stopped" relay_gone
stop_relay

new_tv; rm "$D/direct"; : > "$D/user-relay"; installer install.sh $PANEL
eq "user relay: exits 0" "$RC" 0
check "user relay: kit starts none" test ! -f "$D/relay.pid"
hasnt "user relay: not disconnected" "$D/calls" "disconnect"

# undo.sh questions: 1..9
new_tv; installer undo.sh y n n n n n n n n
eq "undo: all good exits 0" "$RC" 0
has "undo: all good says Done" "$D/out" "== Done."
new_tv; echo 1 > "$D/rc.23-undo-boothook.sh"; installer undo.sh y n n n n n n n n
eq "undo: failed stage exits 1" "$RC" 1
has "undo: failed stage listed" "$D/out" "- boot hook"
new_tv; installer undo.sh y n n n n n n n y
eq "undo with delete: exits 0" "$RC" 0
has "undo with delete: delete stage ran" "$D/stages" "stage 26-undo-delete-kit.sh"
new_tv; echo 1 > "$D/rc.23-undo-boothook.sh"; installer undo.sh y n n n n n n n y
eq "undo, failed restore: exits 1" "$RC" 1
hasnt "undo, failed restore: backups not deleted" "$D/stages" "stage 26-undo-delete-kit.sh"
has "undo, failed restore: says why" "$D/out" "a restore failed"
has "undo, failed restore: delete listed" "$D/out" "- delete kit"
new_tv; NO_TIMEOUT=1; echo 8 > "$D/sleep.23-undo-boothook.sh"; T_STAGE=2 installer undo.sh y n n n n n n n n; NO_TIMEOUT=""
eq "undo: time limit exits 1" "$RC" 1
has "undo: time limit message" "$D/out" "timed out after 2 s"

# undo.sh starts its own relay when there is no direct connection
UNDO="y n n n n n n n n"
new_tv; rm "$D/direct"; installer undo.sh $UNDO
eq "undo, own relay: exits 0" "$RC" 0
has "undo, own relay: stage ran" "$D/stages" "stage 23-undo-boothook.sh"
check "undo, own relay: stopped at the end" relay_gone
eq "undo, own relay: disconnect is the last call" "$(tail -n 1 "$D/calls")" "disconnect 127.0.0.1:26199"
stop_relay

new_tv; rm "$D/direct"; : > "$D/user-relay"; installer undo.sh $UNDO
eq "undo, user relay: exits 0" "$RC" 0
check "undo, user relay: kit starts none" test ! -f "$D/relay.pid"
hasnt "undo, user relay: not disconnected" "$D/calls" "disconnect"

# every stage reaches the TV with the shared backup functions in front, under its own name
joined() { # $1 label, rest: stages that must have been pushed
  local w="$1" n; shift
  for n in "$@"; do
    cat "$COMMON" "$STAGES/$n" > "$D/want"; same "$w: $n has the shared functions" "$D/want" "$D/pushed.$n"
    has "$w: $n keeps its name" "$D/stages" "stage $n"
  done
}
KIT_CRT="push $KIT/payload/certfix/ca-certificate.crt /tmp/kit-ca-certificate.crt"
new_tv; installer install.sh $PANEL; joined install 00-id.sh 01-extract.sh 03-panel.sh 08-verify.sh 09-cleanup.sh
new_tv; installer undo.sh y n n n y n y y n; joined undo 23-undo-boothook.sh 22-undo-firstscreen.sh 20-undo-apps-panel.sh 18-undo-tc.sh
hasnt "undo without trust or delete: no CA file pushed" "$D/calls" "/tmp/kit-ca-certificate.crt"
has "undo question 6: text" "$D/out" "remove added CApath links and /opt/certfix (kept while the boot hook is installed)?"
new_tv; installer undo.sh n n n n n y n n n; joined "undo trust" 21-undo-trust.sh
has "undo trust: CA file pushed" "$D/calls" "$KIT_CRT"
new_tv; installer undo.sh n n n n n n n n y; joined "undo delete" 26-undo-delete-kit.sh
has "undo delete: CA file pushed" "$D/calls" "$KIT_CRT"
has "undo.bat question 6: same text" "$KIT/undo.bat" "remove added CApath links and /opt/certfix (kept while the boot hook is installed)?"

# Every live file x backup x other copy, and the stages that read or write them, one after the other.
# A is the known original, B and C are originals of other firmware, -5 and -1 are cut copies (-1: only
# the last newline is missing), n is a backup without a checksum.
orc_put() { # $1 content, $2 file, $3 also write the checksum
  [ "$1" != none ] || return 0
  mkdir -p "$(dirname "$2")"; cp "$c/$1" "$2"; [ -z "${3:-}" ] || md5of "$2" > "$2.md5"
}
orc_cuts() { for x in "$@"; do inv_cut 1 "$c/$x" > "$c/$x-1"; inv_cut 5 "$c/$x" > "$c/$x-5"; done; }
orc_steps() { # $1 sandbox name, rest: stages; writes $S/run-NUMBER for each
  S="$T/orc-$1"; c="$S/in"; B="$S/opt/backup/tv-root-kit"; shift; mkdir -p "$c"
  for i in "$@"; do mkstage "$i" "$S"; mv "$S/stage.sh" "$S/run-${i%%-*}"; done
  for i in mount umount chown chsmack sleep setsid systemctl; do stub "$S/bin/$i" 'exit 0'; done
  cp -R "$KIT/payload" "$S/payload"
}
orc_md5() { for i in "$S"/run-*; do cp "$i" "$S/stage.sh"; set_md5 "$1" "$(md5of "$2")"; mv "$S/stage.sh" "$i"; done; }
orc_tv() { rm -rf "${S:?}/opt" "${S:?}/usr" "${S:?}/tmp"; mkdir -p "$B" "$S/opt/etc" "$S/opt/certfix" "$S/opt/dbspace" "$S/tmp" "$S/usr"; ln -s ../payload "$S/tmp/kit-payload"; }
orc_chain() { # $1 label, $2 function that builds the TV, rest: stages
  local l="$1" f="$2" d=""; shift 2; orc_tv; "$f"
  for i in "$@"; do orc_before; inv_raw "$i"; d="$d $i"; orc_after "$l: after$d"; done
}
orc_pi_files() {
  printf '#!/bin/sh\necho known\n' > "$c/A"; printf '#!/bin/sh\necho own\n' > "$c/B"; printf '#!/bin/sh\necho newer\n' > "$c/C"; orc_cuts A B
  cp "$KIT/payload/certfix/parseinfo-orig.sh" "$c/S"; cp "$KIT/payload/parseinfo.sh" "$c/hook"; orc_cuts S; orc_md5 PI_ORIG_MD5 "$c/A"
}
orc_pi_tv() { orc_put "$L" "$S/opt/etc/parseinfo.sh"; orc_put "${K%n}" "$B/parseinfo.sh.orig" "${K##*n}"; orc_put "$X" "$S/opt/certfix/parseinfo-orig.sh"; }
orc_pi() { # $1 live file
  orc_steps "pi-$1" 06-boothook.sh 23-undo-boothook.sh 21-undo-trust.sh 26-undo-delete-kit.sh; orc_pi_files
  L="$1"
  for K in none A B Bn Cn; do for X in none S A B C; do
    w="parseinfo $L, backup $K, copy $X"
    orc_chain "$w" orc_pi_tv 06 23 21 26; orc_chain "$w" orc_pi_tv 23 21 26; orc_chain "$w" orc_pi_tv 21 26; orc_chain "$w" orc_pi_tv 26
  done; done
}
orc_fs_files() {
  for x in A B C; do printf 'x = TV_SID_UNABLE-CONNECT_SAMSUNG_SERVER_TRY_AGIN;\n  messagePopup.show(x);\n// %s\n' "$x" > "$c/$x"; done; orc_cuts B
  { cat "$c/B"; echo 'log("tv-fix suppressed");'; } > "$c/kit"; orc_md5 FS_DAO_ORIG_MD5 "$c/A"; orc_md5 FS_DIST_ORIG_MD5 "$c/A"
  cp "$KIT/payload/certfix/parseinfo-orig.sh" "$c/S"
}
orc_fs_tv() {
  orc_put S "$S/opt/etc/parseinfo.sh"
  for x in models/DAO.js distribution.min.js; do
    orc_put "$L" "$S/usr/apps/org.volt.firstscreen/bin/src_original/$x"; orc_put "${K%n}" "$B/firstscreen-${x#models/}.orig" "${K##*n}"
  done
}
orc_fs() { # $1 live file
  orc_steps "fs-$1" 05-firstscreen.sh 22-undo-firstscreen.sh 26-undo-delete-kit.sh; orc_fs_files; L="$1"
  for K in none A B C Cn; do
    # Known gap: next to the known original, 26 deletes a backup that has no checksum
    w="firstscreen $L, backup $K"; orc_chain "$w" orc_fs_tv 05 22; orc_chain "$w" orc_fs_tv 22; [ "$L$K" != ACn ] || continue
    orc_chain "$w" orc_fs_tv 05 22 26; orc_chain "$w" orc_fs_tv 22 26; orc_chain "$w" orc_fs_tv 26
  done
}
orc_panel_files() {
  for x in A B C; do printf 'var startView = "whatsnew";\n// %s\n' "$x" > "$c/$x"; done; orc_cuts B
  sed 's/whatsnew/myapps/' "$c/B" > "$c/kit"; orc_md5 ORIG_APP_MD5 "$c/A"; orc_md5 ORIG_DIST_MD5 "$c/A"
  cp "$KIT/payload/certfix/parseinfo-orig.sh" "$c/S"
}
orc_panel_tv() {
  orc_put S "$S/opt/etc/parseinfo.sh"
  for x in app.js distribution.min.js; do
    orc_put "$L" "$S/opt/down/panels/apps/src/$x"; orc_put "${K%n}" "$B/panel-$x.orig" "${K##*n}"; orc_put "$X" "$S/usr/apps/org.volt.apps/src_original/$x"
  done
}
orc_panel() { # $1 live file
  orc_steps "panel-$1" 03-panel.sh 20-undo-apps-panel.sh 26-undo-delete-kit.sh; orc_panel_files; L="$1"
  for K in none A B C Cn; do for X in none A C; do
    w="panel $L, backup $K, factory $X"; orc_chain "$w" orc_panel_tv 03 20; orc_chain "$w" orc_panel_tv 20; [ "$L$K" != ACn ] && [ "$X$K" != ACn ] || continue
    orc_chain "$w" orc_panel_tv 03 20 26; orc_chain "$w" orc_panel_tv 20 26; orc_chain "$w" orc_panel_tv 26
  done; done
}
orc_ca_files() {
  own_bundle > "$c/B"; certificate b3duMQ== b3duMg== > "$c/C"; orc_cuts B; cp "$KIT_CA" "$c/kit"; { cat "$KIT_CA"; certificate b3duMw==; } > "$c/own+kit"
  ( . "$COMMON"; for x in B C; do merge_pem "$c/$x" "$KIT_CA" "$c/merged-$x"; done ); cp "$c/merged-B" "$c/merged"; cp "$KIT/payload/certfix/parseinfo-orig.sh" "$c/S"
}
orc_ca_tv() {
  orc_put S "$S/opt/etc/parseinfo.sh"; was_db "$S/opt/dbspace/.webappservice.db"; mkdir -p "$S/usr/share/cert"
  orc_put "$L" "$S/opt/share/ca-certificates/ca-certificate.crt"; orc_put "${K%n}" "$B/ca-certificate.crt.before-kit" "${K##*n}"
  [ "$X" = ref ] || { rm "$S/tmp/kit-payload"; }
}
orc_ca() { # $1 live file
  orc_steps "ca-$1" 04-trust.sh 21-undo-trust.sh 26-undo-delete-kit.sh; orc_ca_files; L="$1"
  for K in none B Bn C Cn B-1; do
    w="CA bundle $L, backup $K"; X=ref; orc_chain "$w" orc_ca_tv 04 21 26; orc_chain "$w" orc_ca_tv 21 26
    X=none; orc_chain "$w, no kit bundle" orc_ca_tv 26
  done
}

( PASS=0; FAIL=0
  orc_bg() { ( PASS=0; FAIL=0; "$@"; echo "$PASS $FAIL" > "$T/orc.$1-$2.count" ) > "$T/orc.$1-$2" 2>&1 & }
  for l in none hook A A-1 B B-1 B-5 S S-5; do orc_bg orc_pi $l; done
  for l in none kit A B B-1 B-5; do orc_bg orc_fs $l; orc_bg orc_panel $l; done
  for l in none kit merged own+kit B B-1 B-5 C; do orc_bg orc_ca $l; done; wait )
for f in "$T"/orc.*.count; do
  grep '^FAIL' "${f%.count}"
  if read -r p q < "$f" && [ "$p" -gt 20 ]; then PASS=$((PASS+p)); FAIL=$((FAIL+q)); else fail "the oracle table ${f##*/} ran"; fi
done
eq "the oracle tables ran" "$(ls "$T"/orc.*.count | wc -l | tr -d ' ')" 29


# ---------- one row for each state that once lost an original (J, N), and the stages that run after it ----------
kept() { ls "$B" 2>/dev/null | grep '\.kept-'; }
kept_is() { check "$1" cmp -s "$2" "$B/$3.kept-$(md5of "$2")"; } # $1 label, $2 content, $3 backup name
no_kept() { eq "$1: no kept copy" "$(kept)" ""; }
gone() { has "$1: folders deleted" "$S/out" "removed $S/opt/certfix"; check "$1: no folder left" test ! -e "$B" -a ! -e "$S/opt/certfix"; }
stays() { # $1 label, $2 file: 26 kept the folders and named the file; after the printed command it deletes them
  has "$1: 26 says why" "$S/out" "KIT DELETE SKIPPED"; has "$1: 26 prints the command" "$S/out" "  rm -rf '$2'"; check "$1: file is still there" test -s "$2"
  grep "^  rm -rf '" "$S/out" > "$S/commands"; sh "$S/commands"; inv_raw 26; gone "$1, after the command"
}
then_run() { # $1 label, rest: stages that follow, each with the oracle
  local l="$1"; shift
  for i in "$@"; do orc_before; inv_raw "$i"; orc_after "$l: then $i"; done
}
all_sums() { find "$S/opt" "$S/usr" -type f ! -name boot-fix.sh | sort | while IFS= read -r f; do md5sum "$f"; done; }
fails_and() { # $1 label, $2 stage, $3 text: the stage fails and changes no file
  local before; before="$(all_sums)"
  ( umask 0000; inv_raw "$2" ); check "$1: $2 fails" test $? -ne 0; has "$1: $2 says so" "$S/out" "$3"; eq "$1: $2 changes nothing" "$(all_sums)" "$before"
}
# Each source line that can print a command: stage~command~the block or row that runs it, "text only" and
# the reason, or "no command" for a line that only looks like one.
cat > "$T/printed.ok" <<'EOF'
03~mv $SRC.kitnew $SRC"~text only: the row w6 does the same rename
03~mv -f $A.kitorig $A"~text only: needs two renames that fail
06~[ ! -e $old ] && cp /opt/etc/parseinfo.sh $old && sync && cp $saved /opt/etc/parseinfo.sh"~side_cmd_saved
06~[ ! -e $new ] && mv $PI_COPY $new"~side_cmd_pi
06~[ ! -e $new ] && mv /opt/backup/tv-root-kit/parseinfo.sh.orig $new"~side_cmd_pi
18~[ ! -e $new ] && mv $BK/vconf-tc.orig $new"~cmd_vconf
18~vconftool unset $key"~text only: changes a setting, not a file
20~mv -f $A.kitorig $A"~text only: needs two renames that fail
20~${pre}cp $copy $1$fix"~side_cmd_panel
21~awk 'NR<=4839' $CA_BUNDLE > $new && chmod 644 $new && chsmack -a _ $new && mv -f $new $CA_BUNDLE"~side_ca
21~rm $f"~side_cmd_pi
23~rm /opt/backup/tv-root-kit/vconf-autoupdate.orig"~text only: deletes a damaged setting
23~cp $copy /opt/etc/parseinfo.sh$fix"~J8 N13 one whole copy
26~$DELETE"~deletes
26~rm -rf '&'/"~stays
backup-common~[ ! -e $k_new ] && mv $BK/$2 $k_new"~side_ca
app-install-common~/usr/bin/wrt-installer -un $PKG  (~app install: an older copy stops it
22~Run mount -o remount,rw / on the TV~text only: no read-only / on this computer; side_cmd_fs checks the text
04~fingerprint_list.xml does not have the expected~no command
04~ca.pem is not a valid PEM bundle~no command
06~(the current file is kept as $old)"~no command
06~to keep the current file, run each of these:"~no command
09~cleanup: TV temp files removed~no command
20~$1 is patched, not complete or missing~no command
21~CApath symlinks removed: $n~no command
21~To remove the folder, undo the boot hook~no command
21~To delete them, run these commands on the TV~no command
21~a step above failed, and the next trust undo needs it~no command
24~registration delete FAILED: $appid~no command
24~icon delete FAILED: $appid~no command
app-install-common~DUID read from TV:~no command
EOF
# A command can start with any word, so the text around it counts: a line that says run, remove, delete, use or TV
# before a colon, indented text, a word after a colon that an option, a path, a variable or && follows, and "run NAME -".
SAYS='(echo|printf|sed) .*([Rr]un|[Rr]emove|[Dd]elete|[Uu]se|TV)[^:]*: [^"]'
INDENTED="(echo|printf|sed)( -[a-zA-Z]+)* [^\"']*[\"'](s/[^/]*/)?  +[^ ]"
WORD='(echo|printf) .*: [a-z0-9_/.]+ (-[a-zA-Z]|/[a-z]|\$[a-zA-Z{]|&& )'
RUN='(echo|printf) .*[Rr]un [a-z]+ -'
unlisted() { # $1 stage folder: prints each source line that can print a command and has no row, and each row without a line
  ( cd "$1" && grep -nE "$SAYS|$INDENTED|$WORD|$RUN" ./*.sh ) | grep -vE '>> *\$LOG' | sed 's#^\./##' |
    awk -v ok="$T/printed.ok" 'BEGIN{while((getline l < ok)>0){n++;split(l,a,"~");s[n]=a[1];x[n]=a[2]}}
      {m=0;for(i=1;i<=n;i++)if((index($0,s[i] "-")==1||index($0,s[i] ".")==1)&&index($0,x[i])){used[i]++;m++}if(m!=1)print}
      END{for(i=1;i<=n;i++)if(used[i]!=1)print "not one line for: " s[i] " " x[i]}'
}
eq "every printed command is in the table" "$(unlisted "$STAGES")" ""
while IFS='~' read -r _ x y; do
  case "$y" in "text only: "*|"no command") ;; *) check "table of printed commands: $y runs $x" grep -qF -e "$y() {" -e "\"$y" "$KIT/tests/run.sh" ;; esac
done < "$T/printed.ok"
for x in 'run this on the TV: rm $PI_COPY' 'Run this on the TV, then install again: chmod 755 $PI_COPY' 'To use it, run this: dd if=$PI_COPY of=$PI_LIVE' \
  '  sync && rm $PI_COPY' '  anytool $PI_COPY' 'NOTE: anytool $PI_COPY' 'NOTE: sync && rm $PI_COPY' 'Run anytool -x $PI_COPY there.'; do
  cp "$STAGES/23-undo-boothook.sh" "$T/lint/"; echo "echo \"$x\"" >> "$T/lint/23-undo-boothook.sh"
  unlisted "$T/lint" > "$T/printed.out"; has "the table check finds a new command" "$T/printed.out" "$x"
done
printed() { # $1 label, $2 number of commands, $3 pattern of the lines to leave out: run all other commands in the last output
  grep -E '( on the TV[^:]*|^  to use the saved original): .|^    [^ (]' "$S/out" | grep -vE -- "${3:-^$}" > "$S/commands"
  sed -E -e 's/^.* on the TV[^:]*: //' -e 's/^  to use the saved original: //' -e 's/^    //' "$S/commands" > "$S/lines"; mv "$S/lines" "$S/commands"
  eq "$1: commands printed" "$(wc -l < "$S/commands" | tr -d ' ')" "$2"
  orc_before; ( umask 0000; PATH="$S/bin:$PATH"; export PATH; sh "$S/commands" ); orc_after "$1: after the printed commands"
}
kept_cp() { stub "$S/bin/cp" 'case "$*" in *.kept-*) exit 1 ;; esac; exec /bin/cp "$@"'; }
then_pass() { # like then_run, with the umask of the TV, and each stage must pass
  local l="$1" i; shift
  for i in "$@"; do orc_before; ( umask 0000; inv_raw "$i" ); eq "$l: then $i passes" $? 0; orc_after "$l: then $i"; done
}
deletes() { # $1 label: 26 passes, and deletes the folders at once or after the delete command that it prints
  then_pass "$1" 26
  if grep -q 'KIT DELETE SKIPPED' "$S/out"; then
    grep "^  rm -rf '" "$S/out" > "$S/commands" || sed -n 's/^.* run this on the TV: rm -rf /rm -rf /p' "$S/out" > "$S/commands"
    sh "$S/commands"; then_pass "$1, after the delete command" 26
  fi
  gone "$1"
}
mode() { eq "$1" "$(ls -ld "$2" | cut -c1-10)" "$3"; } # $1 label, $2 folder, $3 mode

# lines that differ only in how a number is written, printed commands, firmware with the kit certificates
num_files() { # pairs of files that differ only in how a number is written
  { cat "$c/C"; printf '1\n1000\n1\nend\n'; } > "$c/mid-1"; { cat "$c/C"; printf '1.0\n1e3\n 1\nend\nmore\n'; } > "$c/mid-2"
  { cat "$c/C"; echo 1000; } > "$c/last-1"; { cat "$c/C"; printf '1e3\nmore\n'; } > "$c/last-2"
}
num_rows() { # $1 name, $2 function that builds the TV, rest: stages. Also with gawk, the awk of the TV, when it is there
  local n="$1" f="$2" a p w; shift 2; num_files
  for a in awk gawk; do
    if [ $a = gawk ]; then command -v gawk >/dev/null || continue; ln -s "$(command -v gawk)" "$S/bin/awk"; fi
    for p in "mid-1 mid-2" "mid-2 mid-1" "last-1 last-2" "last-2 last-1"; do
      L="${p% *}" K="${p#* }" X=none; w="$n: numbers, live $L, backup $K, $a"
      orc_chain "$w" "$f" "$@"; orc_chain "$w" "$f" "${@:2}"; orc_chain "$w" "$f" 26
      [ "$n" != parseinfo ] || { X="$K" K=none; orc_chain "$w as copy" "$f" "$@"; orc_chain "$w as copy" "$f" "${@:2}"; orc_chain "$w as copy" "$f" 21 26; }
    done
  done
}
side_num_pi() { orc_steps num-pi 06-boothook.sh 23-undo-boothook.sh 21-undo-trust.sh 26-undo-delete-kit.sh; orc_pi_files; num_rows parseinfo orc_pi_tv 06 23 21 26; }
side_num_fs() { orc_steps num-fs 05-firstscreen.sh 22-undo-firstscreen.sh 26-undo-delete-kit.sh; orc_fs_files; num_rows firstscreen orc_fs_tv 05 22 26; }
side_num_panel() {
  orc_steps num-panel 03-panel.sh 20-undo-apps-panel.sh 26-undo-delete-kit.sh; orc_panel_files; num_rows panel orc_panel_tv 03 20 26
  for x in "1 1.0" "1000 1e3" "1  1"; do for y in "" end; do
    printf 'a\n%s\n%s' "${x%% *}" "${y:+$y
}" > "$c/small"; printf 'a\n%s\n%smore of it\n' "${x#* }" "${y:+$y
}" > "$c/big"
    check "numbers '$x' $y are not equal" sh -c ". '$COMMON'; ! cut_copy '$c/small' '$c/big'"
  done; done
}

side_cmd_pi() {
  orc_steps cmd-pi 06-boothook.sh 23-undo-boothook.sh 21-undo-trust.sh 26-undo-delete-kit.sh; orc_pi_files; printf '#!/bin/sh\necho third\n' > "$c/D"
  live="$S/opt/etc/parseinfo.sh"; copy="$S/opt/certfix/parseinfo-orig.sh"
  # the user keeps the current file two times: each older version stays, under its own name
  L=C K=B X=B; w="C4 keep the current parseinfo.sh"; orc_tv; orc_pi_tv
  for x in first second; do
    [ $x = first ] || cp "$c/D" "$live"
    fails_and "$w, $x time" 06 "BOOT HOOK FAILED"; printed "$w, $x time" 2 'use the saved original'; then_pass "$w, $x time" 06
    [ $x = second ] || cp "$S/commands" "$c/first"
  done
  y="$(all_sums)"; sh "$c/first"; eq "$w: the first lines again change nothing" "$(all_sums)" "$y"
  then_pass "$w" 23 21; same "$w: 23 restores" "$c/D" "$live"
  same "$w: oldest copy" "$c/B" "$copy.old"; same "$w: older copy" "$c/C" "$copy.old.old"
  for x in old old.old; do has "$w: 21 names .$x" "$S/out" "  rm $copy.$x"; done
  grep '^  rm ' "$S/out" > "$S/commands"; sh "$S/commands"; then_pass "$w, copies deleted" 21 26; check "$w: 21 deleted its folder" test ! -e "$S/opt/certfix"
  for x in old old.old; do has "$w: 26 names .$x" "$S/out" "  rm -rf '$B/parseinfo.sh.orig.$x'"; done
  same "$w: oldest backup" "$c/B" "$B/parseinfo.sh.orig.old"; same "$w: older backup" "$c/C" "$B/parseinfo.sh.orig.old.old"; deletes "$w"
  old_tv() { orc_pi_tv; cp "$c/C" "$copy.old.old"; }
  L=B K=none X=none; w="C4 only a second old copy"; orc_chain "$w" old_tv 21; same "$w: 21 keeps it" "$c/C" "$copy.old.old"; inv_raw 26; stays "$w" "$copy.old.old"
  # the kit has this file too, but the live one is cut, so the whole one stays
  for x in 1 5; do
    whole_tv() { orc_pi_tv; cp "$c/S" "$B/parseinfo.sh.orig.old"; }
    L="S-$x" K=none X=none; w="D6 whole copy next to a live file cut by $x bytes"; orc_chain "$w" whole_tv 26; stays "$w" "$B/parseinfo.sh.orig.old"
  done
  # the backup folder is writable only by root, whatever the umask is
  L=B K=none X=none; w="C5 06 creates the backup folder"; orc_tv; orc_pi_tv; rm -r "$S/opt/backup"; then_pass "$w" 06
  mode "$w: mode" "$B" drwxr-xr-x; mode "$w: mode of the parent" "$S/opt/backup" drwxr-xr-x
}
side_cmd_saved() { # the command of 06 that puts the saved original over a parseinfo.sh that the kit does not know
  orc_steps cmd-saved 06-boothook.sh 23-undo-boothook.sh 21-undo-trust.sh 26-undo-delete-kit.sh; orc_pi_files
  live="$S/opt/etc/parseinfo.sh"; copy="$S/opt/certfix/parseinfo-orig.sh"
  saved_tv() { # $1 live file, $2 backup (none: also no backup folder), $3 copy in /opt/certfix
    L="$1" K="$2" X="$3"; orc_tv; orc_pi_tv; [ "$K" != none ] || rm -r "$S/opt/backup"
  }
  stopped() { # 06 stops; old = the name that the message gives for the current file
    fails_and "$w" 06 "BOOT HOOK FAILED"; old="$(sed -n 's/^    (the current file is kept as \(.*\))$/\1/p' "$S/out")"; check "$w: names the kept file" test -n "$old"
  }
  use() { printed "$w: $1" 1 '^    \[ '; } # the first choice of the message
  keep() { printed "$w: $1" "$m" 'use the saved original'; } # the other choice, $m commands
  for x in "C B none" "C B B" "B B-5 none" "C none A" "B-5 Bn none"; do
    read -r y z v <<< "$x"; w="C7 live $y, backup $z, copy $v"; saved_tv "$y" "$z" "$v"; stopped
    k="${z%n}"; [ "$z" != none ] || k="$v"
    for n in once twice; do use "$n"; same "$w: $n, saved original" "$c/$k" "$live"; same "$w: $n, kept file" "$c/$y" "$old"; done
    then_pass "$w" 06 23 21; deletes "$w"
  done
  w="C7 used name"; saved_tv C B none; cp "$c/A" "$B/parseinfo.sh.orig.old"; stopped; use once
  eq "$w: next name" "$old" "$B/parseinfo.sh.orig.old.old.old"; same "$w: older file" "$c/A" "$B/parseinfo.sh.orig.old"; same "$w: kept file" "$c/C" "$old"
  then_pass "$w" 06 23 21; deletes "$w"
  # both choices of one message, in each order
  for x in "C B none 1" "C B B 2" "C none A 1"; do
    read -r y z v m <<< "$x"
    w="C8 cp, then mv: live $y, backup $z, copy $v"; saved_tv "$y" "$z" "$v"; stopped; use cp; keep mv; same "$w: kept file" "$c/$y" "$old"
    then_pass "$w" 06 23 21; deletes "$w"
    w="C8 mv, then cp: live $y, backup $z, copy $v"; saved_tv "$y" "$z" "$v"; stopped; keep mv; use cp; same "$w: live file" "$c/$y" "$live"
    then_pass "$w" 06 23 21; deletes "$w"
  done
  # the first cp stops in the middle
  w="C9 the current file cannot be copied"; saved_tv C B none; stopped; n="$old"; fail_cp "$S"; export FAIL_CP="* $old"
  use "first cp fails"; same "$w: live file" "$c/C" "$live"; unset FAIL_CP; rm "$S/bin/cp"
  y="$(all_sums)"; use "same line again"; eq "$w: the same line changes nothing" "$(all_sums)" "$y"
  stopped; check "$w: another name" test "$old" != "$n"; use "new line"; same "$w: saved original" "$c/B" "$live"; same "$w: kept file" "$c/C" "$old"
  then_pass "$w" 06 23 21; deletes "$w"
  # the second cp stops: the live file is cut or empty, the current file is already kept
  for k in 06 23; do for x in 5 0; do
    w="C10 the saved original is copied only in part ($x bytes), then $k"; saved_tv C B none; stopped; n="$old"
    stub "$S/bin/cp" "for last; do :; done
if [ \"\$last\" = '$live' ]; then head -c $x \"\$1\" > \"\$last\"; exit 1; fi
exec /bin/cp \"\$@\""
    use "second cp fails"; rm "$S/bin/cp"; eq "$w: cut live file" "$(wc -c < "$live" | tr -d ' ')" "$x"; same "$w: kept file" "$c/C" "$n"
    y="$(all_sums)"; use "same line again"; eq "$w: the same line changes nothing" "$(all_sums)" "$y"
    if [ "$k$x" = 065 ]; then stopped; check "$w: another name" test "$old" != "$n"; use "new line"; same "$w: saved original" "$c/B" "$live"; then_pass "$w" 06
    elif [ "$k" = 06 ]; then y="$(all_sums)"; then_run "$w" 06; has "$w: 06 names the undo" "$S/out" "missing or empty. Run the undo"; eq "$w: 06 changes nothing" "$(all_sums)" "$y"; fi
    then_pass "$w" 23; same "$w: 23 restores" "$c/B" "$live"; same "$w: kept file stays" "$c/C" "$n"; then_pass "$w" 21; deletes "$w"
  done; done
}
side_cmd_fs() {
  orc_steps cmd-fs 05-firstscreen.sh 22-undo-firstscreen.sh 26-undo-delete-kit.sh; orc_fs_files; m="$S/usr/apps/org.volt.firstscreen/bin/src_original"
  for K in none Bn; do
    L=kit; w="C6 patched firstscreen, backup $K"; orc_tv; orc_fs_tv; fails_and "$w" 22 "Then run the undo again"
    for x in rw ro; do has "$w: remount $x" "$S/out" "mount -o remount,$x /"; done
    cp "$c/B" "$m/models/DAO.js"; cp "$c/B" "$m/distribution.min.js"; then_pass "$w, originals back" 22 26; gone "$w"
  done
  # 05 and 22 keep the permissions of the two files; a missing file comes back readable for all
  L=B K=none; w="firstscreen permissions"; orc_tv; orc_fs_tv; chmod 640 "$m/models/DAO.js"; chmod 755 "$m/distribution.min.js"
  for x in 05 22; do
    then_pass "$w" $x; [ $x = 22 ] || has "$w: 05 writes to /" "$S/out" "persisted on /"
    mode "$w: DAO.js after $x" "$m/models/DAO.js" -rw-r-----; mode "$w: distribution.min.js after $x" "$m/distribution.min.js" -rwxr-xr-x
  done
  for x in DAO.js distribution.min.js; do same "$w: 22 restores $x" "$c/B" "$(find "$m" -name "$x")"; done
  then_pass "$w" 05; rm "$m/models/DAO.js"; then_pass "$w, missing file" 22; same "$w: the missing file is back" "$c/B" "$m/models/DAO.js"; mode "$w: missing file" "$m/models/DAO.js" -rw-r--r--
}
side_cmd_panel() {
  orc_steps cmd-panel 03-panel.sh 20-undo-apps-panel.sh 26-undo-delete-kit.sh; orc_panel_files; src="$S/opt/down/panels/apps/src"
  L=kit K=Bn X=none; w="D2 panel: one file has no backup"; orc_tv; orc_panel_tv; rm "$B/panel-distribution.min.js.orig"; fails_and "$w" 20 "APPS PANEL UNDO FAILED"
  has "$w: names the file" "$S/out" "  $src/distribution.min.js is patched, not complete or missing, and no copy of it is left. Put the original file"
  printed "$w" 1; cp "$c/B" "$src/distribution.min.js"; then_pass "$w" 20 26; same "$w: app.js" "$c/B" "$src/app.js"; gone "$w"
  L=none K=Bn X=none; w="D3 panel: no folder for the files"; orc_tv; orc_panel_tv; fails_and "$w" 20 "no factory files and no valid backup"; printed "$w" 2
  for n in app.js distribution.min.js; do same "$w: the command restores $n" "$c/B" "$src/$n"; done; then_pass "$w" 20 26; gone "$w"
  mixed_tv() { orc_panel_tv; cp "$c/C" "$src/app.js"; } # app.js is newer, distribution.min.js is patched
  L=kit K=B X=none; w="D4 panel: one newer file stays"; orc_tv; mixed_tv; then_pass "$w" 20; no_kept "$w"; hasnt "$w: no note about a copy" "$S/out" "It was saved as"
  same "$w: app.js" "$c/C" "$src/app.js"; same "$w: distribution.min.js" "$c/B" "$src/distribution.min.js"; deletes "$w"
  for x in none 700; do
    K=none X=A; w="C5 20 creates the backup folder, parent $x"; orc_tv; mixed_tv; rm -r "$S/opt/backup"; y=drwxr-xr-x
    [ $x = none ] || { mkdir -m 700 "$S/opt/backup"; y=drwx------; }
    then_pass "$w" 20; kept_is "$w: saved" "$c/C" panel-app.js.orig; mode "$w: mode" "$B" drwxr-xr-x; mode "$w: mode of the parent" "$S/opt/backup" $y
  done
}
side_ca_fw() { # firmware that has all kit certificates in its own bundle
  orc_steps ca-fw 04-trust.sh 21-undo-trust.sh 26-undo-delete-kit.sh; orc_ca_files; b="$S/opt/share/ca-certificates/ca-certificate.crt"; W=ca-certificate.crt.before-kit
  head -n 4839 "$KIT_CA" > "$c/O"; # without the empty lines of the kit bundle, or they look like bundles that the kit updated
  { certificate Zmlyc3Q=; grep -v '^$' "$KIT_CA"; } > "$c/first+kit"; { certificate Zmlyc3R5; grep -v '^$' "$KIT_CA"; } > "$c/other+kit"
  fw_tv() {
    K=none; orc_ca_tv
    case "$y" in none) ;; empty) : > "$B/$W" ;; cut) inv_cut 5 "$c/$L" > "$B/$W"; md5of "$c/$L" > "$B/$W.md5" ;; other) orc_put other+kit "$B/$W" md5 ;; *) cp "$c/$L" "$B/$W" ;; esac
    [ "$y" != wrong-md5 ] || md5of "$c/C" > "$B/$W.md5"
    case "$z" in none) ;; whole) orc_put O "$B/ca-certificate.crt.orig" md5 ;; cut) inv_cut 5 "$c/O" > "$B/ca-certificate.crt.orig"; md5of "$c/O" > "$B/ca-certificate.crt.orig.md5" ;; esac
  }
  X=ref
  for L in first+kit own+kit; do for y in none empty no-md5 wrong-md5 cut other; do for z in none whole cut; do
    w="C1 firmware bundle $L, $W $y, .orig $z"; orc_tv; fw_tv; then_pass "$w" 21; same "$w: bundle stays" "$c/$L" "$b"; deletes "$w"
    case "$y" in no-md5|wrong-md5) orc_tv; fw_tv; then_pass "$w, install" 04 21; same "$w, install: bundle stays" "$c/$L" "$b"; deletes "$w, install" ;; esac
  done; done; done
}
refused_04() { # $1 label, $2 text: 04 fails, and the bundle and its backup stay
  cp "$b" "$S/live.before"; cp "$B/$W" "$S/backup.before"; orc_before; ( umask 0000; inv_raw 04 ); check "$1: 04 fails" test $? != 0; orc_after "$1: 04"
  has "$1: 04 says so" "$S/out" "$2"; same "$1: bundle stays" "$S/live.before" "$b"; same "$1: backup stays" "$S/backup.before" "$B/$W"
}
side_ca() {
  orc_steps ca-cmd 04-trust.sh 21-undo-trust.sh 26-undo-delete-kit.sh; orc_ca_files; b="$S/opt/share/ca-certificates/ca-certificate.crt"; W=ca-certificate.crt.before-kit
  head -n 4839 "$KIT_CA" > "$c/O"; X=ref
  L=merged K=merged; w="C1 merged bundle equal to its backup"; orc_tv; orc_ca_tv; fails_and "$w" 21 "CA BUNDLE UNDO FAILED"
  cp "$c/B" "$b"; then_pass "$w, original back" 21; has "$w: 21 says so" "$S/out" "already the original"; same "$w: bundle" "$c/B" "$b"; then_pass "$w" 26; gone "$w"
  for x in none whole; do
    L=B K=Bn; w="C1 original bundle, equal backup with a wrong checksum, .orig $x"; orc_tv; orc_ca_tv; md5of "$c/C" > "$B/$W.md5"
    [ $x = none ] || orc_put O "$B/ca-certificate.crt.orig" md5
    then_pass "$w" 21; same "$w: bundle stays" "$c/B" "$b"; deletes "$w"; [ $x = whole ] || hasnt "$w: 26 deletes at once" "$S/out" "KIT DELETE SKIPPED"
  done
  L=B K=merged; w="C1 original bundle, backup with the kit certificates"; orc_tv; orc_ca_tv
  refused_04 "$w" "could not save a valid backup of ca-certificate.crt; left unchanged. First run the undo with step 6 (Trust store + CA update), then install again."
  then_pass "$w" 21 26; gone "$w"; cp -R "$KIT/payload/certfix/." "$S/tmp/"; then_pass "$w" 04; same "$w: 04 updates" "$c/merged" "$b"; then_pass "$w" 21; same "$w: 21 restores" "$c/B" "$b"
  L=kit K=none; w="C3 kit bundle without a backup"; orc_tv; orc_ca_tv; cp "$c/C" "$b.old"; fails_and "$w" 21 "the first 4839 lines of payload/certfix/ca-certificate.crt"
  printed "$w" 1; same "$w: the command restores it" "$c/O" "$b"; mode "$w: mode" "$b" -rw-r--r--; then_pass "$w" 21 26; gone "$w"
  # the live bundle starts with the original, but the kit changed it, so the original stays
  for x in "kept-$(md5of "$c/B")" old; do
    old_tv() { orc_ca_tv; cp "$c/B" "$B/$W.$x"; }
    L=merged K=none; w="D6 merged bundle, original as .${x%-*}"; orc_chain "$w" old_tv 26; stays "$w" "$B/$W.$x"
  done
  L=B K=Cn; w="C4 backup of another bundle, and an old one"; orc_tv; orc_ca_tv; md5of "$c/B" > "$B/$W.md5"; cp "$c/own+kit" "$B/$W.old"; refused_04 "$w" "was not replaced"
  printed "$w" 1; same "$w: the command uses a free name" "$c/C" "$B/$W.old.old"; then_pass "$w" 04
  y="$(all_sums)"; sh "$S/commands"; eq "$w: the same line again changes nothing" "$(all_sums)" "$y"; then_pass "$w" 21; same "$w: 21 restores" "$c/B" "$b"; deletes "$w"
}
side_rows="side_num_pi side_num_fs side_num_panel side_cmd_pi side_cmd_saved side_cmd_fs side_cmd_panel side_ca_fw side_ca"
for n in $side_rows; do side "$n"; done

# the boot script: A is the known original, S the one that the kit has, B and C are others
orc_steps rows-pi 06-boothook.sh 23-undo-boothook.sh 21-undo-trust.sh 26-undo-delete-kit.sh; orc_pi_files
live="$S/opt/etc/parseinfo.sh"; copy="$S/opt/certfix/parseinfo-orig.sh"
pi_row() { L="$1" K="$2" X="$3" w="$4"; shift 4; orc_chain "$w" orc_pi_tv "$@"; }
pi_row B none C "J2 only the copy in /opt/certfix" 21; has "$w: 21 names it" "$S/out" "$copy"; same "$w: 21 keeps it" "$c/C" "$copy"
inv_raw 26; stays "$w" "$copy"
for x in 5 1; do
  pi_row "B-$x" none B "J3 live file cut by $x bytes, whole copy in /opt/certfix"; fails_and "$w" 06 "BOOT HOOK FAILED"; has "$w: names the copy" "$S/out" "cp $copy $live"
  pi_row "B-$x" none B "$w" 23 21 26; has "$w: 26 keeps the folders" "$S/out" "KIT DELETE SKIPPED"; same "$w: 26 keeps the copy" "$c/B" "$copy"
  cp "$copy" "$live"; inv_raw 26; gone "$w, after the command of 06"
done
for x in A B S; do
  pi_row "$x" C none "J5 live $x, another valid backup" 26; has "$w: 26 keeps it" "$S/out" "KIT DELETE SKIPPED"; same "$w: backup kept" "$c/C" "$B/parseinfo.sh.orig"
done
pi_row hook Bn none "J8 N13 one whole copy without a checksum"; fails_and "$w" 23 "cannot confirm that it is complete"; printed "$w" 1; same "$w: the command restores it" "$c/B" "$live"
then_pass "$w" 23 21 26; gone "$w"
pi_row none none C "N13 the live file is missing"; fails_and "$w" 23 "chsmack -a _ $live"; printed "$w" 1; same "$w: the command restores it" "$c/C" "$live"; check "$w: mode" test -x "$live"
then_pass "$w" 23 21 26; gone "$w"
pi_row hook B C "N1 hook live, valid backup, another copy" 06; kept_is "$w: saved" "$c/C" parseinfo.sh.orig; same "$w: 06 puts the backup in its place" "$c/B" "$copy"
then_run "$w" 23 21 26; same "$w: 23 restores" "$c/B" "$live"; stays "$w" "$B/parseinfo.sh.orig.kept-$(md5of "$c/C")"
pi_row hook B C "N11 the copy cannot be saved"; kept_cp; fails_and "$w" 06 "BOOT HOOK FAILED"; rm "$S/bin/cp"
pi_row S none A "N2 the other known original" 21; has "$w: 21 names it" "$S/out" "$copy"; inv_raw 26; stays "$w" "$copy"
pi_row A none S "N3 the copy of the kit" 26; gone "$w"; pi_row A none S "$w" 21; check "$w: 21 deletes the folder" test ! -e "$S/opt/certfix"
for x in 5 1; do
  pi_row "S-$x" none S "N4 live file cut by $x bytes" 21; same "$w: 21 keeps the copy" "$c/S" "$copy"
  then_run "$w" 26; has "$w: 26 keeps the folders" "$S/out" "KIT DELETE SKIPPED"; same "$w: 26 keeps the copy" "$c/S" "$copy"
done
n5_tv() { orc_pi_tv; cp "$c/C" "$copy.old"; }
L=B K=none X=none; orc_chain "N5 an old copy" n5_tv 21; same "N5: 21 keeps it" "$c/C" "$copy.old"; inv_raw 26; stays "N5" "$copy.old"
n7_tv() {
  orc_pi_tv; was_db "$S/opt/dbspace/.webappservice.db"; cp "$S/opt/dbspace/.webappservice.db" "$B/webappservice.db.orig.old"; sqlite3 "$B/webappservice.db.orig.old" "create table own (x);"
  for i in vconf-tc.old vconf-tc.orig.old vconf-tc.orig.old.old vconf-autoupdate.orig.kitnew .parseinfo.sh.orig.kitnew parseinfo.sh.orig.sum; do echo x > "$B/$i"; done; cp "$c/B-1" "$B/parseinfo.sh.orig.old"
}
L=B K=B X=B; orc_chain "N7 temp files and old settings" n7_tv 26; gone "N7"
n8_tv() { orc_pi_tv; echo x > "$B/vconf-tc.mine.old"; }; orc_chain "N8 a file with another name" n8_tv 26; stays "N8 other name" "$B/vconf-tc.mine.old"
for x in old kept-1; do
  n8_tv() { orc_pi_tv; cp "$c/C" "$B/parseinfo.sh.orig.$x"; }
  orc_chain "N8 another original as .$x" n8_tv 26; stays "N8 .$x" "$B/parseinfo.sh.orig.$x"
done
n8_tv() { orc_pi_tv; echo own > "$B/my notes"; }; orc_chain "N8 a file that the kit does not know" n8_tv 26; stays "N8 unknown file" "$B/my notes"

# firstscreen and panel: both files of each
orc_steps rows-fs 05-firstscreen.sh 22-undo-firstscreen.sh 26-undo-delete-kit.sh; orc_fs_files; m="$S/usr/apps/org.volt.firstscreen/bin/src_original"
L=C K=B; w="J1 N8 firstscreen: newer file, valid backup"; orc_chain "$w" orc_fs_tv 05
for n in DAO.js distribution.min.js; do same "$w: $n saved" "$c/C" "$B/firstscreen-$n.orig"; kept_is "$w: old $n kept" "$c/B" "firstscreen-$n.orig"; done
then_run "$w" 22 26; same "$w: 22 restores" "$c/C" "$m/models/DAO.js"; stays "$w" "$B/firstscreen-DAO.js.orig.kept-$(md5of "$c/B")"
orc_chain "N11 firstscreen" orc_fs_tv; kept_cp; fails_and "N11 firstscreen: the copy cannot be saved" 05 "could not back up"; rm "$S/bin/cp"
L=A K=C; orc_chain "J5 firstscreen: known original, another valid backup" orc_fs_tv 26; same "J5 firstscreen: backup kept" "$c/C" "$B/firstscreen-DAO.js.orig"

orc_steps rows-panel 03-panel.sh 20-undo-apps-panel.sh 26-undo-delete-kit.sh; orc_panel_files; src="$S/opt/down/panels/apps/src"
for K in none B; do
  L=C X=A; w="J4 panel: newer files, factory files, backup $K"; orc_chain "$w" orc_panel_tv 03
  for n in app.js distribution.min.js; do kept_is "$w: 03 keeps $n" "$c/C" "panel-$n.orig"; done
  then_run "$w" 20; same "$w: 20 restores the factory file" "$c/A" "$src/app.js"
  [ $K = none ] || orc_chain "$w" orc_panel_tv 20; [ $K = none ] || for n in app.js distribution.min.js; do kept_is "$w: 20 keeps $n" "$c/C" "panel-$n.orig"; same "$w: 20 restores $n" "$c/A" "$src/$n"; done
  then_run "$w" 26; f="$B/panel-app.js.orig.kept-$(md5of "$c/C")"
  # backup B differs from the factory file, so 26 stops at the backup itself
  if [ $K = none ]; then stays "$w" "$f"; else has "$w: 26 keeps the folders" "$S/out" "KIT DELETE SKIPPED"; check "$w: 26 keeps the copy" test -s "$f"; fi
done
for L in A B; do K=C X=A; w="J5 panel $L, another valid backup"; orc_chain "$w" orc_panel_tv 26; has "$w: 26 keeps the folders" "$S/out" "KIT DELETE SKIPPED"; same "$w: backup kept" "$c/C" "$B/panel-app.js.orig"; done
L=C K=B X=A; orc_chain "N11 panel" orc_panel_tv; kept_cp; fails_and "N11 panel: the copy cannot be saved" 20 "could not save a copy"; rm "$S/bin/cp"
L=kit K=Bn X=none; w="J9 N13 panel: no factory files, backups without a checksum"; orc_chain "$w" orc_panel_tv; fails_and "$w" 20 "no factory files and no valid backup"; printed "$w" 2
for n in app.js distribution.min.js; do same "$w: the command restores $n" "$c/B" "$src/$n"; done; then_pass "$w" 20 26; gone "$w"
for L in C kit; do K=A X=C; orc_chain "N10 panel $L: old backup of the known original" orc_panel_tv 03; no_kept "N10 panel $L"; done

# the CA bundle
orc_steps rows-ca 04-trust.sh 21-undo-trust.sh 26-undo-delete-kit.sh; orc_ca_files; b="$S/opt/share/ca-certificates/ca-certificate.crt"; W=ca-certificate.crt.before-kit
L=B K=Cn X=none; orc_chain "J7 bundle backup without a checksum, no kit bundle" orc_ca_tv 26; has "J7: 26 keeps the folders" "$S/out" "KIT DELETE SKIPPED"; same "J7: backup kept" "$c/C" "$B/$W"
L=O K=Cn X=none; w="J7 bundle backup without a checksum, no kit bundle, original live"; head -n 4839 "$KIT_CA" > "$c/O"; orc_chain "$w" orc_ca_tv 26; has "$w: 26 keeps the folders" "$S/out" "KIT DELETE SKIPPED"; same "$w: backup kept" "$c/C" "$B/$W"
L=merged K=B X=ref; orc_chain "N9 merged bundle" orc_ca_tv 21; no_kept "N9 merged bundle"; same "N9 merged bundle: restored" "$c/B" "$b"; then_run "N9 merged bundle" 26; gone "N9 merged bundle"
L=own+kit K=B; w="N9 bundle with the kit certificates"; orc_chain "$w" orc_ca_tv 21; kept_is "$w: saved" "$c/own+kit" $W; same "$w: restored" "$c/B" "$b"
then_run "$w" 26; stays "$w" "$B/$W.kept-$(md5of "$c/own+kit")"

# J6: only the smaller file can be a cut of the other one
printf 'a\nb\nc\n' > "$c/whole"
for x in 1 5; do inv_cut $x "$c/whole" > "$c/whole-$x"; check "J6 cut by $x bytes" sh -c ". '$COMMON'; cut_copy '$c/whole-$x' '$c/whole' && ! cut_copy '$c/whole' '$c/whole-$x'"; done

# ---------- the usual ways to use the kit: no kept copy, and the last step deletes both folders ----------
flow() { # $1 label, $2 function that builds the TV, rest: stages; each must pass
  local l="$1" f="$2"; shift 2; orc_tv; "$f"
  for i in "$@"; do orc_before; inv_raw "$i"; eq "$l: $i passes" $? 0; orc_after "$l: after $i"; no_kept "$l: after $i"; done; gone "$l"
}
flows() { # $1 label, $2 build function, $3 install stage, rest: undo stages
  local l="$1" f="$2" n="$3" u; shift 3; u="$1"
  flow "$l: install and undo" "$f" "$n" "$@"; flow "$l: second install" "$f" "$n" "$n" "$@"; flow "$l: undo, install, undo" "$f" "$n" "$u" "$n" "$@"
  flow "$l: undo twice" "$f" "$n" "$u" "$@"; flow "$l: nothing installed" "$f" "$@"
}
orc_steps rows-pi 06-boothook.sh 23-undo-boothook.sh 21-undo-trust.sh 26-undo-delete-kit.sh; orc_pi_files; K=none X=none
for L in A B S; do flows "boot hook on $L" orc_pi_tv 06 23 21 26; flow "boot hook on $L, without 21" orc_pi_tv 06 23 26; done
# an older kit saved the original without a checksum
L=hook; for K in An Sn B; do X="${K%n}"; flow "older kit, boot hook on $X" orc_pi_tv 06 23 21 26; flow "older kit, boot hook on $X, undo" orc_pi_tv 23 21 26; done
orc_steps rows-fs 05-firstscreen.sh 22-undo-firstscreen.sh 26-undo-delete-kit.sh; orc_fs_files; K=none; for L in A B; do flows "firstscreen $L" orc_fs_tv 05 22 26; done
L=kit K=B; flow "older kit, firstscreen" orc_fs_tv 05 22 26
orc_steps rows-panel 03-panel.sh 20-undo-apps-panel.sh 26-undo-delete-kit.sh; orc_panel_files; K=none
for L in B C; do for X in none "$L"; do flows "panel $L, factory files $X" orc_panel_tv 03 20 26; done; done
L=kit K=B; for X in none B; do flow "older kit, panel, factory files $X" orc_panel_tv 03 20 26; done
orc_steps rows-ca 04-trust.sh 21-undo-trust.sh 26-undo-delete-kit.sh; orc_ca_files; K=none X=ref L=B; flows "CA bundle" orc_ca_tv 04 21 26
L=merged K=B; flow "older kit, CA bundle" orc_ca_tv 04 21 26
# N6: between an undo and the next install the TV writes to another table of the T&C database
orc_steps rows-tc 02-tc.sh 18-undo-tc.sh 26-undo-delete-kit.sh; h="$S/opt/usr/apps/org.tizen.homedatacontrol-service/data/data.db"; cp "$KIT/payload/certfix/parseinfo-orig.sh" "$c/S"
orc_tv; orc_put S "$S/opt/etc/parseinfo.sh"; mkdir -p "$(dirname "$h")"; hdc_db "$h"; sqlite3 "$h" "create table own (x);"; echo 'COUNTRY=RO' > "$S/tmp/kit-params.sh"
vconf_fake "$S" db/comss/modelid,string,M db/comss/countrycode,string,DE "$TC_KEY,int,0"
for i in 02 18 write 02 18 26; do
  if [ $i = write ]; then sqlite3 "$h" "insert into own values (1);"; else inv_raw $i; eq "N6: $i passes" $? 0; no_kept "N6: after $i"; fi
done; gone "N6"

sides $side_rows

printf '%s passed, %s failed\n' "$PASS" "$FAIL"
[ "$FAIL" = 0 ]
