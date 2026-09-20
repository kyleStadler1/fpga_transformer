"""Plan read-only projection DDR measurements from the production ABI2 manifest."""
import argparse
import hashlib
import json
from pathlib import Path


def projection_cases(manifest, layers=None):
    if manifest['abi_version']!=2 or manifest['address_mode']!='relative_to_runtime_ddr_base':
        raise ValueError('Expected relative-address ABI2 manifest')
    count=manifest['config']['num_hidden_layers']
    selected=set(range(count)) if layers is None else set(layers)
    if not selected or any(x<0 or x>=count for x in selected):
        raise ValueError('Invalid layer selection')
    cases=[]
    for tensor in manifest['tensors']:
        if tensor['format']!='ternary_radix3_5_rowmajor': continue
        parts=tensor['name'].split('.')
        if parts[:2]!=['model','layers']: raise ValueError('Unexpected projection name')
        layer=int(parts[2])
        if layer not in selected: continue
        rows,columns=tensor['shape']
        stride=((columns+79)//80)*16
        offset=tensor['offset']
        if rows<=0 or columns<=0 or rows%4 or tensor['row_stride_bytes']!=stride:
            raise ValueError('Invalid projection row layout')
        if tensor['bytes']!=rows*stride or offset%16 or offset<0 or offset+tensor['bytes']>manifest['model_bytes']:
            raise ValueError('Projection range mismatch')
        for ports in (2,4):
            length=(rows//ports)*stride
            if not 0<length<=128*1024*1024: raise ValueError('Probe length unsupported')
            # Disabled ports duplicate port zero's valid range. Only primary_mask
            # represents the intended row partition; other host masks are diagnostics.
            offsets=[offset+p*length if p<ports else offset for p in range(4)]
            name=tensor['name'].replace('.','_')+f'-p{ports}'
            cases.append(dict(name=name,tensor=tensor['name'],layer=layer,
                primary_mask=(1<<ports)-1,parallel_ports=ports,bytes_per_port=length,
                offsets=offsets,total_weight_bytes=tensor['bytes'],tensor_sha256=tensor['sha256'],
                argv=['./ps/read_probe_bench',name+'.json',str(length),*[str(x) for x in offsets],'3']))
    if len(cases)!=len(selected)*7*2:
        raise ValueError('Expected seven projection matrices per selected layer')
    return cases


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('manifest',type=Path)
    parser.add_argument('--output',type=Path,required=True)
    parser.add_argument('--layers',type=int,nargs='+')
    args=parser.parse_args()
    raw=args.manifest.read_bytes();manifest=json.loads(raw)
    cases=projection_cases(manifest,args.layers)
    result=dict(scope='Planned contiguous projection-weight reads, not measured bandwidth; excludes LM-head column strides and KV access patterns',
                manifest_sha256=hashlib.sha256(raw).hexdigest(),image_sha256=manifest['image_sha256'],
                generator_sha256=hashlib.sha256(Path(__file__).read_bytes()).hexdigest(),
                projection_bytes=sum(c['total_weight_bytes'] for c in cases if c['parallel_ports']==4),cases=cases)
    args.output.parent.mkdir(parents=True,exist_ok=True)
    args.output.write_text(json.dumps(result,indent=2)+'\n')
    print(f'Prepared {len(cases)} cases; {result["projection_bytes"]} projection bytes per full selected-layer pass')

if __name__=='__main__': main()
