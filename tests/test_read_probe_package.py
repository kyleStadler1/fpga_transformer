"""Receipt integrity tests using synthetic files, never real firmware."""
import json
from pathlib import Path
import tempfile
import unittest
from tools.package_read_probe import verify_probe, sha
from tools.read_probe_build import NAMES

class ProbeReceiptTests(unittest.TestCase):
    def setUp(self):
        self.tmp=tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.root=Path(self.tmp.name)
        self.build=self.root/'build/read-probe';self.build.mkdir(parents=True)
        sources={}
        for name in NAMES:
            p=self.root/name;p.parent.mkdir(parents=True,exist_ok=True);p.write_text('synthetic '+name)
            sources[name]=sha(p)
        (self.build/'inputs.json').write_text(json.dumps(sources))
        (self.build/'result.json').write_text(json.dumps(dict(passed=True,clock_mhz=100,setup_slack_ns=.2,hold_slack_ns=.01)))
        (self.build/'timing.rpt').write_text('All user specified timing constraints are met.\n')
        for name in ['read-probe.bit','read-probe.xsa','utilization.rpt']:
            (self.build/name).write_text('synthetic test fixture')
        self.receipt=dict(passed=True,sources=sources,artifacts={p.name:sha(p) for p in self.build.iterdir()})
        self.save()
    def save(self):
        (self.build/'build-receipt.json').write_text(json.dumps(self.receipt))
    def test_accepted_fixture(self):
        self.assertEqual(verify_probe(self.root),self.receipt)
    def test_modified_source(self):
        (self.root/NAMES[0]).write_text('changed')
        with self.assertRaisesRegex(ValueError,'source changed'):verify_probe(self.root)
    def test_modified_artifact(self):
        (self.build/'read-probe.bit').write_text('changed')
        with self.assertRaisesRegex(ValueError,'artifact changed'):verify_probe(self.root)
    def test_missing_artifact(self):
        del self.receipt['artifacts']['read-probe.xsa'];self.save()
        with self.assertRaisesRegex(ValueError,'artifact set'):verify_probe(self.root)
    def test_rejected_timing_even_with_updated_hash(self):
        p=self.build/'result.json';d=json.loads(p.read_text());d['setup_slack_ns']=-.1;p.write_text(json.dumps(d))
        self.receipt['artifacts'][p.name]=sha(p);self.save()
        with self.assertRaisesRegex(ValueError,'timing not accepted'):verify_probe(self.root)
    def test_input_manifest_mismatch(self):
        p=self.build/'inputs.json';p.write_text('{}');self.receipt['artifacts'][p.name]=sha(p);self.save()
        with self.assertRaisesRegex(ValueError,'input manifest differs'):verify_probe(self.root)

if __name__=='__main__': unittest.main()
