"""Eye styles for the cats: the shape of the opening and what is inside it. Colour and material stay their own
choices. The ten spirit designs are the Great Tortoise's own, drawn by its code on the cat's eyes."""
import numpy as np

from tortoise.eyes import FANTASY_EYES, shade_supernatural

# name: (eyeball size, how high the upper lid arches, how far it slants down toward the nose)
NATURAL = {'slit': (1.0, .60, 0), 'round': (1.05, .66, 0), 'wide': (1.28, .88, 0), 'hooded': (1.05, .30, 0),
           'fierce': (1.08, .50, .34), 'bead': (.85, .80, 0), 'ringed': (1.15, .72, 0), 'glow': (1.1, .66, .12)}
SPIRIT = tuple(FANTASY_EYES)
STYLES = (*NATURAL, *SPIRIT)


def size(style):
    return NATURAL[style][0] if style in NATURAL else 1.3


def shade(rgb, e, style, u, v, deep, iris, ramp, light, shut, blind=False):
    """Paint the eye pixels `e`; u runs outward and v up, -1..1 across the eyeball. Returns the pixels that take
    the glint. `ramp` recolours a spirit design when a colour or material was chosen for the eyes."""
    spirit = style not in NATURAL
    _, arch, slant = NATURAL.get(style, (0, .72, .12 if style != 'jade_dragon' else .3))
    v2 = v - .22 * u                                      # cat eyes tilt up toward the outer corner
    almond = arch * np.sqrt(np.clip(1 - (u * u) * .72, 0, 1))
    lid = almond + .04 + np.minimum(u, 0) * slant
    open_ = e & (v2 < lid) & (v2 > -almond - .16) & (not shut)
    a, b = u + .06, (v2 + .04) * 1.15
    r = np.hypot(a, b)
    rgb[e] = (30, 16, 12)                                 # the liner
    rgb[open_] = deep
    if blind:                                             # clouded over: no pupil, nothing to catch the light
        rgb[open_] = (178, 190, 200)
        rgb[open_ & (r < .62)] = (206, 216, 222)          # a faint ghost of the iris under the film
        rgb[open_ & (np.abs(r - .62) < .1)] = (146, 160, 174)
        return open_ & False
    ball = open_ & (r * r < .42)
    if spirit:
        design = FANTASY_EYES[style]
        colours = np.array([tuple(bytes.fromhex(k)) for k in design.colors.split()], np.uint8)
        rgb[open_] = colours[0] if ramp is None else ramp[1]
        disc = open_ & (r < .92)
        rgb[disc] = colours[np.clip(np.floor(3 * light[disc]).astype(int), 0, 2)]
        rgb[disc & (r > .72)] = colours[0]
        shade_supernatural(rgb, disc, open_, a / .86, b / .86, r / .86, u, light, design.mode)
        if ramp is not None:                              # same design, cut from the chosen colour
            lum = rgb[disc] @ np.array((.3, .59, .11))
            rgb[disc] = np.asarray(ramp, np.uint8)[np.clip((lum / 256 * len(ramp)).astype(int), 0, len(ramp) - 1)]
        return disc & (v2 > .05) if style != 'heartless_void' else open_ & False
    if style == 'glow':                                   # no pupil at all: light from inside
        rgb[open_] = iris
        rgb[open_ & (r < .42)] = tuple(int(x * .35 + 255 * .65) for x in iris)
        return open_ & False
    if style == 'bead':
        rgb[ball] = (14, 6, 6)
        rgb[open_ & ~ball] = iris
        return open_ & (r < .5) & (v2 > .05)
    rgb[ball] = iris
    if style == 'ringed':
        rgb[ball & (r > .46)] = deep
        rgb[open_ & (np.abs(r - .72) < .14)] = iris
    pupil = {'slit': np.abs(a) < .13 + .08 * (1 - np.abs(v2) * 1.6).clip(0, 1), 'round': r < .34, 'wide': r < .32,
             'hooded': r < .30, 'fierce': np.abs(a) < .17, 'ringed': r < .24}[style]
    rgb[open_ & pupil & (np.abs(v2 + .02) < .48)] = (14, 6, 6)
    return ball & (v2 > .05)
