# Fast FPGA chatbot performance plan

Current round: [RC7 exact softmax and bandwidth](docs/performance-rc7.md), targeting
**75% or higher of the 19 GB/s DDR reference** with exact short board output.
RC7 exp2 at 245 MHz is the verified development image; RC6 is the comparison
baseline and RC5 the product rollback.

`main` is now the verified RC7 exp2 state (`d50e335`). Promote every stable
new best to `main` and push it; branch each new experiment from that exact
main commit. Require exact short board checks and repeatable matched gains.
The already-running pipeline build continues without changing its frozen inputs.

**Goal:** a working chatbot with its transformer fully in FPGA hardware,
targeting **200 MHz or higher** and the highest measured tok/s. Accept a tiny
negative setup slack at the reported worst-case temperature/voltage corner
within the allowance below, provided exact FPGA output and repeatable operation
pass. Keep worst-case analysis enabled; do not spend extra development cycles
chasing zero setup slack once these acceptance checks pass.
Balance **FMAX, real DDR bandwidth, width, buffering and routing** to hide
latency and minimize backpressure.

## Architecture to try

- Share all four HP ports across active stages; tune bursts/outstanding reads.
- Size matvec, LM-head and attention lanes for sustainable DDR throughput.
- Prefetch, double-buffer and overlap work to prevent starvation.
- Improve attention/KV access; try tiled prefill to reduce TTFT.
- Target **200 MHz or higher**; trade clocks against width, area and routing
  to maximize measured tok/s, not frequency alone.
- Improve packing/layout when bandwidth savings outweigh decoding costs.

Prioritize measured bottlenecks and payoff; these are experiments, not requirements.

## Fast and lean

- Branch new experiments from current verified `main`; preserve rollback images.
- **Time crunch: no rabbit holes.** Time-box each idea: one attempt, one focused
  repair, then keep, park or reject. Try the next promising architecture promptly.
- Brief checks, then FPGA debugging; no long simulations.
- Compare matched-context tok/s, TTFT, bandwidth and stalls. Keep repeatable
  gains with correct output; record timing, build identity and results.
- A small negative setup margin is acceptable after exact board validation:
  cap the miss at **5% of the clock period: 0.25 ns at 200 MHz or 0.20 ns at
  250 MHz**; hold/pulse-width slack must remain nonnegative. Keep worst-case
  timing analysis enabled and record its temperature/voltage corner alongside
  board test conditions. Accept only correct, repeatable FPGA results; label
  exceptions **board-validated, not timing-closed**. Cooler operation alone
  does not establish correctness.

## Subagents — use only as needed

- **Astra medium:** root architecture decisions, bottleneck analysis and long-running lean supervision.
- **Sol high:** heavy implementation only after architecture is chosen.
- **Luna high:** scripting and verification.

Keep assignments bounded; activate heavy workers only when needed.

## Finish

Verify correctness and recovery with **at most 32 input tokens**; no long-context
reruns this round. Deliver one Kria command
for FPGA initialization and chat with per-interaction statistics, matching Vivado
project and concise documentation; then pause.

Current results: [progress.md](progress.md).

## Current status — 2026-10-08

RC7 exp2 delivers **9.479 / 8.472 tok/s** at 8 / 32 input tokens, with exact
short tokens, hidden states and model integrity. Useful whole-decode weight
throughput is **53.6% / 47.9%** of 19 GB/s; the goal remains unmet.
Four-engine softmax, burst256 and the 300 MHz head gate are parked. Interleaved
exact exponentials pass short checks at **11,020 dense32 grouped cycles**;
the single issue-stage timing repair is being evaluated on
`performance-rc7-exp-pipeline`. Details and gates: [RC7](docs/performance-rc7.md).
