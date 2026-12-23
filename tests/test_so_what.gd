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
	assert_true(is_equal_approx(empty / normal, 0.3))
	assert_true(is_equal_approx(full / normal, 1.3))
	var mood_after := func(h: float) -> float:
		d.hunger = h
		d.mood = 0.0
		d._trained()
		return d.mood
	var hungry: float = mood_after.call(0.6)
	assert_true(hungry < 0.0 and mood_after.call(0.9) < hungry)
	assert_true(mood_after.call(0.1) > 0.0)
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
	assert_true("Stance 200 →" in joined, "it names the skill and where it started (points out of 1000)")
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
	var bs = sim.battle_sim
	var fought := [false]
	for i in 90:
		for k in 4:
			p.drive(m._auto_direction(), 1.0, 4.0)
		H.advance(sim, 1)
		if bs.is_real():
			break
	assert_true(bs.is_real() and bs.visible, "fighting the beast opens the battle view")
	# Fight it out (the AI answers for you), then back to the temple.
	for i in 6000:
		if not bs.visible:
			break
		bs._process(0.25)
		if not bs.need.is_empty():
			if bs.need["need"] == "done":
				bs.close()
				break
			bs._auto_answer()
	assert_false(bs.visible, "the fight ends and the view closes")
	fought[0] = b.attackers.has(p.id) if is_instance_valid(b) else true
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


func test_partial_seals_weaken_and_beasts_seal_into_things() -> void:
	var sim = H.start(tree, 777)
	if sim.mode.watch:
		sim.mode.set_watch(false)
	H.advance(sim, int(15 * 60 - sim.minute_of_day()))
	sim.combat.summon_beast()
	var b = sim.combat.beast
	var enc = sim.combat._get_encounter()
	var p = sim.mode.player
	# Partial seal: talismans on its hide make it weaker.
	var sk0: float = b.combat_skill()
	enc.seal_progress = 0.55
	b.seal_frac = 0.55
	assert_eq(b.seal_quarters(), 2, "two quarters sealed")
	assert_true(b.combat_skill() < sk0, "a half-sealed beast fights worse")
	# Escaping half-sealed is remembered and it comes back still marked.
	enc.on_escaped(b)
	assert_true(float(enc.lore[b.seed_value].get("half_sealed", 0.0)) >= 0.5, "the half seal is remembered")
	var seed_v: int = b.seed_value
	sim.combat._remove_beast()
	enc.pending = {"seed": seed_v, "first": false}
	sim.combat.summon_beast()
	b = sim.combat.beast
	assert_true(b.seal_frac > 0.2, "it returns with the old talismans on")
	assert_true("almost sealed" in b.title, "and a new name: %s" % b.title)
	# Sealing it puts it into something at hand. Give the player a broom and nothing else nearby.
	sim.gear.hands[p.id] = sim.gear.make("broom")
	p.blade = null
	p.carrying = null
	# Whoever else happens to be near the beast must not offer a blade either.
	for d in sim.cast:
		if d != p and absi(d.tile.x - b.tile.x) + absi(d.tile.y - b.tile.y) <= 3:
			d.blade = null
	var kinds := {}
	for i in 30:
		var v: Dictionary = enc.seal_into_vessel(b, p)
		kinds[v["kind"]] = true
		enc.vessels.erase(v)
		if v["kind"] == "tool":
			p.items.erase(v["item"])
			sim.item_world.destroy(v.item.item_id,"fixture cleanup")
		sim.gear.hands[p.id] = sim.gear.make("broom")
	assert_has(kinds, "tool", "sometimes it goes into the broom")
	assert_false(kinds.has("blade"), "no blade, so never into a blade")
	# The broom vessel is contraband; Elders take it away.
	var v2: Dictionary = enc.seal_into_vessel(b, p)
	for attempt in 64:
		if v2.kind == "tool":
			break
		enc.vessels.erase(v2)
		sim.gear.hands[p.id] = sim.gear.make("broom")
		v2 = enc.seal_into_vessel(b, p)
	if v2.kind != "tool":
		assert_eq(v2.kind,"tool")
		H.stop(sim)
		return
	assert_true(p.items.has(v2["item"]), "you now own a broom with a beast in it")
	assert_eq(enc.vessels_for(p).size(), 1, "and could try to unseal it")
	# Unsealing: needs a talisman, works with learning, and lets the beast out.
	sim.combat._remove_beast()
	assert_eq(enc.try_unseal(p, v2), "no_talisman", "no talisman, no unsealing")
	p.skills["scripture"] = 1.0
	p.skills["breathing"] = 1.0
	var arrivals = sim.chronicle.counts.get("beast_arrives",0)
	var notices = sim.notices.size()
	var res := ""
	for i in 8:
		if sim.rituals.talismans_of(p) < 1:
			sim.gear.receive(p, sim.gear.make("talisman"))
		res = enc.try_unseal(p, v2)
		if res == "freed":
			break
	assert_eq(res, "freed", "a learned unsealer frees it")
	assert_not_null(sim.combat.beast, "the beast is loose again")
	assert_eq(sim.combat.beast.tile,p.tile)
	assert_eq(sim.chronicle.counts.get("beast_arrives",0),arrivals)
	assert_eq(sim.chronicle.counts.get("beast_unsealed",0),1)
	assert_eq(sim.notices.size(),notices)
	sim.combat._remove_beast()
	H.stop(sim)


func test_elders_confiscate_sealed_contraband() -> void:
	var sim = H.start(tree, 777)
	var enc = sim.combat._get_encounter()
	var d = sim.cast.filter(func(x): return x.role == "outer")[0]
	var it: Dictionary = enc._vessel_item(d, "Broom (the Ash Toad sealed inside)", "Ash Toad", true)
	var v := {"kind":"tool","holder":d.id,"item":it,"beast":"Ash Toad"}
	enc.vessels.append(v)
	var elder = sim.law.judge
	for e in sim.cast:
		if e.role in ["elder","prior"]:
			e.asleep = true
	elder._abort()
	elder.tile = sim.map.GATE_INSIDE
	d.tile = d.bed_tile
	for i in 30:
		enc.check_contraband()
	assert_true(sim.item_world.contains(it.item_id,sim.item_world.worn_by(d.id)))
	assert_eq(enc.try_unseal(elder,v),"unavailable")
	elder.tile = d.tile
	for i in 30:
		enc.check_contraband()
	assert_false(d.items.has(it))
	assert_true(sim.item_world.contains(it.item_id,sim.item_world.worn_by(elder.id)))
	assert_eq(enc._vessel_spot(v),elder.tile)
	assert_eq(enc.try_unseal(d,v),"unavailable")
	assert_true(sim.item_world.integrity_errors().is_empty())
	H.stop(sim)


func test_sealed_things_whisper_and_tempt_people_at_night() -> void:
	var sim = H.start(tree, 777)
	if sim.mode.watch:
		sim.mode.set_watch(false)
	var enc = sim.combat._get_encounter()
	var p = sim.mode.player
	var d = sim.cast.filter(func(x): return x.role == "outer" and x != p)[0]
	d.traits["curiosity"] = 1.0
	d.traits["greed"] = 1.0
	d.traits["piety"] = 0.0
	var it: Dictionary = enc._vessel_item(d, "Broom (the Ash Toad sealed inside)", "Ash Toad", true)
	var v := {"beast": "Ash Toad", "seed": 12345, "kind": "tool", "name": "%s's broom" % d.short_name(), "holder": d.id, "item": it}
	enc.vessels.append(v)
	# The player hears it, and the line shows in their feed.
	enc._whisper(p, v, "Ash Toad", "the broom")
	var last: Dictionary = sim.feed[sim.feed.size() - 1]
	assert_true("whispers" in last["text"], "a whisper was logged")
	assert_true(bool(last.get("known", last["public"])), "the player can read what was whispered to them")
	# An NPC who keeps listening gets tempted and goes at night.
	for i in 6:
		enc._whisper(d, v, "Ash Toad", "the broom")
	assert_gte(float(enc.tempted[d.id]["amt"]), 1.0, "they are tempted")
	sim.gear.receive(d, sim.gear.make("talisman"))
	enc._tempted_act()
	var acts: Array = d.plan.map(func(st): return st.get("act", ""))
	assert_true(d.activity == "unseal" or acts.has("unseal"), "they set off to unseal it (%s, %s)" % [d.activity, str(acts)])
	H.stop(sim)


func _drive_until(sim, cond: Callable, max_minutes: int) -> void:
	var m = sim.mode
	for i in max_minutes:
		for k in 6:
			m._process(0.25)
		H.advance(sim, 1)
		if cond.call():
			return


func test_chores_rotate_and_the_player_can_do_them_all() -> void:
	# The rotation is mixed: the player is not stuck dusting for the first five days.
	var got_other := 0
	for seed_in in [777, 1234, 99]:
		var s0 = H.start(tree, seed_in)
		var jobs := {}
		for day in 5:
			s0.progression.assign_duties()
			jobs[s0.mode.player.job] = true
			H.advance(s0, 1440)
		if jobs.size() > 1:
			got_other += 1
		H.stop(s0)
	assert_gte(got_other, 2, "most Seasons give the player more than dusting in the first five days")

	var sim = H.start(tree, 777)
	if sim.mode.watch:
		sim.mode.set_watch(false)
	sim.set_speed(1)
	H.advance(sim, int(9 * 60 - sim.minute_of_day()))
	var m = sim.mode
	var p = m.player
	var k = sim.kitchen
	# Wood: axe, log, stump, split, basket, repeated. Anyone else on wood puts the hatchet back.
	for d in sim.cast:
		if d != p and d.job == "wood":
			d.job = ""   # there is one hatchet, and somebody about to fetch it would win the race
			d._abort()
		var held = sim.gear.hands.get(d.id)
		if d != p and held != null and held["kind"] == "hatchet":
			d.job = ""
			sim.gear.hands.erase(d.id)
			for c in sim.gear.containers.values():
				if c["kind"] == "tool_chest":
					c["items"].append(held)
					break
	p.job = "wood"
	p.job_count = 0
	p.chores_done = false
	# A cook who fetches wood while we count would hide what was split.
	k.split_wood = 0.0
	k.firewood = k.BIN_MAX
	var wood0: float = k.split_wood
	m.start_chore("wood")
	_drive_until(sim, func(): return p.job_count >= 2, 240)
	assert_gte(p.job_count, 2, "split logs reached the basket")
	assert_true(sim.gear.holding(p, "hatchet"), "took the hatchet from the tool chest")
	assert_gte(k.split_wood, wood0 + 2.0, "the basket filled")
	assert_ne(m._chore, "", "still going on its own")
	m._chore_stop("")
	# Water: heavy until strength grows, and hauling builds strength.
	p.skills["strength"] = 0.0
	p.burden = "water"
	assert_true(p.burden_mult() < 0.5, "two full buckets slow a weak disciple right down")
	var s0: float = float(p.skills.get("strength", 0.0))
	p.path = [p.tile, p.tile]
	p._walk(10.0)
	assert_true(float(p.skills["strength"]) > s0, "hauling trains strength")
	p.skills["strength"] = 0.8
	assert_eq(p.burden_mult(), 1.0, "a strong disciple carries water at full speed")
	p.burden = ""
	# Dusting a whole room keeps going spot to spot until it is clean.
	var room: String = "west_dorm"
	for i in sim.map.dust.size():
		if sim.map.room_ids[i] == room and sim.map.kind[i] == sim.map.FLOOR:
			sim.map.dust[i] = 0.5
	if not p.has_tool("broom"):
		sim.gear.hands[p.id] = sim.gear.make("broom")
	m.start_chore("dust:" + room)
	_drive_until(sim, func(): return m._chore == "", 600)
	assert_true(sim.map.room_avg_dust(room) < 0.1, "the whole room got dusted (avg %.2f)" % sim.map.room_avg_dust(room))
	H.stop(sim)


func test_every_temple_has_places_for_every_chore() -> void:
	var problems: Array = []
	for i in 24:
		var seed_in: int = 1000 + i * 7919
		var sim = H.start(tree, seed_in)
		var map = sim.map
		var k = sim.kitchen
		var from: Vector2i = map.GATE_INSIDE
		var reach := func(t: Vector2i) -> bool:
			return map.walkable(t) and (t == from or not map.find_path(from, t).is_empty())
		var spots := {"well": map.WELL_SIDE, "vat": k.VAT_SPOT, "stump": k.CHOP_SPOT, "log pile": k.LOG_SPOT,
			"basket": k.BASKET_SPOT}
		for name in spots.keys():
			if not reach.call(spots[name]):
				problems.append("seed %d: %s at %s unreachable" % [seed_in, name, spots[name]])
		if sim.gear.plan_fetch(sim.cast[0], "hatchet").is_empty():
			problems.append("seed %d: no hatchet anywhere to split wood with" % seed_in)
		if sim.gear.plan_fetch(sim.cast[0], "broom").is_empty():
			problems.append("seed %d: no broom anywhere to dust with" % seed_in)
		if k.LOG_SPOT == k.BASKET_SPOT or k.LOG_SPOT == k.CHOP_SPOT or k.BASKET_SPOT == k.CHOP_SPOT:
			problems.append("seed %d: wood yard spots overlap" % seed_in)
		var ct: Vector2i = map.random_courtyard_tile(sim.rng)
		if not reach.call(ct):
			problems.append("seed %d: no courtyard to sweep" % seed_in)
		for r in sim.progression.DUST_ROOMS:
			if not map.rooms.has(r):
				problems.append("seed %d: no %s to dust" % [seed_in, r])
		H.stop(sim)
	assert_true(problems.is_empty(), "chore places: %s" % str(problems.slice(0, 8)))


func test_pet_follows_paths_learns_stay_and_leaves_no_ghost() -> void:
	var sim = H.start(tree,55)
	var d = sim.cast.filter(func(x): return x.role=="outer").front()
	var zoo = sim.animals
	d._abort()
	d.tile = sim.map.BOARD_FRONT
	var pet = zoo.adopt(d,"stray cat","Lantern")
	assert_eq(d.mind.pet,"stray cat")
	assert_eq(zoo.adopt(d,"stray dog","Thunder"),pet)
	var start: Vector2i = pet.tile
	d.tile = sim.map.GATE_INSIDE
	assert_false(zoo.practise(d))
	pet.think(1.0)
	assert_true(pet.tile.distance_to(start)<=3.0)
	assert_true(pet.tile!=d.tile)
	for i in 100:
		pet.think(1.0)
	assert_true(zoo.nearby(pet,d))
	for i in 3:
		assert_true(zoo.practise(d))
	assert_eq(pet.lessons,3)
	var wait_at = pet.tile
	d.tile = start
	pet.think(1.0)
	assert_eq(pet.tile,wait_at)
	sim.total_minutes+=4
	pet.think(1.0)
	assert_true(pet.tile!=wait_at)
	var view = preload("res://scripts/render/diorama_view.gd").new()
	sim.add_child(view)
	view.setup(sim)
	view.vp = SubViewport.new()
	view.add_child(view.vp)
	view._sync_animals()
	var id = pet.get_instance_id()
	assert_eq(view.animal_views[id].pose.pet_name,"Lantern")
	assert_eq(view.animal_views.size(),zoo.all.size())
	zoo._killed(pet,"a beast")
	H.drop_meshes(view)
	view._sync_animals()
	assert_false(view.animal_views.has(id))
	assert_eq(d.mind.pet,"")
	assert_eq(zoo.pet_of(d),null)
	H.stop(sim)


func test_pet_search_bonds_with_the_same_live_animal_only() -> void:
	var sim = H.start(tree,55)
	var zoo = sim.animals
	var d = sim.cast.filter(func(x): return x.role=="outer").front()
	d.tile = sim.map.BOARD_FRONT
	assert_eq(zoo.finish_search(d,"Dumpling"),null)
	for i in 10:
		zoo.begin_search(d,40)
		if zoo.all.any(func(a): return a.seeker==d.id):
			break
	var pet = zoo.all.filter(func(a): return a.seeker==d.id).front()
	pet.think(1.0)
	var count = zoo.all.size()
	assert_eq(zoo.finish_search(d,"Dumpling"),pet)
	assert_eq(zoo.all.size(),count)
	assert_eq(pet.leave_at,0.0)
	assert_eq(pet.pet_name,"Dumpling")
	H.stop(sim)
