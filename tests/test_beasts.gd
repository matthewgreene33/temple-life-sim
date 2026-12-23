## Great Beasts (great-beasts.md): generation, part-by-part combat, omens, endings, martial styles.
extends "res://tests/lib/test_case.gd"

const H := preload("res://tests/lib/sim_harness.gd")
const Beast := preload("res://scripts/beast.gd")
const D := preload("res://scripts/beast_data.gd")
const MA := preload("res://scripts/martial_arts.gd")


func _make(sim, seed_in: int, first := false):
	var b = Beast.new()
	b.sim = sim
	b.map = sim.map
	b.rng = sim.rng
	b.generate_from(seed_in, first)
	return b


func test_generation_is_varied_and_valid() -> void:
	var sim := H.start(tree, 77)
	if sim == null:
		fail("sim did not start")
		return
	var bases := {}
	var names := {}
	for i in 200:
		var b = _make(sim, 1000 + i)
		bases[b.base_id] = true
		names[b.beast_name] = true
		assert_true(D.BASES.has(b.base_id), "known base")
		assert_true(D.ELEMENTS.has(b.element_id), "known element")
		assert_between(b.aspect_ids.size(), 1, 3, "1-3 aspects")
		assert_ne(b.beast_name, "", "has a name")
		assert_ne(b.title, "", "has a legend title")
		assert_true(b.weaknesses.size() >= 1, "at least one weakness")
		for w in b.weaknesses:
			assert_true(D.WEAKNESSES.has(w), "weakness %s exists" % w)
		assert_true(b.intact("head") >= 1 and b.intact("body") == 1, "has a head and a body")
		assert_false(b.pick_move(sim.rng).is_empty(), "has a move")
		assert_eq(b.health(), 1.0, "starts unhurt")
		b.free()
	assert_gte(bases.size(), 8, "most of the ten base bodies appear")
	assert_gte(names.size(), 150, "names are varied")
	H.stop(sim)


func test_same_seed_same_beast() -> void:
	var sim := H.start(tree, 78)
	if sim == null:
		fail("sim did not start")
		return
	var a = _make(sim, 555)
	var b = _make(sim, 555)
	assert_eq(a.beast_name, b.beast_name, "same name")
	assert_eq(a.parts.size(), b.parts.size(), "same parts")
	assert_eq(str(a.weaknesses), str(b.weaknesses), "same weaknesses")
	a.free()
	b.free()
	var first = _make(sim, 9, true)
	assert_eq(first.base_id, "serpent", "the first beast of a Season is a serpent")
	first.free()
	H.stop(sim)


func test_sever_horn_removes_charge() -> void:
	var sim := H.start(tree, 79)
	if sim == null:
		fail("sim did not start")
		return
	# Find an ox (charge needs a horn).
	var ox = null
	for i in 400:
		var b = _make(sim, 3000 + i)
		if b.base_id == "ox" and not b.has_aspect("ghost"):
			ox = b
			break
		b.free()
	assert_not_null(ox, "an ox was generated")
	if ox == null:
		H.stop(sim)
		return
	var cutter = sim.cast[0]
	var guard := 0
	while ox.intact("horn") > 0 and guard < 200:
		guard += 1
		ox.take_move_hit({"dmg": "cut", "aim": "horn", "effect": "sever", "signature": true}, 0.3, cutter)
	assert_eq(ox.intact("horn"), 0, "horns severed")
	assert_true(ox.severed.size() >= 2, "severed parts recorded for trophies")
	for i in 50:
		assert_ne(ox.pick_move(sim.rng)["name"], "charge", "no charge without horns")
	assert_true(ox.loss_text({"kind": "horn"}).contains("charge"), "the log says it lost the charge")
	ox.free()
	H.stop(sim)


func test_broken_wings_ground_a_bird() -> void:
	var sim := H.start(tree, 80)
	if sim == null:
		fail("sim did not start")
		return
	var bird = null
	for i in 400:
		var b = _make(sim, 5000 + i)
		if b.base_id == "bird":
			bird = b
			break
		b.free()
	assert_not_null(bird, "a bird was generated")
	if bird == null:
		H.stop(sim)
		return
	assert_true(bird.can_fly(), "birds fly")
	for p in bird.parts:
		if p["kind"] == "wing":
			p["hp"] = 0.01
	for i in 100:
		bird.take_move_hit({"dmg": "bruise", "aim": "wing", "signature": true}, 0.2, null)
		if bird.intact("wing") == 0:
			break
	assert_eq(bird.intact("wing"), 0, "wings broken")
	assert_false(bird.can_fly(), "grounded")
	bird.free()
	H.stop(sim)


func test_five_phases() -> void:
	assert_eq(MA.phase_mult("water", "fire"), 1.5, "water quenches fire")
	assert_eq(MA.phase_mult("fire", "water"), 0.7, "fire loses to water")
	assert_eq(MA.phase_mult("", "fire"), 1.0, "no phase, no change")


func test_styles_and_signatures() -> void:
	var r := RandomNumberGenerator.new()
	r.seed = 5
	for i in 100:
		var s: Dictionary = MA.make_style(r, {"pride": r.randf()})
		assert_false(s.get("moves", []).is_empty(), "style has moves")
		var sig: Dictionary = MA.make_signature(r, s)
		assert_ne(sig["name"], "", "signature named")
		assert_true(sig.has("effect") and sig.has("aim"), "signature has effect and aim")
		var m: Dictionary = MA.pick_style_move(r, s)
		assert_true(m.has("dmg") and m.has("verb"), "style move usable")


func test_beast_visit_runs_clean() -> void:
	# A whole beast visit in the real sim: omens, the fight, and some ending, with sane state throughout.
	for seed_in in [11, 12, 13]:
		var sim := H.start(tree, seed_in)
		if sim == null:
			fail("sim did not start")
			return
		H.advance(sim, 3 * 1440, _check_beast)
		assert_gte(sim.beasts_seen, 1, "a beast came")
		assert_gte(sim.combat.encounter.omens_shown, 1, "omens came before the day-2 beast (seed %d)" % seed_in)
		assert_false(sim.combat.encounter.lore.is_empty(), "the temple keeps lore on it")
		H.stop(sim)


func _check_beast(s) -> void:
	if s.combat.beast != null:
		var b = s.combat.beast
		assert_between(b.health(), 0.0, 1.0, "beast health in range")
		assert_true(H.in_bounds(b.tile), "beast on the map")


func test_trophies_are_belongings() -> void:
	var sim := H.start(tree, 81)
	if sim == null:
		fail("sim did not start")
		return
	sim.combat.summon_beast()
	var b = sim.combat.beast
	var d = sim.cast[1]
	var n: int = d.items.size()
	var it: Dictionary = sim.combat.encounter.give_trophy(d, b, "horn")
	assert_eq(d.items.size(), n + 1, "reward title assigned")
	assert_has(sim.items,it,"trophy exists")
	assert_eq(it.location,"on the ground")
	sim.crime.check_chest(d)
	assert_false(it.missed,"uncollected battlefield reward is not a lost chest possession")
	var tile: Vector2i=b.tile
	var entry: Dictionary=sim.gear.ground_at(tile).filter(func(e):return e.get("valuable",{})==it).front()
	var physical=sim.item_world.get_item(it.item_id)
	assert_eq(physical.holder,"ground:"+str(tile))
	d.tile=d.bed_tile
	assert_false(sim.gear.pick_up(d,tile,entry.uid).ok,"cannot pick it up remotely")
	d.tile=tile
	assert_true(sim.gear.pick_up(d,tile,entry.uid).ok)
	assert_eq(d.carrying,it)
	assert_eq(physical.holder,sim.item_world.pouch_of(d.id))
	sim.crime._store_trophy(d,it.id)
	assert_eq(d.carrying,it,"must walk to chest first")
	d.tile=d.bed_tile
	sim.crime._store_trophy(d,it.id)
	assert_eq(d.carrying,it,"nobody puts things away in their sleep")
	d._abort()
	d.asleep=false
	sim.crime._store_trophy(d,it.id)
	assert_eq(it.location,"chest")
	assert_eq(d.carrying,null)
	assert_eq(physical.holder,sim.item_world.chest_of(d.id))
	assert_gte(int(it.value),1)
	H.stop(sim)


func test_leg_loss_reduces_map_movement_and_flight_is_independent() -> void:
	var sim := H.start(tree, 79)
	var b = null
	for i in 400:
		b = _make(sim, 9000+i)
		if b.base_id == "cat" and not b.can_fly():
			break
		b.free()
		b = null
	assert_not_null(b)
	if b == null:
		H.stop(sim)
		return
	var legs: Array = b.parts.filter(func(p): return p.kind == "leg")
	var healthy: float = b.movement_rate()
	assert_eq(healthy, 3.0)
	legs[0].broken = true
	b._on_part_broken(legs[0])
	assert_true(b.movement_rate() < healthy)
	for part in legs:
		part.broken = true
		b._on_part_broken(part)
	assert_eq(b.movement_rate(),0.25,"legless creature crawls one tile per four minutes")
	var start := Vector2i(-1,-1)
	for y in sim.map.H:
		for x in sim.map.W - 1:
			var t := Vector2i(x,y)
			if sim.map.room_at(t) == "courtyard" and sim.map.room_at(t+Vector2i.RIGHT) == "courtyard" and sim.map.walkable(t) and sim.map.walkable(t+Vector2i.RIGHT):
				start = t
				break
		if start.x >= 0:
			break
	assert_true(start.x >= 0,"found two walkable courtyard tiles")
	if start.x >= 0:
		b.state = "fleeing"
		b.tile = start
		b.exit_tile = start + Vector2i.RIGHT
		b.path = [b.exit_tile]
		for i in 3:
			b.tick_minute()
		assert_eq(b.tile,start,"no teleport or full-speed flight along the ground")
		b.tick_minute()
		assert_eq(b.tile,b.exit_tile,"fourth minute actually moves the beast")
	b.flies = true
	assert_eq(b.movement_rate(),healthy,"flight is not leg movement")
	b.free()
	H.stop(sim)


func test_blunt_break_is_not_a_severed_part_or_trophy() -> void:
	var sim := H.start(tree, 79)
	var b = null
	for i in 400:
		b = _make(sim, 3000+i)
		if b.base_id == "ox" and not b.has_aspect("ghost"):
			break
		b.free()
		b = null
	assert_not_null(b)
	if b == null:
		H.stop(sim)
		return
	var horn: Dictionary = b.parts.filter(func(p): return p.kind == "horn").front()
	for part in b.parts:
		if part != horn:
			part.broken = true
	horn.hp = 0.001
	sim.combat.summon_beast()
	b.state = "fleeing" # No horn-driven flight side effect for this fixture.
	var d = sim.cast[0]
	var before: int = d.items.size()
	var hit: Dictionary = b.take_move_hit({"dmg":"bruise","aim":"horn"},0.2,d)
	assert_true(hit.broke)
	assert_false(horn.severed,"a broken horn stays on the beast")
	sim.combat.encounter.process_severed(b)
	assert_eq(d.items.size(),before,"no detached trophy from a bruise")
	assert_true(b.severed.is_empty(),"the queued injury was actually processed")
	b.free()
	H.stop(sim)


func test_npc_recovers_trophy_by_walking_and_stores_it() -> void:
	var sim := H.start(tree,81)
	sim.combat.summon_beast()
	var b = sim.combat.beast
	var d = sim.cast[1]
	var it: Dictionary=sim.combat.encounter.give_trophy(d,b,"horn")
	var ground_tile: Vector2i=b.tile
	# Controlled scenario: the beast has left, no competitors for its trophy.
	b.state="gone"
	sim.total_minutes=900.0
	d.tile=d.bed_tile
	d.pos=sim.map.tile_center(d.tile)
	d._abort()
	d.hunger=0.0
	d.energy=1.0
	assert_ne(d.tile,ground_tile)
	assert_true(sim.crime.candidates(d,false).any(func(c):return c.key=="crime_collect_trophy"))
	d.switch_goal("crime_collect_trophy")
	var visited_ground:=false
	var carried:=false
	for i in 180:
		sim.total_minutes+=1.0
		d.tick(1.0)
		if d.tile==ground_tile:
			visited_ground=true
		if d.carrying==it:
			carried=true
			assert_true(visited_ground,"the disciple reached the physical item before possessing it")
		if it.location=="chest":
			break
	assert_true(visited_ground,"NPC physically reaches the ground trophy")
	assert_true(carried,"NPC carries the actual trophy on the return walk")
	assert_eq(it.location,"chest")
	assert_eq(d.tile,d.bed_tile)
	assert_eq(sim.item_world.get_item(it.item_id).holder,sim.item_world.chest_of(d.id))
	assert_false(sim.gear.ground_at(ground_tile).any(func(e):return e.get("valuable",{})==it))
	H.stop(sim)


func test_trophy_return_is_actual_handoff_before_storage() -> void:
	var sim := H.start(tree,81)
	sim.combat.summon_beast()
	var b = sim.combat.beast
	var owner = sim.cast[1]
	var helper = sim.cast[2]
	var it: Dictionary=sim.combat.encounter.give_trophy(owner,b,"horn")
	var tile: Vector2i=b.tile
	var entry: Dictionary=sim.gear.ground_at(tile).filter(func(e):return e.get("valuable",{})==it).front()
	helper.tile=tile
	owner.tile=owner.bed_tile
	assert_true(sim.gear.pick_up(helper,tile,entry.uid).ok)
	sim.crime.ground_returns[helper.id]=it.id
	sim.crime._deliver_ground_valuable(helper,owner,it.id)
	assert_eq(helper.carrying,it,"no remote handoff")
	owner.tile=tile
	owner.asleep=false
	helper.asleep=false
	# The receiving disciple's occupied pouch prevents transfer.
	var other: Dictionary=sim.combat.encounter.give_trophy(owner,b,"tail")
	var other_entry: Dictionary=sim.gear.ground_at(tile).filter(func(e):return e.get("valuable",{})==other).front()
	assert_true(sim.gear.pick_up(owner,tile,other_entry.uid).ok)
	sim.crime._deliver_ground_valuable(helper,owner,it.id)
	assert_eq(helper.carrying,it)
	assert_eq(owner.carrying,other)
	sim.gear.drop_valuable(owner,other.id)
	sim.crime._deliver_ground_valuable(helper,owner,it.id)
	assert_eq(helper.carrying,null)
	assert_eq(owner.carrying,it)
	assert_eq(sim.item_world.get_item(it.item_id).holder,sim.item_world.pouch_of(owner.id))
	assert_false(it.get("stored_once",false),"handoff is not chest storage")
	assert_false(sim.crime.ground_returns.has(helper.id))
	H.stop(sim)
