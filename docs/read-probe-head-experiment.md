# Production LM-head DDR access measurement

Inspection of lm_head_dma.sv shows a single contiguous weight command per
vocabulary partition: address is embedding base plus first_row*5120 and
length is rows*5120. The column organization is accumulator arithmetic,
not strided memory access. Earlier notes saying column-stride reads were
incorrect. Compute backpressure still makes actual head throughput distinct
from an always-ready read probe.

The full BF16 table contains 656,670,720 bytes. Equal production partitions
are 328,335,360 / 218,890,240 / 164,167,680 bytes for two / three / four
ports. All partition boundaries match eight-row groups in the RTL controller.
The probe host length cap is raised to 512 MiB, retaining alignment and
reserved-DDR extent checks. No probe RTL or firmware change is required.

Nineteen planner/summary tests pass, including three-port weighted aggregation
and rejection of incomplete, corrupt or unrestored data. Thirty mock host
trials, three injected faults and five invalid-argument checks pass. Board
measurements remain pending. The planned 64-beat run measures a candidate
head read interface; deployed head readers still use 16-beat bursts.

The 64-beat board run passes all three partition layouts / 135 trials.
Weighted bandwidth is 3.15076 / 4.72613 / 6.30087 GB/s on two / three /
four ports, about 98.46% of each interface ceiling. Complete head-weight
read times are 208.416 / 138.945 / 104.219 ms. The session verifies
chatbot restoration and unchanged boot ID. These exclude hidden loads,
compute backpressure, KV and other stages, and do not establish tok/s.
The matching 16-beat head comparison is prepared but not yet measured.

The identical 16-beat head plans pass all 135 trials and verified chatbot
restoration. Bandwidth is 3.01176 / 4.51754 / 6.02345 GB/s on two / three /
four ports, about 94.12% of interface ceilings. Head reads take 218.036 /
145.360 / 109.019 ms. Thus 64-beat head bursts improve raw read throughput
by about 4.61%, pending validation inside the accelerator.

Combining source/model-matched raw projection and head sessions yields these
weight-only practical references (not measured chatbot performance):

| Configuration | Practical tok/s | Interface tok/s |
| --- | ---: | ---: |
| Deployed 2 projection / 3 head, both 16 beats | 3.520 | 3.741 |
| Candidate 4 projection at 64 beats / 3 head at 16 | 4.723 | 4.949 |
| Candidate 4 projection at 64 beats / 4 head at 16 | 5.701 | 5.958 |
| Both readers 64 beats, 4 projection / 3 head | 4.870 | 4.949 |
| Both readers 64 beats, 4 projection / 4 head | 5.862 | 5.958 |

`tools.read_probe_weight_bound` revalidates raw trials/restoration and exact
full production partitions before computing these references. Its JSON also
records token-major prefill weight-read times for all five target contexts.
KV, norms/scales, activations, compute and host dependencies are excluded;
remaining whole-model gaps and tiled-prefill limits still require measurement.
