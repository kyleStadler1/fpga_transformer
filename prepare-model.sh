#!/usr/bin/env bash
set -euo pipefail

cd -- "$(dirname -- "${BASH_SOURCE[0]}")"
python=${BITNET_PYTHON:-python3}
model_dir=${BITNET_MODEL_DIR:-build/model}
model=${BITNET_MODEL:-$model_dir/model.bin}
[[ $# -eq 0 || ( $# -eq 1 && $1 == banked ) ]] || { echo 'Usage: bash prepare-model.sh [banked]' >&2; exit 2; }
cache_dir=.cache/model
model_sha=757310a0169c55a4c42ab3ba96cb7a098cb6be8e4afc6df25d92c39057a6008e

check_sha256() {
    printf '%s  %s\n' "$1" "$2" | sha256sum -c
}

mkdir -p -- build "$model_dir" "$cache_dir"
exec 9>build/prepare-model.lock
flock 9

receipt="$PWD/model/u55c-banked16.sha256"
if [[ -e $model ]]; then
    check_sha256 "$model_sha" "$model"
    if (cd "$model_dir" && sha256sum --check --status "$receipt" 2>/dev/null); then
        echo "Ready: $model and 16 verified channel images in $model_dir"
        exit 0
    fi
elif [[ -n ${BITNET_MODEL:-} ]]; then
    echo "Model not found: $model" >&2
    exit 1
fi

arch=$("$python" -c 'import platform; print(f"{platform.system()}-{platform.machine()}-{platform.python_version_tuple()[0]}.{platform.python_version_tuple()[1]}")')
wheel_path=
wheel_sha=
case "$arch" in
    Linux-x86_64-3.10)
        abi=cp310
        wheel_path=b4/63/3de6a34ad7ad6646ac7d2f55ebc6ad439dbbf9c4370017c50cf403fb19b5
        wheel_sha=fc7b73d02efb0e18c000e9ad8b83480dfcd5dfd11065997ed4c6747470ae8915
        ;;
    Linux-x86_64-3.11)
        abi=cp311
        wheel_path=b3/dd/2238b898e51bd6d389b7389ffb20d7f4c10066d80351187ec8e303a5a475
        wheel_sha=ba10f8411898fc418a521833e014a77d3ca01c15b0c6cdcce6a0d2897e6dbbdf
        ;;
    Linux-x86_64-3.12)
        abi=cp312
        wheel_path=8c/3d/1e1db36cfd41f895d266b103df00ca5b3cbe965184df824dec5c08c6b803
        wheel_sha=fd83c01228a688733f1ded5201c678f0c53ecc1006ffbc404db9f7a899ac6249
        ;;
    *)
        echo "Use x86-64 Linux with Python 3.10, 3.11 or 3.12. Detected: $arch." >&2
        exit 1
        ;;
esac

work=$(mktemp -d "$cache_dir/prepare.XXXXXX")
trap 'rm -rf -- "$work"' EXIT

numpy_dir=$cache_dir/numpy-2.2.6-$abi
if [[ ! -d $numpy_dir ]]; then
    wheel=numpy-2.2.6-$abi-$abi-manylinux_2_17_x86_64.manylinux2014_x86_64.whl
    echo "Downloading NumPy for $abi."
    curl -fL --retry 3 --connect-timeout 15 "https://files.pythonhosted.org/packages/$wheel_path/$wheel" -o "$work/$wheel"
    check_sha256 "$wheel_sha" "$work/$wheel"
    "$python" -m zipfile -e "$work/$wheel" "$work/numpy"
    mv -- "$work/numpy" "$numpy_dir"
fi

if [[ ! -f $model ]]; then
    read -r checkpoint_sha checkpoint_url < <("$python" - <<'PY'
import json
from pathlib import Path

lock = json.loads(Path('model/source.lock.json').read_text())
entry = next(item for item in lock['files'] if item['name'] == 'model.safetensors')
url = f"https://huggingface.co/{lock['repository']}/resolve/{lock['revision']}/{entry['name']}?download=true"
print(entry['sha256'], url)
PY
    )

    checkpoint=${BITNET_CHECKPOINT:-$cache_dir/model.safetensors}
    if [[ -n ${BITNET_CHECKPOINT:-} ]]; then
        check_sha256 "$checkpoint_sha" "$checkpoint"
    elif ! [[ -f $checkpoint ]] || ! check_sha256 "$checkpoint_sha" "$checkpoint"; then
        echo 'Downloading the pinned BitNet checkpoint (about 1.18 GB).'
        curl -fL --retry 3 --connect-timeout 15 "$checkpoint_url" -o "$work/model.safetensors"
        check_sha256 "$checkpoint_sha" "$work/model.safetensors"
        mv -- "$work/model.safetensors" "$checkpoint"
    fi

    echo 'Packing the ABI 2 HBM model.'
    PYTHONPATH="$numpy_dir" "$python" -m tools.pack_model --abi-version 2 --source "$checkpoint" --output "$work/packed"
    check_sha256 "$model_sha" "$work/packed/model.bin"
    mv -- "$work/packed/model.bin" "$model_dir/model.bin"
fi

mkdir -p "$work/channels"
ln -s "$(realpath "$model")" "$work/channels/model.bin"
PYTHONPATH="$numpy_dir" "$python" - "$work/channels/manifest.json" "$model_sha" <<'PYMETA'
import json
from pathlib import Path
import sys
from tools.model_spec import layout

manifest = layout(abi_version=2)
manifest["image_sha256"] = sys.argv[2]
Path(sys.argv[1]).write_text(json.dumps(manifest))
PYMETA
PYTHONPATH="$numpy_dir" "$python" -m tools.pack_model --split-only --channels 16 --output "$work/channels"
(cd "$work/channels" && sha256sum -c "$receipt")
cmp <(tr -d '\r' < "$work/channels/bitnet_channel_pkg.sv") <(tr -d '\r' < rtl/bitnet_channel_pkg.sv)
mv -- "$work"/channels/channel*.bin "$work/channels/channels.json" "$model_dir/"
echo "Ready: $model and 16 verified channel images in $model_dir"
