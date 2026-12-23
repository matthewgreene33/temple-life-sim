extends RefCounted
## Data tables for Great Beasts (great-beasts.md §2). Pure data, no behaviour.
## The generator in beast.gd stacks: base body + parts + one element + 1-3 aspects,
## exactly the Forgotten Beast multiplication trick (docs/reference/df-procedural-beasts-talk.md).
##
## Moves may NEED a part kind ("horn", "wing", "tail", "head", "leg", "arm", "mouth"). When every
## part of that kind is broken, the move is gone: sever the horn and it can't charge.

# ---------------------------------------------------------------- 2a. base bodies

# Travel width and standing height in unscaled sprite pixels, before size rolls.
# Mantis spans the walking feet (antennae bend). Serpents uncoil to pass through
# a gap. For legacy side drawings use the torso cross-section and standing pose
# in Beast._draw_body/_body_anchors, with wings folded and tails trailing.
const BODY_CLEARANCE := {
	"serpent": Vector2(20, 31), "cat": Vector2(32, 45),
	"ox": Vector2(40, 44), "bird": Vector2(36, 56),
	"ape": Vector2(40, 71), "toad": Vector2(68, 62),
	"centipede": Vector2(28, 22), "carp": Vector2(36, 48),
	"dragon": Vector2(28, 45), "mantis": Vector2(82, 72),
	"tortoise": Vector2(84, 64),
}

## shape: which drawing routine to use. speed: tiles per game minute. arrive: where it enters.
## parts: the parts every beast of this base has before extras are stacked on.
const BASES := {
	"serpent": {"name": "Serpent", "skill": 0.55, "speed": 2, "arrive": "gate", "shape": "serpent",
		"color": Color(0.33, 0.50, 0.24), "belly": Color(0.80, 0.75, 0.45), "covering": "scales",
		"parts": ["head", "body", "tail"],
		"moves": [{"name": "crushing coils", "anim": "crush", "verb": "crushes", "dmg": "bruise", "power": 1.3, "needs": "body"},
			{"name": "fangs", "anim": "bite", "verb": "bites", "dmg": "cut", "power": 1.2, "needs": "head", "aim": "head"}],
		"feel": "It moves like a river that has decided to be hungry."},
	"cat": {"name": "Great Cat", "skill": 0.7, "speed": 3, "arrive": "gate", "shape": "cat",
		"color": Color(0.80, 0.55, 0.20), "belly": Color(0.95, 0.88, 0.70), "covering": "fur",
		"parts": ["head", "body", "leg", "leg", "tail"],
		"moves": [{"name": "pounce", "anim": "pounce", "verb": "pounces on", "dmg": "bruise", "power": 1.5, "needs": "leg"},
			{"name": "claws", "anim": "claws", "verb": "rakes", "dmg": "cut", "power": 1.2, "needs": "leg"},
			{"name": "jaws", "anim": "bite", "verb": "bites", "dmg": "cut", "power": 1.3, "needs": "head"}],
		"feel": "It does not walk so much as pour itself over the wall."},
	"ox": {"name": "Ox", "skill": 0.45, "speed": 2, "arrive": "gate", "shape": "ox",
		"color": Color(0.35, 0.25, 0.20), "belly": Color(0.55, 0.45, 0.38), "covering": "fur",
		"parts": ["head", "body", "leg", "leg", "horn", "horn"],
		"moves": [{"name": "trample", "verb": "tramples", "dmg": "bruise", "power": 1.4, "needs": "leg"},
			{"name": "charge", "verb": "charges into", "dmg": "bruise", "power": 2.0, "needs": "horn", "effect": "stun"}],
		"feel": "The ground complains every time it takes a step."},
	"bird": {"name": "Great Bird", "skill": 0.6, "speed": 3, "arrive": "sky", "shape": "bird", "flies": true,
		"color": Color(0.85, 0.85, 0.80), "belly": Color(0.95, 0.95, 0.92), "covering": "feathers",
		"parts": ["head", "body", "wing", "wing", "leg"],
		"moves": [{"name": "talons", "verb": "rakes with its talons", "dmg": "cut", "power": 1.3, "needs": "leg"},
			{"name": "beak", "verb": "stabs", "dmg": "cut", "power": 1.4, "needs": "head", "aim": "eye"},
			{"name": "wing buffet", "verb": "buffets", "dmg": "bruise", "power": 1.1, "needs": "wing", "effect": "stun"}],
		"feel": "Its shadow arrives a moment before it does."},
	"ape": {"name": "Ape", "skill": 0.6, "speed": 2, "arrive": "gate", "shape": "ape",
		"color": Color(0.40, 0.36, 0.32), "belly": Color(0.65, 0.55, 0.48), "covering": "fur",
		"parts": ["head", "body", "arm", "arm", "leg"],
		"moves": [{"name": "fists", "anim": "punch", "verb": "pounds", "dmg": "bruise", "power": 1.4, "needs": "arm"},
			{"name": "thrown roof tile", "anim": "punch", "verb": "hurls a roof tile at", "dmg": "bruise", "power": 1.1, "needs": "arm"},
			{"name": "grab", "anim": "punch", "verb": "seizes", "dmg": "bruise", "power": 0.9, "needs": "arm", "effect": "stun"}],
		"feel": "It watches the temple the way a disciple watches a locked kitchen."},
	"toad": {"name": "Toad", "skill": 0.45, "speed": 1, "arrive": "gate", "shape": "toad",
		"color": Color(0.45, 0.42, 0.22), "belly": Color(0.85, 0.80, 0.60), "covering": "warts",
		"parts": ["head", "body", "leg", "leg", "mouth"],
		"moves": [{"name": "belly slam", "verb": "slams", "dmg": "bruise", "power": 1.5, "needs": "body"},
			{"name": "tongue lash", "verb": "lashes", "dmg": "bruise", "power": 1.0, "needs": "mouth"},
			{"name": "spit", "verb": "spits on", "dmg": "burn", "power": 1.1, "needs": "mouth"}],
		"feel": "It sits. It waits. It is very, very patient."},
	"centipede": {"name": "Centipede", "skill": 0.6, "speed": 3, "arrive": "gate", "shape": "centipede",
		"color": Color(0.55, 0.20, 0.12), "belly": Color(0.90, 0.60, 0.30), "covering": "plates",
		"parts": ["head", "body", "leg", "leg", "leg"],
		"moves": [{"name": "pincers", "verb": "pinches", "dmg": "cut", "power": 1.3, "needs": "head"},
			{"name": "hundred legs", "verb": "tramples", "dmg": "cut", "power": 0.9, "needs": "leg"}],
		"feel": "You hear it before you see it: a sound like rain on a roof, but walking."},
	"carp": {"name": "Carp", "skill": 0.4, "speed": 1, "arrive": "well", "shape": "carp",
		"color": Color(0.90, 0.45, 0.15), "belly": Color(0.98, 0.90, 0.75), "covering": "scales",
		"parts": ["head", "body", "tail", "fin"],
		"moves": [{"name": "tail slap", "verb": "slaps", "dmg": "bruise", "power": 1.4, "needs": "tail"},
			{"name": "gulp", "verb": "tries to swallow", "dmg": "bruise", "power": 1.2, "needs": "head", "effect": "stun"}],
		"feel": "It should not be able to fit in the well. It does."},
	"dragon": {"name": "Long Dragon", "skill": 0.8, "speed": 2, "arrive": "sky", "shape": "dragon", "flies": true, "rare": true,
		"color": Color(0.25, 0.45, 0.55), "belly": Color(0.85, 0.80, 0.55), "covering": "scales",
		"parts": ["head", "body", "leg", "leg", "tail", "horn", "horn", "whiskers"],
		"moves": [{"name": "claws", "verb": "claws", "dmg": "cut", "power": 1.4, "needs": "leg"},
			{"name": "coiling body", "verb": "coils round", "dmg": "bruise", "power": 1.3, "needs": "body"},
			{"name": "storm roar", "verb": "roars a gale at", "dmg": "bruise", "power": 1.2, "needs": "head", "effect": "stun"}],
		"feel": "Clouds follow it. Rain starts and stops as it breathes."},
	"mantis": {"name": "Mantis", "skill": 0.75, "speed": 3, "arrive": "gate", "shape": "mantis",
		"color": Color(0.45, 0.65, 0.25), "belly": Color(0.75, 0.85, 0.45), "covering": "plates",
		"parts": ["head", "body", "arm", "arm", "leg"],
		"moves": [{"name": "scythe arms", "anim": "scythe", "verb": "scythes", "dmg": "cut", "power": 1.6, "needs": "arm"},
			{"name": "praying strike", "anim": "praying", "verb": "strikes", "dmg": "cut", "power": 1.2, "needs": "arm", "effect": "combo"}],
		"feel": "It holds its blades together as if it were praying. It is not praying."},
	# Only comes as a hand-made monster from the Monster Builder (tools/monster_builder), whose art
	# generator draws it; the Season's own rolls never pick it ("custom_only").
	"tortoise": {"name": "Great Tortoise", "skill": 0.5, "speed": 1, "arrive": "gate", "shape": "tortoise", "custom_only": true,
		"color": Color(0.45, 0.42, 0.30), "belly": Color(0.75, 0.68, 0.48), "covering": "shell",
		"parts": ["head", "body", "leg", "leg", "leg", "leg", "tail"],
		"moves": [{"name": "snapping beak", "verb": "snaps at", "dmg": "cut", "power": 1.5, "needs": "head"},
			{"name": "shell charge", "verb": "rams its shell into", "dmg": "bruise", "power": 1.7, "needs": "body", "effect": "stun"},
			{"name": "stamp", "verb": "stamps on", "dmg": "bruise", "power": 1.3, "needs": "leg"}],
		"armor": 0.25,
		"feel": "It has been walking towards the temple for a hundred years. Today it arrived."},
}

## How much damage a part can take, and its display name, by kind.
const PART_KINDS := {
	"head": {"name": "head", "hp": 1.4, "vital": true},
	"body": {"name": "body", "hp": 3.0, "vital": true},
	"leg": {"name": "leg", "hp": 1.0},
	"arm": {"name": "arm", "hp": 1.0},
	"tail": {"name": "tail", "hp": 0.9},
	"horn": {"name": "horn", "hp": 0.6},
	"eye": {"name": "eye", "hp": 0.3},
	"wing": {"name": "wing", "hp": 0.8},
	"mouth": {"name": "mouth", "hp": 0.7},
	"fin": {"name": "fin", "hp": 0.5},
	"whiskers": {"name": "whiskers", "hp": 0.3},
	"tusk": {"name": "tusk", "hp": 0.6},
	"spines": {"name": "spines", "hp": 0.7},
	"mane": {"name": "mane", "hp": 0.6},
	"face": {"name": "human face", "hp": 0.8},
}

# ---------------------------------------------------------------- 2b. parts (stacked)

## add: parts added. word: name word. Moves/passives as in aspects. slot: only one extra per slot.
## not: bases that can't take this.
const EXTRAS := {
	"two_heads": {"slot": "heads", "add": ["head"], "word": "Two-Headed", "skill": 0.05,
		"move": {"name": "second head", "verb": "bites", "dmg": "cut", "power": 1.1, "needs": "head", "effect": "combo"},
		"note": "It has two heads, and they argue."},
	"three_heads": {"slot": "heads", "add": ["head", "head"], "word": "Three-Headed", "skill": 0.1,
		"move": {"name": "three mouths", "verb": "bites from three sides at", "dmg": "cut", "power": 1.2, "needs": "head", "effect": "combo"},
		"note": "Three heads. One of them is always watching you."},
	"nine_heads": {"slot": "heads", "add": ["head", "head", "head", "head", "head", "head", "head", "head"], "word": "Nine-Headed", "skill": 0.2, "rare": true,
		"move": {"name": "nine mouths", "verb": "lunges with every head at", "dmg": "cut", "power": 1.4, "needs": "head", "effect": "combo"},
		"note": "Nine heads. Cut one off and the others look relieved."},
	"human_face": {"slot": "face", "add": ["face"], "word": "Human-Faced", "ability": "mimic",
		"note": "It has a human face. It smiles. It calls people by name in their mother's voice."},
	"one_eye": {"slot": "eyes", "eyes": 1, "word": "One-Eyed", "note": "One great eye, unblinking."},
	"three_eyes": {"slot": "eyes", "eyes": 3, "word": "Three-Eyed", "skill": 0.05, "note": "A third eye opens in its forehead."},
	"six_eyes": {"slot": "eyes", "eyes": 6, "word": "Six-Eyed", "skill": 0.1, "note": "Six eyes, two of them always shut."},
	"spine_eyes": {"slot": "eyes", "eyes": 2, "spine_eyes": true, "word": "Back-Eyed", "ability": "unsurprised", "skill": 0.1,
		"note": "A row of eyes runs down its spine. Nobody sneaks up on it."},
	"horn": {"slot": "horns", "add": ["horn"], "word": "Horned", "not": ["ox", "dragon"],
		"move": {"name": "horn", "verb": "gores", "dmg": "cut", "power": 1.8, "needs": "horn"},
		"note": "A great horn juts from its head."},
	"antlers": {"slot": "horns", "add": ["horn", "horn"], "word": "Antlered", "antlers": true, "not": ["ox", "dragon"],
		"move": {"name": "antler rake", "verb": "rakes its antlers across", "dmg": "cut", "power": 1.5, "needs": "horn"},
		"note": "Branching antlers, hung with old prayer ribbons."},
	"fox_tails": {"slot": "tails", "add": ["tail", "tail", "tail", "tail", "tail", "tail"], "word": "Seven-Tailed", "fox_tails": true, "evasion": 0.08,
		"move": {"name": "tail fan", "verb": "fans its tails in the face of", "dmg": "bruise", "power": 0.9, "needs": "tail", "effect": "stun"},
		"note": "Seven tails, and none of them sit still."},
	"scorpion_tail": {"slot": "tails", "add": ["tail"], "word": "Stinging", "scorpion": true,
		"move": {"name": "stinger", "verb": "stings", "dmg": "internal", "power": 1.6, "needs": "tail", "poison": true},
		"note": "A scorpion's tail curls over its back, dripping."},
	"hand_tail": {"slot": "tails", "add": ["tail"], "word": "Hand-Tailed", "hand_tail": true,
		"move": {"name": "tail hand", "verb": "grabs with its tail-hand", "dmg": "bruise", "power": 1.0, "needs": "tail", "effect": "stun"},
		"note": "Its tail ends in a human hand. The hand waves."},
	"extra_legs": {"slot": "limbs", "add": ["leg", "leg"], "word": "Six-Legged", "not": ["serpent", "carp"], "note": "Too many legs for its body."},
	"human_arms": {"slot": "limbs", "add": ["arm", "arm"], "word": "Long-Armed", "not": ["ape", "mantis"],
		"move": {"name": "long arms", "verb": "grabs and throws", "dmg": "bruise", "power": 1.3, "needs": "arm", "effect": "stun"},
		"note": "Two long human arms hang from its chest."},
	"wings": {"slot": "wings", "add": ["wing", "wing"], "word": "Winged", "flies": true, "not": ["bird", "dragon"],
		"move": {"name": "wing beat", "verb": "beats its wings at", "dmg": "bruise", "power": 1.1, "needs": "wing", "effect": "stun"},
		"note": "Wings, too small for it, but they work."},
	"tusks": {"slot": "mouth", "add": ["tusk", "tusk"], "word": "Tusked",
		"move": {"name": "tusks", "verb": "rips with its tusks", "dmg": "cut", "power": 1.5, "needs": "tusk"},
		"note": "Yellow tusks as long as a disciple's leg."},
	"belly_mouth": {"slot": "mouth", "add": ["mouth"], "word": "Belly-Mouthed",
		"move": {"name": "belly mouth", "verb": "bites with the mouth in its belly", "dmg": "cut", "power": 1.4, "needs": "mouth"},
		"note": "There is a second mouth in its belly. It is the hungrier one."},
	"spines": {"slot": "back", "add": ["spines"], "word": "Spined", "ability": "thorns", "note": "Spines along its back. Hitting it hurts."},
	"shell": {"slot": "back", "word": "Shelled", "armor": 0.25, "shell": true, "note": "A great shell on its back turns blows."},
	"stone_plates": {"slot": "covering", "word": "Stone-Plated", "armor": 0.3, "cover": "stone", "note": "Stone plates instead of skin."},
	"bark": {"slot": "covering", "word": "Bark-Skinned", "armor": 0.15, "cover": "bark", "note": "Its skin is bark, with moss in the cracks."},
	"bones": {"slot": "covering", "word": "Flayed", "cover": "bones", "note": "Its ribs show through. It doesn't seem to mind."},
	"mane": {"slot": "mane", "add": ["mane"], "word": "Maned", "mane": true, "note": "A wild mane, matted with burrs."},
	"whiskers": {"slot": "mane", "add": ["whiskers"], "word": "Whiskered", "not": ["dragon"], "note": "Long whiskers that taste the air."},
}

# ---------------------------------------------------------------- 2c. element (one per beast)

## phase: for the five-phase cycle (martial_arts.gd). weak_dmg/resist_dmg: damage multipliers.
const ELEMENTS := {
	"fire": {"name": "Fire", "phase": "fire", "tint": Color(0.95, 0.40, 0.10), "glow": Color(1.0, 0.55, 0.1, 0.30),
		"move": {"name": "fire breath", "verb": "breathes fire on", "dmg": "burn", "power": 1.5, "needs": "head"},
		"ability": "burning_steps", "weak_dmg": "chill", "resist_dmg": "burn", "weakness": "water",
		"omen": "Scorched grass on the lower path, in the shape of footprints."},
	"water": {"name": "Frost", "phase": "water", "tint": Color(0.70, 0.88, 1.0), "glow": Color(0.6, 0.85, 1.0, 0.20),
		"move": {"name": "frost breath", "verb": "breathes frost on", "dmg": "chill", "power": 1.4, "needs": "head"},
		"ability": "freeze_well", "weak_dmg": "burn", "resist_dmg": "chill", "weakness": "fire",
		"omen": "The stream below the temple froze overnight. It is not winter."},
	"wood": {"name": "Thicket", "phase": "wood", "tint": Color(0.30, 0.45, 0.20), "glow": Color(0, 0, 0, 0),
		"move": {"name": "grasping roots", "verb": "drags roots around", "dmg": "bruise", "power": 1.2, "needs": "body", "effect": "stun"},
		"ability": "wild_growth", "weak_dmg": "cut", "resist_dmg": "bruise", "weakness": "",
		"omen": "Bamboo shoots pushed up through the stone steps in one night."},
	"metal": {"name": "Bronze", "phase": "metal", "tint": Color(0.70, 0.55, 0.30), "glow": Color(0, 0, 0, 0), "armor": 0.15,
		"move": {"name": "blade hair", "verb": "shakes blade-hair over", "dmg": "cut", "power": 1.3, "needs": "body"},
		"ability": "bell_ring", "weak_dmg": "burn", "resist_dmg": "cut", "weakness": "",
		"omen": "Something rang like a bell in the valley all night. There is no bell there."},
	"earth": {"name": "Stone", "phase": "earth", "tint": Color(0.55, 0.50, 0.42), "glow": Color(0, 0, 0, 0), "armor": 0.1,
		"move": {"name": "tremor", "verb": "stamps a tremor under", "dmg": "bruise", "power": 1.3, "needs": "leg", "effect": "stun"},
		"ability": "tremors", "weak_dmg": "", "resist_dmg": "bruise", "weakness": "",
		"omen": "Teacups rattle on the shelf. Small stones roll uphill."},
	"mist": {"name": "Mist", "phase": "water", "tint": Color(0.80, 0.82, 0.85), "glow": Color(0.9, 0.9, 0.95, 0.25), "evasion": 0.15,
		"move": {"name": "smothering fog", "verb": "smothers", "dmg": "internal", "power": 1.1, "needs": "body"},
		"ability": "fog", "weak_dmg": "", "resist_dmg": "cut", "weakness": "wind",
		"omen": "Fog that does not lift at noon, and moves against the wind."},
	"plague": {"name": "Plague", "phase": "earth", "tint": Color(0.55, 0.65, 0.30), "glow": Color(0.5, 0.7, 0.2, 0.18),
		"move": {"name": "plague breath", "verb": "coughs sickness on", "dmg": "internal", "power": 1.2, "needs": "head", "poison": true},
		"ability": "rot", "weak_dmg": "burn", "resist_dmg": "", "weakness": "herb",
		"omen": "The rice in the lower village rotted in the storehouse overnight."},
	"thunder": {"name": "Thunder", "phase": "fire", "tint": Color(0.95, 0.95, 1.0), "glow": Color(1.0, 1.0, 0.6, 0.28),
		"move": {"name": "lightning", "verb": "calls lightning down on", "dmg": "burn", "power": 1.7, "needs": "head", "effect": "stun"},
		"ability": "storm", "weak_dmg": "", "resist_dmg": "internal", "weakness": "",
		"omen": "Lightning struck the same pine three times. There was no storm."},
	"jade": {"name": "Jade", "phase": "metal", "tint": Color(0.55, 0.85, 0.65), "glow": Color(0.6, 1.0, 0.7, 0.20),
		"move": {"name": "qi hunger", "verb": "drinks the qi out of", "dmg": "internal", "power": 1.2, "needs": "head", "effect": "drain"},
		"ability": "eat_qi", "weak_dmg": "bruise", "resist_dmg": "internal", "weakness": "",
		"omen": "The meditators wake tired. Their qi feels thin, like watered soup."},
	"ink": {"name": "Ink", "phase": "water", "tint": Color(0.10, 0.10, 0.12), "glow": Color(0, 0, 0, 0.35), "evasion": 0.1,
		"move": {"name": "brush stroke", "verb": "smears black ink over", "dmg": "chill", "power": 1.3, "needs": "body", "effect": "stun"},
		"ability": "only_in_reflection", "weak_dmg": "", "resist_dmg": "", "weakness": "mirror",
		"omen": "Something moved in the well's reflection. Nothing moved above it."},
}

# ---------------------------------------------------------------- 2c-bis. aspects (1-3 per beast)

const ASPECTS := {
	"darkness": {"word": "Darkness", "tint": Color(0.12, 0.08, 0.18), "aura": Color(0.05, 0.0, 0.1, 0.35), "evasion": 0.15,
		"ability": "snuff_lanterns", "weak": ["lantern", "sunlight"], "glow_eyes": true,
		"note": "Shadows cling to it. Lanterns gutter as it passes."},
	"vampire": {"word": "Vampire", "tint": Color(0.88, 0.82, 0.84), "fangs": true, "veins": true,
		"move": {"name": "drinking bite", "verb": "drinks from", "dmg": "cut", "power": 1.2, "needs": "head", "effect": "drain"},
		"weak": ["garlic", "peach_wood"], "note": "Pale, red-veined. Its bite heals it."},
	"bone": {"word": "Bone", "tint": Color(0.88, 0.85, 0.75), "armor": 0.15, "resist": "cut", "ribs": true,
		"weak": ["salt"], "note": "Exposed bone rattles when it moves. Blades skid off."},
	"burning": {"word": "Burning", "tint": Color(0.95, 0.45, 0.10), "aura": Color(1.0, 0.5, 0.1, 0.25), "embers": true,
		"move": {"name": "burning touch", "verb": "sets fire to", "dmg": "burn", "power": 1.4, "needs": "body"},
		"ability": "burning_steps", "weak": ["water"], "note": "It glows like a forge. It leaves fire behind."},
	"frost": {"word": "Frost", "tint": Color(0.75, 0.90, 1.0), "icicles": true,
		"move": {"name": "frost breath", "verb": "breathes frost on", "dmg": "chill", "power": 1.4, "needs": "head"},
		"ability": "freeze_well", "weak": ["fire"], "note": "Icicles hang from its spines. The air goes cold around it."},
	"plague": {"word": "Plague", "tint": Color(0.55, 0.65, 0.30), "boils": true,
		"move": {"name": "festering bite", "verb": "bites, festering,", "dmg": "internal", "power": 1.1, "needs": "head", "poison": true},
		"ability": "rot", "weak": ["herb"], "note": "Boils and flies. The food in the kitchen spoils as it passes."},
	"ghost": {"word": "Ghost", "tint": Color(0.80, 0.90, 1.0), "translucent": true, "ghost": true,
		"weak": ["bell", "peach_wood"], "note": "You can see the wall through it. Ordinary blows pass through."},
	"jade": {"word": "Jade", "tint": Color(0.55, 0.85, 0.65), "no_organics": true, "poison_immune": true,
		"move": {"name": "qi hunger", "verb": "drinks the qi out of", "dmg": "internal", "power": 1.1, "needs": "head", "effect": "drain"},
		"ability": "eat_qi", "weak": ["mirror"], "note": "Carved from living jade. It has no blood to spill."},
	"mother": {"word": "Mother", "belly": true, "ability": "spawn_young",
		"move": {"name": "swarm of young", "verb": "sends its young swarming over", "dmg": "cut", "power": 0.8, "needs": "body", "swarm": true},
		"weak": ["firecrackers"], "note": "Its belly is swollen. Small copies of it scuttle underneath."},
	"weeping": {"word": "Weeping", "tears": true, "ability": "sorrow_cry",
		"weak": ["laughter"], "note": "It weeps as it walks. Its cry makes the bravest want to go home."},
	"thousand_eye": {"word": "Thousand-Eye", "rare": 0.3, "eyes_everywhere": true, "skill": 0.15, "ability": "unsurprised",
		"weak": ["mirror"], "note": "Eyes everywhere, all over it. It sees everything coming."},
	"golden": {"word": "Golden", "tint": Color(0.95, 0.80, 0.30), "aura": Color(1.0, 0.85, 0.3, 0.15), "value": 3.0,
		"weak": ["red"], "note": "Its hide is gold. Several disciples are doing arithmetic."},
}

# ---------------------------------------------------------------- 2f. weaknesses

## use: how a fighter uses it once it's known. flinch: what the beast does. mult: damage multiplier.
## A weakness can also be found by WATCHING (it reacts to something by chance) or by RESEARCH.
const WEAKNESSES := {
	"firecrackers": {"name": "firecrackers", "use": "throws a string of firecrackers at", "flinch": "shrieks and cringes from the bangs", "mult": 1.3},
	"bell": {"name": "the Great Bell", "use": "runs to ring the Great Bell at", "flinch": "writhes as the bell tolls", "mult": 1.6},
	"red": {"name": "the colour red", "use": "waves a red festival banner at", "flinch": "shies from the red cloth", "mult": 1.3},
	"peach_wood": {"name": "peach wood", "use": "strikes with a peach-wood staff at", "flinch": "smokes where the peach wood touched it", "mult": 1.8},
	"mirror": {"name": "mirrors", "use": "holds up a bronze mirror to", "flinch": "sees itself and recoils", "mult": 1.5},
	"rooster": {"name": "a rooster's crow", "use": "makes the kitchen rooster crow at", "flinch": "flinches at the crowing", "mult": 1.3},
	"salt": {"name": "salt", "use": "throws a fistful of kitchen salt at", "flinch": "hisses where the salt lands", "mult": 1.5},
	"herb": {"name": "mugwort smoke", "use": "waves burning mugwort at", "flinch": "chokes on the mugwort smoke", "mult": 1.5},
	"garlic": {"name": "garlic", "use": "throws a braid of garlic at", "flinch": "gags at the garlic", "mult": 1.4},
	"sunlight": {"name": "sunlight", "use": "", "flinch": "squints and slows in the daylight", "mult": 1.0},
	"lantern": {"name": "lantern light", "use": "swings a lit lantern at", "flinch": "shrinks from the lantern", "mult": 1.4},
	"name": {"name": "its own name, spoken aloud", "use": "shouts its true name at", "flinch": "freezes, as if struck", "mult": 2.0},
	"laughter": {"name": "being made to laugh", "use": "tells a terrible joke to", "flinch": "makes a noise that might be a laugh, and loses heart", "mult": 1.4},
	"water": {"name": "water", "use": "hurls a bucket from the well at", "flinch": "steams and hisses", "mult": 1.6},
	"fire": {"name": "fire", "use": "swings a burning torch at", "flinch": "steams and drips", "mult": 1.6},
	"wind": {"name": "a strong wind", "use": "flaps a great winnowing fan at", "flinch": "tatters in the gust", "mult": 1.5},
	"cut_horn": {"name": "losing its horn", "use": "", "flinch": "", "mult": 1.0},
}
## Weaknesses any beast may draw in addition to its aspects' and element's.
const COMMON_WEAKNESSES := ["firecrackers", "bell", "red", "peach_wood", "mirror", "rooster", "salt", "herb", "name", "laughter", "sunlight"]

# ---------------------------------------------------------------- 2d. size

## The first size is the smallest and the default, and its word is left out of the name.
## "scale" is how big the beast is drawn; "might" scales its part health and trophies, and
## "toughness" how hard it is to wear down, so a bigger look doesn't by itself make fights harder.
const SIZES := {
	"huge": {"name": "Huge", "scale": 1.35, "might": 1.0, "toughness": 3.0, "weight": 70},
	"colossal": {"name": "Colossal", "scale": 1.8, "might": 1.35, "toughness": 4.5, "weight": 25},
	"giant": {"name": "Giant", "scale": 2.4, "might": 1.8, "toughness": 7.0, "weight": 5},
}

# ---------------------------------------------------------------- 2e. mind

const TEMPERAMENTS := {
	"territorial": {"text": "territorial", "stay": 300.0, "aggression": 1.0, "target": "nearest", "tame": 0.0, "want": "territory"},
	"hungry": {"text": "hungry", "stay": 200.0, "aggression": 1.2, "target": "weakest", "tame": 0.1, "want": "food"},
	"cunning": {"text": "cunning", "stay": 240.0, "aggression": 0.9, "target": "alone", "tame": 0.05, "want": "gold"},
	"curious": {"text": "curious", "stay": 180.0, "aggression": 0.6, "target": "nearest", "tame": 0.6, "want": "incense"},
	"vengeful": {"text": "vengeful", "stay": 260.0, "aggression": 1.3, "target": "wounder", "tame": 0.0, "want": "revenge"},
	"sorrowful": {"text": "sorrowful", "stay": 160.0, "aggression": 0.5, "target": "nearest", "tame": 0.3, "want": "young"},
}
const INTELLIGENCE := {"dumb": 5, "clever": 3, "speaking": 2}

## What a speaking beast asks for, and what it costs the temple to give it.
const WANTS := {
	"food": {"ask": "Give me the meat of the lower village goats. All of them. Then I go.", "price": "a season's goats", "pay": "the Refectory's meat store"},
	"territory": {"ask": "This mountain was mine before your bells. Ring them less, and I sleep.", "price": "a quieter temple", "pay": "a promise to ring the bell only at dawn"},
	"gold": {"ask": "Shiny. Give me the shiny, and I forget the way here.", "price": "the donation box", "pay": "the temple's donation box"},
	"incense": {"ask": "The smoke. The sweet smoke. Burn it for me, every day, and I am friend.", "price": "incense every day", "pay": "a stick of incense burned for it each dawn"},
	"revenge": {"ask": "One of you hurt me. Give me that one.", "price": "a disciple", "pay": ""},
	"young": {"ask": "You took my little ones. Give them back and I go. I go and I never come.", "price": "its young", "pay": "the strange eggs found under the Woodshed"},
	"qi": {"ask": "Let me drink from your meditators. A little. Only a little.", "price": "the meditators' qi", "pay": "a night of the inner disciples' qi"},
}

# ---------------------------------------------------------------- 2g. names, legends and omens

const PLACES := ["West Gorge", "Second Waterfall", "the Lower Village", "Old Salt Road", "Broken Pine Ridge", "the Bamboo Sea",
	"Three-Grave Hill", "Cold Spring", "the Abandoned Kiln", "Weeping Willow Ford", "Ninth Bend", "Black Tile Temple Ruins"]
const MOODS := ["Grief", "Hunger", "Laughing", "Sleepless", "Sulking", "Lonely", "Furious", "Polite", "Shameless", "Gentle"]
const TITLE_FORMS := ["The %s %s %s of %s", "Lady %s Who %s at Night", "Old %s %s of %s", "The %s %s That Eat %s"]
const SING := ["Sing", "Weep", "Knock", "Count Graves", "Laugh", "Call Names"]
const EATS := ["Bells", "Lanterns", "Goats", "Disciples", "Dumplings", "Prayers"]

const ORIGINS := ["was a temple guardian statue, until the temple fell", "hatched from an egg found in a lightning-struck tree",
	"is a magistrate's pet that grew too big for the cage", "was born the night the old Abbot died",
	"crawled out of the river when the dam broke", "has always lived on the mountain; the temple is the newcomer",
	"was a disciple of this temple once, who studied the Forbidden Shelf"]
const DEEDS := ["ate the ferryman's ox", "pulled down the shrine at the crossroads", "stole a bride's sedan chair (with the bride)",
	"froze the mill wheel solid", "followed the salt merchants for three days and then ate the salt", "chased a monk into a well, and waited",
	"knocked on every door in the lower village, very politely"]

## Tracks by base body, for omens (great-beasts.md §3: "strange tracks found by foragers").
const TRACKS := {
	"serpent": "a groove in the mud as wide as a cart", "cat": "paw prints the size of a rice bowl, claws out",
	"ox": "hoofprints sunk deep in the stone path", "bird": "a feather as long as a broom", "ape": "handprints on the outside of the wall, high up",
	"toad": "a round flattened patch of grass, and slime", "centipede": "hundreds of tiny holes in a line, like stitches",
	"carp": "fish scales the size of plates around the well", "dragon": "clouds that circle the peak and will not leave",
	"mantis": "bamboo cut clean at shoulder height, a whole grove of it",
	"tortoise": "footprints like millstones, and a path where the trees were pushed aside",
}
const LIVESTOCK := ["Three goats gone from the lower village. Only the bells were found.", "A farmer's ox was found in a tree.",
	"The chickens at the foot of the steps will not stop screaming.", "The lower village dogs all ran away in the same direction.",
	"A porter dropped his load on the path and ran. He will not say what he saw."]
