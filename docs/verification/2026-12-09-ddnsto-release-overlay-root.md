# OpenWrt Overlay root metadata repair — 0.3.13

Status: test deployed after subsequent user authorization; no commit, push,
production activation or real-device changes.
Baseline e7c831e. User explicitly requested automatic script compatibility
instead of manually changing the device's root directory.

Observed EasePi R1/iStoreOS 24.10.8: root and /overlay/upper UID 911, mode 775;
/rom and /overlay root-owned 755, PID1 procd, identity UID/GID maps, merged
root overlayfs:/overlay with lowerdir=/, upperdir=/overlay/upper,
workdir=/overlay/work. Only the DDNSTO config remains, owner root/mode 600.

Automatic ensure now repairs root before retained-config ownership checks.
Healthy root is untouched. Abnormal root mode must be 775. Evidence requires
root caller, OpenWrt release file, procd, identity mappings, no known container
markers, exact Overlay root and read-only squashfs /rom mount, non-symlink
root-owned system/overlay parent directories without group/other write access,
and matching root/upper UID
and mode. This is a narrow filesystem-layout gate, not proof that all containers
can be detected or that the prior writable root was never tampered with.

Only `chown 0:0 /` and `chmod 0755 /` are performed; never recursive and never
against a path parsed from mount data. Root and backing upper metadata must
both pass readback. Normal safety, ownership, account and package checks remain.
Errors E_ROOT_LAYOUT/E_ROOT_REPAIR identify the root cause. Successful tightening
is not rolled back on later installation failure. Token/configuration are not
modified by this repair. No other action (status/uninstall) triggers it.

Product versions/digests and shared native zsetup unchanged; immutable 0.3.12
preserved. Tests replay supplied metadata in isolated fixtures with intercepted
chown/chmod, never changing the host root. Already protected root permissions
(for example 700) are preserved; a private Overlay work directory is accepted.

Validation:

- Final OpenWrt suite: 67 tests passed, including seven root-repair tests.
- Bash 4.2 POSIX compatibility: four tests passed using the existing Docker image.
- Application build/check, product configuration check, git diff check passed.
- Broader DDNSTO run before the final private-directory refinement: 305 tests,
  three failures and 31 skips. All three failures are the existing Linux legacy
  transaction fixture's missing `installer_valid_directory`; independently
  reproduced in an untouched `git archive HEAD` snapshot of e7c831e.
- Standard check: 81 tests passed (one skipped), then stopped at existing stale
  generated `scripts/remove-managed.sh`, already documented in the December 2
  release record. Full repository checks are therefore not claimed green.
- Native test binary: published zsetup 0.6.4 Linux x86_64, SHA-256 verified against
  the publisher's HTTPS SHA256SUMS before execution; no core changes.

0.3.13 POSIX SHA-256:
`350241f075d6cbd5d041bc5116951e03c2dd4502c070bff8229c6f42cfe028a0`

No device acceptance performed. The supplied device output does
not include the /rom mount record or /overlay/work metadata; the installer checks
those on-device before performing any repair. A mismatched layout stops with
E_ROOT_LAYOUT rather than guessing or changing unrelated filesystem permissions.

## Test deployment — 2026-12-09

User explicitly requested updating the test entry. Used the existing standalone
test packager and promotion workflow, without changing nginx or the console.

- Candidate: `20261209-0.3.13-overlay-root-r1`.
- Local package: `/tmp/ddnsto-test-20261209-0.3.13-overlay-root-r1`.
- SSH target: `root@tx-nj-02.kooldns.com:2233`.
- Remote candidate: `/home/ddnsto/installer-candidates/20261209-0.3.13-overlay-root-r1`.
- All 38 manifest files verified in staging before atomic rename. The promotion
  tool verified each file over HTTPS with no-store, then atomically switched the
  fixed entry using the expected previous SHA-256.
- Previous fixed entry: `b6f0e17f41d92b543088931600c1904edb837767dbc01398ffbbcfeb90a61f7f`.
- Backup: `/home/ddnsto/installer-test/install.sh.before-20261209-overlay-root`.
- New fixed entry: `ba08421dfb578621109ef42a2ac05f21b0892d4b0a1f6800672e9499b2e50040`.
- Application interface tests: five passed; agent guide tests: three passed.
- Independent public readback: fixed entry, configuration, index and 0.3.13
  POSIX installer all returned HTTP 200/no-store and matched local bytes;
  downloaded shell syntax passed. Both OpenWrt aarch64 package-manager mappings
  reference the verified 0.3.13 installer. Device installation remains untested.
- Rollback uses the same promotion tool with previous candidate
  `20261202-0.3.12-legacy-luci-r1` and the new fixed-entry digest as expected-current.
  This changes future installer selection only.

User command (default production business environment, test installer):

```sh
curl -fsSL https://web.toany.net/ddnsto-test/install.sh | sh -s -- --token 'YOUR_TOKEN'
```

## Follow-up: malformed Token bytes at the public entry

The user's first attempt aborted in native Rust `std::env::args` before the
installer ran. A synthetic Token prefixed with bytes E4 BD reproduced the same
panic/abort with published zsetup 0.6.4. The valid ASCII argument did not panic.
The entry forwards arguments using quoted `"$@"`; no encoding conversion was
found. A broken pasted character is plausible, but the user's input method was
not observed. This attempt provides no root-repair acceptance evidence.

Added POSIX entry validation for both `--token VALUE` and `--token=VALUE`, before
storage/native bootstrap. Empty/missing values and non-ASCII/non-token bytes
produce E_TOKEN without echoing the value or executing the installer. Validation
uses a C-locale subshell and the existing platform token alphabet (letters,
digits, underscore, hyphen), adds no dependencies, and never rewrites the Token.
Tokenless service actions and UTF-8 token-file paths remain accepted by this
preflight. This is not a general fix for invalid bytes in arbitrary arguments or
environment variables; native core source remains unchanged.

Regression: three generated-entry tests cover both forms, malformed/truncated
UTF-8, Chinese text, whitespace, empty/missing values, normal Token and tokenless
actions. Failed before the change and passed afterward. Actual native HTTPS
entry chain: one passed; application interface: five passed; Bash 4.2: four
passed. Build/check and diff check passed. Versioned 0.3.13 payload is unchanged.

Corrective test candidate: `20261209-0.3.13-token-guard-r2`, prepared and uploaded
through the same test workflow. Previous candidate remains available for rollback.
Activated fixed-entry SHA-256:
`c18289766ff37602a0c7b0f4ac3b16dd9fd0deea280eccef750ff217e4ded014`.
All manifest files passed remote/local HTTPS comparison before atomic activation.
Independent fixed-entry readback returned 200/no-store and matched the local
candidate. Executing those downloaded bytes with the synthetic malformed Token
returned E_TOKEN/2 before bootstrap, without panic or echoing the supplied value.
No device installation, production update, commit or push performed.
