import subprocess
import unittest
from pathlib import Path
ROOT = Path(__file__).resolve().parents[1]
class LuCIImmutable(unittest.TestCase):
    def test_selected_luci_paths_have_reviewed_digest_and_budget(self):
        for ext,manager in [('ipk','opkg'),('apk','apk')]:
            with self.subTest(ext=ext):
                script = f'''set -eu
. "{ROOT}/sources/ddnsto/product-pins.sh"
. "{ROOT}/sources/ddnsto/openwrt-adapter.sh"
pkg_ext={ext}; package_manager={manager}
ddnsto_ow_packages() {{ :; }}
ddnsto_ow_has_package() {{ return 0; }}
ddnsto_luci_select
for path in "$LUCI_APP_PATH" "$LUCI_LANGUAGE_PATH"; do
 printf '%s ' "$path"; ddnsto_pinned_sha "$path"; ddnsto_pinned_package_sizes "$path"
done
'''
                p=subprocess.run(['sh','-c',script],text=True,capture_output=True)
                self.assertEqual(p.returncode,0,p.stderr)
                self.assertIn(f'openwrt/luci/4.2.8-r4/r1/luci-app-ddnsto.{ext} ',p.stdout)
                self.assertIn(f'openwrt/luci/4.2.8-r4/r1/luci-i18n-ddnsto-zh-cn.{ext} ',p.stdout)
