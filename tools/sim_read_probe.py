"""Validate the standalone simultaneous multiport DDR read probe."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import subprocess

ROOT = Path(__file__).resolve().parents[1]

def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()

def main():
    parser=argparse.ArgumentParser(description=__doc__)
    group=parser.add_mutually_exclusive_group()
    group.add_argument("--registers",action="store_true")
    group.add_argument("--control",action="store_true")
    group.add_argument("--wrapper",action="store_true")
    args=parser.parse_args()
    args.control = args.control or args.wrapper
    work = ROOT / ("build/read-probe-wrapper-sim" if args.wrapper else "build/read-probe-control-sim" if args.control else "build/read-probe-registers-sim" if args.registers else "build/read-probe-sim")
    work.mkdir(parents=True, exist_ok=True)
    receipt = work / "results.json"
    receipt.unlink(missing_ok=True)
    sources = ["rtl/bitnet_board_pkg.sv", "rtl/axi_read_stream.sv",
               "rtl/multiport_read_probe.sv", "tests/multiport_read_probe_tb.sv"]
    if args.registers:
        sources=["rtl/bitnet_board_pkg.sv","rtl/read_probe_registers.sv","tests/read_probe_registers_tb.sv"]
    if args.control:
        sources=["rtl/bitnet_board_pkg.sv","rtl/axi_read_stream.sv","rtl/multiport_read_probe.sv",
                 "rtl/read_probe_registers.sv","rtl/read_probe_control.sv","tests/read_probe_control_tb.sv"]
    if args.wrapper: sources.extend(["rtl/read_probe_flat.sv","rtl/read_probe_wrapper.v"])
    top="read_probe_control_tb" if args.control else "read_probe_registers_tb" if args.registers else "multiport_read_probe_tb"
    hashes = {name: digest(ROOT/name) for name in sources + ["tools/sim_read_probe.py"]}
    binaries = Path(os.environ.get("VIVADO_BIN", "/tools/Xilinx/2025.2/Vivado/bin"))
    commands = [["xvlog", "--sv", *[str(ROOT/name) for name in sources if not name.endswith(".v")]],
                ["xelab", "--timescale", "1ns/1ps", top, *(["-generic_top","WRAPPER=1"] if args.wrapper else []), "-s", "read_probe_sim"],
                ["xsim", "read_probe_sim", "-runall"]]
    if args.wrapper: commands.insert(1,["xvlog",str(ROOT/"rtl/read_probe_wrapper.v")])
    log = ""
    marker = "PASS: 20 integrated read probe commands" if args.control else "PASS: probe AXI-Lite ordering" if args.registers else "PASS: 20 read probe commands"
    for command in commands:
        result = subprocess.run([str(binaries/command[0]), *command[1:]], cwd=work,
                                stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
        log += result.stdout
        (work/"simulation.log").write_text(log)
        print(result.stdout, end="", flush=True)
        if result.returncode or "Fatal:" in result.stdout or "FATAL" in result.stdout:
            raise SystemExit(f"{command[0]} failed")
        if command[0] == "xsim" and marker not in result.stdout:
            raise SystemExit("Missing simulation completion")
    for name, expected in hashes.items():
        if digest(ROOT/name) != expected:
            raise SystemExit(f"Source changed: {name}")
    receipt.write_text(json.dumps(dict(passed=True, commands=None if args.registers else 20, sources=hashes,
        log_sha256=digest(work/"simulation.log"),
        scope=("Flattened four-port board wrapper plus AXI-Lite and real readers against independent responders; writes prohibited; no physical measurement" if args.wrapper else "Integrated AXI-Lite plus four real readers against independent AXI responders; not physical bandwidth" if args.control else "Probe AXI-Lite register tests with mock backend; not integrated DDR traffic" if args.registers else "Standalone read-probe control/data checks with independent AXI responders; not physical DDR bandwidth")), indent=2)+"\n")

if __name__ == "__main__":
    main()
