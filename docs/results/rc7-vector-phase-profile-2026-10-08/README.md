# Bounded vector phase measurement — 2026-10-08

Committed profiler: `db2e50e`. Re-run after diagnostic cleanup with
`.venv/bin/python -m tools.sim_vector_dma --phase-profile` so the archived logs
match the committed source. All five synthetic cases and legacy fault/reset
checks pass: 25 DMA commands, exact expected bits, beat counts, bounds and canaries.
The final simulator CPU time was 1.32 seconds; no model or physical timing claim.

| Command | Width | Total cycles | Core LOAD | Core RUN | Per layer |
|---|---:|---:|---:|---:|---:|
| RMSNorm | 2560 | 7766 | 3792 | 3153 | 3 |
| RMSNorm | 6912 | 19862 | 10748 | 8515 | 1 |
| ReLU squared | 6912 | 8922 | 1265 | 7636 | 1 |
| Multiply | 6912 | 9802 | 1264 | 8518 | 1 |
| Residual add | 2560 | 3673 | 485 | 3169 | 2 |

`layer_controller.sv` stages 0/7/10, 15, 13, 14 and 9/17 establish these
multiplicities. At 30 layers, these commands total 2,076,900 synthetic cycles,
or 8.477 ms at a nominal 245 MHz. `decoder_controller.sv` adds one final
2560-element RMSNorm: **2,084,666 cycles/output, or 8.509 ms** in total.
This excludes RoPE, real DDR behavior and controller transitions. Summing one of each test does
**not** bound per-token work. Savings require a specific implementation and
board measurement; these totals are not recoverable stall time.

Inputs are finite, nonzero mixed BF16 values generated with seed 757310;
expected arrays use `tools.numerical`. AXI responses use the existing deterministic
LFSR schedule (seed 2601abcd). This is synthetic phase attribution, not model
fixture validation. Old model fixtures were excluded because their packed-image
hash differs from the pinned current model. Reducer phase counts overlap core
LOAD/SETTLE; do not add them to command totals. Backpressure counters likewise
are not independent latency buckets. Source and generated-fixture hashes are
included; full phase counts are in the logs.

A second element-output lane could remove half of 1,008,640 scalar issue
cycles: **2.058 ms/output** nominally. This is a hypothesis, not measured gain.
Keep the square stream and exact RMS reduction unchanged. A bounded next trial
should require at least 400,000 weighted cycles saved, zero new BRAM, exact
short outputs and acceptable 245 MHz physical timing before board evaluation.
Wait for the current exponential-pipeline build and board result first.
