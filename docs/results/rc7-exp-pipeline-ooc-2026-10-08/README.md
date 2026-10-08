# RC7 interleaved softmax pipeline OOC comparison

This archive records the first baseline/candidate OOC implementation attempt for the shared interleaved exponential pipeline. Both variants use top `softmax_row_engine`, part `xck26-sfvc784-2LV-c`, two Vivado threads, a 4.081632653 ns (245 MHz) clock, and provisional 0 ns min/max delays on every non-clock input and output, with XDC loaded before synthesis. The executed script was the immutable revision `3c044da`; its SHA256 `874450ad…bf8b58cd` matches both result JSON files. Source snapshots, constraints, logs, reports, and hashes are retained. Routed DCP files are not copied; their SHA256 values remain in each result JSON.

An earlier baseline startup (session 57895) failed while resolving the relative Tcl script path after changing directories; it stopped before synthesis or physical implementation. Its console, log, and journal are preserved under `startup-failure/`. The baseline retry (session 68892) and candidate run (session 95864) completed with exit status 0 and routed all nets.

## Results

| Measure | RC7 exp2 baseline | First pipeline candidate | Delta |
|---|---:|---:|---:|
| LUT | 5,699 | 6,006 | +307 |
| Registers | 4,551 | 5,867 | +1,316 |
| BRAM36 | 6 | 6 | 0 |
| DSP | 6 | 4 | −2 |
| Internal register setup slack | +0.374 ns | −2.125 ns | fails candidate gate |
| Internal register hold slack | +0.055 ns | +0.055 ns | — |
| Overall timing-summary WHS | −0.129 ns | −0.129 ns | boundary paths included |
| Pulse-width slack | +1.464 ns | +1.279 ns | — |

The candidate stays within the exploratory +2,000 LUT cap and adds no BRAM, but fails the nonnegative internal setup requirement. Its worst internal setup path starts at `exponentials/state_reg[6][2]/C`, traverses the shared-engine arbitration/mux logic, and ends at `exponentials/fused/split_product_reg[high_product]/DSP_M_DATA_INST/V[10]`. The data path is 6.186 ns against a 4.082 ns period, for −2.125 ns slack. The detailed path is retained in `candidate-reports/internal-reg-to-reg-setup.rpt`.

Both routed reports show all routable nets completed (baseline 9,093/9,093; candidate 10,275/10,275), zero routing errors, zero unconstrained internal endpoints, and zero input/output ports without delay. Internal register-to-register hold slack is +0.055 ns in both variants. The overall WHS of −0.129 ns comes from the complete timing summary including boundary paths under the provisional zero-delay I/O assumptions; it is not the internal hold result. These are OOC results, not integrated timing closure or board acceptance.

The baseline and candidate result JSON files retain full timing/resource/route metrics, source hashes, constraint hashes, script hash, and routed checkpoint hashes. Both source snapshots and XDC files were checked against the recorded digests. The output contains no DCP copy. `candidate-reports/tight_setup_hold_pins.txt` is a supplemental query captured during the candidate run, not a repair attempt. The separate two-stage issue repair is outside this first-candidate archive.

`SHA256SUMS` covers every archived file except itself.
