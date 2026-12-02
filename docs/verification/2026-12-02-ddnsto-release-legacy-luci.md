# Legacy LuCI compatibility — installer 0.3.12

Status: test deployed, source archived with the subsequent authorized commit; awaiting installer device acceptance. User authorized script repair
after successful manual installation of the legacy IPK on GJ-Link (OpenWrt
R22.2.2, x86_64, LuCI git-22.052). Manual package installation is confirmed;
browser rendering/configuration interaction and the new installer remain unverified.

Baseline: main 73009a5 plus existing uncommitted 0.3.11 work. Preserve published
0.3.11 bytes and the live fixed test entry. No device mutation or new deployment
is authorized by this repair request.

## Product audit

Source: https://fw0.koolcenter.com/binary/ddnsto/openwrt/backup/luci-app-ddnsto.ipk

- UI version 4.0.1, architecture all; dependencies libc, ddnsto, block-mount.
- 68577 downloaded bytes; SHA256
  `2fb3a2a437ca5df57afada872158d38e82efac55e75c10d8c83872b430469375`.
- Also fetched from dl.istoreos.com, fw.d4ctech.com, fw20.koolcenter.com and
  fw.koolcenter.com at the same binary-relative path: all four digests match.
- Five payload files: 68 + 20963 + 594 + 479 + 198310 = 220414 bytes;
  reserve 327680 installed bytes including filesystem rounding/directories.
  Package control Installed-Size=67585 is not used as an accurate expansion size.
- No client binary/init/config payload. Post-install invalidates LuCI caches and
  reloads rpcd. API actions can change config or restart the client when invoked
  by the user; installing this package does not invoke those API actions.

## Selection

Only opkg + existing nonempty Lua CBI + no installed luci-lua-runtime selects
the pinned legacy package. No mutable remote version lookup or opkg update is
needed to make the choice. Installed package query failure is not treated as
evidence of absence. APK and split-runtime systems keep current product pins.

Both full install/upgrade and missing-UI repair use the selection, matching
download/expanded budgets and separate cache keys. Existing complete legacy
UI is retained on repeated ensure; its embedded Chinese interface does not
require the modern translation package. No forced dependency bypass, package
rewriting, mirror configuration changes or client version change.

## Validation

New tests first reproduced legacy-path and language dependency failures; then
implementation was added. Uses isolated PM fixtures, not host package installation.

- LuCI companion tests: 16 passed (legacy/new runtime selection, user-installed
  legacy UI retention, fresh installation, dependencies/errors and no main-client
  downgrade in UI repair).
- Full DDNSTO suite with native 0.6.4: 300 tests, 269 passed, 31 skipped for
  unavailable optional/platform fixtures.
- Budget tests: 12 passed; product configuration: 10 passed; transaction
  environment: 2 passed; agent guide: 3 passed.
- Actual Bash 4.2 POSIX tests: 4 passed in network-disabled read-only container.
- Both generators and --check plus git diff --check passed.
- Standard check: 80 passed / 1 skipped, then the same pre-existing
  remove-managed.sh generated-entry drift documented in the 0.3.11 record.
  No unrelated maintenance script changes made.

POSIX 0.3.12 SHA256: `390cd26a578ec0676d30f2c6691dc07d2e2d15b0bbf878c16703e81ea1000ffc`.
PowerShell SHA256: `583feb5dbeb542b43b7e211ebac7fada8397308eb4e2865d3eace065da390d2a`.
Published 0.3.11 POSIX remains `a281a9c225ed1abb5a07f880d1e02e9edd56f0a9f9bd46a56a01c2aa210d4a26`.
Device/browser acceptance of installer 0.3.12 remains pending.

## Subsequent test deployment authorization

User requested “更新测试服务”; deployed only the installer test distribution.
No production activation, device installation, frontend change, commit or push.

- Candidate: `20261202-0.3.12-legacy-luci-r1`.
- Local directory: `/tmp/ddnsto-test-20261202-0.3.12-legacy-luci-r1`.
- Existing SSH target: `root@tx-nj-02.kooldns.com:2233`.
- Remote: `/home/ddnsto/installer-candidates/20261202-0.3.12-legacy-luci-r1`.
- Uploaded to new staging directory; all 36 manifest files verified before
  atomic rename. Existing candidates retained.
- Promotion tool verified public HTTPS bytes and no-store before atomically
  switching `/home/ddnsto/installer-test/install.sh` with expected-current check.
- Previous entry digest: `dc12e86157852414a19efe0a9457b8b4e9b8f9a9d1155f90ca43293857bb511a`.
- Backup: `/home/ddnsto/installer-test/install.sh.before-20261202-legacy-luci`.
- New entry digest: `b6f0e17f41d92b543088931600c1904edb837767dbc01398ffbbcfeb90a61f7f`.
- Independent fixed-entry HTTPS readback: 200, text/plain UTF-8, no-store;
  entry and full POSIX installer match the local candidate bytes.
- Fixed test URL: https://web.toany.net/ddnsto-test/install.sh.
- No nginx configuration reload or formal URL changes.
- Rollback: promote prior `20261202-0.3.11-openwrt-luci-r1` with the new digest as
  expected-current; this only changes future script selection.

User command uses the fixed test URL and `--token 'YOUR_TOKEN'`, without
`--env test`, preserving normal production business-server selection.
