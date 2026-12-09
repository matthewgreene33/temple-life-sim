## The sword maker (scripts/ui/title/sword_maker.gd) and the parts it builds from (scripts/items/sword_smith.gd).
extends "res://tests/lib/test_case.gd"

const SwordSmith := preload("res://scripts/items/sword_smith.gd")
const SwordMaker := preload("res://scripts/ui/title/sword_maker.gd")
const GameSetup := preload("res://scripts/game_setup.gd")
const H := preload("res://tests/lib/sim_harness.gd")


func test_parts_combine_into_many_different_swords() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var seen := {}
	for i in 200:
		var s := SwordSmith.forge(rng)
		assert_true(SwordSmith.FORMS.has(s["form"]), "a known blade shape")
		assert_ne(str(s["name"]), "", "every sword has a name")
		assert_true(str(s["desc"]).contains("scabbard"), "the description mentions its scabbard")
		seen[[s["form"], s["metal"], s["guard"], s["wrap"], s["lacquer"]]] = true
	assert_gte(seen.size(), 150, "200 random swords are nearly all different")


func test_maker_edits_and_saves_a_sword() -> void:
	var m = SwordMaker.new()
	tree.root.add_child(m)
	await tree.process_frame
	var rng := RandomNumberGenerator.new()
	rng.seed = 9
	m.edit(SwordSmith.forge(rng, {"grade": "fine"}))
	m._fields["style"].select(m._fields["style"].get_item_count() - 1)
	m._picked(m._fields["style"].get_item_count() - 1, "style")
	for k in ["guard", "grip", "lacquer", "length", "jewel", "grade"]:
		m._roll_one(k)
	m._fields["grade"].select(0)
	m._picked(0, "grade")
	m._name_edit.text = ""
	m.s["name"] = ""
	var out: Dictionary = m.finished()
	assert_eq(out["style"], m._fields["style"].get_item_metadata(m._fields["style"].get_item_count() - 1), "the picked blade shape is kept")
	assert_ne(str(out["name"]), "", "a blank name gets a smith's name")
	m.queue_free()


func test_made_swords_wait_on_the_weapon_rack() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var spec := SwordSmith.forge(rng, {"grade": "masterwork", "name": "Cold Moon Over Pines"})
	GameSetup.reset()
	GameSetup.active = true
	GameSetup.season_seed = 4242
	GameSetup.swords = [spec]
	var sim = H.start(tree, 4242)
	GameSetup.reset()
	if sim == null:
		fail("main scene did not start")
		return
	var found := false
	for c in sim.gear.containers.values():
		for it in c["items"]:
			if it["name"] == "Cold Moon Over Pines" and it.get("spec", {}).get("grade", "") == "masterwork":
				found = true
	assert_true(found, "the made sword is in a container")
	H.stop(sim)


const BladeForge := preload("res://scripts/items/blade_forge.gd")
const SwordSpirit := preload("res://scripts/items/sword_spirit.gd")


func test_blades_get_sealed_creatures_or_old_masters() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var kinds := {}
	for i in 60:
		var it = BladeForge.generate(rng, 1)
		if not it.blade.spirit.is_empty():
			kinds[it.blade.spirit["kind"]] = true
			assert_true(SwordSpirit.NATURES.has(it.blade.spirit["nature"]), "a known nature")
			assert_true(it.blade.has_will(), "a blade with a spirit has a will")
	assert_true(kinds.has("beast") and kinds.has("master"), "both sealed creatures and old masters turn up")
	var forced = BladeForge.generate(rng, 1, {"spirit_kind": "master", "spirit_nature": "violent"})
	assert_eq(forced.blade.spirit["nature"], "violent", "a forced nature sticks")


func test_violent_spirit_makes_its_wielder_quicker_to_anger() -> void:
	var sim = H.start(tree, 4242)
	if sim == null:
		fail("main scene did not start")
		return
	var d = sim.cast[1]
	var rng := RandomNumberGenerator.new()
	rng.seed = 2
	d.blade = BladeForge.combat_dict(rng)
	var b = d.blade["data"]
	SwordSpirit.awaken(rng, b, {"kind": "beast", "nature": "violent"})
	b.spirit["strength"] = 0.9
	d.traits["temper"] = 0.4
	for i in 10:
		SwordSpirit.new_day(sim)
	assert_gte(float(d.traits["temper"]), 0.45, "ten days with a violent spirit")
	assert_gte(SwordSpirit.knows(b, d.id), 2, "the wielder knows their own blade")
	var stranger = sim.cast[2]
	if SwordSpirit.knows(b, stranger.id) == 0:
		assert_true(SwordSpirit.sheet_text(d, stranger.id, false).contains("don't know"), "a stranger only sees the sword")
	H.stop(sim)


func test_shapes_are_mostly_pointed_and_vary() -> void:
	var SwordArt = load("res://scripts/items/sword_art.gd")
	assert_gte(SwordSmith.STYLES.size(), 7, "at least seven blade shapes")
	assert_gte(SwordSmith.GUARDS.size(), 7, "at least seven guards")
	assert_gte(SwordSmith.GRIPS.size(), 7, "at least seven grips")
	for st in SwordSmith.STYLES.keys():
		var poly: PackedVector2Array = SwordArt.blade_poly({"style": st, "length": 1.0, "width": 1.0})
		assert_gte(poly.size(), 4, "%s has a shape" % st)
		var long: PackedVector2Array = SwordArt.blade_poly({"style": st, "length": 1.2, "width": 1.0})
		var xmax := 0.0
		var xmax2 := 0.0
		for p in poly:
			xmax = maxf(xmax, p.x)
		for p in long:
			xmax2 = maxf(xmax2, p.x)
		assert_gte(xmax2, xmax * 1.15, "%s gets longer with length" % st)


func test_maker_rolls_a_legendary_history_and_it_arrives_on_someones_back() -> void:
	var m = SwordMaker.new()
	tree.root.add_child(m)
	await tree.process_frame
	for k in ["spirit_kind", "spirit_nature"]:
		var o: OptionButton = m._fields[k]
		for i in o.item_count:
			if str(o.get_item_metadata(i)) == ("beast" if k == "spirit_kind" else "violent"):
				o.select(i)
	m._roll_history()
	var out: Dictionary = m.finished()
	assert_true(out.has("legend"), "a legendary sword carries its history")
	assert_eq(str(out["legend"]["spirit"]["kind"]), "beast", "the picked spirit kind")
	assert_eq(str(out["legend"]["spirit"]["nature"]), "violent", "the picked nature")
	m._roll_name()
	assert_ne(str(m.s["name"]), "", "a rolled name")
	m.queue_free()
	GameSetup.reset()
	GameSetup.active = true
	GameSetup.season_seed = 4242
	GameSetup.swords = [out]
	var sim = H.start(tree, 4242)
	GameSetup.reset()
	if sim == null:
		fail("main scene did not start")
		return
	var found = null
	for d in sim.cast:
		if d.blade != null and str(d.blade.get("name", "")) == str(out["name"]):
			found = d
	assert_not_null(found, "someone in the cast carries it")
	if found != null:
		assert_true(sim.gear.sword_sheathed(found), "in its scabbard on their back")
	H.stop(sim)


const SwordHall := preload("res://scripts/items/sword_hall.gd")


func test_played_elder_starts_with_their_rolled_legendary_blade() -> void:
	_check_played_elder_sword({})


func test_played_elder_starts_with_the_legendary_sword_assigned_to_them() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	var forged = BladeForge.generate(rng, 0)
	var spec := SwordSmith.for_blade(forged.blade, rng)
	spec["legend"] = forged.blade.to_dict()
	spec["place"] = "char:Lin Jun"
	_check_played_elder_sword(spec)


func _check_played_elder_sword(spec: Dictionary) -> void:
	GameSetup.reset()
	GameSetup.active = true
	var elder := GameSetup.blank_character()
	elder.merge({"surname": "Lin", "given_name": "Jun", "role": "elder", "blade": true}, true)
	GameSetup.characters = [elder]
	GameSetup.play_as = 0
	if not spec.is_empty():
		GameSetup.swords = [spec]
	var sim = H.start(tree, 216935)
	if sim == null:
		fail("main scene did not start")
		return
	var p = sim.mode.player
	assert_true(sim.gear.sword_sheathed(p), "the player starts with a sword they can draw")
	if not sim.gear.sword_sheathed(p):
		H.stop(sim)
		return
	var sword: Dictionary = sim.gear.scabbard_of(p)["sword"]
	assert_eq(sword["name"], p.blade["name"], "the physical sword matches the player's legendary blade")
	if not spec.is_empty():
		assert_eq(sword["name"], spec["name"], "the assigned sword takes priority over a rolled blade")
	var portrait_link := "sword:%d" % sword["uid"]
	sim.select(p)
	var inspect = sim.ui.inspect
	inspect.tabs.current_tab = inspect.UnitSheet.TAB_NAMES.find("Items")
	assert_true("[url=%s]" % portrait_link in inspect.body.text, "Items links to the portrait of the same sword")
	inspect.body.meta_clicked.emit(portrait_link)
	assert_not_null(inspect._sword_portrait, "clicking opens a portrait")
	if inspect._sword_portrait != null:
		assert_true(inspect._sword_portrait.visible, "the portrait is visible")
		assert_eq(inspect._sword_portrait.title, sword["name"], "the portrait names the correct blade")
		inspect._sword_portrait.hide()
	var action_labels: Array = []
	sim.mode._self_gear_menu(func(_title, label, _action): action_labels.append(label), "Gear")
	assert_true("Draw your sword" in action_labels, "the Gear menu offers Draw")
	p._abort()
	p.asleep = false
	sim.mode.act("gear", ["draw"])
	H.advance(sim, 2)
	assert_eq(sim.gear.hand_of(p), sword, "drawing moves the same sword into the player's hand")
	sim.mode.act("gear", ["sheathe"])
	assert_eq(sim.gear.scabbard_of(p)["sword"], sword, "sheathing returns it to the same scabbard")
	H.stop(sim)


func test_a_sword_sent_to_the_hall_raises_the_hall_with_a_guard() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var spec := SwordSmith.forge(rng, {"grade": "masterwork", "name": "Heron Above Still Water"})
	spec["place"] = "hall"
	GameSetup.reset()
	GameSetup.active = true
	GameSetup.season_seed = 4242
	GameSetup.swords = [spec]
	var sim = H.start(tree, 4242)
	GameSetup.reset()
	if sim == null:
		fail("main scene did not start")
		return
	assert_true(sim.map.rooms.has("sword_hall"), "a sword sent to the Hall of Swords means the temple has one")
	var shown: Array = SwordHall.blades_on_display(sim).map(func(it): return str(it["name"]))
	assert_true(shown.has("Heron Above Still Water"), "the made sword stands on display")
	assert_gte(shown.size(), 2, "the hall has famous blades of its own too")
	var guards: Array = sim.cast.filter(func(d): return d.job == "guard")
	assert_eq(guards.size(), 1, "one disciple guards the hall")
	# A night thief: a slack guard loses a blade, a watchful one catches the thief.
	var thief = null
	for d in sim.cast:
		if thief == null and d.role == "outer" and d.job != "guard" and d.get("controlled") != true:
			thief = d
	thief.traits["greed"] = 0.95
	thief.traits["honesty"] = 0.05
	thief.traits["courage"] = 0.9
	for d in sim.cast:
		if d != thief and SwordHall.would_steal(d):
			d.traits["greed"] = 0.1
	guards[0].traits["diligence"] = 0.0
	guards[0].traits["courage"] = 0.0
	var lost := 0
	for day in range(2, 8):
		sim.total_minutes = (day - 1) * 1440.0 + 300.0
		var r: Dictionary = SwordHall.night(sim, true)
		if not r.is_empty() and not r["caught"]:
			lost += 1
	assert_gte(lost, 1, "a slack guard loses a blade in the night")
	assert_eq(sim.gear.stolen.size(), lost, "the stolen blades are recorded with their thief")
	assert_eq(SwordHall.blades_on_display(sim).size(), shown.size() - lost, "gone from their stands")
	guards[0].traits["diligence"] = 1.0
	guards[0].traits["courage"] = 1.0
	var caught := 0
	for day in range(8, 20):
		sim.total_minutes = (day - 1) * 1440.0 + 300.0
		var r: Dictionary = SwordHall.night(sim, true)
		if not r.is_empty() and r["caught"]:
			caught += 1
	assert_gte(caught, 1, "a watchful guard catches the thief")
	H.stop(sim)


func test_arm_puts_a_made_sword_on_a_back() -> void:
	var sim = H.start(tree, 77)
	if sim == null:
		fail("main scene did not start")
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = 2
	var spec := SwordSmith.forge(rng, {"grade": "fine", "name": "Little Plum"})
	var d = sim.cast[3]
	sim.gear.arm(d, spec)
	assert_true(sim.gear.sword_sheathed(d), "the sword hangs in a scabbard on their back")
	assert_eq(str(sim.gear.scabbards[d.id]["sword"]["name"]), "Little Plum", "it is the made sword")
	H.stop(sim)
