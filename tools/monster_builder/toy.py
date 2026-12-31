"""The toy side of the Monster Builder: breeding, share codes, picture and GIF export, and the
bestiary's checklist. Nothing here draws a beast; the art generators do that (animals.py, chimera.py).
"""
import base64, io, json, os, random, re, sys, zlib
import numpy as np
from PIL import Image

import animals as AN
import chimera as CH
import chimera_parts as CP

SLOTS = list(CP.SLOTS[1:]) + list(CH.EXTRA)          # every part a chimera can swap or add
ID = re.compile(r'[a-z0-9_]{1,80}')


def _slot_donors(slot):
    return CH.DONORS[CH.EXTRA.get(slot, slot)]


# ------------------------------------------------------------------ cleaning a monster

def _ids(options):
    return [o['id'] for o in options]


def _num(v, lo, hi, default):
    try:
        v = float(v)
    except (TypeError, ValueError):
        return default
    return float(min(hi, max(lo, v))) if v == v else default


def clean_spec(kind, spec):
    """One animal's look, with only values its engine offers, and everything else at its default."""
    o = AN.animals()[kind].options()
    out = dict(o.get('defaults') or {})
    spec = spec if isinstance(spec, dict) else {}
    for p in list(o.get('parts', [])) + list(o.get('materials', [])):
        v = spec.get(p['key'])
        if v is not None and v in _ids(p['options']):
            out[p['key']] = v
    if spec.get('material') in _ids(o.get('whole', [])) + ['']:
        out['material'] = spec['material']
    for s in o.get('sliders', []):
        if s['key'] in spec:
            out[s['key']] = _num(spec[s['key']], s['min'], s['max'], s['default'])
    for m in o.get('multi', []):
        if isinstance(spec.get(m['key']), list):
            out[m['key']] = [x for x in _ids(m['options']) if x in spec[m['key']]]
    out['per_part'] = bool(spec.get('per_part'))
    return out


def kind_of(value, default):
    return value if isinstance(value, str) and value in CH.kinds() else default


def used_kinds(m):
    """Every animal that has a part in this monster, the body's first."""
    c = m.get('chimera')
    if not c:
        return [m['animal']]
    out = [c['body']]
    for k in [c['head'], *(c.get('parts') or {}).values()]:
        if k in CH.kinds() and k not in out:
            out.append(k)
    return out


def spec_of(m, kind):
    """The monster's look for one of its animals, or None if it has none of that animal."""
    if m.get('chimera'):
        return (m.get('specs') or {}).get(kind)
    return m.get('spec') if m.get('animal') == kind else None


def clean(m):
    """A monster from outside (a share code, the page) rebuilt from nothing but things we know.
    Raises ValueError when it isn't a monster."""
    if not isinstance(m, dict):
        raise ValueError('that is not a monster')
    c = m.get('chimera')
    name = str(m.get('name') or '')[:60]
    out = {'id': '', 'name': name, 'spec': {}, 'specs': {}, 'chimera': None, 'game': {}, 'come': True}
    if c:
        if not isinstance(c, dict) or kind_of(c.get('body'), None) is None:
            raise ValueError('it is built on a beast this Builder does not have')
        body = c['body']
        head = 'none' if c.get('head') == 'none' else kind_of(c.get('head'), body)
        parts, sizes = {}, {}
        got = c.get('parts') if isinstance(c.get('parts'), dict) else {}
        got_sizes = c.get('part_sizes') if isinstance(c.get('part_sizes'), dict) else {}
        for slot in SLOTS:
            v = got.get(slot)
            if v == 'none' and slot not in CH.EXTRA or v in _slot_donors(slot) and v in CH.kinds():
                parts[slot] = v
                if slot in got_sizes:
                    sizes[slot] = _num(got_sizes[slot], .25, 4.0, 1.0)
        offset = c.get('head_offset') if isinstance(c.get('head_offset'), list) and len(c['head_offset']) == 3 else [0, 0, 0]
        out.update(animal=body, chimera={'body': body, 'head': head,
                                         'head_size': None if c.get('head_size') is None else _num(c['head_size'], .25, 4.0, 1.0),
                                         'head_offset': [_num(v, -50, 50, 0.0) for v in offset],
                                         'parts': parts, 'part_sizes': sizes})
        specs = m.get('specs') if isinstance(m.get('specs'), dict) else {}
        out['specs'] = {k: clean_spec(k, specs.get(k)) for k in used_kinds(out)}
    else:
        if kind_of(m.get('animal'), None) is None:
            raise ValueError('it is a beast this Builder does not have')
        out.update(animal=m['animal'], spec=clean_spec(m['animal'], m.get('spec')))
    g = m.get('game') if isinstance(m.get('game'), dict) else {}
    for k in ('size', 'element', 'temperament', 'intelligence'):
        if isinstance(g.get(k), str):
            out['game'][k] = g[k][:30]
    for k in ('aspects', 'weaknesses'):
        if isinstance(g.get(k), list):
            out['game'][k] = [x[:30] for x in g[k] if isinstance(x, str)][:20]
    if isinstance(m.get('parents'), list):
        out['parents'] = [str(p)[:60] for p in m['parents']][:2]
        out['generation'] = int(_num(m.get('generation'), 1, 9999, 1))
    return out


# ------------------------------------------------------------------ share codes

PREFIX = 'MB1-'
LONGEST_CODE, LONGEST_JSON = 8000, 40000


def encode(m):
    m = clean(m)
    for kind in used_kinds(m):          # leave the defaults out: the reader's copy puts them back
        spec = spec_of(m, kind)
        base = AN.animals()[kind].options().get('defaults') or {}
        for k in [k for k, v in spec.items() if base.get(k) == v]:
            del spec[k]
    small = {k: v for k, v in m.items() if k not in ('id', 'come') and v not in (None, '', {}, [])}
    packed = zlib.compress(json.dumps(small, separators=(',', ':'), sort_keys=True).encode(), 9)
    return PREFIX + base64.urlsafe_b64encode(packed).decode().rstrip('=')


def decode(code):
    code = ''.join(str(code).split())           # chat apps wrap long codes
    if not code.startswith(PREFIX) or len(code) > LONGEST_CODE:
        raise ValueError('That is not a monster code. A code starts with %s.' % PREFIX)
    body = code[len(PREFIX):]
    try:
        d = zlib.decompressobj()
        raw = d.decompress(base64.urlsafe_b64decode(body + '=' * (-len(body) % 4)), LONGEST_JSON)
        if not d.eof or d.unconsumed_tail:
            raise ValueError('cut short')
        m = json.loads(raw)
    except (ValueError, zlib.error, RecursionError):
        raise ValueError('That code is damaged or incomplete. Copy the whole of it and try again.')
    return clean(m)


# ------------------------------------------------------------------ breeding

LEND_SWAP, LEND_OWN = .7, .25       # chance a parent passes on a swapped part, or lends its own
CARRY_MATERIAL = .4                 # chance the other parent's main material turns up on a part
MUTATION = .2


def _body(m):
    return m['chimera']['body'] if m.get('chimera') else m['animal']


def _head(m):
    return m['chimera']['head'] if m.get('chimera') else m['animal']


def _main_material(m):
    s = spec_of(m, _body(m)) or {}
    if not s.get('per_part') and s.get('material'):
        return s['material']
    for k, v in s.items():
        if (k.endswith('_material') or k.startswith('mat_') or k == 'material') and v not in ('', 'inherit', 'natural', 'neutral'):
            return v
    return ''


def _mix_spec(kind, a, b, rng):
    """One animal's genes, each taken from one parent or the other."""
    have = [s for s in (spec_of(a, kind), spec_of(b, kind)) if s]
    base = AN.animals()[kind].options().get('defaults') or {}
    if not have:
        return clean_spec(kind, base), [a, b]
    have = [clean_spec(kind, s) for s in have]
    child = {k: rng.choice(have)[k] if all(k in s for s in have) else rng.choice([s[k] for s in have if k in s])
             for k in set().union(*have)}
    child['per_part'] = any(s['per_part'] for s in have)
    return child, have


def _carry_material(kind, spec, donor, rng):
    """Put a parent's main material on one of this animal's parts, if the animal can wear it."""
    mat = _main_material(donor)
    slots = [p['key'] for p in AN.animals()[kind].options().get('materials', []) if mat and mat in _ids(p['options'])]
    if not slots:
        return
    if not spec.get('per_part'):            # keep what the whole body wore before splitting it up
        whole = spec.get('material')
        for p in AN.animals()[kind].options().get('materials', []):
            if whole and whole in _ids(p['options']):
                spec[p['key']] = whole
        spec['per_part'] = True
    spec[rng.choice(slots)] = mat


def _mutate(child, rng):
    """One thing neither parent had. Returns what happened."""
    kind = rng.choice(used_kinds(child))
    spec = spec_of(child, kind)
    o = AN.animals()[kind].options()
    name = AN.animals()[kind].name
    what = rng.choice(['material', 'part'] + (['limbs', 'head'] if child.get('chimera') else []))
    if what == 'material' and o.get('materials'):
        slot = rng.choice(o['materials'])
        mat = rng.choice([x for x in slot['options'] if x['id'] not in ('', 'inherit', 'natural', 'neutral')])
        if not spec.get('per_part'):
            whole = spec.get('material')
            for p in o['materials']:
                if whole and whole in _ids(p['options']):
                    spec[p['key']] = whole
            spec['per_part'] = True
        spec[slot['key']] = mat['id']
        return '%s %s turned to %s' % (name, slot['label'].lower(), mat['label'])
    if what == 'limbs':
        slot = rng.choice(list(CH.EXTRA))
        donor = rng.choice([k for k in used_kinds(child) if k in _slot_donors(slot)] or
                           [k for k in _slot_donors(slot) if k in CH.kinds()])
        child['chimera']['parts'][slot] = donor
        child['specs'].setdefault(donor, clean_spec(donor, None))
        return 'born with an extra pair of %s' % CH.EXTRA[slot]
    if what == 'head' and child['chimera']['head'] != 'none':
        big = rng.random() < .5
        child['chimera']['head_size'] = 1.9 if big else .6
        return 'born with an enormous head' if big else 'born with a tiny head'
    part = rng.choice([p for p in o['parts'] if len(p['options']) > 1])
    new = rng.choice([x for x in part['options'] if x['id'] != spec.get(part['key'])])
    spec[part['key']] = new['id']
    return 'a throwback: %s %s is %s' % (name, part['label'].lower(), new['label'])


def _workable(kind, spec, fallbacks):
    """The Tortoise engine refuses some combinations; fall back to a parent's look if so."""
    if kind != 'tortoise':
        return spec
    for s in [spec, *[f for f in fallbacks if isinstance(f, dict) and 'per_part' in f]]:
        try:
            AN.animals()[kind].model(s)
            return s
        except ValueError:
            pass
    return clean_spec(kind, None)


def _child(a, b, rng):
    pool = list(dict.fromkeys(used_kinds(a) + used_kinds(b)))
    if len(pool) == 1:                      # two of a kind breed true: the same animal, mixed looks
        kind = pool[0]
        child = {'id': '', 'name': '', 'animal': kind, 'specs': {}, 'chimera': None, 'game': {}, 'come': True}
        child['spec'], _ = _mix_spec(kind, a, b, rng)
    else:
        mum, dad = rng.sample([a, b], 2)
        body = _body(mum)
        head = _head(dad)
        if head == body and _head(mum) != body:
            head = _head(mum)
        parts, sizes = {}, {}
        for slot in SLOTS:
            p = rng.choice([a, b])
            c = p.get('chimera') or {}
            swap = (c.get('parts') or {}).get(slot)
            if swap:
                if swap != body or slot in CH.EXTRA:
                    if rng.random() < LEND_SWAP:
                        parts[slot] = swap
                        if slot in (c.get('part_sizes') or {}):
                            sizes[slot] = c['part_sizes'][slot]
            elif slot not in CH.EXTRA and _body(p) != body and _body(p) in _slot_donors(slot) and rng.random() < LEND_OWN:
                parts[slot] = _body(p)
        # two different monsters always make a chimera
        if head in (body, 'none') and not any(v not in (body, 'none') for v in parts.values()):
            head = rng.choice([k for k in pool if k != body])
        head_parent = next((p for p in (dad, mum) if p.get('chimera') and _head(p) == head), None)
        child = {'id': '', 'name': '', 'animal': body, 'spec': {}, 'specs': {}, 'game': {}, 'come': True,
                 'chimera': {'body': body, 'head': head,
                             'head_size': head_parent['chimera'].get('head_size') if head_parent else None,
                             'head_offset': [0, 0, 0], 'parts': parts, 'part_sizes': sizes}}
        for kind in used_kinds(child):
            spec, _ = _mix_spec(kind, a, b, rng)
            if rng.random() < CARRY_MATERIAL:
                others = [p for p in (a, b) if spec_of(p, kind) is None]
                if others:
                    _carry_material(kind, spec, others[0], rng)
            child['specs'][kind] = spec
    child['mutation'] = _mutate(child, rng) if rng.random() < MUTATION else ''
    for kind in used_kinds(child):
        fallbacks = [spec_of(a, kind), spec_of(b, kind)]
        fixed = _workable(kind, spec_of(child, kind), [clean_spec(kind, f) for f in fallbacks if f])
        if child.get('chimera'):
            child['specs'][kind] = fixed
        else:
            child['spec'] = fixed
    return child


def breed(a, b, count=4, seed=None):
    """A litter from two saved monsters."""
    a_clean, b_clean = clean(a), clean(b)
    rng = random.Random(seed)
    generation = 1 + max(a_clean.get('generation', 0), b_clean.get('generation', 0))
    parents = [a_clean['name'] or 'Unnamed', b_clean['name'] or 'Unnamed']
    out = []
    for _ in range(max(1, min(8, int(count)))):
        child = _child(a_clean, b_clean, rng)
        child.update(parents=parents, generation=generation)
        out.append(child)
    return out


# ------------------------------------------------------------------ pictures and GIFs

MOST_FRAMES, BIGGEST_SIDE = 120, 4096


def export_dir():
    if os.environ.get('MB_EXPORT_DIR'):
        return os.environ['MB_EXPORT_DIR']
    pictures = os.path.expanduser('~/Pictures')
    cloud = os.environ.get('OneDrive')          # Windows often moves Pictures into OneDrive
    if sys.platform.startswith('win') and cloud and os.path.isdir(os.path.join(cloud, 'Pictures')):
        pictures = os.path.join(cloud, 'Pictures')
    if os.path.isdir(pictures):
        return os.path.join(pictures, 'Monster Builder')
    return os.path.join(os.path.dirname(os.path.abspath(__file__)), 'exports')


def _free_path(folder, stem, ext):
    n, path = 1, os.path.join(folder, '%s.%s' % (stem, ext))
    while os.path.exists(path):
        n += 1
        path = os.path.join(folder, '%s_%d.%s' % (stem, n, ext))
    return path


def _gif(frames, path, fps):
    """One palette for every frame, so colours don't shimmer, and a clear background where the
    pictures have one."""
    stack = np.concatenate([np.asarray(f) for f in frames], axis=0)
    solid = stack[stack[..., 3] >= 128][:, :3]
    if not len(solid):
        raise ValueError('there is nothing in the picture')
    pal = Image.fromarray(solid[None, :, :]).quantize(255, method=Image.Quantize.MEDIANCUT, dither=Image.Dither.NONE)
    colours = (pal.getpalette() or [])[:255 * 3]
    colours += [0] * (768 - len(colours))
    out = []
    for f in frames:
        q = np.array(f.convert('RGB').quantize(palette=pal, dither=Image.Dither.NONE))
        q[np.asarray(f)[..., 3] < 128] = 255
        img = Image.fromarray(q, 'P')
        img.putpalette(colours)
        out.append(img)
    out[0].save(path, save_all=True, append_images=out[1:], loop=0, transparency=255, disposal=2,
                duration=max(20, int(round(1000.0 / fps))), optimize=False)


def export(req):
    """Pictures the page composed, at one screen pixel per art pixel; scaled up here without blur."""
    pngs = req.get('frames')
    if not isinstance(pngs, list) or not 1 <= len(pngs) <= MOST_FRAMES:
        raise ValueError('nothing to save')
    frames = [Image.open(io.BytesIO(base64.b64decode(p))).convert('RGBA') for p in pngs]
    w, h = frames[0].size
    if any(f.size != (w, h) for f in frames):
        raise ValueError('the frames are not all one size')
    scale = max(1, min(8, int(req.get('scale') or 1), BIGGEST_SIDE // max(w, h, 1)))
    frames = [f.resize((w * scale, h * scale), Image.Resampling.NEAREST) for f in frames]
    stem = re.sub(r'[^A-Za-z0-9 _-]+', '', str(req.get('name') or '')).strip()[:60] or 'monster'
    folder = export_dir()
    os.makedirs(folder, exist_ok=True)
    gif = req.get('kind') == 'gif'
    path = _free_path(folder, stem, 'gif' if gif else 'png')
    if gif:
        _gif(frames, path, _num(req.get('fps'), 1, 50, 8))
    else:
        frames[0].save(path)
    return {'path': path, 'w': w * scale, 'h': h * scale}


# ------------------------------------------------------------------ the bestiary's checklist

def checklist(monsters):
    """Which parts and materials the saved monsters have used, animal by animal."""
    good = []
    for m in monsters:
        try:
            good.append(clean(m))
        except ValueError:
            pass
    materials, used_materials = {}, set()
    out = []
    for kind in CH.kinds():
        o = AN.animals()[kind].options()
        specs = [s for s in (spec_of(m, kind) for m in good) if s is not None]
        groups = []
        for p in o.get('parts', []):
            seen = {s.get(p['key']) for s in specs}
            items = [{'label': x['label'], 'seen': x['id'] in seen} for x in p['options'] if x['id'] not in ('', 'none')]
            if items:
                groups.append({'label': p['label'], 'items': items})
        keys = [p['key'] for p in o.get('materials', [])]
        for x in list(o.get('whole', [])) + [x for p in o.get('materials', []) for x in p['options']]:
            if x['id'] not in ('', 'inherit', 'natural', 'neutral'):
                materials.setdefault(x['id'], x['label'])
        for s in specs:
            used_materials.update([s.get(k) for k in keys] if s.get('per_part') else [s.get('material')])
            used_materials.update(s.get('marks') or [])
        out.append({'name': AN.animals()[kind].name, 'groups': groups})
    items = [{'label': label, 'seen': mid in used_materials} for mid, label in sorted(materials.items(), key=lambda kv: kv[1])]
    return [{'name': 'Materials', 'groups': [{'label': 'Materials', 'items': items}]}] + out
