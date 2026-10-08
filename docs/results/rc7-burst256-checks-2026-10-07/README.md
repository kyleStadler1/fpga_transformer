# RC7 256-beat DMA bounded checks — 2026-10-07

All three bounded simulations passed on commit `b4b4e03` (base `52e7748`).
Both candidate RTL readers compile with `BURST_BEATS=256`; `OUTSTANDING=8`
is unchanged. No testbench edits were needed.

| Check | Result | Coverage |
| --- | --- | --- |
| `.venv/bin/python -m tools.sim_axi --burst-beats 256 --outstanding 8` | PASS, 30 commands | Read/write protocol, exact burst sizing, 4 KiB splitting, 4,096-beat transfers, eight outstanding transactions, payload order, faults, drain, concurrency and reset. Peak reads/writes outstanding were 8/8. |
| `.venv/bin/python -m tools.sim_radix3_matvec --parallel-dma --ports 4 --shared-quant --quick` | PASS, 58 commands | Four-port radix-3 matvec with shared BF16 activation preparation, exact CPU-reference results, row tails, padding/canaries, faults, bounds, drain and reset. Seven bounded synthetic fixtures covered 59 rows. |
| `.venv/bin/python -m tools.sim_lm_head_parallel_dma` | PASS, 53 commands | Both LM-head DMA datapaths, exact logits/argmax, row counts through 33 including split tails, bounds/canaries, per-port errors, drain and reset. |

The generic AXI test checks each accepted burst against both the configured
256-beat limit and the remaining beats to the 4 KiB boundary. Its 65,536-byte
read/write cases exercise 4,096 beats; smaller commands start at page tails.
The shared-quant quick case includes a 25×2560 BF16 input: its 320-beat
activation read crosses the 4 KiB boundary, and the four-way row split includes
256-beat child weight reads. The parallel head cases read 320-beat hidden
vectors and test uneven row splits through 33 output rows. These are
independent AXI-memory simulations, not DDR measurements.

The quick radix-3 fixtures are synthetic, not the stale ABI1 board fixtures.
The parallel head run also uses synthetic rows (`model_cases: 0`). No board
access, full-context generation, OOC synthesis, route or full Vivado build was
performed. Logs, runner receipts and source hashes are archived beside this
README; `SHA256SUMS` covers those files and this README.
