# LM-head port-count experiment

Branch `performance-head-width`, based on `6dd836c`. This branch parameterizes
`lm_head_partition_controller` and `lm_head_parallel_dma` with `PORTS=2..4`.
The default remains two ports. It has not been integrated into the board's
port ownership logic, synthesized for wider configurations, or deployed.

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

Next extend the actual DMA testbench to three/four independent memory models,
compare exact logits and per-port read/write traffic, and measure cycle gains
on identical vocabulary spans. Synthesize each width and record fit/timing.
Investigate a smaller exact accumulator implementation before integrating
additional ports into the complete design. Preserve all supported BF16 input
ranges and the single final rounding; do not silently narrow arithmetic to
fit observed samples. Dynamic port ownership and end-to-end board benchmarks
remain necessary before claiming a chatbot improvement.
