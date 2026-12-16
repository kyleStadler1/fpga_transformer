# BitNet demo on hft03

Clone the public demo branch over HTTPS from the Guacamole terminal on `hft03`. The script selects `0000:83:00.1`, the U55C user function on that machine.

```bash
git clone -b u55c-demo https://github.com/kyleStadler1/fpga_transformer.git u55c-demo
cd u55c-demo
```

Without GitHub access from the lab host, transfer `demo.sh` into an empty directory on `hft03` and run the same commands from there. The script works as a standalone file and fetches the hardware image by HTTPS.

## First card test

Confirm your group has the card before running the probe. The probe loads the user image through XRT.

```bash
source /opt/xilinx/xrt/setup.sh
bash demo.sh probe
```

Expect `PROBE PASS`, with `ID=0x424e5431`, model ABI `2`, and two different tick values. The script checks the live shell interface UUID, downloads Pratyay's pinned timing-closed 200 MHz image if needed, and checks its SHA-256. Then it compiles a small C++17 host using the installed XRT headers and library, loads the `.xclbin`, and reads the user-managed BitNet compute unit. It exits after the register check in `probe` mode. The lab host needs `g++` and the XRT development files. If the lab blocks the HTTPS download, place the pinned image at `build/hft03-demo/bitnet.xclbin` using the lab's approved transfer path. [Pinned image](https://raw.githubusercontent.com/pratyaygopal/bitnet-u55c/b876073098767df3c9617dd396f2add4a6788ad4/artifacts/u55c/bitnet.xclbin)

## Run the demo

Prepare the model directly on `hft03`. The script downloads the pinned public checkpoint and NumPy over HTTPS, packs the ABI 2 model with the repo's packer, and verifies the output checksum. It works with the lab's Python 3.10 and uses the clone's local cache. Allow about 3 GB of free space for the checkpoint, model, and dependencies.

```bash
bash prepare-model.sh
bash demo.sh
```

`Ready: build/model/model.bin` confirms that the 1,076,318,208-byte model matches SHA-256 `757310a0169c55a4c42ab3ba96cb7a098cb6be8e4afc6df25d92c39057a6008e`. If you already have this file, place it at `build/model/model.bin` using the lab's approved transfer option. If the model is already on `hft03` at another path, set `BITNET_MODEL` to that file when running `demo.sh`. Keep the model out of Git.

The default run checks both file hashes, loads and probes the kernel, allocates the shared HBM group at device address zero, and uploads the model while reserving space for KV cache and scratch. It verifies the model by reading it back over PCIe. It then clears context, sends the prompt token IDs, sets a limit and reads the FPGA's output FIFO. The script compares the returned tokens, positions, and completion status with the reference, then clears context at the end.

| Input tokens | FPGA output expected |
| --- | --- |
| `128000` (BOS) | `11` and `BOS smoke PASS` |
| `128000 9906` (BOS + `Hello`) | `11`, `358` and `Hello demo PASS` |

Keep the terminal output for the presentation. It includes the tokens read from the hardware, stop reason, and FPGA cycle count. The fixed prompts exercise live inference and token feedback. The demo displays token IDs.

If the run completes with a token mismatch, keep the decoder and vocabulary-head summaries and the three BF16 scratch fingerprints. For the BOS smoke test the pinned reference has head token `11`, logit `0x4130`, and `128256` rows. The expected FNV-1a values are `b7c3e91b698483c0` for decoder ping after layer 29, `0d3d6fdc77581822` for pong after layer 28, and `f26e5521d14dd18c` for the final normalized hidden vector. Compare these values before changing the image or model.
