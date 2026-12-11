"""Exercise the real OpenWrt planner without installing packages or services."""
import os
from pathlib import Path
import subprocess
import unittest

ROOT = Path(__file__).resolve().parents[1]


class BudgetTests(unittest.TestCase):
    def plan(self, available=200 * 1048576, memory=2048, force='', arch='aarch64', manager='apk', tmp_memory='false', tmp_available=200 * 1048576, work='', database=512000, current='', known_zig='0', reinstall='0'):
        script = 'set -eu\n' + ''.join(f'. "{ROOT / p}"\n' for p in (
            'lib/install-storage.sh', 'sources/ddnsto/product-pins.sh', 'sources/ddnsto/auto-install.sh',
            'sources/ddnsto/openwrt-adapter.sh')) + '''
probe() {
    case "$2:$4" in
        /:available_bytes) echo "$AVAILABLE" ;;
        /tmp:memory_backed) echo "$TMP_MEMORY" ;;
        /tmp:available_bytes) echo "$TMP_AVAILABLE" ;;
        *) return 99 ;;
    esac
}
ZSETUP_BIN=probe
status() { printf '%s\\n' "$*" >&2; }
ddnsto_error() { status "$@"; }
ddnsto_openwrt_existing_zig() { [ "$KNOWN_ZIG" = 1 ]; }
ddnsto_openwrt_database_bytes() { printf '%s\\n' "$DATABASE"; }
ddnsto_reinstall_eligible() { [ "$REINSTALL" = 1 ]; }
ddnsto_openwrt_plan
printf '%s %s %s %s\\n' "$SELECTED_VERSION" "$OW_DOWNLOAD_BYTES" "$OW_EXPANDED_BYTES" "$OW_REQUIRED_BYTES"
'''
        return subprocess.run(['sh', '-c', script], text=True, capture_output=True,
            env=os.environ | dict(AVAILABLE=str(available), DDNSTO_MEM_MB=str(memory),
                                  FORCE_VERSION=force, arch=arch, package_manager=manager,
                                  TMP_MEMORY=tmp_memory, TMP_AVAILABLE=str(tmp_available),
                                  installer_work_dir=work, ZSETUP_WORK_DIR='', DATABASE=str(database), ensure_current=current, KNOWN_ZIG=known_zig, REINSTALL=reinstall))

    def test_reinstall_keeps_preparation_and_extra_memory_budget(self):
        opts = dict(available=1080*1024, current='4.2.2', known_zig='1', tmp_memory='true', reinstall='1')
        r=self.plan(**opts)
        self.assertEqual(r.returncode, 0, r.stderr)
        variant,download,expanded,budget=r.stdout.split()
        self.assertEqual(variant, 'zig')
        self.assertGreater(int(download), 905932+794329+75277+1294)
        self.assertEqual(int(budget), 512000+65536)
        r=self.plan(**(opts|{'available':100000}))
        self.assertEqual(r.returncode,12)
        r=self.plan(**(opts|{'tmp_available':8*1048576}))
        self.assertEqual(r.returncode,12)

    def test_zig_429_uses_memory_staging_with_sufficient_flash(self):
        result = self.plan(available=2500 * 1024, memory=484, tmp_memory='true')
        self.assertEqual(result.returncode, 0, result.stderr)
        variant, download, expanded, budget = result.stdout.split()
        self.assertEqual(variant, 'zig')
        self.assertLess(int(budget), 2500 * 1024)
        self.assertGreater(int(budget), int(expanded) + 512000)
        self.assertIn('4.2.9', result.stderr)

    def test_arm64_429_does_not_silently_fall_back_to_422_when_flash_is_short(self):
        result = self.plan(available=2112 * 1024, memory=484, tmp_memory='true')
        self.assertEqual(result.returncode, 12, result.stderr)
        self.assertNotIn('选择 zig 4.2.2', result.stderr)

    def test_existing_zig_stays_zig_even_with_ample_flash(self):
        result = self.plan(current='4.2.2', known_zig='1', tmp_memory='true')
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertTrue(result.stdout.startswith('zig '), result.stdout)
        self.assertIn('4.2.9', result.stderr)

    def test_current_and_previously_shipped_zig_are_recognized_by_hash(self):
        script = f"""
set -eu
. "{ROOT}/sources/ddnsto/product-pins.sh"
. "{ROOT}/sources/ddnsto/openwrt-adapter.sh"
arch=aarch64; ZSETUP_BIN=probe
DDNSTO_OPENWRT_BIN_PATH="{ROOT}/sources/ddnsto/product-pins.sh"
probe() {{ printf '%s' "$ACTUAL"; }}
ACTUAL=$(ddnsto_openwrt_zig_sha "$arch"); ddnsto_openwrt_existing_zig
ACTUAL=$(ddnsto_openwrt_legacy_zig_sha "$arch"); ddnsto_openwrt_existing_zig
ACTUAL=unknown
if ddnsto_openwrt_existing_zig; then exit 99; fi
"""
        r = subprocess.run(['sh', '-c', script], text=True, capture_output=True)
        self.assertEqual(r.returncode, 0, r.stderr)

    def test_zig_needs_proven_tmpfs_and_sufficient_ram(self):
        for opts in ({'tmp_memory':'false'}, {'tmp_memory':'true','tmp_available':1048576}):
            result = self.plan(available=2112 * 1024, **opts)
            self.assertEqual(result.returncode, 12, result.stderr)

    def test_zig_budget_accounts_for_package_database_and_reserve(self):
        result = self.plan(available=2112 * 1024, tmp_memory='true', database=1048576)
        self.assertEqual(result.returncode, 12, result.stderr)

    def test_low_space_never_downgrades_installed_client(self):
        result = self.plan(available=2112 * 1024, tmp_memory='true', current='4.3.0')
        self.assertEqual(result.returncode, 12, result.stderr)

    def test_tmpfs_separates_persistent_budget(self):
        result = self.plan(memory=256, tmp_memory='true', available=25 * 1048576)
        self.assertEqual(result.returncode, 0, result.stderr)
        _, _, expanded, budget = result.stdout.split()
        subtotal = int(expanded) + 4194304
        self.assertEqual(int(budget), subtotal + (subtotal + 9) // 10 + 8388608)
        self.assertIn('临时空间预算', result.stderr)

    def test_tmpfs_shortage_reports_tmp_before_installation(self):
        result = self.plan(tmp_memory='true', tmp_available=1)
        self.assertEqual(result.returncode, 12, result.stderr)
        self.assertIn('路径 /tmp', result.stderr)

    def test_low_tmp_space_also_selects_smaller_lite(self):
        lite_combined = int(self.plan(force='lite').stdout.split()[3])
        result = self.plan(tmp_memory='true', tmp_available=lite_combined)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertTrue(result.stdout.startswith('lite '), result.stdout)

    def test_explicit_work_directory_preserves_combined_budget(self):
        result = self.plan(tmp_memory='true', work='/custom/work')
        original = self.plan()
        self.assertEqual(result.stdout, original.stdout)

    def test_unknown_tmp_backing_keeps_persistent_plan(self):
        self.assertEqual(self.plan(tmp_memory='unknown').stdout, self.plan().stdout)

    def test_aarch64_apk_budget_comes_from_all_three_packages(self):
        result = self.plan()
        self.assertEqual(result.returncode, 0, result.stderr)
        variant, download, expanded, budget = result.stdout.split()
        self.assertEqual(variant, 'standard')
        self.assertEqual(int(download), 4434096 + 75277 + 1294)
        self.assertEqual(int(expanded), 11149312 + 327680 + 40960)
        subtotal = int(download) * 2 + int(expanded) + 4194304
        self.assertEqual(int(budget), subtotal + (subtotal + 9) // 10 + 8388608)
        self.assertLess(int(budget), 40 * 1048576)

    def test_low_space_selects_lite_even_on_high_memory_router(self):
        standard = self.plan()
        lite = self.plan(force='lite')
        self.assertEqual(standard.returncode, 0, standard.stderr)
        self.assertEqual(lite.returncode, 0, lite.stderr)
        threshold = int(lite.stdout.split()[3])
        self.assertLess(threshold, int(standard.stdout.split()[3]))
        result = self.plan(available=threshold)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertTrue(result.stdout.startswith('lite '), result.stdout)
        self.assertIn('空间', result.stderr)
        result = self.plan(available=threshold - 1)
        self.assertEqual(result.returncode, 12, result.stderr)
        self.assertIn('E_SPACE', result.stderr)

    def test_explicit_standard_is_not_silently_replaced(self):
        result = self.plan(available=1, force='standard')
        self.assertEqual(result.returncode, 12, result.stderr)
        self.assertIn('E_SPACE', result.stderr)

    def test_existing_memory_preference_is_preserved(self):
        result = self.plan(memory=256)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertTrue(result.stdout.startswith('lite '))

    def test_larger_lite_exception_is_not_used_as_space_fallback(self):
        standard = self.plan(arch='mipsel', force='standard')
        lite = self.plan(arch='mipsel', force='lite')
        self.assertEqual(standard.returncode, 0, standard.stderr)
        self.assertEqual(lite.returncode, 0, lite.stderr)
        self.assertGreater(int(lite.stdout.split()[3]), int(standard.stdout.split()[3]))
        result = self.plan(arch='mipsel', available=int(standard.stdout.split()[3]) - 1)
        self.assertEqual(result.returncode, 12, result.stderr)
        self.assertNotIn('正在检查 lite', result.stderr)

    def test_all_package_architectures_and_managers_have_budgets(self):
        for arch in ('x86_64', 'aarch64', 'armv7', 'mipsel'):
            for manager in ('apk', 'opkg'):
                for force in ('lite', 'standard'):
                    with self.subTest(arch=arch, manager=manager, force=force):
                        result = self.plan(arch=arch, manager=manager, force=force)
                        self.assertEqual(result.returncode, 0, result.stderr)

    def test_unknown_space_and_unsupported_arch_fail_closed(self):
        self.assertEqual(self.plan(available='unknown').returncode, 12)
        self.assertNotEqual(self.plan(arch='mips').returncode, 0)


if __name__ == '__main__':
    unittest.main()
