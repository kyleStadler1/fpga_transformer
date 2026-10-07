# BF16 multiply 250 MHz implementation receipt

The integrated implementation completed routing, post-route physical
optimization, and bitstream generation. The canonical `system_wrapper`
summary is `Physopt postRoute` at 250 MHz. Final WNS is -1.440 ns, TNS
-15,344.690 ns with 43,272 failing setup endpoints; WHS is +0.010 ns and WPWS
is +0.500 ns. Setup misses the documented -0.20 ns allowance by 1.240 ns.
The strict build timing gate failed with exit 1 because setup slack is
negative. A generated bitstream does not override that failed gate; this
candidate is not approved for deployment. No board run or performance gain is
claimed.

The post-route utilization report lists 99,807 LUTs, 81,383 FFs, 136 BRAM
tiles, and 624 DSPs. The critical path endpoint is the layer attention FSM
clock-enable, from `workspace[15]` (per the final timing investigation).

`build-inputs.json` is included as the source provenance manifest. It matches
the manifest archived with the candidate core synthesis receipt.

SHA-256:

- Final post-route timing summary: `46e85819656aa6a6c5f08c200cda472ab9f39c889e082dcbef6e96a8819ffcee`
- Post-route utilization: `2efb9e7ee92ca3dbdce193251a4eb59dd5bd23aafdf86d368ff4f81de1d90cb1`
- Build input manifest: `968dff9b03fc5d278cbed6a0fcc66c18021289326cbd35035957e0f110c3bbd1`
