# RC6 post-place clock-path diagnosis

Vivado 2025.2 reported the 20 worst setup endpoints from
`system_wrapper_physopt.dcp` on `xck26-sfvc784-2LV-c`. All 20 are bit slices
of the same QK BF16-dot through constant FP32-scale datapath across two
cascaded DSPs. The worst path has -0.136 ns slack at the 5 ns (200 MHz)
constraint and 4.938 ns data-path delay; 3.098 ns (62.7%) is logic delay.

This report is from **Physopt postPlace only**. It is not the final route,
final routed timing, or timing closure. The implementation continues through
the separate route flow; this intermediate report does not predict its result.

The path motivates an isolated exact pipeline specialization for the constant
scale operation. This is a design direction only; no specialization result is
included here.

The archived report and Tcl hashes are `critical.rpt`
`7d0f6d1109522b8cf02f9241c0cfdaa88dd7969dfe288e32f687117de100c526` and
`run.tcl` `05b40560fbd1b271f89e9548365cca09b52bdeb06d0ee01fa78e49c4ec5c1ae5`.
The build input manifest used for source provenance is
`../rc6-bank-valid-2026-10-07/synthesis-inputs.json`, SHA-256
`b148a7b3f6ea5b2d5fd8eb753f9d9576b84bd2461cd8286b6bbc044452c08822`.
