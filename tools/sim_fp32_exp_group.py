#!/usr/bin/env python3
"""Verify sixteen overlapping exponential contexts with at most 32 inputs."""
import hashlib
import json
import os
from pathlib import Path
import subprocess

from tools.exp_approximation import approximate
from tools.sleef_exp_contract import bits

ROOT=Path(__file__).resolve().parents[1]


def digest(path):
    return hashlib.sha256(Path(path).read_bytes()).hexdigest()


def main():
    out=ROOT/'build/fp32_exp_group_sim'
    out.mkdir(parents=True,exist_ok=True)
    (out/'results.json').unlink(missing_ok=True)
    first=[-1.,-2.,-.5,-10.,-80.,-3.,-20.,-.001,-50.,-5.,-.7,-87.,-100.,-103.,-104.,-103.999]
    recovery=[0.,-1.,-.1,-104.,-50.,1.,float('inf'),float('nan'),float('-inf'),
              -87.,-103.99,-.6931471805599453,-10.,-20.,-2.,-1.5]
    inputs=[bits(x) for x in first+recovery]
    vectors=[]
    for slot,value in enumerate(inputs):
        result,error=approximate(value)
        vectors.append((slot&15,value,int(error),int(result)))
    if len(vectors)>32:
        raise ValueError('Context fixture exceeds the 32-input bound')
    packed=[(slot<<65)|(value<<33)|(error<<32)|result for slot,value,error,result in vectors]
    (out/'vectors.hex').write_text(''.join(f'{value:018x}\n' for value in packed))
    sources=['rtl/bitnet_fp32_pkg.sv','rtl/fp32_fma_pipeline.sv',
             'rtl/fp32_exp_negative_group.sv','tests/fp32_exp_negative_group_tb.sv']
    hashes={p:digest(ROOT/p) for p in sources+['tools/sim_fp32_exp_group.py',
                                                'tools/exp_approximation.py',
                                                'tools/sleef_exp_contract.py']}
    vivado=Path(os.environ.get('VIVADO_BIN','/tools/Xilinx/2025.2/Vivado/bin'))
    log=''
    for command in [['xvlog','--sv',*[str(ROOT/p) for p in sources]],
                    ['xelab','fp32_exp_negative_group_tb','-s','exp_group_sim'],
                    ['xsim','exp_group_sim','-runall','-testplusarg',f'CASES={len(vectors)}']]:
        result=subprocess.run([str(vivado/command[0]),*command[1:]],cwd=out,
                              stdout=subprocess.PIPE,stderr=subprocess.STDOUT,text=True)
        print(result.stdout,end='',flush=True)
        log+=result.stdout
        (out/'simulation.log').write_text(log)
        if result.returncode or 'Fatal:' in result.stdout or 'FATAL' in result.stdout:
            raise SystemExit(f'{command[0]} failed')
        if command[0]=='xsim' and 'PASS: 16 overlapping exponential contexts' not in result.stdout:
            raise SystemExit('Simulation did not complete')
    if any(digest(ROOT/p)!=value for p,value in hashes.items()):
        raise SystemExit('Source changed during simulation')
    record=dict(passed=True,inputs=len(vectors),contexts=16,max_input_tokens=32,
                records=[dict(slot=slot,input=f'{value:08x}',error=error,output=f'{result:08x}')
                         for slot,value,error,result in vectors],sources=hashes,
                fixture_sha256=digest(out/'vectors.hex'),log_sha256=digest(out/'simulation.log'),
                scope='Sixteen concurrently occupied contexts sharing the pipelined FMA; reset abort, refill, exact host SLEEF results, held output under backpressure. At most 32 values; no long simulation or physical implementation.')
    (out/'results.json').write_text(json.dumps(record,indent=2)+'\n')


if __name__=='__main__':
    main()
