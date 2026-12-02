# OpenWrt LuCI companion repair — 2026-12-02

Status: test deployed, awaiting device acceptance. Baseline: main / 73009a5 plus uncommitted changes.

Authorized: local installer repair and isolated tests. No device changes, commit,
push, test deployment or production activation in this task.

Scope: installer 0.3.10 → 0.3.11; product versions and hashes unchanged.
Same/newer-client ensure must reconcile missing LuCI companions, without calling
the client upgrade path. Headless firmware must not gain LuCI automatically.
Client-start state and UI failure are reported separately.

Product audit: downloaded (not executed) from
https://fw.koolcenter.com/binary/ddnsto/openwrt/luci-app-ddnsto.ipk.
SHA256 702828cdfc1cf2e33dc1b2894ec69a49f1739dfd3ece8948da0d093c6348d123
matches the existing pin. Version 4.2.8-r1; dependencies libc, ddnsto,
block-mount, luci-lua-runtime. Controller/model/view/index.js paths match the
new verifier. Old CBI files alone do NOT satisfy the package-manager dependency.
Firmware without luci-lua-runtime in its feeds requires a separately published
compatible package; this patch does not bypass dependency checks or rewrite
downloaded package metadata.

Language IPK was also downloaded read-only; pinned SHA256
fff0850c893a75eb597d9e60cada9350caf5bc22219628a8c212f79f82e90679
matches, and its payload contains `usr/lib/lua/luci/i18n/ddnsto.zh-cn.lmo`.

## Local checks

- Initial companion tests reproduced missing UI repair before implementation.
- `tests/ddnsto_openwrt_luci_test.py`: 12 passed, including the final result
  formatter test added after the full-suite run. PM calls are isolated fixtures,
  not real firmware package installation.
- Full `ddnsto*test.py` suite with `DDNSTO_TEST_NATIVE=/tmp/zsetup/rescue/0.6.4/zsetup`:
  295 tests, 264 passed, 31 skipped for unavailable platform/optional fixtures.
- Reinstall regression: 7 passed; transaction TMPDIR regression: 2 passed.
- Product configuration: 10 passed; agent guide: 3 passed.
- Actual Bash 4.2 POSIX container: 4 passed (network disabled, read-only).
- Both builders and `--check`, plus `git diff --check`: passed.
- Standard `scripts/check.sh --native-bin ...`: 80 passed, 1 skipped, then
  stopped at stale `scripts/remove-managed.sh` from `build-entrypoints.py`.
  Same pre-existing baseline issue documented in the preceding Linux legacy
  release record; not modified as part of this repair.

Generated immutable installer: `apps/ddnsto/versions/0.3.11/`.
POSIX SHA256: a281a9c225ed1abb5a07f880d1e02e9edd56f0a9f9bd46a56a01c2aa210d4a26.
PowerShell SHA256: 583feb5dbeb542b43b7e211ebac7fada8397308eb4e2865d3eace065da390d2a.
Historical 0.3.10 bytes remain unchanged; product pins are unchanged.

## Limits / deployment gate

APK missing-package installation is covered by fixtures; `apk add` may not
restore missing files for an already installed identical package. Post-check
then returns E_LUCI_VERIFY rather than a false success. This is not claimed as
APK same-version file-repair acceptance.
Dependency downloads are controlled by the device's package manager; the UI
budget counts the two pinned companion payloads plus normal reserves, not an
arbitrary firmware dependency closure. PM errors remain explicit.
No GJ-Link real-device or browser acceptance performed. Production URLs unchanged.

## Subsequent authorized test deployment

User authorized “更新测试服务”. Published candidate
`20261202-0.3.11-openwrt-luci-r1` to test-toany via the existing SSH target
`root@tx-nj-02.kooldns.com:2233`. No device installation, commit, push or production release.

- Local distribution: `/tmp/ddnsto-test-20261202-0.3.11-openwrt-luci-r1`.
- Remote immutable directory: `/home/ddnsto/installer-candidates/20261202-0.3.11-openwrt-luci-r1`.
- Uploaded to a new staging directory, verified all 34 manifest files, then renamed atomically.
- Promotion tool validated all public candidate files and no-store before switching the fixed entry.
- Previous entry SHA256: c74884f74a1a838c5ad23c4df06715a5a31985f5653401871ece18922d25c5c5.
- Backup: `/home/ddnsto/installer-test/install.sh.before-20261202-openwrt-luci`.
- New fixed-entry SHA256: dc12e86157852414a19efe0a9457b8b4e9b8f9a9d1155f90ca43293857bb511a.
- Independent HTTPS readback: HTTP 200, text/plain UTF-8, Cache-Control no-store;
  fixed entry and immutable POSIX payload match local bytes.
- Fixed URL: https://web.toany.net/ddnsto-test/install.sh.
- No nginx reload, frontend deployment, client package publication or formal entry modification.
- Rollback uses the same promotion tool with the previous candidate
  `20261202-0.3.10-linux-layout-r1` and the new fixed-entry digest as expected-current.
  It changes future script selection only, not installed device versions.

Use the fixed test URL with `--token 'YOUR_TOKEN'`; omit `--env test` so existing
devices continue using production business servers. Firmware dependency and
real-device limitations above still apply.
