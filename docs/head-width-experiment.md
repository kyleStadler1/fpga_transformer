# LM-head port-count experiment

Branch `performance-head-width`, based on `6dd836c`. This branch parameterizes
`lm_head_partition_controller` and `lm_head_parallel_dma` with `PORTS=2..4`.
The default remains two ports. It has not been integrated into the board's
port ownership logic or deployed. Wider synthesis is the next fit check.

## Partition and numerical contract

The existing two-port split is preserved exactly. Three/four-port commands
distribute complete eight-logit beats among contiguous vocabulary partitions;
the final active partition owns any partial beat. No child writes across its
partition boundary. Commands whose captured output overlaps the hidden input
use one child. All enabled children must drain before completion, all fault
bits are combined, and equal maxima (including signed zeros) retain the lower
vocabulary row. Arithmetic inside each child is unchanged.

An initial generalization rounded every partition upward and sometimes left a
port idle despite enough rows. The width tests caught that case. The current
split distributes complete beats before assigning the final tail.

## Current evidence

Run `.venv/bin/python -m tools.sim_lm_head_width` to exercise 199/200/201 mocked
controller commands at two/three/four ports. These cover all sizes 1..65,
large commands, capture boundaries, overlapping captures, independently
staggered acceptance/completion, counters, ties, signed zeros and each child's
fault path. This tests scheduling, not multiport arithmetic or DDR throughput.

The existing partition-controller regression also passes all 94 commands.
The existing `.venv/bin/python -m tools.sim_lm_head_parallel_dma` passes 53
commands using two real arithmetic/AXI children, exact captured logits/argmax,
canaries, bounds, faults and reset. These are synthetic fixtures, not source
checkpoint rows. Receipts are in `results/head-width-2026-09-20/`.

## Resource constraint and next work

The routed `a23d8e7` hierarchy has 39,070 LUTs in its two-port head, with
19,121 and 19,129 LUTs in the individual DMA children. Most of each child is
the exact BF16 dot operator (about 18,000 LUTs). The complete placed design
already used 102,198 of 117,120 LUTs. Simply adding another unchanged child
is therefore likely too large; this is an estimate from the existing design,
not a synthesis result for this branch.

The new `.venv/bin/python -m tools.sim_lm_head_wide_dma --reference-root
/home/kyle/fpga_transformer` passes 40 actual-DMA commands at each of two,
three and four ports. Five cases use checkpoint-derived hidden vectors and
embedding rows. Independent AXI queues share one backing memory; the test
checks exact captured logits/argmax, per-port traffic, output beat ownership,
canaries, protected inputs and global AXI faults. Fixture hashes match across
all widths. The model permits each port to transfer independently; it does
not emulate shared physical DDR contention.

`results/head-width-2026-09-20/dma-comparison.json` records measured simulation
cycles at 128 and 256 vocabulary rows with capture on/off. These spans are
microbenchmarks, not the complete 128,256-row vocabulary or chatbot timings.

Run `scripts/synth_head_width.tcl -tclargs PORTS` in batch Vivado for each
width and record fit/timing. The script reports out-of-context estimates only;
it does not place/route or accept a board image.
Investigate a smaller exact accumulator implementation before integrating
additional ports into the complete design. Preserve all supported BF16 input
ranges and the single final rounding; do not silently narrow arithmetic to
fit observed samples. Dynamic port ownership and end-to-end board benchmarks
remain necessary before claiming a chatbot improvement.

## Completed standalone synthesis

| Ports | LUTs | Registers | BRAM tiles | DSPs | Estimated setup slack |
| --- | ---: | ---: | ---: | ---: | ---: |
| 3 | 58,286 | 35,427 | 6 | 0 | +4.201 ns |
| 4 | 76,975 | 47,127 | 8 | 0 | +4.201 ns |

These are standalone synthesized heads at nominal 100 MHz, not routed
complete accelerators. The source snapshot is `64d26f6`; all recorded source
hashes were checked after both runs. Both require resource reduction to fit
with the rest of the accelerator at its current size. The separate
`performance-head-dsp` branch explores that reduction.
