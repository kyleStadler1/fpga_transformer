"""Plan the actual full-vocabulary contiguous LM-head DDR partitions."""
import argparse
import hashlib
import json
from pathlib import Path


def head_cases(manifest):
    if manifest['abi_version'] != 2 or manifest['address_mode'] != 'relative_to_runtime_ddr_base':
        raise ValueError('Expected relative ABI2 manifest')
    tensor, = [t for t in manifest['tensors'] if t['name'] == 'model.embed_tokens.weight']
    rows, columns = tensor['shape']
    if tensor['format'] != 'bf16_le' or columns != 2560 or rows != 128256:
        raise ValueError('Expected production BF16 head shape')
    stride = columns * 2
    if tensor['bytes'] != rows * stride or tensor['offset'] % 16 or tensor['offset'] < 0 or tensor['offset'] + tensor['bytes'] > manifest['model_bytes']:
        raise ValueError('Invalid embedding extent')
    cases = []
    for ports in (2, 3, 4):
        # The production vocabulary divides exactly into eight-row groups
        # for each supported port count, matching the RTL partitioner.
        if rows % (8 * ports):
            raise ValueError('Probe requires equal production partitions')
        length = rows // ports * stride
        if length > 512 * 1024 * 1024:
            raise ValueError('Head partition exceeds host range')
        offsets = [tensor['offset'] + p * length if p < ports else tensor['offset'] for p in range(4)]
        name = f'lm_head_weight-p{ports}'
        cases.append(dict(name=name, tensor=tensor['name'], primary_mask=(1 << ports)-1,
                          parallel_ports=ports, bytes_per_port=length, offsets=offsets,
                          total_weight_bytes=tensor['bytes'], tensor_sha256=tensor['sha256'],
                          argv=['./ps/read_probe_bench', name+'.json', str(length),
                                *map(str, offsets), '3']))
    return cases


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('manifest', type=Path)
    parser.add_argument('--output', type=Path, required=True)
    args = parser.parse_args()
    raw = args.manifest.read_bytes()
    manifest = json.loads(raw)
    cases = head_cases(manifest)
    result = dict(workload='lm_head_weights',
                  scope='Contiguous production head weight partitions; excludes hidden-vector reads, compute backpressure and KV',
                  manifest_sha256=hashlib.sha256(raw).hexdigest(), image_sha256=manifest['image_sha256'],
                  generator_sha256=hashlib.sha256(Path(__file__).read_bytes()).hexdigest(),
                  weight_bytes=cases[0]['total_weight_bytes'], cases=cases)
    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_text(json.dumps(result, indent=2)+'\n')
    print(f'Prepared {len(cases)} head partitions; {result["weight_bytes"]} bytes per head pass')


if __name__ == '__main__':
    main()
