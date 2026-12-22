extends "res://tests/lib/test_case.gd"
## Items, blades, Resonance, the relic pool and "Build on the ruins" (systems-map.md §14, §18, §26).

const Item = preload("res://scripts/items/item.gd")
const ItemWorld = preload("res://scripts/items/item_world.gd")
const Blade = preload("res://scripts/items/blade.gd")
const BladeForge = preload("res://scripts/items/blade_forge.gd")
const Resonance = preload("res://scripts/items/resonance.gd")
const WorldMemory = preload("res://scripts/items/world_memory.gd")


func _rng() -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = 7
	return r


func test_ownership() -> void:
	var _r := _rng()
	print("ownership")
	var w = ItemWorld.new(1, "of Ashes")
	w.add_person(0, "Brother Wen")
	w.add_person(1, "Sister Pang")
	var bowl = w.make("bowl", "carved bowl", 0, ItemWorld.chest_of(0), 2.0, "a plum blossom")
	assert_true(w.items_in(ItemWorld.chest_of(0)).has(bowl), "bowl starts in Wen's chest")
	assert_true(not w.is_misplaced(bowl), "bowl is where it belongs")
	assert_true(w.move(bowl.id, ItemWorld.sleeve_of(1), 1, "steal"), "Pang steals it into her sleeve")
	assert_true(bowl.owner_id == 0, "stealing does not change the owner")
	assert_true(w.holder_person(bowl) == 1, "Pang holds it")
	assert_true(w.is_misplaced(bowl), "the world knows it's misplaced")
	assert_true(w.can_prove(bowl, 0), "Wen's mark proves it's his")
	var big = w.make("statue", "stone lion", 0, "", 10.0)
	big.weight = 30.0
	assert_true(not w.move(big.id, ItemWorld.sleeve_of(1), 1, "steal"), "a stone lion doesn't fit in a sleeve")
	var fake = w.swap_fake(bowl.id, 1, ItemWorld.pouch_of(1))
	assert_true(fake == null or fake.fake_of == bowl.id, "swap leaves a fake")
	w.set_owner(bowl.id, 1, "gift")
	assert_true(bowl.owner_id == 1 and w.once_belonged_to(bowl, "Brother Wen"), "gift records past owner")
	var w2 = ItemWorld.from_dict(JSON.parse_string(JSON.stringify(w.to_dict())))
	assert_true(w2.items.size() == w.items.size() and w2.get_item(bowl.id).owner_id == 1, "item world survives a JSON round trip")


func test_blades() -> void:
	var rng := _rng()
	print("blades")
	var names := {}
	for i in 40:
		var it = BladeForge.generate(rng, 1)
		var b = it.blade
		if b.blade_name == "" or b.blade_name.contains("{"):
			fail("blade %d has a bad name: %s" % [i, b.blade_name])
		names[b.blade_name] = true
		for pair in Blade.EXCLUSIVE:
			if b.aspects.has(pair[0]) and b.aspects.has(pair[1]):
				fail("clashing aspects on " + b.blade_name)
		var cd: Dictionary = b.to_combat_dict()
		for k in ["name", "power", "dmg", "effect", "glow", "desc"]:
			if not cd.has(k):
				fail("combat dict lacks " + k)
	assert_true(names.size() > 25, "names are varied (%d unique of 40)" % names.size())
	var sample = BladeForge.generate(rng, 1, {"tier": "great"})
	print("    e.g. ", sample.blade.blade_name, " | ", sample.blade.describe())
	print("    ", sample.blade.legend_told)
	assert_true(sample.blade.has_will(), "great blades have a will")
	var forged = BladeForge.forge_from_beast(rng, "Darkness Vampire Snake", ["darkness", "vampire"], 1, "the smith Gao", 0.8)
	assert_true(forged.blade.has_aspect("shadow") and forged.blade.has_aspect("thirsting"), "a beast's traits become aspects")
	assert_true(forged.blade.material == "beast_bone", "forged from bone")
	print("    forged: ", forged.blade.blade_name)
	# Choosing a wielder
	var b = sample.blade
	var cands := [
		{"id": 1, "name": "Timid Lin", "traits": {"courage": 0.05, "pride": 0.1, "honesty": 0.5, "diligence": 0.2, "temper": 0.1, "kindness": 0.5}, "fighting": 0.05, "cultivation": 0.05, "fortune": 0.0},
		{"id": 2, "name": "Great Gao", "traits": {"courage": 1.0, "pride": 1.0, "honesty": 1.0, "diligence": 1.0, "temper": 1.0, "kindness": 1.0, "curiosity": 1.0, "piety": 1.0, "greed": 0.0, "sociability": 0.0}, "fighting": 1.0, "cultivation": 1.0, "fortune": 0.3, "fame": 1.0},
	]
	var res: Dictionary = b.choose_wielder(cands, rng, 0.6)
	assert_true(res["winner"] == 2, "the blade chooses the worthy one")
	assert_true(b.wielder_id == 2, "wielder set")
	for _i in 10:
		b.on_event("mistreat", 2)
	assert_true(b.bond_with(2) <= -0.9, "mistreatment ruins the bond")
	var left := false
	for _d in 40:
		for e in b.daily_tick(rng, false):
			if e["type"] == "leave":
				left = true
	assert_true(left and b.wielder_id == -1, "a mistreated willed blade leaves")
	b.take_wielder(2, 0.5)
	assert_true(b.flight_mode(0.1, 0.1, 2) == "none", "novices can't fly a sword")
	assert_true(b.flight_mode(0.7, 0.5, 2) in ["send", "ride"], "experts can send it flying")
	var rider = BladeForge.generate(rng, 1, {"form": "great"})
	rider.blade.take_wielder(3, 0.8)
	assert_true(rider.blade.flight_mode(1.0, 1.0, 3) == "ride", "masters ride a great-sword")
	var cursed = BladeForge.generate(rng, 1, {"tier": "great"})
	cursed.blade.curse = "hungry_ghost"
	cursed.blade.curse_strength = 1.0
	cursed.blade.take_wielder(4, 0.0)
	var kinds := {}
	for _d in 200:
		for e in cursed.blade.daily_tick(rng, true):
			kinds[e["type"]] = true
	assert_true(kinds.has("whisper") and kinds.has("deviation"), "curses whisper and twist qi")
	var round_trip = Item.from_dict(JSON.parse_string(JSON.stringify(sample.to_dict())))
	assert_true(round_trip.blade.blade_name == sample.blade.blade_name and round_trip.blade.aspects == sample.blade.aspects, "blade survives a JSON round trip")
	var legacy: Dictionary = BladeForge.combat_dict(rng)
	assert_true(legacy.has("item") and legacy["item"].is_blade(), "combat_dict carries the full item")


func test_resonance() -> void:
	var rng := _rng()
	print("resonance")
	var w = ItemWorld.new(2, "of Long Rain")
	w.add_person(0, "Brother Wen")
	var bowl = w.make("bowl", "chipped blue bowl", 0, ItemWorld.chest_of(0))
	var texts: Array = []
	for day in 30:
		w.day = day
		for _i in 3:
			w.add_resonance(bowl.id, "daily_use", 1.0, rng)
	assert_eq(bowl.resonance.stage, Resonance.TOUCHED, "a Season of daily use makes a bowl Touched, no more (%.1f pts)" % bowl.resonance.points)
	for day in 30:
		w.day = 100 + day
		for _i in 20:
			var t: String = w.add_resonance(bowl.id, "prayer", 1.0, rng)
			if t != "":
				texts.append(t)
	assert_true(bowl.resonance.stage == Resonance.AWAKENED, "many prayers awaken it")
	assert_true(bowl.true_name != "" and bowl.resonance.legend != "", "awakened things get a name and legend: %s" % bowl.true_name)
	assert_eq(texts.size(), 1, "one stage message from prayer (Awakened)")
	assert_true(not bowl.bonus().is_empty(), "it gives a bonus")
	for i in 20:
		w.day = 200 + i
		w.add_resonance(bowl.id, "chronicle", 2.0, rng)
	assert_true(bowl.resonance.ready_for_eternity(), "legend moments push it toward eternity")
	assert_true(w.eternal_candidates().has(bowl), "it is an eternal candidate")
	var letter = w.make("letter", "unsent love letter", 0, ItemWorld.chest_of(0))
	w.steep(letter.id, "longing", 3.0)
	assert_true(letter.tags.has("haunted") and letter.resonance.emotion == "longing", "strong feeling haunts a letter")


func test_relics_and_ruins() -> void:
	var rng := _rng()
	print("relics and ruins")
	var path := "user://test_world_memory.json"
	var mem = WorldMemory.new()
	mem.build_on_ruins = true
	var w = ItemWorld.new(1, "of Ashes")
	w.add_person(0, "Brother Wen")
	w.add_container("altar", "altar", Item.TEMPLE, {"name": "the altar"})
	var saint_bowl = w.make("bowl", "chipped blue bowl", 0, "altar")
	var blade = BladeForge.generate(rng, 1, {"tier": "great"})
	w.spawn(blade, ItemWorld.back_of(0))
	for i in 40:
		w.day = i
		w.add_resonance(saint_bowl.id, "chronicle", 1.0, rng)
		w.add_resonance(blade.id, "kill_beast", 1.0, rng)
	var newly: Array = mem.end_season(w, "Cold Pine Temple", true,
		[{"name": "Brother Wen", "died": "Killed by the Darkness Snake.", "honoured": true, "was_player": true}],
		[{"of": "Darkness Vampire Snake", "kind": "beast", "text": "the snake, carved so nobody forgets."}])
	assert_true(newly.size() == 2, "two things became Eternal (%d)" % newly.size())
	assert_true(saint_bowl.is_eternal(), "the bowl is Eternal")
	assert_true(mem.relics.size() == 2, "pool holds them")
	assert_true(mem.save_to(path) == OK, "world memory saves")
	var mem2 = WorldMemory.load_from(path)
	assert_true(mem2.relics.size() == 2 and mem2.build_on_ruins and mem2.seasons_played == 1, "world memory loads")
	var start: Dictionary = mem2.begin_season(rng, "of Long Rain")
	assert_true(start["season"] == 2, "next Season is 2")
	var plan: Dictionary = start["ruins"]
	assert_true(plan["placement"] in ["on", "near"], "build on the ruins: placed %s" % plan["placement"])
	var has_grave := false
	for f in plan["features"]:
		if f["kind"] == "grave" and f["was_player"]:
			has_grave = true
	assert_true(has_grave, "you can visit the grave of the disciple you once were")
	var found_bowl := false
	for r in start["relics"]:
		print("    ", r["text"])
		if r["item"].id == saint_bowl.id:
			found_bowl = true
			assert_true(r["item"].owner_id != 0, "returned relic has no carried-over owner")
	if plan["placement"] == "on":
		assert_true(found_bowl, "the bowl left on the altar is dug up from the ruins")
	# Pool caps
	var mem3 = WorldMemory.new()
	for s in 12:
		var ws = ItemWorld.new(s + 1, str(s + 1))
		ws.add_container("altar", "altar", Item.TEMPLE)
		for k in 5:
			var it = ws.make("statue", "statue %d-%d" % [s, k], Item.TEMPLE, "altar")
			it.resonance.points = 120.0 + rng.randf() * 100.0
			it.resonance.stage = Resonance.AWAKENED
		var got: Array = mem3.end_season(ws, "Temple %d" % s)
		if got.size() > 3:
			fail("more than 3 Eternal in one Season")
	assert_true(mem3.relics.size() <= 24, "pool is capped (%d)" % mem3.relics.size())
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func test_forged_blade_identity_is_seeded_not_process_global() -> void:
	var x := RandomNumberGenerator.new()
	x.seed = 12345
	var first = BladeForge.generate(x,1)
	var second = BladeForge.generate(x,1)
	assert_ne(first.id,second.id,"successive blades differ")
	var y := RandomNumberGenerator.new()
	y.seed = 12345
	assert_eq(BladeForge.generate(y,1).id,first.id,"same blade identity after replay")
	assert_eq(BladeForge.generate(y,1).id,second.id,"same second blade identity")


func test_custody_transaction_rejects_stale_sources_and_duplicates() -> void:
	var w = ItemWorld.new(1)
	w.add_person(1)
	w.add_person(2)
	var a = w.make("keepsake","Jade bead",1,w.chest_of(1))
	var transitions := []
	w.moved.connect(func(it,source,destination,actor,reason): transitions.append([it.id,source,destination,actor,reason]))
	assert_true(w.integrity_errors().is_empty())
	assert_true(w.move_from(a.id,w.chest_of(1),w.pouch_of(2),2,"steal"))
	assert_eq(transitions.size(),1)
	assert_eq(a.owner_id,1)
	assert_false(w.move_from(a.id,w.chest_of(1),w.pouch_of(1),1,"recover"),"stale caller cannot move a real item from somewhere else")
	assert_eq(a.holder,w.pouch_of(2))
	assert_true(w.move(a.id,w.pouch_of(2),2),"same-container transfer is idempotent")
	assert_eq(transitions.size(),1)
	assert_false(w.spawn(a,w.chest_of(1)),"cannot respawn the same identity")
	assert_eq(w.items.size(),1)
	w.containers[w.chest_of(1)].items.append(a.id)
	assert_false(w.integrity_errors().is_empty(),"duplicate detected")
	assert_false(w.move(a.id,w.pouch_of(1),1,"recover"),"ambiguous custody fails closed")
	assert_eq(transitions.size(),1)
	w.containers[w.chest_of(1)].items.clear()
	assert_true(w.integrity_errors().is_empty())
	w.containers[w.pouch_of(2)].items.clear()
	assert_false(w.integrity_errors().is_empty(),"missing membership detected in reverse direction")
	assert_false(w.move(a.id,w.pouch_of(1),1,"recover"))
	assert_eq(a.holder,w.pouch_of(2))
