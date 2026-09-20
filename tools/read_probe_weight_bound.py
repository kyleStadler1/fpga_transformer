"""Combine validated projection and head reads into a weight-only reference."""
import argparse
import json
from pathlib import Path

from tools.read_probe_summary import summarize, sha
from tools.read_probe_cases import projection_cases
from tools.read_probe_head_cases import head_cases


def weight_bound(model_manifest, projection_plan, projection_directory, head_plan, head_directory,
                 projection_ports, head_ports, projection_burst=16, head_burst=16):
    projection = json.loads(projection_plan.read_text())
    head = json.loads(head_plan.read_text())
    if projection.get('workload', 'projection_weights') != 'projection_weights' or head.get('workload') != 'lm_head_weights':
        raise ValueError('Expected projection and head workloads')
    for key in ('manifest_sha256', 'image_sha256'):
        if projection[key] != head[key]:
            raise ValueError('Model differs between measured workloads')
    manifest=json.loads(model_manifest.read_text())
    if sha(model_manifest)!=projection['manifest_sha256'] or manifest['image_sha256']!=projection['image_sha256']:
        raise ValueError('Production model provenance mismatch')
    if projection['cases']!=projection_cases(manifest) or head['cases']!=head_cases(manifest):
        raise ValueError('Expected complete production projection and head partitions')
    p = summarize(projection_plan, projection_directory, projection_burst)
    h = summarize(head_plan, head_directory, head_burst)
    if projection_ports not in (2, 4) or head_ports not in (2, 3, 4):
        raise ValueError('Unsupported weight port configuration')
    pg, hg = p['groups'][str(projection_ports)], h['groups'][str(head_ports)]
    pt = pg['measured_read_seconds_per_selected_layer_pass']
    ht = hg['measured_read_seconds_per_selected_layer_pass']
    interface_time = pg['weight_bytes']/pg['interface_bytes_per_second'] + hg['weight_bytes']/hg['interface_bytes_per_second']
    return dict(
        scope='Sequential projection and vocabulary weight reads only; measured always-ready probe reference, '
              'not achieved chatbot tok/s or a complete DDR-only bound. Excludes KV, scales, norms, '
              'hidden/activation traffic, compute, dependencies and host overhead. TTFT assumes current '
              'token-major prefill; it is not a bound for weight-reusing tiled prefill.',
        clock_hz=100000000, projection_ports=projection_ports, head_ports=head_ports,
        projection_burst_beats=projection_burst, head_burst_beats=head_burst,
        projection_weight_bytes=pg['weight_bytes'], head_weight_bytes=hg['weight_bytes'],
        measured_projection_read_seconds=pt, measured_head_read_seconds=ht,
        weight_only_practical_seconds_per_token=pt+ht,
        weight_only_practical_tokens_per_second=1/(pt+ht),
        weight_only_interface_seconds_per_token=interface_time,
        weight_only_interface_tokens_per_second=1/interface_time,
        token_major_prefill=[dict(context=n, weight_read_reference_seconds=n*pt+ht)
                            for n in (8, 32, 128, 512, 1024)],
        evidence=dict(model_manifest_sha256=projection['manifest_sha256'],
                      model_image_sha256=projection['image_sha256'],
                      projection_plan_sha256=p['plan_sha256'], projection_session_sha256=p['session_sha256'],
                      head_plan_sha256=h['plan_sha256'], head_session_sha256=h['session_sha256'],
                      analysis_sha256=sha(Path(__file__)),
                      summary_analysis_sha256=sha(Path(__file__).with_name('read_probe_summary.py'))))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    for name in ('model_manifest', 'projection_plan', 'projection_directory', 'head_plan', 'head_directory'):
        parser.add_argument(name, type=Path)
    parser.add_argument('--projection-ports', type=int, choices=(2, 4), required=True)
    parser.add_argument('--head-ports', type=int, choices=(2, 3, 4), required=True)
    parser.add_argument('--projection-burst', type=int, choices=(16, 64), default=16)
    parser.add_argument('--head-burst', type=int, choices=(16, 64), default=16)
    parser.add_argument('--output', type=Path, required=True)
    args = vars(parser.parse_args()); output = args.pop('output')
    result = weight_bound(**args)
    output.write_text(json.dumps(result, indent=2)+'\n')
    print(json.dumps(result, indent=2))


if __name__ == '__main__':
    main()
