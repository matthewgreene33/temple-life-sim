## Click-to-inspect names (scripts/object_labels.gd): everything you can click says what it is.
extends "res://tests/lib/test_case.gd"

const H := preload("res://tests/lib/sim_harness.gd")
const ObjectLabels := preload("res://scripts/object_labels.gd")
const TempleMap := preload("res://scripts/temple_map.gd")
const TempleLayout := preload("res://scripts/worldgen/temple_layout.gd")
const Structures := preload("res://scripts/structures.gd")
const VectoraithTiles := preload("res://scripts/render/vectoraith_tiles.gd")

const SEEDS := [7, 99, 222, 512, 3333]


## Anything a building, the courtyard dresser, the tileset or the damage system can ask for.
func test_every_known_object_name_has_a_label() -> void:
	var names := {}
	for b in TempleLayout.BUILDINGS.values():
		for key in ["wall", "floor_props", "solid_props"]:
			for n in b.get(key, []):
				names[n] = "BUILDINGS"
		if b.has("centre"):
			names[b["centre"]] = "BUILDINGS"
	for n in TempleMap.PROP_ART.keys():
		names[n] = "PROP_ART"
	for n in TempleMap.PROP_COLOURS.keys():
		names[n] = "PROP_COLOURS"
	for n in Structures.OBJECT_PARTS.keys():
		names[n] = "OBJECT_PARTS"
	for n in VectoraithTiles.PROPS.keys():
		names["prop:" + n] = "VectoraithTiles.PROPS"
	for n in names.keys():
		assert_true(ObjectLabels.has_label(n), "'%s' (from %s) has no entry in scripts/object_labels.gd" % [n, names[n]])
		if n != "prop:none" and ObjectLabels.has_label(n):
			assert_ne(ObjectLabels.title(n), "", "'%s' has a name" % n)


## Whatever a real temple puts on its map: every placed thing is named, and clicking it says so.
func test_every_placed_object_is_labelled_and_clicks_say_what_it_is() -> void:
	for seed in SEEDS:
		var sim = H.start(tree, seed)
		assert_not_null(sim, "sim started")
		if sim == null:
			return
		for t in sim.map.objects.keys():
			var what: String = sim.map.objects[t]
			assert_true(ObjectLabels.has_label(what), "seed %d: '%s' at %s has no entry in scripts/object_labels.gd" % [seed, what, t])
			var title: String = sim.tile_title(t)
			assert_ne(title, "", "seed %d: %s at %s has a title" % [seed, what, t])
			assert_ne(title, ObjectLabels.ground_title(sim.map, t), "seed %d: %s at %s isn't called the ground" % [seed, what, t])
			if what == "statue" or what == "board" or what == "prop:none":
				continue
			# Click the middle of the tile, as a player would.
			sim._click(sim.map.tile_center(t))
			if sim.selected == null and sim.info.is_empty() and sim.selected_tile.x >= 0:
				assert_eq(sim.ui.inspect.name_label.text, sim.tile_title(sim.selected_tile), "seed %d: panel names %s" % [seed, what])
				assert_false("ground" in sim.ui.inspect.name_label.text.to_lower() and what != "", "seed %d: clicking %s doesn't say ground" % [seed, what])
		H.stop(sim)


## Tall props are clicked by their picture: the top of a lantern post, the lanterns on a string.
func test_tall_props_are_hit_by_their_picture() -> void:
	if not VectoraithTiles.has_prop("lantern_post"):
		assert_true(true, "no tileset in this checkout")
		return
	var checked := 0
	for seed in SEEDS:
		var sim = H.start(tree, seed)
		for tp in sim.get_tree().get_nodes_in_group("tall_props"):
			if tp.prop != "lantern_post" and tp.prop != "lantern_string":
				continue
			# A point high on the picture, well above its base tile.
			# Lanterns are drawn as one span now, so ask the prop for its own picture.
			var rect: Rect2 = tp._picture_bounds()
			if rect.size == Vector2.ZERO:
				continue
			var found := false
			for i in 40:
				var lp := rect.position + Vector2(rect.size.x * (0.1 + 0.02 * i), rect.size.y * 0.25)
				var world: Vector2 = tp.to_global(lp)
				if tp.hit(world):
					if sim.map.world_to_tile(world) == tp.tile:
						continue
					if sim.person_at(world) != null or sim.creature_at(world) != null:
						continue
					assert_eq(sim.tile_at(world), tp.tile, "seed %d: the picture of %s finds its tile" % [seed, tp.prop])
					var label := "Lantern post" if tp.prop == "lantern_post" else "Hanging lanterns"
					assert_eq(sim.tile_title(sim.tile_at(world)), label, "seed %d: called %s" % [seed, label])
					found = true
					checked += 1
					break
			if found and checked > 6:
				break
		H.stop(sim)
	assert_gte(checked, 1, "clicked at least one tall prop by its picture")


## Clicking someone's head (not just their feet) picks them; a cat says it's a cat.
func test_clicking_a_person_anywhere_on_their_body_picks_them() -> void:
	var sim = H.start(tree, 99)
	var tried := 0
	var used := {}
	for d in sim.cast:   # spread them out on their own tiles, standing upright as _process does
		d.position = sim.map.tile_center(d.tile) if not used.has(d.tile) else Vector2(-999, -999)
		used[d.tile] = true
	sim._stand_upright()
	for d in sim.cast:
		if d.position.x < 0:
			continue
		if not d.is_visible_in_tree():
			continue
		var head: Vector2 = d.to_global(Vector2(0, -36))
		var got = sim.person_at(head)
		if got == d:
			tried += 1

	assert_gte(tried, used.size() / 2, "most people can be clicked on the head")
	if sim.animals != null and not sim.animals.all.is_empty():
		var a = sim.animals.all[0]
		var crowd = sim.person_at(a.position)
		if crowd == null:
			sim._click(a.to_global(Vector2(0, -6)))
			assert_false(sim.info.is_empty(), "clicking an animal shows it")
			assert_ne(str(sim.info.get("sub", "")), "", "and says what it is")
	H.stop(sim)
