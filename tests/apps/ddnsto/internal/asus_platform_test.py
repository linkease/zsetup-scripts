"""ASUS routing decisions only; never execute a vendor installer."""
from pathlib import Path
import subprocess
import unittest

MODULE = Path(__file__).resolve().parents[4] / 'sources/ddnsto' / "asus-platform.sh"


class AsusPlatformTest(unittest.TestCase):
    def select(self, model="RT-AX86U", kernel="4.1.52", arch="aarch64",
               source="https://rogsoft.ddnsto.com"):
        self.assertTrue(MODULE.is_file(), "ASUS channel selector is not implemented")
        return subprocess.run(
            ["sh", "-eu", "-c", '. "$1"; shift; ddnsto_asus_channel "$@"',
             "test", str(MODULE), model, kernel, arch, source],
            capture_output=True, text=True, timeout=3)

    def test_six_channels(self):
        cases = [
            ("RT-AX86U", "4.1.52", "aarch64", "rogsoft"),
            ("RT-AC68U", "2.6.36.4", "armv7l", "armsoft"),
            ("TX-AX6000", "5.4.0", "aarch64", "mtksoft"),
            ("ZenWiFi_BD4", "4.4.60", "armv7l", "ipq32soft"),
            ("TUF_6500", "4.4.60", "aarch64", "ipq64soft"),
            ("RT-AX89X", "4.4.60", "aarch64", "qcasoft"),
        ]
        for model, kernel, arch, channel in cases:
            with self.subTest(channel=channel):
                result = self.select(model, kernel, arch, f"https://{channel}.ddnsto.com")
                self.assertEqual(result.returncode, 0, result.stderr)
                self.assertEqual(result.stdout.strip(), channel)

    def test_all_known_mtk_models_without_channel(self):
        for model in ("TX-AX6000", "TUF-AX4200Q", "RT-AX57_Go", "GS7",
                      "ZenWiFi_BT8P", "GS7_Air", "GS-BE7200X"):
            result = self.select(model=model, source="")
            self.assertEqual(result.stdout.strip(), "mtksoft")
            self.assertEqual(result.returncode, 0)

    def test_channel_conflict_fails_closed(self):
        result = self.select(model="TX-AX6000")
        self.assertNotEqual(result.returncode, 0)
        self.assertEqual(result.stdout, "")

    def test_architecture_is_not_a_channel(self):
        result = self.select(model="unknown", source="")
        self.assertNotEqual(result.returncode, 0)

    def test_untrusted_source_is_not_used(self):
        for source in ("http://rogsoft.ddnsto.com", "https://evil.example/rogsoft",
                       "https://rogsoft.ddnsto.com.evil.example", "$(touch /tmp/not-run)"):
            self.assertNotEqual(self.select(source=source).returncode, 0)

    def test_modern_channel_rejects_legacy_kernel(self):
        self.assertNotEqual(self.select(kernel="2.6.36", arch="armv7l").returncode, 0)

    def test_armsoft_rejects_modern_kernel_and_arm64(self):
        self.assertNotEqual(self.select(source="https://armsoft.ddnsto.com").returncode, 0)
        self.assertNotEqual(self.select(kernel="2.6.36", source="https://armsoft.ddnsto.com").returncode, 0)

    def test_unknown_kernel_and_architecture_rejected(self):
        for kernel, arch in (("unknown", "aarch64"), ("3.10.0", "aarch64"),
                             ("4.1.52", "mips"), ("4.1.52", "x86_64")):
            self.assertNotEqual(self.select(kernel=kernel, arch=arch).returncode, 0)

    def test_malformed_kernel_rejected_without_output(self):
        for kernel in ("4.1garbage", "5.", "6..1", "4.01.1", "4.1.52/evil"):
            result = self.select(kernel=kernel)
            self.assertEqual(result.returncode, 2, kernel)
            self.assertEqual(result.stdout, "")

    def test_vendor_kernel_suffix_and_source_slash(self):
        result = self.select(kernel="4.1.52-vendor+", source="https://rogsoft.ddnsto.com/")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(result.stdout.strip(), "rogsoft")

    def test_unknown_model_requires_verified_caller_and_channel_hint(self):
        # The pure selector is not a firmware identity/authenticity check.
        result = self.select(model="future-model")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(result.stdout.strip(), "rogsoft")

    def test_exact_reviewed_package_pins(self):
        expected = {
            "rogsoft": ("hnd", 8220440, "15de1f64831d0344ea0892263fd06538119d60cbcde6caa95c900e3abf410a60"),
            "armsoft": ("arm384", 3430887, "8e0ff71269b8ba8674427896310d99309d97eae92b007d97cb968eb1d880664d"),
            "mtksoft": ("mtk", 8220447, "68ae50a4edfdbb27a75def66b59f98117e31b50999341e7b94c2c3df2ed1f21c"),
            "ipq32soft": ("ipq32", 8220443, "505f6ffe1bbac0c6dea80b1bea6b4acee0bb2a23d64dbc621924824d1d42e458"),
            "ipq64soft": ("ipq64", 8220443, "23a281c9e84a393d3c2480f8fe471ab9e5febaeff68a2cf2098be4d770e5c478"),
            "qcasoft": ("qca", 8220447, "58fe6304b891de40ce684230db90ff8eff0238ea0d518f250306166d8653d418"),
        }
        for channel, (marker, size, sha) in expected.items():
            result = subprocess.run(
                ["sh", "-eu", "-c", '. "$1"; ddnsto_asus_package "$2"',
                 "test", str(MODULE), channel], capture_output=True, text=True)
            self.assertEqual(result.returncode, 0, result.stderr)
            self.assertEqual(result.stdout.split(), [
                f"https://asusgo.koolcenter.com/{channel}/ddnsto/ddnsto.tar.gz",
                ("4.2.8" if channel == "armsoft" else "4.2.9"), marker, str(size), sha])

    def test_unknown_channel_cannot_form_download_url(self):
        result = subprocess.run(
            ["sh", "-eu", "-c", '. "$1"; ddnsto_asus_package "$2"',
             "test", str(MODULE), "../../evil"], capture_output=True, text=True)
        self.assertEqual(result.returncode, 2)
        self.assertEqual(result.stdout, "")

    def test_versions_follow_channel_not_shared_assumption(self):
        for channel in ('rogsoft', 'armsoft', 'mtksoft', 'ipq32soft', 'ipq64soft', 'qcasoft'):
            result = subprocess.run(['sh', '-eu', '-c', '. "$1"; ddnsto_asus_version "$2"',
                'test', str(MODULE), channel], text=True, capture_output=True)
            self.assertEqual(result.returncode, 0, result.stderr)
            self.assertEqual(result.stdout.strip(), '4.2.8' if channel == 'armsoft' else '4.2.9')

    def test_recommendation_resolves_unknown_channel_before_version_gate(self):
        r = subprocess.run(['sh', '-eu', '-c', '''
. "$1"; . "$2"
unset ASUS_CHANNEL
ddnsto_asus_facts() { ASUS_CHANNEL=armsoft; }
ddnsto_recommended_version asus
''', 'test', str(MODULE), str(MODULE.with_name('product-pins.sh'))], text=True, capture_output=True)
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertEqual(r.stdout.strip(), '4.2.8')


if __name__ == "__main__":
    unittest.main()
