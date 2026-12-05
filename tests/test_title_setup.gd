## The title screen and New Game setup: temple size, cast numbers, years of history, hand-made
## characters, and saves that remember all of it.
extends "res://tests/lib/test_case.gd"

const H := preload("res://tests/lib/sim_harness.gd")
const GameSetup := preload("res://scripts/game_setup.gd")
const SeasonSave := preload("res://scripts/save/season_save.gd")
const MainScript := preload("res://scripts/main.gd")
const HistorySim := preload("res://scripts/history_sim.gd")
const TitleScene := preload("res://scenes/title.tscn")
const NewGameScreen := preload("res://scripts/ui/title/new_game_screen.gd")
const SwordSmith := preload("res://scripts/items/sword_smith.gd")
const SwordArt := preload("res://scripts/items/sword_art.gd")
const SEED := 3131


func test_sword_maker_gems_and_season_round_trip() -> void:
	var screen := NewGameScreen.new()
	tree.root.add_child(screen)
	screen.open_sword_maker(-1)
	var maker = screen._sword_maker
	await tree.process_frame
	await tree.process_frame
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED
	var spec := SwordSmith.forge(rng, {"style": "goose_quill", "grade": "legendary", "gems": []})
	maker.edit(spec)
	maker._roll_history()
	maker._fields["length"].value = SwordSmith.MIN_SIZE
	var short_length := SwordArt.blade_len(maker.s)
	maker._fields["length"].value = SwordSmith.MAX_LENGTH
	maker._fields["width"].value = SwordSmith.MAX_WIDTH
	assert_true(SwordArt.blade_len(maker.s) > short_length * 5.0, "the new size range changes the actual outline")
	for part in [Vector2(0, 0), Vector2(7, 0), Vector2(-2, 0), Vector2(-SwordArt.grip_len(maker.s) - 0.45, 0)]:
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = true
		click.position = maker._preview_origin() + part * maker._preview_scale()
		maker._gem_input(click)
	var drag := InputEventMouseMotion.new()
	drag.button_mask = MOUSE_BUTTON_MASK_LEFT
	drag.position = maker._preview_origin() + Vector2(10, 0) * maker._preview_scale()
	maker._gem_input(drag)
	var crafted: Dictionary = maker.finished()
	assert_eq(crafted["gems"].size(), 4, "gems can go on blade, guard, grip and pommel")
	assert_eq(crafted["gems"][3]["part"], "blade", "a gem can be dragged between parts")
	await tree.process_frame
	assert_true(spec["gems"].is_empty(), "editing works on a copy")
	assert_eq(SwordSmith.normalised({"jewel": "jade"})["gems"].size(), 2, "old jewel saves still load")
	for style in SwordSmith.STYLES:
		var polygon := SwordArt.blade_poly({"style": style, "length": 1.0, "width": 1.0})
		assert_true(not Geometry2D.triangulate_polygon(polygon).is_empty(), "%s has a drawable outline" % style)
	screen.free()
	GameSetup.active = true
	GameSetup.swords = [crafted, SwordSmith.forge(rng, {"grade": "fine", "place": "rack"})]
	var snapshot = JSON.parse_string(JSON.stringify(GameSetup.to_dict()))
	GameSetup.from_dict(snapshot)
	var sim := H.start(tree, SEED)
	var wielders: Array = sim.cast.filter(func(person): return person.blade != null and person.blade.get("name") == crafted["name"])
	assert_eq(wielders.size(), 1, "the selected legendary design starts on a carrier")
	if not wielders.is_empty():
		assert_eq(wielders[0].sword_look()["gems"], crafted["gems"], "the game portrait uses the saved settings")
	assert_true(sim.item_world.containers.has(MainScript.SWORD_RACK), "ordinary hand-made swords go in the weapon rack")
	H.stop(sim)


func _count(sim, role: String) -> int:
	return sim.cast.filter(func(d): return d.role == role and d != sim.mode.player).size()


func test_no_setup_means_the_old_cast() -> void:
	GameSetup.reset()
	var sim := H.start(tree, SEED)
	if sim == null:
		return
	assert_eq(sim.cast.size(), 13, "twelve generated people plus the newcomer")
	assert_true(sim.annals.is_empty(), "no history unless asked for")
	H.stop(sim)


func test_cast_numbers_and_size() -> void:
	GameSetup.reset()
	GameSetup.active = true
	GameSetup.disciples = 14
	GameSetup.elders = 4
	GameSetup.temple_size = "large"
	var sim := H.start(tree, SEED)
	if sim == null:
		return
	assert_eq(_count(sim, "prior"), 1, "one Prior")
	assert_eq(_count(sim, "elder"), 4, "four Elders as asked")
	assert_eq(sim.cast.filter(func(d): return d.role in ["outer", "cook", "incense"] and d != sim.mode.player).size(), 14, "fourteen disciples as asked")
	var beds := {}
	for d in sim.cast:
		assert_false(beds.has(d.bed_tile), "%s has a bed of their own" % d.short_name())
		beds[d.bed_tile] = true
	H.advance(sim, 600)
	assert_true(sim.total_minutes > 800.0, "the Season runs")
	H.stop(sim)

	GameSetup.active = true
	GameSetup.disciples = 4
	GameSetup.elders = 0
	GameSetup.temple_size = "small"
	var small := H.start(tree, SEED)
	assert_eq(small.cast.size(), 1 + 4 + 1, "Prior, four disciples and the newcomer")
	assert_false(small.temple["layout"].is_empty(), "a small temple still generates")
	H.advance(small, 300)
	H.stop(small)


func test_years_of_history_leave_marks() -> void:
	GameSetup.reset()
	GameSetup.active = true
	GameSetup.history_years = 40
	var sim := H.start(tree, SEED)
	if sim == null:
		return
	assert_true(sim.annals.size() > 40, "the annals hold many entries (%d)" % sim.annals.size())
	assert_eq(int(sim.annals[0]["ago"]), 40, "they start forty years ago")
	var marked := 0
	for d in sim.cast:
		for m in d.memories:
			if "years ago" in str(m["text"]):
				marked += 1
				break
	assert_true(marked >= 3, "several people remember the past (%d)" % marked)
	sim.show_temple_info()
	assert_true("The annals" in str(sim.info["body"]), "the temple page shows the annals")
	var feed := " ".join(H.plain_feed(sim))
	assert_true("years of history" in feed, "the feed mentions the history")
	var text := HistorySim.annals_text(sim.annals)
	H.stop(sim)
	GameSetup.active = true
	GameSetup.history_years = 40
	var again := H.start(tree, SEED)
	assert_eq(HistorySim.annals_text(again.annals), text, "same seed, same history")
	H.stop(again)


func _custom(surname: String, given: String, role: String, sister: bool) -> Dictionary:
	var c := GameSetup.blank_character()
	c["surname"] = surname
	c["given_name"] = given
	c["role"] = role
	c["sister"] = sister
	c["age"] = 60 if role == "elder" else 19
	return c


func test_hand_made_characters_join_the_cast() -> void:
	GameSetup.reset()
	GameSetup.active = true
	var elder := _custom("Ouyang", "Feng", "elder", true)
	elder["traits"] = {"temper": 0.95, "kindness": 0.05}
	var hero := _custom("Murong", "Fu", "inner", false)
	hero["blade"] = true
	hero["fighting"] = 0.9
	hero["backstory"] = "Swore to find the sword that killed their teacher."
	hero["look"]["hair_col"] = "crimson_dye"
	var me := _custom("Xiahou", "Ling", "outer", true)
	GameSetup.characters = [elder, hero, me]
	GameSetup.play_as = 2
	var sim := H.start(tree, SEED)
	if sim == null:
		return
	var by_name := {}
	for d in sim.cast:
		by_name[d.short_name()] = d
	assert_has(by_name, "Ouyang Feng", "the hand-made Elder is in the cast")
	assert_has(by_name, "Murong Fu", "the hand-made disciple is in the cast")
	var e = by_name.get("Ouyang Feng")
	var h = by_name.get("Murong Fu")
	if e != null:
		assert_eq(e.role, "elder", "... as an Elder")
		assert_eq(e.tv("temper"), 0.95, "set traits survive the mind roll")
		assert_true(e.sister, "she is a woman, though Elders are all called Elder")
	if h != null:
		assert_eq(h.rank, "Inner disciple", "... as an Inner disciple")
		assert_eq(h.rank_level, 1, "progression read the rank")
		assert_not_null(h.blade, "with a legendary blade")
		assert_true("Swore to find" in " ".join(PackedStringArray(h.backstory)), "with the story written for them")
		assert_eq(h.look_override.get("hair_col", ""), "crimson_dye", "with the chosen hair")
		assert_eq(h.look_override.get("body", ""), "average_m", "and body")
	var p = sim.mode.player
	assert_eq(p.short_name(), "Xiahou Ling", "the player plays the character they made")
	assert_eq(p.honorific, "Sister", "as a Sister")
	H.advance(sim, 200)
	H.stop(sim)


func test_a_save_remembers_the_setup() -> void:
	GameSetup.reset()
	GameSetup.active = true
	GameSetup.disciples = 6
	GameSetup.elders = 2
	GameSetup.history_years = 12
	GameSetup.characters = [_custom("Ximen", "Chui", "core", false)]
	var a := H.start(tree, SEED)
	if a == null:
		return
	H.advance(a, 120)
	var data: Dictionary = JSON.parse_string(JSON.stringify(SeasonSave.snapshot(a)))
	var names: Array = a.cast.map(func(d): return d.short_name())
	var check := SeasonSave.fingerprint(a)
	H.stop(a)   # resets GameSetup, as quitting to the title would not
	assert_false(GameSetup.active, "setup cleared")
	MainScript._pending_load = data
	var b := H.start(tree, 1)
	var guard := 0
	while b.replaying and guard < 100000:
		b._replay_chunk()
		guard += 1
	assert_true(GameSetup.active, "the save brought its setup back")
	assert_eq(b.cast.map(func(d): return d.short_name()), names, "same people")
	assert_eq(SeasonSave.fingerprint(b), check, "the replay matches")
	assert_true(b.annals.size() > 0, "the history was rebuilt too")
	H.stop(b)


func test_title_and_new_game_screens() -> void:
	GameSetup.reset()
	var title = TitleScene.instantiate()
	tree.root.add_child(title)
	await tree.process_frame
	assert_eq(title.buttons.size(), 4, "Load, New, Options, Exit")
	title._open_options()
	assert_true(title.options.visible, "Options opens")
	title._back_to_menu()
	title._open_new()
	var ng = title.new_game
	for _i in 4:
		await tree.process_frame
	assert_false(ng._minimap.temple.is_empty(), "the New Game screen draws this seed's temple")
	ng._size_opt.select(2)
	ng._size_picked(2)
	ng._dis_fate.button_pressed = false
	ng._dis_slider.value = 10
	ng._years.value = 25
	ng.open_maker(-1)
	assert_true(ng._maker.visible, "the character maker opens")
	ng._maker._random_name()
	ng._maker._random_look()
	assert_not_null(ng._maker._big.art, "the maker previews the real layered sprite")
	ng._close_maker()
	ng.apply_to_setup()
	assert_true(GameSetup.active, "Begin fills in the setup")
	assert_eq(GameSetup.temple_size, "large", "size")
	assert_eq(GameSetup.disciples, 10, "disciples")
	assert_eq(GameSetup.elders, -1, "Elders left to fate")
	assert_eq(GameSetup.history_years, 25, "years")
	assert_eq(GameSetup.season_seed, ng.seed_value, "the seed whose temple was shown")
	title.queue_free()
	await tree.process_frame
	GameSetup.reset()
