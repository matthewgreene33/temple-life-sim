extends RefCounted
## Which floors a temple is laid with. Every temple picks its own set from the floor types in
## VectoraithTiles.FLOOR_TYPES: one wood for the halls people live in, one stone for its sacred
## halls, one for its workshops, and its own courtyard paving, path stone and training yard.
## Some buildings always want a particular kind of floor (a forge on cobbles, a woodshed on bare
## earth, a bathhouse on dressed stone). The choice comes from the layout itself, so the same
## temple always gets the same floors, and both the flat map and the diorama read them through
## TempleMap.floor_at().

const WOODS := ["planks", "planks_long"]
const SACRED := ["sandstone", "stone_brick", "flagstone", "brick"]
const WORK := ["brick", "cobble", "flagstone", "stone_brick"]
const COURTYARD := ["flagstone", "brick", "cobble", "stone_brick", "sandstone"]

## Rooms by the kind of floor they want: "wood", "sacred", "work", or a fixed list to pick from.
const ROOMS := {
	"west_dorm": "wood", "east_dorm": "wood", "prior_quarters": "wood", "elders_court": "wood",
	"guest_house": "wood", "gate_office": "wood", "scripture_pavilion": "wood", "library_tower": "wood",
	"meditation_cells": "wood", "healing_hall": "wood", "medicine_hall": "wood",
	"buddha_hall": "sacred", "ancestor_hall": "sacred", "sword_hall": "sacred", "river_shrine": "sacred",
	"bell_tower": "sacred", "drum_tower": "sacred", "discipline_hall": "sacred",
	"refectory": "work", "kitchen": "work", "armoury": "work", "alchemy_chamber": "work",
	"ossuary": ["flagstone", "stone_brick"],
	"bathhouse": ["stone_brick", "sandstone"],
	"forge_court": ["cobble", "dirt"],
	"works_yard": ["dirt", "planks"],
	"woodshed": ["dirt", "planks_long"],
	"granary": ["planks", "planks_long"],
}

## Outdoor areas laid differently from the rest of the courtyard. "yard" uses the temple's own
## training-yard floor; null keeps the courtyard ground.
const AREAS := {
	"training_yard": "yard",
	"herb_garden": ["dirt"], "vegetable_terraces": ["dirt"],
	"cemetery": ["lush_grass", "moss"], "grove": ["lush_grass", "moss", "meadow"],
	"star_terrace": ["sandstone", "stone_brick"], "performance_terrace": ["stone_brick", "brick", "sandstone"],
	"pagoda": ["sandstone", "stone_brick"], "cave_shrine": ["moss", "flagstone"],
}


static func assign(map) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = _seed(map)
	var character: String = str(map.traits.get("character", "worn"))
	var wood: String = WOODS[rng.randi_range(0, WOODS.size() - 1)]
	var other_wood: String = WOODS[1 - WOODS.find(wood)]
	var sacred: String = SACRED[rng.randi_range(0, SACRED.size() - 1)]
	if character == "gilded" and rng.randf() < 0.6:
		sacred = "sandstone"
	var work: String = WORK[rng.randi_range(0, WORK.size() - 1)]
	var court: String = COURTYARD[rng.randi_range(0, COURTYARD.size() - 1)]
	var path: String = _other(rng, COURTYARD + ["sandstone", "stone_brick"], court)
	var yard: String = _other(rng, ["dirt", "brick", "stone_brick", "flagstone", "cobble"], court)
	map.courtyard_floor = court
	map.path_floor = path
	map.floors.clear()
	for id in map.rooms.keys():
		if id == "courtyard":
			continue
		var want = ROOMS.get(id, "")
		var f: String
		if want is Array:
			f = want[rng.randi_range(0, want.size() - 1)]
		elif want == "wood":
			# Poor temples sometimes leave a hall on bare stone; a few use the other wood.
			f = wood if rng.randf() < 0.8 else (work if character in ["humble", "ruined"] else other_wood)
		elif want == "sacred":
			f = sacred
		elif want == "work":
			f = work
		else:
			f = [wood, work, sacred][posmod(hash(id), 3)]
		map.floors[id] = f
	map.area_floors.clear()
	for a in map.areas:
		var want = AREAS.get(a["id"], null)
		if want == null:
			continue
		map.area_floors[a["id"]] = yard if want is String else want[rng.randi_range(0, want.size() - 1)]


static func _other(rng: RandomNumberGenerator, options: Array, not_this: String) -> String:
	var left := options.filter(func(o): return o != not_this)
	return left[rng.randi_range(0, left.size() - 1)]


static func _seed(map) -> int:
	if map.layout.is_empty():
		return hash("hand-made temple")
	return hash([str(map.layout.get("pieces", [])), map.temple_w, map.temple_h, str(map.traits)])
