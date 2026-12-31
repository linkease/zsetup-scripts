"""Retired desktop CLI entrypoints must never download or mutate a service."""
import json
import os
from pathlib import Path
import subprocess
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]

class DesktopHandoff(unittest.TestCase):
    def macos_run(self, arch='arm64', failure='', entry='install.sh', args=()):
        import hashlib
        import sys
        with tempfile.TemporaryDirectory() as td:
            base=Path(td); tools=base/'tools'; tools.mkdir()
            payload=b'fixture signed dmg'
            name=f'ddnsto-0.2.2-darwin-{arch}.dmg'
            (base/'payload').write_bytes(payload)
            (base/'latest').write_text(json.dumps({'schema':1,'platforms':{'macos':{'version':'0.2.2','downloads':{arch:{'dmg':'0.2.2/'+name}}}}}))
            (base/'sums').write_text((('0'*64 if failure=='hash' else hashlib.sha256(payload).hexdigest())+'  '+name+'\n') * (2 if failure=='duplicate' else 1))
            stub = r'''import os,sys,json,pathlib,shutil
b=pathlib.Path(os.environ['FIXTURE']); name=pathlib.Path(sys.argv[0]).name; a=sys.argv[1:]; fail=os.environ.get('FAIL','')
with (b/'calls').open('a') as f:f.write(name+' '+str(a)+'\n')
if name=='uname': print('Darwin' if a==['-s'] else os.environ['ARCH'])
elif name=='sysctl': sys.exit(1)
elif name=='curl':
 if fail=='download':sys.exit(22)
 url=a[-1];src='latest' if url.endswith('latest.json') else 'sums' if url.endswith('SHA256SUMS') else 'payload'
 shutil.copyfile(b/src,a[a.index('-o')+1])
elif name=='plutil':
 d=json.loads(pathlib.Path(a[-1]).read_text())
 for k in a[a.index('-extract')+1].split('.'): d=d[k]
 print(d)
elif name=='codesign':
 if fail=='signature':sys.exit(1)
 if '-dv' in a or '-dvv' in a:print('TeamIdentifier='+('WRONG' if fail=='publisher' else 'D2MQN93RPN'),file=sys.stderr)
elif name=='spctl':sys.exit(1 if fail=='notary' else 0)
elif name=='hdiutil':
 if 'attach' in a:
  m=pathlib.Path(a[a.index('-mountpoint')+1]);p=m/'DDNSTO.app/Contents/Resources';p.mkdir(parents=True);(p/'ddnsto-core').write_text('core')
 elif 'detach' in a:shutil.rmtree(a[-1]);pathlib.Path(a[-1]).mkdir()
elif name=='stat': print('other-user' if fail=='headless' else 'tester')
elif name=='id': print('tester' if '-un' in a else '1000')
elif name=='open':
 if fail=='open':sys.exit(1)
 (b/'opened').write_text(a[-1])
else:sys.exit(98)
'''
            for name_ in ('uname','sysctl','curl','plutil','codesign','spctl','hdiutil','stat','id','open'):
                f=tools/name_;f.write_text('#!'+sys.executable+'\n'+stub);f.chmod(0o755)
            env={**os.environ,'PATH':str(tools)+':/usr/bin:/bin','FIXTURE':td,'ARCH':arch,'FAIL':failure,'TMPDIR':td,'HOME':td,'ZSETUP_INSTALLER_MODE':'1','ZSETUP_BIN':'/nonexistent'}
            result=subprocess.run(['/bin/sh',str(ROOT/'apps/ddnsto'/entry),*args],env=env,text=True,capture_output=True,timeout=15)
            return result,(base/'opened').exists(),(base/'calls').read_text() if (base/'calls').exists() else ''

    def test_macos_downloads_verifies_then_opens_both_architectures(self):
        version=json.loads((ROOT/'apps/ddnsto/app.json').read_text())['version']
        for arch in ('amd64','arm64'):
            for entry in ('install.sh',f'versions/{version}/install.sh'):
                result,opened,calls=self.macos_run(arch=arch,entry=entry,args=('--token','do-not-print-token'))
                self.assertEqual(result.returncode,0,result.stdout+result.stderr)
                self.assertTrue(opened,calls)
                self.assertIn('GUI_INSTALLER_OPENED',result.stdout+result.stderr)
                self.assertNotIn('do-not-print-token',result.stdout+result.stderr)
                self.assertLess(calls.index('codesign'),calls.index('open ['))
                self.assertIn('SHA256SUMS',calls)
    def test_macos_rejects_bad_download_hash_signature_publisher_or_notarization(self):
        for failure in ('download','hash','duplicate','signature','publisher','notary','open'):
            result,opened,calls=self.macos_run(failure=failure)
            self.assertNotEqual(result.returncode,0,failure)
            self.assertFalse(opened,failure)
            self.assertNotIn('GUI_INSTALLER_OPENED',result.stdout+result.stderr)
    def test_macos_does_not_silently_change_test_environment_or_core_version(self):
        for args in (('--env','test'),('--version','4.2.10')):
            result,opened,calls=self.macos_run(args=args)
            self.assertNotEqual(result.returncode,0)
            self.assertFalse(opened)
            self.assertNotIn('curl ',calls)
    def test_macos_headless_keeps_verified_file_with_continuation_steps(self):
        result,opened,calls=self.macos_run(failure='headless')
        self.assertEqual(result.returncode,0,result.stdout+result.stderr)
        self.assertFalse(opened)
        self.assertIn('GUI_DOWNLOADED',result.stdout+result.stderr)
        self.assertIn('ddnsto-0.2.2-darwin-arm64.dmg',result.stdout+result.stderr)
    def test_macos_plan_does_not_download(self):
        result,opened,calls=self.macos_run(args=('--plan',))
        self.assertEqual(result.returncode,0,result.stdout+result.stderr)
        self.assertFalse(opened)
        self.assertNotIn('curl ',calls)
    def test_no_desktop_catalog_recommendations(self):
        for name in ('config.json','config-windows.json'):
            data=json.loads((ROOT/'apps/zsetup'/name).read_text())
            for row in data['installers']:
                if row['application']=='ddnsto':self.assertNotIn(row['os'],('macos','windows'))
        for name in ('ddnsto-index.json','ddnsto-index-windows.json'):
            for row in json.loads((ROOT/'apps/zsetup'/name).read_text())['entries']:
                self.assertNotIn(row['os'],('macos','windows'))
        rules=json.loads((ROOT/'sources/ddnsto/install-rules.json').read_text())
        self.assertFalse({'macos','windows'} & rules['platforms'].keys())
        self.assertFalse({'macos','windows'} & rules['default_workflow']['platform_requirements'].keys())
    def test_windows_download_verification_and_launch_contract(self):
        version=json.loads((ROOT/'apps/ddnsto/app.json').read_text())['version']
        for name in ('install.ps1',f'versions/{version}/install.ps1'):
            text=(ROOT/'apps/ddnsto'/name).read_text(encoding='utf-8-sig')
            for required in ('MyGO GUI','SHA256SUMS','Get-FileHash','Get-AuthenticodeSignature','Start-Process','GUI_INSTALLER_OPENED','TimeStamperCertificate'):
                self.assertIn(required,text)
            for forbidden in ('Register-ScheduledTask','ddnsto_windows_cli_','@@'):
                self.assertNotIn(forbidden,text)
    def test_current_payload_and_guide_do_not_reference_retired_downloads(self):
        version=json.loads((ROOT/'apps/ddnsto/app.json').read_text())['version']
        for name in ('install.md',f'versions/{version}/install.sh',f'versions/{version}/install.ps1'):
            text=(ROOT/'apps/ddnsto'/name).read_text(encoding='utf-8-sig')
            for old in ('ddnsto_windows_cli_','ddnsto_windows_gui_','ddnsto_darwin_cli_'):
                self.assertNotIn(old,text,name)
        self.assertIn('MyGO GUI',(ROOT/'apps/ddnsto/install.md').read_text())

if __name__=='__main__':unittest.main()
