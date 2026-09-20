"""Validate the standalone simultaneous multiport DDR read probe."""
import hashlib
import json
import os
from pathlib import Path
import subprocess

ROOT = Path(__file__).resolve().parents[1]

def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()

def main():
    work = ROOT / "build/read-probe-sim"
    work.mkdir(parents=True, exist_ok=True)
    receipt = work / "results.json"
    receipt.unlink(missing_ok=True)
    sources = ["rtl/bitnet_board_pkg.sv", "rtl/axi_read_stream.sv",
               "rtl/multiport_read_probe.sv", "tests/multiport_read_probe_tb.sv"]
    hashes = {name: digest(ROOT/name) for name in sources + ["tools/sim_read_probe.py"]}
    binaries = Path(os.environ.get("VIVADO_BIN", "/tools/Xilinx/2025.2/Vivado/bin"))
    commands = [["xvlog", "--sv", *[str(ROOT/name) for name in sources]],
                ["xelab", "--timescale", "1ns/1ps", "multiport_read_probe_tb", "-s", "read_probe_sim"],
                ["xsim", "read_probe_sim", "-runall"]]
    log = ""
    marker = "PASS: 20 read probe commands"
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
    receipt.write_text(json.dumps(dict(passed=True, commands=20, sources=hashes,
        log_sha256=digest(work/"simulation.log"),
        scope="Standalone read-probe control/data checks with independent AXI responders; not physical DDR bandwidth"), indent=2)+"\n")

if __name__ == "__main__":
    main()
