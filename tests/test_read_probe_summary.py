import json
from pathlib import Path
import tempfile
import unittest
from tools.read_probe_summary import summarize,sha

class ProbeSummaryTests(unittest.TestCase):
    def setUp(self):
        self.tmp=tempfile.TemporaryDirectory();self.addCleanup(self.tmp.cleanup)
        self.root=Path(self.tmp.name);self.plan=self.root/'plan.json'
        self.session=dict(passed=True,restored=True,cases=[])
        cases=[]
        for tensor,total,cycles in [('a',64,12),('b',128,48)]:
            for ports in (2,4):
                length=total//ports;name=f'{tensor}-p{ports}';offsets=[p*length if p<ports else 0 for p in range(4)]
                case=dict(name=name,parallel_ports=ports,primary_mask=(1<<ports)-1,bytes_per_port=length,offsets=offsets,total_weight_bytes=total)
                cases.append(case);records=[]
                for mask in range(1,16):
                    for repeat in range(3):
                        data=[]
                        for p in range(4):
                            active=bool(mask&(1<<p))
                            data.append(dict(cycles=cycles-1 if active else 0,beats=length//16 if active else 0,
                                address_stalls=0,data_stalls=0,memory_wait=0,checksum=[1,2,3,4] if active else [0]*4))
                        useful=length*mask.bit_count()
                        records.append(dict(mask=mask,repeat=repeat,cycles=cycles,useful_bytes=useful,bytes_per_second=useful*100000000/cycles,ports=data))
                path=self.root/(name+'.json')
                path.write_text(json.dumps(dict(passed=True,offsets=offsets,bytes_per_port=length,clock_hz=100000000,
                    observed_clock_hz=100000000,outstanding=8,burst_beats=16,records=records)))
                self.session['cases'].append(dict(name=name,primary_mask=case['primary_mask'],sha256=sha(path)))
        self.plan.write_text(json.dumps(dict(cases=cases,projection_bytes=192)))
        self.session['plan_sha256']=sha(self.plan);self.save()
    def save(self): (self.root/'session.json').write_text(json.dumps(self.session))
    def change_first(self,callback):
        entry=self.session['cases'][0];p=self.root/(entry['name']+'.json');d=json.loads(p.read_text());callback(d)
        p.write_text(json.dumps(d));entry['sha256']=sha(p);self.save()
    def test_byte_weighted_time(self):
        r=summarize(self.plan,self.root)
        self.assertEqual(r['trials'],180)
        for group in r['groups'].values():self.assertAlmostEqual(group['weighted_bytes_per_second'],320000000)
    def test_missing_trial(self):
        self.change_first(lambda d:d['records'].pop())
        with self.assertRaisesRegex(ValueError,'trials'):summarize(self.plan,self.root)
    def test_wrong_layout(self):
        self.change_first(lambda d:d['offsets'].__setitem__(0,16))
        with self.assertRaisesRegex(ValueError,'layout mismatch'):summarize(self.plan,self.root)
    def test_changed_checksum(self):
        self.change_first(lambda d:d['records'][0]['ports'][0]['checksum'].__setitem__(0,99))
        with self.assertRaisesRegex(ValueError,'Checksum changed'):summarize(self.plan,self.root)
    def test_restoration_required(self):
        self.session['restored']=False;self.save()
        with self.assertRaisesRegex(ValueError,'unrestored'):summarize(self.plan,self.root)

if __name__=='__main__':unittest.main()
