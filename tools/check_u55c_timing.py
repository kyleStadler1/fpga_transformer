"""Check U55C routed timing and the frequency Vitis actually packaged."""
import argparse
import re
import subprocess
from pathlib import Path


def image_clocks(image_info, cfg):
    target = re.search(r"^kernel_frequency\s*=\s*0:(\d+)\s*$", cfg, re.M)
    if not target:
        raise ValueError("missing clock 0 frequency in the U55C link config")
    mhz = int(target[1])

    data_clock = re.search(
        r"Name:\s+DATA_CLK\s+Index:\s+\d+\s+Type:\s+DATA\s+Frequency:\s+([\d.]+) MHz",
        image_info)
    if not data_clock:
        raise ValueError("missing xclbin DATA_CLK")
    system_clock = re.search(
        r"Name:\s+ulp_ucs_aclk_kernel_00\s+Type:\s+SCALABLE\s+"
        r"Default Freq:\s+[\d.]+ MHz\s+Requested Freq:\s+([\d.]+) MHz\s+"
        r"Achieved Freq:\s+([\d.]+) MHz", image_info)
    if not system_clock or float(system_clock[1]) != mhz:
        raise ValueError(f"xclbin requested clock does not match {mhz} MHz")
    achieved = float(system_clock[2])
    data = float(data_clock[1])
    if not 0 < achieved <= mhz or data != int(achieved) or data <= 0:
        raise ValueError(f"inconsistent xclbin frequencies: data {data}, achieved {achieved} MHz")
    return mhz, data, achieved


def check_routed(report, mhz):
    lines = report.splitlines()
    header = next((i for i, line in enumerate(lines)
                   if line.lstrip().startswith("WNS(ns)")), None)
    if header is None:
        raise ValueError("missing routed Design Timing Summary")
    fields = lines[header + 2].split()
    if len(fields) != 12:
        raise ValueError("unexpected routed Design Timing Summary format")
    for name, start in (("setup", 0), ("hold", 4), ("pulse width", 8)):
        worst, total, failing, endpoints = fields[start:start + 4]
        if not (float(worst) >= 0 and float(total) == 0
                and int(failing) == 0 and int(endpoints) > 0):
            raise ValueError(f"{name}: worst slack {worst} ns, {failing}/{endpoints} failing")
    clock = re.search(
        r"^\s*clk_kernel_00_unbuffered_net\s+\{[^}]+\}\s+[\d.]+\s+([\d.]+)\s*$",
        report, re.M)
    if not clock or float(clock[1]) != mhz:
        raise ValueError(f"routed report does not constrain the kernel clock to {mhz} MHz")

    return f"{mhz:g} MHz: routed setup WNS {fields[0]} ns, hold WHS {fields[4]} ns, zero failing endpoints"


def check(report, image_info, cfg):
    target, data, achieved = image_clocks(image_info, cfg)
    if target != data or target != achieved:
        raise ValueError(f"xclbin did not achieve the {target} MHz target")
    return check_routed(report, target)


def check_bus_skew(report):
    constraints = re.split(r"^Id: [0-9]+\s*$", report, flags=re.M)[1:]
    slacks = []
    single_endpoints = 0
    for constraint in constraints:
        if "No bus skew paths found." in constraint and re.search(r"^Endpoints: 1$", constraint, re.M):
            single_endpoints += 1
            continue
        slack = re.search(r"^Slack \(MET\)\s*:\s*([.0-9]+)ns", constraint, re.M)
        if not slack or "(VIOLATED)" in constraint:
            raise ValueError("routed bus-skew constraint failed or could not be evaluated")
        slacks.append(float(slack[1]))
    if not slacks:
        raise ValueError("bus-skew report contains no measured constraints")
    return (f"{len(slacks)} bus-skew constraints met, minimum slack {min(slacks):.3f} ns, "
            f"{single_endpoints} single-endpoint constraints")


def banked_signoff(args):
    target, data, achieved = image_clocks(args.image_info.read_text(), args.config.read_text())
    work = args.image_info.resolve().parent
    if target == data == achieved:
        print(check_routed(args.report.read_text(), target))
        print(check_bus_skew((work / "final-bus-skew.rpt").read_text()))
        return

    script = Path(__file__).resolve().parents[1] / "boards/u55c/vitis/verify_routed_clock.tcl"
    for mhz in sorted({data, achieved}):
        out = work / f"signoff-{mhz:g}MHz"
        out.mkdir(exist_ok=True)
        subprocess.run(["vivado", "-mode", "batch", "-nojournal", "-log", str(out / "vivado.log"),
                        "-source", str(script), "-tclargs", str(args.routed_dcp.resolve()), f"{mhz:g}",
                        str(out)], cwd=out, check=True)
        print(check_routed((out / "timing-routed.rpt").read_text(), mhz))
        print(check_bus_skew((out / "final-bus-skew.rpt").read_text()))


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("report", type=Path)
    parser.add_argument("image_info", type=Path)
    parser.add_argument("config", type=Path)
    parser.add_argument("--routed-dcp", type=Path,
                        help="verify Banked16 at each packaged clock when Vitis scales the clock")
    args = parser.parse_args()
    try:
        if args.routed_dcp:
            banked_signoff(args)
        else:
            print(check(args.report.read_text(), args.image_info.read_text(), args.config.read_text()))
    except (ValueError, OSError, IndexError, subprocess.CalledProcessError) as exc:
        parser.exit(1, f"U55C timing check failed: {exc}\n")
