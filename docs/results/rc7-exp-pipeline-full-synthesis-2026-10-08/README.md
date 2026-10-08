# RC7 interleaved softmax pipeline core synthesis

`system_control_0` synthesis completed successfully on 2026-10-08 at 00:54:06 PDT with Vivado 2025.2, part `xck26-sfvc784-2LV-c`. The synthesis report records 95,018 LUTs, 77,862 flip-flops, 136 block RAM tiles, and 612 DSPs.

Against the RC7 exp2 core synthesis baseline (94,883 LUT, 76,418 FF, 136 BRAM tiles, 614 DSP), the pipeline build is +135 LUT, +1,444 FF, no BRAM change, and −2 DSP. The measured utilization is below the OOC repair report's LUT count context; these are full `system_control_0` synthesis resources, before implementation placement/optimization. They do not establish routed timing, full-design timing closure, bitstream readiness, or board acceptance.

The frozen `build-inputs.json` lists 78 build inputs. Every hash was verified against the workspace and against source commit `8b1a82231d7f090931d92f173d3cea2011b958cc`, the repaired pipeline RTL revision; all matched. The full build has continued into opt/place after synthesis. The run log and flat utilization report are included. The synthesized DCP is not copied; its SHA256 is recorded in `checkpoint-hash.txt`. `SHA256SUMS` covers all archived files except itself.
