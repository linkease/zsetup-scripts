"""Same-version OpenWrt installation must also reconcile its LuCI companion."""
import os
from pathlib import Path
import subprocess
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]


class LuCI(unittest.TestCase):
    def run_case(self, *, complete=False, headless=False, failure='', missing_file=False, modern=False, version='4.2.8', pm='opkg', runtime=False, language=True, block=True):
        with tempfile.TemporaryDirectory() as tmp:
            p = Path(tmp)
            for d in ('usr/lib/lua/luci/controller', 'www/luci-static/ddnsto', 'usr/lib/lua/luci/model/cbi', 'usr/lib/lua/luci/view/ddnsto', 'usr/lib/lua/luci/i18n', 'flow', 'transaction'):
                (p / d).mkdir(parents=True)
            packages = ['ddnsto'] + ([] if headless else ['luci-base', 'luci-compat', 'block-mount'])
            if not block and 'block-mount' in packages:
                packages.remove('block-mount')
            if runtime or pm == 'apk':
                packages.append('luci-lua-runtime')
            if complete:
                packages += ['luci-app-ddnsto', 'luci-i18n-ddnsto-zh-cn']
                for f in ('controller/ddnsto.lua', 'model/cbi/ddnsto.lua', 'view/ddnsto/main.htm', 'i18n/ddnsto.zh-cn.lmo'):
                    (p / 'usr/lib/lua/luci' / f).write_text('ui')
                if not missing_file:
                    (p / 'www/luci-static/ddnsto/index.js').write_text('ui')
                if not language:
                    packages.remove('luci-i18n-ddnsto-zh-cn')
                    (p / 'usr/lib/lua/luci/i18n/ddnsto.zh-cn.lmo').unlink()
            if not headless and not modern:
                (p / 'usr/lib/lua/luci/cbi.lua').write_text('legacy runtime')
            (p / 'packages').write_text('\n'.join(packages) + '\n')
            (p / 'config').write_text('original account and identity')
            (p / 'binary').write_text('original executable')
            script = ''.join((ROOT / 'sources/ddnsto' / name).read_text() + '\n' for name in ('portable-files.sh', 'auto-install.sh', 'openwrt-lifecycle.sh', 'auto-openwrt.sh', 'openwrt-adapter.sh'))
            script = script.replace('/usr/lib/lua/luci', str(p / 'usr/lib/lua/luci'))
            module = ROOT / 'sources/ddnsto/openwrt-luci.sh'
            if module.exists():
                script += module.read_text().replace('/usr/lib/lua/luci', str(p / 'usr/lib/lua/luci')).replace('/www/luci-static/ddnsto', str(p / 'www/luci-static/ddnsto'))
            script += '''
arch=x86_64; package_manager=$PM; ENSURE_TOKEN=fixture; ZSETUP_BIN=native
DDNSTO_FLOW_DIR=$FIXTURE/flow; transaction_dir=$FIXTURE/transaction
binary=$FIXTURE/binary; config=$FIXTURE/config
uci() { :; }; ubus() { :; }; jsonfilter() { :; }
ddnsto_openwrt_paths() { :; }
ddnsto_ow_packages() { cat "$FIXTURE/packages"; }
ddnsto_ensure_ow_account() { :; }
ddnsto_ensure_ow_version() { printf '%s' "$CLIENT_VERSION"; }
ddnsto_pinned_version() { printf 4.2.8; }
ddnsto_machine_locked() { "$@"; }
ddnsto_ensure_ow_start() { ddnsto_flow_note starting; }
ddnsto_install() { echo unexpected-client-install >&2; return 99; }
ddnsto_openwrt_prepare() { pkg_ext=ipk; [ "$PM" != apk ] || pkg_ext=apk; }
installer_package_cache() { PACKAGE_CACHE=$FIXTURE/transaction; }
ddnsto_pinned_sha() { printf '%064d' 1; }
ddnsto_verified_download() {
    echo "download:$1" >> "$FIXTURE/actions"
    [ "$FAILURE" != download ] || return 11
    printf package > "$2"
}
installer_package_command() {
    printf 'pm:%s\\n' "$*" >> "$FIXTURE/actions"
    [ "$FAILURE" != install ] || return 17
    case "$*" in
        *luci-app-ddnsto*)
            printf 'luci-app-ddnsto\\n' >> "$FIXTURE/packages"
            for f in controller/ddnsto.lua model/cbi/ddnsto.lua view/ddnsto/main.htm; do printf ui > "$FIXTURE/usr/lib/lua/luci/$f"; done
            [ "$FAILURE" = verify ] || printf ui > "$FIXTURE/www/luci-static/ddnsto/index.js" ;;
        *luci-i18n-ddnsto*)
            printf 'luci-i18n-ddnsto-zh-cn\\n' >> "$FIXTURE/packages"
            printf ui > "$FIXTURE/usr/lib/lua/luci/i18n/ddnsto.zh-cn.lmo" ;;
        *luci-lua-runtime*) printf runtime > "$FIXTURE/usr/lib/lua/luci/cbi.lua" ;;
    esac
}
installer_transaction_finish() { :; }
ddnsto_ensure_openwrt
'''
            result = subprocess.run(['sh', '-eu', '-c', script], env=os.environ | {'FIXTURE': tmp, 'FAILURE': failure, 'CLIENT_VERSION': version, 'PM': pm}, text=True, capture_output=True)
            self.assertEqual((p / 'config').read_text(), 'original account and identity')
            self.assertEqual((p / 'binary').read_text(), 'original executable')
            actions = (p / 'actions').read_text() if (p / 'actions').exists() else ''
            events = (p / 'flow/events.log').read_text()
            return result, actions, events

    def test_same_version_missing_ui_is_repaired_without_client_install(self):
        r, actions, events = self.run_case()
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertIn('luci-app-ddnsto.ipk', actions)
        self.assertIn('openwrt/backup/luci-app-ddnsto.ipk', actions)
        self.assertNotIn('luci-i18n-ddnsto-zh-cn.ipk', actions)
        self.assertNotIn('luci-lua-runtime', actions)
        self.assertNotIn('ddnsto_x86', actions)
        self.assertIn('luci=ready', events)

    def test_modern_ui_does_not_require_block_mount(self):
        r, actions, events = self.run_case(pm='apk', block=False)
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertIn('luci-app-ddnsto.apk', actions)
        self.assertIn('luci=ready', events)

    def test_tmpfs_ui_budget_includes_larger_r4_package(self):
        script = f"""
set -eu
. "{ROOT}/lib/install-storage.sh"
. "{ROOT}/sources/ddnsto/product-pins.sh"
. "{ROOT}/sources/ddnsto/openwrt-adapter.sh"
. "{ROOT}/sources/ddnsto/openwrt-luci.sh"
package_manager=apk; ZSETUP_BIN=probe
probe() {{ printf true; }}
ddnsto_openwrt_database_bytes() {{ printf 550000; }}
LUCI_APP_NEEDED=1; LUCI_LANGUAGE_NEEDED=1
ddnsto_luci_plan
[ "$OW_REQUIRED_BYTES" = 1074288 ]
[ "$OW_REQUIRED_BYTES" -gt 800000 ]
[ "$OW_TEMP_REQUIRED_BYTES" -gt "$OW_REQUIRED_BYTES" ]
"""
        r = subprocess.run(['sh', '-c', script], text=True, capture_output=True)
        self.assertEqual(r.returncode, 0, r.stderr)

    def test_complete_install_is_noop(self):
        r, actions, events = self.run_case(complete=True)
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertEqual(actions, '')

    def test_missing_page_file_is_repaired(self):
        r, actions, _ = self.run_case(complete=True, missing_file=True)
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertIn('luci-app-ddnsto.ipk', actions)
        self.assertNotIn('luci-i18n-ddnsto-zh-cn.ipk', actions)

    def test_headless_does_not_install_luci(self):
        r, actions, events = self.run_case(headless=True)
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertEqual(actions, '')
        self.assertIn('luci=not_applicable', events)

    def test_failures_are_explicit_without_erasing_started_state(self):
        for failure in ('download', 'install', 'verify'):
            with self.subTest(failure=failure):
                r, _, events = self.run_case(failure=failure)
                self.assertNotEqual(r.returncode, 0)
                self.assertIn('E_LUCI', r.stderr)
                self.assertIn('stage=started', events)

    def test_newer_client_is_not_downgraded_for_ui(self):
        r, actions, _ = self.run_case(version='4.2.9')
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertIn('luci-app-ddnsto.ipk', actions)
        self.assertNotIn('ddnsto_x86', actions)

    def test_apk_ui_uses_apk_packages(self):
        r, actions, _ = self.run_case(pm='apk')
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertIn('luci-app-ddnsto.apk', actions)

    def test_modern_luci_requires_manual_system_runtime(self):
        r, actions, events = self.run_case(modern=True)
        self.assertNotEqual(r.returncode, 0, r.stderr)
        self.assertNotIn('install luci-compat', actions)
        self.assertIn('luci=failed', events)
        self.assertIn('opkg install', r.stderr)
        self.assertNotIn('openwrt/backup/', actions)

    def test_legacy_page_does_not_require_new_language_package(self):
        # The verified legacy UI embeds Chinese strings; absent translation
        # package must not force a new UI dependency chain on old firmware.
        r, actions, _ = self.run_case()
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertNotIn('luci-i18n', actions)

    def test_user_manually_installed_legacy_page_is_preserved(self):
        r, actions, _ = self.run_case(complete=True, language=False)
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertEqual(actions, '')

    def test_split_runtime_keeps_modern_package(self):
        r, actions, _ = self.run_case(runtime=True)
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertIn('download:openwrt/luci/4.2.8-r4/r1/luci-app-ddnsto.ipk', actions)
        self.assertNotIn('openwrt/backup/', actions)

    def test_missing_runtime_dependency_is_explicit(self):
        r, _, events = self.run_case(modern=True, failure='install')
        self.assertNotEqual(r.returncode, 0)
        self.assertIn('E_LUCI_DEPENDENCY', r.stderr)
        self.assertIn('stage=started', events)

    def test_legacy_cbi_does_not_bypass_package_dependencies(self):
        r, actions, _ = self.run_case(failure='install')
        self.assertNotEqual(r.returncode, 0)
        self.assertNotIn('luci-lua-runtime', r.stderr)
        self.assertNotIn('--force-depends', actions)

    def test_ui_budget_does_not_include_main_client(self):
        script = f'''
set -eu
. "{ROOT}/sources/ddnsto/product-pins.sh"
. "{ROOT}/sources/ddnsto/openwrt-adapter.sh"
. "{ROOT}/sources/ddnsto/openwrt-luci.sh"
ZSETUP_WORK_DIR=/fixture
package_manager=opkg
installer_space_budget() {{
    [ "$1" = 94608 ] && [ "$2" = 434176 ] && [ "$3" = 94608 ] || return 99
    INSTALLER_REQUIRED_BYTES=4716396
}}
ddnsto_luci_plan
[ "$OW_REQUIRED_BYTES" = 4716396 ]
'''
        r = subprocess.run(['sh', '-c', script], text=True, capture_output=True)
        self.assertEqual(r.returncode, 0, r.stderr)

    def test_fresh_install_uses_legacy_package_without_feed_update(self):
        with tempfile.TemporaryDirectory() as tmp:
            p = Path(tmp)
            (p / 'cbi.lua').write_text('legacy')
            script = '\n'.join((ROOT / 'sources/ddnsto' / name).read_text() for name in
                               ('business.sh', 'product-pins.sh', 'openwrt-adapter.sh', 'openwrt-lifecycle.sh', 'openwrt-luci.sh'))
            script = script.replace('/usr/lib/lua/luci/cbi.lua', str(p / 'cbi.lua'))
            script += '''
package_manager=opkg; pkg_ext=ipk; arch=x86_64; package_arch=x86_64
SELECTED_VERSION=standard; OW_REQUIRED_BYTES=20000000; transaction_dir=$1; ZSETUP_BIN=native
ddnsto_ow_packages() { printf 'luci-base\\nblock-mount\\n'; }
status() { :; }
installer_package_cache() { PACKAGE_CACHE=$transaction_dir; }
ddnsto_verified_download() { printf 'download:%s\\n' "$1"; }
installer_package_command() { printf 'pm:%s\\n' "$*"; [ "$1" != query ]; }
installer_exec_native() { :; }
ddnsto_openwrt_apply() { ddnsto_openwrt_apply_packages; }
ddnsto_luci_select
ddnsto_openwrt
'''
            r = subprocess.run(['sh', '-eu', '-c', script, 'test', tmp], text=True, capture_output=True)
            self.assertEqual(r.returncode, 0, r.stderr)
            self.assertIn('download:openwrt/backup/luci-app-ddnsto.ipk', r.stdout)
            self.assertNotIn('luci-lua-runtime', r.stdout)
            self.assertNotIn('luci-i18n', r.stdout)
            self.assertNotIn('pm:update', r.stdout)

    def test_final_result_preserves_verified_start_on_ui_failure(self):
        with tempfile.TemporaryDirectory() as tmp:
            p = Path(tmp)
            (p / 'state').write_text('started\n')
            (p / 'reason').write_text('E_LUCI_INSTALL\nUI failed\nRetry\n')
            script = f'. "{ROOT}/sources/ddnsto/auto-install.sh"\nDDNSTO_FLOW_DIR="$1"\nddnsto_flow_finish 2'
            r = subprocess.run(['sh', '-eu', '-c', script, 'test', tmp], text=True, capture_output=True)
            self.assertEqual(r.returncode, 2)
            self.assertIn('客户端已安装并确认启动', r.stderr)
            self.assertNotIn('启动失败', r.stderr)


if __name__ == '__main__':
    unittest.main()
