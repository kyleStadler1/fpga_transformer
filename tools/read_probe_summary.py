"""Validate a completed probe session and aggregate intended projection masks."""
import argparse
import hashlib
import json
import math
from pathlib import Path


def sha(p): return hashlib.sha256(p.read_bytes()).hexdigest()
def summarize(plan_path, directory, burst_beats=16, outstanding=8):
    plan=json.loads(plan_path.read_text());session=json.loads((directory/'session.json').read_text())
    if not session['passed'] or not session['restored'] or session['plan_sha256']!=sha(plan_path):
        raise ValueError('Incomplete, unrestored or mismatched session')
    expected={c['name']:c for c in plan['cases']}
    workload=plan.get('workload','projection_weights')
    if workload not in ('projection_weights','lm_head_weights'): raise ValueError('Unknown workload')
    ports_set={c['parallel_ports'] for c in plan['cases']}
    if not ports_set or not ports_set<={2,3,4}: raise ValueError('Unsupported port count')
    seen=set();groups={p:[] for p in sorted(ports_set)};trials=0
    for case in session['cases']:
        name=case['name']
        if name in seen or name not in expected: raise ValueError('Duplicate or unknown case')
        seen.add(name);spec=expected[name];path=directory/(name+'.json')
        if sha(path)!=case['sha256']: raise ValueError('Result hash mismatch')
        data=json.loads(path.read_text())
        if not data['passed'] or data['offsets']!=spec['offsets'] or data['bytes_per_port']!=spec['bytes_per_port']:
            raise ValueError('Case layout mismatch')
        if case['primary_mask']!=spec['primary_mask']: raise ValueError('Wrong primary mask')
        hz=data['clock_hz'];observed=data['observed_clock_hz']
        if hz!=100000000 or not .98*hz<observed<1.02*hz: raise ValueError('Clock mismatch')
        if data['outstanding']!=outstanding or data['burst_beats']!=burst_beats: raise ValueError('Different reader configuration')
        records=data['records'];keys={(r['mask'],r['repeat']) for r in records}
        if len(keys)!=len(records) or keys!={(m,r) for m in range(1,16) for r in range(3)}:
            raise ValueError('Missing or duplicate trials')
        checksums={};selected=[]
        for r in records:
            mask=r['mask'];length=spec['bytes_per_port'];useful=length*mask.bit_count()
            if r['cycles']<=0 or r['useful_bytes']!=useful or len(r['ports'])!=4:
                raise ValueError('Invalid cycle/byte/port count')
            rate=useful*hz/r['cycles']
            if not math.isclose(rate,r['bytes_per_second'],rel_tol=1e-10): raise ValueError('Rate mismatch')
            for p,port in enumerate(r['ports']):
                active=bool(mask&(1<<p))
                if port['beats']!=(length//16 if active else 0) or port['data_stalls']!=0:
                    raise ValueError('Beat count or sink stall mismatch')
                if active:
                    if not 0<port['cycles']<=r['cycles']: raise ValueError('Port cycle mismatch')
                    if checksums.setdefault(p,port['checksum'])!=port['checksum']: raise ValueError('Checksum changed')
                elif any(port[k] for k in ['cycles','address_stalls','memory_wait']) or any(port['checksum']):
                    raise ValueError('Inactive port traffic')
            if mask==spec['primary_mask']:selected.append(r)
        trials+=len(records)
        if len(selected)!=3 or any(r['useful_bytes']!=spec['total_weight_bytes'] for r in selected):
            raise ValueError('Primary partition coverage mismatch')
        seconds=sum(r['cycles']/hz for r in selected)/3
        groups[spec['parallel_ports']].append(dict(name=name,bytes=spec['total_weight_bytes'],seconds=seconds,
            bytes_per_second=spec['total_weight_bytes']/seconds))
    if seen!=set(expected): raise ValueError('Incomplete plan coverage')
    results={}
    for ports,rows in groups.items():
        total=sum(r['bytes'] for r in rows);seconds=sum(r['seconds'] for r in rows)
        if total!=plan.get('weight_bytes',plan.get('projection_bytes')): raise ValueError('Total projection coverage mismatch')
        bandwidth=total/seconds
        results[str(ports)]=dict(cases=len(rows),weight_bytes=total,
            measured_read_seconds_per_selected_layer_pass=seconds,
            weighted_bytes_per_second=bandwidth,interface_bytes_per_second=ports*16*100000000,
            interface_fraction=bandwidth/(ports*16*100000000),
            minimum_case_bytes_per_second=min(r['bytes_per_second'] for r in rows),
            maximum_case_bytes_per_second=max(r['bytes_per_second'] for r in rows))
    if workload=='projection_weights':
        for group in results.values(): group['projection_bytes']=group['weight_bytes']
    return dict(passed=True,scope=f'Measured contiguous {workload} reads at 100 MHz, {burst_beats}-beat bursts, {outstanding} outstanding; excludes other tensors, KV and compute; not whole-model tok/s',
        plan_sha256=sha(plan_path),session_sha256=sha(directory/'session.json'),
        cases=len(seen),trials=trials,groups=results)

def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('plan',type=Path);parser.add_argument('directory',type=Path)
    parser.add_argument('--burst-beats',type=int,default=16)
    parser.add_argument('--outstanding',type=int,default=8)
    parser.add_argument('--output',type=Path,required=True);args=parser.parse_args()
    result=summarize(args.plan,args.directory,args.burst_beats,args.outstanding)
    args.output.write_text(json.dumps(result,indent=2)+'\n');print(json.dumps(result['groups'],indent=2))
if __name__=='__main__':main()
