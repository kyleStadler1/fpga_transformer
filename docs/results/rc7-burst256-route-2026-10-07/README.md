# RC7 burst-256 terminal route result

The bounded RC7 build changed the `axi_read_stream` burst length from 64 to 256 beats in `matvec_dma` and `lm_head_dma`; outstanding depth remained eight. The completed routed run failed the timing gate: WNS -0.319 ns, TNS -467.840 ns across 4,770 endpoints, WHS +0.005 ns, and pulse-width slack +0.541 ns. There were zero unconstrained endpoints. The worst path remains in the unchanged vector core, from `length_reg[0]/C` to `cache_reg_bram_3/REGCEB`; its 3.973 ns data path is 1.165 ns logic and 2.808 ns routing.

Compared with the RC6 245 MHz board-validated reference (WNS -0.125 ns, WHS +0.006 ns, pulse-width slack +0.541 ns), RC7 regressed setup by 0.194 ns and hold by 0.001 ns, with unchanged pulse-width slack. The full build's exit code 1 reflects the failed timing gate. The generated run-local bitstream was not exported or archived; this result is not timing closure or board validation.

The routed implementation used 96,770 CLB LUTs, 83,868 CLB registers, 136 block RAM tiles, and 612 DSPs. The complete frozen-input receipt and route reports are included here. `terminal-results.json` contains the measured values and reference DCP hashes.

## Isolated incremental repair trial

After the separate softmax OOC review, `scripts/repair_burst256_incremental.tcl` can create `impl_rc7_incremental` from the already completed `synth_1`, preserving `impl_1`. It copies the original run's `FLOW`, `STRATEGY`, and `CONSTRSET`, uses the RC6 final post-route-physopt checkpoint as `INCREMENTAL_CHECKPOINT`, and keeps the original `AggressiveExplore` post-route physopt step. The script checks the 76-entry frozen input manifest and the RC6 reference, RC7 synthesis-parent, and RC7 original optimized-netlist hashes, refuses to reset or overwrite an existing repair run, and verifies that `current_run` remains on `impl_1`. Reports and checkpoints go to the ignored `build/control/incremental-repair/` directory; the script writes no canonical bitstream/XSA exports. Its standalone invocation is:

```sh
vivado -mode batch -source scripts/repair_burst256_incremental.tcl
```

It writes repair-only timing, critical-path, utilization, DRC, methodology, incremental-reuse, log, checkpoint, metadata, and checksum artifacts to that ignored build directory. This is a routing experiment; a passing result still requires review and a separately authorized export/board-validation step.

## Evidence files

- `timing.rpt` and `postroute-physopt-timing.rpt`: final timing summary and critical paths.
- `routed-timing.rpt`: pre-final-physopt routed timing report.
- `utilization.rpt`: final implementation resource report.
- `impl_1-runme.log`: completed implementation log, including internal bitgen completion.
- `routed-drc.rpt` and `routed-methodology.rpt`: implementation diagnostics.
- `build-inputs.json`: frozen source manifest copied from the terminal build.
- `clock.json`: generated clock configuration receipt.
- `terminal-results.json`: compact result and matched RC6 comparison.

`SHA256SUMS` covers this archived terminal evidence. Repair-run evidence is kept separately in the ignored build directory and can be selectively archived after review.
