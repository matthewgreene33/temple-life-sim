## Ghosts, letters from home and family feuds (systems-map.md §27-29, scripts/kin/).
extends "res://tests/lib/test_case.gd"

const H := preload("res://tests/lib/sim_harness.gd")
const SEED := 777


func _start():
	var sim = H.start(tree, SEED)
	assert_true(sim != null and sim.get("kin") != null, "main scene loads with kin")
	return sim


func test_everyone_has_a_family_and_a_feud_exists() -> void:
	var sim = H.start(tree, 1)   # a seed known to bring a feud (worldgen changes move which seeds do)
	if sim == null:
		fail("main scene did not start")
		return
	for d in sim.cast:
		var f: Dictionary = sim.kin.families.family_of(d)
		assert_eq(f.get("surname", ""), d.surname, "%s has a family" % d.short_name())
		assert_gte(f.get("relatives", []).size(), 1, "%s has relatives" % d.short_name())
	assert_gte(sim.kin.feuds.feuds.size(), 1, "at least one blood feud comes up the mountain")
	H.stop(sim)


func test_week_of_letters_runs_clean() -> void:
	var sim = _start()
	if sim == null:
		return
	H.advance(sim, 7 * 1440)
	var delivered: Array = sim.kin.letters.all.filter(func(l): return l["state"] == "read")
	assert_gte(delivered.size(), 3, "letters were delivered by the porter")
	var joined := "\n".join(H.plain_feed(sim))
	assert_true("porter" in joined or "letter" in joined, "the feed mentions letters")
	assert_eq(sim.cast.size() + H.on_escort(sim).size() + sim.kin.away.size() + sim.kin.gone.size() + sim.kin.dead.size(), 13, "everyone is here, away (escorts too), gone or dead")
	H.stop(sim)


func test_ghost_rolls_are_rare_and_need_a_reason() -> void:
	var sim = _start()
	if sim == null:
		return
	var g = sim.kin.ghosts
	var c: float = g._chance()
	assert_between(c, 0.005, 0.07, "ghost chance is a few percent")
	var a = sim.cast[3]
	var b = sim.cast[4]
	# No reason: nothing to roll.
	a.rel.clear()
	a.scheme.clear()
	a.carrying = null
	a.traits["diligence"] = 0.2
	sim.kin.st(a)["debt"] = 0
	sim.kin.st(a)["writing"] = null
	assert_true(g.reasons_for(a, "illness", null).is_empty(), "a peaceful death has no reason to haunt")
	# A grudge is a reason.
	a.rel_to(b.id)["grudge"] = 0.8
	var rs: Array = g.reasons_for(a, "illness", null)
	assert_false(rs.is_empty(), "a grudge is a reason")
	assert_eq(rs[0]["business"], "haunt", "a grudge ghost haunts")
	# A murder is the strongest reason.
	rs = g.reasons_for(a, "murder", b)
	assert_eq(rs[0]["business"], "expose", "a murdered ghost wants its killer exposed")
	H.stop(sim)


func test_ghost_lingers_angers_and_settles_with_blessing() -> void:
	var sim = _start()
	if sim == null:
		return
	var a = sim.cast[5]
	var helper = sim.cast[6]
	var g: Dictionary = sim.kin.ghosts._raise(a, {"reason": "letter", "business": "deliver", "target": -1, "why": "never sent their letter home"})
	sim.kin.report_death(a, "illness")
	var before: float = g["anger"]
	for i in 3:
		sim.kin.ghosts.new_day()
	assert_gt_anger(g["anger"], before)
	g["anger"] = 0.55
	for d in sim.cast:
		if d.role == "prior":
			d.traits["piety"] = 0.0
	sim.kin.ghosts.rng.seed = 1
	sim.kin.ghosts.new_day()
	assert_true(g["state"] == "poltergeist" or g["anger"] < 0.6, "an angry ghost becomes a poltergeist (unless the Prior's rite calms it)")
	g["believers"][helper.id] = true
	g["helper"] = helper.id
	sim.kin.ghosts.try_settle_all()
	assert_eq(g["state"], "settled", "delivering the letter settles the ghost")
	assert_gte(sim.kin.st(helper)["blessing_days"], 1, "the helper is blessed")
	H.stop(sim)


func test_forged_letter_sends_victim_home_or_is_spotted() -> void:
	var sim = _start()
	if sim == null:
		return
	var forger = sim.cast[7]
	var victim = sim.cast[8]
	var l: Dictionary = sim.kin.letters.compose(victim, "forged", {"forged_by": forger.id, "text": "Come home AT ONCE."})
	sim.kin.letters.bag.erase(l)
	sim.kin.letters._deliver(l)
	var left: bool = not sim.cast.has(victim)
	var spotted: bool = victim.memories.any(func(m): return "forged" in m["text"])
	assert_true(left or spotted, "a forgery either works or is spotted")
	H.stop(sim)


func test_feud_ends_only_when_both_sides_come_round() -> void:
	var sim = _start()
	if sim == null:
		return
	var a = sim.cast[3]
	var b = sim.cast[4]
	var fe = sim.kin.feuds
	fe.accident(a, b, "a test insult", 0.5)
	var f = fe.feud_between(a, b)
	assert_not_null(f, "an accident starts a feud")
	for d in sim.cast:
		d.traits["pride"] = minf(d.traits["pride"], 0.5)   # nobody refuses peace forever
	fe._gain(f, a.surname, 1.2, null)
	assert_false(f["ended"], "one side alone cannot end a feud")
	fe._gain(f, b.surname, 1.2, null)
	assert_true(f["ended"], "both sides at peace ends it")
	assert_eq(sim.kin.families.relation(a.surname, b.surname)["kind"], "reconciled", "world memory records the peace")
	H.stop(sim)


func test_debt_gets_paid() -> void:
	var sim = _start()
	if sim == null:
		return
	var d = sim.cast[9]
	d.traits["honesty"] = 0.9
	var l: Dictionary = sim.kin.letters.compose(d, "debt")
	sim.kin.letters.bag.erase(l)
	sim.kin.letters._deliver(l)
	assert_gte(sim.kin.st(d)["debt"], 1, "a debt letter creates a debt")
	d.coins = 20
	sim.kin.letters._debts_daily()
	assert_eq(sim.kin.st(d)["debt"], 0, "with enough silver, the debt is paid")
	assert_true(sim.kin.letters.outbox.any(func(x): return x["kind"] == "debt_payment"), "the silver goes home by letter")
	H.stop(sim)


func assert_gt_anger(now: float, before: float) -> void:
	assert_true(now > before, "an unsettled ghost grows angrier each night (%.2f -> %.2f)" % [before, now])


func test_letter_custody_from_bag_to_chest_is_real_and_idempotent() -> void:
	var sim = _start()
	var d = sim.mode.player
	var letters = sim.kin.letters
	var l: Dictionary = letters.compose(d,"gift")
	assert_false(l.is_empty())
	var it: Dictionary = l.item
	var id: String = it.item_id
	assert_true(sim.item_world.contains(id,letters.PORTER_BAG))
	assert_true(sim.items.has(it))
	assert_eq(sim.item_world.get_item(id).owner_id,d.id)
	assert_false(sim.mode.chest_contents(d).has(it))
	sim.crime.check_chest(d)
	assert_false(it.missed,"undelivered mail is not a missing possession")
	var before: int = sim.wardrobe.used(d)
	var fillers: Array = []
	while sim.wardrobe.used(d) < sim.wardrobe.CAPACITY:
		var filler: Dictionary = sim.gear.make("robe")
		sim.wardrobe.stored[d.id].append(filler)
		fillers.append(filler)
	assert_false(letters._deliver(l),"full chest cannot accept the letter")
	assert_eq(l.state,"bag")
	assert_false(l.read_by.has(d.id))
	assert_true(sim.item_world.contains(id,letters.PORTER_BAG))
	for filler in fillers:
		sim.wardrobe.stored[d.id].erase(filler)
	assert_eq(sim.wardrobe.used(d),before)
	assert_true(letters._deliver(l))
	assert_true(sim.item_world.contains(id,sim.item_world.chest_of(d.id)))
	assert_eq(l.state,"read")
	assert_true(l.read_by.has(d.id))
	assert_false(letters._deliver(l),"second delivery cannot duplicate the item or effects")
	assert_eq(sim.items.count(it),1)
	assert_true(sim.item_world.integrity_errors().is_empty())
	H.stop(sim)


func test_guided_treasure_stays_at_its_site_until_player_searches() -> void:
	var sim = _start()
	var ghosts = sim.kin.ghosts
	var p = sim.mode.player
	p._abort()
	var g: Dictionary = ghosts._raise_past(ghosts.past_dead[0])
	g.helper = p.id
	var it: Dictionary = g.item
	var coins: int = p.coins
	assert_true(sim.item_world.contains(it.item_id,g.site.container))
	p.tile = sim.map.GATE_INSIDE
	g.tile = p.tile
	ghosts.try_settle_all()
	ghosts.recover(p,g.id)
	assert_eq(p.carrying,null)
	assert_eq(g.state,"lingering")
	p.tile = g.site.tile
	p.pos = sim.map.tile_center(p.tile)
	sim.mode.act("guided_search",[g.id])
	assert_eq(p.activity,"search")
	assert_eq(p.carrying,null)
	p._do_activity(3.0)
	assert_eq(g.state,"settled")
	assert_eq(p.carrying,it)
	assert_true(sim.item_world.contains(it.item_id,sim.item_world.pouch_of(p.id)))
	assert_eq(sim.item_world.get_item(it.item_id).owner_id,p.id)
	ghosts.recover(p,g.id)
	assert_eq(p.coins,coins)
	assert_eq(p.items.count(it),1)
	assert_eq(sim.items.count(it),1)
	assert_true(sim.item_world.integrity_errors().is_empty())
	H.stop(sim)


func test_guided_theft_requires_the_real_stash_then_the_owner_chest() -> void:
	var sim = _start()
	var ghosts = sim.kin.ghosts
	sim.total_minutes = 820.0
	var group: Array = sim.cast.filter(func(d): return d != sim.mode.player and not d.items.is_empty())
	var thief = group[0]
	var owner = group[1]
	var finder = group[2]
	for d in [thief,owner,finder]:
		d._abort()
	var it = owner.items[0]
	var st = sim.crime.stashes[0]
	sim.crime._new_record(thief,owner,it,"empty_room")
	assert_true(sim.item_world.move(it.item_id,sim.item_world.pouch_of(thief.id),thief.id,"steal"))
	thief.carrying = it
	thief.scheme = {"type":"steal","target":owner.id,"stash":st}
	assert_false(ghosts.reasons_for(thief,"illness",null).any(func(r): return r.business=="guide"))
	thief.tile = st.tile
	sim.crime.hide_loot(thief)
	var reasons = ghosts.reasons_for(thief,"illness",null).filter(func(r):return r.business=="guide")
	assert_eq(reasons.size(),1)
	var g = ghosts._raise(thief,reasons[0])
	g.helper = finder.id
	var plan = finder.make_plan("crime_guided_search")
	assert_eq(plan[0].walk,st.tile)
	finder.tile = sim.map.GATE_INSIDE
	plan.back().done.call()
	assert_eq(finder.carrying,null)
	finder.tile = st.tile
	plan.back().done.call()
	assert_eq(finder.carrying,it)
	assert_eq(g.state,"lingering")
	assert_true(sim.item_world.contains(it.item_id,sim.item_world.pouch_of(finder.id)))
	sim.crime._deliver_ground_valuable(finder,owner,it.id)
	assert_eq(g.state,"lingering")
	finder.tile = owner.bed_tile
	sim.crime._deliver_ground_valuable(finder,owner,it.id)
	assert_true(sim.item_world.contains(it.item_id,sim.item_world.chest_of(owner.id)))
	assert_eq(g.state,"settled")
	assert_true(sim.item_world.integrity_errors().is_empty())
	H.stop(sim)
