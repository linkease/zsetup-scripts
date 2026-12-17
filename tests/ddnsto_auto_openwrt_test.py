"""Default OpenWrt identity/version decisions against real UCI fixture files."""
import os
import shlex
from pathlib import Path
import subprocess
import sys
import unittest

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / 'tests/apps/ddnsto/internal'))
import openwrt_lifecycle_test as fixtures


class AutoOpenWrt(unittest.TestCase):
    setUp = fixtures.OpenWrtLifecycleTests.setUp

    def invoke(self, token='old-secret', pending='', body='ddnsto_ensure_ow_account'):
        script = 'set -eu\n' + ''.join(f'. "{ROOT / p}"\n' for p in (
            'sources/ddnsto/business.sh', 'sources/ddnsto/auto-install.sh',
            'sources/ddnsto/openwrt-lifecycle.sh',
            'sources/ddnsto/portable-files.sh',
            'sources/ddnsto/openwrt-adapter.sh'))
        path = ROOT / 'sources/ddnsto/auto-openwrt.sh'
        if path.exists(): script += f'. "{path}"\n'
        script += '''
ddnsto_openwrt_paths
ddnsto_openwrt_protected() { [ -f "$config" ]; }
package_manager=opkg
ENSURE_TOKEN=$1
''' + body
        return subprocess.run(['sh', '-c', script, 'test', token], text=True, capture_output=True,
            env=os.environ | {'FIXTURE': str(self.root), 'PATH': str(self.tools) + ':' + os.environ['PATH'],
                'DDNSTO_CONFIG_PATH': str(self.config), 'DDNSTO_OPENWRT_BIN_PATH': str(self.binary),
                'DDNSTO_SERVICE_PATH': str(self.service), 'PENDING': pending}, timeout=10)

    def test_account_comparison_preserves_all_config(self):
        before = self.config.read_bytes()
        for token, expected in [('old-secret', 0), ('other-secret', 2), ('', 2)]:
            result = self.invoke(token)
            self.assertEqual(result.returncode, expected, result.stderr)
            self.assertEqual(self.config.read_bytes(), before)
            self.assertNotIn('old-secret', result.stdout + result.stderr)
            self.assertNotIn('other-secret', result.stdout + result.stderr)

    def test_pending_changes_or_multiple_sections_are_not_rebound(self):
        result = self.invoke(pending='ddnsto.@ddnsto[0].token=changed')
        self.assertEqual(result.returncode, 2, result.stderr)
        self.config.write_text(self.config.read_text() + '\nconfig ddnsto\n')
        result = self.invoke()
        self.assertEqual(result.returncode, 2)
        self.assertIn('E_CONFIG', result.stderr)

    def test_version_from_package_metadata_not_untrusted_executable(self):
        result = self.invoke(body='ddnsto_ensure_ow_version')
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(result.stdout.strip(), '4.2.6')

    def apk_version(self, listing, result_code=0, decide=False):
        # Replay apk-tools 3.0.5: info -v with a package prints a description,
        # not the installed package version. opkg may coexist as a shim.
        body = '''
package_manager=apk; arch=aarch64
opkg() { echo unexpected-opkg >&2; return 99; }
apk() {
    case "$*" in
        'info -v ddnsto') printf '%s\\n' 'ddnsto: DDNS.to is a reverse proxy service' 'ddnsto: https://www.ddnsto.com/' 'ddnsto: 9665 KiB' ;;
        'list --installed ddnsto') printf '%s\\n' LISTING; return RESULT ;;
        *) return 98 ;;
    esac
}
current=$(ddnsto_ensure_ow_version) || exit $?
printf '%s\\n' "$current"
'''.replace('LISTING', shlex.quote(listing)).replace('RESULT', str(result_code))
        if decide:
            body += 'ddnsto_ensure_decision "$current" 4.2.8; printf "%s\\n" "$ENSURE_ACTION"\n'
        return self.invoke(body=body)

    def test_zig_update_rechecks_selected_version_before_mutation(self):
        result = self.invoke(body="""
DDNSTO_ENSURE_ACTIVE=1; ACTION=update; SELECTED_VERSION=zig
arch=aarch64; package_manager=apk
ddnsto_ensure_ow_account() { return 0; }
ddnsto_ensure_ow_version() { printf '4.2.8\\n'; }
ddnsto_pinned_version() { [ "$1" = zig ] && printf '4.2.2\\n' || printf '4.2.8\\n'; }
ddnsto_ensure_ow_locked
""")
        self.assertEqual(result.returncode, 2, result.stderr)
        self.assertIn('E_VERSION', result.stderr)

    def test_apk3_user_record_selects_upgrade_without_running_opkg(self):
        before = self.config.read_bytes()
        result = self.apk_version('ddnsto-4.2.2~aa64-r1 noarch {feeds/linkease_nas/feeds/linkease_nas/network/services/ddnsto} () [installed]', decide=True)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(result.stdout.splitlines(), ['4.2.2', 'update'])
        self.assertNotIn('unexpected-opkg', result.stderr)
        self.assertEqual(self.config.read_bytes(), before)

    def test_apk_list_requires_one_installed_valid_record(self):
        valid = 'ddnsto-4.2.2~aa64-r1 noarch {ddnsto} () [installed]'
        for listing in ('', valid + '\n' + valid, valid.replace('[installed]', ''),
                        valid.replace('ddnsto-4.', 'ddnsto-other-4.'),
                        valid.replace('aa64', '8664'), valid + '\njunk',
                        valid.replace('4.2.2~aa64', '4.2.2~rc1')):
            with self.subTest(listing=listing):
                result = self.apk_version(listing)
                self.assertEqual(result.returncode, 2, result.stderr)
                self.assertEqual(result.stdout, '')
        self.assertEqual(self.apk_version(valid, result_code=1).returncode, 2)

    def test_apk_no_downgrade_decision_is_preserved(self):
        for version, expected in [('4.2.8-r1', 'start'), ('4.2.9-r1', 'start')]:
            result = self.apk_version(f'ddnsto-{version} aarch64 {{ddnsto}} () [installed]', decide=True)
            self.assertEqual(result.returncode, 0, result.stderr)
            self.assertEqual(result.stdout.splitlines()[-1], expected)

    def test_startup_pid_transition_can_settle(self):
        result = self.invoke(body='''
ensure_pid_fixture=123
ddnsto_ensure_ow_pid() { printf '%s' "$ensure_pid_fixture"; }
sleep() { ensure_pid_fixture=456; }
ddnsto_ensure_ow_running
''')
        self.assertEqual(result.returncode, 0, result.stderr)

    def test_running_requires_same_procd_pid(self):
        result = self.invoke(body='''
ensure_pid_fixture=123
ddnsto_ensure_ow_pid() { printf '%s' "$ensure_pid_fixture"; }
sleep() { ensure_pid_fixture=$((ensure_pid_fixture + 1)); }
ddnsto_ensure_ow_running
''')
        self.assertEqual(result.returncode, 13, result.stderr)

    def test_package_revision_must_be_known_not_prerelease(self):
        for version, expected in [('4.2.8-1', 0), ('4.2.8-r2', 0), ('4.2.8', 0),
                                  ('4.2.9~r1', 2), ('4.2.9--1', 2), ('4.2.9-r', 2)]:
            result = self.invoke(body="opkg() { printf '%s\\n' 'ddnsto - " + version + "'; }; ddnsto_ensure_ow_version")
            self.assertEqual(result.returncode, expected, result.stderr)

    def test_kwrt_hyphen_architecture_version(self):
        for version, arch, expected in [('4.2.9-aa64-1','aarch64',0),
                                       ('4.2.9-aa64-r2','aarch64',0),
                                       ('4.2.9-aa64-1','x86_64',2),
                                       ('4.2.9-rc1-1','aarch64',2),
                                       ('4.2.9-aa64-','aarch64',2)]:
            with self.subTest(version=version, arch=arch):
                result=self.invoke(body="arch="+arch+"; opkg() { printf '%s\\n' 'ddnsto - "+version+"'; }; ddnsto_ensure_ow_version")
                self.assertEqual(result.returncode,expected,result.stderr)
                if expected == 0: self.assertEqual(result.stdout.strip(),'4.2.9')

    def test_official_architecture_suffix_matches_device(self):
        for arch, suffix in [('x86_64', '8664'), ('aarch64', 'aa64'),
                             ('armv7', 'aa32'), ('mipsel', '1b0c')]:
            for version, expected in [(f'4.2.8~{suffix}-r1', 0),
                                      (f'4.2.8~{suffix}-1', 0),
                                      ('4.2.8~rc1-r1', 2), ('4.2.8~ffff-r1', 2),
                                      (f'4.2.8~{suffix}', 2),
                                      (f'4.2.8~{suffix}-r', 2)]:
                with self.subTest(arch=arch, version=version):
                    result = self.invoke(body="arch=" + arch + "; opkg() { printf '%s\\n' 'ddnsto - " + version + "'; }; ddnsto_ensure_ow_version")
                    self.assertEqual(result.returncode, expected, result.stderr)
                    if expected == 0:
                        self.assertEqual(result.stdout.strip(), '4.2.8')
        result = self.invoke(body="arch=x86_64; opkg() { printf '%s\\n' 'ddnsto - 4.2.8~aa64-r1'; }; ddnsto_ensure_ow_version")
        self.assertEqual(result.returncode, 2)


if __name__ == '__main__':
    unittest.main()
