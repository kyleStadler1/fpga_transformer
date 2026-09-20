# Performance development after RC1

Active objective: [PERFORMANCE_GOAL.md](../PERFORMANCE_GOAL.md).
Development branch: `performance-rc2`. Protected correctness/performance baseline:
`rc1` / `weighted-v-four-lanes` at `eb18650`. The protected board baseline is
`~/bitnet-v1-rc1`; startup experiments run in `~/bitnet-performance`. The live
FPGA runs the combined three-port column-head/two-query attention candidate
(`fc38b17` hardware source) from `~/bitnet-performance-grouped-three`. All 71
hardware source hashes match; MMIO/IRQ, measured 100.003 MHz clock and model
reuse pass. Numerical acceptance and matched performance tests are running.
The four-port head candidate remains preserved in `~/bitnet-performance-head-four`:
all five context profiles pass, with 27 independently checked short-context
CPU token choices. Its long-context CPU audit is running.
The accepted three-port DSP candidate remains preserved in
`~/bitnet-performance-head-three`, with passing head/generation fixtures,
matched contexts 8/32/128 and 27 independent CPU token checks. The earlier
arithmetic candidate `6dd836c` remains in `~/bitnet-performance-abi2`, with
completed profiles and CPU token checks at all five contexts.

## First change: fast resident-model startup

`./chat.sh` initializes FPGA state, then attempts resident reuse. On the first
launch or after a reboot/identity mismatch it performs the original full model
load and validation. `./chat.sh --full-validation` explicitly forces that path.
All chat arguments and per-interaction statistics remain available.

The fast path checks the model manifest against the compiled layout/source lock,
file size and file identity (path, inode, timestamps), the Linux boot ID, and a
4096-byte identity marker at the final page of the accelerator reservation.
The marker includes model and manifest SHA-256 values and a random validation
nonce. The same marker must match the root-owned `/run/bitnet-resident-model.json`
record. The existing 4096-byte model header must also match. The C helper checks
the live no-map reservation and takes the existing UIO ownership lock.

The marker is outside model/KV/scratch; the C loader rejects an overlapping
scratch layout. Full load/verify invalidates it before memory operations, and
publishes it only after successful model validation under the same UIO lock.
Changing model packing/layout, boot, source-file identity or marker forces a full
load. A failed wrapper validation leaves no usable cache record. The startup
wrapper serializes itself with `/run/lock/bitnet-model-init.lock`.

**Scope:** fast reuse probes 8 KiB and does not scan the model body. It cannot
detect arbitrary silent corruption outside those pages. Use full validation
after any suspected corruption, external writes, or DDR configuration changes,
and for numerical acceptance. Never count a probe as a full readback; its
`verified_bytes` is zero. RTL-only reloads that preserve DDR can reuse residency.
The legacy full loader remains supported and invalidates the reuse marker.

Physical verification on 2026-09-20 passes in the separate experiment directory:
full model preparation took 335.619 seconds; warm preparation after FPGA
reinitialization took 0.054 seconds. Both runs generated identical greeting
tokens, with approximately 1.597 decode tokens/s. These startup times exclude
FPGA activation, tokenizer startup and inference. All 69 host tests passed,
followed by seven focused cache tests including an additional file-identity case.
[Raw receipts and acceptance](results/performance-startup-2026-09-20/acceptance.json).

## Performance experiment sequence

1. Measure full startup versus warm reuse and test identity invalidation. Preserve
   the original short-chat output and interface.
2. Derive useful traffic from the actual layout and engine requests, including
   KV reuse and prefill weight rereads. Calculate interface and measured DDR
   ceilings. The pinned model hidden size is 2560 (the earlier conversation's
   2048 answer was incorrect); it has 20 Q heads, five KV heads and 30 layers.
3. Implement/verify five-trit packing and throughput-matched decode; start with
   two-port row-partitioned projections. Measure fit/timing before wider routing.
4. Explore shared/grouped attention, wider weighted-V and vocabulary partitions,
   fast AXI domains and token-tiled prefill. Preserve exact numerical boundaries.
5. Combine compatible winners, profile contexts 8/32/128/512/1024 against RC1,
   measure the remaining DDR/compute/dependency gap, and document larger-device
   opportunities. End-to-end tok/s and TTFT remain co-equal acceptance metrics.

No throughput improvement is claimed from the startup change: it reduces the
development loop outside inference. Full goal completion requires the measured
hardware improvements and acceptance gates in PERFORMANCE_GOAL.md.

Five-trit candidate packing now verifies every checkpoint tensor and reduces
the image by 103,464,960 bytes. The 80-weight/clock streaming decoder passes
simulation and standalone routed timing at 200 MHz, using four BRAM tiles and
four LUTs. [Format, evidence and integration next steps](radix3-packing.md).
The candidate image and decoder are not yet validated in board inference.

The 80-term matvec core now passes 74 matrices plus reset recovery, 337 exact
row results, sustained one-beat/clock issue and standalone 100 MHz routing.
It uses 4,081 LUTs and 22 BRAM tiles including its activation cache/decoder.
[Core evidence and dual-port integration plan](radix3-matvec.md). DMA and ABI-2
integration have since passed simulation; physical validation remains next.

Radix-3 projection DMA now passes the same 113-command numerical, scaling and
AXI-fault regression as the baseline. A two-port row partition controller passes
83 scheduling/bounds/error cases with synthetic children. [DMA evidence and
remaining integration](radix3-dma.md).

Two real concurrent DMA children now pass 180 commands, including one-sided
failures and exact partition output checks. On identical 128-row BF16 fixtures,
the dual engine shows a 1.45–1.49× cycle speedup over the single engine, depending on
projection shape. This is a behavioral simulation result, not a board speedup.
[Implementation, measurements and next integration](matvec-parallel.md).
Full-design timing and physical numerical/throughput validation remain required.

The complete dual DMA now closes standalone 100 MHz timing (+0.085 ns setup,
+0.010 ns hold), using 83 BRAM tiles. The production packer reproduces the
verified ABI-2 candidate exactly, and the public control RTL now connects both
matvec ports with tested diagnostic/LM-head exclusion. The default model ABI is
now 2, projection board fixtures are migrated, and complete-layer validation
passes 126 stages and 434,560 exact BF16 intermediate values with a shared
four-port memory model. The full candidate build is running in an isolated
checkout; the model and native clients are staged separately on Kria.
[Current integration status and next gates](abi2-integration.md).

[ABI-2 traffic bounds](performance-traffic.md) now separate packed weight bytes,
AXI interface limits, hypothetical DDR rates and context-dependent KV reuse.
These analytical bounds are not physical performance measurements. Fresh CPU
and exact-head audits reproduce the saved reference arrays and generated tokens
without changes; generation fixtures are ready for the board candidate.

## Matched context and energy comparisons

`tools.context_performance_compare` accepts one or more profiler files per side,
requires identical contexts, prompt IDs, output IDs and stop reasons, and derives
rates from command wall times. It reports repeat means/ranges and approximate
SOM energy from raw phase power samples. Changed clocks are supported; raw
generation cycle counts are not used for long prefill timing. Numerical audits
and firmware/model provenance remain separate acceptance gates.

```bash
.venv/bin/python -m tools.context_performance_compare \
  --baseline docs/results/weighted-v-four-lanes-2026-09-12/context-profile.json \
             docs/results/weighted-v-four-lanes-2026-09-12/context-512-profile.json \
             docs/results/weighted-v-four-lanes-2026-09-12/context-1024-profile.json \
  --candidate build/abi2-context-profile.json build/abi2-context-512-profile.json \
              build/abi2-context-1024-profile.json \
  --output build/abi2-context-comparison.json
```

The candidate filenames above are future physical outputs. Applying the tool
to the existing RC1 archive gives the baseline below; no new inference was run.

| Context | Repeats | TTFT (s) | Decode tok/s | Estimated decode SOM J/token |
| --- | ---: | ---: | ---: | ---: |
| 8 | 2 | 3.318 | 1.599 | 2.262 |
| 32 | 2 | 13.217 | 1.506 | 2.382 |
| 128 | 2 | 62.113 | 1.221 | 2.857 |
| 512 | 2 | 406.656 | 0.694 | 4.831 |
| 1024 | 1 | 1237.205 | 0.441 | 7.530 |

Energy is mean sampled SOM watts times command duration divided by actual
output count, without idle subtraction. It includes PS/PL/DDR power and is not
an integrated wall-input measurement. Sensor cadence and phase boundaries limit
precision. One repeat at context 1024 gives no run-to-run variation estimate.

## Separate eight-lane attention experiment

Branch `performance-attention-eight`, commit `d8127d8`, evaluates four versus
eight weighted-V dimensions with identical generated fixtures. Both pass 380
head commands and 48,640 exact output elements. At 4096 tokens, whole-head
simulation gains are 1.059x at causal position 4095 and 1.073x at position zero.
This is not physical inference performance.

Eight lanes synthesize to 14,722 LUTs, 1,544 registers, eight BRAM tiles and
16 DSPs; estimated setup slack is -0.155 ns at 100 MHz. The approximately
7,257 extra LUTs make this expensive for the modest whole-head gain. Preserve
the experiment separately while fixing the dual-matvec full-design timing;
revisit after reducing arithmetic cost or combining grouped-query reuse/wider
QK. Detailed evidence and reproduction commands are in `docs/weighted-v-eight.md`
on that branch. It has not been integrated or deployed.

## Separate PL/AXI clock experiment

Branch `performance-clock-config`, commit `ee4221c`, prepares a common
configurable compute/AXI clock, with 125 MHz as its first candidate. The PS
input remains nominally 100 MHz; a Clocking Wizard drives the accelerator,
all four HP ports and control interconnect. Reset waits for MMCM lock.

Generated-IP simulation passed 512 output periods including reset/relock.
Standalone IP synthesis derives the expected 8.000 ns clock from a 10 ns
input. The public control simulation checks the reported clock register and
rejected writes; host tests reject inconsistent package clock records and
wrong physical input clocks. Build receipts include the propagated clock
period, packaging validates it, and deployment checks the physical input.

This is preparation only: no full 125 MHz implementation, deployment or
chatbot speed measurement has occurred. Complete routed timing at 100 MHz
first, then evaluate a source-matched 125 MHz build and physical correctness
plus matched-context throughput/TTFT and energy. Detailed reproduction and
evidence are in `docs/clock-frequency-experiment.md` on that branch.

## Separate LM-head width preparation

Branch `performance-head-width`, latest arithmetic validation `64d26f6`, parameterizes the existing
LM-head controller and DMA wrapper for two to four ports. Its scheduling tests
pass 199/200/201 commands for two/three/four ports, including contiguous aligned
partitions, capture overlap, delayed peers, argmax ties and faults. The existing
two-port controller regression passes 94 commands; the two actual DMA engines
pass 53 synthetic numerical/AXI tests.

The subsequent real-DMA test passes 40 identical commands at each width,
including five checkpoint-derived cases, exact logits/argmax, shared-memory
capture ownership, traffic counts and global AXI faults. On 256-row simulation
workloads, three ports improve cycles by 1.45x and four ports by 1.97–1.99x
relative to two ports. These independent AXI queues do not model shared DDR
contention; the results are not complete-vocabulary or chatbot benchmarks.

Standalone three/four-port synthesis completed from `64d26f6`: 58,286 / 76,975
LUTs respectively, with +4.201 ns estimated setup slack at 100 MHz. Full-design
synthesis, board ownership and physical performance remain unverified. The
routed earlier design uses about 19,100 LUTs per head DMA child, so adding an
unchanged third child likely exceeds available full-design LUTs. Reduce exact
arithmetic cost and measure complete configurations before integration.
Reproduction, evidence and next steps are in `docs/head-width-experiment.md`
on that branch.

## Separate DSP mapping experiment

Branch `performance-head-dsp`, commit `324ede3`, applies DSP mapping attributes
to the unchanged exact LM-head arithmetic. The standalone dot operator drops
from 17,917 to 13,772 LUTs, using 57 DSPs instead of zero. Its 564-case exact
dot regression passes with unchanged 331-cycle no-stall row latency. Estimated
synthesis slack is +3.050 ns at 100 MHz; complete-head and full-design routed
timing, power and physical throughput remain unverified. This saving makes
three head ports more plausible, but does not itself establish that they fit.
Evidence and next steps are in `docs/head-dsp-experiment.md` on that branch.

The complete three-port DSP-backed head now synthesizes to 45,304 LUTs,
34,491 registers, six BRAM tiles and 171 DSPs (+3.050 ns estimated setup slack
at 100 MHz). Commit `cfe220b` on `performance-head-dsp` records the evidence.
Vivado leaves the wide feedback accumulators in LUTs and warns that mapped
reduction DSP cascades are not fully pipelined. Full-design routed timing and
physical validation are required before combining this with the deployed
two-port projection candidate.

## First accepted physical RC2 performance

The 100 MHz arithmetic candidate at 6dd836c passes full model readback, all
128 projection fixtures, five sequential layer-0 tokens (294,400 BF16 values),
and all five autonomous full-model generation scenarios with zero hidden-state
errors. Context profiles match RC1 prompts, generated token IDs, and stop
reasons across both repeats at contexts 8, 32, and 128.

| Context | Decode tok/s | Decode speedup | TTFT seconds | TTFT speedup |
| --- | ---: | ---: | ---: | ---: |
| 8 | 2.359 | 1.475x | 1.703 | 1.949x |
| 32 | 2.152 | 1.429x | 6.786 | 1.948x |
| 128 | 1.592 | 1.304x | 36.905 | 1.683x |

Measured SOM energy/token improves by 1.314x, 1.334x, and 1.166x respectively.
These are sampled estimates, not wall-input power measurements. Receipts,
raw power samples, token histories, and the matched comparison are archived in
`results/arithmetic-routing-2026-09-20/`. The independent CPU audit passes all
27 output choices across these contexts, including continuation. This compares
CPU and exact-head token choices against physical histories, not captured PL
hidden states or every PL logit. Physical 512/1024 profiles are running; this
is not completion of PERFORMANCE_GOAL.md.

The unchanged two-port LM head still takes approximately 0.2257 seconds per
invocation, making wider head processing worthwhile. Separate branch
`performance-head-three`, source ffd201b, integrates the DSP-mapped three-port
head with temporary HP2 ownership and passes public control/ownership/fault
simulation. Full 100 MHz implementation is running. DSP primitive netlist
validation runs separately on `performance-head-dsp`. Neither experiment is
deployed; the board continues using accepted candidate 6dd836c.


### Measured gap to the current weight interface

`tools.decode_bandwidth_bound` derives stream sizes from the ABI2 layout and
combines them with physical context timings. At two 128-bit ports and 100 MHz,
417,546,240 projection bytes plus 656,670,720 head bytes require at least
0.335693 seconds per token, or 2.979 tok/s. This is an optimistic **weight-only
interface** ceiling: KV traffic, norms, scales, embeddings, intermediate writes,
DDR arbitration and compute are excluded. It is not a measured sustainable-DDR
ceiling and must not replace the fuller goal measurement.

Physical decode reaches 79.2%, 72.2%, and 53.5% of that ceiling at contexts
8/32/128. The representative head invocation consumes 53.2%, 48.6%, and 35.9%
of decode time. Its weight payload rate is about 2.909 GB/s. This application
rate includes head stalls; it does not establish a pure DDR maximum. The
remaining non-head time also includes attention and other DDR traffic, so it
cannot all be labeled compute overhead. The receipt is
`results/arithmetic-routing-2026-09-20/decode-bound.json`.

These measurements support wider head bandwidth for short contexts and grouped
attention reuse for long contexts. The three-port experiment is still awaiting
routed timing. Separate branch `performance-head-limbs` tests ten independent
32-bit accumulator columns mapped to native-width DSP additions, with exact
carry reconstruction before unchanged BF16 rounding. This targets enough LUT
savings for four ports; resource savings and physical benefit remain unproven.


The column-accumulator experiment at `performance-head-limbs` / `e90605b`
passes 645 exact arithmetic cases, including full 315-bit sums and 81 explicit
carry-boundary cases. Full-row latency is 341 cycles versus 331. Standalone
synthesis uses 9,297 LUTs and 158 DSPs per dot engine, saving 4,475 LUTs
(32.5%) versus the previous DSP mapping, with +4.192 ns estimated setup slack.
Receipt commit `aec4df1` records the source-matched result. Complete DMA
regression passes 40 cases at each width, including five checkpoint cases.
Four-port head synthesis uses 43,114 LUTs, 18,751 external registers, eight
BRAM tiles and 632 DSPs, with +3.689 ns estimated setup slack. Commit
`0d3897d` archives that result. Mapped arithmetic passes all 645 cases
(receipt commit `714cf4e`); routed/physical acceptance remains pending. Details and arithmetic bounds are documented in
`docs/head-limbs-experiment.md` on that branch.


The full four-port integration is isolated on `performance-head-four` at
`3ee3b36`. The head temporarily owns HP0–HP3, returning HP2 to vector DMA and
HP3 to attention after all children drain. Public control tests pass with
separate read/write fault injection on every port, exact logits and ties,
partition-write canaries, competing-command rejection, four-port active reset,
and attention re-use afterward. See `docs/head-four-integration.md` on that
branch. Four-port synthesis is running with the staged build driver; routed
implementation follows it. Mapped column arithmetic passes. The board now
runs the three-port candidate for acceptance, as recorded below.


## Grouped-query K reuse experiment

Branch `performance-grouped-qk`, commit `6426344`, implements two/four Q heads
sharing one K stream. It preserves the existing single-head FP32 operation
order and emits token-major scores with head tags. The wrapper broadcasts each
K beat atomically, retains scores under output backpressure, aggregates errors,
and waits for all children before completing.

All 36 two-query and 26 four-query cases pass exact score comparison, including
source checkpoint data, 4096 tokens, causal masks, framing/nonfinite faults,
reset and randomized stalls. Both widths consume exactly 16 K beats per token;
query/scoring work scales with the head count. This proves stream reuse, not
physical DDR bandwidth or full attention performance. Area/timing measurement,
per-query score/softmax storage, shared-V processing, and controller integration
remain necessary. The stage is not part of the accepted board image.


The original DSP-mapped head's synthesized functional netlist now passes all
564 exact-dot fixtures (414 checkpoint rows), with unchanged 331-cycle full-row
latency. Evidence is on `performance-head-dsp` at `b36ff7f`. DSP cascade model
warnings remain relevant to implementation DRC; the functional pass does not
establish routed setup/hold. The separate column accumulator's mapped
regression also passes all 645 cases, including full 315-bit sums at completion.

Grouped weighted V now passes 35 two-query and 25 four-query commands, including
CPU checkpoint output comparisons and 4096-token cases. It consumes exactly
one shared V stream per group; together with grouped QK this supplies both
arithmetic endpoints for KV reuse. Commit `dfbeb40` contains this stage.
Two-query QK synthesis uses 10,392 LUTs, 13,073 registers and eight DSPs,
with +1.836 ns estimated setup slack at 100 MHz; receipt commit `347c4db`.
These isolated stages are now connected and verified in the complete grouped
attention engine below. Full fit/timing and physical validation are outstanding.


Complete grouped attention is now verified on `performance-grouped-qk` at
`14da417`: 38 two-query and 28 four-query cases pass exact per-query softmax
probabilities and output vectors, including 4096 tokens and CPU checkpoint
comparisons. The pipeline uses banked score/probability RAM and time-shares
one softmax engine. Both K and V are consumed once per group. Complete
two-query synthesis uses 31,032 LUTs, 17,262 registers, 22 BRAM tiles and
28 DSPs, with +1.404 ns estimated setup slack at 100 MHz. All requested RAM
infers as block RAM. Receipt commit `0d947e5` binds the result to 14da417.
AXI DMA, multihead/layer integration and physical performance remain unverified.

Four-query QK alone uses 20,746 LUTs, while grouped V uses 14,578 LUTs at two
queries and 29,121 at four. These costs favor evaluating two-query grouping
first on KV260; four-query grouping remains a larger-device or further-area-
optimization option until complete fit is demonstrated. This is an inference
from standalone area, not a reported full-design implementation failure.


## Completed five-context arithmetic baseline and live three-port candidate

The arithmetic candidate's two repeats match RC1 token histories at contexts
512 and 1024. Decode is 0.78009 and 0.46434 tok/s, speedups of 1.1239x and
1.0537x; TTFT is 314.064 and 1074.108 seconds, speedups of 1.2948x and 1.1518x.
The sampled SOM energy/token estimate improves 1.0521x at 512 but worsens
about 2.5% at 1024 (baseline/candidate ratio 0.9755). These are estimates from
sampled phase power, not wall-input energy or confidence intervals. Raw data
and matched comparisons are in results/arithmetic-routing-2026-09-20/.
Long-context CPU token auditing passes all 18 choices at contexts 512 and
1024. CPU and exact-head logits differ in some entries; the audited token
choices all match the physical profile.

The three-port head completes routed implementation at +0.024 ns setup and
+0.006 ns hold, using 108,904 LUTs, 70,634 registers, 105.5 BRAM tiles and
215 DSPs. All 66 board build-source hashes match its receipt. It is now active
on the board: smoke passes, the observed clock is 100.004 MHz, and the existing
ABI2 model was reused in 0.071 seconds without reload. Physical full-vocabulary
head, generation and matched-profile acceptance are running; no new throughput
claim is made yet. Build/activation evidence is archived under
results/head-three-routing-2026-09-20/.

The four-port column-head candidate passed synthesis and is now in placement
and routing, using a new
staged build driver at `performance-head-four` / `9c7b6fd`. The driver rechecks
source hashes before implementation and does not accept a synthesis-only
firmware package. The public head verifier now requires explicit expected
three/four-port traffic (`--head-ports`), while retaining legacy defaults.

## Native head acceptance correction

The first three-port physical run compared 1,667,328 logits across 13 fixtures,
and all capture files matched exactly. It nevertheless failed acceptance: the
native C benchmark still required two hidden-vector loads, while the firmware
correctly reported three (41,042,880 total read beats). Each of the 26 capture
and no-capture runs recorded that traffic-check failure. The failed receipt is
preserved in results/head-three-routing-2026-09-20/head-before-native-port-fix.json.

Commit `d75f0d5` passes `--head-ports` through the Python launcher to the native
checker, retains strict expected traffic and capability checks, and preserves
the legacy one/two-port default. Six host tests pass, including launcher/native
argument coverage for three/four ports; native compilation passes with warnings
as errors. The board uses runtime source `fb90572`, with unchanged hardware.
Full physical acceptance is rerunning; generation and matched context profiles
run only after head acceptance succeeds. No failed result was converted to a pass.

## Grouped DMA accepted; three-port head retest passed

The corrected native three-port benchmark passes all 26 capture/no-capture
runs with zero errors, comparing 1,667,328 logits across 13 fixtures. Mean
head execution is 0.150494 seconds; this is standalone head time, not
end-to-end chatbot throughput. The board acceptance chain has advanced to
full-model generation and will then run matched short-context profiles.

Grouped attention branch `performance-grouped-qk` at `1aee7b3` (layer integration
advances at `8650d29`) now includes
AXI DMA and a parameterized multihead/cache controller. Two/four-head DMA
passes 70/60 commands with exact output and one K/V read per group, including
4096 tokens, stalls, faults, bounds, aliases and reset. The complete cache,
COPY and attention DMA path passes 61 commands at each of widths 1/2/4,
comparing 30 full vectors / 76,800 BF16 elements per width against the CPU
checkpoint. Layer/public-control integration and physical performance remain
pending. Receipts are in results/grouped-qk-2026-09-20/.

Four-port column-head placement/routing is still active. Preserve that frozen
build while integrating grouped attention separately; select the head/group
combination using full-design fit, timing and matched board measurements.

## Three-port matched performance accepted

Two repeats at each context match both the accepted arithmetic candidate and
RC1 token histories, with valid timing/power/error records. Full autonomous
generation also passes five fixed scenarios with zero hidden-state errors.

| Context | Decode tok/s | Speedup vs arithmetic | Speedup vs RC1 | TTFT seconds |
| --- | ---: | ---: | ---: | ---: |
| 8 | 2.86744 | 1.21574x | 1.79290x | 1.62765 |
| 32 | 2.56716 | 1.19315x | 1.70474x | 6.71140 |
| 128 | 1.80906 | 1.13614x | 1.48203x | 36.82986 |

Sampled SOM energy/token falls 13.4%, 11.7%, and 11.2% versus the arithmetic
candidate; these are phase-power estimates, not wall-input energy. Independent
CPU audit passes all 27 token choices at contexts 8/32/128; new 512/1024
profiles are not yet measured. The head-only
change saves about 75 ms from TTFT, leaving prefill essentially unchanged.
The recalculated weight-only interface ceiling is reached by 76.6%, 68.6%,
and 48.4% respectively; this excludes KV and other traffic and is not a
measured sustainable DDR-only ceiling. Full receipts and comparisons are in
results/head-three-routing-2026-09-20/.

Four-port placement reports 107,201 LUTs, 54,891 registers, 107.5 BRAM tiles
and 676 DSPs; routing/timing acceptance remains pending. The grouped branch
now forwards grouping through layer control and passes 4,621/4,571/4,546
controller commands at widths 1/2/4. Full numerical layer DMA tests are
running. Public integration must preserve standalone one-head command
behavior while reusing the grouped datapath under layer ownership.

## Grouped layer and public-control progress

Fixed two-head grouping passes complete layer DMA validation on
`performance-grouped-qk` (`d876a4c`): 20 commands, 126 stages and 434,560 exact
BF16 intermediate comparisons. This is layer-0 simulation with real engines,
not physical full-model validation. Widths 1/4 remain in their test queue.

`performance-grouped-control` (`a679a60`) adds latched single-query mode to
the grouped datapath and propagates grouping through decoder/layer control.
Standalone public commands keep one-head behavior; layer ownership enables
the configured group. Public control tests pass at widths 1/2/4. Mixed
single/group arithmetic passes 114 commands on the two-head datapath; DMA
passes those plus 32 fault/bounds/reset cases. Four-head mixed-mode and full
public layer validation remain running. Receipts are archived under
results/grouped-control-2026-09-20/. No grouped firmware is deployed.

The single-mode change avoids duplicating a separate attention engine. It
still needs full resource/timing measurement. Combine with a head width that
fits KV260, then validate physical long-context speed and energy before
selecting it for the final branch.

## Combined fit candidate

`performance-grouped-three` at `a9503f4` combines three-port head ownership,
the exact column-accumulator head, and two-query grouped attention with
standalone single-head compatibility. The hardware wrapper selects grouping
width two, and the Vivado source list includes the grouped engines. Projection
remains two-port radix-3; clocks remain 100 MHz. Public control passes all 39
synthetic vector packets, three-port head faults/partitions/canaries and owner
exclusion. Four staged-build tests pass. Full synthesis is running with one
worker; combined numerical layer and board validation remain outstanding.

This combination trades one head port versus the four-port candidate for
room for grouped attention. Actual combined fit/timing has not been proved.
The independent four-port head build continues routing; Vivado reports local
CLB congestion, which is a timing risk rather than a completed failure.

Four-physical-head mixed-mode validation now passes 84 arithmetic commands
(28 grouped, 56 single), plus 32 DMA boundary/fault/reset cases. Single-head
full-layer DMA regression also passes 20 commands and 434,560 intermediate
comparisons. Width-four fixed-group and two-query public-layer tests remain
running. The next physical candidate must pass full-model generation and
matched profiles before replacing the accepted three-port DSP runtime.

## Complete grouped layer checks and synthesis resource fix

All fixed grouping widths (1/2/4) pass full layer DMA: 20 commands, 126 checked
stages and 434,560 exact BF16 comparisons each. Two-head grouping with
standalone single-query compatibility also passes the full public-control
layer test at the same scope (`performance-grouped-control` / `df1830e`).
The combined three-column-head/two-query candidate has its own full-layer
test running; component results do not replace that check.

The first combined synthesis was deliberately stopped with exit 143 before
host memory exhaustion: Vivado spawned eight internal workers even with
launch_runs jobs=1. RAM and swap were nearly full. The separate four-port
route and simulations were preserved. `performance-grouped-three` / `fc38b17`
adds a source-hashed pre-synthesis hook to every generated run, limiting
general.maxThreads and synth.maxThreads to two. Five build-driver tests pass;
the retry's actual child log confirms general=2 and synth=2. The initial
source snapshot is retained. This was a host-resource interruption, not a
reported synthesis fit failure.

The four-port build's post-route optimization reports +0.119 ns setup and
+0.010 ns hold at 100 MHz; bitstream completion and the final build receipt
remain pending. Its runtime source `703c132` has been staged and compiled in
~/bitnet-performance-head-four, with all 66 hardware source hashes verified.
No four-port firmware is active yet. The live board still uses the accepted
three-port DSP head; deploy only after final build/package verification.

## Four-port physical candidate activated

The complete four-port column-head build passes 100 MHz setup/hold at
+0.119/+0.010 ns and uses 107,201 LUTs, 54,891 registers, 107.5 BRAM tiles
and 676 DSPs. The completed source-bound receipt and package verify. All 66
staged board hardware hashes match the build, and native clients compile
with warnings as errors. It is now active as /dev/uio4: 1024 MMIO round trips
and IRQ pass, measured clock is 100.005 MHz, and model reuse takes 0.071 s.
Full-vocabulary numerical head, generation and matched profiles are running.
No four-port throughput claim is established yet. Evidence is archived in
results/head-four-routing-2026-09-20/. Earlier candidate files remain intact.

The final worst setup path is softmax exponential FMA product-to-alignment,
not the new head datapath: 9.623 ns data delay, of which 6.838 ns (71%) is
routing, across 22 logic levels. This identifies a concrete target for the
125 MHz experiment after combined fit: split alignment work and validate
exact FP32 results, then rerun full timing. A clock-only change is unproven.
The combined candidate synthesis is confirmed to execute its internal
thread limit in the actual system_control_0 run, as well as PS/reset runs.

The combined three-port column-head/two-query candidate's own public layer
test has now passed: 20 commands, 126 checked stages and 434,560 exact BF16
intermediate comparisons, with tracked source hashes reverified. This closes
the combined layer simulation gate; its synthesis/fit and physical acceptance
remain pending. Receipt: results/grouped-three-2026-09-20/layer-control-results.json.

## Four-port head correctness and FMA frequency experiment

The four-port column head passes all 26 capture/no-capture runs across 13
fixtures: 1,667,328 exact logits and zero errors. Mean standalone head time
is 0.116101 seconds, versus 0.150494 seconds for the accepted three-port DSP
head. This is not an end-to-end speedup claim; full generation and matched
chatbot profiles are still running.

`performance-fma-normalize` at `1a5a0a2` isolates an extra register stage
between FMA normalization and alignment, targeting the measured routed
critical path. It passes 48,859 exact native-fmaf comparisons and 169,359
exponential cases with checkpoint probability auditing. Each regular
exponential gains thirteen cycles; higher clock rate must compensate. The
old fixed suite watchdog was insufficient for the added latency and was
replaced by a case-count budget before the complete passing rerun.

An isolated 125 MHz baseline/candidate route is running. The old FMA already
passes 125 MHz in isolation, so only a full-accelerator build and matched
physical measurements can establish a useful improvement. This pipeline is
not deployed and is not part of the ongoing combined-candidate synthesis.

The isolated FMA 125 MHz comparison now completes: baseline setup/hold
+0.307/+0.105 ns, pipelined candidate +1.339/+0.055 ns. Added cost is 30
LUTs and 158 registers; both use two DSPs. This makes the pipeline a
reasonable candidate for the prepared full 125 MHz clock experiment,
subject to full-design timing and end-to-end latency/throughput validation.

## Four-port matched short-context performance

All five generation fixture scenarios pass with zero hidden-state errors.
Two repeats at each short context match both RC1 and the three-port candidate
token histories, with valid power, clock and error records.

| Context | Decode tok/s | Speedup vs three-port | Speedup vs RC1 | TTFT seconds |
| --- | ---: | ---: | ---: | ---: |
| 8 | 3.18135 | 1.10948x | 1.98918x | 1.59329 |
| 32 | 2.81563 | 1.09679x | 1.86974x | 6.67715 |
| 128 | 1.92911 | 1.06636x | 1.58038x | 36.79531 |

Sampled SOM energy/token falls 9.3%, 6.5%, and 5.6% versus three ports. These
remain sampled phase estimates, not wall-power measurements. Four-port
512/1024 profiling is running. The independent short-context CPU audit passes
all 27 token choices against both CPU and exact-head references; this does
not assert identical CPU and hardware logits. The four-port candidate reaches 74.2%, 65.6%, and 45.0% of its
recalculated weight-only interface ceiling; this excludes KV/other traffic
and does not establish the sustainable DDR-only ceiling.

The combined 100 MHz three-column-head/two-query candidate completed
synthesis and is in placement/routing. `performance-grouped-125` at `ce9fbf6`
integrates the validated extra FMA stage with the prepared 125 MHz common
PL/AXI clock. Configuration consistency, eight host clock/build tests and
public-control simulation pass. Fresh project generation and the vendor MMCM
simulation pass (512 periods at 125 MHz, reset and relock), archived on that
branch in `b4db01f`. The full layer regression passes 20 commands with 126 checked stages and
434,560 exact BF16 comparisons, including partial fault/recovery checks
(`3a8fda1`). Source hashes remain unchanged through simulation. Stage, error
and DDR beat counts match the preceding combined design; cycle differences
include FMA latency and changed alignment with randomized AXI stalls. This
functional simulation uses a 100 MHz clock; the generated MMCM is checked
separately. Staged synthesis passes (`49bfcf6`); source inputs were reverified. The
control module alone uses 104,588 LUTs, 52,124 registers, 117.5 BRAM tiles and
530 DSPs, excluding SmartConnect/top overhead. Implementation is queued
after the active 100 MHz route. No full 125 MHz timing or physical performance
is established.

## Wider projection preparation

`performance-matvec-four` at `7cb93b9` adds one/two/four-port row partitioning
to the projection controller and DMA wrapper. The default two-port split is
preserved. Behavioral-child scheduling tests pass 302 cases per width,
including exact row coverage, output-beat boundaries, delayed admission,
counters, faults, descriptor rejection and reset recovery. Real DMA testing now passes at `a87b0b4`: 182 two-port and 190 four-port
commands, including checkpoint-derived row sums, BF16 scaling, canaries,
per-port errors and reset recovery. On 128-row checkpoint-derived BF16-input
fixtures, the four-port simulation is 1.309–1.341x faster in cycles. These
independent stalled AXI models do not establish physical DDR throughput.
HP2/HP3 ownership and full-layer integration are next; the current accelerator
and physical candidates still use two-port projections. This is not yet a
measured chatbot performance improvement. See that branch's
`docs/matvec-four-experiment.md` and source-bound receipts.

The optional four-port projection path is connected in `3720b3e`; HP2 and
HP3 are borrowed until every projection child drains. Default two-port
public-control tests pass, and full-layer four-port validation is running.
Standalone conflict rejection in both directions passes in the separate
`performance-projection-ownership` branch at `ebc2c51`; merge those test
changes after the numerical run releases its source snapshot. A standalone
four-port resource estimate is running from `432503f`, with a two-thread
synthesis limit. The physical wrapper continues to select two ports pending
full-layer acceptance and fit assessment.

## Combined 100 MHz physical build accepted

The three-port column-head/two-query candidate (`fc38b17` hardware source)
passes full implementation and source-bound firmware packaging: setup
+0.018 ns, hold +0.010 ns, 108,568 LUTs, 58,233 registers, 117.5 BRAM tiles,
530 DSPs. It is awaiting board deployment until the four-port-head long-context
benchmark finishes. The separate 125 MHz combined implementation is now
running. These build results do not establish a chatbot speedup.

Direct four-port projection replication passes complete layer arithmetic but
uses 166 BRAM tiles in standalone synthesis, beyond the board's 144. Preserve
it as a correctness reference/larger-device option; sharing/compacting storage
is required. `performance-quant-rom` (`b1a97a5`) separates the 128-entry floor
bank from a 16K coefficient ROM without changing its table or latency. It
passes 2,319,576 element cases and 54 vector cases; its BRAM estimate is running.

## Four-port head long-context measurements

Matched physical histories, clock and error checks pass at 512/1024, with two
repeats each. Decode averages 0.853022 and 0.489249 tok/s; TTFT averages
313.957 and 1074.011 seconds. Decode improves 1.229x/1.110x versus RC1 and
1.093x/1.054x versus the arithmetic candidate. Prefill is effectively unchanged
from the arithmetic candidate. Sampled decode SOM energy/token also improves
in those comparisons; this is not wall power or a sustainable DDR ceiling.
Independent long-context CPU auditing is running. The completed raw profiles
and comparisons are archived under `results/head-four-routing-2026-09-20/`.

`performance-shared-quant` at `d1faf69` adds external-activation DMA mode; both
it and the original mode pass 113 commands. The shared quantizer/broadcast
passes 54 vector cases plus cancellation/reset tests but is not yet connected
to parallel DMA ownership. The compact-ROM path separately passes complete
four-port DMA and layer validation (`110f0d5`) with 30 BRAM tiles saved in the
standalone four-port synthesis. Shared preparation integration remains next.


## Combined grouped-attention board acceptance

The deployed `fc38b17` candidate passes 26 head runs with 1,667,328 exact
reference logits and five generation scenarios with no token/hidden errors.
At contexts 8/32/128, two-repeat decode means are 2.900668/2.692141/2.091101
tok/s and TTFT means are 1.603380/6.375890/31.861053 seconds. Matched token
histories and physical measurement checks pass against the four-port head.
Compared with that candidate, short-context decode loses 8.8%/4.4%, while
context-128 decode improves 8.4% and TTFT falls 13.4%. This combination is
therefore a tradeoff, not the final best design. Full raw receipts and the
comparison are under `results/grouped-three-2026-09-20/`; long-context
512/1024 physical profiling is now running. Independent CPU auditing remains
separate from matched-history comparisons.

Shared-quantization integration now passes the original four-port DMA
regression. The active shared path is under test; its scale-fault traffic
expectations must include the single preparation read and its 4-KiB burst
boundary. No shared-path synthesis or physical performance claim is made.


The four-port-head independent long-context CPU audit has completed: all 18
choices at contexts 512/1024 match both CPU and exact-head references. Together
with the earlier 27 short-context choices, all five required context lengths
now have independent token-choice evidence for this candidate. This does not
assert bit-identical CPU logits. Source/profile-bound receipts are archived
as `long-context-reference-results.json` and `long-cpu-reference-results.json`.

Shared preparation is committed on `performance-shared-quant` at `4420a74`:
all 190 integrated four-port DMA commands pass. Two-port shared validation is
running next; full-layer integration and resource measurement remain open.


Shared preparation (`performance-shared-quant`, `cd56afd`) now passes both
2-port and 4-port DMA suites and retains default 4-port behavior. A matched
143-command simulation comparison puts representative 128-row BF16 timings
within about 1% of compact replicated preparation. Standalone synthesis uses
31,556 LUTs, 14,063 registers, 100 BRAM tiles and 16 DSPs, down from 136 tiles
with compact replicated quantizers and 166 originally. The full public-layer
shared configuration is connected and under simulation; full-accelerator
fit/timing remains unproven. This is resource evidence, not board throughput.

The first grouped-attention 512-token physical repeat reports 1.103846 tok/s
and 236.297663 seconds TTFT. The remaining repeats and 1024-token cases are
still running; retain this as provisional evidence until the profile completes.


The shared four-port physical candidate is prepared at `67042b3`: Vivado's
wrapper selects `MVM_PORTS=4, SHARED_QUANT=1`, and its source list includes
the broadcast/shared quantizer. It retains the inherited 125 MHz common
clock, two-query attention and three-port head. Configuration checks pass;
full-layer simulation remains active, and full-design synthesis must establish
fit before any route/deployment attempt.

The separate combined 125 MHz build has reached post-route optimization.
Its pre-optimization route report has WNS -1.627 ns and WHS +0.011 ns;
worst paths include weighted-V rounding/error aggregation, FP32 addition,
QK rounding and head-control admission. This is not a final timing result,
and the candidate is not deployable unless the final setup/hold gate passes.
The second grouped-attention 512-token board repeat reports 1.103858 tok/s
and 236.298389 seconds TTFT, consistent with the first. The 1024 cases remain
in progress; no full-profile acceptance claim is made yet.


The shared four-port candidate now passes full public-layer validation
(`e2d7df9`): 20 commands, 126 checked stages, 434,560 exact BF16 intermediates,
including ownership, IRQ, fault and recovery checks. Identical-fixture layer
comparison saves 8,352 activation read beats (133,632 bytes) per full layer
with cycle changes within 0.1% in the stalled-memory simulation. Full-design
synthesis has started with one worker; source/package/timing and board gates
remain outstanding.


An isolated rounding experiment (`performance-round-pipeline`, `5388556`)
splits weighted-V product/sum rounding preparation from shifting and rounding.
It preserves accumulation order and passes all 204 weighted-V commands
(104,430 tokens, 26,112 exact BF16 outputs), including CPU decode and captured
checkpoint cases. NumPy FP32 validation passes 163,600 vectors, including
staged/original add and multiply. Its full public-layer test is running.
This adds two pipeline stages and one block-merge cycle; timing/resources and
physical benefit are not established. It addresses rounding paths only;
addition alignment, QK and head-control critical paths still need assessment.
The existing combined 125 MHz optimization and shared four-port synthesis
remain separate live builds; neither result is yet accepted for deployment.


The combined 125 MHz candidate is rejected by final post-route timing
(`performance-grouped-125`, `6dacd18`): WNS -1.352 ns, TNS -781.704 ns,
1,802 failing setup endpoints, WHS +0.001 ns. Source-input hashes still match.
The report and rejection receipt are archived under
`results/grouped-125-2026-09-20/`. Downstream artifact generation may still be
active; this candidate is not deployable regardless of its eventual exit.
Additional pipelining is required. The isolated weighted-V experiment now
has a matched routing script (`performance-round-pipeline`, `1afc0cc`), queued
until the active builds free host memory; its full-layer test remains active.


The 125 MHz build driver has now terminated with exit 1 at the setup/hold
acceptance gate, confirming the rejection. The shared four-port control core
has synthesized to 118,986 LUTs, 57,545 registers, 134 BRAM tiles and 537 DSPs.
BRAM fits, but LUTs exceed the KV260's 117,120 before interconnect overhead;
full project synthesis is still finishing. A separate DSP-mapped projection
reduction experiment is the next resource-saving candidate. The matched
isolated weighted-V routes are now running sequentially.


`performance-projection-dsp` at `6ab7206` requests DSP mapping of the ternary
reduction trees without changing arithmetic or pipeline stages. All 190
shared four-port DMA commands pass; standalone synthesis is running to
measure actual LUT/DSP changes. This is a synthesis experiment, not proof
that the complete accelerator fits. The shared core resource evidence is
archived on `performance-shared-quant` at `d7b62fe`.

The first grouped-attention 1024-token physical repeat reports 0.677428 tok/s
and 764.318592 seconds TTFT. The second repeat remains active. Results remain
provisional until the complete profile and reference comparisons finish.


The rounding pipeline passes full-layer validation (`c12809f`): 20 commands,
126 checked stages and 434,560 exact BF16 values. Its matched isolated route
comparison has completed the original baseline at 125 MHz with setup
+0.276 ns and hold +0.042 ns; candidate routing is active. This shows full-chip
placement/routing pressure contributes to the observed timing failure, so
isolated arithmetic timing cannot substitute for a complete routed build.


The DSP-mapped projection candidate (`performance-projection-dsp`, `8a163d4`)
completes standalone synthesis at 25,332 LUTs, 13,655 registers, 100 BRAM
tiles and 504 DSPs: 6,224 fewer LUTs and 488 more DSPs than shared LUT
reduction. Both full public-layer validation and full project synthesis are
now running. The preceding shared project synthesis terminated successfully
with unchanged source hashes (`8142da8`), but its core LUT overflow remains
a fit rejection; synthesis success alone is not device-fit acceptance.


The matched weighted-V routing experiment completes (`d9d4d1e`): the rounding
pipeline saves 1,606 LUTs per engine (7,250 to 5,644), costs 685 registers,
and leaves BRAM/DSP unchanged. Both close isolated 125 MHz, but candidate
setup margin is +0.232 ns versus baseline +0.276 ns, so no frequency gain is
claimed. Its remaining critical path is FP32 addition alignment.

`performance-shared-dsp-round` combines that area saving with compact/shared
quantization, DSP-mapped four-port projections, two-query attention and the
three-port head. Its initial physical target is 100 MHz; clock configuration
checks pass and combined full-layer validation is running. Full fit/timing
and board acceptance remain required. Higher frequency, tiled prefill and a
measured practical DDR ceiling remain part of the full performance goal.


The DSP projection variant completes full-layer validation (`ce8f8d1`): all
20 commands / 126 stages / 434,560 BF16 intermediates pass. Per-command
cycles, DDR counts, errors and stage counts exactly match the preceding
shared-quantization simulation, confirming that the mapping hint changes
synthesis rather than RTL behavior. Full synthesis and the combined candidate's
own full-layer validation remain active.


The grouped-attention long-context profile is complete: two physical repeats
at both 512 and 1024 tokens pass clock/error checks and match baseline token
histories. Mean decode is 1.103852/0.677425 tok/s and TTFT is
236.298026/764.317875 seconds. Versus the four-port head this improves decode
1.294x/1.385x and reduces TTFT by 24.7%/28.8%; sampled decode SOM energy/token
falls 23.3%/26.3%. Versus RC1, decode improves 1.590x/1.537x and TTFT improves
1.721x/1.619x. These energy samples cover the SOM, not wall power. Raw profiles
and comparisons against four-port head, arithmetic and RC1 are archived under
`results/grouped-three-2026-09-20/`. Independent long-context CPU auditing is
running; matching histories alone are not that audit. The board benchmark
session completed and no hardware benchmark remains active.


The combined 100 MHz candidate passes its own complete layer test (`a482af0`):
20 commands, 126 stages and 434,560 exact BF16 intermediates. DDR counts,
errors and stages match the DSP-only baseline; cycle deltas are archived.
Full combined synthesis is active. The DSP-only core (`729fb50`) now measures
112,353 LUTs, 57,072 registers, 134 BRAM tiles and 1,043 DSPs, saving 6,633
LUTs against the shared-LUT core. These figures exclude interconnect/top
and do not establish timing. The new candidate's generated 100 MHz MMCM
simulation is also running; the CPU audit of completed long-context board
measurements remains active.


The completed grouped-attention profiles now have weight-stream interface
comparisons for the actual two projection / three head ports at 100 MHz.
Their weight-only ceiling is 3.741260 tok/s; measured fractions at contexts
8/32/128/512/1024 are 77.5%/72.0%/55.9%/29.5%/18.1%. The representative head
uses 44.9% of short-context decode time but 10.5% at context 1024. Time outside
the head above the projection weight-only minimum grows from 0.059496 to
1.190921 seconds/token; it includes KV/other traffic, computation, dependencies
and host overhead, not just compute. Reports are `short-bandwidth-bound.json`
and `long-bandwidth-bound.json` in the grouped-three result archive. This is
not a measured sustainable DDR ceiling or a complete DDR-only bound, and it
does not establish TTFT optimality. Wider projections address short-context
bandwidth; attention and prefill work remain essential at longer contexts.


The bandwidth analysis now also accounts for the current token-major TTFT
path: one full projection-weight stream per prompt token, then one head.
Its weight-interface-only lower bounds for contexts 8/32/128/512/1024 are
1.180672/4.312269/16.838656/66.944205/133.751603 seconds. The measured TTFTs
reach 73.6%/67.6%/52.9%/28.3%/17.5% of the corresponding weight-only prefill
throughput ceilings. The actual profile prompt lengths and clocks are checked
before applying this model. These figures exclude KV and all other traffic;
they are neither a sustainable DDR measurement nor an optimal TTFT bound for
tiled prefill, which can reuse weights across prompt tokens. The updated
source-bound reports are `short-prefill-bound.json` and `long-prefill-bound.json`
in the grouped-three archive. The remaining prefill work is not discharged
by this analysis.


The grouped-attention long-context CPU audit completes successfully: all 18
checked token choices at contexts 512/1024 match independent CPU and exact-head
references. The source/profile-bound adapter and detailed numerical receipts
are archived as `long-context-reference-results.json` and
`long-cpu-reference-results.json` in the grouped-three archive. This asserts
token-choice equivalence, not bit-identical CPU logits. Independent short
8/32/128 CPU auditing is next. The combined 100 MHz core has measured
109,441 LUTs, 134 BRAM tiles and 1,043 DSPs (`a7ee2ed`); its full synthesis
and the isolated DSP projection route remain active.

## Grouped attention reference acceptance complete

The independent short-context audit passes all 27 token choices at contexts
8/32/128. Together with the accepted long-context audit, all 45 choices at
8/32/128/512/1024 match CPU and exact-head references. Source and profile
hashes were verified before archiving. This proves token-choice agreement
for these workloads, not identical CPU logits. The combined shared-DSP
100 MHz candidate has finished full synthesis; physical timing remains pending.

## Four-port projection timing repair

The unpipelined forced-DSP projection is rejected by source-verified isolated
routing: WNS -20.767 ns, with 30 DSP ALUs in the worst combinational path.
Its resource savings alone do not justify full-chip implementation.

`performance-dsp-pipeline` registers every binary reduction level with elastic
backpressure and packet metadata. Dot tests, 16 reset ages, 190 four-port DMA
commands, and full public-layer validation pass (20 commands, 126 stages,
434,560 exact BF16 values). Its isolated synthesis uses 28,699 LUTs, 100 BRAM
and 800 DSPs; combined DSP demand would exceed the KV260 budget. Its isolated
route is retained to test the timing effect, not as a deployable candidate.

`performance-dsp-adders` keeps sign selection in LUTs and forces DSP mapping
only for registered adders. Source-verified isolated synthesis uses 30,935
LUTs, 19,068 fabric registers, 100 BRAM and 248 DSPs. All 190 DMA commands
pass. Full-layer validation and isolated 100 MHz routing are still running.
Full-chip LUT fit remains unproven; do not infer fit from isolated resources.

These experiments preserve the combined candidate's shared activation
quantizer, four projection ports, grouped attention and weighted-V rounding.
The deployed grouped-attention chatbot remains unchanged. Next gates are
final setup/hold timing, complete layer acceptance, full-chip synthesis/route,
then matched board measurements. Sustainable aggregate DDR measurement and
multi-token/layer-major prefill remain required parts of the overall goal.

## Physical projection bandwidth and latest accelerator candidate

The separate `performance-ddr-probe` branch (`084d14e`) now measures actual
production projection row partitions. All 420 cases / 18,900 trials pass,
covering every layer with two- and four-port layouts and three repeats.
At 100 MHz, 16-beat bursts and eight outstanding requests, sustained payload
bandwidth is 3.01019 GB/s (two ports) and 6.01228 GB/s (four), about 94% of
the corresponding 3.2/6.4 GB/s interface ceilings. Projection weight-read time
alone is 0.138711/0.069449 seconds per decoder pass. This excludes LM-head,
KV, activations/scales and compute; it is not a whole-chatbot tok/s bound.
Raw data, firmware/source receipts and validation tools are retained on that
branch. Chatbot firmware was restored and passed 1,024 MMIO round trips,
100.003 MHz clock and IRQ checks after the full sweep.

The selective-adder candidate failed full placement at 119,824 logic LUTs
versus 117,120 available. The replacement on `performance-dsp-hybrid3`
(`d41beb0`) uses DSP products plus two DSP reduction levels, retaining elastic
registers throughout. It passes all 190 DMA commands and full-layer checks
(20 commands, 126 stages, 434,560 exact BF16 values), with identical simulated
cycles and DDR counts. Isolated 100 MHz timing passes (+0.873 ns setup,
+0.011 ns hold). Full core synthesis uses 109,965 LUTs, 134 BRAM and 1,197
DSPs; full project synthesis is complete. Full implementation subsequently failed
detailed placement (`ff28b1b`): 120,505 combined LUTs versus 117,120 available,
with 1,852 control sets and 285 more CLBs needed than available to the
unplaced instances. Source hashes match; this candidate is not deployable.
Resource and packing reductions are required before another full build.
Measured chatbot speedup remains unproven.

Remaining major work includes deploying and profiling the wider accelerator,
LM-head/KV access-pattern bandwidth measurements, burst/clock experiments,
further attention acceleration and tiled/layer-major prefill. The full
performance goal remains active.

The 64-beat projection probe (`performance-ddr-burst64`, `c88b9d2`)
passes full synthesis with verified source inputs and is now in physical
implementation. Both comparison plans are byte-identical to the accepted
16-beat plans. Its host sources are verified on Kria and compile natively;
no 64-beat firmware has been loaded or measured yet.

## Longer bursts measured; head resource reductions in progress

The 64-beat projection probe now passes physical 100 MHz timing (+3.964 ns
setup, +0.011 ns hold) and all 420 cases / 18,900 board trials. Compared
with identical 16-beat plans, weighted four-port bandwidth increases from
6.01228 to 6.29078 GB/s (+4.632%), reaching 98.293% of the interface ceiling.
Two-port bandwidth increases from 3.01019 to 3.14901 GB/s. Raw evidence is
on `performance-ddr-burst64` at `407b8c6`. Chatbot firmware was restored;
1,024 MMIO round trips, 100.004 MHz clock and IRQ checks pass. These are
projection-read measurements, not whole-chatbot throughput improvements.

The exact-head narrow-sign candidate (`performance-head-sign`, `e48ed99`)
saves 472 LUTs and 2,296 fabric registers per dot in matched isolated
synthesis, retaining 158 DSPs. It passes 564 exact-dot cases including 414
checkpoint cases, checkpoint-backed DMA tests, and standalone 100 MHz routing
(+1.445/+0.064 ns). Savings alone are unlikely to resolve the full-chip fit.

A signed-column variant (`performance-head-signed-columns`, `7b51e57`)
instead adds/subtracts magnitude columns in DSPs and propagates signed
carry/borrow during final folding. All 564 dot cases pass at the same
341-cycle full-row latency. Isolated synthesis and DMA validation are running.
No head variant has been deployed; further full-chip fit/timing and matched
chatbot benchmarks remain required.
