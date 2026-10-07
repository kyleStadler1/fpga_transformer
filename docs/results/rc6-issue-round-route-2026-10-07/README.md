# Issue-round 250 MHz final implementation receipt

The integrated route and bitstream generation completed. The final canonical
`system_wrapper` report is `Physopt postRoute`; the strict timing gate failed
with exit 1. At 250 MHz, WNS is -1.102 ns, TNS -9,668.896 ns with 31,772
failing setup endpoints, WHS is +0.001 ns, and WPWS is +0.500 ns. Setup misses
the explicit -0.20 ns allowance by 0.902 ns. The candidate is not approved for
deployment. No board run or performance gain is claimed.

The post-route utilization report lists 95,812 LUTs, 81,899 FFs, 136 BRAM
tiles, and 624 DSPs. The worst path is attention
`FSM_sequential_state_reg[3]` to attention reader `busy_reg/D`, with 4.780 ns
data delay: 1.467 ns logic and 3.313 ns routing (69.311%), across 11 levels
(four CARRY8, one LUT4, one LUT5, five LUT6).

`build-inputs.json` is the implementation input manifest. The next candidate
is `performance-rc6-flow-control`; its core synthesis passed at 91,641 LUTs,
72,863 FFs, 136 BRAM, 624 DSPs, while full synthesis was still running at
capture. RC5 remains the accepted rollback.

SHA-256:

- Final post-route timing summary: `bf2df4578c4f4b02b0702d4b5a719c9ddcee9b412d9476cca4f5cfee51c62fa2`
- Post-route utilization: `e7fa6bd5f847ee0b5266c0d199f94e3963ea2ca414f0cdfd556f3c430eef2921`
- Build input manifest: `716c293a412a4ebc1e78665ad67cd5d16bebb39664b3cea93a0766725036f84c`
