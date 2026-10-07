# RC6 RMS reducer BODY INPUT pipeline

The BODY INPUT phase uses the existing FP32 add and round stages as a five-stage
valid/tag pipeline. Each destination is revisited only after 32 accepted inputs.
The pipeline drains at every 512-element boundary before the existing serial
high-bank flush; tail, merge, combine, and final sum remain serial and in their
original order.

Vivado Simulator 2025.2 checks passed on 2026-10-07:

| Check | Result |
| --- | --- |
| `tools.sim_cascade_sum --quick --trace .../model_vectors.npz` | 32 bit-exact CPU reductions, including sampled model 2,560-element vectors, synthetic 6,912-element vectors, lengths around 32 and 512, input stalls, busy commands, and active reset. |
| `tools.sim_cascade_body_ii` | Two consecutive 512-beat BODY chunks accepted one beat per cycle; 1,024 beats accepted with a 197-cycle drain/serial flush gap, exact zero result. |
| `tools.sim_vector --quick --no-reference` | 33 vector-core commands and 7,248 exact result beats passed, including RMSNorm at 2,560 and 6,912 elements. |

The same 14-case synthetic quick fixture was run before and after the RTL
change. These cycle counts include the testbench's identical randomized input
stalls and all serial reducer phases:

| Elements | Serial cycles | Pipelined cycles |
| ---: | ---: | ---: |
| 40 | 625 | 529 |
| 512 | 3,649 | 1,903 |
| 2,560 | 16,704 | 7,652 |
| 6,912 | 44,352 | 20,379 |

The serial source was `4f9b955:rtl/fp32_cascade_sum.sv` (SHA-256
`c6862cf0cf6b35c624f4d48ed21443a3363a899c330e49745394ff3f793663da`).
SHA-256 hashes for the verified candidate and tests:

| File | SHA-256 |
| --- | --- |
| `rtl/fp32_cascade_sum.sv` | `87049af853cf15a75af8447b268835c76d9b69aa8ac87874cf8f236af6bf23e3` |
| `rtl/bitnet_fp32_pkg.sv` | `af116f93cbdf6190ea604916f6fd233d8895b68c6b1917054714f9c50de65686` |
| `tests/fp32_cascade_sum_tb.sv` | `a47b4e2eb684c6ab9ade09202c1ca46e5869a63f559ff9245c7fbed831a99130` |
| `tests/fp32_cascade_body_ii_tb.sv` | `ee766078f23692a95de6be3658db87dce8aa451f460864fa2a42a261f3c5b3c8` |
| `tests/bf16_vector_tb.sv` | `6a44952c0f79153dc9d6fb6a916b93e0bb7a57bcd879a62ff5db090573ea05a7` |
| `tools/sim_cascade_sum.py` | `fccc2a80936335405c3b3015a281e2798b51788b58526ebc122206318be5e4ae` |
| `tools/sim_cascade_body_ii.py` | `fc46b82aa2dc9b12af7d8b765b02bf03d83351158e8d40eb44355f48cd003c42` |
| `tools/sim_vector.py` | `f037e507261cc5a91b806861a3d3acd0673097f4c2c45d5ad2f1a33d305c0776` |
| Quick trace `vectors.txt` | `0c79cff43a174352f10feafeadc69057288a65c69a36428aad29d5203805ae31` |
| Model trace `model_vectors.npz` | `f506208fd64062a1c688db4994f92814081124ed45ebb2d6362a21f504041b3e` |

The Vivado 2025.2 core IP synthesis report (`system_control_0`, device
`xck26-sfvc784-2LV-c`) records 95,495 LUTs, 77,593 flip-flops, 136 BRAM tiles,
and 1,220 DSPs. This is a core-only synthesized utilization report. It is not
the full block design, routed implementation, timing closure, or board result.
The report is archived as `core-utilization-synth.rpt` (SHA-256
`a77476e45beb5ab492dbc9ae930e6fcbc37b86fc693aa83904aae25f673f335d`); the
complete source hash manifest is `synthesis-inputs.json` (SHA-256
`b7ce58a12e3d36fe4ad3847d1d2ed45b91a68dc405506e69fde95ed886ef1c7a`).

At capture time, full-chip synthesis was still running. No implementation,
timing, full-context, or board result is claimed. A fresh 200 MHz implementation
must establish the actual full-device resource and routing cost.

Follow-up: full synthesis exited successfully at 04:30:44 PDT on 2026-10-07
(`build/rc6-rms-console.log`); `tools/control_build.py inputs` passed before
implementation launched at 04:31:10. The live implementation is now routing;
no routed final timing or board result is available in this receipt.

## Placed timing diagnosis

An intermediate placed checkpoint was inspected on 2026-10-07 with Vivado
2025.2. The worst setup path is from `head_dma/controller/enabled_reg[0]` to
`head_dma/controller/selected_token_reg[13]`: -1.204 ns slack, 15 logic levels,
and 5.881 ns data-path delay. The reports and probe Tcl are archived as
`placed-critical.rpt`, `placed-summary.rpt`, and `placed-run.tcl`. These are
placed estimates from `system_wrapper_placed.dcp`, not final routed timing.

Root selected the isolated `performance-rc6-head-select` fix: a balanced,
registered pairwise argmax that preserves existing tie behavior. This is a
chosen repair direction, not a measured implementation result. The source
binding is `rtl/lm_head_stream_dot.sv` SHA-256
`b08194521f72b40f4498a6f79b9ccccedf2b104a0a493f4c2e29efd9ee994adf`; the
input manifest `synthesis-inputs.json` SHA-256 is
`b7ce58a12e3d36fe4ad3847d1d2ed45b91a68dc405506e69fde95ed886ef1c7a`.
Archived report hashes: `placed-critical.rpt`
`42d5af8eee99e3fb51b3a992f99a07ab94ecb38b90c15cff2d696129821b029a`,
`placed-summary.rpt` `5acf91bd835169ba481524d32bc0ec16fab404bbdb6aa4957e549a33d56d8de5`,
and `placed-run.tcl`
`0f50dce29556bbd379c868dc5f4ef62b61fa693ebf7af23b0d396d3fcbc2512d`.

## Implementation trial stopped

The first completed global routing iteration reached zero overlaps but reported
WNS -1.516 ns, TNS -5891.723 ns and WHS -0.067 ns. These are intermediate
routing values, not final post-route timing. The trial was deliberately stopped
at this point: it is far outside the 0.25 ns setup allowance and lacks the
already-tested banked-head, six-row QK and registered winner-selection changes.
No bitstream was deployed or accepted. The corrected combined candidate on
`performance-rc6-head-select` remains the next implementation trial.
