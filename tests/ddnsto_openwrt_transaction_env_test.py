"""Default installation must not leak a cleaned package TMPDIR into startup."""
import os
from pathlib import Path
import subprocess
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]


class TransactionEnvironment(unittest.TestCase):
    def invoke(self, initial, failure=0):
        with tempfile.TemporaryDirectory(prefix='ddnsto-env-') as directory:
            script = '\n'.join(f'. "{ROOT / name}"' for name in (
                'lib/install-transaction.sh', 'sources/ddnsto/portable-files.sh', 'sources/ddnsto/openwrt-lifecycle.sh',
                'sources/ddnsto/auto-install.sh', 'sources/ddnsto/auto-openwrt.sh',
                'sources/ddnsto/openwrt-adapter.sh', 'sources/ddnsto/openwrt-luci.sh'))
            script += '''
package_manager=opkg; arch=aarch64; ENSURE_TOKEN=fixture
ZSETUP_BIN=native; native() { echo true; }
INSTALLER_WORK_ROOT=$FIXTURE/work
uci() { :; }; ubus() { :; }; jsonfilter() { :; }
ddnsto_openwrt_paths() { config=$FIXTURE/config; binary=$FIXTURE/binary; service_path=$FIXTURE/service; }
ddnsto_ow_packages() { :; }
ddnsto_pinned_version() { echo 4.2.8; }
ddnsto_machine_locked() ( "$@" )
opkg() {
    # opkg_conf_load uses mkdtemp under TMPDIR even for a search query.
    [ -z "${TMPDIR:-}" ] || [ -d "$TMPDIR" ] || return 1
    printf 'ddnsto - 4.2.8~aa64-r1\n'
}
ddnsto_install() {
    installer_transaction_begin || return $?
    mkdir "$transaction_dir/pm-tmp"
    TMPDIR="$transaction_dir/pm-tmp"; export TMPDIR
    ddnsto_ow_owned "$binary" || return 98
    installer_transaction_finish || return $?
    return "$FAILURE"
}
ddnsto_ensure_ow_start() { ddnsto_ow_owned "$binary" || return 2; echo startup_verified; }
rc=0
ddnsto_ensure_openwrt || rc=$?
printf 'result=%s tmp_set=%s tmp_value=%s\n' "$rc" "${TMPDIR+x}" "${TMPDIR-}"
exit "$rc"
'''
            env = os.environ | {'FIXTURE': directory, 'FAILURE': str(failure)}
            env.pop('TMPDIR', None)
            if initial is not None:
                env['TMPDIR'] = directory if initial == 'custom' else initial
            result = subprocess.run(['sh', '-eu', '-c', script], env=env,
                                    text=True, capture_output=True, timeout=5)
            expected = '' if initial in (None, '') else directory
            self.assertIn(f'tmp_set={"" if initial is None else "x"} tmp_value={expected}\n', result.stdout)
            return result

    def test_cleanup_then_package_ownership_and_start_preserves_environment(self):
        for initial in (None, '', 'custom'):
            with self.subTest(initial=initial):
                result = self.invoke(initial)
                self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
                self.assertIn('startup_verified', result.stdout)

    def test_failed_install_preserves_environment_and_does_not_start(self):
        result = self.invoke('custom', failure=23)
        self.assertEqual(result.returncode, 23, result.stderr)
        self.assertNotIn('startup_verified', result.stdout)


if __name__ == '__main__':
    unittest.main()
