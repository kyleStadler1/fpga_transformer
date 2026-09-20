"""Exercise the probe host runner against a read-only mock and injected faults."""
import hashlib
import json
import os
from pathlib import Path
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]

def main():
    names = ['ps/read_probe_bench.c', 'tests/read_probe_host_mock.c',
             'ps/board_config.h', 'ps/uio_control.h', 'ps/reserved_memory.h',
             'tools/test_read_probe_host.py']
    hashes = {n: hashlib.sha256((ROOT/n).read_bytes()).hexdigest() for n in names}
    out = ROOT/'build/read-probe-host-test'
    out.mkdir(parents=True, exist_ok=True)
    receipt = out/'results.json'
    receipt.unlink(missing_ok=True)
    faults = {'PROBE_BAD_BEATS': 'Beat count mismatch',
              'PROBE_BAD_CHECKSUM': 'Read checksum mismatch',
              'PROBE_AXI_ERROR': 'Probe descriptor or AXI error'}
    env = {k: v for k, v in os.environ.items() if k not in faults}
    with tempfile.TemporaryDirectory(prefix='read-probe-host-') as tmp:
        binary = Path(tmp)/'bench'
        subprocess.run(['cc', '-O2', '-std=c11', '-Wall', '-Wextra', '-Werror', '-Ips',
                        '-o', str(binary), 'ps/read_probe_bench.c', 'tests/read_probe_host_mock.c'],
                       cwd=ROOT, check=True)
        result_path = Path(tmp)/'result.json'
        cmd = [str(binary), str(result_path), '64', '0', '4080', '8192', '12304', '2']
        r = subprocess.run(cmd, env=env, capture_output=True, text=True)
        if r.returncode: raise RuntimeError(r.stdout+r.stderr)
        data = json.loads(result_path.read_text())
        assert data['passed'] and len(data['records']) == 30
        assert [(r['mask'], r['repeat']) for r in data['records']] == [(m, r) for m in range(1,16) for r in range(2)]
        for fault, message in faults.items():
            r = subprocess.run(cmd, env={**env, fault:'1'}, capture_output=True, text=True)
            assert r.returncode != 0 and message in r.stderr, (fault, r)
        for index, value in [(2,'0'), (2,'17'), (3,'-1'), (3,'0x80000000'), (7,'0')]:
            invalid = list(cmd); invalid[index] = value
            r = subprocess.run(invalid, env=env, capture_output=True, text=True)
            assert r.returncode != 0, invalid
    for n, h in hashes.items(): assert hashlib.sha256((ROOT/n).read_bytes()).hexdigest() == h, n
    receipt.write_text(json.dumps(dict(passed=True, successful_trials=30,
        rejected_faults=list(faults), rejected_arguments=5, sources=hashes,
        scope='Host runner acceptance with read-only mock memory; not board bandwidth'), indent=2)+'\n')
    print('PASS: host runner, 30 mock trials, 3 injected faults and 5 invalid arguments')

if __name__ == '__main__':
    main()
