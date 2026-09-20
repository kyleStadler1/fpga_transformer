#!/usr/bin/env python3
"""Create an xmutil firmware package from the timing-checked DDR probe build."""
import argparse
import hashlib
import json
import os
import re
from pathlib import Path
import shutil
import subprocess
from tools.read_probe_build import NAMES

ROOT = Path(__file__).resolve().parents[1]


def sha(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def verify_probe(root):
    build=root/'build/read-probe'
    receipt=json.loads((build/'build-receipt.json').read_text())
    if not receipt.get('passed') or set(receipt['sources'])!=set(NAMES):
        raise ValueError('Missing complete probe source receipt')
    for name,digest in receipt['sources'].items():
        if sha(root/name)!=digest: raise ValueError(f'Probe source changed: {name}')
    expected={'read-probe.bit','read-probe.xsa','timing.rpt','utilization.rpt','result.json','inputs.json'}
    if set(receipt['artifacts'])!=expected: raise ValueError('Incomplete probe artifact set')
    for name,digest in receipt['artifacts'].items():
        if sha(build/name)!=digest: raise ValueError(f'Probe artifact changed: {name}')
    if json.loads((build/'inputs.json').read_text())!=receipt['sources']:
        raise ValueError('Probe input manifest differs from receipt')
    result=json.loads((build/'result.json').read_text())
    if not result['passed'] or result['clock_mhz']!=100 or result['setup_slack_ns']<0 or result['hold_slack_ns']<0:
        raise ValueError('Probe clock/timing not accepted')
    timing=(build/'timing.rpt').read_text()
    if 'All user specified timing constraints are met.' not in timing:
        raise ValueError('Probe timing summary did not pass')
    return receipt


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--vivado-bin', type=Path, default=Path(os.environ.get('VIVADO_BIN', '/tools/Xilinx/2025.2/Vivado/bin')))
    args = parser.parse_args()
    config=(ROOT/'boards/kv260/probe_board_config.tcl').read_text()
    def setting(name):
        match=re.search(r'^set '+name+r' (0x[0-9a-fA-F]+|[0-9]+)$',config,re.MULTILINE)
        if not match: raise ValueError(f'Missing probe setting {name}')
        return int(match[1],0)
    cfg=dict(control_base=setting('BITNET_CONTROL_BASE'),control_bytes=setting('BITNET_CONTROL_BYTES'),clock_hz=setting('BITNET_PL_CLOCK_HZ'),outstanding=setting('BITNET_PROBE_OUTSTANDING'),burst_beats=setting('BITNET_PROBE_BURST_BEATS'))
    build = ROOT / 'build/read-probe'
    try:
        receipt = verify_probe(ROOT)
    except (OSError, ValueError, KeyError) as error:
        raise SystemExit(f'No valid completed probe build: {error}') from error
    timing = (build / 'timing.rpt').read_text()
    if 'All user specified timing constraints are met.' not in timing:
        raise SystemExit('Probe build has not passed timing')
    if not re.search(r'^clk_pl_0\s+\{[^}]+\}\s+10\.000\s+100\.000\s*$', timing, re.MULTILINE):
        raise SystemExit('Probe timing report must constrain the physical PL clock to 100 MHz')
    output = ROOT / 'build/firmware/bitnet-read-probe-b64'
    output.mkdir(parents=True, exist_ok=True)
    bit = output / 'bitnet-read-probe-b64.bit'
    shutil.copyfile(build / 'read-probe.bit', bit)
    bif = output / 'bitnet-read-probe-b64.bif'
    bif.write_text('all:\n{\n    bitnet-read-probe-b64.bit\n}\n')
    subprocess.run([str(args.vivado_bin / 'bootgen'), '-arch', 'zynqmp', '-image', bif.name,
                    '-process_bitstream', 'bin', '-w', 'on'], cwd=output, check=True)
    base, size = cfg['control_base'], cfg['control_bytes']
    dts = output / 'bitnet-read-probe-b64.dts'
    dts.write_text(f'''/dts-v1/;
/plugin/;
/ {{
    fragment@0 {{
        target = <&fpga_full>;
        __overlay__ {{
            #address-cells = <2>;
            #size-cells = <2>;
            firmware-name = "bitnet-read-probe-b64.bit.bin";
            resets = <&zynqmp_reset 116>, <&zynqmp_reset 117>,
                     <&zynqmp_reset 118>, <&zynqmp_reset 119>;
        }};
    }};
    fragment@1 {{
        target = <&amba>;
        __overlay__ {{
            #address-cells = <2>;
            #size-cells = <2>;
            bitnet_control: bitnet-read-probe-b64@{base:x} {{
                compatible = "generic-uio";
                linux,uio-name = "bitnet-control";
                reg = <0x{base >> 32:x} 0x{base & 0xffffffff:x} 0x{size >> 32:x} 0x{size & 0xffffffff:x}>;
                interrupt-parent = <&gic>;
                interrupts = <0 89 4>;
                clocks = <&zynqmp_clk 71>;
                clock-names = "s_axi_aclk";
                status = "okay";
            }};
        }};
    }};
}};
''')
    subprocess.run([str(args.vivado_bin / 'dtc'), '-@', '-I', 'dts', '-O', 'dtb',
                    '-o', str(output / 'bitnet-read-probe-b64.dtbo'), str(dts)], check=True)
    (output / 'shell.json').write_text(json.dumps({'shell_type': 'XRT_FLAT', 'num_slots': '1'}, indent=2) + '\n')
    files = ['bitnet-read-probe-b64.bit.bin', 'bitnet-read-probe-b64.dtbo', 'shell.json']
    manifest = dict(application='bitnet-read-probe-b64', board=cfg,
                    files={f: dict(bytes=(output / f).stat().st_size, sha256=sha(output / f)) for f in files},
                    sources=receipt['sources'],
                    packaging_sources={'tools/package_read_probe.py':sha(Path(__file__))},
                    build_artifacts=receipt['artifacts'],
                    timing_sha256=sha(build / 'timing.rpt'))
    (output / 'manifest.json').write_text(json.dumps(manifest, indent=2) + '\n')
    print(f'PASS: firmware package at {output}')


if __name__ == '__main__':
    main()
