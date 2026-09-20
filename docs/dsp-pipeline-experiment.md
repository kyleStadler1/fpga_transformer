# Registered DSP projection reduction

Based on the combined shared-quantizer / four-port projection / grouped
attention / weighted-V rounding candidate at 100 MHz.

The earlier DSP mapping failed isolated timing with WNS -20.767 ns because
Vivado formed a combinational cascade of 30 DSP ALUs. This candidate places
an elastic register at every binary reduction level, plus the signed-term
input stage. It retains one accepted beat per cycle when downstream is ready.
Packet last/error metadata follows the same stalls; reset clears all validity.
Unneeded data resets are omitted; invalid stage contents cannot be consumed.

The dot-product test passes 39 packets / 3857 beats, including randomized
backpressure, invalid codes, partial-packet reset, and pending-result reset.
The latter now waits for completion with a 32-cycle bound instead of assuming
two cycles. Source hashes were verified before archiving the receipt.

Four-port shared-quantizer DMA validation and isolated synthesis/routing are
running. Full-layer validation, full-chip timing, deployment and performance
remain unproven. No board firmware was changed.

The four-port shared-quantizer DMA test now passes all 190 commands,
including independent CPU-reference sums, padding, canaries, bounds, faults
and reset. Receipt source hashes verified. Physical routing remains pending.

Additional reset coverage passes: 16 reset ages exercise partial and filled
elastic pipelines with poisoned packet metadata and blocked output. Each
reset must discard every queued result; a fresh exact packet must then pass
without stale sum/error state. The updated source-bound dot receipt is archived.

Isolated synthesis completes with 28,699 LUTs, 13,600 fabric registers,
100 BRAM tiles and 800 DSPs. This is 296 more DSPs than the previous
unpipelined projection block; added to the combined core estimate it would
exceed the 1,248-DSP device budget. Do not proceed to full-chip implementation
with this mapping. The separate performance-dsp-adders branch keeps sign
selection in LUTs and limits forced DSP mapping to registered addition levels.
The current isolated route is retained to measure the pipeline timing.

Full public-layer validation passes: 20 commands, 126 stages, 434,560 exact
BF16 intermediate values. Source hashes verified. Matched fixtures have the
same command/error/stage/read/write counts as the combined unpipelined
baseline; cycle differences are archived, not claimed as board speedup.

Source-verified isolated routing passes 100 MHz: setup +0.675 ns, hold
+0.010 ns. This establishes the registered reduction can close isolated
timing; the 800-DSP mapping still exceeds the combined device budget.
Proceed with the selective-DSP variant rather than deploy this experiment.
