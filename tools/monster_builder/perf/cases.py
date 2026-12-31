"""The fixed set of monsters the benchmark and the picture tests use. Every look comes from a seeded
roll, so two runs on two copies of the code draw the same things."""
import os, random, sys

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
import monster_builder as B
import chimera as CH

BEASTS = ('tortoise', 'mantis', 'serpent', 'cat', 'ape', 'crane')
FACINGS = ('down', 'left', 'right', 'up', 'battle')


def plain(kind, seed=None):
    """seed None: the engine's default look."""
    spec = B.TOY.clean_spec(kind, None)
    if seed is not None:                # not B.roll, which is never the same twice
        animal, r = B.AN.animals()[kind], random.Random(seed)
        rolled = animal.random_spec(r) if hasattr(animal, 'random_spec') else B.SB.random_spec(r, animal.options(), True)
        spec = B.TOY.clean_spec(kind, rolled)
    return {'animal': kind, 'spec': spec, 'specs': {}, 'chimera': None}


def chimeras():
    """Borrowed heads, limbs, wings, shells and tails, extra pairs, big and small parts."""
    def make(body, head, parts, seed, **extra):
        kinds = [body, head, *parts.values()]
        return {'animal': body, 'chimera': dict({'body': body, 'head': head, 'parts': parts}, **extra),
                'specs': {k: plain(k, seed + n)['spec'] for n, k in enumerate(dict.fromkeys(kinds)) if k in BEASTS}}
    return {
        'cat_ape_wings_tail': make('cat', 'ape', {'wings': 'crane', 'tail': 'serpent'}, 100),
        'tortoise_mantis_arms': make('tortoise', 'mantis', {'extra_arms': 'mantis'}, 200, head_size=1.9),
        'ape_crane_legs_shell': make('ape', 'crane', {'legs': 'tortoise', 'shell': 'tortoise'}, 300, head_size=.7),
        'serpent_cat_arms': make('serpent', 'cat', {'extra_arms': 'ape', 'wings': 'crane'}, 400),
    }
