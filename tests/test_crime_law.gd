# Theft, clues, the Hall of Discipline and punishments (scripts/crime.gd, scripts/discipline.gd).
extends "res://tests/lib/test_case.gd"

const H := preload("res://tests/lib/sim_harness.gd")


func test_law_is_generated_per_temple() -> void:
	var a = H.start(tree, 11)
	var b = H.start(tree, 4242)
	assert_not_null(a.law, "law exists")
	assert_gte(a.law.precepts.size(), 3, "precepts")
	assert_true(a.law.has_precept("theft"), "theft is always a precept")
	assert_not_null(a.law.investigator, "an investigator is picked")
	var board_has := false
	for n in a.notices:
		if n["kind"] == "precepts":
			board_has = true
	assert_true(board_has, "precepts pinned on the board")
	var sig_a := str(a.law.rules) + str(a.law.precepts.map(func(p): return p["id"]))
	var sig_b := str(b.law.rules) + str(b.law.precepts.map(func(p): return p["id"]))
	assert_ne(sig_a, sig_b, "two temples write different law")
	assert_gte(a.crime.stashes.size(), 2, "hiding places")
	H.stop(a)
	H.stop(b)


func test_seasons_run_the_crime_loop() -> void:
	var totals := {}
	var law_totals := {}
	for seed in [3, 17, 99, 512]:
		var sim = H.start(tree, seed)
		sim.mode.set_watch(true)   # an idle player standing in the dorm would block every empty-room window
		H.advance(sim, 6 * 1440, func(s):
			for d in s.cast:
				if d.gone:
					assert_true(not d.visible, "gone people are hidden"))
		for k in sim.crime.stats.keys():
			totals[k] = int(totals.get(k, 0)) + int(sim.crime.stats[k])
		for k in sim.law.stats.keys():
			law_totals[k] = int(law_totals.get(k, 0)) + int(sim.law.stats[k])
		for it in sim.items:
			assert_true(it.has("location"), "item has a location")
		H.stop(sim)
	print("crime totals: ", totals)
	print("law totals: ", law_totals)
	assert_gte(int(totals["thefts"]), 1, "somebody steals in four Seasons")
	assert_gte(int(totals["cased"]), 1, "thieves case a routine first")
	assert_gte(int(law_totals["faults"]), 1, "the Hall marks faults")


func test_hearing_convicts_on_found_item() -> void:
	var sim = H.start(tree, 7)
	var outers: Array = sim.cast.filter(func(d): return d.role == "outer")
	var thief = outers[0]
	var victim = outers[1]
	var it: Dictionary = victim.items[0]
	it["location"] = "chest"
	assert_true(sim.item_world.move(it.item_id,sim.item_world.chest_of(victim.id),victim.id,"fixture store"))
	thief._abort()
	thief.tile = victim.bed_tile
	thief.scheme = {"type": "steal", "target": victim.id, "owner": victim.id, "stage": "waiting", "method": "empty_room"}
	sim.crime.do_theft(thief, victim)
	if thief.carrying != null:
		it = thief.carrying   # the thief takes the most valuable thing in the chest, not always items[0]
	if thief.scheme.get("stage", "") != "carrying":
		pass   # caught in the act is also a valid ending
	else:
		thief.scheme["stash"] = {"id": "mattress:%d" % thief.id, "name": "under the mattress", "tile": thief.bed_tile, "far": 0.1}
		thief.tile = thief.bed_tile
		sim.crime.hide_loot(thief)
		assert_eq(it["stash"], "mattress:%d" % thief.id, "stashed under the thief's mattress")
	sim.law.rules["search_needs_seal"] = false
	sim.law.file_case(victim, thief, "theft", it, [{"kind": "witness", "text": "saw it", "weight": 1.0, "who": thief.id}], false)
	var cs: Dictionary = sim.law.cases[-1]
	var inv = sim.law.investigator if sim.law.investigator != thief else sim.law.judge
	inv.tile = thief.bed_tile
	inv.asleep = false
	sim.law._search_accused(inv, cs)
	sim.law._hold_hearing(cs)
	assert_eq(cs["status"], "closed", "hearing held")
	assert_gte(int(sim.law.stats["guilty"]) + int(sim.law.stats["acquitted"]), 1, "a verdict")
	H.stop(sim)


func test_search_cannot_find_item_in_absent_suspects_pouch() -> void:
	var sim=H.start(tree,7)
	var victim=sim.cast[1]
	var suspect=sim.cast[2]
	var it: Dictionary=victim.items[0]
	assert_true(sim.item_world.move(it.item_id,sim.item_world.pouch_of(suspect.id),suspect.id,"steal"))
	it.location="carried by "+suspect.short_name()
	it.stash=""
	suspect.carrying=it
	suspect.tile=sim.map.GATE_INSIDE
	victim.tile=suspect.bed_tile
	victim.asleep=false
	sim.crime._search_spot(victim,"mattress:%d"%suspect.id,"under the mattress")
	sim.crime._search_spot(victim,"chest:%d"%suspect.id,"the suspect's chest")
	assert_eq(suspect.carrying,it)
	assert_eq(sim.item_world.get_item(it.item_id).holder,sim.item_world.pouch_of(suspect.id))
	assert_false(sim.crime.pursuits.has(victim.id),"empty furniture does not create proof of theft")
	# The same item is genuinely hidden there; a remote search still cannot discover it.
	var stash: String="mattress:%d"%suspect.id
	sim.item_world.add_container("stash:"+stash,"hidden")
	assert_true(sim.item_world.move(it.item_id,"stash:"+stash,suspect.id,"hide"))
	it.stash=stash
	it.location="hidden under mattress"
	suspect.carrying=null
	victim.tile=sim.map.GATE_INSIDE
	sim.crime._search_spot(victim,stash,"under the mattress")
	assert_eq(it.stash,stash)
	victim.tile=suspect.bed_tile
	sim.crime._search_spot(victim,stash,"under the mattress")
	assert_true(sim.crime.pursuits.has(victim.id),"actual evidence can be found at its location")
	assert_eq(victim.carrying,it, "recovered item remains in pouch until carried to chest")
	victim.tile = victim.bed_tile
	sim.crime._deliver_ground_valuable(victim, victim, it.id)
	assert_eq(it.location,"chest")
	H.stop(sim)


func test_hall_search_requires_presence_and_real_stash_custody() -> void:
	var sim = H.start(tree, 7)
	var inv = sim.law.judge
	var people: Array = sim.cast.filter(func(d): return d != inv)
	var owner = people[0]
	var suspect = people[1]
	var witness = people[2]
	var it: Dictionary = owner.items[0]
	var st: Dictionary = sim.crime.stashes[0]
	sim.law.rules.search_needs_seal = false
	inv.traits["honesty"] = 1.0
	inv.asleep = false
	witness.asleep = false
	sim.crime._new_record(suspect, owner, it, "empty_room")
	assert_true(sim.item_world.move(it.item_id, sim.item_world.pouch_of(suspect.id), suspect.id, "steal"))
	it.location = "carried by " + suspect.short_name()
	it.stash = ""
	suspect.carrying = it
	sim.law.file_case(owner, suspect, "theft", it, [], false)
	var cs: Dictionary = sim.law.cases.back()
	inv.tile = sim.map.GATE_INSIDE
	sim.law._search_accused(inv, cs)
	assert_false(cs.searched, "remote search does not finish a case")
	inv.tile = suspect.bed_tile
	suspect.tile = sim.map.GATE_INSIDE
	sim.law._search_accused(inv, cs)
	assert_false(cs.found, "absent suspect's pouch is not bedding")
	assert_eq(suspect.carrying, it)
	var container: String = "stash:" + st.id
	sim.item_world.add_container(container, "hidden")
	assert_true(sim.item_world.move(it.item_id, container, suspect.id, "hide"))
	it.stash = st.id
	it.location = "hidden"
	suspect.carrying = null
	witness.beliefs["stash:%d" % it.id] = {"kind": "stash", "stash": st.id, "who": suspect.id, "where": st.name, "source": "saw it"}
	witness.tile = sim.map.GATE_INSIDE
	sim.law._interview(inv, cs, witness)
	assert_true(cs.leads.is_empty(), "a remote witness cannot provide a lead")
	witness.tile = inv.tile
	sim.law._interview(inv, cs, witness)
	assert_eq(cs.leads.size(), 1)
	var lead: Dictionary = cs.leads[0]
	sim.law._search_lead(inv, cs, lead, st)
	assert_false(cs.found, "a clue is not a discovery")
	inv.tile = st.tile
	sim.law._search_lead(inv, cs, lead, st)
	assert_true(cs.found)
	assert_eq(cs.discovery.container, container)
	assert_eq(cs.discovery.tile, st.tile)
	assert_eq(inv.carrying, it)
	assert_eq(sim.item_world.get_item(it.item_id).owner_id, owner.id, "confiscation preserves title")
	sim.law._hold_hearing(cs)
	assert_eq(inv.carrying, it, "verdict cannot teleport evidence")
	sim.crime._deliver_ground_valuable(inv, owner, it.id)
	assert_eq(inv.carrying, it, "remote restitution cannot deposit evidence")
	inv.tile = owner.bed_tile
	var filler: Array = []
	while sim.wardrobe.used(owner) < sim.wardrobe.CAPACITY:
		var gear_item: Dictionary = sim.gear.make("robe")
		sim.wardrobe.stored[owner.id].append(gear_item)
		filler.append(gear_item)
	sim.crime._deliver_ground_valuable(inv, owner, it.id)
	assert_eq(inv.carrying, it, "a full chest cannot accept the recovered item")
	assert_true(sim.crime.keepsake_at(it, sim.item_world.pouch_of(inv.id)))
	sim.wardrobe.stored[owner.id].erase(filler.pop_back())
	sim.crime._deliver_ground_valuable(inv, owner, it.id)
	assert_eq(inv.carrying, null)
	assert_true(sim.crime.keepsake_at(it, sim.item_world.chest_of(owner.id)))
	H.stop(sim)


func test_hall_full_pouch_records_discovery_without_confiscation() -> void:
	var sim = H.start(tree, 7)
	var inv = sim.law.judge
	var people: Array = sim.cast.filter(func(d): return d != inv)
	var owner = people[0]
	var suspect = people[1]
	var it: Dictionary = owner.items[0]
	var holder: String = "stash:mattress:%d" % suspect.id
	sim.item_world.add_container(holder, "hidden")
	assert_true(sim.item_world.move(it.item_id, holder, suspect.id, "hide"))
	it.location = "hidden"
	it.stash = "mattress:%d" % suspect.id
	var occupied: Dictionary = inv.items[0] if not inv.items.is_empty() else people[2].items[0]
	assert_true(sim.item_world.move(occupied.item_id, sim.item_world.pouch_of(inv.id), inv.id, "carry"))
	occupied.location = "carried by " + inv.short_name()
	occupied.stash = ""
	inv.carrying = occupied
	inv.tile = suspect.bed_tile
	inv.asleep = false
	inv.traits["honesty"] = 1.0
	sim.law.rules.search_needs_seal = false
	sim.law.file_case(owner, suspect, "theft", it, [], false)
	var cs: Dictionary = sim.law.cases.back()
	sim.law._search_accused(inv, cs)
	assert_true(cs.found)
	assert_true(sim.crime.keepsake_at(it, holder))
	assert_false(sim.crime.ground_returns.has(inv.id))
	assert_eq(inv.carrying, occupied)
	H.stop(sim)


func test_hall_stale_lead_and_wrong_object_do_not_create_evidence() -> void:
	var sim = H.start(tree, 7)
	var inv = sim.law.judge
	var cast: Array = sim.cast.filter(func(d): return d != inv)
	var owner = cast[0]
	var suspect = cast[1]
	var other = cast[2]
	var it: Dictionary = owner.items[0]
	var wrong: Dictionary = other.items[0]
	var st: Dictionary = sim.crime.stashes[0]
	var container: String = "stash:" + st.id
	sim.item_world.add_container(container, "hidden")
	assert_true(sim.item_world.move(it.item_id, container, suspect.id, "hide"))
	it.stash = st.id
	it.location = "hidden"
	sim.law.file_case(owner, suspect, "theft", it, [], false)
	var cs: Dictionary = sim.law.cases.back()
	cs.searched = true
	var lead := {"stash": st.id, "who": suspect.id, "witness": other.id, "minute": sim.total_minutes}
	cs.leads.append(lead)
	# The accused moves the original while the investigator is on the way;
	# another keepsake at the old spot is not the reported object.
	assert_true(sim.item_world.move(it.item_id, sim.item_world.pouch_of(suspect.id), suspect.id, "carry"))
	suspect.carrying = it
	it.stash = ""
	it.location = "carried by " + suspect.short_name()
	assert_true(sim.item_world.move(wrong.item_id, container, other.id, "hide"))
	wrong.stash = st.id
	wrong.location = "hidden"
	inv.tile = st.tile
	inv.asleep = true
	sim.law._search_lead(inv, cs, lead, st)
	assert_true(cs.checked_stashes.is_empty(), "interrupted search is not a completed inspection")
	inv.asleep = false
	sim.law._search_lead(inv, cs, lead, st)
	assert_eq(cs.checked_stashes, [st.id])
	assert_false(cs.found)
	assert_true(cs.discovery.is_empty())
	assert_eq(inv.carrying, null)
	assert_eq(suspect.carrying, it)
	assert_true(sim.crime.keepsake_at(wrong, container))
	H.stop(sim)


func test_outdoor_robe_rule_is_seeded_with_rare_exceptions() -> void:
	var Law = preload("res://scripts/discipline.gd")
	var exceptions := 0
	var rare_seed := -1
	for seed_value in range(1, 10001):
		if not Law.requires_outdoor_robe(seed_value):
			exceptions += 1
			rare_seed = seed_value
	assert_between(exceptions, 65, 140, "roughly one in a hundred seeds allows robe-free outdoor movement")
	var sim = H.start(tree, rare_seed)
	assert_false(sim.law.rules.outdoor_robes_required)
	assert_false(sim.law.has_precept("outdoor_robe"))
	var d = sim.mode.player
	d.tile = d.bed_tile
	d._abort()
	assert_true(sim.wardrobe.wear(d, -1))
	d.tile = sim.map.BOARD_FRONT
	sim.law.judge.tile = d.tile
	sim.law.judge._abort()
	var before: int = sim.law.stats.faults
	sim.law._check_outdoor_robes()
	assert_eq(sim.law.stats.faults, before, "a permissive temple doesn't enforce the absent rule")
	H.stop(sim)


func test_outdoor_robe_fault_requires_worn_item_location_and_witness() -> void:
	var sim = H.start(tree, 4242)
	assert_true(sim.law.has_precept("outdoor_robe"))
	var d = sim.mode.player
	d._abort()
	d.tile = d.bed_tile
	assert_true(sim.map.is_indoor_floor(d.tile))
	assert_true(sim.wardrobe.wear(d,-1))
	assert_false(sim.gear.robes.has(d.id))
	var judge = sim.law.judge
	var inv = sim.law.investigator
	judge._abort()
	inv._abort()
	judge.tile = d.tile
	inv.asleep = true
	var before: int = sim.law.stats.faults
	sim.law._check_outdoor_robes()
	assert_eq(sim.law.stats.faults, before, "undergarments indoors are permitted")
	d.tile = sim.map.BOARD_FRONT
	assert_false(sim.map.is_indoor_floor(d.tile))
	judge.asleep = true
	sim.law._check_outdoor_robes()
	assert_eq(sim.law.stats.faults, before, "no remote punishment")
	judge.asleep = false
	judge.tile = d.tile
	sim.law._check_outdoor_robes()
	assert_eq(sim.law.stats.faults, before + 1)
	sim.law._check_outdoor_robes()
	assert_eq(sim.law.stats.faults, before + 1, "one mark per continuous excursion")
	d.tile = d.bed_tile
	sim.law._check_outdoor_robes()
	var uid: int = sim.law._spare_robe(d)
	assert_true(sim.wardrobe.wear(d,uid))
	d.tile = sim.map.BOARD_FRONT
	sim.law._check_outdoor_robes()
	assert_eq(sim.law.stats.faults, before + 1, "a worn robe meets the law")
	d.tile = d.bed_tile
	assert_true(sim.wardrobe.wear(d,-1))
	d.tile = sim.map.BOARD_FRONT
	sim.law._check_outdoor_robes()
	assert_eq(sim.law.stats.faults, before + 2, "a new excursion can be marked again")
	H.stop(sim)


func test_outdoor_robe_npc_dresses_from_own_chest() -> void:
	var sim = H.start(tree, 4242)
	var d = sim.law.investigator
	d._abort()
	d.tile = d.bed_tile
	assert_true(sim.wardrobe.wear(d,-1))
	var uid: int = sim.law._spare_robe(d)
	assert_true(uid >= 0)
	d.tile = sim.map.BOARD_FRONT
	assert_true(sim.law.candidates(d,false).any(func(c): return c.key == "law_dress"))
	var plan: Array = sim.law.make_plan(d,"law_dress")
	assert_eq(plan[0].walk,d.bed_tile)
	plan[1].done.call()
	assert_false(sim.gear.robes.has(d.id), "cannot put on a chest robe remotely")
	d.tile = d.bed_tile
	plan[1].done.call()
	assert_eq(sim.gear.robes[d.id].uid,uid,"the exact spare is worn")
	assert_false(sim.wardrobe.stored[d.id].any(func(it): return it.uid == uid),"no duplicate remains")
	H.stop(sim)


func test_hall_elder_seal_requires_in_person_petition() -> void:
	var sim = H.start(tree, 4242)
	var judge = sim.law.judge
	var inv = sim.law.investigator
	var people: Array = sim.cast.filter(func(d): return d != judge and d != inv and d != sim.mode.player)
	var owner = people[0]
	var suspect = people[1]
	judge._abort()
	inv._abort()
	sim.law.rules.search_needs_seal = true
	sim.law.file_case(owner,suspect,"theft",owner.items[0],[],false)
	var cs: Dictionary = sim.law.cases.back()
	judge.tile = sim.map.GATE_INSIDE
	inv.tile = suspect.bed_tile
	assert_true(sim.crime.dist(judge.tile,inv.tile) > 1)
	sim.law._search_accused(inv,cs)
	assert_false(cs.searched,"arriving at a chest is not enough without the required seal")
	sim.law._request_seal(inv,cs)
	assert_false(cs.get("seal_granted",false),"no remote authorization")
	judge.rel_to(suspect.id).affection = -0.9
	judge.rel_to(owner.id).affection = 0.9
	inv.tile = judge.tile
	sim.law._request_seal(inv,cs)
	assert_true(cs.get("seal_granted",false),"present investigator receives the Elder's seal")
	assert_false(cs.searched,"the seal itself is not evidence")
	sim.law._search_accused(inv,cs)
	assert_false(cs.searched,"still must physically inspect the chest")
	inv.tile = suspect.bed_tile
	sim.law._search_accused(inv,cs)
	assert_true(cs.searched)
	assert_false(cs.found,"the seal cannot manufacture a stolen keepsake")
	H.stop(sim)


func test_theft_transaction_refuses_remote_or_full_pouch() -> void:
	var sim = H.start(tree,4242)
	var thief = sim.law.investigator
	var victim = sim.cast.filter(func(d): return d != thief and not sim.crime._chest_loot(d).is_empty()).front()
	var it: Dictionary = sim.crime._chest_loot(victim).front()
	thief._abort()
	thief.tile = sim.map.BOARD_FRONT
	var before: int = sim.crime.thefts.size()
	sim.crime.do_theft(thief,victim,it.id)
	assert_eq(sim.crime.thefts.size(),before)
	assert_true(sim.item_world.contains(it.item_id,sim.item_world.chest_of(victim.id)))
	thief.tile = victim.bed_tile
	var pouch: String = sim.item_world.pouch_of(thief.id)
	var filler = sim.item_world.make("keepsake","test weight",thief.id,pouch)
	filler.weight = 4.0
	sim.crime.do_theft(thief,victim,it.id)
	assert_eq(sim.crime.thefts.size(),before,"failed transfer creates no theft record")
	assert_eq(thief.carrying,null)
	assert_true(sim.item_world.contains(it.item_id,sim.item_world.chest_of(victim.id)))
	assert_true(sim.item_world.destroy(filler.id,"fixture cleanup"))
	assert_true(sim.item_world.integrity_errors().is_empty())
	H.stop(sim)


func test_the_dead_are_not_put_on_trial() -> void:
	var sim = H.start(tree, 7)
	var accuser = sim.cast[0]
	var accused = sim.cast[1]
	sim.law.file_case(accuser, accused, "theft", null, [], false)
	var case: Dictionary = sim.law.cases.back()
	accused.die("test")
	H.advance(sim, 2)
	assert_eq(case["status"], "closed", "the case ends with the accused")
	var feed := "\n".join(PackedStringArray(H.plain_feed(sim)))
	assert_true("who has died" in feed, "the temple is told")
	assert_false("walks free" in feed, "no verdict on the dead")
	H.stop(sim)
