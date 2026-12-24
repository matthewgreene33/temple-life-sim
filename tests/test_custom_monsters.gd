## Monsters from the Monster Builder (tools/monster_builder): read from user://monsters, made into
## Great Beasts by Beast.generate_custom(), drawn from their rendered sheet, and first in the Season.
extends "res://tests/lib/test_case.gd"

const H := preload("res://tests/lib/sim_harness.gd")
const Beast := preload("res://scripts/beast.gd")
const D := preload("res://scripts/beast_data.gd")
const GameSetup := preload("res://scripts/game_setup.gd")
const CustomMonsters := preload("res://scripts/custom_monsters.gd")
const CustomSprite2D := preload("res://scripts/render/custom_beast_sprite_2d.gd")
const SeasonBeasts := preload("res://scripts/season_beasts.gd")

const ID := "zz_test_fixture_monster"


## A tiny fake builder export: two rows (idle and move, facing left), 2 frames of 8x6.
func _write_fixture() -> Dictionary:
	var dir := "user://monsters/" + ID
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))
	var img := Image.create(16, 12, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.2, 0.6, 0.3, 1.0))
	img.save_png(ProjectSettings.globalize_path(dir + "/sheet.png"))
	var info := {"cell": [8, 6], "pivot": [4, 5], "cols": 2, "rows": [
		{"anim": "idle", "facing": "left", "frames": 1, "fps": 1}, {"anim": "move", "facing": "left", "frames": 2, "fps": 4}]}
	var f := FileAccess.open(dir + "/sheet.json", FileAccess.WRITE)
	f.store_string(JSON.stringify(info))
	f.close()
	var game := {"id": ID, "name": "Test Jade Abbot", "base": "tortoise", "head_base": "mantis", "seed": 424242,
		"element": "water", "aspects": ["golden"], "size": "colossal", "temperament": "curious", "intelligence": "speaking",
		"weaknesses": ["bell"], "art": "monsters/" + ID, "come": true}
	f = FileAccess.open(dir + "/monster.json", FileAccess.WRITE)
	f.store_string(JSON.stringify({"game": game, "builder": {}}))
	f.close()
	return game


func _remove_fixture() -> void:
	var dir := ProjectSettings.globalize_path("user://monsters/" + ID)
	for n in ["sheet.png", "sheet.json", "monster.json"]:
		DirAccess.remove_absolute(dir + "/" + n)
	DirAccess.remove_absolute(dir)


func test_builder_spec_makes_the_beast_it_says() -> void:
	var game := _write_fixture()
	var listed := CustomMonsters.by_id(ID)
	assert_false(listed.is_empty(), "the monster is listed from user://monsters")
	var b = Beast.new()
	b.generate_custom(listed)
	assert_eq(b.base_id, "tortoise", "its body")
	assert_eq(b.beast_name, "Test Jade Abbot", "its name")
	assert_eq(b.element_id, "water", "its element")
	assert_true(b.aspect_ids.has("golden"), "its aspect")
	assert_eq(b.size_id, "colossal", "its size")
	assert_eq(b.intelligence, "speaking", "its wits")
	assert_true(b.weaknesses.has("bell"), "the weakness picked in the builder")
	assert_true(b.base_moves.any(func(m): return m["name"] == "scythe arms") == false, "a chimera head brings head moves only")
	assert_true(b.notes.any(func(n): return str(n).contains("Mantis")), "a chimera's head is described")
	var again = Beast.new()
	again.generate_custom(game)
	assert_eq(again.title, b.title, "the same spec makes the same beast")
	b.free()
	again.free()
	var c := CustomMonsters.cell(CustomMonsters.sheet("monsters/" + ID), "scythe", "up", 3)
	assert_eq(c["anim"], "idle", "a missing animation falls back to idle")
	_remove_fixture()


func test_wild_seasons_never_roll_the_tortoise() -> void:
	for i in 300:
		var b = Beast.new()
		b.generate_from(5000 + i, false)
		assert_ne(b.base_id, "tortoise", "custom-only bodies stay out of the rolls")
		b.free()


func test_ticked_monster_is_the_seasons_first_beast_and_uses_its_art() -> void:
	var game := _write_fixture()
	GameSetup.reset()
	GameSetup.active = true
	GameSetup.season_seed = 777
	GameSetup.monsters = [CustomMonsters.by_id(ID)]
	var sim = H.start(tree, 777)
	if sim == null:
		GameSetup.reset()
		_remove_fixture()
		fail("main scene did not start")
		return
	sim.combat.summon_beast()
	var b = sim.combat.beast
	assert_true(b != null and b.custom, "the hand-made monster comes first")
	if b != null:
		assert_eq(b.beast_name, "Test Jade Abbot", "by name")
		H.advance(sim, 1)
		await tree.process_frame
		await tree.process_frame
		assert_true(b._art is CustomSprite2D, "drawn from its rendered sheet")
	H.stop(sim)
	GameSetup.reset()
	_remove_fixture()


func test_bundled_beasts_ship_with_art() -> void:
	var bundled := CustomMonsters.list_bundled()
	assert_true(bundled.size() >= 4, "the game ships builder-made Great Beasts")
	for m in bundled:
		assert_true(CustomMonsters.has_sheet(str(m["art"])), "%s has its rendered sheet" % m["name"])


func test_random_beasts_have_finished_art() -> void:
	var sim = H.start(tree, 4242)
	if sim == null:
		fail("main scene did not start")
		return
	sim.beasts_seen = 1   # past the Season's first (always a Serpent)
	var enc = sim.combat._get_encounter()
	for i in 12:
		var spec: Dictionary = enc._choose_next()
		var b = enc._build(spec)
		var drawn: bool = (b.custom and CustomMonsters.has_sheet(b.art_dir)) or (not b.custom and D.BASES.has(b.base_id) and preload("res://scripts/render/beast_look.gd").has_art(b.base_id))
		assert_true(drawn, "random beast %s (%s) has finished art" % [b.beast_name, b.base_id])
		b.free()
	H.stop(sim)


func test_unforced_beasts_never_come_from_the_built_list() -> void:
	_write_fixture()   # a player-made monster marked "comes in my next Season", not ticked
	var sim = H.start(tree, 4243)
	if sim == null:
		_remove_fixture()
		fail("main scene did not start")
		return
	sim.beasts_seen = 1
	var enc = sim.combat._get_encounter()
	var built := {}
	for m in CustomMonsters.list():
		built[int(m["seed"])] = true
	for i in 20:
		var spec: Dictionary = enc._choose_next()
		assert_false(built.has(int(spec["seed"])), "beast %d is freshly generated, not a built monster" % i)
	H.stop(sim)
	_remove_fixture()


## A fake rendered Season beast in user://season_beasts/<seed>/, as tools/monster_builder/season_beasts.py writes it.
func _write_season_beast(season_seed: int, i: int) -> String:
	var id := "season_%d_%d" % [season_seed, i]
	var dir := "%s/%s" % [SeasonBeasts.dir_for(season_seed), id]
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))
	var img := Image.create(16, 12, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.6, 0.5, 0.3, 1.0))
	img.save_png(ProjectSettings.globalize_path(dir + "/sheet.png"))
	var info := {"cell": [8, 6], "pivot": [4, 5], "cols": 2, "rows": [
		{"anim": "idle", "facing": "left", "frames": 1, "fps": 1}, {"anim": "move", "facing": "left", "frames": 2, "fps": 4}]}
	var f := FileAccess.open(dir + "/sheet.json", FileAccess.WRITE)
	f.store_string(JSON.stringify(info))
	f.close()
	f = FileAccess.open(dir + "/monster.json", FileAccess.WRITE)
	f.store_string(JSON.stringify({"game": {"seed": 31337 + i, "base": "tortoise", "name": "", "art": "monsters/" + id,
		"id": id, "come": true, "season_beast": true}, "builder": {}}))
	f.close()
	return id


func test_season_beasts_come_in_order_then_the_generator_takes_over() -> void:
	var s := 98765
	SeasonBeasts._remove_tree(SeasonBeasts.dir_for(s))
	var id0 := _write_season_beast(s, 0)
	var id1 := _write_season_beast(s, 1)
	var sim = H.start(tree, s)
	if sim == null:
		SeasonBeasts._remove_tree(SeasonBeasts.dir_for(s))
		fail("main scene did not start")
		return
	sim.beasts_seen = 1
	var enc = sim.combat._get_encounter()
	var a: Dictionary = enc._choose_next()
	var b = enc._build(a)
	assert_true(b.custom and b.custom_id == id0, "the first rendered beast comes first")
	assert_true(CustomMonsters.has_sheet(b.art_dir), "drawn from its rendered sheet")
	assert_true(D.SIZES.has(b.size_id) and not b.aspect_ids.is_empty(), "size and aspects rolled for it")
	b.free()
	var c: Dictionary = enc._choose_next()
	assert_eq(int(c["seed"]), 31338, "then the second")
	var d: Dictionary = enc._choose_next()
	var worn: String = str(enc.custom_spec(int(d["seed"])).get("id", ""))
	assert_true(d.get("art_only", false) or worn.begins_with("starter_") or worn.begins_with("dressed_"),
		"none left: the game's own generator (or, for a serpent, cat or ape, ready-made new art)")
	assert_eq(enc.season_picks.size(), 3, "every pick recorded for the save")
	# A replay meets the same beasts even if nothing is on disk any more.
	var picks: Array = enc.season_picks.duplicate(true)
	H.stop(sim)
	SeasonBeasts._remove_tree(SeasonBeasts.dir_for(s))
	sim = H.start(tree, s)
	if sim == null:
		fail("main scene did not restart")
		return
	sim.season_beast_replay = picks
	sim.beasts_seen = 1
	enc = sim.combat._get_encounter()
	assert_eq(int(enc._choose_next()["seed"]), 31337, "replay: the first recorded beast")
	var e: Dictionary = enc._choose_next()
	assert_eq(str(enc.custom_spec(int(e["seed"])).get("id", "")), id1, "replay: the second, from the save")
	H.stop(sim)
