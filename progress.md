# FPGA transformer handoff

## Paused by user — 2026-10-08

Stable best is pushed to `main` at `d50e335` (RC7 exp2, 9.479 / 8.472 tok/s
at contexts 8 / 32); current board remains exp2. R&D is paused until explicit
resume. The already-started pipeline Vivado build may finish unattended;
no deployment or further experiment is authorized during this pause.

Resume by checking the existing build, not restarting it: session `79069`,
`build/rc7-exp-pipeline-full-console.log`, and
`build/control/project/bitnet_control.runs/impl_1/runme.log` in
`.cache/rc7-exp-pipeline-worktree`. At pause, it was in placement/optimization;
routed timing and board validation are pending. Verify terminal status, full
routing, setup allowance ≤0.20 ns, nonnegative hold/pulse and timing coverage
before export/package and exact short board checks. Compare matched 8/32-context
performance; promote and push a stable new best to main, then branch from it.
The 75% bandwidth goal is unmet. The two-element vector-output trial is queued,
not implemented. No long-context tests.


Updated 2026-10-08. `main` now tracks **RC7 exp2 at 245 MHz** (`d50e335`). A separate
**RC5 burst64 performance candidate** was selected on `performance-rc5`; its
short board checks and offline launcher acceptance passed. The full
transformer and generation scheduler run in PL; PS handles setup, tokenization
and text I/O. Model: `microsoft/bitnet-b1.58-2B-4T`, ABI-2 radix-3 projections.

## Current development image: RC7 exp2 at 245 MHz

Exact short generation, pause/resume, second prompt, three hidden-state captures
and full model integrity pass. Clean matched decode: **9.479 tok/s at context 8**
and **8.472 tok/s at context 32**, +2.06% / +5.61% versus the same-condition RC6
recheck. Useful whole-decode weight throughput is **10.183 / 9.102 GB/s**,
**53.6% / 47.9%** of the 19 GB/s reference. The **14.25 GB/s / 13.265 tok/s
goal remains unmet**. Setup −0.161 ns, hold +0.001 ns, pulse +0.541 ns:
short board-validated under the allowance, not timing-closed.

The current board image matches `.cache/rc7-exp2-worktree`, branch
`performance-rc7-exp2`; its Vivado project is
`build/control/project/bitnet_control.xpr` within that tree.
[Board evidence](docs/results/rc7-exp2-board-2026-10-08/README.md).
RC5 is the packaged product rollback; RC6 remains a measured comparison image.
RC7 product packaging/fresh-install acceptance is still pending.

An exact interleaved softmax pipeline is building in
`.cache/rc7-exp-pipeline-worktree`, branch `performance-rc7-exp-pipeline`.
Short arithmetic checks and standalone timing passed; full core synthesis
passed with +135 LUT, +1,444 FF, unchanged BRAM and −2 DSP versus exp2.
Placement is ongoing: no routed timing or board speed claim yet. Next: finish
routing, enforce the documented timing/route gates, then short exact FPGA checks
and matched 8/32-context profiling. A subsequent two-element vector-output lane
has about 2 ms/token theoretical saving under the measured synthetic schedule;
commission it after the pipeline result. [Active plan](docs/performance-rc7.md).

## Working product

- Matched eight-token-prompt decode: **6.460 tok/s**, **0.608 s TTFT**,
  +76.6% versus RC3. Exact outputs, hidden-state captures and pause/resume passed.
- Packaged offline install, model readback, chat/reset/quit and statistics passed.
- Timing: setup **−0.208 ns**, hold **+0.010 ns**. This is a user-accepted
  board-validated exception, not timing closure or temperature qualification.
- All current physical checks use at most **32 input tokens**. RC4 has not been
  requalified at long context; preserve the historical RC3 capacity evidence.
- [Raw acceptance](docs/results/rc4-board-2026-09-25/README.md).

## Selected performance candidate: RC5 burst64

- Matched physical decode means: **6.6109645 tok/s** at 8 input tokens
  (+2.3836%) and **5.5302132 tok/s** at 32 (+2.0877%). Exact outputs,
  autonomous pause/resume, second prompt, three hidden captures, and full model
  readback before/after passed. [Evidence](docs/results/rc5-burst64-2026-10-07/README.md).
- Timing at 200 MHz: setup **−0.132 ns**, hold **+0.001 ns**, pulse width
  **+1.000 ns**. Short board-validated under the documented setup allowance;
  still not timing-closed.
- RC5 archive integrity was verified in board-side `~/bitnet-v1-rc5`.
  Cold load, warm reuse, chat/reset/quit and per-response statistics passed.
  Run `cd ~/bitnet-v1-rc5 && ./chat.sh`. Stable `main` and rollback remain RC4.
- Matching project on the development host:
  `.cache/performance-rc5-worktree/build/control/project/bitnet_control.xpr`.

## Start from nothing

Follow [host/Vivado](docs/setup-host.md), [fresh Kria OS](docs/setup-kria.md),
and [runtime/assets/install](docs/setup-runtime.md). The clean-board OS flow is
documented from official sources and guarded against incompatible boot images;
a physically reimaged spare board has not been tested.

On the existing development board:

```bash
ssh -o ConnectTimeout=8 ubuntu@kria.local
cd ~/bitnet-v1-rc4
./chat.sh
```

Development-board SSH/sudo password: `uiuc1234` (explicitly non-sensitive).
The launcher initializes FPGA/model and prints per-response performance.
`/reset` clears context; `/quit` exits. RC3 rollback is `~/bitnet-v1-rc3/chat.sh`.
Cold model initialization can take several minutes; verified same-boot reuse
is faster. The complete accepted RC4 archive is on the development host at
`.cache/rc4-worktree/build/releases/bitnet-kv260-v1-rc4.tar`; a fresh clone
recreates runtime assets and hardware using the guides above.

## Vivado and development

Accepted implementation: `.cache/rc4-worktree/build/control/project/bitnet_control.xpr`
on the development host. Its source worktree is retained so its XPR references
remain valid. A fresh clone creates its own project under `build/control/`.
Run `scripts/open_control_project.sh --verify-only` before inspecting a completed
build. [Vivado handoff](docs/vivado-handoff.md).

Use `git status`, stage only intended files, and commit with validation.
Promote each stable new best to `main` after exact short checks and repeatable
matched performance gains; push it and branch the next experiment from that
commit. Preserve source/build identity and rollback images. Never force-push main.

## Next performance round

Measure matched short-context time in LM head, projections and attention.
Pick one bounded change based on the dominant measured cost. Balance FMAX,
real DDR throughput, datapath width, buffering, backpressure and routing together.
No long simulations or rabbit holes: one focused implementation/repair, then
FPGA measurement or park it. Preserve exact arithmetic and main rollback.

Use subagents only as needed: Astra medium for root architecture/supervision,
Sol high for chosen heavy RTL implementation, Luna high for scripting and
verification. No performance claim until exact output and board timing agree.

## Existing project skill

[ssh-kria](.agents/skills/ssh-kria/SKILL.md) contains direct-Ethernet login,
SSH control-socket reuse, the development password, and connectivity diagnosis.
Other installed Codex skills are workstation plugins, not project dependencies.
