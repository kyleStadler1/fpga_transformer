"""Bind separate read-probe builds to exact sources."""
import hashlib
import json
from pathlib import Path
import sys
ROOT=Path(__file__).resolve().parents[1]
OUT=ROOT/"build/read-probe"
MANIFEST=OUT/"inputs.json"
NAMES=["rtl/bitnet_board_pkg.sv","rtl/axi_read_stream.sv","rtl/multiport_read_probe.sv",
       "rtl/read_probe_registers.sv","rtl/read_probe_control.sv","rtl/read_probe_flat.sv","rtl/read_probe_wrapper.v",
       "scripts/create_read_probe_project.tcl","scripts/build_read_probe.tcl","scripts/synth_limits.tcl",
       "boards/kv260/probe_board_config.tcl","boards/kv260/probe_clock.xdc","tools/read_probe_build.py"]
def sha(path): return hashlib.sha256(path.read_bytes()).hexdigest()
def main():
    phase=sys.argv[1]
    if phase=="begin":
        if MANIFEST.exists(): raise SystemExit("Probe inputs already recorded; inspect the existing build")
        OUT.mkdir(parents=True,exist_ok=True)
        MANIFEST.write_text(json.dumps({n:sha(ROOT/n) for n in NAMES},indent=2)+"\n")
    elif phase in {"inputs","finish"}:
        inputs=json.loads(MANIFEST.read_text())
        if set(inputs)!=set(NAMES): raise SystemExit("Probe source set changed")
        for n,h in inputs.items():
            if sha(ROOT/n)!=h: raise SystemExit(f"Probe source changed: {n}")
        if phase=="finish":
            result=json.loads((OUT/"result.json").read_text())
            if not result["passed"] or result["setup_slack_ns"]<0 or result["hold_slack_ns"]<0:
                raise SystemExit("Probe timing not accepted")
            artifacts=["read-probe.bit","read-probe.xsa","timing.rpt","utilization.rpt","result.json","inputs.json"]
            (OUT/"build-receipt.json").write_text(json.dumps(dict(passed=True,sources=inputs,
                artifacts={n:sha(OUT/n) for n in artifacts},scope="Source-bound physical probe build; not board measurements"),indent=2)+"\n")
    else: raise SystemExit("Usage: begin|inputs|finish")
if __name__=="__main__": main()
