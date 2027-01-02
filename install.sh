#!/usr/bin/env bash
# reclaim-tizen24-tv / install.sh
# Root + patches + optional apps for Samsung UE32K5502 (Tizen 2.4, 16_HAWKM_FHD, software version 1260 / T-HKMFKDEUC-1260.1)
# Tested ONLY on: UE32K5502AKXXH / 16_HAWKM_FHD / T-HKMFKDEUC-1260.1 (see README.md)
# Every patch is optional and applied only after you answer the question about it.
set -uo pipefail

KIT="$(cd "$(dirname "$0")" && pwd)"
PAYLOAD="$KIT/payload"
TMP="${TMPDIR:-/tmp}/reclaim-tizen24-tv.$$"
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
SDB=""; SERIAL=""; DEV_IP=""; API=""; TIZEN=""; SIGNED_WGT=""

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
  wr "sdb comes with the Tizen Studio CLI (web-cli, ~280 MB); the kit uses only the sdb binary from it"
  wr "(signing is done by the kit's own script, no Tizen Studio needed). Or set SDB_BIN=/path/to/sdb."
  if ask "Download the Tizen Studio CLI to get sdb from $(tizen_webcli_url 2>/dev/null) ?"; then
    install_tizen_webcli
  fi
  for c in "$HOME/tizen-studio/tools/sdb" "$HOME/tizen-studio/tools/ide/bin/sdb"; do [ -x "$c" ] && SDB="$c"; done
  [ -n "$SDB" ] || die "sdb is required. Put sdb in PATH / ~/tizen-studio, download the Tizen Studio CLI (for sdb only) or set SDB_BIN=/path/to/sdb."
  ok "sdb installed: $SDB"
}

ensure_basic_tools() {
  command -v curl >/dev/null 2>&1 || {
    if ask "curl is missing. Try to install it?"; then
      case "$OS" in
        Darwin) die "Run 'xcode-select --install' then re-run the script." ;;
        Linux) sudo apt-get update && sudo apt-get install -y curl || die "apt-get install curl failed" ;;
      esac
    else die "curl is required"; fi
  }
}

ensure_python3() {
  command -v python3 >/dev/null 2>&1 && return 0
  wr "python3 is missing (needed for the sdb relay and the signer patch)."
  if ask "Try to install python3?"; then
    case "$OS" in
      Darwin) if command -v brew >/dev/null 2>&1; then brew install python || wr "brew install python failed"; else die "Install python3 (xcode-select --install or https://www.python.org/downloads/)"; fi ;;
      Linux) sudo apt-get update && sudo apt-get install -y python3 || die "apt-get install python3 failed" ;;
    esac
  fi
  command -v python3 >/dev/null 2>&1 || die "python3 is required"
}

sha256of() {
  if command -v shasum >/dev/null 2>&1; then shasum -a 256 "$1" | awk '{print $1}'
  elif command -v sha256sum >/dev/null 2>&1; then sha256sum "$1" | awk '{print $1}'
  else openssl dgst -sha256 "$1" | sed 's/.*= //'; fi
}

sign_wgt() { # $1 = unsigned wgt path; sets SIGNED_WGT
  local src="$1" out="$TMP/signed.wgt"
  SIGNED_WGT=""
  if ! command -v python3 >/dev/null 2>&1; then ensure_python3; fi
  rm -f "$out"
  python3 "$KIT/tools/sign-wgt.py" --wgt "$src" --out "$out" || { wr "signing failed"; return 1; }
  [ -s "$out" ] || { wr "signing produced no file"; return 1; }
  SIGNED_WGT="$out"
}

jget() { # $1=field in device(/api/v2)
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

primary_ip() { # best guess for this computer's LAN IPv4 address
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

# ---------- sdb root bridge (bash script file -> sourced via bash -c -> no UEP check on file) ----------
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

push_tv() { # $1 local $2 remote
  sdbt "$T_PUSH" "push $2" -s "$SERIAL" push "$1" "$2" >/dev/null 2>&1 || { wr "sdb push failed: $1 -> $2"; return 1; }
}

rk_run() { # $1 = local stage script; prints RKIT_BEGIN..RKIT_RC; returns TV exit code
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

# ---------- optional apps: pinned upstream releases (no binaries stored in this repo) ----------
APP_STREMIOK_NAME="StremioK (Stremio client)"
# StremioK: Kepler75/StremioK v2.5.1 @ 81fc1b585972e2d6d106799e7e4dd92e419bed71 (bundle community-1341)
APP_STREMIOK_URL="https://github.com/Apps2Samsung/tizen-community-packages/releases/download/community-1341/StremioK.wgt"
APP_STREMIOK_SHA="0c65585d4f33c24c2ab3d86f070b62373aad2cd0642b13430a52767653c618d2"
APP_STREMIOK_SQL="ws_StremioK01.sql"; APP_STREMIOK_STAGE="10-app-StremioK01.sh"
APP_STREMIOK_VER="2.5.1"
APP_MEDIA_NAME="Tizen 2.4 Media Player (local/USB player)"
# Tizen 2.4 Media Player: numbereleven-a/Tizen2.4-Media-Player v1.0 @ 7a3ae64cb15b7ca12f9136cfa78637fa2680eca9 (bundle community-1314)
APP_MEDIA_URL="https://github.com/Apps2Samsung/tizen-community-packages/releases/download/community-1314/Tizen24MediaPlayer.wgt"
APP_MEDIA_SHA="38998474261ed63ef1aee7176fca261c25487bab1afdea2914bb0ec3edceee4b"
APP_MEDIA_SQL="ws_Tzn24MedPl.sql"; APP_MEDIA_STAGE="11-app-Tzn24MedPl.sh"
APP_MEDIA_VER="1.0"
APP_INET_NAME="inet-speed (internet speed / DNS test)"
# inet-speed: numbereleven-a/inet-speed-old-tizen v1.2.0 @ dffa6499ee823f3e30fc2c6ee5b5d1551e964b25 (bundle community-1266)
APP_INET_URL="https://github.com/Apps2Samsung/tizen-community-packages/releases/download/community-1266/inet-speed-old-tizen.wgt"
APP_INET_SHA="4a39687fcf57f417e3e259d41f5975b09e16102346f26ef173015a2c16d1e463"
APP_INET_SQL="ws_InetSpd001.sql"; APP_INET_STAGE="12-app-InetSpd001.sh"
APP_INET_VER="1.2.0"

check_installed() { # $1 label, $2 stage, $3 pinned version. Returns 0 install, 2 skip, 1 failed
  local out ver
  cat "$PAYLOAD/stages/$2" "$PAYLOAD/stages/app-version.sh" > "$TMP/app-ver.sh" || return 1
  out="$(rk_run "$TMP/app-ver.sh")" || return 1
  ver="$(printf '%s\n' "$out" | sed -n 's/^KIT_APPVER=//p' | tail -n 1)"
  case "$ver" in
    absent|"$3") return 0 ;;
    "") return 1 ;;
    unknown) wr "$1 is already on the TV, but its version could not be read. This kit installs version $3." ;;
    *) wr "$1 version $ver is on the TV. This kit installs version $3." ;;
  esac
  ask "Replace the installed app?" && return 0
  return 2
}

install_app() { # $1 label, $2 url, $3 sha256, $4 sql, $5 stage, $6 version
  local label="$1" url="$2" sha="$3" sql="$4" stg="$5" ver="$6" dl got rc=0
  say "App: $label"
  check_installed "$label" "$stg" "$ver" || rc=$?
  case "$rc" in
    0) ;;
    2) wr "$label skipped: the installed app is left as it is"; return 0 ;;
    *) wr "could not read the installed version of $label - not installed"; return 1 ;;
  esac
  dl="$TMP/app.wgt"
  rm -f "$dl"
  wr "Downloading the upstream package (pinned release URL)..."
  curl -L --fail -sS -o "$dl" "$url" || { wr "download failed: $url"; return 1; }
  got="$(sha256of "$dl")"
  if [ "$got" != "$sha" ]; then wr "SHA-256 mismatch for $label (got $got, expected $sha) - NOT installing"; return 1; fi
  ok "upstream package downloaded, sha256 verified"
  wr "The upstream package is unsigned; signing it locally with the kit's certificate (SHA-256)..."
  sign_wgt "$dl" || { wr "signing failed for $label - not installed"; return 1; }
  ok "signed: $(basename "$SIGNED_WGT")"
  push_tv "$SIGNED_WGT" /tmp/kit-app.wgt || return 1
  push_tv "$PAYLOAD/sql/$sql" /tmp/kit-app.sql || return 1
  # one self-contained stage script on the TV: PKG/APPID line + shared install body
  cat "$PAYLOAD/stages/$stg" "$PAYLOAD/stages/app-install-common.sh" > "$TMP/app-stage.sh" || return 1
  rk_run "$TMP/app-stage.sh"
}

# ================= MAIN =================
printf '%s\n' "=============================================================="
printf '%s\n' " reclaim-tizen24-tv — Samsung UE32K5502 (Tizen 2.4, 16_HAWKM_FHD)"
printf '%s\n' " tested on: UE32K5502AKXXH / software version 1260 (T-HKMFKDEUC-1260.1)"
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

ensure_basic_tools
ensure_sdb

say "1. Checking TV at http://$TV_IP:8001/api/v2/"
API="$(curl -s -m 6 "http://$TV_IP:8001/api/v2/" || true)"
[ -n "$API" ] || die "No response from http://$TV_IP:8001/api/v2/ - is the TV on? same network? correct IP?"
ok "TV API reachable"
MODEL="$(jget model)"; MODNAME="$(jget modelName)"; DEVMODE="$(jget developerMode)"; DEV_IP="$(jget developerIP)"; CC="$(jget countryCode)"
say "TV: modelName=$MODNAME model=$MODEL country=$CC developerMode=$DEVMODE developerIP=$DEV_IP"
case "$DEV_IP" in *[!0-9.]*) wr "the developerIP from the TV has unexpected characters; it is not used"; DEV_IP="" ;; esac
if [ "$MODEL" != "16_HAWKM_FHD" ]; then
  wr "WARNING: untested model/firmware: $MODEL (the kit was tested only on UE32K5502 / 16_HAWKM_FHD / T-HKMFKDEUC-1260.1)."
  wr "Each step verifies the TV's files first (MD5) and skips itself when they differ, so nothing is overwritten blindly."
  ask "Continue anyway with this untested model?" || die "Aborted (untested model)"
fi
if [ "$DEVMODE" != "1" ]; then
  cat <<'EOT'
  Developer Mode is OFF on the TV. Two ways to enable it (README.md section 3 has details):
    A) Service menu (Hyper UART) - how the test TV was enabled, works even if Apps is blocked:
       - TV in standby, remote: INFO -> MENU -> MUTE -> POWER (alt: MUTE -> 1 -> 8 -> 2 -> POWER)
       - Control -> Sub Option -> Hyper UART = AT-HUB 1 (our TV; the TV stores HyperUART number 6
         -> developerIP 192.168.250.6). Other Hyper UART choices (numbers 1..10) are expected to
         work the same way; only AT-HUB 1 was tested (stored number 6)
       - the TV then sets developerIP 192.168.250.<N or 6> and starts sdbd; give this computer
         that address (e.g. 192.168.250.6), add the router static route for 192.168.250.0/24,
         and run this script again
    B) Standard: Apps -> press 1-2-3-4-5 -> Developer Mode ON -> Host PC IP = this computer -> unplug the TV from the mains and plug it in again
EOT
  die "developerMode != 1"
fi
ok "developerMode=1"

say "2. Connecting sdb"
if sdbt "$T_SHORT" "sdb connect" connect "$TV_IP:26101" 2>&1 | grep -qE "connected to|already connected"; then
  SERIAL="$TV_IP:26101"
fi
HAS_DEV_IP=0
if [ -z "$SERIAL" ]; then
  # Also accept a relay the user already started on 127.0.0.1:26199 (e.g. on another machine).
  if try_relay; then SERIAL="127.0.0.1:26199"; fi
fi
if [ -z "$SERIAL" ]; then
  wr "direct connection failed (TV only accepts connections from Host PC IP = $DEV_IP)"
  if ! command -v python3 >/dev/null 2>&1; then ensure_python3; fi
  if [ -n "$DEV_IP" ] && ! local_ips | grep -qx "$DEV_IP"; then
    wr "This computer does not have the address $DEV_IP yet (the TV expects it as the source address)."
    if ask "Add $DEV_IP to this computer now? (one-time, uses sudo to add an IP alias; the kit itself does not run as root)"; then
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
    wr "The TV answers to $DEV_IP through its default gateway (the router). Add a static route on the router:"
    wr "  destination 192.168.250.0/24 (or $DEV_IP/32) -> gateway = $PC_IP (this computer)"
  else
    wr "The TV expects connections whose source address equals developerIP=$DEV_IP; this computer does not have that address."
    wr "Add it: macOS: sudo ifconfig <iface> alias $DEV_IP 255.255.255.0  |  Linux: sudo ip addr add $DEV_IP/24 dev <iface>"
    wr "and add a static route on the router: 192.168.250.0/24 (or $DEV_IP/32) -> $PC_IP (this computer)."
    wr "(Or use the standard Developer Mode path: Host PC IP = $PC_IP, no alias/route needed.)"
  fi
  die "Cannot connect via sdb. Set Developer Mode -> Host PC IP = $PC_IP (or any local IP: $(local_ips | tr '\n' ' ')), unplug the TV from the mains and plug it in again, or check port 26101."
fi
ok "sdb serial: $SERIAL"

say "3. Root shell"
make_runner
push_tv "$RK_AWK" /tmp/rkit-run.awk || die "push rkit-run.awk failed"
out="$(rk_run "$PAYLOAD/stages/00-id.sh")" || true
printf '%s\n' "$out"
printf '%s\n' "$out" | grep -q "uid=0(root)" || die "No root via bridge (id != uid=0)"
ok "root shell (uid=0) via vd_appinstall bridge"

# ---------- ask BEFORE anything is patched ----------
say "4. What should be patched? (answer y only for the problems you actually see on the TV)"
DO_TC=0; DO_PANEL=0; DO_TRUST=0; DO_FS=0; DO_BOOT=0; DO_DEBL=0; DO_EXTDEBL=0
DO_STREMIOK=0; DO_MEDIA=0; DO_INET=0
ask "Terms & Conditions: is the TV stuck on the Terms & Conditions screen (error 2014506-1)? Patch the T&C database?" && DO_TC=1
ask "Apps panel: does it stay on loading / show no apps / remote keys do nothing? Patch the Apps panel?" && DO_PANEL=1
ask "Certificate errors: installing apps fails with 'invalid certification' or 118/120, or apps fail HTTPS? Apply the certificate trust store + CA update?" && DO_TRUST=1
ask "Startup popups: do one or two 'cannot connect to Samsung' popups appear at boot? Suppress them?" && DO_FS=1
ask "Install $APP_STREMIOK_NAME? (downloads the upstream package, verifies sha256, re-signs it locally and installs it)" && DO_STREMIOK=1
ask "Install $APP_MEDIA_NAME? (downloads the upstream package, verifies sha256, re-signs it locally and installs it)" && DO_MEDIA=1
ask "Install $APP_INET_NAME? (downloads the upstream package, verifies sha256, re-signs it locally and installs it)" && DO_INET=1
if [ "$DO_STREMIOK" = 1 ] || [ "$DO_MEDIA" = 1 ] || [ "$DO_INET" = 1 ]; then
  if [ "$DO_TRUST" != 1 ]; then
    wr "Installing apps needs the certificate trust fix: it adds the kit's own root certificate to the TV (the apps are signed locally with it)."
    if ask "Apply the certificate trust store + CA update now (required for apps)?"; then
      DO_TRUST=1
    else
      wr "apps skipped: they need the certificate trust fix"
      DO_STREMIOK=0; DO_MEDIA=0; DO_INET=0
    fi
  fi
fi
ask "Extended debloat watcher: also stop telemetry/auto-update/logging services and drop the YouTube/Netflix boot preloads (~250 MB RAM; runs ~170 s each boot; needs the boot hook)?" && DO_EXTDEBL=1
if [ "$DO_TRUST" = 1 ] || [ "$DO_FS" = 1 ] || [ "$DO_EXTDEBL" = 1 ]; then
  ask "Keep those fixes after every reboot (boot hook in /opt/etc/parseinfo.sh)?" && DO_BOOT=1
fi
if [ "$DO_EXTDEBL" = 1 ] && [ "$DO_BOOT" != 1 ]; then
  wr "Extended debloat will run once now; choose the boot hook when re-running to keep it active after reboot."
fi
ask "Debloat & cleanup / speedup: remove the leftover FreeMyTVio test app (if any) and stop the save_error_log CPU hog?" && DO_DEBL=1

COUNTRY=""
if [ "$DO_TC" = 1 ]; then
  say "5. Country for Terms & Conditions"
  printf 'TV country code (from /api/v2): %s\n' "${CC:-unknown}"
  printf 'ISO alpha-2 country code for Terms & Conditions / region [%s]: ' "${CC:-RO}"
  read -r COUNTRY_IN || true
  COUNTRY="${COUNTRY_IN:-${CC:-RO}}"
  # grep takes each line of a value as its own pattern: refuse anything but two letters first
  case "$COUNTRY" in [A-Z][A-Z]) ;; *) die "Invalid ISO country code: $COUNTRY" ;; esac
  grep -qxF "$COUNTRY" "$PAYLOAD/iso-codes.txt" || die "Invalid ISO country code: $COUNTRY"
  ok "country: $COUNTRY"
fi

NEED_PAYLOAD=0
if [ "$DO_TC" = 1 ] || [ "$DO_PANEL" = 1 ] || [ "$DO_TRUST" = 1 ] || [ "$DO_FS" = 1 ] || [ "$DO_BOOT" = 1 ] || [ "$DO_EXTDEBL" = 1 ] || [ "$DO_STREMIOK" = 1 ] || [ "$DO_MEDIA" = 1 ] || [ "$DO_INET" = 1 ]; then NEED_PAYLOAD=1; fi
if [ "$NEED_PAYLOAD" = 1 ]; then
  say "6. Uploading payload to the TV"
  TAR_OPTS=(--exclude=.DS_Store --exclude='._*')
  [ "$OS" = "Darwin" ] && TAR_OPTS+=(--no-xattrs)
  COPYFILE_DISABLE=1 tar "${TAR_OPTS[@]}" -czf "$TMP/payload.tgz" -C "$PAYLOAD" . || die "tar payload failed"
  push_tv "$TMP/payload.tgz" /tmp/kit-payload.tgz || die "push payload failed"
  run_stage "$PAYLOAD/stages/01-extract.sh" "payload extract" || die "payload extract failed on the TV; nothing was patched"
  # the TV runs kit-params.sh as shell code: only plain model names go into it
  case "$MODEL" in
    ''|*[!A-Za-z0-9_.-]*) wr "the model name from the TV has unexpected characters; the TV's own value is used"; MODEL="" ;;
  esac
  printf 'COUNTRY=%s\nMODEL=%s\n' "$COUNTRY" "$MODEL" > "$TMP/kit-params.sh"
  push_tv "$TMP/kit-params.sh" /tmp/kit-params.sh || die "push params failed"
fi

if [ "$DO_TC" = 1 ]; then say "7. Terms & Conditions (HDC DB + vconf)"; run_stage "$PAYLOAD/stages/02-tc.sh" "T&C"; fi
if [ "$DO_PANEL" = 1 ]; then say "8. Apps panel patch"; run_stage "$PAYLOAD/stages/03-panel.sh" "panel patch"; fi
if [ "$DO_TRUST" = 1 ]; then say "9. Certificate trust store + CA update (OS + browser CA bundles, add-only)"; run_stage "$PAYLOAD/stages/04-trust.sh" "trust store + CA"; fi
if [ "$DO_FS" = 1 ]; then say "10. Startup popup suppression"; run_stage "$PAYLOAD/stages/05-firstscreen.sh" "firstscreen popups"; fi
if [ "$DO_BOOT" = 1 ]; then say "11. Boot hook (persist after reboot)"; run_stage "$PAYLOAD/stages/06-boothook.sh" "boot hook"; fi

if [ "$DO_STREMIOK" = 1 ]; then install_app "$APP_STREMIOK_NAME" "$APP_STREMIOK_URL" "$APP_STREMIOK_SHA" "$APP_STREMIOK_SQL" "$APP_STREMIOK_STAGE" "$APP_STREMIOK_VER" || failed "app: $APP_STREMIOK_NAME"; fi
if [ "$DO_MEDIA" = 1 ]; then install_app "$APP_MEDIA_NAME" "$APP_MEDIA_URL" "$APP_MEDIA_SHA" "$APP_MEDIA_SQL" "$APP_MEDIA_STAGE" "$APP_MEDIA_VER" || failed "app: $APP_MEDIA_NAME"; fi
if [ "$DO_INET" = 1 ]; then install_app "$APP_INET_NAME" "$APP_INET_URL" "$APP_INET_SHA" "$APP_INET_SQL" "$APP_INET_STAGE" "$APP_INET_VER" || failed "app: $APP_INET_NAME"; fi

if [ "$DO_DEBL" = 1 ]; then say "12. Debloat & speedup"; run_stage "$PAYLOAD/stages/07-debloat.sh" "debloat"; fi
if [ "$DO_EXTDEBL" = 1 ]; then say "12b. Extended debloat watcher"; run_stage "$PAYLOAD/stages/07b-debloat-extended.sh" "extended debloat"; fi

say "Final verification (read-only)"
rk_run "$PAYLOAD/stages/08-verify.sh" || failed "verification"

say "Cleanup (TV temp files)"
rk_run "$PAYLOAD/stages/09-cleanup.sh" || failed "cleanup (TV temp files)"

if [ -z "$FAILED" ]; then say "Done."; else say "Finished with errors."; fi
cat <<'EOT'
  - The TV can stay with Developer Mode ON (needed for sdb/root).
  - On every boot (if the boot hook was installed), boot-fix.sh (via /opt/etc/parseinfo.sh)
    re-applies the mounts, deletes the journals, stops save_error_log and starts the debloat
    watcher if installed.
  - To restart the TV (the boot hook runs again), unplug it from the mains, wait 10 seconds and plug
    it in. The remote power key (KEY_POWER) only switches standby on and off. `systemctl reboot`
    turns the TV off and it does not start again by itself.
  - Backup/restore of modified files: /opt/backup/tv-root-kit/ (on the TV). Details: README.md
  - To undo: run ./undo.sh (macOS/Linux) or undo.bat (Windows).
EOT
if [ -n "$FAILED" ]; then
  printf '\n%sThese steps failed:%s\n%s' "$C_R" "$C_0" "$FAILED"
  exit 1
fi
exit 0
