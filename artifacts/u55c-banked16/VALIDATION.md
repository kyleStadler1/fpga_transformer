# U55C Banked16 verification

The EWS build packaged the 16-lane hardware from Kyle’s source commit `d3ec145ce5a59512c85f2f1996edb50845e45f55`. The build and simulation in `0840884` add routed bus-skew reporting and load-time checks for the simulation memory. The checked-in hardware wrapper selects two grouped attention heads, 16 matrix-vector lanes, shared quantization, LUT ternary multiplication, and a 4,096-token context.

The package exposes 18 128-bit AXI masters. Sixteen serve the matrix-vector and vocabulary-head lanes. The other two serve vector and attention operations. Lane 0 starts at address `0x60000000`, the start of HBM[3]. Each successive lane advances by `0x20000000`, one 512 MiB HBM bank. The first three banks contain shared data. The hardware port decode ranges include the shared banks and any intervening banks, while the lane address generators select the assigned weight bank.

## Linked hardware image

`bitnet_u55c.xclbin` is a 53,451,320-byte hardware image for `xilinx_u55c_gen3x16_xdma_3_202210_1`. Its SHA-256 is `ae25284ba15dca7ababbe9cc646a0647cdf857006f2783c1899326479078b88a`. The EWS linker wrote the image to the following location.

```text
/home/pratyay2/fpga_bitnet_u55c/build/kyle-banked16.yFldPQ/source/build/u55c-vitis/run.zVvpzx/bitnet_u55c.xclbin
```

XRT identifies the user-managed compute unit as `bitnet_u55c:bitnet_u55c_1` at `0x800000`, with shell interface UUID `b7ac1abe-1e3e-1cb6-86d5-a81232452676`. Embedded kernel metadata confirms all 18 AXI masters are 128 bits wide. Connectivity records map shared operands to HBM banks 0–2 and give lane `i` access through bank `i + 3`. The C++ host's bank lookup on the published image resolved all 19 physical XRT groups with their expected base addresses and capacities. [XRT image information](reports/xclbin-info.log) · [Verified connectivity](reports/banked-metadata.json) · [Raw XRT sections](reports/metadata) · [Host group lookup](reports/demo-groups.log)

### Timing and packaged clocks

The initial 200 MHz request missed setup only on `clk_kernel_00_unbuffered_net`. Vitis automatically selected 193.7 MHz. The scalable-clock metadata records that achieved frequency, and the integer XRT DATA clock field records 193 MHz. The nominal register in the kernel remains 200,000,000 Hz. The host reads DATA_CLK from the image for its cycle-to-seconds conversion. Physical clock and throughput measurements are pending.

The original EWS verification script rejected the 200 MHz report after `v++` produced the file. The revised verification flow opens the **same fully routed checkpoint** at the frequencies in the image and runs Vivado timing and bus-skew analysis at each clock. It preserves the shell clocks and routing. Setup, hold and pulse-width totals below are for the entire routed design.

| Clock checked | WNS (ns) | TNS (ns) | WHS (ns) | THS (ns) | Failing setup / hold / pulse-width endpoints |
|---|---:|---:|---:|---:|---|
| 200 MHz requested | −0.162 | −208.879 | +0.001 | 0.000 | 3,487 / 0 / 0 |
| 193.7 MHz achieved | +0.001 | 0.000 | +0.001 | 0.000 | 0 / 0 / 0 |
| 193 MHz XRT DATA clock | +0.003 | 0.000 | +0.001 | 0.000 | 0 / 0 / 0 |

Vivado fully routed all 821,387 routable nets. The bus-skew report lists 296 constraints. It measured 295, with a minimum slack of +0.962 ns. One shell frequency-counter constraint has a single endpoint and therefore no pair to compare. The timing summary reports zero unclocked or unconstrained internal endpoints. It also lists seven shell input ports and three output ports without external I/O delays. [200 MHz report](reports/200MHz/timing-routed.rpt.gz) · [193.7 MHz report](reports/193.7MHz/timing-routed.rpt.gz) · [193 MHz report](reports/193MHz/timing-routed.rpt.gz) · [Bus skew at 193.7 MHz](reports/193.7MHz/final-bus-skew.rpt.gz) · [Bus skew at 193 MHz](reports/193MHz/final-bus-skew.rpt.gz) · [Routing status](reports/193.7MHz/route-status.rpt)

### Routed resources

| Scope | LUTs | FFs or registers | BRAM tiles | URAM | DSPs |
|---|---:|---:|---:|---:|---:|
| Whole device, including shell | 426,690 | 453,971 FFs | 624.5 | 0 | 311 |
| Kernel, Vitis user-budget accounting | 254,876 | 215,298 registers | 424 | 0 | 307 |

The whole-device report lists four additional registers used as AND/OR logic. The Vitis kernel report uses register totals and whole BRAM units. [Full utilization](reports/full_util_routed.rpt) · [Kernel utilization](reports/kernel_util_routed.rpt)

## Full-model numerical check

XSim 2026.1 processed three positions through all 30 decoder layers and completed two vocabulary-head passes for the two-token generation request. Prompt `[128000, 9906]` produced `[11, 358]`. Each of the 16 lanes issued 156,660 read bursts targeting its own channel image. The test poisoned the contiguous projection weights and checked 4,925 memory samples before reset. It used the banked hardware's generated coefficient tables and LUT multiply setting. To fit the simulator, the channel window uses a 2 GiB base and 128 MiB stride. The hardware uses the 512 MiB stride above. The simulation measured 25,988,039 operation cycles including prompt processing. [Full log](reports/full-model.log) · [Result and source hashes](reports/full-model.json)

To repeat the check, prepare `build/model/model.bin`, its manifest, and the sixteen channel files, and generate the CPU reference at `build/reference/full_model/results.json`. Then run the following with NumPy installed and `VIVADO_BIN` set to the XSim binary directory.

```bash
python3 -m tools.sim_full_token --mvm-ports 16 --group-heads 2 --channel-images --prompt-len 2 --tokens 2
```

## Synthesis checks

The kernel's Vivado 2025.1 synthesis checkpoint contains 921 nonzero coefficient initialization blocks across eight quantizer block RAMs, plus 50 nonzero scale-table initialization blocks. An out-of-context netlist for the packaged RoPE module matched the RTL reading the original tables on 256 BF16 sine/cosine pairs covering all 64 dimensions at positions 0, 1, 255, and 4095. The integrated frequency ROM and the tested netlist had identical values for all 72 block-RAM initialization properties. [Synthesized RAM inventory](reports/kernel-init.log) · [RoPE simulation](reports/rope-verify.log)

## Rebuild on EWS

Use the Banked16 source branch and the U55C development platform. The following commands link the same kernel object that passed the ROM and simulation checks. Set `PLATFORM` to the installed development platform file.

```bash
git clone --single-branch --branch u55c-banked16 https://github.com/kyleStadler1/fpga_transformer.git
cd fpga_transformer
module load xilinx/2025.1
source /software/xilinx-2025.1/2025.1/Vivado/settings64.sh
source /software/xilinx-2025.1/2025.1/Vitis/settings64.sh
export PLATFORM=/absolute/path/to/xilinx_u55c_gen3x16_xdma_3_202210_1.xpfm
platforminfo -p "$PLATFORM"
(cd artifacts/u55c-banked16 && sha256sum -c bitnet_u55c.xo.sha256)
bash boards/u55c/vitis/link_banked.sh link artifacts/u55c-banked16/bitnet_u55c.xo
```

To regenerate the kernel object from the checked-in RTL and perform the full link in one invocation, run `bash boards/u55c/vitis/link_banked.sh image`. Both modes create a fresh directory under `build/u55c-vitis` and print its path.

## Hardware test

Physical-card correctness and throughput are pending. The [banked demo](https://github.com/kyleStadler1/fpga_transformer/tree/u55c-banked16-demo) includes the model splitter, memory readback, two known-answer requests, and matched 8- and 32-token context benchmarks.
