# Eight-dimension weighted-V experiment

Branch `performance-attention-eight` widens independent weighted-V dimensions
from four to eight per issue. Each dimension preserves the original reversed
adjacent-pair accumulation and 512-token block merge order. Input/output AXI
stream widths remain 128 bits. Four and eight banks are parameterized; this
experimental branch defaults to eight and is not deployed.

Both settings pass the same 380 complete attention-head commands, 22,658
probabilities and 48,640 exact output elements, including captured checkpoint
regressions, nonfinite values, stream markers, backpressure and reset. Their
generated fixture manifests are byte-identical. Weighted-V issue cycles halve.

| Tokens | Causal position | Four-lane head cycles | Eight-lane head cycles | Speed ratio |
| --- | ---: | ---: | ---: | ---: |
| 4096 | 4095 | 1,137,868 | 1,074,866 | 1.059 |
| 4096 | 0 | 921,039 | 858,159 | 1.073 |

These are complete single-head simulations with the same seeded stream driver,
not physical DDR or chatbot measurements. QK, softmax and loading remain
unchanged; halving one issue count does not halve the whole head latency.

Out-of-context synthesis estimates 14,722 LUTs, 1,544 registers, eight BRAM
tiles and 16 DSPs. Estimated setup slack at 100 MHz is **-0.155 ns**, a timing
failure estimate despite the generic probe script's `PROBE PASS` completion
message. The prior four-lane estimate was 7,465 LUTs, 967 registers, four BRAM
tiles and eight DSPs. Neither estimate proves routed full-design timing.

Decision: retain this experiment separately while fixing the dual-matvec
candidate's timing. The extra approximately 7,257 LUTs would leave little room
in a design already using 87.9% of LUTs at placement, for only a 6–7% simulated
gain on these long heads. Revisit after reducing arithmetic/resource cost or
combining grouped-query KV reuse and wider QK. This result does not justify a
physical speedup claim or conclude that every eight-lane implementation is poor.

```bash
.venv/bin/python -m tools.sim_attention_head --weighted-dimensions 4 --output build/attention-four
.venv/bin/python -m tools.sim_attention_head --weighted-dimensions 8 --output build/attention-eight
PROBE_THREADS=2 /tools/Xilinx/2025.2/Vivado/bin/vivado -mode batch \
  -source scripts/probe_synth.tcl -tclargs attention_weighted_v \
  bitnet_float_pkg.sv bitnet_fp32_pkg.sv attention_weighted_v.sv
```

[Raw simulation, comparison and synthesis evidence](results/weighted-v-eight-2026-09-20/).
