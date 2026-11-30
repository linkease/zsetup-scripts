import hashlib
import importlib.util
from pathlib import Path
import tempfile
import shutil
import unittest

SCRIPT = Path(__file__).resolve().parents[1] / 'scripts/promote-ddnsto-test.py'


class PromotionTests(unittest.TestCase):
    def setUp(self):
        self.assertTrue(SCRIPT.exists(), 'test promotion tool is missing')
        spec = importlib.util.spec_from_file_location('promotion', SCRIPT)
        self.module = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(self.module)
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)
        self.candidate = self.root / 'candidates/release-1'
        self.candidate.mkdir(parents=True)
        self.entry = self.root / 'stable/install.sh'
        self.base = self.module.BASE + '/release-1'
        self.files = {
            'ddnsto/install.sh': ('#!/bin/sh\n# ' + self.base + '\n').encode(),
            'ddnsto/versions/0.3.8/install.sh': b'#!/bin/sh\nexit 0\n',
        }
        for name, body in self.files.items():
            path = self.candidate / name
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_bytes(body)
        manifest = ''.join(hashlib.sha256(body).hexdigest() + '  ' + name + '\n'
                           for name, body in self.files.items()).encode()
        (self.candidate / 'SHA256SUMS').write_bytes(manifest)
        self.files['SHA256SUMS'] = manifest

    def fetch(self, url):
        self.assertTrue(url.startswith(self.base + '/'))
        return self.files[url[len(self.base) + 1:]]

    def promote(self, expected='absent'):
        return self.module.promote(self.candidate, self.entry, expected, fetch=self.fetch)

    def test_copies_pinned_entry_only_after_verification(self):
        digest = self.promote()
        self.assertEqual(self.entry.read_bytes(), self.files['ddnsto/install.sh'])
        self.assertEqual(digest, hashlib.sha256(self.entry.read_bytes()).hexdigest())
        self.assertEqual(self.entry.stat().st_mode & 0o777, 0o644)

    def test_public_mismatch_does_not_replace_existing_entry(self):
        previous = self.promote()
        before = self.entry.read_bytes()
        self.files['ddnsto/versions/0.3.8/install.sh'] = b'corrupted'
        with self.assertRaises(ValueError):
            self.promote(previous)
        self.assertEqual(self.entry.read_bytes(), before)

    def test_local_corruption_is_rejected(self):
        (self.candidate / 'ddnsto/install.sh').write_bytes(b'bad')
        with self.assertRaises(ValueError):
            self.promote()
        self.assertFalse(self.entry.exists())

    def test_stale_expected_entry_is_rejected(self):
        self.promote()
        with self.assertRaises(ValueError):
            self.promote('absent')

    def test_reactivation_and_rollback_use_same_checked_operation(self):
        digest = self.promote()
        self.assertEqual(self.promote(digest), digest)
        old_candidate, old_base, old_files = self.candidate, self.base, dict(self.files)
        self.candidate = self.root / 'candidates/release-2'
        shutil.copytree(old_candidate, self.candidate)
        self.base = self.module.BASE + '/release-2'
        self.files['ddnsto/install.sh'] = ('#!/bin/sh\n# ' + self.base + '\n').encode()
        self.files['SHA256SUMS'] = ''.join(
            hashlib.sha256(value).hexdigest() + '  ' + name + '\n'
            for name, value in self.files.items() if name != 'SHA256SUMS').encode()
        for name, body in self.files.items():
            (self.candidate / name).write_bytes(body)
        newer = self.promote(digest)
        self.assertNotEqual(newer, digest)
        self.candidate, self.base, self.files = old_candidate, old_base, old_files
        self.assertEqual(self.promote(newer), digest)
        self.assertEqual(self.entry.read_bytes(), old_files['ddnsto/install.sh'])

    def test_unsafe_manifest_path_is_rejected(self):
        manifest = b'0' * 64 + b'  ../outside\n'
        (self.candidate / 'SHA256SUMS').write_bytes(manifest)
        self.files['SHA256SUMS'] = manifest
        with self.assertRaises(ValueError):
            self.promote()

    def test_wrong_candidate_binding_is_rejected(self):
        body = b'#!/bin/sh\n# https://run.ddnsto.com\n'
        self.files['ddnsto/install.sh'] = body
        (self.candidate / 'ddnsto/install.sh').write_bytes(body)
        manifest = ''.join(hashlib.sha256(value).hexdigest() + '  ' + name + '\n'
                           for name, value in self.files.items() if name != 'SHA256SUMS').encode()
        self.files['SHA256SUMS'] = manifest
        (self.candidate / 'SHA256SUMS').write_bytes(manifest)
        with self.assertRaises(ValueError):
            self.promote()


if __name__ == '__main__':
    unittest.main()
