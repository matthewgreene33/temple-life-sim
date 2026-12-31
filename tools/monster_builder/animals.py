"""The animals the Monster Builder knows, each wrapping its real art generator.

Every animal offers:
  options()                 the part choices, material slots and their choices, for the UI
  render(spec, facing)      one RGBA frame (numpy uint8 HxWx4) from the real generator
  sheet(spec, progress)     every frame the game needs: {anim: {facing: [frames]}}, plus cell and pivot

Current animals: Great Tortoise, Mantis, Serpent, and the Great Cat and Great Ape (creatures.py).
Beta animals are the game's older hand-drawn bodies: they have no generated art yet, so the
builder sets up their gameplay only and the game draws them its old way.
"""
import os, sys, json, dataclasses, importlib, subprocess, tempfile, threading, time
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
SERPENT_DIR = _find('engines/serpent')
PALETTE_DIR = _find('engines/palettes', '../../assets/generated/palettes')

FACINGS = ('down', 'left', 'right', 'up', 'battle')
# The battle view (docs/battle-presentation-notes.md): turned 25 degrees from the front toward
# the left, the angle the tortoise art reviews call "battle". The game mirrors it for a beast on
# the player's side. All three current SDF engines render the dedicated battle row.
SIDES = FACINGS[:4]
BATTLE_YAW = -25
NICE = lambda s: str(s).replace('_', ' ').strip().capitalize() if s not in ('', None) else 'None'


def view_yaw(table, facing):
    """The yaw of a facing. The free camera's angle travels as the facing '@<degrees>', which is
    added to the engine's own table the first time it is asked for."""
    if facing.startswith('@'):
        table[facing] = float(facing[1:])
    return table[facing]


# Seen from high up, a beast reaches further past its feet than the engines' canvases allow for, so
# the free camera's frames are drawn on a canvas with this much more room on every side.
ROOM = 96


def room(facing):
    return ROOM if facing.startswith('@') else 0


def workers():
    """Render processes per send: every core (the renderers are single-threaded C)."""
    return max(1, os.cpu_count() or 1)


# A send renders the sheet and then the battle depth frames for the same spec. Engines that can
# render both in one parallel pass leave the depth frames here for add_battle_depth to pick up.
_BATTLE_CACHE = {}


def _key(kind, spec):
    return kind + ':' + json.dumps(spec, sort_keys=True, default=str)


def cached_battle_frames(kind, spec):
    return _BATTLE_CACHE.pop(_key(kind, spec), None)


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
        # First on the path: a worker process inherits a path where another engine's folder
        # (which has its own generate.py) can come before this one.
        if TORTOISE_DIR in sys.path:
            sys.path.remove(TORTOISE_DIR)
        sys.path.insert(0, TORTOISE_DIR)
        self.G = importlib.import_module('generate')
        from tortoise import necks, legs, claws, eyes, anatomy, materials, engine, paint, walk
        self.N, self.L, self.C, self.EY, self.A, self.M, self.E, self.P, self.W = necks, legs, claws, eyes, anatomy, materials, engine, paint, walk
        self.cat = self.G.CAT
        _use_gpu_for_tortoise()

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
        return self.P.render(model, view_yaw(self.yaw, facing))['rgba']

    def phase_frames(self, spec, phase, pitch):
        """Every facing of one walk phase (None = standing), plus its battle-view frame with depth."""
        rest = self.model(spec)
        model = rest if phase is None else self.W.model_at(rest, phase / 8, self.W.fit_gait(rest['spec']))
        sides = {fc: self.render(spec, fc, model) for fc in FACINGS}
        r = self.P.render(model, BATTLE_YAW, pitch=pitch)
        cap = r['cap']
        return sides, (r['rgba'], np.where(np.isfinite(cap['depth']), (cap['depth'] - 400.0) * cap['cam'].scale, np.inf))

    def sheet(self, spec, progress=None):
        if _gpu_active('tortoise'):
            return self._sheet_parallel(spec, progress)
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

    def _sheet_parallel(self, spec, progress=None):
        """With the GPU doing the marching, the Python per frame (posing, painting) is the cost:
        spread the walk phases over all cores. Same frames, same order."""
        from concurrent.futures import ProcessPoolExecutor, as_completed
        import multiprocessing as mp
        from add_battle_depth import PITCH
        phases = [None] + list(range(8))
        res = {}
        with ProcessPoolExecutor(max_workers=min(workers(), len(phases)), mp_context=mp.get_context('spawn'), initializer=_quiet_worker) as pool:
            futs = {pool.submit(_tortoise_job, spec, ph, PITCH): ph for ph in phases}
            for n, f in enumerate(as_completed(futs), 1):
                res[futs[f]] = f.result()
                if progress:
                    progress(n / len(phases))
        out = {'idle': {fc: [res[None][0][fc]] for fc in FACINGS},
               'move': {fc: [res[i][0][fc] for i in range(8)] for fc in FACINGS}}
        fps = {'idle': 1, 'move': 8 / 2.24}
        _BATTLE_CACHE[_key('tortoise', spec)] = {'idle': ([res[None][1]], 1.0), 'move': ([res[i][1] for i in range(8)], 8 / 2.24)}
        return {'anims': out, 'fps': fps}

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
        _use_gpu_for_mantis()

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
        s = self.spec_of(spec, anim, frame, view_yaw(self.yaw, facing))
        return self.G.render(s, pivot=pivot) if pivot is not None else self.G.render(s)

    def render(self, spec, facing='left'):
        return self.G.rgba(self.frame(spec, facing))

    anims = {'idle': 5.0, 'move': 10.0, 'scythe': 10.0, 'praying': 10.0}

    def battle_frame(self, spec, anim, i, pitch):
        """A battle-view frame at the battle camera's pitch, with its depth (add_battle_depth)."""
        N = sys.modules['mantis.engine']
        saved, N.PITCH = N.PITCH, pitch
        try:
            fr = self.frame(spec, 'battle', anim, i)
            return self.G.rgba(fr), np.where(np.isfinite(fr.depth), (fr.depth - 400.0) * N.SCALE, np.inf)
        finally:
            N.PITCH = saved

    def sheet(self, spec, progress=None):
        """Every frame, plus the battle depth frames, rendered across all cores at once.
        Each frame is rendered exactly as before; only the order of work changes."""
        from concurrent.futures import ProcessPoolExecutor
        import multiprocessing as mp
        from add_battle_depth import PITCH
        jobs = [('sheet', a, fc, i) for a in self.anims for fc in FACINGS for i in range(6)] + \
               [('battle', a, None, i) for a in self.anims for i in range(6)]
        res = {}
        with ProcessPoolExecutor(max_workers=workers(), mp_context=mp.get_context('spawn'), initializer=_quiet_worker) as pool:
            futs = {pool.submit(_mantis_job, spec, j, PITCH): j for j in jobs}
            from concurrent.futures import as_completed
            for n, f in enumerate(as_completed(futs), 1):
                res[futs[f]] = f.result()
                if progress:
                    progress(n / len(jobs))
        out = {a: {fc: [res[('sheet', a, fc, i)] for i in range(6)] for fc in FACINGS} for a in self.anims}
        _BATTLE_CACHE[_key('mantis', spec)] = {a: ([res[('battle', a, None, i)] for i in range(6)], fps) for a, fps in self.anims.items()}
        return {'anims': out, 'fps': {'idle': 5, 'move': 10, 'scythe': 10, 'praying': 10}}


def _gpu_module():
    """The Serpent engine's GPU marcher (engines/serpent/serpent_gpu), loaded by file so the
    Serpent engine's other modules stay out of this process."""
    if 'serpent_gpu' in sys.modules:
        return sys.modules['serpent_gpu']
    if SERPENT_DIR is None:
        return None
    import importlib.util
    spec = importlib.util.spec_from_file_location('serpent_gpu', os.path.join(SERPENT_DIR, 'serpent_gpu', '__init__.py'))
    mod = importlib.util.module_from_spec(spec)
    sys.modules['serpent_gpu'] = mod
    spec.loader.exec_module(mod)
    return mod


def gpu_name():
    """The card and driver the beasts are drawn on, or None."""
    try:
        g = _gpu_module()
        return g.name() if g else None
    except Exception:
        return None


def _use_gpu_for_tortoise():
    """On a machine with a GPU, run the Tortoise engine's tr() marcher there (tortoise/gpu). The
    engine's other C helpers (dome_y, shell_sample, ...) stay on the CPU. Engine code unchanged."""
    try:
        E = sys.modules['tortoise.engine']
        import importlib.util
        path = os.path.join(os.path.dirname(E.__file__), 'gpu', '__init__.py')
        if not os.path.exists(path):
            return
        spec = importlib.util.spec_from_file_location('tortoise_gpu', path)
        mod = importlib.util.module_from_spec(spec)
        sys.modules[spec.name] = mod            # so perf/bench.py can time it
        spec.loader.exec_module(mod)
        real = E.lib()
        tr = mod.renderer(E.DT, real.tr)
        if tr:

            class _Lib:
                def __getattr__(self, k):
                    return getattr(real, k)
            proxy = _Lib(); proxy.tr = tr; proxy.merged = getattr(tr, 'merged', None)
            E._lib = proxy
            _GPU_ON['tortoise'] = True
    except Exception as e:
        print('Tortoise GPU renderer unavailable:', e, file=sys.stderr, flush=True)


def _use_gpu_for_mantis():
    """The Mantis engine's C marcher is the same fr() as the Serpent's: on a machine with a GPU,
    hand it the GPU version (same pixels). The engine itself is unchanged."""
    try:
        N = sys.modules['mantis.engine']
        lib = N._load()
        g = _gpu_module()
        fr = g.renderer(N._DT, lib.fr) if (g and lib) else None
        if fr:
            class _Lib:
                pass
            proxy = _Lib(); proxy.fr = fr
            N._lib = proxy
    except Exception as e:
        print('Mantis GPU renderer unavailable:', e, file=sys.stderr, flush=True)


def _quiet_worker():
    for k in ('OPENBLAS_NUM_THREADS', 'OMP_NUM_THREADS', 'MKL_NUM_THREADS'):
        os.environ[k] = '1'


_worker_mantis = None
_worker_tortoise = None
_GPU_ON = {}


def _gpu_active(kind):
    return bool(_GPU_ON.get(kind))


def _tortoise_job(spec, phase, pitch):
    global _worker_tortoise
    if _worker_tortoise is None:
        _worker_tortoise = Tortoise()
    return _worker_tortoise.phase_frames(spec, phase, pitch)


def _mantis_job(spec, job, pitch):
    """One Mantis frame in a worker process (spawned, so it loads the engines itself)."""
    global _worker_mantis
    if _worker_mantis is None:      # only the Mantis engine: the worker needs nothing else
        _worker_mantis = Mantis()
    m = _worker_mantis
    kind, a, fc, i = job
    return m.G.rgba(m.frame(spec, fc, a, i)) if kind == 'sheet' else m.battle_frame(spec, a, i, pitch)


# ============================================================ Serpent

REPLY = '\x1ereply '           # marks the standing renderer's answers among whatever else it prints


class Serpent:
    """Approved articulated 3D SDF engine, isolated from the other engines' imports."""
    id = 'serpent'
    name = 'Great Serpent'
    status = 'current'
    game_base = 'serpent'
    cell = (500, 288)
    pivot = (250, 160)
    anims = {'idle': (10, 7), 'move': (8, 10), 'bite': (8, 12), 'crush': (6, 12)}

    def __init__(self):
        if SERPENT_DIR is None:
            raise RuntimeError('Great Serpent engine is missing')
        self.worker = os.path.join(SERPENT_DIR, 'builder_worker.py')
        # Generated from the same worker's catalog, not the obsolete layered sheet.
        with open(os.path.join(SERPENT_DIR, 'builder_catalog.json')) as f:
            self._options = json.load(f)
        self._server, self._asking = None, threading.Lock()

    def options(self):
        return self._options

    def _ask(self, mode, request, out):
        """One job for the renderer that stays running: starting Python and setting up the
        graphics card again for every picture took most of each picture's time."""
        line = json.dumps({'mode': mode, 'request': request, 'out': out}) + '\n'
        with self._asking:
            for attempt in (1, 2):              # a renderer that has died is started again, once
                if self._server is None or self._server.poll() is not None:
                    self._server = subprocess.Popen([sys.executable, self.worker, 'serve'], stdin=subprocess.PIPE,
                                                    stdout=subprocess.PIPE, text=True)
                try:
                    self._server.stdin.write(line)
                    self._server.stdin.flush()
                    for reply in self._server.stdout:
                        if reply.startswith(REPLY):
                            reply = json.loads(reply[len(REPLY):])
                            if 'error' in reply:
                                raise RuntimeError(reply['error'])
                            return reply['out']
                        print(reply, end='', flush=True)        # anything else the renderer says
                except OSError:
                    pass
                self._server.kill()
                self._server = None
        raise RuntimeError('Serpent renderer failed')

    def _call(self, mode, request, out=None, progress=None):
        cmd = [sys.executable, self.worker, mode]
        if out is not None:
            cmd += ['--out', out]
        if progress is None:
            return self._ask(mode, request, out)
        # For long sheets, poll completed files and show actual progress without
        # filling stdout/stderr pipes. Keep the worker isolated on Windows as well.
        total = sum(n for n, _ in self.anims.values()) * (len(FACINGS) + (mode == 'all'))
        count = lambda d: len([f for f in os.listdir(d) if f.endswith('.png')]) if os.path.isdir(d) else 0
        with tempfile.TemporaryFile(mode='w+t') as log:
            proc = subprocess.Popen(cmd, stdin=subprocess.PIPE, stdout=log, stderr=log, text=True)
            try:
                proc.stdin.write(json.dumps(request))
                proc.stdin.close()
                while proc.poll() is None:
                    progress(min(.99, (count(out) + count(os.path.join(out, 'depth'))) / total))
                    time.sleep(.5)
                if proc.returncode:
                    log.seek(0)
                    raise RuntimeError(log.read()[-4000:] or 'Serpent renderer failed')
                progress(1.0)
            finally:
                if proc.poll() is None:
                    proc.terminate()
                    proc.wait()

    def layers(self, spec, jobs):
        """Chimera parts (see builder_worker's 'layers'), rendered in one worker pass."""
        with tempfile.TemporaryDirectory(prefix='serpent_layers_') as out:
            self._call('layers', {'spec': spec, 'jobs': jobs}, out)
            result = []
            for n in range(len(jobs)):
                # closed at once: Windows won't delete the folder while a file in it is open
                with np.load(os.path.join(out, '%d.npz' % n)) as z:
                    result.append((z['rgba'], z['d'], tuple(int(v) for v in z['pivot']), json.loads(str(z['info']))))
            return result

    def random_spec(self, rng):
        return json.loads(self._call('random', {'seed': rng.getrandbits(64)}))

    def render(self, spec, facing='left'):
        with tempfile.TemporaryDirectory(prefix='serpent_preview_') as out:
            self._call('preview', {'spec': spec, 'facing': facing}, out)
            with Image.open(os.path.join(out, 'idle_%s_00.png' % facing)) as img:
                return np.array(img.convert('RGBA'))

    def renders(self, spec, facings):
        """The standing picture from several angles at once."""
        with tempfile.TemporaryDirectory(prefix='serpent_views_') as out:
            self._call('previews', {'spec': spec, 'facings': list(facings)}, out)
            result = []
            for f in facings:
                with Image.open(os.path.join(out, 'idle_%s_00.png' % f)) as img:
                    result.append(np.array(img.convert('RGBA')))
            return result

    def sheet(self, spec, progress=None):
        # The sheet and the battle depth frames in one worker pass ('all'), so all cores stay busy.
        with tempfile.TemporaryDirectory(prefix='serpent_sheet_') as out:
            self._call('all', {'spec': spec}, out, progress)
            frames = {a: {fc: [np.array(Image.open(os.path.join(out, '%s_%s_%02d.png' % (a, fc, i))).convert('RGBA'))
                              for i in range(n)] for fc in FACINGS} for a, (n, _) in self.anims.items()}
            _BATTLE_CACHE[_key('serpent', spec)] = self._read_depth(os.path.join(out, 'depth'))
        return {'anims': frames, 'fps': {a: fps for a, (_, fps) in self.anims.items()}}

    def _read_depth(self, out):
        frames = {}
        for a, (n, fps) in self.anims.items():
            fs = []
            for i in range(n):
                stem = os.path.join(out, '%s_battle_%02d' % (a, i))
                fs.append((np.array(Image.open(stem + '.png').convert('RGBA')), np.load(stem + '.npy')))
            frames[a] = (fs, fps)
        return frames

    def battle_frames(self, spec):
        cached = cached_battle_frames('serpent', spec)
        if cached is not None:
            return cached
        with tempfile.TemporaryDirectory(prefix='serpent_depth_') as out:
            self._call('depth', {'spec': spec}, out)
            return self._read_depth(out)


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
        from creatures import GreatCat, GreatApe, SacredCrane
        for cls in (Tortoise, Mantis, Serpent, GreatCat, GreatApe, SacredCrane):
            try:
                a = cls()
                _animals[a.id] = a
            except Exception as e:  # an engine that cannot load is left out, and says why
                print('Could not load %s: %r' % (cls.__name__, e))
        for base, name in BETAS:
            _animals.setdefault(base, Beta(base, name))
    return _animals

