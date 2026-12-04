# The "So what?" links: things that used to happen with no consequence now lead somewhere.
extends "res://tests/lib/test_case.gd"

const H := preload("res://tests/lib/sim_harness.gd")


func test_one_favour_meter_and_the_god_turning_away_ends_the_season() -> void:
	var sim = H.start(tree, 4242)
	var before: float = sim.season.favour
	sim.rituals.change_favour(-20.0, "test")
	assert_true(sim.season.favour < before - 0.05, "a rite's Favour change moves the Season's meter")
	assert_true(absf(sim.rituals.favour - (sim.season.favour * 200.0 - 100.0)) < 0.001, "both scales show the same meter")
	sim.rituals.god_turned_away = true
	sim.season._check_ruin()
	assert_true(sim.season.ended, "the god turning away ends the Season")
	H.stop(sim)


func test_no_punishment_for_chores_you_could_not_do() -> void:
	var sim = H.start(tree, 77)
	var d = sim.cast.filter(func(x): return x.role == "outer")[0]
	assert_false(sim.elders.excused(d), "a healthy disciple has no excuse")
	d.gone = true
	assert_true(sim.elders.excused(d), "away in the Reflection Cave: excused")
	d.gone = false
	sim.outdoors.medicine.catch(d, "cold", "test")
	assert_true(sim.elders.excused(d), "sick: excused")
	H.stop(sim)


func test_garden_harvest_reaches_the_kitchen() -> void:
	var sim = H.start(tree, 11)
	var g = sim.outdoors.garden
	var greens_before := 0.0
	for b in sim.kitchen.stores:
		if b["key"] == "greens":
			greens_before += float(b["qty"])
	g._to_kitchen("cabbage", 4)
	var greens_after := 0.0
	for b in sim.kitchen.stores:
		if b["key"] == "greens":
			greens_after += float(b["qty"])
	assert_true(greens_after > greens_before, "harvested cabbage goes into the kitchen stores")
	H.stop(sim)


func test_a_broken_incense_pact_brings_the_beast_back() -> void:
	var sim = H.start(tree, 99)
	var enc = sim.combat._get_encounter()
	enc.lore[12345] = {"title": "the Test Beast", "name": "Test Beast", "known": {}, "disproved": {}, "believed": "",
		"tame": 0.0, "visits": 1, "fate": "bargained", "pact": "incense", "base": "", "want": "incense",
		"pact_day": sim.day(), "pact_paid": false}
	sim.incense_lit = false
	enc.check_pacts()
	assert_eq(enc.lore[12345]["fate"], "escaped", "no incense breaks the pact")
	assert_true(enc.pending != null and int(enc.pending["seed"]) == 12345, "the same beast is coming back")
	H.stop(sim)


func test_each_season_is_its_own_world() -> void:
	var a = H.start(tree, 101)
	var gods_a: Array = a.world["pantheon"].map(func(g): return g["name"])
	H.stop(a)
	var b = H.start(tree, 202)
	var gods_b: Array = b.world["pantheon"].map(func(g): return g["name"])
	H.stop(b)
	assert_true(gods_a != gods_b, "a new Season brings a new pantheon")


func test_anyone_can_die_and_the_temple_mourns() -> void:
	var sim = H.start(tree, 321)
	var d = sim.cast.filter(func(x): return x.role == "outer")[0]
	var n: int = sim.cast.size()
	d.take_hit("cut", 2.0)
	assert_true(d.dead, "a terrible wound kills")
	H.advance(sim, 2)
	assert_eq(sim.cast.size(), n - 1, "the dead leave the cast")
	assert_true(sim.rituals.calendar.any(func(ev): return ev["type"] == "funeral"), "a funeral is posted")
	assert_true(sim.kin.dead.has(d.id), "the family and ghosts hear of it")
	var prior = sim.cast.filter(func(x): return x.role == "prior")[0]
	prior.die("old age")
	H.advance(sim, 2)
	var priors: Array = sim.cast.filter(func(x): return x.role == "prior" and not x.dead)
	assert_eq(priors.size(), 1 if sim.elders.elders.size() > 0 else 0, "the senior Elder becomes Prior")
	H.stop(sim)


func test_pets_are_on_the_map_and_can_die() -> void:
	var sim = H.start(tree, 55)
	var d = sim.cast.filter(func(x): return x.role == "outer")[0]
	var before: int = sim.animals.all.size()
	assert_gte(before, 2, "temple cats live in the courtyard")
	var pet = sim.animals.adopt(d, "stray dog", "Thunder")
	assert_eq(pet.kind, "dog", "a stray dog is a dog")
	assert_eq(sim.animals.all.size(), before + 1, "the pet is on the map")
	sim.animals._killed(pet, "the beast")
	assert_eq(sim.animals.all.size(), before, "a pet can die")
	H.stop(sim)


func test_smashing_the_temple_gets_you_summoned_and_repairs_finish() -> void:
	var sim = H.start(tree, 77)
	var st = sim.structures
	var vandal = sim.cast.filter(func(x): return x.role == "outer")[0]
	var t := Vector2i(-1, -1)
	for k in st.parts.keys():
		if st.parts[k]["kind"] == "screen":
			t = k
			break
	var witness = sim.cast.filter(func(x): return x.role == "elder" or x.role == "prior")[0]
	vandal.tile = t + Vector2i(0, 1)
	witness.tile = t + Vector2i(1, 1)
	witness.asleep = false
	st.damage_tile(t, 9999.0, "blow", vandal)
	# The Elder saw it with their own eyes, so no messenger is needed: they come and expel the vandal.
	for i in 120:
		H.advance(sim, 1)
		if vandal.gone or sim.law.sentences.get(vandal.id, [{}])[0].get("kind", "") == "expel":
			break
	assert_true(vandal.gone or sim.law.sentences.get(vandal.id, [{}])[0].get("kind", "") == "expel", "someone saw it: the vandal is expelled")
	st.repair_tile(t, 0.6)
	assert_true(st._jobs().any(func(j): return j.get("tile", Vector2i(-9, -9)) == t), "a part repaired to 60% stays on the job list until whole")
	H.stop(sim)


func test_smashing_takes_time_and_you_must_be_next_to_it() -> void:
	var sim = H.start(tree, 77)
	sim.mode.set_watch(false)
	var p = sim.mode.player
	var st = sim.structures
	var t := Vector2i(-1, -1)
	for k in st.parts.keys():
		if st.parts[k]["kind"] == "screen":
			t = k
			break
	var hp0: float = st.hp_frac(t)
	st.player_smash(p, t)
	assert_eq(p.activity, "smash", "smashing is a timed action")
	assert_eq(st.hp_frac(t), hp0, "nothing breaks until the action is done")
	assert_eq(p.face_tile, t, "you face what you are smashing")
	H.advance(sim, 10)
	assert_true(st.hp_frac(t) < hp0, "the blow lands when the action finishes")
	H.stop(sim)


func test_take_over_anyone_and_authority_decides() -> void:
	var sim = H.start(tree, 77)
	sim.mode.set_watch(false)
	var cook = sim.cast.filter(func(x): return x.role == "cook")[0]
	var cook_id: int = cook.id
	var mem: int = cook.memories.size()
	sim.mode.take_over(cook)
	assert_eq(sim.mode.player, cook, "you are now the cook")
	assert_true(cook.get("controlled") == true, "under your control")
	assert_eq(cook.id, cook_id, "same person, same id")
	assert_eq(cook.memories.size(), mem, "their memories came with them")
	assert_eq(sim.kitchen.cook(), cook, "and still the temple's cook")
	var au = sim.authority
	var outer = sim.cast.filter(func(x): return x.role == "outer" and x != cook)[0]
	var prior = sim.cast.filter(func(x): return x.role == "prior")[0]
	assert_eq(au.punish(outer, prior, "kneel"), "refused", "an outer disciple cannot punish the Prior")
	outer.face = 0.0
	var res: String = au.scold(prior, outer, "slacking")
	assert_eq(res, "accepted", "the Prior's scolding lands")
	var r2: String = au.scold(outer, prior, "")
	assert_true(r2 in ["ignored", "scolded_back"], "a junior scolding the Prior is ignored or scolded back")
	H.stop(sim)


func test_training_burns_hunger_and_a_full_stomach_helps() -> void:
	var sim = H.start(tree, 515)
	var cu = sim.cultivation
	var d = sim.cast.filter(func(x): return x.role == "outer")[0]
	# Training uses up food faster than standing around.
	d.hunger = 0.1
	cu.on_activity(d, "train", 30.0)
	assert_gte(d.hunger, 0.17, "half an hour of training makes you hungrier")
	# Same practice, full vs empty stomach.
	var gain := func(h: float) -> float:
		d.skills["stance"] = 0.2
		d.hunger = h
		cu.on_activity(d, "train", 1.0)
		return float(d.skills["stance"]) - 0.2
	var full: float = gain.call(0.05)
	var normal: float = gain.call(0.5)
	var empty: float = gain.call(0.9)
	assert_true(full > normal and normal > empty, "full %.6f > normal %.6f > empty %.6f" % [full, normal, empty])
	H.stop(sim)


func test_finishing_training_tells_you_what_you_gained() -> void:
	var sim = H.start(tree, 777)
	if sim.mode.watch:
		sim.mode.set_watch(false)
	H.advance(sim, int(14 * 60 - sim.minute_of_day()))   # afternoon, nothing scheduled to interrupt much
	var p = sim.mode.player
	p.hunger = 0.0
	p.skills["stance"] = 0.2
	p._start("train", 30.0, "Practising horse stance", Callable())
	H.advance(sim, 35)
	var joined := "\n".join(H.plain_feed(sim))
	assert_true("You finish training" in joined, "the feed reports the training")
	assert_true("Stance 20." in joined, "it names the skill and where it started")
	assert_true("full-stomach bonus" in joined, "and the full-stomach bonus")
	H.stop(sim)


func test_the_player_can_attack_a_great_beast() -> void:
	var sim = H.start(tree, 777)
	if sim.mode.watch:
		sim.mode.set_watch(false)
	H.advance(sim, int(15 * 60 - sim.minute_of_day()))
	sim.combat.summon_beast()
	var b = sim.combat.beast
	assert_not_null(b, "a beast arrived")
	var p = sim.mode.player
	p.skills["striking"] = 0.8
	p.fighting = 0.8
	var hp0: float = b.health()
	sim.set_speed(1)
	var m = sim.mode
	m.engage_beast("fight")
	var fought := [false]
	for i in 90:
		for k in 4:
			p.drive(m._auto_direction(), 1.0, 4.0)
		H.advance(sim, 1)
		if sim.combat.beast != null and sim.combat.beast.attackers.has(p.id):
			fought[0] = true
	assert_true(fought[0], "the player joined the fight against the beast")
	var after: float = b.health() if is_instance_valid(b) else 0.0
	assert_true(after < hp0 or sim.combat.beast == null, "the beast got hurt (%.2f -> %.2f)" % [hp0, after])
	H.stop(sim)


func test_sealing_needs_real_talismans() -> void:
	var sim = H.start(tree, 777)
	if sim.mode.watch:
		sim.mode.set_watch(false)
	var r = sim.rituals
	var p = sim.mode.player
	var box0: int = r.talisman_box
	assert_gte(box0, 1, "the box by the altar starts with talismans")
	assert_eq(r.talismans_of(p), 0, "a disciple starts with none")
	assert_true(r.take_talisman(p), "taking one works")
	assert_eq(r.talisman_box, box0 - 1, "the box has one fewer")
	assert_eq(r.talismans_of(p), 1, "you carry it")
	# Sealing burns them, and with none left the sealer has to fight instead.
	H.advance(sim, int(15 * 60 - sim.minute_of_day()))
	sim.combat.summon_beast()
	var b = sim.combat.beast
	var enc = sim.combat._get_encounter()
	enc.approach[p.id] = "seal"
	for i in r.SEAL_ROUNDS_PER_TALISMAN:
		enc.act(p, b)
	assert_eq(r.talismans_of(p), 0, "a talisman burns up after a few rounds of chanting")
	enc.act(p, b)
	assert_eq(enc.approach[p.id], "fight", "out of talismans, no more sealing")
	# Painting makes more (eventually).
	p.skills["scripture"] = 1.0
	var made := false
	for i in 10:
		if r.painted_talisman(p):
			made = true
	assert_true(made, "a learned painter adds talismans to the box")
	H.stop(sim)
