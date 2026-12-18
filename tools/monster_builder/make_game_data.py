"""Writes game_data.json: the gameplay choices the builder's Game tab offers, read from the game's
own scripts/beast_data.gd (bodies, sizes, elements, aspects, extra parts, minds, weaknesses).
Run again whenever beast_data.gd changes:  python tools/monster_builder/make_game_data.py"""
import json, os, re

HERE = os.path.dirname(os.path.abspath(__file__))
SRC = os.path.join(HERE, '..', '..', 'scripts', 'beast_data.gd')


def table(text, name):
    """{key: {field: value}} for the simple string/number fields of one const table."""
    m = re.search(r'^const %s := \{\n(.*?)^\}' % name, text, re.S | re.M)
    if not m:
        return {}
    body, out = m.group(1), {}
    for km in re.finditer(r'^\t"([a-z_0-9]+)": (\{|\d+)', body, re.M):
        key = km.group(1)
        if km.group(2) != '{':
            out[key] = {'weight': int(km.group(2))}
            continue
        start = km.end()
        nxt = re.search(r'^\t"[a-z_0-9]+": ', body[start:], re.M)
        chunk = body[start:start + nxt.start()] if nxt else body[start:]
        fields = {}
        for f in ('name', 'word', 'text', 'note', 'feel', 'slot'):
            fm = re.search(r'"%s": "([^"]*)"' % f, chunk)
            if fm:
                fields[f] = fm.group(1)
        out[key] = fields
    return out


def main():
    t = open(SRC, encoding='utf-8').read()
    data = {
        'bases': {k: v.get('name', k) for k, v in table(t, 'BASES').items()},
        'sizes': {k: v.get('name', k) for k, v in table(t, 'SIZES').items()},
        'elements': {k: v.get('name', k) for k, v in table(t, 'ELEMENTS').items()},
        'aspects': {k: v.get('word', k) for k, v in table(t, 'ASPECTS').items()},
        'aspect_notes': {k: v.get('note', '') for k, v in table(t, 'ASPECTS').items()},
        'extras': {k: v.get('word', k) for k, v in table(t, 'EXTRAS').items()},
        'extra_notes': {k: v.get('note', '') for k, v in table(t, 'EXTRAS').items()},
        'temperaments': {k: v.get('text', k) for k, v in table(t, 'TEMPERAMENTS').items()},
        'intelligence': re.findall(r'"([a-z]+)": \d', re.search(r'const INTELLIGENCE := \{(.*?)\}', t).group(1)),
        'weaknesses': {k: v.get('name', k) for k, v in table(t, 'WEAKNESSES').items() if k != 'cut_horn'},
    }
    json.dump(data, open(os.path.join(HERE, 'game_data.json'), 'w'), indent=1)
    print({k: len(v) for k, v in data.items()})


if __name__ == '__main__':
    main()
