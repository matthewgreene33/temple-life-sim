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
