# RC2 pause checkpoint — 2026-09-20

User instruction: pause R&D as soon as possible and deliver a working product
with the validated gains. Do not resume experiments automatically.

## Accepted product

Release branch: `release-rc2`; hardware snapshot `fc38b17`, accepted build
receipt commit `e144c1d` on `performance-grouped-three`. The completed project
is `.cache/performance-grouped-three-worktree/build/control/project/bitnet_control.xpr`.
FPGA: 100 MHz, 108,568 LUTs, 58,233 registers, 117.5 BRAM tiles, 530 DSPs;
routed setup +0.018 ns, hold +0.010 ns. Firmware manifest SHA256:
`9244babf9f5b1033a04ec0ff249ee7884053a4c499d0d1eee6ec1bf41a66f5a3`.

The runtime combines ABI2 five-trit packing, two projection ports, three
vocabulary-head ports and two-query grouped attention. Model image is
1,076,318,208 bytes, SHA256
`757310a0169c55a4c42ab3ba96cb7a098cb6be8e4afc6df25d92c39057a6008e`.
All 45 audited token choices match the independent CPU reference across the
five benchmark contexts; head tests compare 1,667,328 logits exactly.
The CPU and hardware logits are not claimed bit-identical in the complete model.

The self-contained release archive passed verification on host and board.
Fresh offline installation, full model readback, text generation, warm resident
reuse and interactive reset/quit passed; evidence is in
`docs/results/rc2-pause-2026-09-20/`. The frozen archive source is `1fb86fd`;
final acceptance evidence and documentation are supplemental later commits. RC1 remains
available at `~/bitnet-v1-rc1`. Previously accepted development installation
`~/bitnet-performance-grouped-three` remains available too.

## Preserved unfinished work

- `performance-head-signed-columns` (`617bb25`, including the stop receipt): four projection ports,
  shared activation quantization, 64-beat projection reads, compact signed-column
  three-port head and grouped attention. Full-layer tests pass (20 commands,
  126 stages, 434,560 exact BF16 values). Core synthesis: 99,133 LUTs,
  55,351 registers, 134 BRAM, 1,197 DSPs. Full synthesis passed; physical
  implementation was deliberately terminated during placement for this pause.
  No accepted bitstream or board speedup exists. Preserve its project/logs;
  inspect run state and source hashes before an explicit implementation reset.
- `performance-signed-head-four` (`b239af0`): four head ports plus four projection
  ports, with one projection reduction level moved back to LUTs. Public-control,
  fault, 190 DMA and full-layer tests pass. Full-chip fit/timing are unproven.
- `performance-dsp-hybrid3` (`ff28b1b`): rejected detailed placement, 120,505
  packed LUTs versus 117,120 available. Preserve as failure evidence.
- `performance-head-sign` (`e48ed99`): smaller intermediate head optimization;
  superseded by signed columns for resource savings, standalone timing passes.
- `performance-ddr-burst64` (`407b8c6`): projection probe, 420 cases/18,900
  trials pass; four-port bandwidth 6.291 GB/s versus 6.012 with 16-beat bursts.
- `performance-ddr-head` (`88322e5`): actual contiguous vocabulary partitions
  measured at 16/64-beat bursts, 135 trials each. At 64 beats, three/four-port
  head reads deliver 4.726/6.301 GB/s. These probe gains are not integrated
  chatbot speedups. The head's “columns” describe arithmetic, not strided DDR.

## Next development round, only when requested

1. Resume the compact-head candidate from source-verified synthesis; require
   complete placement, routed setup/hold, package checks and physical accuracy.
2. Measure identical contexts 8/32/128/512/1024, TTFT and decode, then independent
   CPU token audits before replacing this release. Compare the four-head option
   only if its DSP/LUT balance fits. Preserve RC2 as rollback.
3. Integrate 64-beat head reads only after DMA and board validation. Probe-based
   weight-only references are 3.520 tok/s for current 2/3-port readers and up to
   5.862 tok/s for 4/4 ports with 64-beat bursts; neither includes KV, other
   traffic, compute or host time and neither is an achieved chatbot rate.
4. Profile and reduce long-context attention costs, measure KV access bandwidth,
   evaluate faster compute/AXI clocks and safe clock crossings. A prior 125 MHz
   combined build failed timing; no higher clock is accepted.
5. Implement/evaluate tiled or layer-major prefill with weight reuse; token-major
   prompt processing remains the large TTFT limitation. Recalculate traffic and
   practical bounds, then retain the best compatible combination.
6. Finish full 4096-token and recovery qualification, energy/resource reporting,
   and document larger-device opportunities. PERFORMANCE_GOAL.md remains open.
