# reclaim-tizen24-tv

**A rescue kit for a 2016 Samsung smart TV that Samsung stopped supporting.** Tested on the
**UE32K5502AKXXH** (Tizen 2.4). The kit restores the parts of Smart Hub that still can be restored:
Terms & Conditions, the Apps panel, the local app list and sideloading. It also installs a few
apps that still work on this hardware.

> **Research disclaimer — read this first.**
> This repository is a **research exercise** on how a locked-down TV can be revived.
> It comes with **no guarantee of any kind**. Running the scripts can **brick or break your TV**
> (wrong firmware, wrong model, interrupted install, firmware update, anything). You run them
> **at your own risk** and at your own responsibility. The authors are **not liable** for any
> damage, data loss, lost warranty or anything else that follows from using this repository.
> Do not run it unless you understand what it does. Tested on exactly one TV model and firmware.
> Do not treat this as a product, a service, or a supported path.

## Quick start

1. **Enable Developer Mode on the TV.** Either Hyper UART = **AT-HUB 1** from the service menu
   (the way our test TV was enabled, see *Requirements on the TV*, step 3a), or Apps → `12345`
   with Host PC IP set to your computer (step 3b).
2. **Run the installer** from the repository folder: `./install.sh` on macOS / Linux, or
   `install.bat` on Windows (tested on Windows 11 Pro).
3. **Answer the prompts:** your computer's IP (Host PC IP), the TV's IP, the country code for the
   Terms & Conditions rows, and one `y/N` per fix or app. Answer `y` only to the problems you see.
4. **To revert** run `./undo.sh` on macOS / Linux or `undo.bat` on Windows: it asks one `y/N` per
   change and restores from the backups in `/opt/backup/tv-root-kit/` (see *Undo / restore*).

The detailed requirements, the step-by-step explanation and the safety notes are in the sections
below, starting with *What this is*.

## The story

In 2016 Samsung sold a lot of Smart TVs on Tizen 2.4, the UE32K5502 among them. The hardware is
fine: the panel, the tuner, the HDMI inputs still work. The "smart" half did not age the same way.

Samsung ended platform support for 2016 and earlier TVs. The app store stopped accepting updates
for these sets years ago, and through 2025 and 2026 several broadcasters and streaming services
withdrew their apps from Tizen 2.4 models. The Terms & Conditions backend that the TV still
calls returns error **2014506-1**, so a factory reset or a fresh setup cannot get past the terms
screen. The Apps panel loads forever or shows an error, because the server that used to feed it
no longer answers for Tizen 2.4.

A fully working smart TV turns into a very poor one: you cannot open Apps, cannot install anything,
cannot even finish the first-run setup of Smart Hub.

We think that once you buy a device, you should be able to keep using it. So this repository exists.

## What this is

A one-command kit that patches what is still patchable on the TV. Every step is optional and asks first.

| | Step | What it does |
|---|---|---|
| ✅ | **Terms & Conditions** | Brings back the T&C acceptance (error `2014506-1`), only when the HDC database has no T&C rows yet — existing rows stay untouched. Inserts the 5 disclaimer rows for the country you pick plus the vconf values. |
| ✅ | **Apps panel** | Fixes the Apps panel so it opens directly on My Apps, with the preinstalled apps visible, working focus and remote keys. |
| ✅ | **Certificate trust** | Adds the trust needed to install self-signed `.wgt` packages on Tizen 2.4: the Tizen Studio roots plus the kit's own root certificates (used to sign the apps locally). |
| ✅ | **CA update (OS + browser)** | Adds the current root certificates to the OS bundle (`ca-certificate.crt`), the CApath directory (`/opt/etc/ssl/certs`) and the web-engine bundle (`ca.pem`) — add-only, the old roots stay. Fixes sites and apps whose TLS chains use newer or rotated roots. |
| ✅ | **Firstscreen popups** | Suppresses the two "Unable to connect to the Samsung server" popups shown at boot. The patched firstscreen JS files are written to the root filesystem (with originals backed up) so they load from the very start of every boot; bind mount + process stop is the fallback if `/` cannot be remounted. |
| ✅ | **Boot hook** | Re-applies the changes at every power-on: mounts, journal cleanup and the `save_error_log` freeze. |
| ✅ | **Optional apps** | Installs StremioK, Tizen 2.4 Media Player and inet-speed: downloaded from their pinned upstream release, SHA-256 checked, signed locally with the kit's certificate, registered in the app list with the TV's own DUID — no app binaries or device data in this repo. |
| ✅ | **Debloat / speedup** | Stops a firmware daemon that burns two CPU cores and clears leftover SQLite journals that block app launches. |
| ✅ | **MD5-verified patches** | Every patch checks the TV's original file MD5 first — a different firmware is skipped with a warning instead of being corrupted. |

## Requirements at a glance

- **TV**: the tested model and firmware — UE32K5502 (`16_HAWKM_FHD`, Tizen 2.4, software version 1260 /
  firmware `T-HKMFKDEUC-1260.1`). Other firmware is refused or skipped patch-by-patch by the MD5 checks.
- **Network**: TV and computer on the same LAN; TV reachable at `http://<TV_IP>:8001/api/v2/` and on
  port `26101` (SDB). With **Hyper UART = AT-HUB 1** (our TV; stored number 6 → developerIP
  `192.168.250.6`): computer alias `192.168.250.6` **and** a router static route `192.168.250.0/24`
  → `<PC_IP>` (this computer's LAN IP) — see step 3a.
- **Developer Mode ON** on the TV (step 3a Hyper UART or 3b Apps `12345`).
- **Smart Security / real-time scanner OFF** on the TV (step 2).
- **Computer**: `bash` + `curl` (macOS / Linux — both tested; Windows: `cmd` + `curl.exe` + `tar.exe` — tested on Windows 11 Pro);
  `sdb` (any sdb; if missing the kit only offers the Tizen Studio CLI download to get `sdb`);
  **Python 3** — the kit ships two Python scripts (`tools/relay.py` for the sdb relay and
  `tools/sign-wgt.py` for signing apps); standard library only, no extra modules. No Tizen Studio
  needed for signing.
- **Optional apps**: need the certificate trust step (the installer offers it automatically).

Full details are in *Requirements on the TV* and *Requirements on the computer* below.

## Tested configuration

| | |
|---|---|
| TV | **Samsung UE32K5502AKXXH** (UE32K5502, 2016, 32", 1920×1080) |
| Platform | `16_HAWKM_FHD` |
| Firmware | **T-HKMFKDEUC-1260.1** (software version **1260**; build `rel-tztv-2.4-trunk2016-hawk-m-fhd_20220615.1`, 2022-06-14) |
| Tizen | 2.4 |
| **Tested operating systems** | **macOS** (Apple Silicon + Rosetta, sdb from Tizen Studio CLI 6.1, 2026-12-27), **Windows 11 Pro** (`install.bat` + `undo.bat` in a Windows 11 VM, sdb 4.2.36, Python 3.12 embeddable, 2026-12-28) and **Linux** (`install.sh` + `undo.sh` in a Debian 12 x86_64 container, sdb 4.2.36, 2026-12-28) |
| Cold-reboot testing | `install` + `undo` on macOS, Linux and Windows, each followed by a physical TV power cycle and post-boot verification (API, boot hook log, mounts, files, apps) — 2026-12-28 |

**Any other model, firmware version or Tizen version is untested.** The kit still runs on another
model if you confirm it: it shows a warning for the untested model and continues only when you
answer `y` (or `N` to abort). Every step is then checked against the tested firmware before it
touches anything — if a file MD5, database schema or target path differs, that step skips itself
with a warning instead of being applied, so an unknown firmware only loses the steps it does not
match, nothing is overwritten blindly:
- Terms & Conditions: HDC table schema must match; if it does not, neither the DB nor vconf is touched
- Apps panel: original `app.js`/`distribution.min.js` MD5 must match; `widgetinfo` is updated only then
- Trust store: `fingerprint_list.xml` MD5 must match (original/previous/new); otherwise no Tizen roots are mounted
- CA updates: each store (`ca-certificate.crt`, `ca.pem`, CApath dir) is checked separately and skipped if it differs / is absent
- Firstscreen popups, boot hook, app installs: MD5 / SHA-256 guards as listed below
- Cleanup removes only the kit's own temporary paths; backups stay in one directory (`/opt/backup/tv-root-kit/`)

## Requirements on the TV (minimum)

1. **TV on, on the same network as your computer**, with a known IP address. Cable is recommended;
   Wi-Fi works as well. Example: `192.168.1.100`.
2. **Turn OFF Smart Security / the real-time scanner from the TV menu.** On our set:
   `Settings → General → System Manager → Smart Security` → **OFF** (on some models: `Settings → Security`).
   Smart Security Monitor blocked installations and killed the script during testing. Leave it off
   while installing and afterwards.
3. **Developer Mode ON** (needed to open the SDB port 26101). There are two ways:

   **a) The way our test TV was enabled: Hyper UART, from the service (factory) menu.**
   This is a different key combination from the usual Apps `12345` flow, and it is not the standard
   user path:
   - Put the TV in **standby**. On the physical remote press, in order:
     **INFO → MENU → MUTE → POWER** (the sequence that worked on our UE32K5502; on some Samsung
     remotes the alternative is **MUTE → 1 → 8 → 2 → POWER**). The TV turns on into the service menu.
   - Navigate to **Control → Sub Option → Hyper UART** and pick **AT-HUB 1** (how it appears in the
     menu; that is what we used on our TV). The TV stores **HyperUART number 6**
     (`/opt/etc/HyperUART_IP_Addr` on the TV shows `6`) → `developerIP = 192.168.250.6`. The other
     Hyper UART choices are expected to work the same way (the firmware maps them to the same subnet);
     only AT-HUB 1 was tested.
   - That is enough: the TV runs `/etc/HyperUART/huart0_ipsetting.sh` and
     `/etc/HyperUART/sdbd_start.sh`, which
     - bring up `huart0` at `192.168.250.250` (stored number 1 or 6), `.251` (2 or 7), `.252` (3 or 8),
       `.253` (4 or 9), `.254` (5 or 10);
     - set `db/sdk/develop/mode = 2` and `db/sdk/develop/ip = 192.168.250.<N>` (stored numbers 1–5 map
       to `.1`–`.5`, 6–10 map to `.6`) — the **developerIP** seen at `http://<TV_IP>:8001/api/v2/`;
     - start `sdbd`.

   **Step 1 — give the computer the address `192.168.250.6` (alias)**

   The TV answers SDB on its normal IP (`<TV_IP>:26101`) but only accepts clients whose source address
   equals the developerIP. Add `192.168.250.6` as a second address on the computer's LAN interface
   (`<LAN_IFACE>` = the LAN interface name: macOS `en0`, Linux `eth0`/`wlan0`, Windows `"Ethernet"`/`"Wi-Fi"`):

   - macOS: `sudo ifconfig <LAN_IFACE> alias 192.168.250.6 255.255.255.0`
   - Linux: `sudo ip addr add 192.168.250.6/24 dev <LAN_IFACE>`
   - Windows (Administrator prompt): `netsh interface ipv4 add address "<LAN_IFACE>" 192.168.250.6 255.255.255.0`

   The kit's relay (`tools/relay.py` / `tools/relay.ps1`) then binds its outgoing connection to that
   address. If the alias is missing when the relay is needed, the installer offers to add it for you
   (one `sudo` / Administrator command) — the only step that ever needs elevated rights on the computer.

   **Step 2 — add the static route on the router**

   The TV receives the connection from `192.168.250.6`, an address outside its own subnet, so it sends
   the reply to its default gateway — the router (`<ROUTER_IP>`). The router must know where
   `192.168.250.0/24` lives:

   ```
   Destination network : 192.168.250.0
   Subnet mask         : 255.255.255.0      (or destination 192.168.250.6, mask 255.255.255.255)
   Gateway / Next hop  : <PC_IP>            <- this computer's LAN IP, NOT the router IP
   Interface           : LAN
   ```

   Typical router menu: *Advanced → Static Routing* (or *Network → Routing → Static Route*). Add one
   route. Our test network had exactly this route.

   ```
   TV (<TV_IP>) -- reply to 192.168.250.6 --> router <ROUTER_IP> -- static route 192.168.250.0/24 --> <PC_IP>
   ```

   Without that route the reply never reaches the computer and `sdb connect` fails even with the alias
   set (the kit prints this hint again, with your `<PC_IP>` filled in). If your router has no static
   routing at all, use option (b) instead: Developer Mode with **Host PC IP = `<PC_IP>`** — no alias
   and no route needed.

   - The service menu route also contains the UART options (`RS-232 Jack`, `Ext Link Support`,
     `USB Serial`, `Serial Log`, `Watchdog`, `Hyper UART`, `Hub`). Do **not** change Type, Tuner or
     do a Factory Reset.

   **b) The standard path (documented by Samsung, not what our test TV used):**
   - On the TV: **Apps** → press digits **1-2-3-4-5** on the remote (opens Developer Mode / App
     Settings; on some models: Apps → App Settings → Developer Mode)
   - **Developer Mode: ON**, **Host PC IP** = IP address of the computer running this script
   - **Fully restart the TV** (unplug it for 10 seconds)
   - Verify: `http://<TV_IP>:8001/api/v2/` must contain `"developerMode": "1"`.

   *T&C blocked on first install:* if the Apps screen is stuck on Terms & Conditions (error
   2014506-1), option (b) is out of reach. That is exactly the situation we had: on our TV Developer
   Mode was enabled through the service menu (option a), which does not depend on the Apps screen.

4. *(Optional, not needed by the kit)* **Service menu details** (UART or recovery only):
   - Enter from standby with **INFO → MENU → MUTE → POWER** (see above).
   - Navigate: up/down selects a row, left/right changes a value. Exit: Return/Exit.
   - `Control → Sub Option` (only if you want UART on the USB port): `RS-232 Jack` = **Debug**,
     `EXT Link Support` = **ON**, `USB Serial` = **ON**, `Serial Log` = **OFF**, `Watchdog` = **OFF**.
     While set like this, that USB port no longer works as a USB port. Do **not** touch
     Type / Tuner / Factory Reset.

5. Network ports: TV **8001** (REST/SSAP) and **26101** (SDB).

## Requirements on the computer

**No root needed on the computer.** Run `install.sh` / `install.bat` as your normal user: they only
call `sdb`, `curl`, `tar` and Python. Everything that changes the TV runs as root **on the TV** through
the sdb bridge (`sdbd`). The only thing that ever asks for elevated rights is the optional one-time
`192.168.250.6` IP alias (sudo / Administrator) — the relay itself is an ordinary unprivileged process
bound to that address (port 26199, no privileged port).


- **`sdb`** (the Tizen Smart Development Bridge). It is **not shipped** in this repository and
  **Tizen Studio is not needed for anything else** — apps are signed by the kit's own signer
  (`tools/sign-wgt.py`, pure Python). Any `sdb` works: one in `PATH`, one in `~/tizen-studio`, or
  `SDB_BIN=/path/to/sdb`. If `sdb` is missing, the installer only offers to download the Tizen
  Studio CLI (web-cli, ~280 MB) to get `sdb` for your OS:
  - macOS: `https://download.tizen.org/sdk/Installer/tizen-studio_6.1/web-cli_Tizen_Studio_6.1_macos-64.bin`
  - Linux: `https://download.tizen.org/sdk/Installer/tizen-studio_6.1/web-cli_Tizen_Studio_6.1_ubuntu-64.bin`
  - Windows: `https://download.tizen.org/sdk/Installer/tizen-studio_6.1/web-cli_Tizen_Studio_6.1_windows-64.exe`
- **macOS / Linux**: `bash` and `curl`. **Windows 10/11**: `curl.exe` and `tar.exe` (both built into
  Windows 10 1803 and later) and `powershell.exe`; `install.bat` / `undo.bat` were tested on
  Windows 11 Pro. The shell scripts were tested on macOS and Linux (Debian 12 container).
- **Python 3** — a dependency of the kit's Python scripts:
  - `tools/relay.py` — the sdb relay, needed only when the TV accepts only its configured
    developerIP address and that address belongs to your computer (with Hyper UART = AT-HUB 1 / stored
    number 6 this is `192.168.250.6`; add it to the computer plus the router static route, see step 3a). Windows uses
    `tools/relay.ps1` for the same relay.
  - `tools/sign-wgt.py` — the WGT signer, needed only when you choose to install an app.
  No extra modules are required (standard library only). If `python3` is missing, the installer
  offers to install it before these steps run (macOS: brew; Linux: apt). On Windows, `install.bat`
  uses `python` or `py -3` for the signer.

## How to run

macOS / Linux:

```sh
cd reclaim-tizen24-tv
./install.sh
```

Windows (Command Prompt):

```bat
cd reclaim-tizen24-tv
install.bat
```

Undo / restore:

```sh
./undo.sh                      # macOS / Linux
```
```bat
undo.bat                       # Windows
```

You can preset values through environment variables:

```sh
TV_IP=192.168.1.100 SDB_BIN=/path/to/sdb ./install.sh
```

Windows: `set TV_IP=192.168.1.100` and/or `set SDB_BIN=C:\path\to\sdb.exe` before running `install.bat`.

The script asks for the TV IP, checks the model and `developerMode`, connects with `sdb`, then asks
one `y/N` question per fix and per app (see the table below) and runs only what you answer `y` to. It
prints a read-only verification summary at the end.

The installer is idempotent: running it again on an already patched TV goes through the steps,
re-checks everything and reports OK. If the HDC service keeps its SQLite lock on the T&C database,
`02-tc.sh` falls back to writing a copy and renaming it over `data.db` (restart the TV if Smart Hub
still shows the old T&C state).

## Steps at a glance

The installer asks one `y/N` question per step, in the order below. Answer `y` only to the problems
you see on the TV. A skipped step uploads, downloads and writes nothing. What each step is for is in
*What this is* above.

1. **Terms & Conditions** — asked as "stuck on the T&C screen (error 2014506-1)?". Needs a country code.
   Inserts the 5 disclaimer rows only if `table_home_data_disclaimer_info` is empty, and sets
   `db/comss/modelid`, `db/comss/countrycode` and `db/menu/smart_hub/homedatacontrol/defaultdisclaimeragree`.
2. **Apps panel** — asked as "loads forever / no apps / remote keys do nothing?". Patches
   `/opt/down/panels/apps/src/{app.js,distribution.min.js}` and clears `widgetinfo.is_need_reset`.
3. **Certificate trust + CA** — asked as "invalid certification / 118 / 120, or HTTPS failures?".
   Adds the Tizen Studio roots and the kit's roots (`kit_dev_root.pem`, `kit_partner_root.pem`) with their
   SHA-1 fingerprints to the trust store and `fingerprint_list.xml`, and updates `ca-certificate.crt`,
   the `ca.pem` bind mount and `/opt/etc/ssl/certs`. Add-only. Required for the optional apps.
4. **Startup popups** — asked as "one or two 'cannot connect to Samsung' popups at boot?". Persists the
   patched firstscreen `DAO.js` and `distribution.min.js` on the root filesystem (remount rw, swap via
   rename, remount ro, originals backed up) so firstscreen loads them from the start of every boot; if
   the root filesystem cannot be remounted it falls back to bind mounts and stops the old process.
5. **Optional apps** — one question each for StremioK, Tizen 2.4 Media Player and inet-speed. Needs step 3.
   Downloads the pinned `.wgt`, checks its SHA-256, signs it locally, installs it with `wrt-installer`, and
   registers it in `widgetinfo` with the TV's own DUID.
6. **Boot hook** — asked only if step 3 or 4 was chosen. Replaces `/opt/etc/parseinfo.sh` with an awk wrapper
   that runs `boot-fix.sh` on every boot (re-applies the mounts, deletes stale SQLite journals, stops
   `save_error_log`).
7. **Debloat & speedup** — removes the leftover test app if present and sends `SIGSTOP` to `save_error_log`
   (CPU busy ~76% → ~5% in our measurement).
8. **Final verification** — always runs. Read-only; it changes nothing.
9. **Cleanup** — always runs. Removes the kit's own temporary files from the TV (`/tmp/kit-*`,
   `/tmp/rkit-*`, any leftover patch temp files). It never touches user data or backups you made;
   the kit keeps **one small backup directory** only: `/opt/backup/tv-root-kit/`.

### Running only some steps

Nothing forces a full run. Each step above is a separate question, and only the steps you answer `y`
to are executed — for a `n` nothing is uploaded, downloaded or written. You can re-run
`./install.sh` at any time to add a step you skipped (it is idempotent and MD5-guarded).

Examples:

- **Only Terms & Conditions**: answer `y` only to the T&C question (then pick the country); `n` to
  everything else.
- **Only the Apps panel fix**: `y` only to the Apps panel question.
- **Only debloat / speedup**: `n` to everything except “Debloat & speedup”.
- **Only one app**: answer `y` to that app (and `n` to the others). If you did not choose the trust
  step, the installer asks whether to apply it first (required for apps); say no and the app is skipped.
- **Trust + popups without the boot hook**: `y` to trust and popups, `n` to the boot hook. The trust
  fix lasts until the next power-off (its mounts live in RAM; the CA bundle changes are on `/opt` and
  stay); the popup fix stays because the patched firstscreen files are persisted on the root
  filesystem. You can re-run later to add the hook.
- **Just check an already-patched TV**: answer `n` to every question — only the read-only verification runs.

## What the installer asks and decides

- **Every patch is opt-in.** The installer never applies a fix silently. Before anything is patched it
  asks one question per problem, phrased around the symptom you would see on the TV:
  - *Terms & Conditions: is the TV stuck on the Terms & Conditions screen (error 2014506-1)?*
  - *Apps panel: does it stay on loading / show no apps / remote keys do nothing?*
  - *Certificate errors: installing apps fails with 'invalid certification' or 118/120, or apps fail HTTPS?*
  - *Startup popups: do one or two 'cannot connect to Samsung' popups appear at boot?*
  - *Install StremioK / Tizen 2.4 Media Player / inet-speed?* (one question per app; downloads and
    re-signs only the app you answer yes to)
  - *Keep those fixes after every reboot (boot hook)?* (asked only if a trust or popup fix was chosen)
  - *Debloat & speedup?*
  If you answer no, that step is skipped (nothing is uploaded, downloaded or changed for it). The
  final verification at the end is read-only.
- **Installing apps requires the certificate trust fix.** The apps are downloaded unsigned from
  upstream and signed locally with the kit's own certificate; the TV only accepts them when its trust
  store contains the kit's root certificates. If you pick an app without the trust step, the installer
  asks whether to apply the trust step first, and skips the app if you say no.
- **Country (ISO alpha-2).** After connecting it prints the country code the TV reports and asks for the
  country code to use (default = the TV's current code, e.g. `RO`). The input is validated against the
  ISO 3166-1 alpha-2 list in `payload/iso-codes.txt` (248 codes, read by both `install.sh` and
  `install.bat`). The chosen code is used for the Terms & Conditions rows (`countryCode`) and for
  `db/comss/countrycode`. The TV firmware does not store a single "available countries" file; the
  alpha-2 codes are the ones its vconf accepts.
- **Terms & Conditions are only added when they are missing.** If `table_home_data_disclaimer_info`
  already has rows, the installer prints them and does **not** modify the database.
- **DUID is read from the TV** (`vconftool get db/comss/hwduid`) when an app is registered in
  `widgetinfo`; the SQL templates contain a `__DUID__` placeholder and nothing device-specific is
  kept in the repository.
- **Hyper UART / developerIP is not hardcoded.** The addresses are read from the TV
  (`/api/v2` `developerIP`, plus `/opt/etc/HyperUART_IP_Addr` and `db/sdk/develop/ip` printed by the
  root check). All Hyper UART choices/numbers and their addresses are listed in step 3a above.

## What gets verified before anything is patched

Every patch that overwrites or bind-mounts a TV file checks the current file first against the
tested firmware (MD5 checksums baked into the scripts):

| Patch | Check |
|---|---|
| Apps panel (`/opt/down/panels/apps/src`) | MD5 of `src_original/app.js` and `distribution.min.js`; payload files are checked too. Mismatch → **skipped** with a warning |
| firstscreen popup fix | MD5 of `DAO.js` and `distribution.min.js` (accepts either the original or the already-patched file); mismatch → not persisted and not mounted, boot-fix ignores it |
| `fingerprint_list.xml` + Tizen roots | MD5 of the TV file (original firmware, earlier kit version or current kit version) and of the payload copy; mismatch → neither the Tizen roots nor the fingerprint list are mounted |
| `ca-certificate.crt` (CA bundle) | MD5 must be the tested original (`e9a146d8…`) or already updated (`edb93c9f…`); other firmware → left untouched (backup kept in `/opt/backup/tv-root-kit/`) |
| `/usr/share/cert/ca.pem` (bind mount) | MD5 must be the tested original (`2e8daa7a…`) or already updated (`69ea6a87…`); other firmware → not mounted |
| `/opt/etc/parseinfo.sh` (boot hook) | MD5 must be the known original (or already replaced). Mismatch → boot hook is not installed, everything else continues |
| T&C database | schema of `table_home_data_disclaimer_info` must contain `isAgreementPut` and `countryCode`; mismatch → skipped |
| HDC / apps DB fixes | row counts / already-agreed checks before writing |
| Cleanup (`09-cleanup.sh`) | removes only the kit's own `/tmp` paths; never touches user data or other backups |
| Optional apps | SHA-256 of the downloaded upstream `.wgt` must match the pinned value before anything is signed; `wrt-installer` must report `installation was successful` before the app is registered in the app list; otherwise nothing is registered |

Before changing files the kit keeps **one backup directory** on the TV:
`/opt/backup/tv-root-kit/` (`ca-certificate.crt.orig`, `parseinfo.sh.orig`, `webappservice.db.orig`,
`firstscreen-DAO.js.orig`, `firstscreen-distribution.min.js.orig`).

## How root is obtained

`sdb shell` is blocked on this TV (`closed`) and `sdb root on` does not work. But
`sdb shell '0;vd_appinstall a a;<cmd>'` is accepted: `sdbd` validates only the first token
(`vd_appinstall`, a whitelisted command) and the rest of the line runs in the system shell as
**uid=0(root), SMACK context `sdbd`**.

Scripts on disk are protected by UEP ("file is NOT signed"), so the kit pushes a script and runs it
through `awk -f runner.awk` → `bash -c ". /tmp/rkit-stage.sh"`; sourcing through `-c` is allowed.

**Security:** while Developer Mode is ON and port 26101 is reachable, anybody arriving from the
configured Host PC IP can get root the same way. Turn Developer Mode OFF when you are done with
shell access.

## Reboot

- On this TV `systemctl reboot` may leave the screen black. To turn the TV off and on again, send the
  remote power key (`KEY_POWER`) through the TV API instead (SSAP WebSocket on port 8001, method
  `ms.remote.control`); in standby the TV answers Wake-on-LAN on its Ethernet MAC. The kit's
  `/opt/certfix/boot-fix.sh` also handles the normal boot path.
- After every boot `/opt/certfix/boot-fix.sh` (started from the replaced `/opt/etc/parseinfo.sh` via
  `AT-HUB.service`) re-applies the bind mounts, removes stale SQLite journals and stops
  `save_error_log` again. You do not need to run anything by hand.
- Each mount is created only if the target is not mounted already, and `/opt` is made private before
  mounting, so repeated boots cannot stack or propagate bind mounts.
- `org.volt.firstscreen` starts about 2 seconds into boot, before `AT-HUB.service` runs the hook, so it
  would load the original (unpatched) JavaScript and still show the "Unable to connect to the Samsung
  server" popup. The *Startup popups* step therefore **persists the patched files on the root
  filesystem** (remount rw, swap the two JS files, remount ro, originals backed up in
  `/opt/backup/tv-root-kit/`), so firstscreen loads them from the very start of every boot. If the
  root filesystem cannot be remounted writable, it falls back to the bind mounts and the boot hook
  stops the early firstscreen process so the launcher restarts it with the patched files.
- Check `/opt/certfix/boot-fix.log` on the TV to see the boot hook working.

## What is changed on the TV

- `/opt/usr/apps/org.tizen.homedatacontrol-service/data/data.db`: 5 Terms & Conditions rows
- vconf: `db/comss/modelid`, `db/comss/countrycode`,
  `db/menu/smart_hub/homedatacontrol/defaultdisclaimeragree`
- `/opt/down/panels/apps/src/app.js` and `distribution.min.js` (Apps panel patch; the original stays
  in `/usr/apps/org.volt.apps/src_original`)
- `/opt/dbspace/.webappservice.db`: `widgetinfo.is_need_reset=0`, plus `widgetinfo` rows for
  installed apps
- `/opt/certfix/`: added certificates, `fingerprint_list.xml`, `ca.pem`, `boot-fix.sh`,
  `parseinfo-orig.sh`, `ca/newcerts/`, `firstscreen/` patches, `newcerts-links.txt`, `remount.txt`
- `/opt/share/ca-certificates/ca-certificate.crt` (276 certificates), `/opt/etc/ssl/certs/` (+84
  symlinks), `/usr/share/cert/ca.pem` (335 certificates, bind mount)
- `/usr/share/cert-svc/certs/code-signing/tizen/` and `/usr/share/wrt-engine/fingerprint_list.xml`
  (bind mounts; the old certificates are kept)
- `/usr/apps/org.volt.firstscreen/bin/src_original/{models/DAO.js,distribution.min.js}`: patched in
  place on the root filesystem with popups suppressed (originals in `/opt/backup/tv-root-kit/`);
  `/opt/certfix/firstscreen/` holds the copies used if the fallback bind-mount path is needed
- `/opt/etc/parseinfo.sh`: replaced by an `awk` wrapper; original saved in
  `/opt/backup/tv-root-kit/parseinfo.sh.orig`
- temporary files in `/tmp` are removed at the end of each run (`09-cleanup.sh`)
- one backup directory: `/opt/backup/tv-root-kit/`

For a guided rollback use `./undo.sh` (macOS / Linux) or `undo.bat` (Windows) — see
*Undo / restore*. Manual minimal rollback: `cp /opt/backup/tv-root-kit/parseinfo.sh.orig
/opt/etc/parseinfo.sh` removes the boot hook; `umount` the bind mounts and delete `/opt/certfix`. To
restore firstscreen, `mount -o remount,rw /`, copy the two `firstscreen-*.orig` files back (rename
swap; vdfs4 refuses in-place overwrite), then `mount -o remount,ro /`.

## Undo / restore

`undo.sh` (macOS / Linux) and `undo.bat` (Windows) revert the kit's changes. Like the installer they
connect through sdb (Direct, or the relay on `127.0.0.1:26199`; an already connected relay on
`127.0.0.1:26199` is reused), then ask one `y/N` question per undo item. Nothing is restored for a
`n`. Stages run in the reverse order of the install and each one verifies the current TV file
(MD5/counts) and its backup before touching anything; an unexpected state is skipped with a warning.

| Question | What the undo stage does | Stage |
|---|---|---|
| 1. Boot hook | Restores the original `/opt/etc/parseinfo.sh` (from `/opt/backup/tv-root-kit/parseinfo.sh.orig`, validated against the known original MD5; falls back to `/opt/certfix/parseinfo-orig.sh`). Fixes are no longer re-applied at boot. | `23-undo-boothook.sh` |
| 2. `webappservice.db` | Restores the snapshot taken before the kit registered apps (`webappservice.db.orig`) and clears the `widgetinfo` rows for the kit apps. It is not a factory-original database; if apps stay installed their Smart Hub entries disappear until you re-run the installer. | `25-undo-webappservice-db.sh` |
| 3. Kit apps | Uninstalls `StremioK01`, `Tzn24MedPl` and `InetSpd001` if present (`wrt-installer -un`), removes their `widgetinfo` rows and icons. App settings are lost. | `24-undo-optional-apps.sh` |
| 4. `save_error_log` | Sends `SIGCONT` so the daemon runs again (only until the next boot if the boot hook is still installed). The removed `FreeMyTVio` test app is **not** restored. | `19-undo-debloat.sh` |
| 5. Firstscreen popups | Restores the original `DAO.js` and `distribution.min.js` on the root filesystem (backups validated by MD5; remount rw, rename swap, remount ro). The boot popups come back. | `22-undo-firstscreen.sh` |
| 6. Trust + CA | Unmounts the trust/CA bind mounts (originals reappear), restores `/opt/share/ca-certificates/ca-certificate.crt` **only if** the backup matches the original bundle MD5 (otherwise the add-only bundle is left as is), removes the CApath symlinks that point into `/opt/certfix/ca/newcerts`, removes `/opt/certfix` (kept if firstscreen is still bind-mounted). | `21-undo-trust.sh` |
| 7. Apps panel | Restores the original `app.js` / `distribution.min.js` from `/usr/apps/org.volt.apps/src_original` only when the patched files have the expected MD5. | `20-undo-apps-panel.sh` |
| 8. Terms & Conditions | Restores the HDC database from `hdc-data.db.orig` (only when it holds the 5 kit-inserted rows; copies the data through a temp file and renames it over `data.db` so it also works while the HDC service keeps a SQLite lock) and writes the previous vconf values from `vconf-tc.orig` back (`vconftool set -f`). Backups exist only if the kit's T&C step created them. Restart the TV for the running service to reopen the restored DB. | `18-undo-tc.sh` |
| 9. Delete kit leftovers | Removes `/opt/certfix` and `/opt/backup/tv-root-kit` — **all** backups are lost. Refuses while the boot hook, trust mounts or firstscreen mounts are still active. | `26-undo-delete-kit.sh` |

After the undo it runs the read-only verification (`08-verify.sh`) and `09-cleanup.sh` (removes kit
temp files). Restart the TV from the remote (`KEY_POWER` + Wake-on-LAN, or a power cycle) so the
services reload the restored files. Running `install.sh` / `install.bat` again re-applies anything
you undo.

Not everything is reversible: the `FreeMyTVio` leftover test app removed by debloat is gone, and
undoing T&C/panel/popups brings the original TV problems back by design. Undoing the apps panel or
T&C is not needed for a clean TV — it exists so you can return the TV to its pre-kit state.

## Debloat and speedup

What the kit does:

- **`save_error_log`** — a firmware daemon that burns two CPU cores (over 300k ticks measured).
  `boot-fix.sh` sends it `SIGSTOP` at boot; the installer does the same right away. Measured
  effect: CPU busy 76% → about 5%.
- **SQLite journals with the wrong SMACK label** — `wrt-installer` leaves
  `/opt/dbspace/.pkgmgr_parser.db-journal` owned by the `wrt-installer` label, which blocks every
  app that reads the package database. The boot hook deletes it; the installer deletes it after
  every install.
- **Leftover test app** — a sample launcher left over from testing is uninstalled if present.

What you can do on top of that:

- Do not keep many apps in the background. Each WebProcess costs 50–200 MB.
- Hide apps you never use without deleting them:
  `sqlite3 /opt/dbspace/.webappservice.db "UPDATE widgetinfo SET is_hidden=1 WHERE id='<pkg>';"`
  then `rm -f /opt/dbspace/.webappservice.db-journal`.
- Keep Smart Security Monitor off.
- Do **not** update the firmware. An update can close the `vd_appinstall` hole and reset everything.
- Turn Developer Mode off once you no longer need SDB.
- Do not run heavy apps at the same time; 1.1 GB RAM and four cores is all this TV has.

## Kit contents

```
install.sh                     main installer (macOS / Linux)
install.bat                    main installer (Windows 11 tested; see Tested configuration)
undo.sh                        undo / restore (macOS / Linux)
undo.bat                       undo / restore (Windows 11 tested)
tools/relay.py                 TCP relay used by install.sh (source = Host PC IP)
tools/relay.ps1                same relay for Windows
tools/sign-wgt.py              WGT signer (SHA-256, pure Python; used for the optional apps)
payload/certfix/               copied to /opt/certfix (tizen/ incl. the kit roots, ca/, firstscreen/
                               fallback copies, fingerprint_list.xml, boot-fix.sh, parseinfo-orig.sh,
                               newcerts-links.txt, remount.txt)
payload/panel/                 app.js + distribution.min.js (Apps panel patch)
payload/parseinfo.sh           awk wrapper for /opt/etc/parseinfo.sh
payload/rkit-run.awk           awk bridge that sources /tmp/rkit-stage.sh as bash
payload/sign/                  kit signing material: author + distributor key/cert (PEM) for the WGT signer
payload/sql/                   hdc_disclaimer.sql + ws_*.sql
payload/stages/                per-step root scripts (verification + patch logic) shared by all installers;
                               app-install-common.sh is appended to stages 10/11/12 into one script;
                               09-cleanup.sh removes the kit's temp files after the run;
                               18-26-undo-*.sh are the undo stages used by undo.sh / undo.bat
payload/iso-codes.txt          accepted ISO alpha-2 country codes (248), read by both installers
```

## Signing

No app binaries are stored in this repository. The three optional apps are downloaded from their
pinned upstream release when you choose them, checked against a pinned SHA-256, and signed locally:

- `tools/sign-wgt.py` (pure Python, no modules beyond the standard library) builds
  `author-signature.xml` + `signature1.xml` — W3C XML Signature with a SHA-256 digest per file, the
  SignatureProperties object digested under c14n11, and SignedInfo signed with RSA-SHA256. Tizen 2.4
  only accepts SHA-256/SHA-1 signatures (SHA-512 fails with `install failed[118]`). The canonical XML
  layout is adapted from the open-source Apps2Samsung TV-Store signer (GPL-3.0-or-later); the
  algorithms are switched to SHA-256.
- The signing material lives in `payload/sign/`:
  - `author.key` / `author.pem` — author certificate: `CN=Kit Author`, self-signed chain under `Kit Developer Root`.
  - `distributor.key` / `distributor.pem` — distributor (partner-level) certificate: `CN=Kit Partner Signer`,
    chain under `Kit Partner Root`.
  - Both roots are shipped as `payload/certfix/tizen/kit_dev_root.pem` and `kit_partner_root.pem`, and
    their SHA-1 fingerprints are added to `fingerprint_list.xml` (`tizen-developer` and `tizen-partner`
    domains). The installer copies them to the TV (`/opt/certfix/tizen`, bind-mounted over
    `/usr/share/cert-svc/certs/code-signing/tizen` and `/usr/share/wrt-engine/fingerprint_list.xml`).
- **These keys are public test keys**, the same way Tizen Studio ships its own distributor `.p12`
  files in the SDK. Anyone with this repository can sign packages that this TV will accept while the
  trust store fix is active. Do not treat them as secrets.

Upstream provides no signature: the Apps2Samsung bundles ship unsigned `.wgt` files, and their README
tells each user to make their own Samsung/Tizen certificate (Tizen Studio's Certificate Manager).
The kit replaces that step with its own signer and certificate authority — no Tizen Studio needed.

## Sources for the backstory

- Samsung developer documentation on Smart TV model groups and platform versions (2015–2016 sets ship
  Tizen 2.3 / 2.4): https://developer.samsung.com/smarttv/develop/getting-started/smarttv-groups.html
- Public support pages of several broadcasters and streaming services (2025–2026) announcing that their
  apps no longer support 2015–2016 Samsung TVs.
- Tizen community forum threads (2022) about Samsung no longer accepting Store apps for 2015/2016 sets.

## Where the optional apps come from

All three packages come from the community-maintained Apps2Samsung package collection on GitHub.
The packages there are **unsigned** — the collection's README states that you need to make a
Samsung/Tizen certificate (Certificate Manager) to run them — so the kit verifies their SHA-256 and
signs them locally before installing. Nothing is downloaded unless you answer yes to that app:

- **StremioK** — upstream `Kepler75/StremioK` tag `v2.5.1`, commit
  `81fc1b585972e2d6d106799e7e4dd92e419bed71` (2026-12-27); bundle `community-1341`;
  package: https://github.com/Apps2Samsung/tizen-community-packages/releases/download/community-1341/StremioK.wgt
  (SHA-256 `0c65585d4f33c24c2ab3d86f070b62373aad2cd0642b13430a52767653c618d2`)
- **Tizen 2.4 Media Player** — upstream `numbereleven-a/Tizen2.4-Media-Player` tag `v1.0`, commit
  `7a3ae64cb15b7ca12f9136cfa78637fa2680eca9` (2026-12-26); bundle `community-1314`;
  package: https://github.com/Apps2Samsung/tizen-community-packages/releases/download/community-1314/Tizen24MediaPlayer.wgt
  (SHA-256 `38998474261ed63ef1aee7176fca261c25487bab1afdea2914bb0ec3edceee4b`)
- **inet-speed** — upstream `numbereleven-a/inet-speed-old-tizen` tag `v1.2.0`, commit
  `dffa6499ee823f3e30fc2c6ee5b5d1551e964b25` (2026-12-24); bundle `community-1266`;
  package: https://github.com/Apps2Samsung/tizen-community-packages/releases/download/community-1266/inet-speed-old-tizen.wgt
  (SHA-256 `4a39687fcf57f417e3e259d41f5975b09e16102346f26ef173015a2c16d1e463`)

Each download URL is pinned to the bundle release that contains that upstream commit; the SHA-256
check in the installer makes the pin exact.

If an app is already installed on the TV with a different author certificate (for example from an
earlier build signed with Tizen Studio), the TV refuses to update it (`install failed[118, -12]`).
Remove the old copy first (`/usr/bin/wrt-installer -un <package>` on the TV) and install again — its
settings are lost.

## License

GPL-3.0-or-later — see [LICENSE](LICENSE).

`tools/sign-wgt.py` adapts the canonical XML layout of the Signing code from the open-source
Apps2Samsung TV-Store signer (GPL-3.0-or-later, `tizen-app/service/signer.js`), with the digest and
signature algorithms switched to SHA-256 for Tizen 2.4. The optional app packages are downloaded from
the Apps2Samsung community catalog (catalog data CC BY-SA 4.0) and belong to their respective authors.
