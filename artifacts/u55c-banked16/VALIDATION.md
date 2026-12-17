# U55C Banked16 verification

The EWS build packaged the 16-lane hardware from Kyle’s source commit `d3ec145ce5a59512c85f2f1996edb50845e45f55`. The build and simulation in `0840884` add routed bus-skew reporting and load-time checks for the simulation memory. The checked-in hardware wrapper selects two grouped attention heads, 16 matrix-vector lanes, shared quantization, LUT ternary multiplication, and a 4,096-token context.

The package exposes 18 128-bit AXI masters. Sixteen serve the matrix-vector and vocabulary-head lanes. The other two serve vector and attention operations. Lane 0 starts at address `0x60000000`, the start of HBM[3]. Each successive lane advances by `0x20000000`, one 512 MiB HBM bank. The first three banks contain shared data. The hardware port decode ranges include the shared banks and any intervening banks, while the lane address generators select the assigned weight bank.

## Full-model numerical check

XSim 2026.1 ran all 30 decoder layers three times, then completed a total of two vocabulary-head passes for the two-token generation request. Prompt `[128000, 9906]` produced `[11, 358]`. Each of the 16 lanes issued 156,660 read bursts targeting its own channel image. The test poisoned the contiguous projection weights and checked 4,925 memory samples before reset. It used the banked hardware's generated coefficient tables and LUT multiply setting. To fit the simulator, the channel window uses a 2 GiB base and 128 MiB stride. The hardware uses the 512 MiB stride above. The simulation measured 25,988,039 operation cycles including prompt processing. [Full log](reports/full-model.log) · [Result and source hashes](reports/full-model.json)

To repeat the check, prepare `build/model/model.bin`, its manifest, and the sixteen channel files, and generate the CPU reference at `build/reference/full_model/results.json`. Then run the following with NumPy installed and `VIVADO_BIN` set to the XSim binary directory.

```bash
python3 -m tools.sim_full_token --mvm-ports 16 --group-heads 2 --channel-images --prompt-len 2 --tokens 2
```

## Synthesis checks

The kernel's Vivado 2025.1 synthesis checkpoint contains 921 nonzero coefficient initialization blocks across eight quantizer block RAMs, plus 50 nonzero scale-table initialization blocks. An out-of-context netlist for the packaged RoPE module matched the RTL reading the original tables on 256 BF16 sine/cosine pairs covering all 64 dimensions at positions 0, 1, 255, and 4095. The integrated frequency ROM and the tested netlist had identical values for all 72 block-RAM initialization properties. [Synthesized RAM inventory](reports/kernel-init.log) · [RoPE simulation](reports/rope-verify.log)

## Hardware test

Physical-card correctness and throughput are pending. The [banked demo](https://github.com/kyleStadler1/fpga_transformer/tree/u55c-banked16-demo) includes the model splitter, memory readback, two known-answer requests, and matched 8- and 32-token context benchmarks.
