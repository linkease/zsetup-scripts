"""One command, one data directory, transactional legacy command retirement."""
import os
from pathlib import Path
import subprocess
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]
MODULE = ROOT / 'sources/ddnsto/linux-layout.sh'


class Layout(unittest.TestCase):
    def scenario(self, body):
        self.assertTrue(MODULE.exists(), 'unified Linux layout missing')
        with tempfile.TemporaryDirectory() as tmp:
            base = Path(tmp)
            for name in ('prefix/current/bin', 'data', 'transaction', 'local/bin'):
                (base / name).mkdir(parents=True)
            (base / 'data/config.json').write_text('{"token":"fixture-token","routeridx":7,"supplierCode":"old"}')
            (base / 'local/bin/ddnsto').write_text('old-binary')
            (base / 'local/bin/ddnsto').chmod(0o755)
            (base / 'local/bin/.ddnsto_boot.cfg').write_text('identity')
            (base / 'prefix/current/bin/.service-run').write_text('old-wrapper')
            native = base / 'native'
            native.write_text('#!/bin/sh\nif [ "${4:-}" = effective_uid ]; then printf 0; else printf true; fi\n')
            native.chmod(0o755)
            source = MODULE.read_text().replace('/usr/local/bin/ddnsto', str(base / 'local/bin/ddnsto')).replace('/tmp/.ddnsto_boot.cfg', str(base / 'fallback-boot'))
            script = ''.join(f'. "{ROOT}/{p}"\n' for p in (
                'lib/install-service.sh', 'lib/install-bounds.sh',
                'sources/ddnsto/managed-service.sh', 'sources/ddnsto/linux-zig-service.sh',
                'sources/ddnsto/templates/business.sh.in')) + source + '''
INSTALLER_PREFIX=$FIXTURE/prefix
SERVICE_CONFIG=$FIXTURE/data/config.json
SERVICE_EXEC=$INSTALLER_PREFIX/current/bin/ddnsto
transaction_dir=$FIXTURE/transaction
ZSETUP_BIN=$FIXTURE/native
DDNSTO_LEGACY_MIGRATION=1
SERVICE_GOOD=0
ddnsto_legacy_data() { test -f "$1" && test ! -L "$1"; }
ddnsto_error() { printf '%s\n' "$*" >&2; }
installer_exec_native() {
    shift; [ "$1" = capture ]; shift; [ "$1" = -o ]; output=$2; shift 2
    while [ "$1" != -- ]; do shift; done; shift
    "$@" > "$output"
}
''' + body
            result = subprocess.run(['sh', '-eu', '-c', script], env=os.environ | {'FIXTURE': tmp}, capture_output=True, text=True)
            self.assertEqual(result.returncode, 0, result.stderr)
            return result.stdout

    def test_migration_unifies_command_and_moves_identity(self):
        self.scenario('''
ddnsto_layout_prepare
ddnsto_layout_activate
test -L "$FIXTURE/local/bin/ddnsto"
test "$(readlink "$FIXTURE/local/bin/ddnsto")" = "$INSTALLER_PREFIX/current/bin/ddnsto"
test "$(cat "$FIXTURE/data/.ddnsto_boot.cfg")" = identity
test ! -e "$FIXTURE/local/bin/.ddnsto_boot.cfg"
grep -F 'bootConfigPath:' "$FIXTURE/data/.ddnsto-standard.yaml"
grep -F "$INSTALLER_PREFIX/current/bin/ddnsto" "${SERVICE_EXEC%/*}/.service-run"
''')

    def test_failure_restores_old_command_wrapper_and_identity(self):
        self.scenario('''
ddnsto_layout_prepare
ddnsto_layout_activate
ddnsto_layout_restore
test ! -L "$FIXTURE/local/bin/ddnsto"
test "$(cat "$FIXTURE/local/bin/ddnsto")" = old-binary
test "$(cat "$FIXTURE/local/bin/.ddnsto_boot.cfg")" = identity
test ! -e "$FIXTURE/data/.ddnsto_boot.cfg"
test ! -e "$INSTALLER_PREFIX/command"
test "$(cat "${SERVICE_EXEC%/*}/.service-run")" = old-wrapper
''')

    def test_conflicting_identity_stops_before_changes(self):
        self.scenario('''
printf other > "$FIXTURE/data/.ddnsto_boot.cfg"
if ddnsto_layout_prepare; then exit 99; fi
test "$(cat "$FIXTURE/local/bin/ddnsto")" = old-binary
test ! -e "$INSTALLER_PREFIX/command"
''')

    def test_command_repeated_activation_does_not_restore_obsolete_binary(self):
        self.scenario('''
ddnsto_layout_prepare
ddnsto_layout_activate
SERVICE_GOOD=1
DDNSTO_LEGACY_MIGRATION=0
ddnsto_layout_prepare
ddnsto_layout_activate
SERVICE_GOOD=0
ddnsto_layout_restore
test -L "$FIXTURE/local/bin/ddnsto"
test "$(readlink "$FIXTURE/local/bin/ddnsto")" = "$INSTALLER_PREFIX/current/bin/ddnsto"
''')

    def test_upgrade_ignores_unrelated_tmp_identity(self):
        self.scenario('''
ddnsto_layout_prepare
ddnsto_layout_activate
DDNSTO_LEGACY_MIGRATION=0
printf unrelated > "$FIXTURE/fallback-boot"
ddnsto_layout_prepare
ddnsto_layout_activate
test "$(cat "$FIXTURE/fallback-boot")" = unrelated
test "$(cat "$FIXTURE/data/.ddnsto_boot.cfg")" = identity
''')

    def test_missing_alias_still_recognizes_layout_for_repair(self):
        self.scenario('''
ddnsto_layout_prepare
ddnsto_layout_activate
DDNSTO_LEGACY_MIGRATION=0
rm "$FIXTURE/local/bin/ddnsto"
ddnsto_layout_enabled
ddnsto_layout_prepare
ddnsto_layout_activate
test -L "$FIXTURE/local/bin/ddnsto"
''')

    def test_upgrade_does_not_overwrite_identity_updated_after_prepare(self):
        self.scenario('''
ddnsto_layout_prepare
ddnsto_layout_activate
DDNSTO_LEGACY_MIGRATION=0
ddnsto_layout_prepare
printf latest > "$FIXTURE/data/.ddnsto_boot.cfg"
ddnsto_layout_activate
test "$(cat "$FIXTURE/data/.ddnsto_boot.cfg")" = latest
''')

    def test_migration_preserves_last_identity_write_before_stop(self):
        self.scenario('''
ddnsto_layout_prepare
printf latest > "$FIXTURE/local/bin/.ddnsto_boot.cfg"
ddnsto_layout_activate
test "$(cat "$FIXTURE/data/.ddnsto_boot.cfg")" = latest
ddnsto_layout_restore
test "$(cat "$FIXTURE/local/bin/.ddnsto_boot.cfg")" = latest
''')

    def test_uninstall_removes_owned_command_but_failure_restores_it(self):
        self.scenario('''
ddnsto_layout_prepare
ddnsto_layout_activate
DDNSTO_LEGACY_MIGRATION=0
ddnsto_layout_prepare
ddnsto_layout_uninstall
test ! -L "$FIXTURE/local/bin/ddnsto"
test "$(cat "$FIXTURE/data/.ddnsto_boot.cfg")" = identity
ddnsto_layout_restore
test -L "$FIXTURE/local/bin/ddnsto"
''')

    def test_invalid_config_does_not_replace_runtime(self):
        self.scenario('''
ddnsto_layout_prepare
ddnsto_layout_activate
cp "$FIXTURE/data/.ddnsto-standard.yaml" "$FIXTURE/before"
printf '{"token":123}' > "$SERVICE_CONFIG"
if ddnsto_layout_refresh; then exit 99; fi
cmp "$FIXTURE/data/.ddnsto-standard.yaml" "$FIXTURE/before"
''')

    def test_receipt_and_start_accept_fixed_wrapper_and_refresh_config(self):
        self.scenario('''
ddnsto_layout_prepare
ddnsto_layout_activate
mkdir -p "$INSTALLER_PREFIX/versions"
mv "$INSTALLER_PREFIX/current" "$INSTALLER_PREFIX/versions/4.2.8"
ln -s versions/4.2.8 "$INSTALLER_PREFIX/current"
printf 'binary' > "$SERVICE_EXEC"
chmod 755 "$SERVICE_EXEC"
printf '.service-run\\nddnsto\\n' > "$INSTALLER_PREFIX/current/.files"
printf x86_64 > "$INSTALLER_PREFIX/current/.arch"
printf '%064d' 1 > "$INSTALLER_PREFIX/current/.artifact-sha256"
ddnsto_managed_receipt versions/4.2.8
printf '{"token":"new-account","routeridx":8}' > "$SERVICE_CONFIG"
ddnsto_service_before_start
grep -q 'userToken: "new-account"' "$FIXTURE/data/.ddnsto-standard.yaml"
grep -q 'routerIdx: 8' "$FIXTURE/data/.ddnsto-standard.yaml"
''')

    def test_update_register_keeps_fixed_wrapper_and_alias(self):
        self.scenario('''
ddnsto_layout_prepare
ddnsto_layout_activate
DDNSTO_LEGACY_MIGRATION=0
ddnsto_layout_prepare
SERVICE_EXEC=$INSTALLER_PREFIX/versions/new/bin/ddnsto
mkdir -p "${SERVICE_EXEC%/*}"
printf 'new-wrapper' > "${SERVICE_EXEC%/*}/.service-run"
ACTION=update
ddnsto_managed_rewrite_unit() { :; }
ddnsto_linux_register_environment() { :; }
ddnsto_register
test "$(cat "${SERVICE_EXEC%/*}/.service-run")" = "$(ddnsto_layout_wrapper)"
test -L "$FIXTURE/local/bin/ddnsto"
''')

    def lifecycle(self, action, failure=False):
        self.scenario(f'. "{ROOT}/lib/install-transaction.sh"\n' + '''
ddnsto_layout_prepare
ddnsto_layout_activate
DDNSTO_LEGACY_MIGRATION=0
mkdir -p "$INSTALLER_PREFIX/versions"
mv "$INSTALLER_PREFIX/current" "$INSTALLER_PREFIX/versions/4.2.8"
ln -s versions/4.2.8 "$INSTALLER_PREFIX/current"
printf ddnsto > "$INSTALLER_PREFIX/.managed"
SERVICE_EXEC=$INSTALLER_PREFIX/versions/4.2.8/bin/ddnsto
printf binary > "$SERVICE_EXEC"
SERVICE_UNIT=$FIXTURE/unit
printf old-unit > "$SERVICE_UNIT"
SERVICE_APP=ddnsto
ddnsto_managed_owned() {
    SERVICE_OLD=versions/4.2.8; SERVICE_HAD_UNIT=1
}
ddnsto_service_lock() { DDNSTO_GLOBAL_HELD=0; }
ddnsto_managed_effective() { managed_state=active; managed_enabled=enabled; }
ddnsto_managed_property() {
    case "$1" in
        ActiveState) printf inactive ;;
        LoadState) if [ -f "$SERVICE_UNIT" ]; then printf loaded; else printf not-found; fi ;;
        FragmentPath) if [ -f "$SERVICE_UNIT" ]; then printf '%s' "$SERVICE_UNIT"; fi ;;
    esac
}
ddnsto_managed_receipt() { test -d "$INSTALLER_PREFIX/$1"; }
installer_service_manager() { printf '%s\\n' "$1" >> "$FIXTURE/actions"; }
ddnsto_service_health() { [ "$FAIL_HEALTH" = 0 ]; }
''' + f'ACTION={action}; FAIL_HEALTH={int(failure)}\n' + '''
TOKEN=new-account
result=0
ddnsto_managed_write || result=$?
''' + ('''
test "$result" != 0
test -L "$FIXTURE/local/bin/ddnsto"
grep -q 'userToken: "fixture-token"' "$FIXTURE/data/.ddnsto-standard.yaml"
grep -q 'fixture-token' "$SERVICE_CONFIG"
''' if failure else ('''
test "$result" = 0
test ! -L "$FIXTURE/local/bin/ddnsto"
test ! -e "$INSTALLER_PREFIX/current"
test -f "$SERVICE_CONFIG"
for backup in "$INSTALLER_PREFIX"/.uninstalled.*; do
    test ! -e "$backup/versions"
done
''' if action == 'uninstall' else '''
test "$result" = 0
test -L "$FIXTURE/local/bin/ddnsto"
grep -q 'userToken: "new-account"' "$FIXTURE/data/.ddnsto-standard.yaml"
test "$(cat "$FIXTURE/data/.ddnsto_boot.cfg")" = identity
''')))

    def test_configure_refreshes_derived_runtime(self):
        self.lifecycle('configure')

    def test_failed_configure_restores_authoritative_and_derived_config(self):
        self.lifecycle('configure', failure=True)

    def test_uninstall_commits_without_retaining_binary_versions(self):
        self.lifecycle('uninstall')

    def test_successful_upgrade_keeps_only_current_and_previous(self):
        self.scenario('''
ddnsto_layout_prepare
ddnsto_layout_activate
DDNSTO_LEGACY_MIGRATION=0
mkdir -p "$INSTALLER_PREFIX/versions"
mv "$INSTALLER_PREFIX/current" "$INSTALLER_PREFIX/versions/4.2.8"
ln -s versions/4.2.8 "$INSTALLER_PREFIX/current"
ln -s versions/4.2.7 "$INSTALLER_PREFIX/previous"
for v in 4.2.6 4.2.7 4.2.8 4.2.9; do
    mkdir -p "$INSTALLER_PREFIX/versions/$v/bin"
    printf receipt > "$INSTALLER_PREFIX/versions/$v/.artifact-sha256"
done
ddnsto_layout_prepare
SERVICE_APP=ddnsto; ACTION=update
SERVICE_VERSION=4.2.9; SERVICE_OLD=versions/4.2.8
SERVICE_VERSION_DIR=$INSTALLER_PREFIX/versions/4.2.9
SERVICE_EXEC=$SERVICE_VERSION_DIR/bin/ddnsto
printf new-binary > "$SERVICE_EXEC"
SERVICE_HAD_UNIT=1; INSTALLER_RESERVE=0; SERVICE_COMMAND=$FIXTURE/local/bin/ddnsto
installer_storage_check() { :; }
installer_service_manager() { :; }
installer_service_definition() { :; }
installer_service_quote_unit() { :; }
installer_service_alias() { :; }
ddnsto_service_health() { :; }
ddnsto_managed_rewrite_unit() { :; }
ddnsto_linux_register_environment() { :; }
sleep() { :; }
status() { :; }
installer_service_activate
test "$(readlink "$INSTALLER_PREFIX/current")" = versions/4.2.9
test "$(readlink "$INSTALLER_PREFIX/previous")" = versions/4.2.8
test ! -d "$INSTALLER_PREFIX/versions/4.2.7"
test ! -d "$INSTALLER_PREFIX/versions/4.2.6"
test "$(cat "$FIXTURE/local/bin/ddnsto")" = new-binary
test "$(cat "${SERVICE_EXEC%/*}/.service-run")" = "$(ddnsto_layout_wrapper)"
''')


if __name__ == '__main__':
    unittest.main()
