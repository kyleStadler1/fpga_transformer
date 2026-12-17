# BitNet Banked16 on Alveo U55C

The hardware image contains the user-managed `bitnet_u55c` kernel. Vitis requested 200 MHz and recorded 193.7 MHz achieved. The XRT DATA clock field is 193 MHz. The read-only clock register at `0x00c` reports the original 200 MHz design setting. The sixteen matrix-vector and vocabulary-head lanes have separate weight images in HBM banks 3 through 18. Shared model data, KV cache, and scratch use banks 0 through 2. Two additional AXI masters serve vector and attention operations. The generation controller has a 4,096-token context shared by the prompt and generated tokens.

## Image and validation status

The image is included at `artifacts/u55c-banked16/bitnet_u55c.xclbin`. Verify it before transferring it to the card host.

```bash
(cd artifacts/u55c-banked16 && sha256sum -c bitnet_u55c.xclbin.sha256)
```

Its SHA-256 is `ae25284ba15dca7ababbe9cc646a0647cdf857006f2783c1899326479078b88a`. Full-model simulation matched the two expected token IDs. Physical-card correctness and the 8- and 32-token throughput measurements are pending. [Build and validation record](artifacts/u55c-banked16/VALIDATION.md)

## Prepare the model

Use x86-64 Linux and Python 3.10, 3.11, or 3.12. From this checkout, run the following command to download the pinned model, pack it, split the weights, verify reconstructed tensors against the packed model, and check the sixteen channel digests.

```bash
bash prepare-model.sh banked
```

If you already have the verified ABI 2 `model.bin`, use its absolute path for both preparation and execution. This skips the checkpoint download. Channel files are written under `build/model` by default. Set `BITNET_MODEL_DIR` to use a different channel directory.

```bash
export BITNET_MODEL=/absolute/path/to/model.bin
bash prepare-model.sh banked
```

## Run on the card host

Use a free U55C with the `xilinx_u55c_gen3x16_xdma_3_202210_1` shell, the host’s XRT installation with development headers, and a C++17 compiler. The default PCIe user-function address for hft03 is `0000:83:00.1`. Set `BITNET_BDF` for another card and `XILINX_XRT` for an alternative XRT installation.

```bash
bash demo.sh probe
bash demo.sh banked
bash demo.sh bench
```

The runner checks the image digest, shell interface UUID, kernel ID, clock register, model ABI, and count of 18 monitored AXI ports. Before inference it obtains each physical memory group from the loaded image, checks every buffer’s device address, uploads the model and lane images, and verifies readback. The smoke tests reset the context between requests and check for token `11` from BOS and tokens `11, 358` from the two-token prompt.

The benchmark repeats the published 8-token and 32-token context workloads twice. It checks every generated ID and reports FPGA cycles, FPGA execution seconds calculated from the cycle count and the image’s 193 MHz DATA clock, host elapsed seconds, and mean decode tokens per second. Model upload and prefill are timed separately. Board results require running on a physical card.

## Rebuild

The packaged source and reports are pinned to [source commit eadaf83](https://github.com/kyleStadler1/fpga_transformer/tree/eadaf8390ae2c7e3427657669791535eda98fe98). This demo branch includes that commit and the host and model-preparation scripts. The host starts from Kyle’s four-lane demo register protocol and adds individual HBM bank allocations for this image.

From the source branch, load the EWS `xilinx/2025.1` module, source its Vivado and Vitis settings, and set `PLATFORM` to the absolute path of the U55C development `.xpfm`. Run `bash boards/u55c/vitis/link_banked.sh image`. The script prints the run directory and records the image, reports, and checksum. The image checker validates the physical bank ranges and shell interface. [Source branch](https://github.com/kyleStadler1/fpga_transformer/tree/u55c-banked16)
