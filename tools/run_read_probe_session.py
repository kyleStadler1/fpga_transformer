"""Board-only probe session with verified inputs and chatbot restoration."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import shutil
import subprocess
import time

ROOT=Path(__file__).resolve().parents[1]
def sha(p): return hashlib.sha256(p.read_bytes()).hexdigest()
def checked(command, **kwargs):
    print('RUN:', ' '.join(map(str,command)),flush=True)
    return subprocess.run(list(map(str,command)),check=True,**kwargs)
def verify_package(installed,manifest):
    for name,record in manifest['files'].items():
        p=installed/name
        if p.stat().st_size!=record['bytes'] or sha(p)!=record['sha256']:
            raise ValueError(f'Firmware differs: {p}')
def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('plan',type=Path)
    parser.add_argument('--restore-package',type=Path,required=True)
    parser.add_argument('--model-manifest',type=Path,required=True)
    parser.add_argument('--output',type=Path,required=True)
    parser.add_argument('--smoke',action='store_true')
    parser.add_argument('--application',choices=['bitnet-read-probe','bitnet-read-probe-b64'],default='bitnet-read-probe-b64')
    args=parser.parse_args()
    if os.geteuid()!=0: raise SystemExit('Run as root on the board')
    if args.output.exists(): raise SystemExit('Results directory exists; inspect the previous session')
    sources=json.loads((ROOT/'sources.json').read_text())
    for name,digest in sources['files'].items():
        if sha(ROOT/name)!=digest: raise ValueError(f'Staged input changed: {name}')
    plan=json.loads(args.plan.read_text())
    if sha(args.model_manifest)!=plan['manifest_sha256']: raise ValueError('Model manifest mismatch')
    old=json.loads((args.restore_package/'manifest.json').read_text())
    old_installed=Path('/lib/firmware/xilinx/bitnet-control')
    verify_package(old_installed,old)
    firmware=ROOT/'build/firmware'/args.application
    new=json.loads((firmware/'manifest.json').read_text());verify_package(firmware,new)
    if new['application']!=args.application: raise ValueError('Probe application mismatch')
    installed=Path('/lib/firmware/xilinx')/args.application
    if installed.exists(): verify_package(installed,new)
    else:
        installed.mkdir()
        for name in [*new['files'],'manifest.json']: shutil.copyfile(firmware/name,installed/name)
        verify_package(installed,new)
    args.output.mkdir(parents=True)
    boot=Path('/proc/sys/kernel/random/boot_id').read_text().strip()
    report=dict(passed=False,restored=False,boot_id=boot,plan_sha256=sha(args.plan),
                runner_sha256=sha(Path(__file__)),binary_sha256=sha(ROOT/'ps/read_probe_bench'),
                staged_sources=sources['files'],probe_manifest_sha256=sha(firmware/'manifest.json'),
                restore_manifest_sha256=sha(args.restore_package/'manifest.json'),cases=[])
    changed=False
    try:
        changed=True
        checked(['xmutil','unloadapp'])
        checked(['xmutil','loadapp',args.application])
        for case in plan['cases'][:1] if args.smoke else plan['cases']:
            name=case['name']
            if not name or any(c not in 'abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_-' for c in name):
                raise ValueError('Unsafe case name')
            result=args.output/(name+'.json')
            command=[ROOT/'ps/read_probe_bench',result,case['bytes_per_port'],*case['offsets'],1 if args.smoke else 3]
            checked(command,timeout=180)
            data=json.loads(result.read_text())
            if not data['passed']: raise ValueError('Probe case failed')
            report['cases'].append(dict(name=name,primary_mask=case['primary_mask'],sha256=sha(result)))
            print(json.dumps(dict(completed=len(report['cases']),case=name)),flush=True)
        report['passed']=True
    except BaseException as error:
        report['error']=str(error)
        raise
    finally:
        try:
            if changed:
                subprocess.run(['xmutil','unloadapp'],check=False)
                checked(['xmutil','loadapp','bitnet-control'])
                verify_package(old_installed,old)
                if Path('/proc/sys/kernel/random/boot_id').read_text().strip()!=boot:
                    raise ValueError('Board rebooted during probe')
                report['restored']=True
        finally:
            (args.output/'session.json').write_text(json.dumps(report,indent=2)+'\n')
    print('PASS: read-only probe session and chatbot firmware restoration',flush=True)
if __name__=='__main__': main()
