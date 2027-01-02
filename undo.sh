#!/usr/bin/env bash
# reclaim-tizen24-tv / undo.sh
# Restore / undo for the changes made by install.sh on Samsung UE32K5502
# (Tizen 2.4, 16_HAWKM_FHD, software version 1260 / T-HKMFKDEUC-1260.1, see README.md)
# Every undo step is optional and asks first. Backups live in /opt/backup/tv-root-kit/.
set -uo pipefail

KIT="$(cd "$(dirname "$0")" && pwd)"
PAYLOAD="$KIT/payload"
TMP="${TMPDIR:-/tmp}/reclaim-tizen24-tv-undo.$$"
mkdir -p "$TMP"
# Time limits in seconds for sdb calls, so a hung call cannot block the script forever.
T_SHORT="${RKIT_T_SHORT:-30}"; T_PUSH="${RKIT_T_PUSH:-300}"; T_STAGE="${RKIT_T_STAGE:-900}"
exec 3>&2

limit() { # $1 seconds, rest: command (uses timeout, else perl, else no limit)
  local s="$1"; shift
  if command -v timeout >/dev/null 2>&1; then
    if timeout --foreground 5 true 2>/dev/null; then timeout --foreground -k 5 "$s" "$@"; else timeout "$s" "$@"; fi
  elif command -v perl >/dev/null 2>&1; then perl -e 'alarm shift; exec @ARGV' "$s" "$@"
  else "$@"; fi
}

sdbt() { # $1 seconds, $2 step name, rest: sdb arguments
  local s="$1" what="$2" rc=0
  shift 2
  limit "$s" "$SDB" "$@" < /dev/null 3>&- || rc=$?
  case "$rc" in 124|137|142|143) printf '  ! timed out after %s s: %s\n' "$s" "$what" >&3; return 124 ;; esac
  return "$rc"
}

# Names of the steps that failed; listed at the end.
FAILED=""
failed() { FAILED="$FAILED    - $1"$'\n'; }

# Stop the relay only when this script started it; a relay the user started stays.
RELAY_PID=""
cleanup() {
  local rc=$?
  if [ -n "$RELAY_PID" ] && kill -0 "$RELAY_PID" 2>/dev/null; then
    sdbt "$T_SHORT" "sdb disconnect" disconnect 127.0.0.1:26199 >/dev/null 2>&1
    kill "$RELAY_PID" 2>/dev/null
  fi
  rm -rf "$TMP"
  exit "$rc"
}
trap cleanup EXIT

C_R=$'\033[1;31m'; C_G=$'\033[1;32m'; C_Y=$'\033[1;33m'; C_B=$'\033[1;36m'; C_0=$'\033[0m'
say() { printf '\n%s== %s%s\n' "$C_B" "$*" "$C_0"; }
ok()  { printf '  %sOK%s %s\n' "$C_G" "$C_0" "$*"; }
wr()  { printf '  %s!%s %s\n' "$C_Y" "$C_0" "$*"; }
die() { printf '\n%sERROR:%s %s\n' "$C_R" "$C_0" "$*" >&2; exit 1; }
ask() { local a; printf '%s [y/N]: ' "$1"; read -r a || return 1; case "$a" in y|Y|yes|YES|Yes) return 0;; esac; return 1; }

OS="$(uname -s)"; ARCH="$(uname -m)"
SDB=""; SERIAL=""; DEV_IP=""

# ---------- dependency helpers ----------
find_sdb() {
  if [ -n "${SDB_BIN:-}" ] && [ -x "${SDB_BIN:-}" ]; then echo "$SDB_BIN"; return; fi
  if command -v sdb >/dev/null 2>&1; then command -v sdb; return; fi
  local c
  for c in "$HOME/tizen-studio/tools/sdb" "$HOME/tizen-studio/tools/ide/bin/sdb" "/opt/tizen-studio/tools/sdb"; do
    [ -x "$c" ] && { echo "$c"; return; }
  done
}

tizen_webcli_url() {
  case "$OS" in
    Darwin) echo "https://download.tizen.org/sdk/Installer/tizen-studio_6.1/web-cli_Tizen_Studio_6.1_macos-64.bin" ;;
    Linux)  echo "https://download.tizen.org/sdk/Installer/tizen-studio_6.1/web-cli_Tizen_Studio_6.1_ubuntu-64.bin" ;;
    *) return 1 ;;
  esac
}

install_tizen_webcli() {
  local url; url="$(tizen_webcli_url)" || die "Unsupported OS for auto-install of Tizen Studio CLI: $OS"
  command -v curl >/dev/null 2>&1 || die "curl is required to download"
  curl -L --fail -o "$TMP/web-cli.bin" "$url" || die "download failed"
  chmod +x "$TMP/web-cli.bin"
  "$TMP/web-cli.bin" --accept-license --no-java-check "$HOME/tizen-studio" >/dev/null 2>&1 || wr "web-cli installer returned non-zero"
}

ensure_sdb() {
  SDB="$(find_sdb || true)"
  if [ -n "$SDB" ]; then ok "sdb: $SDB"; return; fi
  wr "sdb (Tizen Smart Development Bridge) not found."
  wr "sdb comes with the Tizen Studio CLI (web-cli, ~280 MB); the kit uses only the sdb binary from it."
  if ask "Download the Tizen Studio CLI to get sdb from $(tizen_webcli_url 2>/dev/null) ?"; then
    install_tizen_webcli
  fi
  for c in "$HOME/tizen-studio/tools/sdb" "$HOME/tizen-studio/tools/ide/bin/sdb"; do [ -x "$c" ] && SDB="$c"; done
  [ -n "$SDB" ] || die "sdb is required. Put sdb in PATH / ~/tizen-studio, download the Tizen Studio CLI (for sdb only) or set SDB_BIN=/path/to/sdb."
  ok "sdb installed: $SDB"
}

jget() {
  if command -v python3 >/dev/null 2>&1; then
    printf '%s' "$API" | python3 -c "import sys,json;d=json.load(sys.stdin);print(d.get('device',{}).get('$1',''))" 2>/dev/null
  else
    printf '%s' "$API" | tr ',' '\n' | grep "\"$1\"" | head -1 | sed 's/.*:[ ]*"//;s/".*//'
  fi
}

local_ips() {
  if [ "$OS" = "Darwin" ]; then ifconfig 2>/dev/null | awk '/inet /{print $2}';
  else ip -4 -o addr 2>/dev/null | awk '{print $4}' | cut -d/ -f1; fi
}

primary_ip() {
  local ip="" i
  if [ "$OS" = "Darwin" ]; then
    for i in $(route -n get default 2>/dev/null | awk '/interface:/{print $2}') $(ifconfig -l 2>/dev/null); do
      ip="$(ipconfig getifaddr "$i" 2>/dev/null || true)"
      case "$ip" in [0-9]*.[0-9]*.[0-9]*.[0-9]*) echo "$ip"; return;; esac
    done
  else
    ip="$(ip -4 route get 1.1.1.1 2>/dev/null | awk '{for(i=1;i<=NF;i++) if($i=="src"){print $(i+1); exit}}')"
    case "$ip" in [0-9]*.[0-9]*.[0-9]*.[0-9]*) echo "$ip"; return;; esac
  fi
}

default_iface() {
  if [ "$OS" = "Darwin" ]; then route -n get default 2>/dev/null | awk '/interface:/{print $2}';
  else ip -4 route get 1.1.1.1 2>/dev/null | awk '{for(i=1;i<=NF;i++) if($i=="dev"){print $(i+1); exit}}'; fi
}

# ---------- sdb root bridge (same as install.sh) ----------
RK_AWK="$TMP/rkit-run.awk"
make_runner() {
  cat > "$RK_AWK" <<'AWK'
BEGIN {
  print "RKIT_BEGIN"
  rc=system("/bin/bash -c \". /tmp/rkit-stage.sh\"")
  print "RKIT_END"
  print "RKIT_RC=" rc
}
AWK
}

push_tv() {
  sdbt "$T_PUSH" "push $2" -s "$SERIAL" push "$1" "$2" >/dev/null 2>&1 || { wr "sdb push failed: $1 -> $2"; return 1; }
}

rk_run() {
  local out rc name="${1##*/}"
  # every stage gets the shared backup functions in front; the file keeps the stage's own name
  mkdir -p "$TMP/joined" && cat "$PAYLOAD/stages/backup-common.sh" "$1" > "$TMP/joined/$name" || { wr "could not prepare stage $name"; return 1; }
  push_tv "$TMP/joined/$name" /tmp/rkit-stage.sh || return 1
  out="$(sdbt "$T_STAGE" "stage $name (it may still be running on the TV)" -s "$SERIAL" shell '0;vd_appinstall a a;awk${IFS}-f${IFS}/tmp/rkit-run.awk' 2>&1 | tr -d '\r')"
  printf '%s\n' "$out" | sed -n '/^RKIT_BEGIN$/,/^RKIT_RC=/p'
  rc="$(printf '%s\n' "$out" | sed -n 's/^RKIT_RC=//p' | tail -n 1)"
  [ -n "$rc" ] || return 1
  return "$rc"
}

run_stage() { # $1 stage file, $2 description
  local rc
  rk_run "$1"; rc=$?
  if [ "$rc" -ne 0 ]; then wr "stage '${2:-}' returned rc=$rc"; failed "${2:-$1}"; fi
  return "$rc"
}

relay_probe() { # true only when a real push over 127.0.0.1:26199 succeeds (detects stale sdb entries)
  printf 'ping\n' > "$TMP/relay-probe.txt"
  sdbt "$T_SHORT" "sdb relay probe" -s 127.0.0.1:26199 push "$TMP/relay-probe.txt" /tmp/rkit-probe.txt >/dev/null 2>&1
}
try_relay() {
  sdbt "$T_SHORT" "sdb devices" devices 2>/dev/null | grep -qE '^127\.0\.0\.1:26199[[:space:]]+device' && relay_probe && return 0
  sdbt "$T_SHORT" "sdb disconnect" disconnect 127.0.0.1:26199 >/dev/null 2>&1 || true
  sdbt "$T_SHORT" "sdb connect" connect 127.0.0.1:26199 >/dev/null 2>&1 || true
  sleep 1
  sdbt "$T_SHORT" "sdb devices" devices 2>/dev/null | grep -qE '^127\.0\.0\.1:26199[[:space:]]+device' && relay_probe && return 0
  sleep 2
  sdbt "$T_SHORT" "sdb connect" connect 127.0.0.1:26199 >/dev/null 2>&1 || true
  sdbt "$T_SHORT" "sdb devices" devices 2>/dev/null | grep -qE '^127\.0\.0\.1:26199[[:space:]]+device' && relay_probe
}

# ================= MAIN =================
printf '%s\n' "=============================================================="
printf '%s\n' " reclaim-tizen24-tv — UNDO / RESTORE"
printf '%s\n' " Samsung UE32K5502 (Tizen 2.4, 16_HAWKM_FHD, software version 1260)"
printf '%s\n' " tested on: UE32K5502AKXXH / T-HKMFKDEUC-1260.1"
printf '%s\n' "=============================================================="

if [ -z "${PC_IP:-}" ] || [ -z "${TV_IP:-}" ]; then
  printf 'Local IPv4 addresses on this computer: %s\n' "$(local_ips | grep -v '^127\.' | tr '\n' ' ')"
fi
if [ -z "${PC_IP:-}" ]; then
  DET_PC_IP="$(primary_ip || true)"
  printf 'Computer IP (this PC, on the same LAN as the TV) [%s]: ' "${DET_PC_IP:-192.168.1.50}"
  read -r PC_IP || true
  [ -n "$PC_IP" ] || PC_IP="${DET_PC_IP:-192.168.1.50}"
fi
if [ -z "${TV_IP:-}" ]; then
  printf 'TV IP address [192.168.1.100]: '
  read -r TV_IP || true
  [ -n "$TV_IP" ] || TV_IP="192.168.1.100"
fi
ok "computer IP: $PC_IP ; TV IP: $TV_IP"

ensure_sdb

API="$(curl -s -m 6 "http://$TV_IP:8001/api/v2/" 2>/dev/null || true)"
if [ -n "$API" ]; then
  MODEL="$(jget model)"; MODNAME="$(jget modelName)"; DEVMODE="$(jget developerMode)"; DEV_IP="$(jget developerIP)"; CC="$(jget countryCode)"
  ok "TV API reachable: modelName=$MODNAME model=$MODEL country=$CC developerMode=$DEVMODE developerIP=$DEV_IP"
  case "$DEV_IP" in *[!0-9.]*) wr "the developerIP from the TV has unexpected characters; it is not used"; DEV_IP="" ;; esac
else
  wr "TV API (http://$TV_IP:8001/api/v2/) did not answer; trying sdb directly"
fi

say "Connecting sdb"
if sdbt "$T_SHORT" "sdb connect" connect "$TV_IP:26101" 2>&1 | grep -qE "connected to|already connected"; then
  SERIAL="$TV_IP:26101"
fi
HAS_DEV_IP=0
if [ -z "$SERIAL" ]; then
  # Also accept a relay the user already started on 127.0.0.1:26199 (e.g. on another machine).
  if try_relay; then SERIAL="127.0.0.1:26199"; fi
fi
if [ -z "$SERIAL" ] && [ -n "$DEV_IP" ]; then
  wr "direct connection failed (TV only accepts connections from Host PC IP = $DEV_IP)"
  if ! command -v python3 >/dev/null 2>&1; then die "python3 is required to start the sdb relay"; fi
  if ! local_ips | grep -qx "$DEV_IP"; then
    wr "This computer does not have the address $DEV_IP yet (the TV expects it as the source address)."
    if ask "Add $DEV_IP to this computer now? (one-time, uses sudo to add an IP alias)"; then
      IFACE="$(default_iface || true)"
      if [ "$OS" = "Darwin" ]; then sudo ifconfig "${IFACE:-en0}" alias "$DEV_IP" 255.255.255.0
      else sudo ip addr add "$DEV_IP/24" dev "${IFACE:-eth0}"; fi
      sleep 1
    fi
  fi
  if local_ips | grep -qx "$DEV_IP"; then
    HAS_DEV_IP=1
    if ! sdbt "$T_SHORT" "sdb devices" devices 2>/dev/null | grep -q "127.0.0.1:26199"; then
      nohup python3 "$KIT/tools/relay.py" 26199 "$TV_IP" 26101 "$DEV_IP" >"$TMP/relay.log" 2>&1 3>&- &
      RELAY_PID=$!
      sleep 1
    fi
    if try_relay; then SERIAL="127.0.0.1:26199"; fi
  fi
fi
if [ -z "$SERIAL" ]; then
  if [ "$HAS_DEV_IP" = 1 ]; then
    wr "The relay is bound to $DEV_IP, but no connection came back."
    wr "Add a static route on the router: destination 192.168.250.0/24 -> gateway = $PC_IP (this computer)."
  else
    wr "The TV expects connections whose source address equals developerIP=${DEV_IP:-<unknown>}."
    wr "Add the alias / route (README.md section 3) or set Developer Mode -> Host PC IP = $PC_IP, then unplug the TV from the mains and plug it in again."
  fi
  die "Cannot connect via sdb. Check the TV is on and port 26101 is reachable."
fi
ok "sdb serial: $SERIAL"

say "Root shell"
make_runner
push_tv "$RK_AWK" /tmp/rkit-run.awk || die "push rkit-run.awk failed"
out="$(rk_run "$PAYLOAD/stages/00-id.sh")" || true
printf '%s\n' "$out"
printf '%s\n' "$out" | grep -q "uid=0(root)" || die "No root via bridge (id != uid=0)"
ok "root shell (uid=0) via vd_appinstall bridge"

say "What should be undone? (answer y only for what you want reverted)"
DO_BOOT=0; DO_APPS=0; DO_DEBL=0; DO_FS=0; DO_TRUST=0; DO_PANEL=0; DO_TC=0; DO_DB=0; DO_DEL=0
ask "1) Boot hook: restore the original /opt/etc/parseinfo.sh (recommended first - stops re-applying fixes at boot)?" && DO_BOOT=1
ask "2) webappservice.db: restore the snapshot from the trust step and clear kit app rows?" && DO_DB=1
ask "3) Kit-installed apps: uninstall StremioK01, Tzn24MedPl and InetSpd001 (their app settings are lost)?" && DO_APPS=1
ask "4) Debloat: resume save_error_log, stop/remove the debloat watcher (removed bloat apps won't be restored)?" && DO_DEBL=1
ask "5) Firstscreen popups: restore the original files (the boot popups come back)?" && DO_FS=1
ask "6) Trust store + CA update: unmount, restore the OS CA bundle, remove added CApath links and /opt/certfix (kept while the boot hook is installed)?" && DO_TRUST=1
ask "7) Apps panel: restore the original panel files (the panel bug comes back)?" && DO_PANEL=1
ask "8) Terms & Conditions: restore the HDC database + vconf from backup (only if the kit created backups)?" && DO_TC=1
ask "9) Delete kit leftovers /opt/certfix and /opt/backup/tv-root-kit at the end (all backups lost)?" && DO_DEL=1

# Reverse order of the install steps. Each stage verifies the current state and skips if unsure.
if [ "$DO_BOOT" = 1 ]; then  say "Undo boot hook";              run_stage "$PAYLOAD/stages/23-undo-boothook.sh" "boot hook"; fi
if [ "$DO_DB" = 1 ]; then    say "Restore webappservice.db";    run_stage "$PAYLOAD/stages/25-undo-webappservice-db.sh" "webappservice.db"; fi
if [ "$DO_APPS" = 1 ]; then  say "Uninstall kit apps";          run_stage "$PAYLOAD/stages/24-undo-optional-apps.sh" "apps"; fi
if [ "$DO_DEBL" = 1 ]; then  say "Resume save_error_log";       run_stage "$PAYLOAD/stages/19-undo-debloat.sh" "debloat"; fi
if [ "$DO_FS" = 1 ]; then    say "Restore firstscreen files";   run_stage "$PAYLOAD/stages/22-undo-firstscreen.sh" "firstscreen"; fi
# the kit bundle is the reference that stages 21 and 26 check the CA backup against
if [ "$DO_TRUST$DO_DEL" != 00 ]; then push_tv "$PAYLOAD/certfix/ca-certificate.crt" /tmp/kit-ca-certificate.crt || true; fi
if [ "$DO_TRUST" = 1 ]; then say "Remove trust store + CA";     run_stage "$PAYLOAD/stages/21-undo-trust.sh" "trust"; fi
if [ "$DO_PANEL" = 1 ]; then say "Restore Apps panel files";    run_stage "$PAYLOAD/stages/20-undo-apps-panel.sh" "panel"; fi
if [ "$DO_TC" = 1 ]; then    say "Restore T&C database + vconf"; run_stage "$PAYLOAD/stages/18-undo-tc.sh" "T&C"; fi
if [ "$DO_DEL" = 1 ]; then
  say "Delete kit leftovers"
  if [ -n "$FAILED" ]; then # a failed restore still needs the backups
    wr "Skipped: a restore failed, so the backups in /opt/backup/tv-root-kit were kept. Run the undo again."
    failed "delete kit"
  else
    run_stage "$PAYLOAD/stages/26-undo-delete-kit.sh" "delete kit"
  fi
fi

say "Current state (read-only)"
rk_run "$PAYLOAD/stages/08-verify.sh" || failed "verification"

say "Cleanup (TV temp files)"
rk_run "$PAYLOAD/stages/09-cleanup.sh" || failed "cleanup (TV temp files)"

if [ -z "$FAILED" ]; then say "Done."; else say "Finished with errors."; fi
cat <<'EOT'
  - Restored files come from /opt/backup/tv-root-kit/ (on the TV).
  - Unplug the TV from the mains, wait 10 seconds and plug it in, so services reload the restored files.
    Standby (KEY_POWER) is not enough.
  - Undoing a fix brings its original TV problem back (T&C screen / Apps panel / boot popups). You
    can re-run install.sh at any time.
EOT
if [ -n "$FAILED" ]; then
  printf '\n%sThese steps failed:%s\n%s' "$C_R" "$C_0" "$FAILED"
  exit 1
fi
exit 0
