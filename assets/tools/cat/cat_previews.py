"""Review pictures for the Great Cat, made from the built sheets (assets/generated/beasts/cat).
Not used by the game. Rolls here copy beast_look.gd's rules but use Python's own random
numbers, so a seed here is not the same cat as that seed in the game.

  python3 assets/tools/cat/cat_previews.py OUT_DIR
writes cat_base.png, cat_anims.png, cat_rolls.png, cat_buildup.png and one GIF per animation.
"""
import json
import random
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))   # the shared tools in assets/tools
import palettes as P

ART = Path(__file__).resolve().parents[2] / "generated/beasts/cat"
SHEET = json.loads((ART / "sheet.json").read_text())
W, H = SHEET["cell"]
ROWS = [(r["anim"], r["facing"]) for r in SHEET["rows"]]
BG = (46, 50, 58)
_png = {}
_rows = {}

NATURAL = ["natural", "natural_brown", "natural_black", "natural_red", "natural_slate"]
ASPECTS = ["golden", "jade", "ghost", "bone", "thousand_eye", "burning", "darkness", "vampire", "frost", "plague"]
ELEMENTS = ["burning", "frost", "thicket", "bronze", "stone", "mist", "plague", "thunder", "jade", "ink"]
EYE_STYLES = ["slit", "round", "compound", "socket", "glow", "fire", "frost", "thunder", "mist", "jade", "ink", "plague"]


def cell(layer, anim, facing, f):
    if layer not in _png:
        _png[layer] = np.asarray(Image.open(ART / f"{layer}.png"))[..., 0]
    r = ROWS.index((anim, facing))
    g = _png[layer][r * H:(r + 1) * H, f * W:(f + 1) * W]
    return np.where(g > 0, g // 16, 0)


def colours(mat, row):
    if mat not in _rows:
        _rows[mat] = P.beast_rows(mat if mat in P.BEAST_ASPECTS else "natural")
    return np.array([c[:3] for c in _rows[mat][row][0]], np.uint8)


def layers(look):
    """The same choice of layers as beast_look.gd layers_of()."""
    mat, head, tail = look["material"], look["head"], look.get("tail", "")
    want = {"body": mat, "head_" + head: mat}
    if tail:
        want[tail] = mat
    for shape, m in look["patterns"].values():
        want[shape] = m
        if tail:
            want[f"{shape}__{tail}"] = m

    def on_all(L, m):
        want[L] = m
        if L in SHEET["head_looks"]:
            want[f"{L}__{head}"] = m
        if tail and L in SHEET["tail_looks"]:
            want[f"{L}__{tail}"] = m
    if look.get("surface"):
        on_all("surf_" + look["surface"], mat)
        on_all("cracks_" + look["surface"], look["filler"])
    for o, m in look.get("overlays", []):
        on_all(o, m)
    if look.get("flames"):
        want["flames"] = "burning"
    for p in look["parts"]:
        want[f"{p}__{head}" if p in SHEET["head_parts"] else p] = mat
    want[f"mouth__{head}"] = mat
    want["claws"] = mat
    if look.get("eyes"):
        want[f"{look['eyes']}__{head}"] = mat
    out = []
    for L in SHEET["layers"]:
        if L in want:
            row = SHEET["palette_layer"][L]
            out.append((L, want[L], "eyes_" + look.get("eye_style", "slit") if row == "eyes" else row))
    return out


def draw(look, anim="idle", facing="down", f=0):
    img = np.zeros((H, W, 3), np.uint8) + np.array(BG, np.uint8)
    for L, mat, row in layers(look):
        idx = cell(L, anim, facing, f)
        img = np.where((idx > 0)[..., None], colours(mat, row)[idx], img)
    return img


def plain(**kw):
    look = dict(material="natural_brown", head="round", tail="tail_long", patterns={}, parts=[], eyes="eyes_2",
                eye_style="slit", surface="", filler="natural_brown", overlays=[], flames=False)
    look.update(kw)
    return look


def roll(seed):
    """A random cat by beast_look.gd's rules: one material is the hide, the rest leave marks."""
    g = random.Random(seed)
    mats = []
    if g.random() < .35:
        mats.append(g.choice(ASPECTS))
    if g.random() < .15:
        mats.append(g.choice(["stone", "thicket", "bone"]))
    if g.random() < .55:
        mats.append(g.choice(ELEMENTS))
    mats = list(dict.fromkeys(mats)) or [g.choice(NATURAL)]
    if g.random() < .5 and mats[0] not in NATURAL:
        mats.insert(0, g.choice(NATURAL))
    table = SHEET["materials"]
    mat, marks = mats[0], mats[1:]
    filler = next((m for m in marks if table.get(m, {}).get("fills")), mat)
    overlays = []
    for m in mats:
        info = table.get(m, {})
        for o in info.get("overlays" if m == mat else "mark_overlays", info.get("overlays", [])):
            overlays.append((o, m))
    tinted = [m for m in marks if m != "ghost" and not table.get(m, {}).get("overlays")]
    patterns = {}
    for kind, chance in (("stripes", .45), ("spots", .3), ("belly", .7)):
        shape = g.choice(SHEET["patterns"][kind])
        m, on = mat, g.random() < chance
        if tinted:
            m, on = tinted.pop(0), True
        if on:
            patterns[kind] = (shape, m)
    parts = []
    extra = g.sample(["horn", "horns", "spines", "wings", "mane", "fox", None, None, None], 2)
    if "horn" in extra or "horns" in extra:
        parts.append(f"{'horns' if 'horns' in extra else 'horn'}_{g.choice(SHEET['horn_styles'])}")
    if "spines" in extra:
        parts.append("spines_" + g.choice(SHEET["spine_styles"]))
    if "wings" in extra:
        parts.append("wings_" + g.choice(SHEET["wing_styles"]))
    if "mane" in extra:
        parts.append("mane")
    tail = "tail_fox" if "fox" in extra else "tail_" + g.choice(["long", "plume", "curl"])
    return dict(material=mat, head=g.choice(SHEET["heads"]), tail=tail, patterns=patterns, parts=parts,
                eyes=g.choice(["eyes_2"] * 6 + ["eyes_1", "eyes_3", "eyes_6"]), eye_style=g.choice(EYE_STYLES[:5] * 3 + EYE_STYLES),
                surface=table.get(mat, {}).get("surface", ""), filler=filler, overlays=overlays,
                flames="burning" in mats)


def label(img, text, scale):
    im = Image.fromarray(img).resize((img.shape[1] * scale, img.shape[0] * scale), Image.NEAREST)
    d = ImageDraw.Draw(im)
    d.text((6, 4), text, fill=(225, 225, 225))
    return np.asarray(im)


def grid(tiles, cols):
    rows = [np.concatenate(tiles[i:i + cols] + [np.zeros_like(tiles[0])] * (cols - len(tiles[i:i + cols])), 1)
            for i in range(0, len(tiles), cols)]
    return np.concatenate(rows, 0)


def describe(look):
    bits = [look["head"] + " head", look["tail"][5:] + " tail", look["material"].replace("natural_", "")]
    bits += [s for s, _ in look["patterns"].values()] + look["parts"]
    if look["eyes"] != "eyes_2":
        bits.append(look["eyes"].replace("_", " "))
    return ", ".join(bits)


def main(out):
    out = Path(out)
    out.mkdir(parents=True, exist_ok=True)
    base = plain(patterns={"belly": ("belly_pale", "natural_brown")})
    Image.fromarray(grid([label(draw(base, "idle", d), d, 3) for d in ("down", "left", "right", "up")], 4)).save(out / "cat_base.png")
    anims = []
    for a in ("idle", "move", "pounce", "claws", "bite"):
        anims += [label(draw(base, a, "left", f), f"{a} {f}" if f == 0 else str(f), 2) for f in range(6)]
    Image.fromarray(grid(anims, 6)).save(out / "cat_anims.png")
    for a in ("idle", "move", "pounce", "claws", "bite"):
        frames = [Image.fromarray(np.concatenate([draw(base, a, d, f) for d in ("down", "left")], 1)).resize((W * 2 * 3, H * 3), Image.NEAREST)
                  for f in range(6)]
        fps = SHEET["rows"][ROWS.index((a, "down"))]["fps"]
        frames[0].save(out / f"cat_{a}.gif", save_all=True, append_images=frames[1:], duration=int(1000 / fps), loop=0)
    rolls = [roll(s) for s in range(101, 117)]
    tiles = [label(np.concatenate([draw(lk, "idle", "down"), draw(lk, "idle", "left")], 1), describe(lk), 2) for lk in rolls]
    Image.fromarray(grid(tiles, 4)).save(out / "cat_rolls.png")
    steps = [("plain body", plain(material="natural_red", head="broad", parts=[], eyes="", tail="tail_plume")),
             ("+ eyes and mouth", plain(material="natural_red", head="broad", tail="tail_plume")),
             ("+ belly, tiger stripes", plain(material="natural_red", head="broad", tail="tail_plume",
                                               patterns={"belly": ("belly_bib", "natural_red"), "stripes": ("stripes_tiger", "natural_red")})),
             ("+ mane", None), ("+ ram horns", None), ("+ frill", None), ("+ bat wings", None),
             ("+ bronze hide (Metal)", None), ("+ burning (Fire)", None)]
    look = steps[2][1]
    for i, (name, lk) in enumerate(steps):
        if lk is None:
            look = json.loads(json.dumps(look))
            if "mane" in name:
                look["parts"].append("mane")
            if "horns" in name:
                look["parts"].append("horns_ram")
            if "frill" in name:
                look["parts"].append("spines_frill")
            if "wings" in name:
                look["parts"].append("wings_bat")
            if "bronze" in name:
                look.update(material="bronze", surface="metal", filler="bronze", overlays=[["ovl_gilt", "bronze"]])
                look["patterns"] = {k: (s, "bronze") for k, (s, m) in look["patterns"].items()}
            if "burning" in name:
                look.update(filler="burning", flames=True, eye_style="fire", overlays=look["overlays"] + [["flames", "burning"]])
            steps[i] = (name, look)
        else:
            look = lk
    tiles = [label(np.concatenate([draw(lk, "idle", "down"), draw(lk, "idle", "left")], 1), name, 2) for name, lk in steps]
    Image.fromarray(grid(tiles, 3)).save(out / "cat_buildup.png")
    return out


if __name__ == "__main__":
    print(main(sys.argv[1] if len(sys.argv) > 1 else "/tmp/cat_previews"))
