"""The Great Cat and the Great Ape for the Monster Builder: thin wrappers round their art generators
(docs/art/tiger, docs/art/ape) that speak the builder's flat spec and the game's animation names."""
import os, sys
import numpy as np

import animals as AN
from chimera_parts import hook_creature

CAT_DIR = AN._find('engines/tiger', '../../docs/art/tiger')
APE_DIR = AN._find('engines/ape', '../../docs/art/ape')
CRANE_DIR = AN._find('engines/crane', '../../docs/art/crane')

# Attack rows are six frames, the fourth landing on the hit (scripts/beast.gd anim_frame).
CAT_ANIMS = {
    'idle': ('idle', (0, 1, 2, 3, 4, 5, 6, 7), 6),
    'move': ('walk', (0, 1, 3, 4, 6, 7, 9, 10), 8),
    'pounce': ('pounce', (1, 2, 5, 7, 8, 9), 10),
    'claws': ('swipe', (0, 3, 4, 5, 6, 8), 10),
    'bite': ('roar', (0, 2, 4, 5, 6, 9), 10),
}
APE_ANIMS = {
    'idle': ('idle', (0, 1, 2, 3, 4, 5, 6, 7), 8),
    'move': ('walk', (0, 1, 2, 3, 4, 5, 6, 7), 10),
    'punch': ('punch', (0, 2, 3, 4, 5, 6), 10),
    'kick': ('kick', (0, 2, 3, 4, 5, 6), 10),
    'bite': ('chest_beat', (0, 1, 2, 3, 4, 6), 10),
}


# The Sacred Crane flies under the game's Great Bird rules; its animations take the bird's row names.
CRANE_ANIMS = {
    'idle': ('idle', (0, 1, 2, 3, 4, 5, 6, 7), 6),
    'move': ('walk', (0, 1, 3, 4, 6, 7, 9, 10), 8),
    'bite': ('strike', (0, 2, 4, 5, 6, 9), 10),
    'punch': ('gale', (0, 2, 4, 5, 6, 9), 10),
    'kick': ('dance', (0, 2, 4, 6, 8, 10), 9),
}

class Creature:
    status = 'current'
    # the engine layers and colour fields offered as parts, and the materials offered slot by slot
    extra_parts = ()
    skip = ('species', 'stance')
    # one material over the whole body goes on these; stripes keep their paint, so the pattern still shows
    whole_slots = ()
    part_slots = ()

    def __init__(self, folder):
        if folder is None:
            raise RuntimeError('%s engine is missing' % self.name)
        if folder not in sys.path:
            sys.path.insert(0, folder)
        self.P = self.load()

    def choices(self):
        """{spec key: every value it can take}."""
        out = {k: list(v) for k, v in self.P.LAYERS.items() if k not in self.skip}
        out.update(self.colours())
        return out

    def options(self):
        mats = AN.opts(self.P.universal(), none='Natural')
        return {
            'parts': [{'key': k, 'label': AN.NICE(k), 'options': AN.opts(v)} for k, v in self.choices().items()],
            'materials': [{'key': s + '_material', 'label': AN.NICE(s), 'options': mats} for s in self.part_slots],
            'whole': mats,
            'defaults': {k: v[0] for k, v in self.choices().items()},
            'anims': list(self.anims),
        }

    def kwargs(self, spec):
        """The builder's flat spec as the engine's. Anything it does not know is left at its default."""
        kw = {k: spec[k] for k, v in self.choices().items() if spec.get(k) in v}
        if spec.get('per_part'):
            mats = {s: spec.get(s + '_material') for s in self.part_slots}
        else:
            mats = {s: spec.get('material') for s in self.whole_slots}
        kw['materials'] = {k: v for k, v in mats.items() if v in self.P.universal()}
        return kw

    def layer(self, spec, keep, drop, facing, anim, i, pitch, zoom=1.0, pivot=None):
        """(rgba, depth in sprite pixels, pivot, parts) of the chosen parts, on the engine's own canvas;
        zoom scales it and pivot moves its feet on that canvas."""
        engine_anim, frames, _ = self.anims[anim]
        s = self.P.spec(anim=engine_anim, frame=frames[i], **self.kwargs(spec))
        saved = self.P.SCALE, self.P.PIVOT, self.P.SIZE
        m = AN.room(facing)
        self.P.SCALE = saved[0] * zoom
        self.P.PIVOT = piv = tuple(int(round(v)) + m for v in (pivot or saved[1]))
        self.P.SIZE = (saved[2][0] + 2 * m, saved[2][1] + 2 * m)
        AN.view_yaw(self.P.FACINGS, facing)
        self.cut.keep, self.cut.drop = keep, drop
        try:
            rgba, d = self.P.render(s, facing, pitch=pitch, with_depth=True)
        finally:
            self.cut.keep = self.cut.drop = None
            self.P.SCALE, self.P.PIVOT, self.P.SIZE = saved
        cam = (self.P.FACINGS[facing], 24 if pitch is None else pitch, saved[0])
        return rgba, _fill_depth(rgba, d), piv, dict(self.cut.info, _cam=cam)

    def random_spec(self, rng):
        """A roll from the engine's own roller, in the builder's flat form."""
        s = self.roll(np.random.default_rng(rng.getrandbits(64)), rng)
        out = {k: s[k] for k in self.choices()}
        out['per_part'] = True
        out.update({k + '_material': v for k, v in s['materials'].items()})
        return out

    def cell_of(self, a):
        """The sheet's cell cut from the engine's canvas, pivot on pivot."""
        (w, h), (px, py) = self.cell, self.pivot
        x, y = self.P.PIVOT[0] - px, self.P.PIVOT[1] - py
        return a[y:y + h, x:x + w]

    def frame(self, spec, facing, anim='idle', i=0, pitch=None):
        engine_anim, frames, _ = self.anims[anim]
        s = self.P.spec(anim=engine_anim, frame=frames[i], **self.kwargs(spec))
        if pitch is None:
            return self.cell_of(self.P.render(s, facing))
        rgba, d = self.P.render(s, facing, pitch=pitch, with_depth=True)
        return self.cell_of(rgba), self.cell_of(_fill_depth(rgba, d))

    def render(self, spec, facing='left'):
        return self.frame(spec, facing)

    def sheet(self, spec, progress=None):
        """Every frame plus the battle depth frames, across all cores."""
        from concurrent.futures import ProcessPoolExecutor, as_completed
        import multiprocessing as mp
        from add_battle_depth import PITCH
        jobs = [(a, fc, i, None) for a, v in self.anims.items() for fc in AN.FACINGS for i in range(len(v[1]))]
        jobs += [(a, 'battle', i, PITCH) for a, v in self.anims.items() for i in range(len(v[1]))]
        res = {}
        with ProcessPoolExecutor(max_workers=AN.workers(), mp_context=mp.get_context('spawn'), initializer=AN._quiet_worker) as pool:
            futs = {pool.submit(_job, self.id, spec, j): j for j in jobs}
            for n, f in enumerate(as_completed(futs), 1):
                res[futs[f]] = f.result()
                if progress:
                    progress(n / len(jobs))
        out = {a: {fc: [res[(a, fc, i, None)] for i in range(len(v[1]))] for fc in AN.FACINGS} for a, v in self.anims.items()}
        AN._BATTLE_CACHE[AN._key(self.id, spec)] = {a: ([res[(a, 'battle', i, PITCH)] for i in range(len(v[1]))], v[2])
                                                   for a, v in self.anims.items()}
        return {'anims': out, 'fps': {a: v[2] for a, v in self.anims.items()}}

    def battle_frames(self, spec):
        cached = AN.cached_battle_frames(self.id, spec)
        if cached is not None:
            return cached
        from add_battle_depth import PITCH
        return {a: ([self.frame(spec, 'battle', a, i, PITCH) for i in range(len(v[1]))], v[2]) for a, v in self.anims.items()}


def _fill_depth(rgba, d):
    """Drawn pixels off the body (outline, whiskers, flames) take the depth of the nearest part of it."""
    from scipy import ndimage
    solid = np.isfinite(d)
    if not solid.any():
        return d
    near = ndimage.distance_transform_edt(~solid, return_distances=False, return_indices=True)
    return np.where(rgba[..., 3] > 0, d[tuple(near)], np.inf)


class GreatCat(Creature):
    id = game_base = 'cat'
    name = 'Great Cat'
    anims = CAT_ANIMS
    cell, pivot = (400, 296), (200, 232)
    skip = ('species',)
    whole_slots = ('coat', 'mane', 'eyes')
    part_slots = ('coat', 'stripes', 'mane', 'eyes')

    def __init__(self):
        super().__init__(CAT_DIR)

    def load(self):
        from tiger import paint
        self.cut = hook_creature('cat', paint.A)
        return paint

    def colours(self):
        P = self.P
        return {'coat': list(P.COATS), 'belly': list(P.BELLY), 'stripes': list(P.STRIPES), 'pattern': list(P.PATTERNS),
                'mane_colour': list(P.MANE_COLOURS), 'stance': list(P.STANCES),
                'cloth': ['red_cloth', 'blue_cloth', 'gold_cloth', 'green_cloth', 'saffron', 'black_cloth']}

    def roll(self, rng, _):
        return self.P.roll(rng)


class GreatApe(Creature):
    id = game_base = 'ape'
    name = 'Great Ape'
    anims = APE_ANIMS
    cell, pivot = (260, 240), (130, 195)
    whole_slots = ('coat',)
    part_slots = ('coat', 'skin', 'mane', 'eyes')

    def __init__(self):
        super().__init__(APE_DIR)

    def load(self):
        from ape import anatomy, paint
        self.cut = hook_creature('ape', anatomy)
        paint.build = anatomy.build          # paint holds its own name for it
        return paint

    def colours(self):
        P = self.P
        cloths = ['white_cloth', 'red_cloth', 'blue_cloth', 'black_cloth', 'gold_cloth', 'green_cloth', 'saffron']
        return {'coat': [c for c in P.COATS if not c.startswith('fx_')], 'skin': list(P.SKINS),
                'mane': ['coat', 'white', 'black'], 'gi': cloths, 'cloth': cloths, 'glove': cloths}

    def roll(self, rng, py_rng):
        return self.P.roll(rng, py_rng.random() < .5)


class SacredCrane(Creature):
    id = 'crane'
    game_base = 'bird'
    name = 'Sacred Crane'
    anims = CRANE_ANIMS
    cell, pivot = (640, 560), (320, 470)
    skip = ()
    whole_slots = ('body', 'covert', 'flight', 'tail', 'neck')
    part_slots = ('body', 'covert', 'flight', 'tail', 'neck')

    def __init__(self):
        super().__init__(CRANE_DIR)

    def load(self):
        for d in (CAT_DIR, APE_DIR):          # the crane is painted with the cats' and apes' code
            if d not in sys.path:
                sys.path.append(d)
        from crane import paint
        self.cut = hook_creature('crane', paint.A)
        return paint

    def colours(self):
        P = self.P
        out = {a + '_colour': list(P.COLOURS) for a in P.AREAS}
        out.update({'stance': list(P.STANCES), 'pattern': list(P.PATTERNS), 'marks_colour': list(dict.fromkeys(P.MARK_COLOURS)),
                    'eyes': list(P.EYE_COLOURS) + ['ruby', 'sapphire', 'topaz', 'amethyst'], 'eye_style': list(P.eyes.STYLES),
                    'neck_mark': ['front', 'all', 'top', 'none'],
                    'cloth': ['red_cloth', 'blue_cloth', 'gold_cloth', 'green_cloth', 'saffron', 'black_cloth']})
        return out

    def options(self):
        o = super().options()
        plain = self.P.spec()                  # start on the approved sacred crane, not on every list's first entry
        o['defaults'] = {k: plain.get(k) if plain.get(k) in v else v[0] for k, v in self.choices().items()}
        return o

    def roll(self, rng, _):
        return self.P.roll(rng)


CLASSES = {'cat': GreatCat, 'ape': GreatApe, 'crane': SacredCrane}
_workers = {}


def _job(kind, spec, job):
    """One frame in a worker process (spawned, so it loads the engine itself)."""
    if kind not in _workers:
        _workers[kind] = CLASSES[kind]()
    anim, facing, i, pitch = job
    return _workers[kind].frame(spec, facing, anim, i, pitch)
