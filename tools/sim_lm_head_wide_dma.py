"""Compare exact LM-head results and simulated cycles over 2/3/4 AXI ports."""
import argparse
import json
from pathlib import Path
import re
import shutil
import subprocess
import numpy as np
from tools.fetch_model import sha256
from tools.layer_reference import Checkpoint
from tools.lm_head_audit import exact_dot
from tools.model_spec import ROOT
from tools.numerical import bf16_bits,bf16_float


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--ports',type=int,nargs='+',choices=(2,3,4),default=[2,3,4])
    parser.add_argument('--reference-root',type=Path)
    args=parser.parse_args()
    fixture=ROOT/'build/head-wide-vectors';fixture.mkdir(parents=True,exist_ok=True)
    rng=np.random.default_rng(128256);cases=[];provenance={}
    def add(first,x,w,capture=1,inplace=0,fault=0,kind='synthetic'):
        logits=np.array([exact_dot(x,row)[0] for row in w],dtype=np.uint16)
        winner=int(np.argmax(bf16_float(logits)));error=4 if fault==2 else 2 if fault else 0
        cases.append(dict(first=first,x=x,w=w,capture=capture,inplace=inplace,fault=fault,error=error,
                          token=0xffffffff if error else first+winner,best=0 if error else int(logits[winner]),logits=logits,kind=kind))
    for n in [1,7,8,9,16,17,19,25,33,128,256]:
        x=bf16_bits(rng.uniform(-3,3,2560).astype(np.float32))
        w=(rng.integers(115,129,(n,2560),dtype=np.uint16)<<7)|rng.integers(0,128,(n,2560),dtype=np.uint16)|(rng.integers(0,2,(n,2560),dtype=np.uint16)<<15)
        add(0,x,w);add(0,x,w,capture=0)
        if n<=33:add(0,x,w,inplace=1)
    unit=np.full(2560,0x3f80,dtype=np.uint16);weights=np.tile(unit,(33,1))
    add(0,unit,weights,kind='tie')
    for fault in (1,2,3):add(0,unit,weights,fault=fault,kind='global_axi_fault')
    if args.reference_root:
        base=args.reference_root.resolve();directory=base/'build/reference/full_model'
        receipt=json.loads((directory/'results.json').read_text());checkpoint=base/'.cache/model/model.safetensors'
        if not receipt['passed'] or sha256(checkpoint)!=receipt['checkpoint_sha256'] or sha256(directory/'model_vectors.npz')!=receipt['vectors_sha256']:
            raise ValueError('Stale reference')
        for p,h in receipt['sources'].items():
            if sha256(base/p)!=h:raise ValueError('Reference sources changed')
        table=Checkpoint(checkpoint).raw('model.embed_tokens.weight')
        with np.load(directory/'model_vectors.npz') as data:
            for pos,x in enumerate(data['final_norm.streamed'][0]):
                first=[0,11,358,2268,128239][pos]
                add(first,x,np.array(table[first:first+17],dtype=np.uint16),kind='checkpoint')
        provenance=dict(checkpoint_sha256=sha256(checkpoint),reference_sha256=receipt['vectors_sha256'])
    layout=json.loads((ROOT/'model/layout.json').read_text());board=json.loads((ROOT/'boards/kv260/memory.json').read_text())
    scratch=board['ddr_base']+layout['scratch']['offset'];embedding=board['ddr_base']+layout['tensors'][0]['offset']
    mask=(1<<22)-1;xaddr=(scratch+0x10ff0)&mask;yaddr=(scratch+0x30ff0)&mask
    def write(f,x):
        for beat in x.reshape(-1,8):f.write(f'{int.from_bytes(beat.astype("<u2").tobytes(),"little"):032x}\n')
    with (fixture/'vectors.txt').open('w') as f:
        f.write(f'{len(cases)}\n')
        for c in cases:
            n=len(c['w']);wa=(embedding+c['first']*5120)&mask
            if wa+n*5120>mask+1 or (wa<xaddr+5120 and xaddr-16<wa+n*5120) or (wa<yaddr+512 and yaddr-16<wa+n*5120):raise ValueError('Fixture address alias')
            f.write(f'{c["first"]:08x} {n} {c["capture"]} {c["inplace"]} {c["fault"]} 0 {c["error"]} {c["token"]:08x} {c["best"]:04x}\n')
            write(f,c['x']);write(f,c['w'].reshape(-1));write(f,np.pad(c['logits'],(0,(-n)%8)))
    rtl=['rtl/bitnet_board_pkg.sv','rtl/bitnet_model_pkg.sv','rtl/bitnet_layer_pkg.sv','rtl/axi_read_stream.sv','rtl/axi_write_stream.sv','rtl/lm_head_round.sv','rtl/lm_head_dot.sv','rtl/lm_head_engine.sv','rtl/lm_head_dma.sv','rtl/lm_head_partition_controller.sv','rtl/lm_head_parallel_dma.sv','tests/axi_multiport_test_memory.sv','tests/lm_head_wide_dma_tb.sv']
    tracked=rtl+['tools/sim_lm_head_wide_dma.py','tools/lm_head_audit.py','tools/numerical.py','model/layout.json','boards/kv260/memory.json']
    def hashes():return {p:sha256(ROOT/p) for p in tracked}
    sources=hashes();fixture_hash=sha256(fixture/'vectors.txt')
    for ports in args.ports:
        out=ROOT/f'build/head-wide-dma-{ports}';out.mkdir(parents=True,exist_ok=True);receipt=out/'results.json';receipt.unlink(missing_ok=True)
        shutil.copyfile(fixture/'vectors.txt',out/'vectors.txt');logs=[]
        for cmd in [['xvlog','--sv',*[str(ROOT/p) for p in rtl]],['xelab','lm_head_wide_dma_tb','--timescale','1ns/1ps','-generic_top',f'PORTS={ports}','-s','wide_sim'],['xsim','wide_sim','-runall']]:
            result=subprocess.run(['/tools/Xilinx/2025.2/Vivado/bin/'+cmd[0],*cmd[1:]],cwd=out,capture_output=True,text=True)
            log=result.stdout+result.stderr;logs.append(log);print(log,end='',flush=True);(out/'run.log').write_text(''.join(logs))
            if result.returncode or 'Fatal:' in log or 'FATAL' in log or (cmd[0]=='xsim' and f'PASS: {ports} ports, {len(cases)} exact wide DMA commands' not in log):raise RuntimeError(f'{ports} ports {cmd[0]} failed')
        if sources!=hashes() or sha256(out/'vectors.txt')!=fixture_hash:raise RuntimeError('Source/fixture drift')
        profiles=[dict(zip(['case','ports','rows','capture','inplace','fault','cycles','reads','writes'],map(int,m))) for m in re.findall(r'PROFILE case=(\d+) ports=(\d+) rows=(\d+) capture=(\d+) inplace=(\d+) fault=(\d+) cycles=(\d+) reads=(\d+) writes=(\d+)',''.join(logs))]
        if len(profiles)!=len(cases):raise RuntimeError('Incomplete profiles')
        receipt.write_text(json.dumps(dict(passed=True,ports=ports,commands=len(cases),checkpoint_cases=sum(c['kind']=='checkpoint' for c in cases),sources=sources,provenance=provenance,fixture_sha256=fixture_hash,profiles=profiles,log_sha256=sha256(out/'run.log'),scope='Real exact arithmetic and independent queued AXI ports over shared test memory, exact captures/argmax, traffic/ownership/canaries and global AXI faults. Simulation only; not routed or physical bandwidth.'),indent=2)+'\n')

if __name__=='__main__':main()
