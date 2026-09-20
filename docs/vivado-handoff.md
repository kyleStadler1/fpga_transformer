# Vivado project matching RC2

From `/home/kyle/fpga_transformer`, run:

```bash
scripts/open_control_project.sh --verify-only
scripts/open_control_project.sh
```

The completed deployed project is:
`/home/kyle/fpga_transformer/.cache/performance-grouped-three-worktree/build/control/project/bitnet_control.xpr`.
The opener verifies that frozen build and its firmware package before opening.
The root R&D sources may differ; the `release-rc2` hardware sources match this
completed build exactly. `--working` is a separate development project.

Hardware: K26, 100 MHz, two projection ports, three head ports, two-query
grouped attention, ABI2 five-trit weights. Full routed setup/hold +0.018/+0.010 ns;
108,568 LUTs, 58,233 registers, 117.5 BRAM tiles, 530 DSPs. Inspect timing,
utilization and power reports in this project. All transformer math runs in PL;
tokenization/chat/loading run on PS. DDR is external to on-chip power estimates.

Preserve the frozen worktree because the XPR references its source files.
The packed model is loaded into reserved DDR, not embedded in the XPR.
The later compact-head project's placement was deliberately stopped for the
pause and must not be presented as the running firmware. See rc2-pause.md.

To reproduce, use committed `release-rc2` source, Vivado 2025.2 and the documented
model assets, then `scripts/build_control.tcl -tclargs synth` followed by
`-tclargs implement`. Packaging must verify source hashes and final timing.
Rebuilding is development work and is paused until requested.
