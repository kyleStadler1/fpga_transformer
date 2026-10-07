# Merged-head 250 MHz route stop receipt

The `performance-rc6-head-merged` implementation was deliberately stopped by
SIGTERM during Phase 5.2, after Phase 5.1 reported intermediate timing of WNS
-1.799 ns, TNS -22,028.141 ns, and WHS -0.065 ns. The route process exited 1
because it was terminated. These are intermediate routing estimates, not final
routed timing, timing closure, or a deployment result. No bitstream export,
board run, or performance gain is claimed. The next full-synthesis candidate is
`performance-rc6-bf16-mul`, which includes the exact BF16 multiply repair.

The placed utilization snapshot reports 100,681 LUTs, 81,747 FFs, 136 BRAM
tiles, and 646 DSPs. It is a placed snapshot, not post-route utilization.

The separate fully placed timing probe is labeled as a placed-stage diagnostic,
not routed timing. Its worst path is `values/word_reg[12]` to
`values/bank[0].product_round_reg[significand][37]`, with -1.230 ns slack,
5.156 ns data delay, and 11 logic levels including two cascaded DSP48E2
multiplier/ALU stages.

The route log excerpt captures the Phase 5.1 estimate and deliberate stop. The
source state was `20a7eab7e1957127cc830e329130f229a470b54f`; its build input
manifest is archived in the sibling `rc6-head-merged-synthesis-2026-10-07`
receipt (SHA-256 `38bd6b2779a100c5ac62aba8302a20b17297f5977cad5360d27cc3a7865ba7b7`).

SHA-256:

- Placed utilization: `1afdfb8bd1ccee404338195095de48c9a7bffed1247ee4b7a786d7f2562a42df`
- Placed-stage critical path probe: `602e3c0e9a4c7f2a9445baf3ef6ca507f5538ba0a9b719301a93336d47507e50`
- Route log excerpt: `1e3e16c9d8ba2daf494b39fe2194f27f1c351b5268d1d2c3a5e9949cdaaaed7d`
