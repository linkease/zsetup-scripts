"""Exercise real protection checks with isolated files; never install packages."""
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]


class ProtectionDiagnostics(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory(prefix='ddnsto-protection-')
        self.addCleanup(self.tmp.cleanup)
        self.root = Path(self.tmp.name)
        self.tools = self.root / 'tools'
        self.tools.mkdir()
        for name in ('ls', 'uname', 'id', 'wc', 'cat'):
            (self.tools / name).symlink_to(shutil.which(name))
        for name in ('binary', 'config', 'service'):
            path = self.root / name
            path.write_text('private-fixture-token')
            path.chmod(0o600)

    def invoke(self, injection='', finish=False):
        script = '\n'.join(f'. "{ROOT / "sources/ddnsto" / name}"' for name in (
            'portable-files.sh', 'openwrt-lifecycle.sh', 'openwrt-adapter.sh',
            'auto-install.sh', 'auto-openwrt.sh'))
        script += '''
binary=$DDNSTO_FLOW_DIR/binary
config=$DDNSTO_FLOW_DIR/config
service_path=$DDNSTO_FLOW_DIR/service
package_manager=opkg
opkg() { printf 'ddnsto - 4.2.8~aa64-r1\n'; }
''' + injection + '''
rc=0
ddnsto_openwrt_protected || rc=$?
'''
        if finish:
            script += 'ddnsto_flow_note installed; ddnsto_flow_finish "$rc"\n'
        else:
            script += 'exit "$rc"\n'
        return subprocess.run(['/bin/sh', '-eu', '-c', script], text=True,
            capture_output=True, env=os.environ | {'PATH': str(self.tools),
                'DDNSTO_FLOW_DIR': str(self.root)}, timeout=10)

    def test_safe_files_pass_without_stat_and_without_mutation(self):
        result = self.invoke()
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual((self.root / 'config').read_text(), 'private-fixture-token')

    def test_failed_predicates_are_named_and_logged_without_raw_data(self):
        cases = [
            ('path', 'binary="/unsafe private-fixture-token"', 2),
            ('ancestors', 'ddnsto_bootstrap_safe_ancestors() { return 7; }', 12),
            ('file_type', 'binary=$DDNSTO_FLOW_DIR/missing', 2),
            ('owner_read', 'ddnsto_stat() { return 8; }; ddnsto_bootstrap_safe_ancestors() { :; }', 2),
            ('owner', 'ddnsto_stat() { printf "999999\\n"; }; ddnsto_bootstrap_safe_ancestors() { :; }', 2),
            ('mode_read', 'ddnsto_stat() { [ "$2" = %a ] && return 9; id -u; }; ddnsto_bootstrap_safe_ancestors() { :; }', 12),
            ('mode', 'ddnsto_stat() { if [ "$2" = %a ]; then echo 777; else id -u; fi; }; ddnsto_bootstrap_safe_ancestors() { :; }', 12),
            ('package_owner', 'opkg() { echo private-fixture-token; }', 2),
            ('config_size_read', 'wc() { return 6; }', 12),
            ('config_size', 'wc() { echo 16385; }', 11),
        ]
        for step, injection, rc in cases:
            with self.subTest(step=step):
                log = self.root / 'events.log'
                log.unlink(missing_ok=True)
                result = self.invoke(injection)
                self.assertEqual(result.returncode, rc, result.stderr)
                self.assertTrue(log.exists(), 'failure must be recorded in events.log')
                text = log.read_text()
                self.assertIn('check=' + step, text)
                self.assertIn('path=', text)
                self.assertIn('probe_exit=', text)
                self.assertNotIn('private-fixture-token', text + result.stderr)

    def test_installed_prestart_failure_does_not_claim_service_failed(self):
        result = self.invoke('opkg() { return 5; }', finish=True)
        self.assertEqual(result.returncode, 2)
        self.assertIn('尚未确认启动', result.stderr)
        self.assertNotIn('启动失败', result.stderr)
        self.assertIn('检查详情：openwrt_protection check=package_owner', result.stderr)
        self.assertIn('package_manager=opkg metadata=ls', result.stderr)


if __name__ == '__main__':
    unittest.main()
