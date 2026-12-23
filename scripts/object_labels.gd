extends RefCounted
## What every placed thing is called when you click on it (systems-map.md §24c).
##
## Every name that can go into map.objects needs an entry here: "bed", or "prop:lantern_post"
## for a tileset prop (the "prop:" part is dropped before lookup). tests/test_labels.gd fails
## for any object a temple places, or any furniture a building or the tileset can ask for,
## that has no entry, so a new tile or prop can't come in unlabelled.
##
##   name -> [what it's called, one line about it]

const LABELS := {
	# The Hall and the sleeping quarters
	"statue": ["The Holy Focus", "What the temple is built around."],
	"altar": ["Altar", "Offerings, incense and the day's flowers are set out here."],
	"pillar": ["Pillar", "A lacquered red column holding up the Hall's roof."],
	"cushion": ["Meditation cushion", "A round straw cushion, worn flat by long sittings."],
	"bed": ["Bed", "A plank bed with a pillow and quilt. A small chest stands beside it."],
	"cot": ["Cot", "A narrow cot for the sick or a tired guest."],
	"seat": ["Bench seat", "Where the disciples sit to eat."],
	"table": ["Table", "A long low table."],
	"desk": ["Writing desk", "Brushes, an inkstone and somebody's half-finished copying."],
	"screen": ["Paper screen", "A folding screen of oiled paper on a wooden frame."],
	"chest": ["Chest", "A wooden chest with an iron hasp."],
	"secret_door": ["Wall panel", "Plain wooden panelling."],
	# The courtyard
	"board": ["Notice board", "Rules, work orders and gossip pinned up for all to read."],
	"burner": ["Incense burner", "A bronze cauldron of ash and smouldering sticks."],
	"well": ["Well", "Cold water from deep in the mountain."],
	"dummy": ["Wooden dummy", "A post man with wooden arms. Strike it to train your striking."],
	"plum_post": ["Plum-blossom post", "One of five posts set out like a plum blossom. Balance on them to train your footwork."],
	"stone_lock": ["Stone weights", "Stone padlocks for swinging and lifting. They train strength."],
	"tree": ["Tree", "An old tree, older than most of the temple."],
	"spirit_wall": ["Spirit wall", "A screen wall inside the gate. Evil spirits only travel in straight lines."],
	"bridge": ["Bridge", "Wooden planks over the water."],
	"rock": ["Boulder", "A mossy boulder nobody has bothered to move."],
	"plot": ["Garden bed", "Turned earth for growing vegetables and herbs."],
	"herb": ["Herb bed", "Rows of medicinal herbs."],
	"cabbage": ["Cabbage bed", "Cabbages, radishes and a few stubborn weeds."],
	"grave": ["Grave", "A low mound and a stone with a name cut into it."],
	"garden_pavilion": ["Pavilion", "An open eight-sided pavilion with a stone table, out of the rain."],
	"paving": ["Paving stones", "Smooth flagstones for watching the sky."],
	"stage": ["Stage", "A raised wooden platform for performances and debates."],
	"armillary": ["Armillary sphere", "Bronze rings for reading the stars and the calendar."],
	"watch_post": ["Watch post", "A raised platform for keeping an eye on the road."],
	"lantern": ["Lantern", "A stone lantern on a post."],
	# The rare places some temples have (temple_traits.gd)
	"relic_pagoda": ["Relic pagoda", "Seven storeys of brick and tile over a casket of relics."],
	"cave_rock": ["Cave mouth", "Bare rock where the grounds run into the mountain."],
	"cave_mouth": ["Cave shrine", "A dark cleft in the rock, smoke-stained from old incense."],
	"waterfall": ["Waterfall", "Cold water spilling down the rock. The ledge below is always wet."],
	"railing": ["Railing", "A low stone railing. Beyond it, a long way down."],
	# Kitchen, woodshed and stores
	"stove": ["Stove", "A brick stove with two iron pots."],
	"woodpile": ["Woodpile", "Split firewood stacked to dry."],
	"broom_cabinet": ["Broom cabinet", "A tall plank cabinet. Brooms go back in it after chores, in theory."],
	"tool_chest": ["Tool chest", "Buckets, a hoe, a rake, a hatchet, and whatever else got thrown in."],
	"log": ["Chopping log", "A stump for splitting firewood, axe marks all over it."],
	"lumber": ["Lumber", "Planks and beams waiting for repairs."],
	"tool_rack": ["Tool rack", "Saws, chisels, mallets and adzes."],
	"rice_sack": ["Rice sacks", "Sacks of rice stacked off the floor away from the mice."],
	"tub": ["Bathtub", "A big wooden tub for hot baths."],
	"bucket": ["Buckets", "Wooden buckets for hauling water."],
	# The buildings the gods ask for
	"shelf": ["Scripture shelves", "Bundles of sutras and scrolls."],
	"herb_shelf": ["Herb shelves", "Drawers and baskets of dried roots and leaves."],
	"herb_cabinet": ["Herb cabinet", "A cabinet of a hundred little drawers, each labelled."],
	"pill_furnace": ["Pill furnace", "A bronze furnace for refining medicine."],
	"cane_rack": ["Cane rack", "Bamboo canes for punishments."],
	"bench": ["Bench", "A plain wooden bench."],
	"weapon_rack": ["Weapon rack", "Staves, spears and practice swords."],
	"sword_stand": ["Sword stand", "A lacquered stand where a famous blade is displayed for all to admire."],
	"coal": ["Coal heap", "Charcoal for the forge."],
	"forge": ["Forge", "A charcoal forge with leather bellows."],
	"anvil": ["Anvil", "An iron anvil on a stump."],
	"jar_shelf": ["Jar shelves", "Sealed jars of minerals, powders and things best not opened."],
	"furnace": ["Alchemy furnace", "A three-legged cauldron for refining elixirs."],
	"tablet": ["Ancestor tablets", "Wooden tablets bearing the names of the honoured dead."],
	"bone_niche": ["Bone niche", "A niche holding the bones of departed masters."],
	"ledger_shelf": ["Ledger shelves", "The temple's accounts and visitor books."],
	"great_bell": ["The Great Bell", "A bronze bell taller than a man. It rings to end the Season."],
	"great_drum": ["The Great Drum", "A huge drum that beats the hours of the night."],
	"small_altar": ["Water altar", "A small altar to the spirits of the water."],
	# Tileset props scattered around the courtyard (map.objects "prop:<name>")
	"banner": ["Banner", "A tall silk banner bearing the temple's name."],
	"guardian": ["Guardian statue", "A stone guardian scowling at anyone who comes up the steps."],
	"lantern_post": ["Lantern post", "A tall wooden post with a paper lantern at the top."],
	"lantern_string": ["Hanging lanterns", "A string of red paper lanterns between two posts."],
	"big_tree": ["Great tree", "A huge old tree, its roots heaving up the paving."],
	"bush": ["Bush", "A rounded shrub."],
	"hedge": ["Hedge", "A clipped hedge."],
	"stele": ["Stone stele", "A carved tablet recording some deed of the temple's past."],
	"barrel": ["Barrel", "A wooden barrel."],
	"jar": ["Storage jar", "A big glazed jar of pickles or rainwater."],
	"tea_table": ["Tea table", "A low table out in the yard, for tea and gossip."],
	"crates": ["Crates", "Wooden crates of supplies."],
	"hay": ["Hay", "A bale of hay."],
	"cart": ["Cart", "A two-wheeled handcart."],
	"signpost": ["Signpost", "Points the way down the mountain."],
	"signboard": ["Signboard", "A carved board with the temple's name."],
	"fence": ["Fence", "A low stone fence."],
	"pagoda": ["Pagoda", "A five-storey pagoda keeping relics safe."],
	"shrine": ["Shrine", "A small gold-roofed shrine."],
	"urns": ["Stone urns", "A pair of stone urns."],
	"urn": ["Stone urn", "A stone urn."],
	"logs": ["Logs", "A pile of logs."],
	"branches": ["Branches", "A bundle of branches for kindling."],
	"bench_half": ["Bench", "A short wooden bench."],
	"notice_board": ["Notice board", "Duty rotas, lectures and lost-item notices are pinned here."],
	"herb_bed": ["Herb bed", "Rows of medicinal herbs."],
	"cabbage_head": ["Cabbage bed", "Broad-leaved greens for the kitchen."],
	"altar_shrine": ["Altar shrine", "A tall shrine with an altar for offerings."],
	"lantern_anchor": ["Lantern post", "A tall wooden post with a paper lantern at the top."],
	# Filler tiles that belong to a wider prop next to them (the far post of a lantern string,
	# the sides of a pagoda). main.gd resolves these to the prop they belong to.
	"none": ["", ""],
}


## The registry key for a map.objects value: "prop:lantern_post" -> "lantern_post".
static func key(what: String) -> String:
	return what.substr(5) if what.begins_with("prop:") else what


static func has_label(what: String) -> bool:
	return LABELS.has(key(what))


static func title(what: String) -> String:
	var k := key(what)
	if LABELS.has(k):
		return LABELS[k][0]
	return k.replace("_", " ").capitalize()   # never "the ground" for something that's there


static func blurb(what: String) -> String:
	return LABELS.get(key(what), ["", ""])[1]


## What the bare tile is when nothing stands on it. (The room goes on the line under it.)
static func ground_title(map, t: Vector2i) -> String:
	if not map.in_bounds(t):
		return "Mountainside"
	if t in map.training_spots:
		return "Training Yard practice tile"
	match int(map.kind[map.idx(t)]):
		map.FLOOR:
			return "Wooden floor" if map.room_at(t) != "courtyard" else "Paving"
		map.WALL:
			return "Wall"
		map.WATER:
			return "Water"
		map.ROCK:
			return "Mountainside"
	if map.bridge_tiles.has(t):
		return "Bridge"
	if map.paths.has(t):
		return "Worn stone path"
	return "Open ground"
