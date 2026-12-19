"""Smoke/regression checks for the Builder-to-Serpent bridge (Python 3.12)."""
import json
import random
from pathlib import Path
import unittest

import animals

class SerpentIntegration(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.a = animals.Serpent()

    def test_catalog(self):
        o=self.a.options()
        assert o['hood_probability']==.15
        parts={p['key']:p['options'] for p in o['parts']}
        assert len(parts['head'])==8 and len(parts['eye_style'])==20
        assert len(parts['tail_tip'])==8 and len(parts['body_accessory'])==5
        assert {p['id'] for p in parts['neck']}=={'plain','hooded'}
        assert not {'thicket','vampire'} & {m['id'] for m in o['whole']}

    def test_seeded_random(self):
        a=self.a.random_spec(random.Random(7))
        assert a==self.a.random_spec(random.Random(7))
        assert a['neck'] in ('plain','hooded')
        assert a['per_part']

    def test_real_sdf_preview(self):
        s=dict(self.a.options()['defaults'],head='cobra',neck='hooded',material='ruby')
        im=self.a.render(s,'battle')
        assert im.shape==(288,500,4)
        assert im[:,:,3].any()

if __name__=='__main__':
    unittest.main()
