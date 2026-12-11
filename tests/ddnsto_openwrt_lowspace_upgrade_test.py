"""Bounded APK remove/reinstall: recover failures and interruption before success."""
import os
from pathlib import Path
import subprocess
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]
MODULE = ROOT / 'sources/ddnsto/openwrt-reinstall.sh'

class Reinstall(unittest.TestCase):
    def invoke(self, failure=''):
        with tempfile.TemporaryDirectory() as tmp:
            p=Path(tmp)
            (p/'config').write_text('original-account-identity')
            (p/'world').write_text('original-world')
            for name in ('old.apk','new.apk','luci.apk','lang.apk'):
                (p/name).write_text('verified fixture')
            service=p/'service'
            service.write_text('#!/bin/sh\nprintf "%s\\n" "$1" >> "$FIXTURE/service-log"\n')
            service.chmod(0o700)
            script=f'. "{MODULE}"\n'+r'''
transaction_dir=$FIXTURE; config=$FIXTURE/config; service_path=$FIXTURE/service
DDNSTO_REINSTALL_WORLD=$FIXTURE/world
RR_DIR=$FIXTURE; RR_PACKAGES='ddnsto luci-app-ddnsto luci-i18n-ddnsto-zh-cn'
RR_OLD_VERSION=4.2.2; RR_RUNNING=1; RR_ENABLED=1; RR_DIRTY=0
cp "$config" "$RR_DIR/original-config"
cp "$DDNSTO_REINSTALL_WORLD" "$RR_DIR/original-world"
ddnsto_reinstall_check_removal() { [ "$FAILURE" != dependents ]; }
ddnsto_reinstall_verify_current() { :; }
ddnsto_reinstall_service() { "$service_path" "$@"; }
ddnsto_reinstall_verify_new() { [ "$FAILURE" != health ]; }
ddnsto_reinstall_verify_old() { [ "$FAILURE" != rollback ]; }
ddnsto_ow_wait_service() { :; }
ddnsto_flow_error() { printf '%s\n' "$1" >&2; }
ddnsto_flow_note() { :; }
ddnsto_reinstall_note() { printf '%s\n' "$1" >> "$FIXTURE/events"; }
sync() { :; }
installer_package_command() {
 printf '%s\n' "$*" >> "$FIXTURE/commands"
 case "$*" in
  *del*) [ "$FAILURE" != remove ] || return 23 ;;
  *new.apk*)
    printf changed > "$config"
    printf changed > "$DDNSTO_REINSTALL_WORLD"
    [ "$FAILURE" != signal ] || kill -TERM $$
    case "$FAILURE" in install|rollback) return 23 ;; esac ;;
 esac
}
finish() {
 rc=$?; trap - 0 TERM
 ddnsto_reinstall_cleanup || rc=14
 exit "$rc"
}
trap finish 0
trap 'exit 143' TERM
ddnsto_reinstall_apply
'''
            r=subprocess.run(['sh','-eu','-c',script],env=os.environ|{'FIXTURE':tmp,'FAILURE':failure},text=True,capture_output=True)
            return r, (p/'config').read_text(), (p/'world').read_text(), (p/'commands').read_text() if (p/'commands').exists() else '', (p/'events').read_text() if (p/'events').exists() else ''

    def test_success_retains_config_and_does_not_restore_old_package(self):
        r,c,w,commands,events=self.invoke()
        self.assertEqual(r.returncode,0,r.stderr)
        self.assertEqual(c,'original-account-identity')
        self.assertNotIn('old.apk',commands)
        self.assertIn('complete',events)

    def test_extra_dependent_prevents_any_package_mutation(self):
        r,c,w,commands,events=self.invoke('dependents')
        self.assertNotEqual(r.returncode,0)
        self.assertEqual(commands,'')
        self.assertEqual(c,'original-account-identity')

    def test_failures_and_term_restore_old_packages_config_and_world(self):
        for failure in ('remove','install','health','signal'):
            with self.subTest(failure=failure):
                r,c,w,commands,events=self.invoke(failure)
                self.assertNotEqual(r.returncode,0)
                self.assertEqual(c,'original-account-identity')
                self.assertEqual(w,'original-world')
                self.assertIn('old.apk',commands)
                self.assertIn('rolled_back',events)

    def test_removal_plan_requires_exact_packages(self):
        for plan, expected in (
            ('(1/1) Purging ddnsto (4.2.2)\n', 0),
            ('(1/2) Purging ddnsto (4.2.2)\n(2/2) Purging unrelated (1)\n', 1),
            ('OK: no actions\n', 1),
            ('(1/1) Upgrading ddnsto (4.2.2)\n', 1),
            ('(1/2) Purging ddnsto (4.2.2)\n(2/2) Purging ddnsto (4.2.2)\n', 1),
        ):
            with self.subTest(plan=plan), tempfile.TemporaryDirectory() as tmp:
                script=f'. "{MODULE}"\n'+r'''
RR_DIR=$FIXTURE; RR_PACKAGES=ddnsto
installer_package_command() { printf '%s' "$PLAN" > "$2"; }
ddnsto_reinstall_check_removal
'''
                r=subprocess.run(['sh','-eu','-c',script],env=os.environ|{'FIXTURE':tmp,'PLAN':plan},capture_output=True,text=True)
                self.assertEqual(r.returncode == 0, expected == 0, r.stderr)

    def test_failed_recovery_reports_retained_backup(self):
        r,_,_,_,events=self.invoke('rollback')
        self.assertEqual(r.returncode,14)
        self.assertIn('recovery_failed',events)

if __name__=='__main__': unittest.main()
