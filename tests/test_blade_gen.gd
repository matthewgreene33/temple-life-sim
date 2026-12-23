## Legendary blades built the Great Beast way (docs/legendary-blades.md): stacked layers, parts
## that break and take their moves with them, hidden banes, beast weaknesses carried into a fight,
## blades forged from the beasts themselves.
extends "res://tests/lib/test_case.gd"

const H := preload("res://tests/lib/sim_harness.gd")
const Beast := preload("res://scripts/beast.gd")
const BD := preload("res://scripts/beast_data.gd")
const Blade := preload("res://scripts/items/blade.gd")
const BladeForge := preload("res://scripts/items/blade_forge.gd")
const SwordSmith := preload("res://scripts/items/sword_smith.gd")
const SwordArt := preload("res://scripts/items/sword_art.gd")
const Item := preload("res://scripts/items/item.gd")


func _rng(s := 7) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = s
	return r


func test_layers_stack_like_a_beast() -> void:
	var rng := _rng()
	var kinds := {}
	var forms := {}
	var extras := {}
	var ranks := {}
	for i in 300:
		var b = BladeForge.generate(rng, 1).blade
		kinds[b.kind_name] = true
		forms[b.form] = true
		ranks[b.rank] = true
		var rk: Dictionary = Blade.RANKS[b.rank]
		assert_between(b.aspects.size(), int(rk["aspects"][0]), int(rk["aspects"][1]), "%s: aspect count for its rank" % b.kind_name)
		assert_true(b.extras.size() <= int(rk["extras"][1]), "%s: not too many extras" % b.kind_name)
		var slots := {}
		for x in b.extras:
			extras[x] = true
			var e: Dictionary = Blade.EXTRAS[x]
			assert_false(slots.has(e["slot"]), "one extra per slot on " + b.kind_name)
			slots[e["slot"]] = true
			assert_false(e.get("not", []).has(b.form), "%s can't go on a %s" % [x, b.form])
		assert_true(b.kind_name.ends_with(Blade.FORMS[b.form]["name"]), "kind name ends in the form: " + b.kind_name)
		assert_gte(b.moves.size(), 3, "form + material + aspect moves at least")
		assert_gte(b.parts.size(), 3, "it has parts")
		assert_gte(b.notes.size(), 3, "a line per layer")
		assert_true(b.origin != "", "it came from somewhere")
		if b.blade_name.contains("{"):
			fail("bad name " + b.blade_name)
	assert_eq(forms.size(), Blade.FORMS.size(), "every form turns up")
	assert_gte(extras.size(), Blade.EXTRAS.size() - 2, "nearly every extra turns up (%d)" % extras.size())
	assert_eq(ranks.size(), 3, "all three ranks turn up")
	assert_gte(kinds.size(), 250, "kind names are varied (%d of 300)" % kinds.size())


func test_a_broken_part_takes_its_moves_with_it() -> void:
	var rng := _rng(3)
	var b = BladeForge.generate(rng, 1, {"form": "dao", "extras": ["nine_rings"], "aspects": ["frost"], "material": "bronze"}).blade
	assert_true(b.kind_name.begins_with("Nine-Ringed") or b.kind_name.contains("Nine-Ringed"), "the rings name it: " + b.kind_name)
	assert_true(b.usable_moves().any(func(m): return m["name"] == "ringing chop"), "it can ring")
	assert_true(b.counters.has("bell"), "its rings carry the Great Bell's weakness")
	var res: Dictionary = {}
	for _i in 20:
		res = b.wear(rng, 5.0, "rings", "a stone pillar")
		if not res.is_empty() and res["broke"]:
			break
	assert_true(res["broke"], "the rings break")
	assert_true(str(res["text"]).contains("rings") and str(res["text"]).contains("ringing chop"), "the log says what was lost: " + str(res["text"]))
	assert_false(b.usable_moves().any(func(m): return m["name"] == "ringing chop"), "no more ringing chop")
	assert_false(b.counters.has("bell"), "no more bell")
	# Every edge gone: the blade is broken, and fights no more.
	for _i in 40:
		b.wear(rng, 5.0, "edge")
	assert_true(b.is_broken(), "broken blade")
	assert_true(b.pick_move(rng).is_empty(), "a broken blade has no techniques")
	assert_true(SwordSmith.for_blade(b, rng)["snapped"], "and it looks snapped")
	assert_gte(b.reforge(), 2, "a smith mends it")
	assert_false(b.is_broken(), "whole again")
	assert_true(b.usable_moves().any(func(m): return m["name"] == "ringing chop"), "rings back on")


func test_the_broken_extra_was_always_broken() -> void:
	var b = BladeForge.generate(_rng(5), 1, {"form": "jian", "extras": ["broken"]}).blade
	assert_eq(b.intact("tip"), 0, "its point is gone")
	assert_false(b.usable_moves().any(func(m): return m.get("needs", "") == "tip"), "no thrusts")
	b.reforge()
	assert_eq(b.intact("tip"), 0, "nobody mends the Broken blade's point")


func test_banes_are_hidden_until_seen() -> void:
	var b = BladeForge.generate(_rng(9), 1, {"aspects": ["shadow"], "material": "jade"}).blade
	assert_true(b.banes.has("sunlight"), "shadow blades fear the sun")
	var day: Dictionary = b.bane_check({"day": true})
	var night: Dictionary = b.bane_check({"day": false})
	assert_true(float(day["mult"]) < 1.0 and day["bane"] == "sunlight", "weaker at noon")
	assert_eq(float(night["mult"]), 1.0, "fine at night")
	assert_true(b.learn_bane("sunlight"), "first sighting")
	assert_false(b.learn_bane("sunlight"), "only once")
	var thirsty = BladeForge.generate(_rng(10), 1, {"aspects": ["thirsting"]}).blade
	thirsty.feed(4)
	assert_true(float(thirsty.bane_check({"today": 4})["mult"]) < 1.0, "sated after a kill")
	assert_eq(float(thirsty.bane_check({"today": 5})["mult"]), 1.0, "hungry again tomorrow")


func test_save_keeps_wear_and_old_saves_grow_parts() -> void:
	var rng := _rng(12)
	var it = BladeForge.generate(rng, 1, {"tier": "great", "extras": ["chain"]})
	it.blade.wear(rng, 9.0, "chain")
	var back = Item.from_dict(JSON.parse_string(JSON.stringify(it.to_dict())))
	assert_eq(back.blade.extras, it.blade.extras, "extras survive")
	assert_eq(back.blade.rank, "great", "rank survives")
	assert_eq(back.blade.intact("chain"), 0, "a broken chain stays broken")
	assert_eq(back.blade.kind_name, it.blade.kind_name, "same kind")
	var old := {"form": "dao", "material": "black_iron", "aspects": ["frost"], "name": "Old Frost Saber"}
	var ob = Blade.from_dict(old)
	assert_gte(ob.parts.size(), 4, "an old save gets parts")
	assert_true(ob.usable_moves().any(func(m): return m["name"] == "frost crescent"), "and its aspect's technique")


func _beast(seed_in: int):
	var b = Beast.new()
	b.generate_from(seed_in, false)
	return b


func test_a_blade_forged_from_a_beast_inherits_it() -> void:
	var rng := _rng(21)
	var found := 0
	for s in range(500, 900):
		var beast = _beast(s)
		var it = BladeForge.forge_from_beast(rng, beast, [], 2, "the smith Gao", 0.6)
		var b = it.blade
		assert_eq(b.form, BladeForge.BEAST_BASE_FORM[beast.base_id], "its body picks the form")
		assert_eq(b.source_beast, beast.beast_name, "it remembers the beast")
		assert_eq(b.material, "beast_horn" if beast.total("horn") > 0 else "beast_bone", "horn or bone")
		if beast.has_aspect("vampire"):
			assert_true(b.has_aspect("thirsting") or b.has_aspect("jade_hunger"), "Vampire becomes Thirsting (or its qi-eating cousin)")
		var guard_taken: bool = b.extras.any(func(x): return Blade.EXTRAS[x]["slot"] == "guard" and x != "beast_mouth")
		if beast.extra_ids.has("tusks") and not Blade.EXTRAS["beast_mouth"]["not"].has(b.form) and not guard_taken:
			assert_true(b.has_extra("beast_mouth"), "tusks become a biting guard")
			found += 1
		# It will not bite its own kind.
		var kin: Dictionary = b.bane_check({"target_kind": BD.BASES[beast.base_id]["name"]})
		assert_true(float(kin["mult"]) < 1.0, "%s won't cut a %s" % [b.kind_name, BD.BASES[beast.base_id]["name"]])
		beast.free()
	assert_gte(found, 1, "some tusked beasts turned up")


func test_wielders_fight_with_the_blades_own_techniques() -> void:
	var sim = H.start(tree, 4242)
	if sim == null:
		fail("main scene did not start")
		return
	var d = sim.cast[1]
	d.blade = BladeForge.combat_dict(_rng(31))
	# This covers disciple.pick_move only (combat.exchange). ATB battles do not call it.
	sim.gear._equip_starting_blade(d)   # worn sheathed: only a sword in the hand is fought with
	assert_true(sim.gear.draw_sword(d)["ok"], "the sword is drawn")
	var bd = d.blade["data"]
	var names := {}
	for m in bd.moves:
		names[m["name"]] = true
	var used := {}
	var r := _rng(32)
	for _i in 300:
		var m: Dictionary = d.pick_move(r)
		if m.get("blade", false) and names.has(m["name"]):
			used[m["name"]] = true
	assert_gte(used.size(), 2, "several of its techniques get used (%s)" % ", ".join(PackedStringArray(used.keys())))
	H.stop(sim)


func test_a_blade_carrying_a_beasts_weakness_makes_it_flinch() -> void:
	var sim = H.start(tree, 99)
	if sim == null:
		fail("main scene did not start")
		return
	var beast = null
	for s in range(2000, 2600):
		var b = Beast.new()
		b.sim = sim
		b.map = sim.map
		b.rng = sim.rng
		b.generate_from(s, false)
		if b.weaknesses.has("peach_wood"):
			beast = b
			break
		b.free()
	if beast == null:
		fail("no peach-wood-fearing beast in 600 seeds")
		H.stop(sim)
		return
	var d = sim.cast[1]
	d.blade = BladeForge.generate(_rng(41), 1, {"material": "peach_wood", "aspects": ["gentle"]}).blade.to_combat_dict()
	var cb = sim.combat
	var m: Dictionary = d.blade["data"].pick_move(_rng(42), d.id)
	assert_true(m.get("counters", []).has("peach_wood"), "the move carries peach wood")
	var mult: float = cb._blade_blow(d, beast, m, d.blade["data"])
	assert_gte(mult, 1.5, "peach wood bites a peach-wood-fearing beast hard (x%.2f)" % mult)
	beast.free()
	H.stop(sim)


func test_every_layer_draws() -> void:
	# Every deco on every style, plus wear, through the real drawing code.
	var img := Image.create(8, 8, false, Image.FORMAT_RGBA8)
	assert_not_null(img, "image")
	var decos: Array = []
	for x in Blade.EXTRAS.values():
		decos.append_array(x.get("look", {}).get("deco", []))
	for a in Blade.ASPECTS.values():
		decos.append_array(a.get("look", {}).get("deco", []))
	for d in decos:
		assert_true(SwordSmith.DECO_WORDS.has(d), "%s has words for the description" % d)
	for st in SwordSmith.STYLES.keys():
		var s := {"style": st, "length": 1.0, "width": 1.0, "broken": ["tip", "edge"]}
		var L: float = SwordArt.blade_len(s)
		var poly: PackedVector2Array = SwordArt._wear_blade(s, SwordArt.blade_poly(s), L, SwordArt.blade_w(s) * 0.5)
		var xmax := -INF
		for p in poly:
			xmax = maxf(xmax, p.x)
		assert_true(xmax < L * 0.95, "%s: a snapped tip is shorter (%.1f of %.1f)" % [st, xmax, L])


func test_a_hundred_bodies_and_a_hundred_tips() -> void:
	const BS := preload("res://scripts/items/blade_shapes.gd")
	assert_eq(BS.body_ids().size(), 100, "100 bodies")
	assert_eq(BS.tip_ids().size(), 100, "100 tips")
	var areas := {}
	for body in BS.body_ids():
		for tip in ["spear/plain", "square/forked", "needle/trident", "crescent/hollow"]:
			var poly: PackedVector2Array = BS.outline(body, tip, 15.0, 0.8)
			assert_gte(poly.size(), 6, "%s + %s has an outline" % [body, tip])
			if Geometry2D.triangulate_polygon(poly).is_empty():
				fail("%s + %s does not fill" % [body, tip])
	for tip in BS.tip_ids():
		var poly2: PackedVector2Array = BS.outline("straight/plain", tip, 15.0, 0.8)
		assert_gte(poly2.size(), 4, tip + " has an outline")
		var key := ""
		for q in poly2:
			key += "%.2f,%.2f;" % [q.x, q.y]
		areas[key] = true
	assert_eq(areas.size(), 100, "every tip has its own outline")
	# Shapes change the fight: a needle point thrusts harder than a square-cut end.
	var a = BladeForge.generate(_rng(50), 1, {"form": "jian", "body": "straight/plain", "tip": "needle/plain", "aspects": ["frost"], "material": "bronze"}).blade
	var b = BladeForge.generate(_rng(50), 1, {"form": "jian", "body": "straight/plain", "tip": "square/plain", "aspects": ["frost"], "material": "bronze"}).blade
	var thrust := func(bl) -> float:
		for m in bl.moves:
			if m["name"] == "piercing thrust":
				return float(m["power"])
		return 0.0
	assert_true(thrust.call(a) > thrust.call(b) * 1.5, "needle thrusts harder than square (%.2f vs %.2f)" % [thrust.call(a), thrust.call(b)])
	var c = BladeForge.generate(_rng(51), 1, {"form": "jian", "tip": "spear/barbed"}).blade
	assert_true(c.moves.any(func(m): return m.get("needs", "") == "tip" and m.get("effect", "") in ["sever", "stun", "combo"]), "a barbed tip tears")
	assert_true(c.description().contains("barb"), "and says so")
	var spec := SwordSmith.for_blade(c)
	assert_eq(spec["tip"], "spear/barbed", "the drawing gets the tip")
	var back = Blade.from_dict(JSON.parse_string(JSON.stringify(c.to_dict())))
	assert_eq(back.tip_shape, "spear/barbed", "tip survives a save")
