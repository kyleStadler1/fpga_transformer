"""Check the synthesized DSP dot netlist against the existing exact RTL vectors."""
import json
import re
import shutil
import subprocess

from tools.fetch_model import sha256
from tools.model_spec import ROOT

BIN = '/tools/Xilinx/2025.2/Vivado/bin/'
GLBL = '/tools/Xilinx/2025.2/Vivado/data/verilog/src/glbl.v'


def main():
    reference = ROOT / 'build/lm_head_dot_sim'
    receipt = json.loads((reference / 'results.json').read_text())
    if not receipt['passed'] or sha256(reference / 'vectors.txt') != receipt['vectors_sha256']:
        raise ValueError('Missing or stale exact RTL vectors')
    for path, digest in receipt['sources'].items():
        if sha256(ROOT / path) != digest:
            raise ValueError(f'Stale RTL reference: {path}')
    out = ROOT / 'build/lm_head_mapped_sim'
    out.mkdir(parents=True, exist_ok=True)
    (out / 'results.json').unlink(missing_ok=True)
    shutil.copyfile(reference / 'vectors.txt', out / 'vectors.txt')
    # Primitive GSR releases at 100 ns. Extend only the initial reset before
    # replaying the identical commands, active reset, stalls and exact values.
    tb = (ROOT / 'tests/lm_head_dot_tb.sv').read_text()
    old = 'repeat(3) tick(); resetn=1; tick();'
    if tb.count(old) != 1:
        raise ValueError('Unexpected testbench startup')
    tb = tb.replace(old, 'repeat(20) tick(); resetn=1; tick();')
    # Synthesis changes hierarchy ports: rounder.in_valid may become the
    # top-level stream-valid net. Check the stable final sum at public DONE
    # instead of assuming preserved internal control names in a netlist.
    monitor = ('    always @(posedge clk) if(resetn && dut.rounder.in_valid && errors==0 && dut.total!==expected_accumulator)\n'
               '        $fatal(1,"Exact accumulator mismatch in case %0d",commands);\n')
    if monitor in tb:
        tb = tb.replace(monitor, '')
        completion = '            while(!done) tick();'
        if tb.count(completion) != 1:
            raise ValueError('Unexpected completion check')
        tb = tb.replace(completion, completion + '\n            if(expected_errors==0 && dut.total!==expected_accumulator) $fatal(1,"Mapped exact sum mismatch case %0d",commands);')
    tb = tb.replace('commands=commands+1;', 'commands=commands+1; if(commands%64==0) $display("PROGRESS: %0d mapped dots checked",commands);')
    (out / 'mapped_tb.sv').write_text(tb)
    tcl = '''set_param general.maxThreads 2
read_verilog -sv {%s}
read_verilog -sv {%s}
synth_design -top lm_head_dot -part xck26-sfvc784-2LV-c -mode out_of_context
create_clock -name clk -period 10 [get_ports clk]
report_utilization -file utilization.rpt
write_checkpoint -force mapped.dcp
write_verilog -force -mode funcsim mapped.v
''' % (ROOT / 'rtl/lm_head_round.sv', ROOT / 'rtl/lm_head_dot.sv')
    (out / 'synth.tcl').write_text(tcl)
    tracked = {**receipt['sources'], 'tools/sim_lm_head_mapped.py': sha256(ROOT / 'tools/sim_lm_head_mapped.py')}
    match = None
    commands = [
        ['vivado', '-mode', 'batch', '-source', 'synth.tcl', '-log', 'synth.log', '-journal', 'synth.jou'],
        ['xvlog', 'mapped.v', GLBL],
        ['xvlog', '--sv', 'mapped_tb.sv'],
        ['xelab', '-L', 'unisims_ver', '-L', 'unimacro_ver', 'lm_head_dot_tb', 'glbl', '-s', 'mapped_sim'],
        ['xsim', 'mapped_sim', '-runall'],
    ]
    for index, command in enumerate(commands):
        log_path = out / f'{index}-{command[0]}.log'
        with log_path.open('w') as log:
            result = subprocess.run([BIN + command[0], *command[1:]], cwd=out, stdout=log, stderr=subprocess.STDOUT)
        content = log_path.read_text()
        print(content[-3000:], flush=True)
        if result.returncode or 'Fatal:' in content or 'FATAL' in content:
            raise RuntimeError(f'{command[0]} failed; see {log_path}')
        if command[0] == 'xsim':
            match = re.search(r'PASS: (\d+) exact LM-head dots; no-stall 2560-element command (\d+) cycles', content)
    if not match or int(match[1]) != receipt['commands'] or int(match[2]) != receipt['full_row_cycles']:
        raise ValueError('Incomplete or changed mapped arithmetic/latency')
    if any(sha256(ROOT / p) != h for p, h in tracked.items()):
        raise ValueError('Source drift')
    if sha256(out / 'vectors.txt') != receipt['vectors_sha256']:
        raise ValueError('Vector drift')
    (out / 'results.json').write_text(json.dumps(dict(
        passed=True, commands=int(match[1]), model_cases=receipt['model_cases'],
        full_row_cycles=int(match[2]), sources=tracked, provenance=receipt['provenance'],
        artifacts={p: sha256(out / p) for p in ['synth.tcl', 'mapped_tb.sv', 'mapped.v', 'mapped.dcp', 'vectors.txt', 'utilization.rpt', '4-xsim.log']},
        scope='Synthesized functional DSP netlist with AMD primitive models; exact dot outputs, errors, stalls and resets. No timing simulation, routed timing, complete head or physical validation.'
    ), indent=2) + '\n')


if __name__ == '__main__':
    main()
