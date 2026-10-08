# RC7: close the measured decode bandwidth gap

Base: board-verified RC6 `52e7748`, 245 MHz. Preserve its package and RC5 rollback.
Goal remains **14.25 GB/s useful whole-decode weight throughput**, not raw traffic.
RC6 achieves 9.976 / 8.609 GB/s at contexts 8 / 32 (9.286 / 8.013 tok/s).

## First bounded trial

- Increase projection and LM-head read bursts from 64 to 256 beats; keep eight
  outstanding requests, four HP ports, arithmetic and clock unchanged.
- Reader already clips bursts at 4 KiB boundaries. Verify full-length encoding,
  tails, backpressure and error draining with short existing tests.
- Build once, apply existing timing allowance, then exact board checks and the
  same 8/32-input-token profile. Keep only a repeatable whole-decode benefit.
- Do not infer DDR saturation from accepted AXI traffic. Report useful weights,
  total traffic, stalls and elapsed time separately.

## Next architecture

Weight stages alone occupy about 88 ms/output against a 75.384 ms total budget.
Attention adds about 11 / 28 ms. Longer bursts alone cannot finish the goal;
reduce or overlap nonweight work and reassess sustainable interface throughput.
The last down projection has zero weight-consumer stalls: widening matvec is
not the first repair. An eight-wide cached-bank quantizer saves only ~2.3 ms
per output and is parked while the larger bottlenecks are addressed.

Keep development lean: one attempt and one focused repair, then keep or park.
Use bounded subagent tasks; no long-context tests or long simulations.

## Trial status

`performance-rc7-burst256`, RTL `b4b4e03`: 30 AXI, 58 shared four-port
projection and 53 parallel head commands pass the bounded checks.
[Receipts](results/rc7-burst256-checks-2026-10-07/README.md). The full build
finished 2026-10-07 at 21:30:22 PDT: setup −0.319 ns, hold +0.005 ns,
pulse +0.541 ns, zero unconstrained internal endpoints. It exceeds the
−0.20 ns allowance and was not exported or deployed. Preserve this trial.
One separate incremental implementation repair used the verified RC6 post-route
checkpoint: `impl_rc7_incremental`, launched by
`scripts/repair_burst256_incremental.tcl`. It finished at 22:13 PDT with
WNS −0.119 ns, WHS +0.006 ns, pulse +0.541 ns, and zero unconstrained
internal endpoints, within the −0.20 ns setup allowance. Routing was invalid:
four head-lane-3 nets remained partially routed, and `write_bitstream` failed
the `RTSTAT-2` DRC. No bitstream or canonical exports were written. The
[repair receipt](results/rc7-burst256-incremental-2026-10-07/README.md)
preserves the reports, logs, and frozen input/DCP hashes. Park this repair;
there is no new board gain.

A separate `performance-rc7-exp4` branch implements batches of four exact
exponentials inside softmax, reusing the subtract/sum datapath and existing
memories. Retire results in token order to preserve every rounding and sum.
Short tests use at most 32 scores. Do not combine trials
until their individual checks pass; serialize full builds on this host.

The separate exp4 RTL is committed as `51ede08` (evidence HEAD `bcfc108`).
All 27 short rows match the baseline exactly; grouped attention passes at
two and four heads. Varied 32-score latency falls from 5,917 to 2,122 cycles
(2.79×); equal32 rises from 1,050 to 1,082 cycles. These are component
simulations, not chatbot gains. See that branch's
`docs/results/rc7-exp4-checks-2026-10-07/README.md`. Queue its full build
after the burst repair; do not run competing synthesis jobs.

Standalone exp4 synthesis completed: +5,357 LUTs, +4,367 registers, +6 DSPs,
no additional BRAM versus the scalar baseline. Unplaced register-to-register
slack is +0.426 ns at 245 MHz; this does not establish full-design timing.
The exact arithmetic, grouped-attention comparison and synthesis receipts
are pushed on `performance-rc7-exp4` (`bcfc108`).

## Decision after these trials

Sample existing per-port counters inside a generation command's head-busy
interval before widening arithmetic: the stream already accepts one beat per
cycle. Standalone head commands do not activate these monitors; their per-port
values would be stale. Interior samples estimate sustained head delivery,
not complete stage traffic. Aggregate decode counters cannot locate head waits.
The [RC6 baseline samples](results/rc6-head-sample-2026-10-07/README.md)
measure 12.96–13.26 GB/s with zero observed read backpressure or AR stalls
across all four ports; repeat the same sampler on accepted candidates.
Four 128-bit ports at 245 MHz offer 15.68 GB/s raw; even ideal weight delivery
leaves only 6.875 ms/output for other work at the goal. If bursts do not help
and head backpressure is negligible, investigate a faster weight-streaming
clock domain. Two QK arithmetic lanes are a smaller fallback (~0.94 / 2.82 ms
potential savings at contexts 8 / 32), not sufficient to reach the goal alone.
