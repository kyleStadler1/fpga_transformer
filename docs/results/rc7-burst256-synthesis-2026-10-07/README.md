# RC7 burst256 core synthesis snapshot

This archive records the completed Vivado synthesis run for `system_control_0` in worktree commit `b01471375388e83837949affb3d912a8483924e2`. Vivado 2025.2 completed the run and exited at 2026-10-07 20:53:08 PDT with 0 errors and 0 critical warnings (68 warnings). The accompanying utilization report is for synthesized `system_control_0` on `xck26-sfvc784-2LV-c`.

The frozen build-input manifest lists 76 source/configuration hashes. All 76 matched the files in the worktree when archived. `SHA256SUMS` protects this archived manifest, report, log, and README.

| Resource | RC7 burst256 | RC6 245 MHz reference | Change |
|---|---:|---:|---:|
| CLB LUTs | 93,109 | 93,078 | +31 |
| CLB registers | 74,936 | 74,931 | +5 |
| BRAM tiles | 136 | 136 | 0 |
| DSP48E2 | 612 | 612 | 0 |

This is an IP synthesis result. Full-top synthesis/implementation, routed timing, and board validation remain pending; these figures do not establish timing closure or board behavior.
