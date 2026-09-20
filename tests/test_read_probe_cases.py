import unittest
from tools.read_probe_cases import projection_cases

class ProbeCasesTests(unittest.TestCase):
    def manifest(self):
        return dict(abi_version=2,address_mode='relative_to_runtime_ddr_base',model_bytes=100000,
                    config=dict(num_hidden_layers=1),tensors=[dict(name=f'model.layers.0.proj{i}.weight',
                    format='ternary_radix3_5_rowmajor',shape=[8,81],row_stride_bytes=32,bytes=256,
                    offset=4096+i*4096,sha256='fixture') for i in range(7)])
    def test_exact_partition_coverage(self):
        m=self.manifest();cases=projection_cases(m)
        self.assertEqual(len(cases),14)
        for c in cases:
            t=next(t for t in m['tensors'] if t['name']==c['tensor'])
            ranges=[(c['offsets'][p],c['offsets'][p]+c['bytes_per_port']) for p in range(c['parallel_ports'])]
            self.assertEqual(ranges[0][0],t['offset'])
            self.assertEqual(ranges[-1][1],t['offset']+t['bytes'])
            self.assertTrue(all(a[1]==b[0] for a,b in zip(ranges,ranges[1:])))
            self.assertEqual(c['primary_mask'],(1<<c['parallel_ports'])-1)
    def test_bad_stride(self):
        m=self.manifest();m['tensors'][0]['row_stride_bytes']=16
        with self.assertRaises(ValueError):projection_cases(m)
    def test_out_of_image(self):
        m=self.manifest();m['tensors'][0]['offset']=m['model_bytes']
        with self.assertRaises(ValueError):projection_cases(m)
    def test_missing_matrix(self):
        m=self.manifest();m['tensors'].pop()
        with self.assertRaises(ValueError):projection_cases(m)
    def test_invalid_layer(self):
        with self.assertRaises(ValueError):projection_cases(self.manifest(),[1])

if __name__=='__main__':unittest.main()
