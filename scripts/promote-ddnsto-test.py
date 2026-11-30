#!/usr/bin/env python3
"""Activate an already deployed test candidate; never upload or alter apps/."""
import argparse
import fcntl
import hashlib
import os
from pathlib import Path
import re
import tempfile
from urllib.request import urlopen

BASE = 'https://web.toany.net/ddnsto-candidates'


def sha(body):
    return hashlib.sha256(body).hexdigest()


def fetch_https(url):
    with urlopen(url, timeout=60) as response:
        if response.geturl() != url:
            raise ValueError('candidate must be served directly, without redirects')
        if 'no-store' not in response.headers.get('Cache-Control', ''):
            raise ValueError('candidate response must use Cache-Control: no-store')
        body = response.read(16 * 1024 * 1024 + 1)
        if len(body) > 16 * 1024 * 1024:
            raise ValueError('candidate file exceeds verification limit')
        return body


def promote(candidate, entry, expected, fetch=fetch_https):
    candidate, entry = Path(candidate), Path(entry)
    if not re.fullmatch(r'[A-Za-z0-9][A-Za-z0-9._-]*', candidate.name):
        raise ValueError('invalid candidate ID')
    if expected != 'absent' and not re.fullmatch(r'[a-f0-9]{64}', expected):
        raise ValueError('expected current SHA256 or absent is required')
    base = BASE + '/' + candidate.name
    manifest = (candidate / 'SHA256SUMS').read_bytes()
    if fetch(base + '/SHA256SUMS') != manifest:
        raise ValueError('public manifest differs from the deployed candidate')
    files = {}
    for line in manifest.decode('ascii').splitlines():
        match = re.fullmatch(r'([a-f0-9]{64})  ([A-Za-z0-9_./-]+)', line)
        if not match:
            raise ValueError('invalid manifest record')
        digest, name = match.groups()
        parts = name.split('/')
        if any(part in ('', '.', '..') for part in parts) or name in files:
            raise ValueError('unsafe or duplicate manifest path')
        path = candidate
        for part in parts:
            path = path / part
            if path.is_symlink():
                raise ValueError('candidate must not contain symlinks')
        body = path.read_bytes()
        if sha(body) != digest or fetch(base + '/' + name) != body:
            raise ValueError('local/public candidate mismatch: ' + name)
        files[name] = body
    body = files.get('ddnsto/install.sh', b'')
    if not body.startswith(b'#!/bin/sh\n') or base.encode() not in body:
        raise ValueError('entry is missing or not pinned to this candidate')
    entry.parent.mkdir(parents=True, exist_ok=True)
    # Serialize promotions and require the operator's previous digest. Keep
    # immutable candidates for rollback; activation never modifies their bytes.
    with (entry.parent / '.promotion.lock').open('a') as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        if entry.is_symlink():
            raise ValueError('stable entry must not be a symlink')
        current = sha(entry.read_bytes()) if entry.exists() else 'absent'
        if current != expected:
            raise ValueError('entry changed; inspect it before promoting again')
        with tempfile.NamedTemporaryFile(dir=entry.parent, prefix='.install-', delete=False) as tmp:
            temporary = Path(tmp.name)
            try:
                tmp.write(body)
                tmp.flush()
                os.fchmod(tmp.fileno(), 0o644)
                os.fsync(tmp.fileno())
                os.replace(temporary, entry)
            finally:
                temporary.unlink(missing_ok=True)
    return sha(body)


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--candidate', type=Path, required=True)
    parser.add_argument('--entry', type=Path, required=True)
    parser.add_argument('--expected-current', required=True, help='previous entry SHA256, or absent on first deployment')
    args = parser.parse_args()
    try:
        digest = promote(args.candidate, args.entry, args.expected_current)
        print('Activated candidate=' + args.candidate.name + ' sha256=' + digest)
        print('Verify https://web.toany.net/ddnsto-test/install.sh before announcing deployment.')
    except (ValueError, OSError) as error:
        parser.exit(1, str(error) + '\n')
