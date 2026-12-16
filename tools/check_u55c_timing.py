"""Check U55C routed timing and the frequency Vitis actually packaged."""
import argparse
import re
from pathlib import Path


def check(report, image_info, cfg):
    target = re.search(r"^kernel_frequency\s*=\s*0:(\d+)\s*$", cfg, re.M)
    if not target:
        raise ValueError("missing clock 0 frequency in the U55C link config")
    mhz = int(target[1])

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

    data_clock = re.search(
        r"Name:\s+DATA_CLK\s+Index:\s+\d+\s+Type:\s+DATA\s+Frequency:\s+([\d.]+) MHz",
        image_info)
    if not data_clock or float(data_clock[1]) != mhz:
        raise ValueError(f"xclbin DATA_CLK does not match {mhz} MHz")
    system_clock = re.search(
        r"Name:\s+ulp_ucs_aclk_kernel_00\s+Type:\s+SCALABLE\s+"
        r"Default Freq:\s+[\d.]+ MHz\s+Requested Freq:\s+([\d.]+) MHz\s+"
        r"Achieved Freq:\s+([\d.]+) MHz", image_info)
    if not system_clock or any(float(freq) != mhz for freq in system_clock.groups()):
        raise ValueError(f"xclbin requested and achieved kernel clocks must both be {mhz} MHz")
    return f"{mhz} MHz: routed setup WNS {fields[0]} ns, hold WHS {fields[4]} ns, zero failing endpoints"


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("report", type=Path)
    parser.add_argument("image_info", type=Path)
    parser.add_argument("config", type=Path)
    args = parser.parse_args()
    try:
        print(check(args.report.read_text(), args.image_info.read_text(), args.config.read_text()))
    except (ValueError, OSError, IndexError) as exc:
        parser.exit(1, f"U55C timing check failed: {exc}\n")
