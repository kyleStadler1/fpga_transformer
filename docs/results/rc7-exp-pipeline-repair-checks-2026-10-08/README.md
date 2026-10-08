# RC7 shared exponential pipeline repair: bounded verification

These receipts cover the focused registered-selection/operand repair at RTL commit `8b1a822`. The original pipeline verification archive remains unchanged; this archive records the rerun after repair. Source validation checked every file named by the current and exp2 receipts, the RC6 baseline source, and every fixture path: 135 source-hash entries and 11 fixture files matched, with no missing paths. The prior pipeline archive checksums and its source-validation receipt were also verified. See [source-validation.json](source-validation.json) and [SHA256SUMS](SHA256SUMS).

## Reservation and context checks

The direct group test first fills all 16 slots, then resets after seven cycles with shared FMA work in flight. It refills all slots one input per cycle, waits for every result while output is held off, checks exact host SLEEF values/errors, stalls the selected output, then drains results by slot. An accepted-operation monitor counts `operands_valid && fma_ready` handshakes by tag. Each regular exponential must issue exactly 13 FMA operations; bypass and error inputs must issue zero. The recorded counts show no duplicate or missing issue for any of the 16 contexts. Each phase has 16 inputs, so the test uses 32 values total.

The direct test passed with all 16 outputs retained during the output stall. The stage and end-to-end checks also passed exact equality against both RC6 RTL at `52e7748` and the host probability contract.

## Cycles

| Stage row | RC6 baseline | Exp2 archive | Initial pipeline | Repaired pipeline |
|---|---:|---:|---:|---:|
| Random / 16 | 2,957 | 1,802 | 639 | 659 |
| Random / 17 | 3,142 | 1,988 | 809 | 856 |
| Random / 32 | 5,917 | 3,450 | 1,124 | 1,164 |
| Mixed exponential latency / 8 | 1,006 | 976 | 467 | 494 |
| Equal / 32 | 1,050 | 1,082 | 1,082 | 1,082 |

The registered stage adds 20, 47, and 40 cycles to the initial pipeline runs for random lengths 16, 17, and 32; the repaired random32 row remains 5.08× faster than RC6 in this bounded stage test.

The grouped-attention quick fixtures passed 15 commands at each of `HEADS=2` and `HEADS=4`, with context lengths up to 32. Fixture records and beat counts are identical to the exp2 archive and the initial pipeline archive.

| Grouped attention, 32 context tokens | Exp2 archive | Initial pipeline | Repaired pipeline |
|---|---:|---:|---:|
| Synthetic, 2 heads | 15,586 | 10,975 | 11,020 |
| Synthetic, 4 heads | 23,131 | 13,858 | 13,957 |
| Causal at position 0, 2 heads | 10,888 | 10,920 | 10,854 |
| Causal at position 0, 4 heads | 13,590 | 13,662 | 13,716 |

The repaired HEADS=2 synthetic32 run is 11,020 cycles, below the strict 12,469-cycle limit. Full 27-row and 15-case-per-head comparisons are in [stage-cycle-comparison.json](stage-cycle-comparison.json) and [grouped-cycle-comparison.json](grouped-cycle-comparison.json).

## Exactness scope and limits

The short softmax run passed 27 rows and 317 probabilities, including lengths 1, 2, 3, 4, 5, 7, 8, 15, 16, 17, 31, and 32; mixed exponential latency; numeric edges; marker faults; nonfinite values; randomized output stalls; reset; and invalid descriptors. The grouped fixture covers synthetic, causal, marker-error, and nonfinite cases at both head counts. Every score/context length is at most 32.

Reproduce the runs from the pipeline worktree root with:

```sh
.venv/bin/python -m tools.sim_fp32_exp_group
.venv/bin/python -m tools.sim_softmax_short
.venv/bin/python -m tools.sim_softmax_stage
.venv/bin/python -m tools.sim_grouped_attention --quick
```

These bounded simulations establish exact outputs, reservation behavior, and cycle counts. They do not establish board throughput or physical timing. No board gain or timing-closure claim is made; the OOC timing result is tracked separately.
