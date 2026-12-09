"""Replay the EasePi Overlay metadata; never change the host root directory."""
import os
from pathlib import Path
import subprocess
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]


class OverlayRoot(unittest.TestCase):
    def run_case(self, case='repair', workflow=False):
        with tempfile.TemporaryDirectory() as tmp:
            p = Path(tmp)
            paths = ('/rom', '/overlay', '/overlay/upper', '/overlay/work', '/etc',
                     '/etc/config', '/etc/init.d', '/usr', '/usr/sbin', '/bin', '/sbin')
            for path in paths:
                (p / path[1:]).mkdir(parents=True, exist_ok=True)
            (p / 'proc/self').mkdir(parents=True)
            (p / 'proc/1').mkdir()
            (p / 'proc/1/comm').write_text('procd\n' if case != 'container' else 'tini\n')
            for name in ('uid_map', 'gid_map'):
                (p / 'proc/self' / name).write_text('0 0 4294967295\n' if case != 'userns' else '0 100000 65536\n')
            mount = '28 1 0:25 / / rw,noatime - overlay overlayfs:/overlay rw,lowerdir=/,upperdir=/overlay/upper,workdir=/overlay/work\n'
            mount += '20 1 0:10 / /rom ro - squashfs /dev/root ro\n'
            if case == 'rom_mount_rw': mount = mount.replace('/rom ro -', '/rom rw,relatime -')
            if case == 'rom_writable': mount = mount.replace('/rom ro - squashfs /dev/root ro', '/rom rw,relatime - squashfs /dev/root rw')
            if case == 'rom_non_squashfs': mount = mount.replace('squashfs /dev/root ro', 'ext4 /dev/root ro')
            if case == 'missing_rom': mount = mount.splitlines()[0] + '\n'
            if case == 'other_mount': mount = mount.replace('upperdir=/overlay/upper', 'upperdir=/other/upper')
            (p / 'proc/self/mountinfo').write_text(mount)
            (p / 'etc/openwrt_release').write_text("DISTRIB_ID='iStoreOS'\n")
            (p / 'etc/config/ddnsto').write_text('unchanged account')
            (p / 'diagnostics').mkdir()
            if case == 'symlink':
                (p / 'overlay/upper').rmdir()
                (p / 'overlay/upper').symlink_to(p / 'etc', target_is_directory=True)
            source = (ROOT / 'sources/ddnsto/openwrt-adapter.sh').read_text()
            if workflow:
                source += '\n' + (ROOT / 'sources/ddnsto/portable-files.sh').read_text()
                source += '\n' + (ROOT / 'sources/ddnsto/auto-openwrt.sh').read_text()
            for path in sorted((*paths, '/proc/1/comm', '/proc/self/uid_map', '/proc/self/gid_map',
                                '/proc/self/mountinfo', '/etc/openwrt_release', '/.dockerenv', '/run/.containerenv'), key=len, reverse=True):
                source = source.replace('"' + path + '"', '"' + tmp + path + '"')
            source = source.replace('"/"', '"' + tmp + '"')
            script = source + '''
ddnsto_flow_error() { echo "$*" >&2; }
ddnsto_stat() {
    case "$3" in
      "$FIXTURE"|"$FIXTURE/overlay/upper")
        if [ "$CASE" = healthy ] || [ -f "$FIXTURE/repaired" ]; then uid=0; mode=755
        else uid=911; mode=775; fi ;;
      *) uid=0; mode=755 ;;
    esac
    if [ "$CASE" = unsafe_etc ] && [ "$3" = "$FIXTURE/etc" ]; then mode=777; fi
    if [ "$CASE" = private_root ] && [ "$3" = "$FIXTURE" ]; then uid=0; mode=700; fi
    if [ "$CASE" = private_work ] && [ "$3" = "$FIXTURE/overlay/work" ]; then mode=700; fi
    case "$2" in %u) echo "$uid" ;; %a) echo "$mode" ;; *) return 1 ;; esac
}
id() { echo 0; }
chown() { printf 'chown:%s\\n' "$*" >> "$FIXTURE/actions"; [ "$CASE" != denied ]; }
chmod() { printf 'chmod:%s\\n' "$*" >> "$FIXTURE/actions"; touch "$FIXTURE/repaired"; }
'''
            if workflow:
                script += '''
arch=aarch64; package_manager=opkg
uci() { :; }; ubus() { :; }; jsonfilter() { :; }
ddnsto_openwrt_paths() {
    ddnsto_bootstrap_safe_ancestors "$FIXTURE/etc/config" || exit 91
    printf 'configuration_boundary_reached\\n'
    exit 0
}
ddnsto_ensure_openwrt
'''
            else:
                script += 'ddnsto_openwrt_repair_root\n'
            r = subprocess.run(['sh', '-eu', '-c', script], env=os.environ | {'FIXTURE': tmp, 'CASE': case, 'DDNSTO_FLOW_DIR': str(p / 'diagnostics')}, text=True, capture_output=True)
            if 'root_layout check=' in r.stderr:
                detail = (p / 'diagnostics/protection').read_text().strip()
                self.assertIn(detail, r.stderr)
                self.assertIn(detail, (p / 'diagnostics/events.log').read_text())
            actions = (p / 'actions').read_text() if (p / 'actions').exists() else ''
            self.assertEqual((p / 'etc/config/ddnsto').read_text(), 'unchanged account')
            return r, actions, tmp

    def test_reported_overlay_requires_manual_repair(self):
        r, actions, tmp = self.run_case()
        self.assertEqual(r.returncode, 2, r.stderr)
        self.assertEqual(actions, '')
        self.assertIn('E_ROOT_MANUAL', r.stderr)
        self.assertIn('chown 0:0 /', r.stdout + r.stderr)

    def test_healthy_root_is_noop(self):
        r, actions, _ = self.run_case('healthy')
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertEqual(actions, '')

    def test_readonly_superblock_with_rw_mount_gives_manual_repair(self):
        r, actions, _ = self.run_case('rom_mount_rw')
        self.assertEqual(r.returncode, 2, r.stderr)
        self.assertIn('E_ROOT_MANUAL', r.stderr)
        self.assertNotIn('E_ROOT_LAYOUT', r.stderr)
        self.assertIn('chown 0:0 /', r.stderr)
        self.assertEqual(actions, '')

    def test_private_root_is_not_relaxed(self):
        r, actions, _ = self.run_case('private_root')
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertEqual(actions, '')

    def test_private_overlay_work_is_accepted(self):
        r, actions, _ = self.run_case('private_work')
        self.assertEqual(r.returncode, 2, r.stderr)
        self.assertIn('E_ROOT_MANUAL', r.stderr)
        self.assertEqual(actions, '')

    def test_ensure_blocks_before_configuration_changes(self):
        r, actions, _ = self.run_case(workflow=True)
        self.assertEqual(r.returncode, 2, r.stderr)
        self.assertNotIn('configuration_boundary_reached', r.stdout)
        self.assertEqual(actions, '')

    def test_unverified_layouts_are_not_changed(self):
        for case in ('container', 'userns', 'other_mount', 'symlink', 'unsafe_etc'):
            with self.subTest(case=case):
                r, actions, _ = self.run_case(case)
                self.assertNotEqual(r.returncode, 0)
                self.assertEqual(actions, '')
                self.assertIn('E_ROOT_LAYOUT', r.stderr)

    def test_repair_failure_stops_before_install(self):
        r, actions, _ = self.run_case('denied')
        self.assertNotEqual(r.returncode, 0)
        self.assertIn('E_ROOT_MANUAL', r.stderr)
        self.assertEqual(actions, '')

    def test_rejections_identify_the_failed_check(self):
        for case, check, observed in (
            ('container', 'pid1', 'tini'),
            ('userns', 'identity_map', '0:100000:65536'),
            ('other_mount', 'overlay_option', 'upperdir=/other/upper'),
            ('symlink', 'upper_type', 'not_real_directory'),
            ('unsafe_etc', 'directory_mode', '777'),
            ('missing_rom', 'mount_count', '1:0'),
            ('rom_writable', 'rom_super_options', 'rw'),
            ('rom_non_squashfs', 'rom_filesystem', 'ext4'),
        ):
            with self.subTest(case=case):
                r, actions, _ = self.run_case(case)
                self.assertNotEqual(r.returncode, 0)
                self.assertEqual(actions, '')
                self.assertIn('root_layout check=' + check, r.stderr)
                self.assertIn('observed=' + observed, r.stderr)


if __name__ == '__main__':
    unittest.main()
