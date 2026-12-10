"""Legacy Linux config is data, never a receipt or executable permission grant."""
import json
import os
import shlex
from pathlib import Path
import subprocess
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]
MODULE = ROOT / 'sources/ddnsto/linux-legacy.sh'


class LegacyConfig(unittest.TestCase):
    def probe(self, content, mode=0o777, link=False):
        self.assertTrue(MODULE.exists(), 'legacy migration adapter missing')
        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp) / 'config'
            path.write_text(content)
            path.chmod(mode)
            if link:
                path.rename(Path(tmp) / 'target')
                path.symlink_to(Path(tmp) / 'target')
            script = f'. "{ROOT}/sources/ddnsto/portable-files.sh"\n. "{MODULE}"\n'
            script += '''
SERVICE_CONFIG=$FIXTURE
ENSURE_TOKEN=fixture-token
ddnsto_bootstrap_safe_ancestors() { return 0; }
# Fixture belongs to the test runner; production still requires root ownership.
ddnsto_stat() { case "$2" in %u) echo 0;; %h) stat -c %h "$3";; esac; }
ddnsto_legacy_config
'''
            result = subprocess.run(['sh', '-eu', '-c', script],
                                    env=os.environ | {'FIXTURE': str(path)},
                                    capture_output=True, text=True)
            self.assertEqual(path.read_text(), content)
            self.assertEqual(path.stat().st_mode & 0o777, mode)
            self.assertNotIn('fixture-token', result.stdout + result.stderr)
            return result

    def test_old_777_config_is_read_without_mutation(self):
        result = self.probe(json.dumps({'token': 'fixture-token', 'routeridx': 7, 'supplierCode': ''}))
        self.assertEqual(result.returncode, 0, result.stderr)

    def test_wrong_account_rejected(self):
        self.assertNotEqual(self.probe('{"token":"other"}').returncode, 0)

    def test_custom_config_rejected(self):
        self.assertNotEqual(self.probe('{"token":"fixture-token","bootConfigPath":"/elsewhere"}').returncode, 0)

    def test_symlink_rejected(self):
        self.assertNotEqual(self.probe('{"token":"fixture-token"}', link=True).returncode, 0)

    def test_invalid_and_oversize_rejected(self):
        for content in ('{}', '[]', '{broken', '{"token":"fixture-token"}\n{}', ' ' * 16385):
            with self.subTest(content=content[:40]):
                self.assertNotEqual(self.probe(content).returncode, 0)

    def test_register_preserves_identity_and_normalizes_only_config(self):
        self.assertTrue(MODULE.exists())
        with tempfile.TemporaryDirectory() as tmp:
            config = Path(tmp) / 'config'
            original = '{"token":"fixture-token","routeridx":7,"supplierCode":"old"}\n'
            config.write_text(original)
            config.chmod(0o777)
            (Path(tmp) / 'old-config').write_text(original)
            unit = Path(tmp) / 'unit'
            unit.write_text('[Service]\nExecStart=/usr/local/bin/ddnsto "run"\n')
            script = f'. "{MODULE}"\n' + '''
SERVICE_CONFIG=$FIXTURE/config
SERVICE_UNIT=$FIXTURE/unit
SERVICE_HAD_UNIT=1
transaction_dir=$FIXTURE
ZSETUP_BIN=fixture
installer_exec_native() { cp "$transaction_dir/old-config" "$SERVICE_CONFIG"; }
ddnsto_legacy_config() { return 0; }
ddnsto_managed_rewrite_unit() { printf rewritten > "$SERVICE_UNIT"; }
ddnsto_linux_register_environment() { return 0; }
ddnsto_layout_activate() { return 0; }
ddnsto_legacy_register
'''
            result = subprocess.run(['sh', '-eu', '-c', script], env=os.environ | {'FIXTURE': tmp}, capture_output=True, text=True)
            self.assertEqual(result.returncode, 0, result.stderr)
            self.assertEqual(config.read_text(), original)
            self.assertEqual(config.stat().st_mode & 0o777, 0o600)
            self.assertEqual(unit.read_text(), 'rewritten')

    def test_empty_service_probe_is_not_absence(self):
        self.assertTrue(MODULE.exists())
        script = f'. "{MODULE}"\n' + '''
ddnsto_managed_property() { return 0; }
ddnsto_legacy_service
'''
        result = subprocess.run(['sh', '-eu', '-c', script], capture_output=True, text=True)
        self.assertNotEqual(result.returncode, 0)


class LegacyService(unittest.TestCase):
    def test_alias_rejects_root_writes_to_unprotected_home(self):
        with tempfile.TemporaryDirectory() as tmp:
            native = Path(tmp) / 'native'
            native.write_text('#!/bin/sh\nprintf false\n')
            native.chmod(0o755)
            script = f'. "{MODULE}"\nZSETUP_BIN={shlex.quote(str(native))}\nSUDO_UID=0\nddnsto_legacy_alias_prepare\n'
            result = subprocess.run(['sh', '-eu', '-c', script], capture_output=True, text=True)
            self.assertEqual(result.returncode, 2, result.stderr)

    def probe(self, overrides=None, absent=False):
        with tempfile.TemporaryDirectory() as tmp:
            unit = Path(tmp) / 'unit'
            if not absent:
                unit.write_text('[Service]\nExecStart=/usr/local/bin/ddnsto "run"\n')
            native = Path(tmp) / 'native'
            native.write_text('#!/bin/sh\nprintf true\n')
            native.chmod(0o755)
            properties = {
                'LoadState': 'not-found' if absent else 'loaded',
                'FragmentPath': '' if absent else str(unit),
                'ActiveState': 'inactive' if absent else 'active',
                'NeedDaemonReload': 'no', 'UnitFileState': 'enabled',
                'ExecStart': '{ path=/usr/local/bin/ddnsto ; argv[]=/usr/local/bin/ddnsto run ; ignore_errors=no ; pid=500 ; }',
            } | (overrides or {})
            script = f'. "{MODULE}"\n'
            script += f'SERVICE_UNIT={shlex.quote(str(unit))}\nZSETUP_BIN={shlex.quote(str(native))}\nLEGACY_BINARY=/usr/local/bin/ddnsto\n'
            script += 'ddnsto_managed_property() { case "$1" in\n'
            script += ''.join(f'{key}) printf "%s\\n" {shlex.quote(value)};;\n' for key, value in properties.items())
            script += 'esac; }\nddnsto_legacy_service\n'
            return subprocess.run(['sh', '-eu', '-c', script], capture_output=True, text=True)

    def test_official_active_service(self):
        result = self.probe()
        self.assertEqual(result.returncode, 0, result.stderr)

    def test_official_stopped_service(self):
        result = self.probe({'ActiveState': 'inactive', 'UnitFileState': 'disabled'})
        self.assertEqual(result.returncode, 0, result.stderr)

    def test_explicitly_missing_service(self):
        result = self.probe(absent=True)
        self.assertEqual(result.returncode, 0, result.stderr)

    def test_unknown_or_custom_service_rejected(self):
        for overrides in ({'LoadState': ''}, {'LoadState': 'error'}, {'NeedDaemonReload': 'yes'},
                          {'FragmentPath': '/elsewhere/unit'}, {'ExecStartPre': '/bin/evil'},
                          {'DropInPaths': '/override.conf'}, {'Environment': 'LD_PRELOAD=/evil'},
                          {'ExecStart': 'other-command'}, {'ActiveState': 'activating'}):
            with self.subTest(overrides=overrides):
                self.assertNotEqual(self.probe(overrides).returncode, 0)


class LegacyTransaction(unittest.TestCase):
    def test_default_workflow_reaches_legacy_migration(self):
        with tempfile.TemporaryDirectory() as tmp:
            config = Path(tmp) / 'config'
            config.write_text('{"token":"fixture-token"}')
            # Map only fixed filesystem paths into the fixture. Keep actual
            # default-dispatch code, without accessing host system services.
            source = (ROOT / 'sources/ddnsto/auto-linux.sh').read_text().replace(
                '/etc/ddnsto/ddnsto-config.json', str(config)).replace('/run/systemd/system', tmp)
            script = source + '''
arch=x86_64
installer_layout() { INSTALLER_PREFIX=$FIXTURE/prefix; }
ddnsto_ensure_jq() { return 0; }
ddnsto_flow_error() { printf '%s\n' "$1"; return 2; }
ddnsto_legacy_migrate() { printf migrated; }
ddnsto_ensure_linux
'''
            result = subprocess.run(['sh', '-eu', '-c', script], env=os.environ | {'FIXTURE': tmp}, capture_output=True, text=True)
            self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
            self.assertEqual(result.stdout, 'migrated')

    def migration(self, failure=''):
        with tempfile.TemporaryDirectory() as tmp:
            base = Path(tmp)
            config = base / 'config'
            original = '{"token":"fixture-token","routeridx":7,"supplierCode":"legacy"}\n'
            config.write_text(original)
            config.chmod(0o777)
            (base / '.ddnsto_boot.cfg').write_text('device-identity')
            (base / 'unit').write_text('[Service]\nExecStart=/usr/local/bin/ddnsto "run"\n')
            (base / 'local/bin').mkdir(parents=True)
            old_binary = base / 'local/bin/ddnsto'
            old_binary.write_text('old-binary')
            old_binary.chmod(0o755)
            native = base / 'native'
            native.write_text('#!/bin/sh\n[ "$1" = storage ] || exit 99\nprintf "true\\n"\n')
            native.chmod(0o755)
            script = ''.join(f'. "{ROOT}/{p}"\n' for p in (
                'lib/install-storage.sh', 'lib/install-transaction.sh', 'lib/install-service.sh',
                'sources/ddnsto/managed-service.sh', 'sources/ddnsto/linux-legacy.sh'))
            script += (ROOT / 'sources/ddnsto/linux-layout.sh').read_text().replace(
                '/usr/local/bin/ddnsto', str(old_binary)).replace('/tmp/.ddnsto_boot.cfg', str(base / 'fallback-boot'))
            script += '''
SERVICE_APP=ddnsto SERVICE_NAME=com.linkease.ddnstoshell.service SERVICE_BACKEND=systemd
SERVICE_CONFIG=$FIXTURE/config SERVICE_UNIT=$FIXTURE/unit
INSTALLER_PREFIX=$FIXTURE/prefix INSTALLER_WORK_ROOT=$FIXTURE/work
INSTALLER_SCOPE=system
ZSETUP_BIN=$FIXTURE/native
ENSURE_TOKEN=fixture-token TOKEN=fixture-token
DDNSTO_ENSURE_ACTIVE=1 DDNSTO_LEGACY_MIGRATION=1
installer_require_root() { return 0; }
installer_policy() { INSTALLER_REQUIRED_BYTES=1; INSTALLER_RESERVE=0; }
installer_preflight() { return 0; }
installer_storage_check() { return 0; }
ddnsto_legacy_probe() { SERVICE_HAD_UNIT=1; SERVICE_WAS_ACTIVE=1; SERVICE_WAS_ENABLED=1; }
ddnsto_service_lock() { DDNSTO_GLOBAL_HELD=0; INSTALLER_CLEANUP_HOOK=ddnsto_managed_cleanup; }
ddnsto_managed_property() { printf inactive; }
ddnsto_legacy_config() { return 0; }
ddnsto_legacy_data() { return 0; }
ddnsto_linux_register_environment() { return 0; }
installer_service_manager() { printf '%s\n' "$1" >> "$FIXTURE/actions"; }
installer_exec_native() {
    shift
    case "$1" in
        capture) shift; [ "$1" = -o ]; dest=$2; shift 2
            while [ "$1" != -- ]; do shift; done; shift
            "$@" > "$dest" ;;
        *) return 99;;
    esac
}
ddnsto_linux() {
    [ "$FAILURE" != download ] || return 11
    SERVICE_VERSION=4.2.8 SERVICE_VERSION_DIR=$INSTALLER_PREFIX/versions/4.2.8
    SERVICE_EXEC=$SERVICE_VERSION_DIR/bin/ddnsto
    mkdir -p "$SERVICE_VERSION_DIR/bin"
    printf binary > "$SERVICE_EXEC"
    SERVICE_NEW_VERSION=1
    ddnsto_legacy_before_activate || return $?
    installer_service_activate
}
ddnsto_register() { ddnsto_legacy_register; }
ddnsto_service_health() {
    if [ "$FAILURE" = health ]; then
        printf mutated > "$FIXTURE/.ddnsto_boot.cfg"
        return 13
    fi
}
installer_service_definition() { return 0; }
installer_service_alias() { return 0; }
sleep() { return 0; }
status() { :; }
ddnsto_flow_note() { printf '%s\n' "$1" >> "$FIXTURE/stages"; }
ddnsto_pinned_version() { printf 4.2.8; }
ddnsto_legacy_migrate
'''
            result = subprocess.run(['sh', '-eu', '-c', script], env=os.environ | {'FIXTURE': tmp, 'FAILURE': failure}, capture_output=True, text=True)
            self.assertEqual(config.read_text(), original, result.stderr)
            self.assertEqual((base / '.ddnsto_boot.cfg').read_text(), 'device-identity', result.stderr)
            if failure:
                self.assertFalse(old_binary.is_symlink(), result.stderr)
                self.assertEqual(old_binary.read_text(), 'old-binary', result.stderr)
                self.assertEqual(result.returncode, 11 if failure == 'download' else 13, result.stderr)
                self.assertFalse((base / 'prefix/.managed').exists(), result.stderr)
                self.assertEqual(config.stat().st_mode & 0o777, 0o777)
                self.assertIn('/usr/local/bin/ddnsto', (base / 'unit').read_text())
            else:
                self.assertEqual(result.returncode, 0, result.stderr)
                self.assertTrue(old_binary.is_symlink(), 'migration left obsolete executable on PATH')
                self.assertEqual(os.readlink(old_binary), str(base / 'prefix/current/bin/ddnsto'))
                self.assertIn('run --config', (base / 'prefix/current/bin/.service-run').read_text())
                self.assertEqual(config.stat().st_mode & 0o777, 0o600)
                self.assertEqual((base / 'prefix/.managed').read_text(), 'ddnsto\n')
                self.assertEqual(os.readlink(base / 'prefix/current'), 'versions/4.2.8')
                self.assertEqual((base / 'stages').read_text().splitlines()[-1], 'started')
            if failure == 'download':
                self.assertFalse((base / 'actions').exists())
            elif failure == 'health':
                self.assertEqual((base / 'actions').read_text().splitlines()[-2:], ['start', 'is-active'])

    def test_success_preserves_account_and_identity(self):
        self.migration()

    def test_download_failure_does_not_stop_old_service(self):
        self.migration('download')

    def test_start_failure_restores_old_service_config_identity_and_marker(self):
        self.migration('health')


if __name__ == '__main__':
    unittest.main()
