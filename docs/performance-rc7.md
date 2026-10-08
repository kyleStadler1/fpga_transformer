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
