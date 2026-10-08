# RC7 shared exponential pipeline: bounded verification

These receipts verify the shared-FMA, 16-context softmax exponential pipeline at RTL commit `8f54b86` (verification runner commit `43c2aeb`). Independent provenance checks cover every source path named by the pipeline and exp2 receipts and the RC6 softmax baseline source. All 135 source-hash entries and 11 referenced fixture files matched their recorded SHA-256 values; no source or fixture path was missing. See [source-validation.json](source-validation.json), the per-run manifests, and [SHA256SUMS](SHA256SUMS).

## Bounded checks

The new direct group test accepts 16 distinct contexts on consecutive cycles, lets shared FMA work enter flight, resets those contexts, then refills all 16. It waits until all 16 outputs are present, holds the selected output while backpressured, checks each slot's exact result and error against the host SLEEF contract, and drains the slots. The two phases use 32 input values total and include exceptional values. The archived vectors and transcript are `context-vectors.hex` and `context-simulation.log`.

The existing short softmax regression passed all 27 rows and 317 BF16 probabilities. It covers score lengths 1, 2, 3, 4, 5, 7, 8, 15, 16, 17, 31, and 32, plus mixed exponential latencies, numeric edges, marker faults, nonfinite inputs, randomized output stalls, reset, and invalid descriptors. The stage comparison also passed exact equality against RC6 baseline RTL `52e7748` and the host probability contract for all 27 rows. Stage latency is measured after the last input beat with output ready continuously asserted; the separate direct group and short-row tests cover backpressure and reset.

| Stage row | RC6 baseline | Exp2 archive | Pipeline | Pipeline change vs exp2 |
|---|---:|---:|---:|---:|
| Random / 16 | 2,957 | 1,802 | 639 | −64.5% |
| Random / 17 | 3,142 | 1,988 | 809 | −59.3% |
| Random / 32 | 5,917 | 3,450 | 1,124 | −67.4% |
| Mixed exponential latency / 8 | 1,006 | 976 | 467 | −52.2% |
| Equal / 32 | 1,050 | 1,082 | 1,082 | unchanged |

The grouped-attention quick run passed 15 commands each at `HEADS=2` and `HEADS=4`, with context lengths up to 32. Synthetic, causal, marker-error, and nonfinite cases matched their expected probabilities and beat counts. The deterministic fixtures and case records match the archived exp2 run.

| Grouped attention, 32 context tokens | Exp2 archive | Pipeline | Change |
|---|---:|---:|---:|
| Synthetic, 2 heads | 15,586 cycles | 10,975 cycles | −29.6% |
| Synthetic, 4 heads | 23,131 cycles | 13,858 cycles | −40.1% |
| Causal at position 0, 2 heads | 10,888 cycles | 10,920 cycles | +0.3% |
| Causal at position 0, 4 heads | 13,590 cycles | 13,662 cycles | +0.5% |

The HEADS=2 synthetic32 runner enforces the strict target of fewer than 12,469 cycles; the measured 10,975 cycles passes. Full per-case cycle comparisons are in [stage-exp2-comparison.json](stage-exp2-comparison.json) and [grouped-exp2-comparison.json](grouped-exp2-comparison.json).

## Reproduction and limits

From the pipeline worktree root, run:

```sh
.venv/bin/python -m tools.sim_fp32_exp_group
.venv/bin/python -m tools.sim_softmax_short
.venv/bin/python -m tools.sim_softmax_stage
.venv/bin/python -m tools.sim_grouped_attention --quick
```

All simulated rows and contexts are bounded to at most 32 values. These are exactness and cycle-count results from bounded simulation. They do not measure board throughput or establish physical timing. No board gain or timing-closure claim is made here; the separate OOC timing run is tracked outside this archive.
