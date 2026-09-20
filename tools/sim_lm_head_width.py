"""Check two-, three- and four-port vocabulary partition scheduling."""
import hashlib
import json
from pathlib import Path
import subprocess

ROOT=Path(__file__).resolve().parents[1]

def main():
    names=['rtl/bitnet_board_pkg.sv','rtl/bitnet_model_pkg.sv','rtl/lm_head_partition_controller.sv','tests/lm_head_width_tb.sv']
    tracked=names+['tools/sim_lm_head_width.py']
    def hashes(): return {p:hashlib.sha256((ROOT/p).read_bytes()).hexdigest() for p in tracked}
    sources=hashes()
    for ports in (2,3,4):
        out=ROOT/f'build/head-width-{ports}';out.mkdir(parents=True,exist_ok=True)
        receipt=out/'results.json';receipt.unlink(missing_ok=True)
        logs=[]
        for cmd in [['xvlog','--sv',*[str(ROOT/p) for p in names]],['xelab','lm_head_width_tb','--timescale','1ns/1ps','-generic_top',f'PORTS={ports}','-s','width_sim'],['xsim','width_sim','-runall']]:
            result=subprocess.run(['/tools/Xilinx/2025.2/Vivado/bin/'+cmd[0],*cmd[1:]],cwd=out,capture_output=True,text=True)
            log=result.stdout+result.stderr;logs.append(log);print(log,end='',flush=True)
            (out/'run.log').write_text(''.join(logs))
            if result.returncode or 'Fatal:' in log or 'FATAL' in log or (cmd[0]=='xsim' and 'PASS:' not in log): raise RuntimeError(f'{ports} ports {cmd[0]} failed')
        if sources!=hashes(): raise RuntimeError('Source drift')
        receipt.write_text(json.dumps(dict(passed=True,ports=ports,sources=sources,scope='Mocked children: contiguous beat-aligned partitions, capture overlap, staggered completion, counters, ties/signed zeros, errors. Not arithmetic, AXI or board performance.'),indent=2)+'\n')

if __name__=='__main__': main()
