"""Modern reviewed packages use immutable paths; legacy routing stays unchanged."""
import json
from pathlib import Path
import subprocess
import unittest

ROOT = Path(__file__).resolve().parents[4]
MODULE = ROOT / 'sources/ddnsto/asus-platform.sh'


class AsusImmutableUrlTests(unittest.TestCase):
    def test_modern_channels_use_versioned_release_paths(self):
        version = json.loads((ROOT / 'sources/ddnsto/platform-releases.json').read_text())['platforms']['asus']['client_version']
        for channel in ('rogsoft', 'mtksoft', 'ipq32soft', 'ipq64soft', 'qcasoft'):
            with self.subTest(channel=channel):
                result = subprocess.run(['sh', '-eu', '-c', '. "$1"; ddnsto_asus_package "$2"',
                    'test', str(MODULE), channel], text=True, capture_output=True, check=True)
                self.assertEqual(result.stdout.splitlines()[0],
                    'https://fw.koolcenter.com/binary/ddnsto/merlin/' + channel + '/' + version + '/r1/ddnsto.tar.gz')

    def test_legacy_armsoft_keeps_reviewed_source_and_version(self):
        result = subprocess.run(['sh', '-eu', '-c', '. "$1"; ddnsto_asus_package armsoft',
            'test', str(MODULE)], text=True, capture_output=True, check=True)
        self.assertEqual(result.stdout.splitlines()[:2],
            ['https://asusgo.koolcenter.com/armsoft/ddnsto/ddnsto.tar.gz', '4.2.8'])


if __name__ == '__main__':
    unittest.main()
