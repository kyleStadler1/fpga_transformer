import unittest
from tools.read_probe_head_cases import head_cases


class HeadCasesTests(unittest.TestCase):
    def manifest(self):
        return dict(abi_version=2, address_mode='relative_to_runtime_ddr_base',
                    model_bytes=1076318208, tensors=[dict(name='model.embed_tokens.weight',
                    format='bf16_le', shape=[128256, 2560], offset=4096,
                    bytes=656670720, sha256='fixture')])

    def test_matches_production_partitions(self):
        cases = head_cases(self.manifest())
        self.assertEqual([c['bytes_per_port'] for c in cases], [328335360, 218890240, 164167680])
        for case in cases:
            ports = case['parallel_ports']
            self.assertEqual(case['primary_mask'], (1 << ports)-1)
            self.assertEqual(case['offsets'][:ports], [4096+p*case['bytes_per_port'] for p in range(ports)])
            self.assertEqual(case['offsets'][ports-1]+case['bytes_per_port'], 656674816)
            self.assertEqual(case['bytes_per_port'] % (8*5120), 0)

    def test_rejects_wrong_shape(self):
        m = self.manifest(); m['tensors'][0]['shape'][0] -= 1
        with self.assertRaises(ValueError): head_cases(m)

    def test_rejects_out_of_image(self):
        m = self.manifest(); m['model_bytes'] = 656670720
        with self.assertRaises(ValueError): head_cases(m)

    def test_rejects_wrong_format(self):
        m = self.manifest(); m['tensors'][0]['format'] = 'ternary_radix3_5_rowmajor'
        with self.assertRaises(ValueError): head_cases(m)
