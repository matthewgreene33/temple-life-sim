"""The animals the Monster Builder knows, each wrapping its real art generator.

Every animal offers:
  options()                 the part choices, material slots and their choices, for the UI
  render(spec, facing)      one RGBA frame (numpy uint8 HxWx4) from the real generator
  sheet(spec, progress)     every frame the game needs: {anim: {facing: [frames]}}, plus cell and pivot

Current animals (the ones in active art review): Great Tortoise, Mantis, Serpent.
Beta animals are the game's older hand-drawn bodies: they have no generated art yet, so the
builder sets up their gameplay only and the game draws them its old way.
"""
import os, sys, json, dataclasses, importlib
import numpy as np
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))


def _find(*candidates):
    for c in candidates:
        p = os.path.normpath(os.path.join(HERE, c))
        if os.path.isdir(p):
            return p
    return None


# Packaged builds keep each engine under engines/; in the repository they live where the art
# reviews keep them.
TORTOISE_DIR = _find('engines/tortoise', '../../docs/art/tortoise/rim_finished')
MANTIS_DIR = _find('engines/mantis', '../../docs/art/mantis/restored')
SERPENT_DIR = _find('engines/serpent', '../../assets/generated/beasts/serpent')
PALETTE_DIR = _find('engines/palettes', '../../assets/generated/palettes')

FACINGS = ('down', 'left', 'right', 'up', 'battle')
# The battle view (docs/battle-presentation-notes.md): turned 25 degrees from the front toward
# the left, the angle the tortoise art reviews call "battle". The game mirrors it for a beast on
# the player's side. Drawn-sheet animals (the serpent) have no battle row and use their side view.
SIDES = FACINGS[:4]
BATTLE_YAW = -25
NICE = lambda s: str(s).replace('_', ' ').strip().capitalize() if s not in ('', None) else 'None'


def opts(ids, names=None, none=None):
    out = [{'id': '', 'label': none}] if none else []
    for i in ids:
        out.append({'id': i, 'label': (names or {}).get(i) or NICE(i)})
    return out


# ============================================================ Great Tortoise

class Tortoise:
    id = 'tortoise'
    name = 'Great Tortoise'
    status = 'current'
    game_base = 'tortoise'
    cell = (240, 192)
    pivot = (120, 138)
    yaw = {'down': 0, 'left': -90, 'right': 90, 'up': 180, 'battle': BATTLE_YAW}

    def __init__(self):
        if TORTOISE_DIR not in sys.path:
            sys.path.insert(0, TORTOISE_DIR)
        self.G = importlib.import_module('generate')
        from tortoise import necks, legs, claws, eyes, anatomy, materials, engine, paint, walk
        self.N, self.L, self.C, self.EY, self.A, self.M, self.E, self.P, self.W = necks, legs, claws, eyes, anatomy, materials, engine, paint, walk
        self.cat = self.G.CAT

    def options(self):
        cat, A = self.cat, self.A
        # Only the approved heads: nine natural and eight supernatural (HEAD_REVIEW_27).
        heads = [h for h in list(getattr(A, 'NATURAL_HEADS', [])) + list(getattr(A, 'FANTASY_HEADS', [])) if h in A.HEADS] \
            or [h for h in A.HEADS if h != 'current']
        head_names = {h: A.HEADS[h].get('title') for h in heads if isinstance(A.HEADS[h], dict)}
        mats = self.M.material_ids()
        return {
            'parts': [
                {'key': 'legs', 'label': 'Legs', 'options': opts(self.L.LEGS)},
                {'key': 'neck', 'label': 'Neck', 'options': opts(self.N.NECKS, none='Default')},
                {'key': 'head', 'label': 'Head', 'options': opts(heads, head_names, none='Default')},
                {'key': 'eyes', 'label': 'Eyes', 'options': opts(self.EY.EYES, none='Default')},
                {'key': 'claws', 'label': 'Claws', 'options': opts(self.C.CLAWS, none='Default')},
                {'key': 'shell', 'label': 'Shell', 'options': opts(cat['active_shells'], {k: cat['shells'][k].get('name') for k in cat['active_shells']})},
                {'key': 'scutes', 'label': 'Scutes', 'options': opts(cat['active_scutes'], {k: cat['scutes'][k].get('name') for k in cat['active_scutes']})},
                {'key': 'rim_profile', 'label': 'Shell rim', 'options': opts(list(self.G.RIMS), none='No rim')},
                {'key': 'scute_texture', 'label': 'Scute texture', 'options': opts(['lunar_craters', 'lunar_basins', 'lunar_terrain'], none='None')},
                {'key': 'wrinkles', 'label': 'Wrinkles', 'options': opts(list(self.N.WRINKLES))},
                {'key': 'tail', 'label': 'Tail', 'options': opts(list(getattr(self.G, 'TAILS', [])), none='Default')},
                {'key': 'face_accessory', 'label': 'Face', 'options': opts([o for o in getattr(self.G, 'FACE_OPTIONS', []) if o != 'none'], none='Nothing')},
                {'key': 'shell_center_accessory', 'label': 'On its back', 'options': opts([o for o in getattr(self.G, 'OPTIONS', ['lush_tree', 'ancient_grove', 'ancient_grove_thick', 'ancient_wagon_tree', 'ancient_sprite_tree']) if o != 'none'], none='Nothing')},
                {'key': 'minor_shell_accessory', 'label': 'Growing on the shell', 'options': opts([o for o in getattr(self.G, 'MINOR_OPTIONS', []) if o != 'none'], none='Nothing')},
            ],
            'sliders': [
                # The neck engine's own review bounds (tortoise/necks.py); outside them it refuses to build.
                {'key': 'neck_length', 'label': 'Neck length', 'min': .8, 'max': 1.25, 'default': 1.0},
                {'key': 'neck_thickness', 'label': 'Neck thickness', 'min': .8, 'max': 1.2, 'default': 1.0},
                {'key': 'neck_curvature', 'label': 'Neck curve', 'min': .6, 'max': 1.4, 'default': 1.0},
                {'key': 'neck_posture', 'label': 'Neck posture (degrees)', 'min': -12., 'max': 12., 'default': 0.0},
            ],
            # Whole-body material: every slot that can take it. Per part: each slot on its own.
            'materials': [
                {'key': 'skin_material', 'label': 'Skin', 'options': opts(mats['skin'], none='Natural')},
                {'key': 'shell_material', 'label': 'Shell', 'options': opts(mats['shell'], none='Natural')},
                {'key': 'scute_material', 'label': 'Scutes', 'options': opts(mats['shell'], none='Same as shell')},
                {'key': 'rim_material', 'label': 'Rim', 'options': opts(mats['shell'], none='Same as shell')},
                {'key': 'claw_material', 'label': 'Claws', 'options': opts(mats['claw'], none='Natural')},
                {'key': 'tail_material', 'label': 'Tail', 'options': opts([m for m in getattr(self.M, 'tail_materials', []) if m != 'inherit'], none='Same as skin')},
                {'key': 'face_accessory_material', 'label': 'Face accessory', 'options': opts(list(getattr(self.M, 'skins', [])), none='Same as skin')},
            ],
            'whole': opts(sorted(set(mats['skin']) | set(mats['shell']) | set(mats['claw'])), none='Natural'),
            'defaults': {'shell': 'A', 'scutes': '1', 'wrinkles': 'ancient', 'legs': 'balanced'},
            'anims': ['idle', 'move'],
        }

    def _materials(self, spec):
        mats = self.M.material_ids()
        if spec.get('per_part'):
            return {k: (spec.get(k) or None) for k in ('skin_material', 'shell_material', 'scute_material', 'rim_material', 'claw_material',
                                                       'tail_material', 'face_accessory_material')}
        w = spec.get('material') or None
        return {'skin_material': w if w in mats['skin'] else None, 'shell_material': w if w in mats['shell'] else None,
                'scute_material': None, 'rim_material': None, 'claw_material': w if w in mats['claw'] else None,
                'tail_material': 'inherit' if w in mats['skin'] else None}

    def model(self, spec):
        m = self._materials(spec)
        g = lambda k, d=None: spec.get(k) or d
        f = lambda k, d: float(spec.get(k, d) if spec.get(k) not in (None, '') else d)
        rim_profile = g('rim_profile')
        # The eye styles only fit the natural heads; on a stylised head keep that head's own eyes.
        eyes = g('eyes')
        if eyes and not (self.A.HEADS.get(g('head')) or {}).get('natural'):
            eyes = None
        return self.G.build(body='A', shell=g('shell', 'A'), scutes=str(g('scutes', '1')), rim=bool(rim_profile), rim_profile=rim_profile,
                            scute_texture=g('scute_texture'), shell_center_accessory=g('shell_center_accessory'),
                            neck=g('neck'), neck_length=f('neck_length', 1.), neck_thickness=f('neck_thickness', 1.),
                            neck_curvature=f('neck_curvature', 1.), neck_posture=f('neck_posture', 0.),
                            wrinkles=g('wrinkles', 'ancient'), head=g('head'), legs=g('legs', 'balanced'), claws=g('claws'), eyes=eyes,
                            **self._supported(dict(m, tail=g('tail'), face_accessory=g('face_accessory'),
                                                   minor_shell_accessory=g('minor_shell_accessory'))))

    def _supported(self, kw):
        """Only the arguments this checkout's generate.build() knows (older engines lack the newer layers)."""
        import inspect
        ok = inspect.signature(self.G.build).parameters
        return {k: v for k, v in kw.items() if k in ok}

    def render(self, spec, facing='left', model=None):
        model = model or self.model(spec)
        return self.P.render(model, self.yaw[facing])['rgba']

    def sheet(self, spec, progress=None):
        rest = self.model(spec)
        factor = self.W.fit_gait(rest['spec'])
        out = {'idle': {}, 'move': {}}
        total, done = len(FACINGS) * 9, 0
        for fc in FACINGS:
            out['idle'][fc] = [self.render(spec, fc, rest)]
            done += 1
            frames = []
            for i in range(8):
                frames.append(self.render(spec, fc, self.W.model_at(rest, i / 8, factor)))
                done += 1
                if progress:
                    progress(done / total)
            out['move'][fc] = frames
        return {'anims': out, 'fps': {'idle': 1, 'move': 8 / 2.24}}

    # Chimera: the frame each grafted part hangs from, in this body's world space.
    def anchors(self, model):
        fr = model['frames']
        return {'head': np.asarray(fr['head'].c, float)}


# ============================================================ Mantis

class Mantis:
    id = 'mantis'
    name = 'Mantis'
    status = 'current'
    game_base = 'mantis'
    cell = (240, 192)
    pivot = (120, 138)
    yaw = {'down': 0, 'left': -90, 'right': 90, 'up': 180, 'battle': BATTLE_YAW}

    def __init__(self):
        if MANTIS_DIR not in sys.path:
            sys.path.insert(0, MANTIS_DIR)
        from mantis import generator as G, rules as R, anatomy as A
        self.G, self.R, self.A = G, R, A

    def materials(self, all_=False):
        R = self.R
        pool = [m for m in R.APPROVED_MATERIALS if m not in R.RETIRED_MATERIALS]
        if all_:
            pool += [m for m in R.STUDY_MATERIALS if m not in pool]
        return pool

    def options(self):
        R, G, A = self.R, self.G, self.A
        eyes = [e for e in G.EYE_STYLES if e not in G.PENDING_EYES]
        mats = self.materials(True)
        mat_names = {m: NICE(m) + ('' if m in R.APPROVED_MATERIALS else ' (study)') for m in mats}
        return {
            'parts': [{'key': k, 'label': NICE(k), 'options': opts(v)} for k, v in R.POOL.items() if k != 'eyes'] + [
                {'key': 'eyes', 'label': 'Eyes', 'options': opts(eyes)},
                {'key': 'pattern', 'label': 'Pattern', 'options': opts([p for p in G.PATTERNS if p], none='None')},
                {'key': 'body_accessory', 'label': 'Body accessory', 'options': opts(A.BODY_ACCESSORIES, none='None')},
                {'key': 'scythe_accessory', 'label': 'Scythe accessory', 'options': opts(A.SCYTHE_ACCESSORIES, none='None')},
            ],
            'multi': [{'key': 'overlays', 'label': 'Overlays', 'options': opts([o for o in G.OVERLAYS if o not in ('thousand_eyed',)])}],
            'materials': [
                {'key': 'material', 'label': 'Body', 'options': opts(mats, mat_names)},
                {'key': 'arm_material', 'label': 'Scythe arms', 'options': opts(mats, mat_names, none='Same as body')},
                {'key': 'jaw_material', 'label': 'Jaws', 'options': opts(mats, mat_names, none='Same as body')},
                {'key': 'accessory_material', 'label': 'Accessories', 'options': opts(mats, mat_names, none='Same as body')},
                {'key': 'blade', 'label': 'Sword blade', 'options': opts(['steel', 'gold', 'bronze', 'silver', 'jade'], none='Default')},
                {'key': 'hilt', 'label': 'Sword hilt', 'options': opts(['brass', 'gold', 'silver', 'bronze', 'jade'])},
            ],
            'whole': opts(mats, mat_names),
            'defaults': {'material': 'natural', 'eyes': 'compound', 'hilt': 'brass'},
            'anims': ['idle', 'move', 'scythe', 'praying'],
        }

    def spec_of(self, spec, anim='idle', frame=0, yaw=0):
        G = self.G
        fields = {f.name for f in dataclasses.fields(G.Spec)}
        kw = {}
        for k in ('body', 'head', 'jaw', 'antenna', 'scythe', 'eyes', 'pattern'):
            if spec.get(k) not in (None, ''):
                kw[k] = spec[k]
        if spec.get('pattern') == '':
            kw['pattern'] = ''
        kw['material'] = spec.get('material') or 'natural'
        if spec.get('per_part'):
            for k in ('arm_material', 'jaw_material', 'accessory_material', 'blade', 'hilt'):
                if spec.get(k):
                    kw[k] = spec[k]
        acc = tuple(a for a in (spec.get('body_accessory'), spec.get('scythe_accessory')) if a)
        if acc:
            kw['accessories'] = acc
        ov = tuple(o for o in spec.get('overlays', []) if o in G.OVERLAYS)
        if ov:
            kw['overlays'] = ov
        if spec.get('remove'):
            kw['remove'] = tuple(spec['remove'])
        kw = {k: v for k, v in kw.items() if k in fields}
        return G.Spec(anim=anim, frame=frame, yaw=yaw, **kw)

    def frame(self, spec, facing='left', anim='idle', frame=0, pivot=None):
        s = self.spec_of(spec, anim, frame, self.yaw[facing])
        return self.G.render(s, pivot=pivot) if pivot is not None else self.G.render(s)

    def render(self, spec, facing='left'):
        return self.G.rgba(self.frame(spec, facing))

    def sheet(self, spec, progress=None):
        anims = ('idle', 'move', 'scythe', 'praying')
        out = {a: {} for a in anims}
        total, done = len(anims) * len(FACINGS) * 6, 0
        for a in anims:
            for fc in FACINGS:
                frames = []
                for i in range(6):
                    frames.append(self.G.rgba(self.frame(spec, fc, a, i)))
                    done += 1
                    if progress:
                        progress(done / total)
                out[a][fc] = frames
        return {'anims': out, 'fps': {'idle': 5, 'move': 10, 'scythe': 10, 'praying': 10}}


# ============================================================ Serpent

class Serpent:
    """The serpent's art is already a layered sheet in the game (beast_snake.py). The builder
    stacks those same layers with the game's palette rows, so every part can wear its own material."""
    id = 'serpent'
    name = 'Serpent'
    status = 'current'
    game_base = 'serpent'
    GROUPS = (('body', 'Body'), ('head', 'Head'), ('belly', 'Belly'), ('stripes', 'Stripes and spots'), ('horns', 'Horns and spines'), ('mouth', 'Mouth'))

    def __init__(self):
        self.sh = json.load(open(os.path.join(SERPENT_DIR, 'sheet.json')))
        self.cell = tuple(self.sh['cell'])
        self.pivot = tuple(self.sh['pivot'])
        pj = json.load(open(os.path.join(PALETTE_DIR, 'palettes.json')))
        self.rows = pj['rows'] if isinstance(pj['rows'], dict) else {n: i for i, n in enumerate(pj['rows'])}
        self.glow = pj.get('glow', {})
        self.pal = np.asarray(Image.open(os.path.join(PALETTE_DIR, 'palettes.png')).convert('RGBA'))
        self._img = {}
        self.mats = sorted({k.split('/')[1] for k in self.rows if k.startswith('beast/')})

    def options(self):
        sh = self.sh
        mats = opts(self.mats)
        eyes = sorted({k.split('/')[2][5:] for k in self.rows if k.startswith('beast/natural/eyes_')})
        return {
            'parts': [
                {'key': 'head', 'label': 'Head', 'options': opts(sh['heads'])},
                {'key': 'horns', 'label': 'Horns', 'options': opts(['horn', 'horns'], {'horn': 'One horn', 'horns': 'Two horns'}, none='None')},
                {'key': 'spines', 'label': 'Spines', 'options': opts(['spines'], none='None')},
                {'key': 'eyes', 'label': 'Eyes', 'options': opts(sh['eyes'], {'eyes_1': 'One', 'eyes_2': 'Two', 'eyes_3': 'Three', 'eyes_6': 'Six'})},
                {'key': 'eye_style', 'label': 'Eye style', 'options': opts(eyes)},
                {'key': 'belly', 'label': 'Belly', 'options': opts(sh['patterns']['belly'], none='None')},
                {'key': 'stripes', 'label': 'Stripes', 'options': opts(sh['patterns']['stripes'], none='None')},
                {'key': 'spots', 'label': 'Spots', 'options': opts(sh['patterns']['spots'], none='None')},
            ],
            'multi': [{'key': 'marks', 'label': 'Other materials on it', 'options': opts([m for m in self.sh['materials']])}],
            'materials': [{'key': 'mat_' + g, 'label': lab, 'options': opts(self.mats, none='Same as body')} for g, lab in self.GROUPS],
            'whole': mats,
            'defaults': {'material': 'natural', 'head': 'viper', 'eyes': 'eyes_2', 'eye_style': 'slit', 'belly': 'belly_plates'},
            'anims': ['idle', 'move', 'bite', 'crush'],
        }

    def _layer(self, name):
        if name not in self._img:
            p = os.path.join(SERPENT_DIR, name + '.png')
            self._img[name] = np.asarray(Image.open(p).convert('RGBA')) if os.path.exists(p) else None
        return self._img[name]

    def layers(self, spec):
        """[(layer, material, palette row)] in draw order, the game's own rule (beast_look.gd)."""
        sh = self.sh
        mat = spec.get('material') or 'natural'
        per = bool(spec.get('per_part'))
        mof = lambda g: (spec.get('mat_' + g) or mat) if per else mat
        head = spec.get('head') or sh['heads'][0]
        table = sh['materials']
        marks = [m for m in spec.get('marks', []) if m in table and m != mat]
        want = {'body': mof('body'), 'head_' + head: mof('head')}
        for kind in ('belly', 'stripes', 'spots'):
            if spec.get(kind):
                want[spec[kind]] = mof('belly' if kind == 'belly' else 'stripes')
        info = lambda m: table.get(m, {})
        surface = info(mat).get('surface', '')
        filler = next((m for m in marks if info(m).get('fills')), mat)

        def both(layer, m, mh=None):
            want[layer] = m
            if layer in sh['head_looks']:
                want[layer + '__' + head] = mh or m

        if surface:
            both('surf_' + surface, mof('body'), mof('head'))
            both('cracks_' + surface, filler)
        for m in [mat] + marks:
            key = 'overlays' if m == mat else 'mark_overlays'
            for o in info(m).get(key, info(m).get('overlays', [])):
                both(o, m)
        if mat == 'burning' or 'burning' in marks:
            want['flames'] = 'burning'
        if spec.get('horns'):
            want[spec['horns'] + '__' + head] = mof('horns')
        if spec.get('spines'):
            want['spines'] = mof('horns')
        want['mouth__' + head] = mof('mouth')
        eyes = spec.get('eyes') or 'eyes_2'
        want[eyes + '__' + head] = mof('head')
        out = []
        for L in sh['layers']:
            if L not in want:
                continue
            row = sh['palette_layer'].get(L, L)
            if row == 'eyes':
                row = 'eyes_' + (spec.get('eye_style') or 'slit')
            pal = 'beast/%s/%s' % (want[L], row)
            if pal not in self.rows:
                pal = 'beast/natural/%s' % row
            out.append((L, pal))
        return out

    def _row_index(self, anim, facing):
        for i, r in enumerate(self.sh['rows']):
            if r['anim'] == anim and r['facing'] == facing:
                return i
        return 0

    def compose(self, spec, anim, facing, frame):
        w, h = self.cell
        ri = self._row_index(anim, facing)
        out = np.zeros((h, w, 4), np.uint8)
        ghost = spec.get('material') == 'ghost' or 'ghost' in spec.get('marks', [])
        for L, pal in self.layers(spec):
            img = self._layer(L)
            if img is None:
                continue
            tile = img[ri * h:(ri + 1) * h, frame * w:(frame + 1) * w]
            on = tile[..., 3] >= 128
            if not on.any():
                continue
            slot = (tile[..., 0].astype(int) // 16).clip(0, 15)
            row = self.pal[self.rows[pal]]
            col = row[slot][..., :3].astype(float)
            g = np.asarray(self.glow.get(pal, [0] * 16), float)[slot] / 255.0
            if not self.glow.get(pal):
                g = (255 - row[slot][..., 3].astype(float)) / 255.0
            lit = np.minimum(col * 1.9 + np.array([30, 20, 5]), 255)
            col = col + (lit - col) * g[..., None]
            out[on, :3] = col[on].astype(np.uint8)
            out[on, 3] = 140 if ghost else 255
        return out

    def render(self, spec, facing='left'):
        return self.compose(spec, 'idle', facing if facing in SIDES else 'left', 0)

    def sheet(self, spec, progress=None):
        anims = ('idle', 'move', 'bite', 'crush')
        out = {a: {fc: [self.compose(spec, a, fc, i) for i in range(self.sh['cols'])] for fc in FACINGS if fc in SIDES} for a in anims}
        if progress:
            progress(1.0)
        fps = {r['anim']: r['fps'] for r in self.sh['rows']}
        return {'anims': out, 'fps': fps}


# ============================================================ Betas (gameplay only)

class Beta:
    status = 'beta'
    cell = (0, 0)
    pivot = (0, 0)

    def __init__(self, base, name):
        self.id = base
        self.game_base = base
        self.name = name

    def options(self):
        return {'parts': [], 'materials': [], 'whole': [], 'defaults': {}, 'anims': [], 'beta_note':
                'No generated art yet: the game draws this beast its old hand-drawn way. Set its gameplay on the Game tab.'}

    def render(self, spec, facing='left'):
        return None

    def sheet(self, spec, progress=None):
        return None


BETAS = [('cat', 'Great Cat'), ('ox', 'Ox'), ('bird', 'Great Bird'), ('ape', 'Ape'), ('toad', 'Toad'),
         ('centipede', 'Centipede'), ('carp', 'Carp'), ('dragon', 'Long Dragon')]

_animals = None


def animals():
    global _animals
    if _animals is None:
        _animals = {}
        for cls in (Tortoise, Mantis, Serpent):
            try:
                a = cls()
                _animals[a.id] = a
            except Exception as e:  # an engine that cannot load is left out, and says why
                print('Could not load %s: %r' % (cls.__name__, e))
        for base, name in BETAS:
            _animals[base] = Beta(base, name)
    return _animals
