#!/usr/bin/env bash
set -euo pipefail
cd -- "$(dirname -- "${BASH_SOURCE[0]}")"
mode=${1:-banked}
[[ $# -le 1 && ( $mode == banked || $mode == bench || $mode == probe ) ]] || {
    echo 'Usage: bash demo.sh [banked|bench|probe]' >&2; exit 2;
}
xrt_dir=${XILINX_XRT:-/opt/xilinx/xrt}
bdf=${BITNET_BDF:-0000:83:00.1}
model_dir=${BITNET_MODEL_DIR:-build/model}
model=${BITNET_MODEL:-$model_dir/model.bin}
image=artifacts/u55c-banked16/bitnet_u55c.xclbin
(cd "$(dirname "$image")" && sha256sum -c bitnet_u55c.xclbin.sha256)
if [[ $mode != probe ]]; then
    printf '%s  %s\n' 757310a0169c55a4c42ab3ba96cb7a098cb6be8e4afc6df25d92c39057a6008e "$model" | sha256sum -c
    receipt="$PWD/model/u55c-banked16.sha256"
    (cd "$model_dir" && sha256sum -c "$receipt")
fi
if ! grep -Fxiq b7ac1abe1e3e1cb686d5a81232452676 "/sys/bus/pci/devices/$bdf/interface_uuids"; then
    echo "Expected U55C shell interface on $bdf" >&2; exit 1
fi
export LD_LIBRARY_PATH="$xrt_dir/lib${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
mkdir -p build/banked-demo
work=$(mktemp -d build/banked-demo/host.XXXXXX)
trap 'rm -f -- "$work/runner"; rmdir -- "$work"' EXIT
g++ -std=c++17 -O2 -Wall -Wextra -isystem "$xrt_dir/include" -L "$xrt_dir/lib" \
    tools/u55c_banked_demo.cpp -o "$work/runner" -lxrt_coreutil -pthread
"$work/runner" "$bdf" "$image" "$mode" "$model" "$model_dir"
