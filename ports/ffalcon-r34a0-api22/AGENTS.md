# Independent API 22 Port (FFALCON / TCL r34a0)

This is a separate, device-specific source project derived from CleanYourTV and
the `xmen-android6` port, not a change intended for upstream. Preserve upstream
attribution and LICENSE.

- Baseline: upstream 2.6 (`56cd3e81c062244ea313899d5af8d75294f2daae`) via
  yukunwu/cleanyourtv branch `xmen-android6` (API 23 Xiaomi port, issue #958).
- Minimum API 22 is intentional here; do not change the upstream checkout.
- TCL firmware rejects any APK declaring `CATEGORY_HOME`; keep the stock
  `com.tcl.cyberui` enabled and rely on the delayed `HomeKeyService` redirect.
- No INTERNET permission, telemetry, root, firmware flashing or package removal.
- Build and lint locally; never commit APKs, credentials or device/session dumps.
- Keep stock Home enabled by default; Home takeover and accessibility helpers
  require a separate explicit user request, a baseline backup and verified undo.
  The owner authorized Home/boot compatibility and the optional `pm hide`
  de-bloat list for the target TV on 2026-12-26. Preserve the stock recovery
  path; never bypass a firmware signing refusal.
- Keep private data under ignored work/, backup/ or shots/ directories.
- Run launcher JVM tests, lintRelease and assembleRelease after changes. Lint
  NewApi and InlinedApi must remain errors, never suppress compatibility failures.
- Report API 22 static checks separately from real-device runtime verification.