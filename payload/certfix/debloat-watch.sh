#!/bin/bash
# /opt/certfix/debloat-watch.sh - bounded boot debloat watcher
# Adapted from morwol/reclaim-tizen24-tv (branch ue55ku6070-fork, extras/ue55ku6070/boot-hook/debloat-watch.sh,
# https://github.com/morwol/reclaim-tizen24-tv), tuned and measured on the UE32K5502 (HAWKM) test TV.
# Started in the background by boot-fix.sh on every boot. Stops telemetry / auto-update / logging
# units and drops the boot-preloaded YouTube + Netflix instances for the first ~170 s, then exits.
PATH=/usr/bin:/bin:/usr/sbin:/sbin:$PATH
export PATH
LOG=/opt/certfix/boot-fix.log
# Frozen list for this firmware. Do NOT add wfd-manager, ScreenMirroring, screen_sharing,
# acm-service, TV Plus or slive-provider here (orphans / network outage risk).
# org.tizen.netflixlowmem is intentionally NOT stopped (Netflix low-memory fallback).
# org.tizen.netflix-app.service is also NOT stopped: on the UE32K5502 stopping it made the
# Netflix preload (GIBBON_MAIN) respawn every ~30 s and one instance was still there after the
# watcher exited. The cgroup-guarded GIBBON_MAIN kill below handles the preload instead.
#
# Ads / telemetry units added after a live /proc + systemctl audit on the UE32K5502:
#   dar-service.service              Dynamic Ad Replacement (After=acr.service, reads samsung.tizen.acr)
#   org.tizen.tv.sp-kpi.service      usage KPI telemetry
#   registertv-service.service       device-registration beacon (telemetry)
#   registerav-service.service       AV-registration beacon (telemetry)
#   global-notif-service.service     fetches promo notices from notice.samsungcloudsolution.com with a
#                                    model/country beacon (ads + telemetry)
#   nsfagentd.service                NSF agent: loader/updater for the native ACR + ad-agent libs
#                                    (empACREngine/empADAgent, /opt/share/lib_{f,s} shared with dar-service)
# All six are Type=simple (or Restart=no) with RequiredBy=none, so a plain `systemctl stop` holds.
# Deliberately NOT added (identified by on-TV binary reverse: strings, unit files, smack rules):
#   csf-content-engine.service       ad/DMP-flavoured content engine, but RequiredBy=org.volt.launchpad.service
#                                    (stopping it breaks the app launcher)
#   org.tizen.tv.automation-service.service (ExecStart=/usr/bin/TIFADaemon)  NOT an advertising-ID daemon:
#                                    its strings are factory / HDMI-CEC / IR-blaster / automation test code,
#                                    so stopping it risks CEC and IR; left running
#   org.tizen.smarthome.service      SmartThings, intentionally kept
UNITS="swu-auto-upgrade.timer swu-auto-upgrade.service swu-verifier-tv.timer swu-verifier-tv.service swu-service.service acr.service org.tizen.acr-service-app.service media-analytics-service.service contents-analysis-service.service canalysis.service adagentd.service nagsam-daemon.service clogger.service connman-logger.service emergency-log-transmitter.service sfpmd.service dar-service.service org.tizen.tv.sp-kpi.service registertv-service.service registerav-service.service global-notif-service.service nsfagentd.service"

if [ -w /sys/fs/cgroup/systemd/cgroup.procs ]; then
  echo $$ > /sys/fs/cgroup/systemd/cgroup.procs 2>/dev/null
fi

is_preload() {
  case "$(cat "/proc/$1/cgroup" 2>/dev/null)" in
    *"/background"*|*"/BOOTBOOSTER"*) return 0 ;;
  esac
  return 1
}

echo "debloat-watch start $(date) md5=$(md5sum /opt/certfix/debloat-watch.sh 2>/dev/null | cut -d' ' -f1)" >> "$LOG"
/bin/sleep 6
i=0
while [ $i -lt 55 ]; do
  /bin/systemctl stop --no-block $UNITS >/dev/null 2>&1

  # Drop the boot-preloaded YouTube instance. User-launched YouTube lives in /foreground and is left alone.
  for p in /proc/[0-9]*; do
    IFS= read -r comm 2>/dev/null < "$p/comm" || continue
    case "$comm" in
      9Ur5IzDKqV.Tize*)
        pid=${p#/proc/}
        if is_preload "$pid"; then
          /usr/bin/wascmd -t 111299001912 >/dev/null 2>&1
          if [ -d "/proc/$pid" ]; then
            kill -9 "$pid" 2>/dev/null
            echo "killed preloaded YouTube pid $pid (pass $i) $(date)" >> "$LOG"
          fi
        fi
        ;;
    esac
  done

  # canalysis-daemon ignores SIGTERM, adagentd hangs in stop-sigterm at boot, clogger can stick deactivating
  for c in /proc/[0-9]*/comm; do
    IFS= read -r comm 2>/dev/null < "$c" || continue
    case "$comm" in
      canalysis*|adagentd|clogger*|sfpmd)
        p=${c#/proc/}; p=${p%/comm}
        kill -9 "$p" 2>/dev/null
        ;;
      GIBBON_MAIN)
        p=${c#/proc/}; p=${p%/comm}
        cmd="$(/usr/bin/tr '\0' ' ' < "/proc/$p/cmdline" 2>/dev/null)"
        if is_preload "$p" || [ "${cmd#*netflix-app*--suspend}" != "$cmd" ]; then
          kill -9 "$p" 2>/dev/null
          echo "killed preloaded Netflix pid $p (pass $i) $(date)" >> "$LOG"
        fi
        ;;
    esac
  done
  i=$((i + 1))
  if [ $i -eq 1 ] || [ $i -eq 20 ] || [ $i -eq 55 ]; then
    echo "debloat-watch pass $i $(date) mem_avail=$(awk '/MemAvailable/{print $2}' /proc/meminfo)" >> "$LOG"
  fi
  /bin/sleep 3
done
{
  echo "debloat-watch done $(date)"
  for u in $UNITS; do printf '%s=%s ' "$u" "$(/bin/systemctl is-active "$u" 2>&1)"; done
  echo
} >> "$LOG"
exit 0
