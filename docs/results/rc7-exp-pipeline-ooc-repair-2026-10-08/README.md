# RC7 interleaved softmax pipeline repair OOC result

This archive records the completed repair variant OOC run (Vivado session 8206, exit 0). It uses top `softmax_row_engine`, part `xck26-sfvc784-2LV-c`, two threads, a 4.081632653 ns clock loaded before synthesis, and provisional 0 ns min/max delays on all non-clock ports. The executed probe is the `0687b77` revision of `scripts/probe_softmax_pipeline.tcl`, SHA256 `b1993c8db7037d18e02973a18dbf92f1b23df235b4816ceca3dc3779e6fcc360`. The repaired OOC source snapshot corresponds to RTL commit `8b1a822`; every source snapshot and the XDC match the hashes in `repair-result.json`.

## Comparison with the first pipeline candidate baseline

| Measure | RC7 exp2 baseline | Repair OOC | Delta |
|---|---:|---:|---:|
| LUT | 5,699 | 5,854 | +155 |
| Registers | 4,551 | 5,967 | +1,416 |
| BRAM36 | 6 | 6 | 0 |
| DSP | 6 | 4 | −2 |
| Internal register setup slack | +0.374 ns | +0.071 ns | both nonnegative |
| Internal register hold slack | +0.055 ns | +0.055 ns | unchanged |
| Overall timing-summary WHS | −0.129 ns | −0.130 ns | boundary-inclusive |

The repair is within the exploratory +2,000 LUT allowance with no extra BRAM, and has positive internal setup/hold slack at the requested 245 MHz OOC clock. Overall WHS remains negative because the summary includes boundary paths under provisional zero-delay I/O assumptions; it does not contradict the separately reported positive internal register hold slack.

The repair routed all 10,228/10,228 nets with zero routing errors. Timing coverage reports zero input ports without delays, zero output ports without delays, and zero unconstrained internal endpoints. Pulse-width slack is +1.279 ns. The routed checkpoint is not copied; its SHA256 is recorded in `repair-result.json` as `012537f7482188073469ec123b9534330248bfd9aafe059e825bab8dad302e69`.

This is an out-of-context result only. It does not establish full-design timing closure, board timing, or a performance gain. The full integrated implementation was started separately and remains pending; the existing board-verified image is still RC7 exp2 until a later accepted full build and board validation.

`baseline-reference.json` is copied from the first pipeline OOC archive to make the comparison self-contained. The route reports, utilization reports, timing reports, DRC report, logs, journal, source snapshots, constraints, and executed Tcl are included. No routed DCP is included. `SHA256SUMS` covers every archived file except itself.
