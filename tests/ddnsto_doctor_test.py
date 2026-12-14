"""Read-only diagnosis must aggregate independent failures, never run repairs."""
import os
from pathlib import Path
import subprocess
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]


class Doctor(unittest.TestCase):
    def test_default_preflight_reports_failure_once_with_details_in_file(self):
        with tempfile.TemporaryDirectory() as tmp:
            source = (ROOT / 'sources/ddnsto/auto-install.sh').read_text()
            script = source + '''
detected_platform=linux
ddnsto_doctor_collect() {
    printf '[CORE_TOOLS] pass：fixture\\n'
    ddnsto_flow_error E_ROOT_MANUAL 'fixture root problem' 'follow instructions'
    return 1
}
ddnsto_ensure_entry
'''
            r = subprocess.run(['sh', '-eu', '-c', script], env=os.environ | {'TMPDIR': tmp}, capture_output=True, text=True)
            self.assertEqual(r.returncode, 2)
            self.assertNotIn('[CORE_TOOLS] pass', r.stdout + r.stderr)
            self.assertEqual((r.stdout + r.stderr).count('DDNSTO [E_ROOT_MANUAL]'), 1)
            self.assertNotIn('E_PREFLIGHT', r.stderr)
            self.assertTrue(list(Path(tmp).glob('ddnsto-result.*/checks.txt')))
    def test_path_blocker_prints_copyable_command_under_next_steps(self):
        with tempfile.TemporaryDirectory() as tmp:
            script = (ROOT / 'sources/ddnsto/doctor.sh').read_text() + '\n' + (ROOT / 'sources/ddnsto/auto-install.sh').read_text() + """
detected_platform=linux
ddnsto_doctor_collect() {
    DOCTOR_BLOCKED=0
    ddnsto_doctor_path() { printf '%s' '/etc/example path'; return 1; }
    ddnsto_doctor_paths '/etc/example path/config'
    return 1
}
ddnsto_ensure_entry
"""
            r=subprocess.run(['sh','-eu','-c',script],env=os.environ|{'TMPDIR':tmp},capture_output=True,text=True)
            self.assertEqual(r.returncode,2)
            next_steps=r.stderr.split('===== 下一步 =====')[1]
            self.assertIn("只读检查命令：ls -ldn '/etc/example path'",next_steps)
            self.assertEqual(r.stderr.count("只读检查命令：ls -ldn '/etc/example path'"),1)

    def test_known_root_blocker_not_counted_again_for_three_paths(self):
        r, log = self.run_rules('''
DOCTOR_BLOCKED=1; DOCTOR_ROOT_BLOCKED=1; DOCTOR_LOG="$REPORT/checks.log"
ddnsto_doctor_path() { printf '/'; return 1; }
ddnsto_doctor_paths /etc/config/ddnsto /etc/init.d/ddnsto /usr/sbin/ddnstod
[ "$DOCTOR_BLOCKED" = 1 ]
ddnsto_doctor_path() { printf '/etc/config'; return 1; }
ddnsto_doctor_paths /etc/config/ddnsto
[ "$DOCTOR_BLOCKED" = 2 ]
''')
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertEqual(log.count('rule=CORE_PATH state=pending'), 1)
        self.assertEqual(log.count('rule=CORE_PATH state=blocked'), 1)

    def test_asus_tool_detection_without_command_builtin(self):
        r, log = self.run_rules('''
detected_platform=asus
command() { return 127; }
DOCTOR_BLOCKED=0; DOCTOR_LOG="$REPORT/checks.log"
ddnsto_doctor_tools sed awk df
[ "$DOCTOR_BLOCKED" = 0 ]
''')
        self.assertEqual(r.returncode, 0, r.stderr)

    def test_asus_doctor_uses_existing_private_temp_helper(self):
        r, _ = self.run_rules('''
detected_platform=asus
ddnsto_asus_storage() { ASUS_STATE=$REPORT; }
mktemp() { return 127; }
ddnsto_asus_mktemp() { mkdir "$REPORT/private"; printf '%s\\n' "$REPORT/private"; }
ddnsto_doctor_collect() { printf 'schema=1\\n' > "$DOCTOR_LOG"; }
ddnsto_doctor_entry
test -f "$REPORT/private/checks.log"
''')
        self.assertEqual(r.returncode, 0, r.stderr)

    def run_rules(self, body):
        module = ROOT / 'sources/ddnsto/doctor.sh'
        self.assertTrue(module.exists(), 'shared doctor module missing')
        with tempfile.TemporaryDirectory() as tmp:
            script = module.read_text() + '\n' + body
            r = subprocess.run(['sh', '-eu', '-c', script], env=os.environ | {'REPORT': tmp},
                               text=True, capture_output=True)
            report = Path(tmp, 'checks.log')
            return r, report.read_text() if report.exists() else ''

    def test_aggregates_and_redacts(self):
        r, log = self.run_rules('''
DOCTOR_BLOCKED=0; DOCTOR_LOG="$REPORT/checks.log"
ddnsto_doctor_result CORE_TOOLS blocked '依赖缺失'
ddnsto_doctor_result CORE_PATH blocked '路径异常'
ddnsto_doctor_result ACCOUNT pending '安装事务内检查账号'
[ "$DOCTOR_BLOCKED" = 2 ]
''')
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertIn('rule=CORE_TOOLS state=blocked', log)
        self.assertIn('rule=CORE_PATH state=blocked', log)
        self.assertIn('rule=ACCOUNT state=pending', log)

    def test_schema_rejects_arbitrary_log_values(self):
        r, log = self.run_rules('''
DOCTOR_BLOCKED=0; DOCTOR_LOG="$REPORT/checks.log"
ddnsto_doctor_result 'token=private' blocked 'test'
''')
        self.assertNotEqual(r.returncode, 0)
        self.assertNotIn('private', log)

    def test_missing_tools_are_all_reported(self):
        r, log = self.run_rules('''
DOCTOR_BLOCKED=0; DOCTOR_LOG="$REPORT/checks.log"
ddnsto_doctor_tools missing_tool_one missing_tool_two
[ "$DOCTOR_BLOCKED" = 2 ]
''')
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertIn('missing_tool_one', r.stdout)
        self.assertIn('missing_tool_two', r.stdout)

    def test_no_system_dependency_installation(self):
        source = (ROOT / 'sources/ddnsto/auto-linux.sh').read_text()
        fn = source.split('ddnsto_ensure_jq() {', 1)[1].split('\n}', 1)[0]
        script = 'ddnsto_ensure_jq() {' + fn + '\n}\n' + '''
command() { return 1; }
ddnsto_flow_error() { printf '%s\\n' "$*"; return 2; }
ddnsto_ensure_jq
'''
        r = subprocess.run(['sh', '-eu', '-c', script], capture_output=True, text=True)
        self.assertEqual(r.returncode, 2)
        self.assertIn('E_DEPENDENCY', r.stdout)

    def test_blocked_preflight_never_invokes_executor(self):
        with tempfile.TemporaryDirectory() as tmp:
            source = (ROOT / 'sources/ddnsto/auto-install.sh').read_text()
            script = source + '''
detected_platform=linux
ddnsto_doctor_collect() { printf 'fixture blocked\\n'; return 1; }
ddnsto_ensure_execute() { touch "$TMPDIR/MUTATED"; }
ddnsto_ensure_entry
'''
            r = subprocess.run(['sh', '-eu', '-c', script], env=os.environ | {'TMPDIR': tmp}, capture_output=True, text=True)
            self.assertEqual(r.returncode, 2, r.stderr)
            self.assertIn('E_PREFLIGHT', r.stderr)
            self.assertFalse(Path(tmp, 'MUTATED').exists())

    def test_manual_command_quotes_literal_path(self):
        r, _ = self.run_rules("ddnsto_doctor_quote \"/tmp/a'b;echo bad\"\n")
        self.assertEqual(r.returncode, 0)
        parsed = subprocess.run(['sh', '-c', 'printf "%s" ' + r.stdout], capture_output=True, text=True)
        self.assertEqual(parsed.stdout, "/tmp/a'b;echo bad")


if __name__ == '__main__':
    unittest.main()
