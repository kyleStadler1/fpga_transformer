# DSP mapping for four-port projections

The shared four-port control core exceeds the LUT capacity despite fitting
BRAM. This candidate requests `use_dsp="yes"` on the ternary dot-product's
reduction trees, including the upper reduction. Arithmetic, elastic pipeline
stages and packet/error behavior are unchanged. The request is a synthesis
hint: resource reports must establish whether it actually saves LUTs and
whether the DSP increase remains within the full accelerator budget.

The shared four-port DMA suite passes all 190 commands against independent
checkpoint-derived results, including response faults, drain and reset.
The source-bound receipt is `results/projection-dsp-2026-09-20/dma-results.json`.
Standalone synthesis is starting; timing and full-accelerator fit remain
unverified. No board deployment or chatbot speedup is claimed.


Standalone synthesis passes with 25,332 LUTs, 13,655 registers, 100 BRAM tiles
and 504 DSPs. Against the shared-LUT baseline, this saves 6,224 LUTs and costs
488 DSPs. The control core previously used 537 DSPs, so the approximate total
would remain below 1,248, but standalone deltas cannot prove full-design fit.
Source hashes match the completed run and reports are archived. Full-layer
validation is starting; complete synthesis and routed timing are next gates.


Full public-layer validation passes: 20 commands, 126 stages and 434,560 exact
BF16 intermediates, including public ownership/IRQ, fault and recovery checks.
All per-command cycle counts, DDR read/write counts, errors and stages are
identical to the shared-quantization baseline, as expected for a synthesis-only
mapping hint. Source-bound receipts are archived. Full project synthesis is
still active; resource/timing acceptance remains outstanding.


Full control-core synthesis completes at 112,353 LUTs, 57,072 registers,
134 BRAM tiles and 1,043 DSPs. It saves 6,633 LUTs against the prior shared
core and is individually within device limits. This excludes interconnect
and top-level overhead, and does not establish routability or timing.
Source-input hashes match; the core report is archived. Combined rounding
pipeline synthesis is active separately to provide additional LUT headroom.


Full project synthesis completes with exit 0 and source-input verification
passes. No physical implementation has been launched for this 125 MHz
variant: the combined 100 MHz branch adds the validated attention area saving
and is the next intended routing candidate. Raw core capacity compliance
still does not prove routed fit or timing.


A standalone 100 MHz route is now running from the verified DSP projection
synthesis checkpoint using `scripts/route_projection_checkpoint.tcl`. This
checks whether DSP reduction timing is a bottleneck before full-chip routing.
The checkpoint, synthesis-input receipt and route script hashes were captured
before launch. Full-accelerator timing remains a separate required gate.

## Isolated physical timing rejected

Source-verified 100 MHz routing fails setup with WNS -20.767 ns; hold
passes at +0.010 ns. The worst path runs from the radix-3 decoder ROM
to the first group-sum register through 30 DSP ALUs (30.428 ns data delay).
Forcing DSP use saved LUTs but synthesized an unacceptable combinational
cascade. Pipeline the reduction before full-accelerator implementation.
No firmware from this experiment is accepted or deployed.
