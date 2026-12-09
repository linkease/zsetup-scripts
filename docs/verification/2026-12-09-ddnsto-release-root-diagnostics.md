# OpenWrt root-layout diagnostics — 0.3.14

User retried the fixed test entry with a clean Token. Native execution proceeded,
but 0.3.13 returned E_ROOT_LAYOUT. The current output cannot identify which
predicate failed. Root repair and installation have not been accepted on this
device; do not infer success from fixture tests.

The supplied evidence does not include /rom mountinfo or /overlay/work metadata.
No specific incompatibility is yet proven. Do not loosen the repair conditions
or guess additional system-directory mutations to make the error disappear.

Change: all structure predicates now identify the failing check, path and a
bounded, sanitized observed value. The same detail is emitted to stderr and
the existing protection/events files, so the wrapper shows it after child output
capture. No config contents, command arguments or Token are collected. Existing
repair eligibility is preserved. 0.3.13 remains immutable; product versions and
zsetup core are unchanged.

Regression started with six diagnostic assertions failing against 0.3.13.
Final checks: OpenWrt suite 68 passed, Token entry tests three passed, Bash 4.2
POSIX four passed; generators/checks and git diff check passed. Includes PID1,
UID mapping, wrong overlay path, symlink upper, unsafe directory mode and missing
/rom mount; rejected fixtures perform no chown/chmod and persist diagnostics.
Whole-repository historical failures remain documented in the 0.3.13 record.

Test candidate: `20261209-0.3.14-root-diagnostics-r1`.
POSIX installer SHA-256:
`aed8ee0cddec52c270e6a9438fbfadc3d75e1415c7bc231719b7e0be95285b05`.
Entry SHA-256:
`4beca73f10bc40dc9606e0f7c5a43ab35fb21399fcc4d564ef21c5299dbe19d1`.
Previous candidate: `20261209-0.3.13-token-guard-r2`, entry SHA-256
`c18289766ff37602a0c7b0f4ac3b16dd9fd0deea280eccef750ff217e4ded014`.

Continues the authorized test-entry troubleshooting workflow; no production
activation, device mutation, commit or push. Device re-run is required to identify
the actual failed predicate; this is a diagnostic improvement, not a claim that
the underlying device-layout problem is fixed.

Deployment completed to the existing SSH target root@tx-nj-02.kooldns.com:2233.
All 40 candidate manifest files were checked before staging was atomically
renamed under /home/ddnsto/installer-candidates/. The existing promotion tool
activated /home/ddnsto/installer-test/install.sh using the previous digest guard.
Independent HTTPS reads of the fixed entry, new installer and index matched local
bytes. Fixed entry returned 200/no-store and passed sh -n. Remote entry checksum
also matched, with no promotion process remaining. The SSH command channel
lingered after remote completion; deployment status was independently verified.
Application interface tests: five passed; agent guide: three passed.
Rollback selects the prior token-guard-r2 candidate with this entry digest as
expected-current. No nginx or frontend change required.
