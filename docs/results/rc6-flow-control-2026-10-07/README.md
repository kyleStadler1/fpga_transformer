# Attention validation and matvec result buffering

RTL commit `f56fba6` combines independently tested repairs `aeb4fb5` and
`89ad9fc` on top of the issue-round design. Their source files are unchanged
by integration; see the adjacent attention-validation and matvec-result
receipts for exact test scopes and unplaced OOC comparisons.

Core synthesis at 250 MHz passed: **91,641 LUT, 72,863 FF, 136 BRAM,
624 DSP**, a reduction of 179 LUT and 105 FF from the issue-round core.
See `core-utilization-synth.rpt` and frozen `build-inputs.json`; these are
core-only counts, not placement results. Full surrounding IP/top synthesis passed at 09:47:14 PDT on 2026-10-07
(exit 0); see `full-synthesis-tail.log`. Implementation has not started: the
preceding final route exposed an unchanged AXI command-overflow validation
path, and a bounded isolated repair is being tested before choosing the
next implementation candidate. The preceding issue-round route is
still completing outside the setup allowance; its inputs remain unchanged.
No full-design timing or FPGA performance is claimed for this candidate.
RC5 remains installed and available for rollback.
