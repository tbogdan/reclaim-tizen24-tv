# Shared backup functions. The PC joins this file in front of each stage before the push.
# Functions and constants only. A file counts as a backup only after valid_backup has checked its
# content, never because it exists. Stages name a backup by its file name; only this file knows the folder.
BK=/opt/backup/tv-root-kit
CA_BUNDLE=/opt/share/ca-certificates/ca-certificate.crt
TIZEN_REAL=/usr/share/cert-svc/certs/code-signing/tizen
FPL_REAL=/usr/share/wrt-engine/fingerprint_list.xml
PEM_REAL=/usr/share/cert/ca.pem
DAO=/usr/apps/org.volt.firstscreen/bin/src_original/models/DAO.js
DIST=/usr/apps/org.volt.firstscreen/bin/src_original/distribution.min.js
CA_TMP=/tmp/rkit-ca-check
PI_LIVE=/opt/etc/parseinfo.sh
PI_COPY=/opt/certfix/parseinfo-orig.sh
PANEL=/opt/down/panels/apps/src
PANEL_ORIG=/usr/apps/org.volt.apps/src_original
VCONF_TC_KEYS="db/comss/modelid db/comss/countrycode db/menu/smart_hub/homedatacontrol/defaultdisclaimeragree"
AU_KEY=db/menu/support/softwareupdate/autoupdate
# md5 checksums from the TESTED firmware (T-HKMFKDEUC-1260.1) and of the kit files
CA_BUNDLE_ORIG_MD5=e9a146d885528f321aa957c788a0ec1f
CA_BUNDLE_NEW_MD5=edb93c9f3331822e827572f6a44041f1
PI_ORIG_MD5=7c5a33dba5bed1513c92f625037bb8ac
PI_ORIG_ALT_MD5=7f8f4ae00c95e6e73d2e4c5fda72453f
PI_NEW_MD5=43c7c8242cfe63bc817841938fc3270f
# the first lines of the boot hook, up to the text that is_hook looks for
PI_NEW_START='#!/usr/bin/awk -f
# /opt/etc/parseinfo.sh - replaced by tv root-kit (original UEP-signed bash script moved to /opt/certfix/parseinfo-orig.sh)'
FS_DAO_ORIG_MD5=88060459b8ebd32e6417b1d8075dc197
FS_DIST_ORIG_MD5=c8e8bf32c50f7056e46f734693c283d5
ORIG_APP_MD5=9cf612658bf62f91ad0f33a140cb6b53
ORIG_DIST_MD5=d536c2ae4f4518d10b07ac398fa18539
PATCH_APP_MD5=a09dae414c8a2c571da4b4bcaf3be21f
PATCH_DIST_MD5=827d85e8a0170088f57a1cddf0069672

md5of() { md5sum "$1" 2>/dev/null | cut -d' ' -f1; }
same_file() { [ -s "$1" ] && [ -s "$2" ] && [ "$(md5of "$1")" = "$(md5of "$2")" ]; }
is_mounted() { awk -v t="$1" '$2==t{f=1} END{exit !f}' /proc/mounts; }
unmount_all() { # $1 target; several mounts can be stacked on it. Fails when it is still mounted.
  k_i=0
  while is_mounted "$1"; do
    [ "$k_i" -lt 10 ] || return 1
    umount "$1" 2>/dev/null || umount -l "$1" 2>/dev/null
    k_i=$((k_i+1))
  done
}

# Copy $1 to $2 (mode $3) through a temp file and a rename; on failure $2 stays as it was.
put_file() {
  k_tmp="${2%/*}/.${2##*/}.kitnew"
  if cp "$1" "$k_tmp" && same_file "$1" "$k_tmp"; then
    chown root:root "$k_tmp" 2>/dev/null
    chmod "$3" "$k_tmp" 2>/dev/null
    chsmack -a _ "$k_tmp" 2>/dev/null
    k_sum="$(md5of "$k_tmp")"
    sync
    if mv -f "$k_tmp" "$2"; then
      sync
      [ "$(md5of "$2")" = "$k_sum" ] && return 0
    fi
  fi
  rm -f "$k_tmp"
  return 1
}

# Add missing PEM certificates from $2 to the existing bundle $1, writing $3.
# Existing content is kept verbatim; only certificates whose base64 body is not already present
# are appended. Spaces at the end of a line are ignored (the kit ca.pem has one). Returns 0 if certs were added, 3 if none were missing, 2 on a bad bundle,
# 4 if $3 could not be written.
merge_pem() {
  MERGE_ADD="$3.add"
  rm -f "$MERGE_ADD" "$3"
  awk -v add="$MERGE_ADD" '
  FILENAME == ARGV[1] {
    line=$0; sub(/[[:space:]]+$/, "", line)
    if (line == "-----BEGIN CERTIFICATE-----") { inblk=1; body=""; next }
    if (line == "-----END CERTIFICATE-----") {
      if (inblk) { seen[body]=1; n1++ }
      inblk=0; next
    }
    if (inblk) { t=line; gsub(/[[:space:]]/, "", t); body=body t }
    next
  }
  FILENAME == ARGV[2] {
    line=$0; sub(/[[:space:]]+$/, "", line)
    if (line == "-----BEGIN CERTIFICATE-----") { inblk=2; body=""; block=line "\n"; next }
    if (line == "-----END CERTIFICATE-----") {
      if (inblk == 2) {
        block=block line "\n"; n2++
        if (!(body in seen)) { printf "%s", block >> add; seen[body]=1; added++ }
      }
      inblk=0; next
    }
    if (inblk == 2) { block=block line "\n"; t=line; gsub(/[[:space:]]/, "", t); body=body t }
    next
  }
  END {
    if (n1 == 0 || n2 == 0) exit 2
    if (added == 0) exit 3
  }' "$1" "$2"
  k_rc=$?
  [ -f "$MERGE_ADD" ] || : > "$MERGE_ADD"
  cat "$1" > "$3" || { rm -f "$MERGE_ADD" "$3"; return 4; }
  if [ -s "$MERGE_ADD" ]; then
    { printf '\n' && cat "$MERGE_ADD"; } >> "$3" || { rm -f "$MERGE_ADD" "$3"; return 4; }
  fi
  rm -f "$MERGE_ADD"
  return "$k_rc"
}

# ---- what the kit changed ----
ca_ref() { # prints the path of an unchanged kit bundle
  for k_r in /opt/certfix/ca-certificate.crt /tmp/kit-payload/certfix/ca-certificate.crt /tmp/kit-ca-certificate.crt; do
    [ "$(md5of "$k_r")" = "$CA_BUNDLE_NEW_MD5" ] && { echo "$k_r"; return 0; }
  done
  return 1
}
ca_merge_sum() { # prints the md5 of $1 with the kit certificates added; returns the merge_pem code
  k_ref="$(ca_ref)" || return 9
  merge_pem "$1" "$k_ref" "$CA_TMP"; k_m=$?
  md5of "$CA_TMP"
  rm -f "$CA_TMP"
  return "$k_m"
}
ca_live_updated() { # the live bundle is the kit bundle, or ends with the certificates that the kit added
  k_live="$(md5of "$CA_BUNDLE")"
  [ "$k_live" = "$CA_BUNDLE_NEW_MD5" ] && return 0
  # merge_pem writes one empty line between the old bundle and the added certificates
  awk 'NR==FNR {if ($0=="") n=NR; next} FNR<n' "$CA_BUNDLE" "$CA_BUNDLE" > "$CA_TMP.old" 2>/dev/null
  k_sum="$(ca_merge_sum "$CA_TMP.old")"; k_m=$?
  rm -f "$CA_TMP.old"
  [ "$k_m" = 0 ] && [ "$k_sum" = "$k_live" ]
}
ca_has_kit_certs() { ca_merge_sum "$CA_BUNDLE" >/dev/null; [ $? = 3 ]; }
fs_patched() { grep -q 'tv-fix suppressed' "$1" 2>/dev/null; }
panel_patched() {
  case "$(md5of "$1")" in
    "$PATCH_APP_MD5"|"$PATCH_DIST_MD5") return 0 ;;
    "$ORIG_APP_MD5"|"$ORIG_DIST_MD5") return 1 ;;
  esac
  # text that only the patches in 03-panel.sh write
  grep -qE "kit: suppressed|focus patch err|startApp exception|false && true === loadingPopup|\{ sRoute = 'myapps'; \}|showFailRestHeaderPopup:[^{]*\{ return;|isNeedSync:[^{]*\{ return false;|var startView = \"myapps\"" "$1" 2>/dev/null
}
is_hook() { [ "$(md5of "$1")" = "$PI_NEW_MD5" ] || grep -q 'certfix/parseinfo-orig.sh' "$1" 2>/dev/null; }
cut_hook() { # the live parseinfo.sh is only the first part of its original or of the boot hook
  cut_copy "$PI_LIVE" "$BK/parseinfo.sh.orig" || cut_copy "$PI_LIVE" "$PI_COPY" && return 0
  k_t="$(cat "$PI_LIVE"; echo x)" # the x keeps a newline at the end
  case "$PI_NEW_START" in "${k_t%x}"*) return 0 ;; esac
  return 1
}
known_parseinfo() { case "$(md5of "$1")" in "$PI_ORIG_MD5"|"$PI_ORIG_ALT_MD5") return 0 ;; esac; return 1; }
# Prints missing (also when empty), ok, damaged, or unknown: locked or not readable for another
# reason. An unknown database can be whole, so nothing may replace it.
db_state() {
  [ -s "$1" ] || { echo missing; return; } # sqlite3 creates a missing file
  # the size comes last: quick_check first rolls back a transaction that was not finished
  case "$(sqlite3 "$1" ".timeout 5000" "PRAGMA quick_check;" 2>&1)" in
    ok) ;;
    "***"*|*"disk image is malformed"*|*"not a database"*) echo damaged; return ;;
    *) echo unknown; return ;;
  esac
  # quick_check can miss a cut last page, so the size must also be a whole number of pages
  k_page="$(sqlite3 "$1" ".timeout 5000" "PRAGMA page_size;" 2>/dev/null)"
  [ "${k_page:-0}" -gt 0 ] 2>/dev/null || { echo unknown; return; }
  if [ $(($(wc -c < "$1") % k_page)) = 0 ]; then echo ok; else echo damaged; fi
}
db_ok() { [ "$(db_state "$1")" = ok ]; }
kit_rows() { # $1 database, $2 table, $3 condition; prints the number of kit rows, 0 when there is no such table
  [ -s "$1" ] || return 1
  k_n="$(sqlite3 "$1" ".timeout 5000" "select count(*) from $2 where $3;" 2>&1)"
  case "$k_n" in *"no such table"*|*"no such column"*) k_n=0 ;; ''|*[!0-9]*) return 1 ;; esac
  echo "$k_n"
}
hdc_rows() { [ -s "$1" ] && sqlite3 "$1" ".timeout 5000" "select count(*) from table_home_data_disclaimer_info;" 2>/dev/null; }
HDC_KIT_ROWS="displayWindow='20200101' and version='1.0' and id||'|'||disorder||'|'||title in ('main_common|0|Smart Hub Terms and Conditions','viewing|1|Viewing Information Services','tnc|2|Terms and Conditions','pp|3|Privacy Policy','syncplus|4|SyncPlus')"
hdc_patched() { # the table holds the 5 rows of the kit and nothing else
  [ "$(hdc_rows "$1")" = 5 ] &&
    [ "$(sqlite3 "$1" ".timeout 5000" "select count(distinct id) from table_home_data_disclaimer_info where $HDC_KIT_ROWS;" 2>/dev/null)" = 5 ]
}
WAS_KIT_IDS="id in ('StremioK01','Tzn24MedPl','InetSpd001')"
was_rows() { kit_rows "$1" widgetinfo "$WAS_KIT_IDS"; }
getv() { /usr/bin/vconftool get "$1" 2>/dev/null | head -1; }

# ---- backups ----
saved_sum() { # prints the checksum of backup $1; fails when it is missing, empty or cut
  k_s="$(tr -d ' \t\r\n' 2>/dev/null < "$BK/$1.md5")"
  case "$k_s" in *[!0-9a-f]*) return 1 ;; esac
  [ "${#k_s}" = 32 ] && echo "$k_s"
}
# Prints the "type,value" that file $1 holds for vconf key $2; nothing when the key had no value.
# Fails when the line is missing or cut (read stops before a last line without a newline).
vconf_line() {
  [ -f "$1" ] || return 1
  tr -d '\r' < "$1" | {
    while IFS= read -r k_l; do
      case "$k_l" in
        "$2|") exit 0 ;;
        "$2|$2,"*,*|"$2,"*,*) printf '%s\n' "${k_l#*"$2,"}"; exit 0 ;;
      esac
    done
    exit 1
  }
}
saved_vconf() { vconf_line "$BK/$1" "$2"; } # $1 backup name, $2 key
before_kit_ok() { # $1 file, $2 good or none
  [ "$(md5of "$1")" != "$CA_BUNDLE_ORIG_MD5" ] || return 1 # this one is saved as ca-certificate.crt.orig
  k_new="$(ca_merge_sum "$1")"; k_m=$?
  [ "$k_m" != 9 ] || { [ "$2" = good ]; return; } # no kit bundle to compare with
  # the kit changed this file, or it is a cut kit bundle
  [ "$k_m" = 0 ] && ! cut_copy "$1" "$(ca_ref)" || return 1
  [ "$2" = good ] && return 0
  # no checksum: the live bundle must show that this file is whole; if it is missing or cut, the last certificate must be complete
  [ "$k_new" != "$(md5of "$CA_BUNDLE")" ] || return 0
  { cut_copy "$1" "$CA_BUNDLE" && cut_updated "$CA_BUNDLE" "$1"; } ||
    { { [ ! -s "$CA_BUNDLE" ] || cut_copy "$CA_BUNDLE" "$1"; } && awk '{k=$0} END {sub(/[[:space:]]+$/, "", k); exit k!="-----END CERTIFICATE-----"}' "$1"; }
}
before_kit_fits() { # the live bundle is the before-kit backup, with or without the kit certificates
  same_as_backup ca-certificate.crt.before-kit "$CA_BUNDLE" ||
    { [ -s "$CA_BUNDLE" ] && [ "$(ca_merge_sum "$BK/ca-certificate.crt.before-kit")" = "$(md5of "$CA_BUNDLE")" ]; }
}
live_is_before_kit() { # the live bundle equals the before-kit backup, and the kit did not change it
  same_as_backup ca-certificate.crt.before-kit "$CA_BUNDLE" || return 1
  valid_backup ca-certificate.crt.before-kit && return 0
  # without a checksum, the kit bundle must show that the kit certificates are not in it
  ! saved_sum ca-certificate.crt.before-kit >/dev/null && ca_ref >/dev/null && before_kit_ok "$CA_BUNDLE" good
}
before_kit_updated() { # the backup is the live bundle with the kit certificates added, so it is not an original
  [ -s "$BK/ca-certificate.crt.before-kit" ] && k_new="$(ca_merge_sum "$CA_BUNDLE")" && [ "$k_new" = "$(md5of "$BK/ca-certificate.crt.before-kit")" ]
}
panel_ok() { # $1 file, $2 known md5, $3 factory file, $4 good or none
  panel_patched "$1" && return 1
  [ "$(md5of "$1")" = "$2" ] && return 0
  if [ -s "$3" ]; then same_file "$1" "$3"; else [ "$4" = good ]; fi
}
fs_ok() { ! fs_patched "$1" && { [ "$(md5of "$1")" = "$2" ] || [ "$3" = good ]; }; }
# Is file $2 a whole original for backup name $1? $3: good = its checksum matches, none = no checksum.
check_copy() {
  [ -s "$2" ] || return 1
  case "$1" in
    hdc-data.db.orig) db_ok "$2" && [ "$(hdc_rows "$2")" = 0 ] ;;
    webappservice.db.orig) db_ok "$2" ;;
    ca-certificate.crt.orig) [ "$(md5of "$2")" = "$CA_BUNDLE_ORIG_MD5" ] ;;
    ca-certificate.crt.before-kit) before_kit_ok "$2" "$3" ;;
    firstscreen-DAO.js.orig) fs_ok "$2" "$FS_DAO_ORIG_MD5" "$3" ;;
    firstscreen-distribution.min.js.orig) fs_ok "$2" "$FS_DIST_ORIG_MD5" "$3" ;;
    panel-app.js.orig) panel_ok "$2" "$ORIG_APP_MD5" "$PANEL_ORIG/app.js" "$3" ;;
    panel-distribution.min.js.orig) panel_ok "$2" "$ORIG_DIST_MD5" "$PANEL_ORIG/distribution.min.js" "$3" ;;
    parseinfo.sh.orig) known_parseinfo "$2" || { ! is_hook "$2" && { [ "$3" = good ] || same_file "$2" "$PI_COPY"; }; } ;;
    vconf-tc.orig) for k_k in $VCONF_TC_KEYS; do vconf_line "$2" "$k_k" >/dev/null || return 1; done ;;
    vconf-autoupdate.orig) case "$(vconf_line "$2" "$AU_KEY")" in int,|int,*[!0-9]*) return 1 ;; int,*) return 0 ;; *) return 1 ;; esac ;;
    debloat-watch.sh.before-kit) [ "$3" = good ] ;;
    *) return 1 ;;
  esac
}
valid_backup() { # $1 backup name
  if k_want="$(saved_sum "$1")"; then
    [ "$(md5of "$BK/$1")" = "$k_want" ] && check_copy "$1" "$BK/$1" good
  else
    check_copy "$1" "$BK/$1" none
  fi
}
have_backup() { [ -e "$BK/$1" ]; } # the file exists; this says nothing about its content
free_old() { k_f="$1.old"; while [ -e "$k_f" ] || [ -L "$k_f" ]; do k_f="$k_f.old"; done; echo "$k_f"; } # prints a name next to file $1 that no file has
hook_in_use() { # the boot needs /opt/certfix, or the original parseinfo.sh is not back yet
  [ -s "$PI_LIVE" ] && ! grep -q '/opt/certfix/' "$PI_LIVE" && [ "$(md5of "$PI_LIVE")" != "$PI_NEW_MD5" ] || return 0
  k_p="$(orig_parseinfo)" && ! known_parseinfo "$PI_LIVE" && ! same_file "$k_p" "$PI_LIVE"
}
same_as_backup() { same_file "$BK/$1" "$2"; }
cut_copy() { # $1 is only the first part of $2, so it has fewer bytes
  [ -s "$1" ] && [ -s "$2" ] && [ "$(wc -c < "$1")" -lt "$(wc -c < "$2")" ] || return 1
  # only a last line without a newline can be a part of a line; with "" awk compares text, not numbers
  awk -v nl="$(wc -l < "$1")" 'NR==FNR {a[NR]=$0; n=NR; next}
    FNR<n && ($0 "")!=(a[FNR] "") {exit}
    FNR==n {ok=(nl>=n ? ($0 "")==(a[n] "") : index($0,a[n])==1); exit}
    END {exit !ok}' "$1" "$2"
}
cut_live() { # the live file $1 is only the first part of backup $2
  cut_copy "$1" "$BK/$2" && ! check_copy "$2" "$1" none
}
cut_updated() { # file $1 is only the first part of bundle $2 with the kit certificates added
  k_r="$(ca_ref)" && [ -s "$2" ] || return 1
  merge_pem "$2" "$k_r" "$CA_TMP"
  cut_copy "$1" "$CA_TMP"; k_rc=$?
  rm -f "$CA_TMP"
  return "$k_rc"
}
# Prints what the live CA bundle is: missing, original, kit (the kit bundle), cut (the first part of
# the original or of the kit bundle), cut-before-kit (the same for the before-kit backup), merged
# (the kit certificates were added to it), has-kit-certs (it has them, maybe from the firmware, and
# there is a valid before-kit backup to restore), other (also when it has them and there is no such
# backup), or unknown (there is no kit bundle to compare with).
ca_state() {
  k_b=ca-certificate.crt.before-kit
  if [ ! -s "$CA_BUNDLE" ]; then echo missing
  elif [ "$(md5of "$CA_BUNDLE")" = "$CA_BUNDLE_ORIG_MD5" ] || live_is_before_kit; then echo original
  elif [ "$(md5of "$CA_BUNDLE")" = "$CA_BUNDLE_NEW_MD5" ]; then echo kit
  elif before_kit_updated; then echo original
  elif cut_copy "$CA_BUNDLE" "$BK/$k_b" || { ! same_as_backup "$k_b" "$CA_BUNDLE" && cut_updated "$CA_BUNDLE" "$BK/$k_b"; }; then echo cut-before-kit
  elif cut_copy "$CA_BUNDLE" "$BK/ca-certificate.crt.orig" || cut_copy "$CA_BUNDLE" "$(ca_ref)"; then echo cut
  elif ! ca_ref >/dev/null; then echo unknown
  elif ca_live_updated; then echo merged
  elif ca_has_kit_certs && valid_backup "$k_b"; then echo has-kit-certs
  else echo other
  fi
}
kit_made() { # the kit wrote or changed file $1, an original for backup name $2
  case "$2" in
    parseinfo*) is_hook "$1" ;;
    ca-*) ( CA_BUNDLE="$1"; ca_live_updated ) ;;
    firstscreen-*) fs_patched "$1" ;;
    panel-*) panel_patched "$1" ;;
    *) return 1 ;;
  esac
}
# May text file $1, an original for backup name $2, go because file $3 stays? Yes when the kit made $1,
# or when $3 holds all of it: $3 is equal to $1 or starts with it. The kit itself has the parseinfo.sh
# with PI_ORIG_ALT_MD5, so that one may go next to any other whole original.
held_by() {
  kit_made "$1" "$2" || same_file "$1" "$3" || cut_copy "$1" "$3" ||
    { [ "$(md5of "$1")" = "$PI_ORIG_ALT_MD5" ] && [ -s "$3" ] && ! is_hook "$3" && ! cut_copy "$3" "$1"; }
}
# Call this before text file $1, an original for backup name $2, is overwritten with file $3. When no
# file that stays holds its content, it is saved as NAME.kept-MD5. Fails when that is not possible.
keep_copy() {
  [ -s "$1" ] || return 0
  [ "$1" -ef "${3:-}" ] && return 0 # its content stays
  k_o=
  case "$2" in
    parseinfo*) k_o="$PI_COPY" ;;
    panel-*) k_o="${2#panel-}"; k_o="$PANEL_ORIG/${k_o%.orig}" ;;
    ca-*|firstscreen-*) ;;
    *) return 0 ;; # a database or a setting changes all the time
  esac
  for k_f in "${3:-}" "$k_o" "$BK/$2" "$BK/$2".kept-*; do
    [ "$1" -ef "$k_f" ] || ! held_by "$1" "$2" "$k_f" || return 0
  done
  k_f="$BK/$2.kept-$(md5of "$1")"
  ( umask 022; mkdir -p "$BK" ) && put_file "$1" "$k_f" 644 || return 1 # only root may write there
  echo "NOTE: $1 had content that no other file holds. It was saved as $k_f"
}
live_of() { # prints the live file for backup name $1
  case "$1" in
    parseinfo.sh.orig*) echo "$PI_LIVE" ;;
    firstscreen-DAO.js.orig*) echo "$DAO" ;;
    firstscreen-distribution.min.js.orig*) echo "$DIST" ;;
    panel-app.js.orig*) echo "$PANEL/app.js" ;;
    panel-distribution.min.js.orig*) echo "$PANEL/distribution.min.js" ;;
    ca-certificate.crt.orig*|ca-certificate.crt.before-kit*) echo "$CA_BUNDLE" ;;
    hdc-data.db.orig*) echo /opt/usr/apps/org.tizen.homedatacontrol-service/data/data.db ;;
    webappservice.db.orig*) echo /opt/dbspace/.webappservice.db ;;
    *) return 1 ;;
  esac
}
# Prints each parseinfo.sh copy in /opt/certfix that the live file does not hold. With $1 = backup, the
# backup folder stays, so a copy that the backup holds is not printed.
certfix_left() {
  for k_f in "$PI_COPY" "$PI_COPY".old*; do
    [ ! -s "$k_f" ] || held_by "$k_f" parseinfo.sh.orig "$PI_LIVE" ||
      { [ "${1:-}" = backup ] && held_by "$k_f" parseinfo.sh.orig "$BK/parseinfo.sh.orig"; } || echo "$k_f"
  done
}
# Prints each file in the backup folder that must stay. The 12 backups have their own checks in redundant
# and in stage 26, temp files of the kit may go, and every file with another name stays.
backup_left() {
  for k_p in "$BK"/* "$BK"/.[!.]*; do
    [ -e "$k_p" ] || [ -L "$k_p" ] || continue
    k_n="${k_p##*/}"
    case "$k_n" in
      .*.kitnew) k_n="${k_n#.}"; k_n="${k_n%.kitnew}"; k_n="${k_n%.kept-*}" ;;
      vconf-autoupdate.orig.kitnew) continue ;;
      vconf-tc*.old) # names that free_old gives, and the name that older kits printed
        k_b="$k_n"; while [ "$k_b" != "${k_b%.old}" ]; do k_b="${k_b%.old}"; done
        case "$k_b" in vconf-tc|vconf-tc.orig) continue ;; esac ;;
    esac
    k_n="${k_n%.sum}"
    case "${k_n%.md5}" in
      hdc-data.db.orig|webappservice.db.orig|ca-certificate.crt.orig|ca-certificate.crt.before-kit|parseinfo.sh.orig|vconf-tc.orig|vconf-autoupdate.orig|debloat-watch.sh.before-kit) continue ;;
      firstscreen-DAO.js.orig|firstscreen-distribution.min.js.orig|panel-app.js.orig|panel-distribution.min.js.orig) continue ;;
      *.db.orig.old) redundant "$k_n" "$(live_of "$k_n")" && continue ;;
      *.kept-*|*.old) k_l="$(live_of "$k_n")" && ! kit_made "$k_l" "$k_n" && held_by "$k_p" "$k_n" "$k_l" && continue ;;
    esac
    echo "$k_p"
  done
}
spare_backup() { [ -s "$BK/$1" ] && ! kit_made "$BK/$1" "$1" && echo "$BK/$1"; } # prints the path of backup $1, also when nothing proves that it is whole
spare_parseinfo() { # the same for the copies of parseinfo.sh; not one that is only the first part of the other
  k_f="$(spare_backup parseinfo.sh.orig)" && ! cut_copy "$k_f" "$PI_COPY" && { echo "$k_f"; return 0; }
  [ -s "$PI_COPY" ] && ! is_hook "$PI_COPY" && echo "$PI_COPY"
}
longer_parseinfo() { # prints the path of a copy that the live parseinfo.sh is only the first part of
  for k_f in "$BK/parseinfo.sh.orig" "$PI_COPY"; do
    ! is_hook "$k_f" && cut_copy "$PI_LIVE" "$k_f" && { echo "$k_f"; return 0; }
  done
  return 1
}
proven() { # can backup $1 be an original? Yes when it is valid, when its checksum matches, or when nothing can judge it
  kit_made "$BK/$1" "$1" && return 1
  # a before-kit backup is checked as if the bundle were missing: this bundle says nothing about it
  ( CA_BUNDLE=; valid_backup "$1" ) && return 0
  if k_want="$(saved_sum "$1")"; then [ "$(md5of "$BK/$1")" = "$k_want" ]
  else [ "$1" = ca-certificate.crt.before-kit ] && ! ca_ref >/dev/null; fi
}
# Is backup $1 not needed next to the live file $2? Only a comparison of the content can show that.
redundant() {
  [ -s "$BK/$1" ] || return 0
  case "$1" in
    hdc-data.db.orig*) db_ok "$2" && [ "$(kit_rows "$2" table_home_data_disclaimer_info "$HDC_KIT_ROWS")" = 0 ]; return ;;
    webappservice.db.orig*) db_ok "$2" && [ "$(was_rows "$2")" = 0 ]; return ;;
    parseinfo*) held_by "$BK/$1" "$1" "$2"; return ;;
  esac
  case "$(md5of "$2")" in
    "$CA_BUNDLE_ORIG_MD5"|"$FS_DAO_ORIG_MD5"|"$FS_DIST_ORIG_MD5"|"$ORIG_APP_MD5"|"$ORIG_DIST_MD5")
      # the known original makes a bad backup redundant, but not a possible original with other content
      proven "$1" || return 0 ;;
  esac
  case "$1" in
    ca-*) case "$(ca_state)" in original|other) ;; *) return 1 ;; esac ;;
    firstscreen-*) ! fs_patched "$2" || return 1 ;;
    panel-*) ! panel_patched "$2" || return 1 ;;
  esac
  held_by "$BK/$1" "$1" "$2" || { [ "$1" = ca-certificate.crt.before-kit ] && before_kit_updated; }
}
# May an undo write backup $2 over the live file $1? Only when $1 is missing, changed by the kit
# (command $3) or cut. Any other file is newer than the backup.
may_replace() { [ ! -s "$1" ] || "$3" "$1" || cut_live "$1" "$2"; }
# May the damaged backup $2 be replaced by the live file $1? check_copy already accepted $1.
live_is_original() {
  case "$2" in
    webappservice.db.orig) [ "$(was_rows "$1")" = 0 ] ;;
    vconf-tc.orig) ! grep -q 'defaultdisclaimeragree,int,1$' "$1" && ! grep -q "countrycode,string,${COUNTRY:-}\$" "$1" ;;
    ca-certificate.crt.before-kit) # only when the backup is a cut copy of the live bundle
      [ -s "$BK/$2" ] || return 0
      cut_copy "$BK/$2" "$1" || return 1
      # the updated bundle, whole or cut, starts with the whole backup too
      [ "$(ca_merge_sum "$BK/$2")" != "$(md5of "$1")" ] && ! cut_updated "$1" "$BK/$2" ;;
  esac
}
# Save the original file $1 as backup $2, with its checksum. A valid backup stays; with $3 = replace
# it stays only when it equals $1, and a before-kit bundle only when it belongs to the live one. Fails when no valid backup exists afterwards.
save_backup() {
  if valid_backup "$2"; then
    if [ "$2" = ca-certificate.crt.before-kit ]; then before_kit_fits && return 0
    else [ "${3:-}" = replace ] && ! same_as_backup "$2" "$1" || return 0; fi
  fi
  check_copy "$2" "$1" good || return 1
  cut_live "$1" "$2" && return 1
  if have_backup "$2" && ! same_as_backup "$2" "$1" && ! live_is_original "$1" "$2"; then
    k_new="$(free_old "$BK/$2")" # without the check, the same line run again later could replace the file that it kept
    echo "NOTE: the backup $BK/$2 does not match this TV's current file or is damaged. The current file may already be changed by the kit, so the backup was not replaced. To save the current file instead, run this on the TV and install again: [ ! -e $k_new ] && mv $BK/$2 $k_new"
    return 1
  fi
  keep_copy "$BK/$2" "$2" "$1" || return 1
  ( umask 022; mkdir -p "$BK" )
  rm -f /opt/backup/tv-root-kit/"$2.md5"
  put_file "$1" "$BK/$2" 644 || return 1
  md5of "$BK/$2" > "$BK/$2.sum" && put_file "$BK/$2.sum" "$BK/$2.md5" 644; k_rc=$?
  rm -f /opt/backup/tv-root-kit/"$2.sum"
  [ "$k_rc" = 0 ] && valid_backup "$2"
}
restore_backup() { valid_backup "$1" && put_file "$BK/$1" "$2" "$3"; } # $1 backup name, $2 live file, $3 mode
# Put the database copy $1.kitnew in place of $1 when it is whole.
place_db() {
  if db_ok "$1.kitnew" && rm -f "$1-journal" && sync && mv -f "$1.kitnew" "$1"; then
    sync
    db_ok "$1" && return 0
  fi
  rm -f "$1.kitnew"
  return 1
}
restore_db() { # $1 backup name, $2 live database, $3 SQL to run in the restored copy (optional)
  valid_backup "$1" || return 1
  # a copy of the live file keeps its owner and label; only its content is replaced
  if [ -e "$2" ]; then cp -a "$2" "$2.kitnew"; else cp "$BK/$1" "$2.kitnew"; fi &&
    cat "$BK/$1" > "$2.kitnew" && same_as_backup "$1" "$2.kitnew" &&
    { [ -z "${3:-}" ] || sqlite3 "$2.kitnew" ".timeout 5000" "$3" 2>/dev/null; } && place_db "$2" && return 0
  rm -f "$2.kitnew"
  return 1
}
backup_path() { valid_backup "$1" && echo "$BK/$1"; } # prints the path of valid backup $1
orig_parseinfo() { # prints the path of a whole original parseinfo.sh
  valid_backup parseinfo.sh.orig && { echo "$BK/parseinfo.sh.orig"; return 0; }
  [ -s "$PI_COPY" ] || return 1
  known_parseinfo "$PI_COPY" || { ! is_hook "$PI_COPY" && [ "$(md5of "$PI_COPY")" = "$(saved_sum parseinfo.sh.orig)" ]; } || return 1
  echo "$PI_COPY"
}
set_vconf() { # $1 key, $2 "type,value"; reads the value back
  /usr/bin/vconftool set -t "${2%%,*}" -f "$1" "${2#*,}" >/dev/null 2>&1 && [ "$(getv "$1")" = "$1,$2" ]
}
