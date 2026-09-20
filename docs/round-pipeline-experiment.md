# Attention rounding pipeline experiment

The combined 125 MHz route exposes long weighted-V partial-result-to-error
and accumulation paths. This isolated branch adds `fp32_prepare_round` and
`fp32_finish_round`, separating leading-bit/exponent/shift selection from the
variable shift and round-to-nearest-even increment. The existing monolithic
function remains unchanged as a compatibility reference. NumPy reference
checks exercise both forms for addition and multiplication.

Weighted-V uses the two-stage rounder for products and sums. The issue/drain
pipeline grows from three to five stages, operand/address delays follow the
new valid stages, and block merging gains one normalization cycle. Reversed
pair order, 512-token blocks, separate FP32 multiply/add rounding and final
BF16 output rounding remain unchanged. FP32 addition alignment is not split
by this experiment, and other reported timing paths remain unresolved.

Validation passes 204 weighted-V commands / 104,430 tokens / 26,112 BF16
outputs, including 4096-token CPU cases, captured checkpoint cases, block
boundaries, nonfinite errors, independent stalls and reset. The NumPy FP32
suite passes 163,600 vectors (40,900 per operation), checking staged and
original add/multiply as well as unchanged divide/square root. Source-bound
receipts are in `results/round-pipeline-2026-09-20/`.

Full-layer validation is next. Resource cost, routed timing, complete-design
fit and physical performance are unverified. Extra cycles must be offset by
a measured frequency/throughput benefit before integration into the final
chatbot. The live board and active physical builds use separate worktrees.


Use `scripts/route_weighted_v.tcl` for matched isolated routes. Its three
arguments are the source root, a fresh output directory and clock MHz.
Example from this worktree: `vivado -mode batch -source
scripts/route_weighted_v.tcl -tclargs . build/weighted-v-route-125 125`
(on one line). Repeat with the unchanged `performance-grouped-125-worktree`
source root and a separate output directory. Snapshot source hashes before
each run and verify them afterward. The script times internal registered
paths, writes utilization/timing/checkpoint/result artifacts, and rejects
negative setup or hold slack. External interface paths are excluded; a pass
cannot establish full-accelerator timing. These routes have not yet run:
the active full-design builds currently consume the host's memory budget.


Full public-layer validation also passes: 20 commands, 126 checked stages and
434,560 exact BF16 intermediate values with two-query grouped attention,
ownership/IRQ checks and injected faults/recovery. The source-bound receipt
is `results/round-pipeline-2026-09-20/layer-results.json`. Matched isolated
125 MHz baseline/candidate routing is active; a numerical pass does not
establish a timing improvement.


The original weighted-V block passes the matched isolated 125 MHz route:
setup +0.276 ns, hold +0.042 ns. This does not contradict its failure in the
full accelerator: interconnect and placement congestion are absent from
this isolated result. Candidate routing is still running. Preserve this
baseline when judging whether the extra stages improve margin and resources;
neither isolated pass proves full-accelerator timing closure.


Matched isolated 125 MHz routing completes for both versions. Baseline:
7,250 LUTs, 1,313 registers, setup +0.276 ns, hold +0.042 ns. Candidate:
5,644 LUTs, 1,998 registers, setup +0.232 ns, hold +0.010 ns. Both use four
BRAM tiles and eight DSPs. The candidate saves 1,606 LUTs per weighted-V
engine at a cost of 685 registers, but has no measured timing-margin gain.
Its remaining critical path is previous_delayed to sum_partial (FP32 addition).
This supports integration as an area-saving candidate, not a proven frequency
increase. Combined full-layer, fit, route and board gates remain required.
