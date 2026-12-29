# Contributing

This project is GPL-3.0-or-later (see [LICENSE](LICENSE)), and every
contribution is released under the same license.

## Testing

- Test changes on a real Samsung Tizen 2.4 TV where possible. The kit touches system files, so a
  change that only looks right on paper is not enough.
- The tested configuration is listed in the README (UE32K5502, firmware `T-HKMFKDEUC-1260.1`, macOS,
Windows 11 Pro and Linux / Debian 12 container).
  Say which model, firmware and computer OS you used in the pull request.
- Code paths you could not test must stay clearly flagged as untested. Do not present an untested
  path as verified (macOS, Windows 11 Pro and Linux install + undo scripts were tested, see the
  README).

## Before you open a pull request

Run these from the repository root and make sure both pass:

```sh
bash -n install.sh undo.sh
for f in payload/stages/*.sh payload/certfix/boot-fix.sh payload/certfix/debloat-watch.sh; do bash -n "$f"; done
shellcheck install.sh undo.sh payload/stages/*.sh payload/certfix/debloat-watch.sh
shellcheck --shell=sh payload/certfix/boot-fix.sh
```

The CI workflow (`.github/workflows/shellcheck.yml`) runs the same checks with `shellcheck -S error`,
so only errors fail the job; run plain `shellcheck` locally to see the warnings too, and please fix
the ones in the code you touch.

## Keep the safety checks

- Every patch that overwrites, persists or bind-mounts a TV file checks the file's MD5/schema against
  the tested firmware first. Keep those guards. A mismatch must skip the step with a warning, never
  overwrite the file or touch unrelated settings.
- On a different model, only compatible steps may apply; keep the per-step compatibility gates.
- Add-only changes are preferred. Keep all backups in the single directory `/opt/backup/tv-root-kit/`
  when a file is changed.
- When writing to the read-only root filesystem, remount it writable, swap via rename (vdfs4 returns
  "Text file busy" on in-place overwrite), verify the MD5, then remount it read-only again.
- Each optional step stays behind its own `y/N` question. Do not make a step run silently.
- Cleanup must only delete the kit's own temporary paths (never user data or other backups).
- Every change an install stage makes needs a matching `18-26-undo-*.sh` stage and a `y/N` question
  in `undo.sh` and `undo.bat`. Undo stages verify the current file state and the backup MD5/counts
  before restoring, never overwrite from an unverified backup, and keep the install order reversed.
- Deleting backups (`/opt/certfix`, `/opt/backup/tv-root-kit`) only happens in the last explicit
  undo question, and only after the boot hook and mounts are gone.
- The extended debloat watcher's stop list is frozen and MD5-checked by `boot-fix.sh`; do not add
  `wfd-manager`, `ScreenMirroring`, `screen_sharing`, `acm-service`, TV Plus or `slive-provider` to
  its boot loop (orphaned processes / network outage risk). Keep `org.tizen.netflixlowmem` active,
  and only kill preloads whose process cgroup is `/background` or `/BOOTBOOSTER`.
- Generic fallbacks for other models must be additive/targeted and fail closed: check the existing
  file/table/pattern first, keep backups with checksums, verify the result, and skip untouched if
  anything is unexpected. Never overwrite a foreign firmware file with a tested-model payload just
  because its MD5 differs.

## Style

- Follow the conventions already used in the file you edit. Keep changes small and focused.
- Use plain, clear English in documentation.
