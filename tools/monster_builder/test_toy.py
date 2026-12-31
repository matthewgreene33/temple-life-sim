"""Breeding, share codes and export. Run: python tools/monster_builder/test_toy.py"""
import base64, io, os, random, tempfile
from PIL import Image
import monster_builder as MB
import toy as T
import chimera as CH

KINDS = CH.kinds()


def monster(kind, seed, name=''):
    random.seed(seed)
    return {'id': 'x', 'name': name, 'animal': kind, 'spec': T.clean_spec(kind, MB.roll(kind, True)), 'specs': {}, 'chimera': None, 'game': {}}


parents = [monster(k, i, k.title()) for i, k in enumerate(KINDS)]

# two different monsters always make a chimera, over many litters and generations
for seed in range(150):
    rng = random.Random(seed)
    a, b = rng.sample(parents, 2)
    litter = T.breed(a, b, 4, seed)
    for c in litter:
        assert c['chimera'] and len(T.used_kinds(c)) >= 2, c
        assert c['chimera']['body'] in (a['animal'], b['animal'])
        assert c['id'] == '' and c['generation'] == 1
        assert set(T.used_kinds(c)) <= set(c['specs'])
    grand = T.breed(litter[0], rng.choice(parents), 4, seed)
    assert all(c['chimera'] and c['generation'] == 2 for c in grand)
print('different monsters: always chimeras')

# two of a kind breed true
for seed in range(40):
    kind = KINDS[seed % len(KINDS)]
    for c in T.breed(monster(kind, seed), monster(kind, seed + 1000), 4, seed):
        assert c['chimera'] is None or set(T.used_kinds(c)) == {kind} or c.get('mutation'), c
        assert c['animal'] == kind
print('two of a kind: breed true')

# share codes bring back the same monster, and nothing else
kids = [c for s in range(30) for c in T.breed(*random.Random(s).sample(parents, 2), count=2, seed=s)]
longest = 0
for m in parents + kids:
    code = T.encode(m)
    longest = max(longest, len(code))
    want = T.clean(m)
    got = T.decode('  ' + code[:40] + '\n' + code[40:])
    assert got == want, (got, want)
print('share codes: round trip, longest', longest)
for bad in ('', 'hello', 'MB1-', 'MB1-!!!!', T.encode(parents[0])[:50], 'MB1-' + 'A' * 9000,
            'MB1-' + base64.urlsafe_b64encode(__import__('zlib').compress(b'[' * 30000)).decode(),
            'MB1-' + base64.urlsafe_b64encode(__import__('zlib').compress(b'{"animal":"../x"}')).decode()):
    try:
        T.decode(bad)
        raise AssertionError('accepted ' + bad[:60])
    except ValueError:
        pass
evil = T.clean(dict(parents[0], id='../../oops', extra='x', spec={'legs': '<script>'}))
assert evil['id'] == '' and 'extra' not in evil and evil['spec']['legs'] != '<script>'
try:
    MB.library_path('../oops')
    raise AssertionError('path escaped')
except ValueError:
    pass
print('bad codes and ids: refused')

# locked genes survive a roll
for kind in KINDS:
    first = MB.roll(kind, True)
    key = next(iter(k for k, v in first.items() if isinstance(v, str) and v))
    assert all(MB.roll(kind, True, {key: first[key]})[key] == first[key] for _ in range(5))
print('locks: kept')

# export: PNG keeps its clear background, GIF moves, both scale up without blur
with tempfile.TemporaryDirectory() as tmp:
    os.environ['MB_EXPORT_DIR'] = tmp
    frames = []
    for x in (2, 8):
        im = Image.new('RGBA', (16, 12), (0, 0, 0, 0))
        im.paste((200, 30, 30, 255), (x, 3, x + 4, 7))
        buf = io.BytesIO()
        im.save(buf, 'PNG')
        frames.append(base64.b64encode(buf.getvalue()).decode())
    r = T.export({'kind': 'png', 'frames': frames[:1], 'scale': 4, 'name': '../Bad: name'})
    png = Image.open(r['path'])
    assert os.path.dirname(r['path']) == tmp and png.size == (64, 48) and png.getpixel((0, 0))[3] == 0 and png.getpixel((8, 12))[3] == 255
    g = Image.open(T.export({'kind': 'gif', 'frames': frames, 'scale': 2, 'fps': 8, 'name': 'walk'})['path'])
    assert g.n_frames == 2 and g.size == (32, 24)
    g.seek(1)
    second = g.convert('RGBA')
    assert second.getpixel((4, 6))[3] == 0 and second.getpixel((16, 6))[:3] == (200, 30, 30)
    again = T.export({'kind': 'gif', 'frames': frames, 'name': 'walk'})['path']
    assert again.endswith('walk_2.gif')
print('export: ok')

# a few babies actually render
for c in T.breed(parents[0], parents[1], 2, 5) + T.breed(parents[3], parents[4], 1, 9):
    assert MB.preview({'monster': c, 'facing': 'battle'})['png']
print('babies render')
