"""Byte-level arguments through the generated entry, before native bootstrap."""
import os
from pathlib import Path
import subprocess
import sys
import unittest

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / 'scripts'))
import build


class EntryToken(unittest.TestCase):
    def run_entry(self, args):
        app = build.read_application(ROOT / 'apps/ddnsto')
        entry = build.posix_entry(ROOT, app)
        # Stop at the actual native-bootstrap boundary; no network or installation.
        entry = entry.replace('ACTIVE_ZSETUP=$(ddnsto_entry_wait',
                              'printf "bootstrap_reached\\n"; exit 91\nACTIVE_ZSETUP=$(ddnsto_entry_wait')
        return subprocess.run([b'sh', b'-s', b'--', *args], input=entry.encode(),
                              capture_output=True, env=dict(os.environ, LC_ALL='C'))

    def test_invalid_token_stops_before_native_without_echo(self):
        for value in (b'\xe4\xbd11111111-2222-4333-8444-555555555555',
                      '你11111111-2222-4333-8444-555555555555'.encode(), b' bad ', b''):
            for args in ([b'--token', value], [b'--token=' + value]):
                with self.subTest(value=value, form=args[0]):
                    r = self.run_entry(args)
                    self.assertEqual(r.returncode, 2, r.stderr)
                    self.assertIn(b'E_TOKEN', r.stderr)
                    self.assertNotIn(b'bootstrap_reached', r.stdout)
                    if value:
                        self.assertNotIn(value, r.stdout + r.stderr)

    def test_missing_value_is_clear(self):
        r = self.run_entry([b'--token'])
        self.assertEqual(r.returncode, 2)
        self.assertIn(b'E_TOKEN', r.stderr)

    def test_valid_token_and_tokenless_actions_reach_bootstrap(self):
        for args in ([b'--token', b'11111111-2222-4333-8444-555555555555'],
                     [b'--token=abc_123-DEF'], [b'--action', b'status'],
                     [b'--token-file', '/tmp/令牌'.encode()], [b'--help']):
            r = self.run_entry(args)
            self.assertEqual(r.returncode, 91, r.stderr)


if __name__ == '__main__':
    unittest.main()
