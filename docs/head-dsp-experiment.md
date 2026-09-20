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

## Complete three-port head synthesis

The complete three-port head synthesizes to 45,304 LUTs, 34,491 registers,
six BRAM tiles and 171 DSPs, with +3.050 ns estimated setup slack at 100 MHz.
The unchanged mapping used 58,286 LUTs, so this saves 12,982 LUTs in the
complete head. The source snapshot is `324ede3`; source hashes were checked
after synthesis. This remains an out-of-context result, not full-board timing.

Vivado warns that the wide feedback accumulators cannot map to DSP cascades
without additional pipeline registers; those stay in LUT logic. It maps the
wide reduction adders into DSP cascades but warns that the cascades are not
fully pipelined. Preserve that distinction when assessing frequency: positive
synthesis estimates do not establish routed timing. Warning text is archived
with the reports.

Next validate this mapped netlist or a routed complete candidate. Additional
LUT savings may require changing the accumulator organization rather than
adding mapping attributes. Any such change must retain exact 315-bit modular
accumulation and the supported BF16 range, including cancellation and signed
results; final BF16 rounding must remain unchanged.


## Complete DMA regression and mapped functional check

The DSP-annotated RTL now passes all 40 complete DMA commands at each of two,
three, and four ports, including five checkpoint cases per width. Exact logits,
argmax ties, traffic ownership, stalls and AXI faults pass. Receipts are in
`results/head-dsp-2026-09-20/wide-dma-{2,3,4}.json`.

`python -m tools.sim_lm_head_mapped` synthesizes the exact dot engine, writes a
functional netlist, and replays the existing 564 exact arithmetic cases using
AMD primitive models. It checks unchanged 331-cycle full-row latency and hashes
all sources, vectors and generated artifacts. Only the initial testbench reset
is extended to allow the primitive global reset to release. The run passes all 564 cases, including 414 checkpoint rows, with unchanged
331-cycle full-row latency. DSP cascade model warnings still require
inspection alongside full implementation DRC and timing. Source-bound receipt
and simulator log are archived as mapped-dot-* in the results directory.

A separate complete accelerator branch, `performance-head-three` at ffd201b,
uses this arithmetic and three head ports with temporary HP2 ownership.
Its public integration tests pass and full implementation is running. Neither
candidate has been activated on the board.


The synthesized functional netlist pass applies to the original 315-bit DSP
reduction mapping used by the three-port candidate, not the newer column
accumulator. That separate candidate has its own 645-case mapped regression
in progress. Neither functional test substitutes for routed setup/hold or
physical full-model acceptance.
