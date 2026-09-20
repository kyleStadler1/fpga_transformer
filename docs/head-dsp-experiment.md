# DSP mapping for the exact LM head

Branch `performance-head-dsp`, based on `64d26f6`. The only arithmetic-source
changes are `use_dsp="yes"` attributes on product, accumulator and reduction
registers. Operand ranges, 315-bit signed accumulation, pipeline stages,
handshakes and final rounding are unchanged. This is not merged or deployed.

Standalone synthesis with identical scripts and a nominal 100 MHz clock gives:

| Mapping | LUTs | Registers | DSPs | Estimated setup slack |
| --- | ---: | ---: | ---: | ---: |
| Baseline | 17,917 | 10,454 | 0 | +4.201 ns |
| DSP attributes | 13,772 | 10,142 | 57 | +3.050 ns |

This saves 4,145 LUTs (23.1%) per exact-dot engine. The timing values are
out-of-context synthesis estimates; neither design was placed/routed in this
experiment. Actual board timing, power and throughput remain unverified.

The exact-dot regression passes 564 cases, including checkpoint-derived rows,
finite BF16 extremes, cancellation, stalls, reset and error handling. A
no-stall 2,560-element command remains 331 cycles. This is RTL simulation;
a synthesized-netlist or physical test is still needed to validate the mapped
implementation in the complete accelerator.

Reproduce with `.venv/bin/python -m tools.sim_lm_head_dot --reference-root
/home/kyle/fpga_transformer` and batch Vivado using
`scripts/synth_head_dot.tcl -tclargs DOT_SOURCE OUTPUT_DIRECTORY`. The baseline
source is `rtl/lm_head_dot.sv` from `64d26f6`. Source hashes and reports are in
`results/head-dsp-2026-09-20/`.

Next synthesize the complete two/three/four-port head with this mapping,
validate exact multiport arithmetic, and route the best complete accelerator
configuration. The observed savings suggest three ports may fit; four still
needs additional resource reduction. Confirm those estimates in the full
design before integrating dynamic HP-port ownership or claiming a speedup.
