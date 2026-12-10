"""Config-only reinstall exercises actual preflight and retained transaction."""
import json
import os
from pathlib import Path
import subprocess
import sys
import unittest

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / 'tests/apps/ddnsto/internal'))
import openwrt_lifecycle_test as fixture


class Reinstall(unittest.TestCase):
    def setUp(self):
        if os.geteuid() != 0:
            self.skipTest('requires root: retained config and ancestors must be root-owned; run this suite with sudo')
        fixture.OpenWrtLifecycleTests.setUp(self)

    def test_printed_manual_rebind_backs_up_and_preserves_identity(self):
        source = (ROOT / 'sources/ddnsto/auto-openwrt.sh').read_text()
        manual = '(' + source.split('\n(\n', 1)[1].split('\n)\n', 1)[0] + '\n)'
        manual = manual.replace('/etc/config/ddnsto', str(self.config))
        wrapper = '''
uci() {
    [ "$1" != -q ] || shift
    command uci -c "$FIXTURE/etc/config" -q "$@"
}
'''
        before = self.config.read_bytes()
        env = os.environ | {'FIXTURE': str(self.root), 'PATH': str(self.tools) + ':' + os.environ['PATH']}
        for value, pending in [('invalid token', ''), ('new-account', 'unsaved')]:
            r = subprocess.run(['sh', '-c', wrapper + manual], input=value+'\n', env=env | {'PENDING': pending}, text=True, capture_output=True)
            self.assertNotEqual(r.returncode, 0)
            self.assertEqual(self.config.read_bytes(), before)
        r = subprocess.run(['sh', '-c', wrapper + manual], input='new-account\n', env=env, text=True, capture_output=True)
        self.assertEqual(r.returncode, 0, r.stderr)
        backups = list(self.config.parent.glob('ddnsto.backup.*'))
        self.assertEqual(len(backups), 1)
        self.assertEqual(backups[0].read_bytes(), before)
        self.assertEqual(backups[0].stat().st_mode & 0o777, 0o600)
        self.assertEqual(self.config.read_text(), before.decode().replace('old-secret', 'new-account'))
        self.assertNotIn('new-account', r.stdout + r.stderr)

    def invoke(self, token='old-secret', fail='', body='', workflow=False):
        self.binary.unlink(missing_ok=True)
        self.service.unlink(missing_ok=True)
        (self.root / 'packages').write_text('[]')
        script = '\n'.join(f'. "{ROOT / "sources/ddnsto" / p}"' for p in (
            'portable-files.sh', 'openwrt-lifecycle.sh', 'openwrt-adapter.sh',
            'auto-install.sh', 'auto-openwrt.sh', 'openwrt-luci.sh'))
        script += '''
ddnsto_error() { printf '%s\n' "$*" >&2; }
ddnsto_openwrt_paths
package_manager=opkg; ACTION=install; TOKEN=$1; ENSURE_TOKEN=$1
DDNSTO_ENSURE_ACTIVE=1; VERIFY_STATUS=0
ddnsto_openwrt_apply_packages() { opkg install ddnsto_fixture.ipk; pinned-reinstall; }
''' + body
        if workflow:
            script += '''
arch=aarch64
ubus() { :; }; jsonfilter() { :; }; sleep() { :; }
ddnsto_pinned_version() { echo 4.2.8; }
ddnsto_install() { ddnsto_openwrt_preflight && ddnsto_openwrt_apply; }
ddnsto_machine_locked() ( "$@" )
ddnsto_ensure_ow_pid() { echo 123; }
ddnsto_ensure_openwrt
'''
        else:
            script += 'ddnsto_openwrt_preflight || exit $?\nddnsto_openwrt_apply\n'
        return subprocess.run(['sh', '-eu', '-c', script, 'test', token], text=True,
            capture_output=True, env=os.environ | {'FIXTURE': str(self.root),
                'PATH': str(self.tools) + ':' + os.environ['PATH'], 'FAIL': fail,
                'DDNSTO_OPENWRT_BIN_PATH': str(self.binary),
                'DDNSTO_CONFIG_PATH': str(self.config), 'DDNSTO_SERVICE_PATH': str(self.service)}, timeout=10)

    def test_matching_account_reinstalls_without_marker_and_preserves_identity(self):
        before = self.config.read_bytes()
        result = self.invoke()
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(self.config.read_bytes(), before)
        self.assertTrue(self.binary.exists())
        self.assertFalse((self.config.parent / '.uninstalled-openwrt-v1').exists())

    def test_failed_package_hook_restores_original_bytes(self):
        before = self.config.read_bytes()
        result = self.invoke(fail='callback')
        self.assertEqual(result.returncode, 9, result.stderr)
        self.assertEqual(self.config.read_bytes(), before)

    def test_other_account_never_installs_or_changes_config(self):
        before = self.config.read_bytes()
        result = self.invoke(token='other-account')
        self.assertEqual(result.returncode, 2, result.stderr)
        self.assertIn('E_ACCOUNT', result.stderr)
        self.assertFalse(self.binary.exists())
        self.assertEqual(self.config.read_bytes(), before)
        self.assertNotIn('other-account', result.stderr)
        self.assertIn("uci -q get 'ddnsto.@ddnsto[0].token'", result.stderr)
        self.assertIn('无法反查', result.stderr)
        self.assertIn('read -r new_token', result.stderr)
        self.assertIn('uci commit ddnsto', result.stderr)

    def test_unsafe_or_ambiguous_config_is_refused(self):
        for mode, content in ((0o666, fixture.ORIGINAL), (0o600, fixture.ORIGINAL + '\nconfig ddnsto\n'), (0o600, 'broken')):
            self.config.write_text(content)
            self.config.chmod(mode)
            result = self.invoke()
            self.assertNotEqual(result.returncode, 0)
            self.assertFalse(self.binary.exists())
            self.assertEqual(self.config.read_text(), content)

    def test_default_workflow_reaches_stable_start_with_original_identity(self):
        result = self.invoke(workflow=True)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(self.config.read_text(), fixture.ORIGINAL.replace("enabled '0'", "enabled '1'"))
        self.assertFalse((self.root / 'stopped').exists())

    def test_program_residue_and_symlink_and_pending_changes_refused(self):
        for body in (
            'touch "$binary"\n',
            'ln -s "$config" "$service_path"\n',
            'export PENDING=unsaved\n',
            'ln -s "$config" "${config%/*}/.uninstalled-openwrt-v1"\n',
        ):
            result = self.invoke(body=body)
            self.assertNotEqual(result.returncode, 0, result.stderr)
            self.assertEqual(json.loads((self.root / 'packages').read_text()), [])
            (self.config.parent / '.uninstalled-openwrt-v1').unlink(missing_ok=True)

    def test_revalidation_rejects_account_change_before_package_hooks(self):
        result = self.invoke(body='''
ddnsto_openwrt_preflight || exit $?
ENSURE_TOKEN=changed-account
''')
        self.assertEqual(result.returncode, 2, result.stderr)
        self.assertFalse(self.binary.exists())


if __name__ == '__main__':
    unittest.main()
