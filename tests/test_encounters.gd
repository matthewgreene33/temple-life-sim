extends "res://tests/lib/talk_case.gd"

func _steal(a,b) -> void:
	s.mode.act("conversation_leave")
	var item = friend.items.filter(func(i): return i.location == "chest").front()
	for d in s.cast:
		if d not in [a,b]:
			d.tile = s.map.GATE_INSIDE
	a.tile = friend.bed_tile
	b.tile = a.tile
	a.fortune = -1.0 # force notice, leave the actual theft and report logic intact
	b.traits.honesty = 1.0
	b.traits.piety = 1.0
	b.traits.courage = 1.0
	b.rel_to(a.id).affection = 0
	a.scheme = {"type":"steal","target":friend.id}
	s.crime.do_theft(a,friend,item.id)
	assert_eq(a.carrying,item)
	assert_eq(s.item_world.get_item(item.item_id).holder,s.item_world.pouch_of(a.id))
	assert_true(c.encounters.has_event(n))
	c.encounters.step()
	assert_true(c.active.has("encounter"))
	assert_true(c.active.lines.front().text.contains(item.name))

func test_encounter_restore() -> void:
	_steal(p,n)
	var item = p.carrying
	var id = c.active.encounter.id
	n.traits.honesty = 0.1
	s.word.witness(n,p,"property_damage","breaking a screen")
	s.word.reports.get_or_add(n.id,[]).append(999)
	_compose(["case:probe","tone:0","volume:0","say","case:restore","tone:1","volume:0","cancel"])
	assert_eq(p.carrying,item)
	assert_true(s.word.reports[n.id].has(id))
	_compose(["case:restore","tone:0","volume:0","say"])
	assert_eq(p.carrying,null)
	assert_eq(item.location,"chest")
	assert_eq(s.item_world.get_item(item.item_id).holder,s.item_world.chest_of(friend.id))
	assert_false(s.word.reports[n.id].has(id))
	assert_true(s.word.reports[n.id].has(999))
	assert_true(c.information.sealed(n,"incident:%d" % id))
	s.crime.share_gossip(n,friend)
	assert_false(friend.beliefs.has("theft:%d" % item.id))

func test_encounter_witness_choice() -> void:
	n.coins = 1
	n.traits.greed = 0.2
	_steal(n,p)
	var coins = p.coins
	_compose(["case:probe","tone:0","volume:0","say","case:coin","tone:0","volume:0"])
	assert_eq(p.coins,coins)
	_compose(["say"])
	assert_eq(p.coins,coins+1)
	assert_eq(n.coins,0)
	assert_true(s.word.reports_about(p,n).is_empty())
	assert_false(c.choose("compose:say"))

func test_encounter_lie_and_no_auto_payment() -> void:
	_steal(p,n)
	_compose(["case:permission","tone:2","volume:1"])
	assert_true(c.Composer.preview(c).begins_with("[LIE]"))
	_compose(["say"])
	assert_true(c.active.lines[1].marker == "[LIE] ")
	assert_false(s.word.reports_about(n,p).is_empty())

func test_encounter_news() -> void:
	s.mode.act("conversation_leave")
	s.word.witness(n,friend,"theft","taking a coin")
	n.traits.greed = 1
	p.coins = 2
	assert_true(c.begin(n,p))
	_compose(["trade:source","tone:0","volume:0","say"])
	assert_true(p.mind.beliefs.is_empty())
	_compose(["trade:favor","tone:1","volume:0","say"])
	assert_eq(p.coins,2)
	assert_eq(book.owed(p,n),1)
	assert_false(p.mind.beliefs.is_empty())


func _set_encounter_chore() -> Vector2i:
	n.job = "dust"
	n.duty_room = s.map.room_at(friend.bed_tile)
	n.chores_done = false
	var tile: Vector2i = s.map.dustiest_tile(n.duty_room,p.id)
	s.map.dust[s.map.idx(tile)] = 0.6
	n.rel_to(p.id).affection = 0.8
	return tile

func test_encounter_explanation_then_counteroffer() -> void:
	_steal(p,n)
	p.coins = 2
	n.traits.greed = 0.0
	var id: int = c.active.encounter.id
	_compose(["case:explain","tone:0","volume:0","say","case:ask_price","tone:0","volume:0","say"])
	assert_true(s.word.reports[n.id].has(id))
	assert_eq(p.coins,2)
	_compose(["case:coin","tone:0","volume:0","say"])
	assert_true(c.active.has("encounter"))
	assert_true(s.word.reports[n.id].has(id))
	assert_eq(p.coins,2)
	assert_false(c.panel_choices().any(func(row): return row[0] == "compose:case:coin"))
	_compose(["case:admit","tone:0","volume:0","say"])
	assert_false(c.active.has("encounter"))
	assert_true(s.word.reports[n.id].has(id))

func test_encounter_chore_can_be_canceled_then_kept_by_work() -> void:
	_steal(p,n)
	var tile := _set_encounter_chore()
	var id: int = c.active.encounter.id
	_compose(["case:chore","tone:0","volume:0","cancel"])
	assert_true(book.current(p).is_empty())
	assert_true(s.word.reports[n.id].has(id))
	_compose(["case:chore","tone:0","volume:0","say"])
	var job: Dictionary = book.current(p)
	assert_eq(job.get("state"),"active")
	assert_false(s.word.reports[n.id].has(id))
	assert_true(c.information.sealed(n,"incident:%d" % id))
	# Use the same completion path as the player action, not a simulated promise.
	p._player_dusted(tile)
	assert_eq(job.get("state"),"kept")
	assert_true(c.information.sealed(n,"incident:%d" % id))

func test_encounter_chore_break_restores_only_the_witness_report() -> void:
	_steal(p,n)
	_set_encounter_chore()
	var id: int = c.active.encounter.id
	s.word.reports[n.id].append(999)
	_compose(["case:chore","tone:0","volume:0","say"])
	var job: Dictionary = book.current(p)
	assert_eq(job.get("state"),"active")
	assert_false(s.word.reports[n.id].has(id))
	assert_true(s.word.reports[n.id].has(999))
	s.total_minutes = job.until + 1.0
	book.step(1.0)
	assert_eq(job.get("state"),"broken")
	assert_false(c.information.sealed(n,"incident:%d" % id))
	assert_true(s.word.reports[n.id].has(id))
	assert_true(s.word.reports[n.id].has(999))


func test_encounter_bluff_keeps_evidence_and_marks_the_preview() -> void:
	_steal(p,n)
	var id: int = c.active.encounter.id
	_compose(["case:bluff","tone:0","volume:0"])
	assert_true(c.Composer.preview(c).begins_with("[BLUFF]"))
	assert_true(s.word.reports[n.id].has(id))
	_compose(["say"])
	assert_eq(c.active.lines[1].marker,"[BLUFF] ")
	assert_true(s.word.reports[n.id].has(id))
	assert_false(c.information.sealed(n,"incident:%d" % id))

func test_encounter_witness_can_demand_real_chore_instead_of_coin() -> void:
	_steal(n,p)
	p.job = "dust"
	p.duty_room = s.map.room_at(friend.bed_tile)
	p.chores_done = false
	var tile: Vector2i = s.map.dustiest_tile(p.duty_room,n.id)
	s.map.dust[s.map.idx(tile)] = 0.8
	n.traits.courage = 0.2
	var id: int = c.active.encounter.id
	var coins = p.coins
	_compose(["case:chore","tone:0","volume:0","say"])
	var job: Dictionary = book.current(n)
	assert_eq(job.get("state"),"active")
	assert_eq(p.coins,coins)
	assert_false(s.word.reports[p.id].has(id))
	n.tile = tile
	n._abort()
	n.goal_key = "promise"
	n.activity = "promise"
	book.step(10.0)
	assert_eq(job.get("state"),"kept")
	assert_true(c.information.sealed(p,"incident:%d" % id))

func test_promised_return_is_checked_in_person() -> void:
	_steal(p,n)
	var it = p.carrying
	n.rel_to(p.id).affection = 0.95
	_compose(["case:promise","tone:1","volume:0","cancel"])
	assert_true(c.restitution.cases.is_empty())
	_compose(["case:promise","tone:1","volume:0","say"])
	var r = c.restitution.cases.values().front()
	s.mode.act("conversation_leave")
	assert_true(book.summary(p).contains(it.name))
	s.mode.act("return",[friend.id])
	assert_true(r.placed)
	assert_eq(p.carrying,null)
	assert_eq(r.state,"waiting")
	s.total_minutes = r.due
	n.tile = s.map.GATE_INSIDE
	c.restitution.at_chest(n,friend,it.id)
	assert_eq(r.state,"waiting")
	assert_eq(s.word.make_plan(n,"word_verify")[0].walk,friend.bed_tile)
	it.location = "carried" # a stale display label cannot override the verified deposit
	n.tile = friend.bed_tile
	c.restitution.at_chest(n,friend,it.id)
	assert_eq(r.state,"verified")
	assert_false(s.word.reports[n.id].has(r.incident))

func test_broken_return_only_restores_own_report() -> void:
	_steal(n,p)
	var it = n.carrying
	_compose(["case:promise","tone:1","volume:0","say"])
	s.mode.act("conversation_leave")
	var r = c.restitution.cases.values().front()
	assert_eq(s.word.make_plan(n,"word_verify")[0].walk,friend.bed_tile)
	it.location = "chest" # a stale label cannot prove a return
	assert_false(c.restitution.can_check(p,friend))
	s.total_minutes = r.due
	assert_true(c.restitution.can_check(p,friend))
	s.mode.act("check_return",[friend.id])
	assert_eq(r.state,"missing")
	assert_true(s.word.reports[p.id].has(r.incident))
	assert_eq(n.carrying,it)
	assert_false(c.restitution.can_check(p,friend))

func test_permission_lie_waits_for_owner_and_can_be_challenged() -> void:
	_steal(p,n)
	n.rel_to(p.id).affection = 1.0
	n.rel_to(p.id).respect = 1.0
	_compose(["case:permission","tone:1","volume:0","say"])
	s.mode.act("conversation_leave")
	var r = c.restitution.cases.values().front()
	c.restitution.verify(n,r)
	assert_eq(r.state,"waiting")
	friend.tile = n.tile
	c.restitution.verify(n,r)
	assert_eq(r.state,"contradicted")
	assert_true(s.word.reports[n.id].has(r.incident))
	s.total_minutes += 200
	c.cooldowns.clear()
	assert_true(c.begin(n,p))
	assert_eq(c.active.memory.kind,"deceit")
	_compose(["memory:cold","tone:0","volume:0"])
	assert_true(c.Composer.preview(c).contains("[LIE]"))
	_compose(["cancel","memory:warm","tone:1","volume:0","say"])
	assert_eq(c.history.conversations,1)
	assert_true(s.word.reports[n.id].has(r.incident))

func test_training_callback_requires_real_shared_practice_and_is_once() -> void:
	s.mode.act("conversation_leave")
	assert_true(c.history.recent(n,p).is_empty())
	t._bond(p,n)
	s.total_minutes += 100
	c.cooldowns.clear()
	assert_true(c.begin(n,p))
	assert_eq(c.active.memory.kind,"practice")
	var before = n.rel_to(p.id).affection
	_compose(["memory:warm","tone:1","volume:0","cancel"])
	assert_eq(n.rel_to(p.id).affection,before)
	_compose(["memory:warm","tone:1","volume:0","say"])
	assert_true(n.rel_to(p.id).affection>before)
	assert_true(c.history.recent(n,p).is_empty())
	assert_true(c.history.recent(p,n).is_empty())

func test_debt_is_repaid_only_after_cleaning_the_room() -> void:
	s.mode.act("conversation_leave")
	c.cooldowns.clear()
	n.job = "dust"
	n.duty_room = "west_dorm"
	n.chores_done = false
	for y in s.map.rooms[n.duty_room].rect.size.y:
		for x in s.map.rooms[n.duty_room].rect.size.x:
			var at = s.map.rooms[n.duty_room].rect.position+Vector2i(x,y)
			if s.map.in_bounds(at):
				s.map.dust[s.map.idx(at)] = 0.7
	book.credit(p,n)
	assert_eq(book.debtor(n,c),p)
	assert_true(c.begin(n,p))
	assert_eq(c.active.private_offer.kind,"dust")
	_compose(["private:yes","tone:0","volume:0","cancel"])
	assert_eq(book.owed(p,n),1)
	_compose(["private:yes","tone:0","volume:0","say"])
	assert_eq(book.owed(p,n),0)
	var j = book.current(p)
	assert_eq(j.state,"active")
	s.mode.act("conversation_leave")
	p.tile = j.tile
	p._dusted(j.tile)
	assert_eq(j.state,"kept")
	assert_eq(c.history.recent(n,p).kind,"kept")

func test_spill_stains_only_the_actual_robe_and_makes_a_memory() -> void:
	s.mode.act("conversation_leave")
	n.traits.kindness = 0.0
	var robe = s.gear.robes[p.id]
	s._spill(p,[n])
	assert_eq(robe.wear,s.wardrobe.WEAR_MINUTES)
	assert_eq(c.history.recent(p,n).kind,"mockery")
	p.tile = p.bed_tile
	assert_true(s.wardrobe.wear(p,-1))
	n.traits.kindness = 1.0
	s._spill(p,[n])
	assert_false(s.gear.robes.has(p.id))
	assert_eq(c.history.recent(p,n).kind,"kindness")

func test_npc_witness_agrees_only_on_arrival_and_checks_the_chest() -> void:
	s.mode.act("conversation_leave")
	var w = s.cast.filter(func(d): return d not in [p,n,friend] and d.role=="outer").front()
	var it = friend.items.filter(func(i): return i.location=="chest").front()
	for d in s.cast:
		d.tile = s.map.GATE_INSIDE
	n.tile = friend.bed_tile
	w.tile = n.tile
	w._abort()
	w.rel_to(n.id).affection = 0.8
	w.rel_to(n.id).grudge = 0.0
	w.traits.honesty = 1
	w.traits.piety = 1
	n.fortune = -1
	n.scheme = {"type":"steal","target":friend.id}
	s.crime.do_theft(n,friend,it.id)
	var inc = s.word.incidents.back()
	s.word.reports.get_or_add(w.id,[]).assign([inc.id])
	w.tile = s.map.GATE_INSIDE
	assert_false(c.restitution.npc_offer(n,w))
	w.tile = n.tile
	assert_eq(s.word.silence(n,w),"restitution")
	assert_true(s.word.reports_about(w,n).is_empty())
	var job = c.restitution.cases.values().front()
	c.restitution.at_chest(n,friend,it.id)
	assert_true(job.placed)
	s.total_minutes = job.due
	c.restitution.at_chest(w,friend,it.id)
	assert_eq(job.state,"verified")


func test_inspection_is_a_real_historical_possession_fact() -> void:
	_steal(p,n)
	var item: Dictionary = p.carrying
	var id: int = c.active.encounter.id
	var key := Vector2i(id,n.id)
	_compose(["case:inspect_item","tone:0","volume:0","cancel"])
	assert_false(c.encounters.inspections.has(key), "preview cannot create evidence")
	_compose(["case:inspect_item","tone:0","volume:0","say"])
	assert_true(c.encounters.inspections.has(key))
	var proof: Dictionary = c.encounters.inspections[key]
	assert_eq(proof.item_id,item.item_id)
	assert_eq(proof.holder,p.id)
	assert_eq(proof.observer,n.id)
	assert_eq(proof.minute,s.total_minutes)
	assert_eq(p.carrying,item, "inspection is not a transfer")
	assert_true(s.word.reports[n.id].has(id), "inspection is not a silence deal")
	assert_false(c.panel_choices().any(func(row): return row[0] == "compose:case:inspect_item"), "cannot farm repeated inspection")
	assert_true(s.gear.drop_valuable(p,item.id).ok)
	assert_eq(c.encounters.inspections[key],proof, "later movement does not rewrite historical observation")


func test_witness_inspection_checks_current_custody() -> void:
	_steal(n,p)
	var item: Dictionary = n.carrying
	var id: int = c.active.encounter.id
	_compose(["case:inspect_item","tone:0","volume:0"])
	assert_true(s.gear.drop_valuable(n,item.id).ok)
	_compose(["say"])
	assert_false(c.encounters.inspections.has(Vector2i(id,p.id)), "a stale preview does not create proof")
	assert_true(s.word.reports[p.id].has(id))
