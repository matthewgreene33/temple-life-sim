extends "res://tests/lib/test_case.gd"
const H = preload("res://tests/lib/sim_harness.gd")
var s
var c
var t
var p
var n
var book
var friend

func before_each() -> void:
	s = H.start(tree, 4242)
	s.mode.set_watch(false)
	c = s.conversations
	t = c.threads
	p = s.mode.player
	n = s.cast.filter(func(d): return d != p and d.role == "outer" and s.gear.hand_of(d) == null).front()
	for d in [p,n]:
		d._abort()
		d.tile = s.map.BOARD_FRONT
	n.tile += Vector2i.DOWN
	n.traits.kindness = 1
	n.energy = 1.0
	n.rel_to(p.id).affection = 0.2
	n.rel_to(p.id).grudge = 0
	n.traits.greed = 0.3
	n.traits.honesty = 0.1
	book = c.obligations
	friend = s.cast.filter(func(d): return d != n and d != p and d.role == "outer").front()
	friend._abort()
	friend.tile = n.tile + Vector2i.DOWN
	friend.rel_to(p.id).grudge = 0
	friend.rel_to(p.id).affection = 0.4
	friend.rel_to(n.id).grudge = 0
	s.word.player_saw.clear()
	s.word.public_deeds_seen.clear()
	p.mind.beliefs.clear()
	n.mind.beliefs.clear()
	s.mode.act("talk_to", [n.id])

func after_each() -> void:
	H.stop(s)

func pick(key: String) -> void:
	assert_true(c.choices().any(func(o): return o[0] == "ask:" + key), "available " + key)
	s.mode.act("conversation_choice", ["ask:" + key])

func belief(person, about, k: String) -> void:
	person.mind.beliefs[k] = {"key":k,"kind":"rumour","about":about.id,"text":k,
		"action":"","partner":-1,"truth":true,"secret":true,"valence":-0.4,"juicy":0.8,"day":s.day(),"level":0}

func select_info(kind: String, prefix := "", bluff := false) -> void:
	assert_true(c.choose("info:menu"))
	for i in c.active.catalog.size():
		var d = c.active.catalog[i]
		if d.kind == kind and d.get("bluff",false) == bluff:
			assert_true(c.choices()[i][1].begins_with(prefix))
			s.mode.act("conversation_choice",["info:pick:%d" % i])
			assert_true(c.preview().begins_with(prefix))
			assert_true(c.choices()[0][1].begins_with(prefix))
			return
	fail("missing offer " + kind)

func test_information_trade_and_conflicting_testimony() -> void:
	s.word.witness(p,friend,"property_damage","breaking a screen")
	var k = "incident:%d" % s.word.incidents.back().id
	var cash = p.coins
	select_info("coin")
	assert_eq(p.coins,cash)
	assert_true(c.choose("info:confirm"))
	assert_eq(p.coins,cash+1)
	assert_true(n.mind.beliefs.has(k))
	assert_false(s.word.recent_observations(n).any(func(r): return c.Word.observation_key(r) == k))
	var before = n.rel_to(p.id).respect
	select_info("deny","[LIE]")
	assert_true(c.choose("info:confirm"))
	assert_true(c.information.accounts[n.id][k].back().conflict)
	assert_true(n.rel_to(p.id).respect < before)
	assert_true(n.mind.beliefs[k].truth)

func test_information_bluff() -> void:
	n.traits.pride = 1
	n.traits.courage = 1
	var coins = n.coins
	select_info("demand","[BLUFF]",true)
	assert_true(c.choose("info:confirm"))
	assert_eq(n.coins,coins)
	assert_eq(c.information.demands.back().result,"refused")
	assert_true(c.information.demands.back().claim.is_empty())
	assert_true(s.word.recent_observations(n).any(func(r): return r.offence == "blackmail"))
	assert_true(n.rel_to(p.id).grudge > 0)
	assert_false(c.information.can_demand(p,n))

func test_information_paid_silence() -> void:
	belief(p,n,"hidden")
	n.traits.courage = 0
	n.traits.pride = 0
	select_info("demand","[HEARSAY]")
	assert_true(c.choose("info:confirm"))
	assert_true(c.information.sealed(p,"hidden"))
	assert_false(s.minds.gossip(p,friend).contains("hidden"))
	assert_false(friend.mind.beliefs.has("hidden"))
	s.mode.act("conversation_leave")
	p.tile = friend.tile
	assert_true(c.begin(p,friend))
	select_info("break")
	assert_true(c.choose("info:confirm"))
	assert_true(friend.mind.beliefs.has("hidden"))
	assert_false(c.information.sealed(p,"hidden"))

func test_information_npc_cannot_autocharge_player() -> void:
	s.mode.act("conversation_leave")
	var coins = p.coins
	belief(n,p,"personal")
	assert_true(c.information.npc_demand(n,p))
	assert_eq(p.coins,coins)
	assert_true(c.choose("info:refuse"))
	assert_eq(p.coins,coins)
	assert_true(s.word.reports_about(p,n).size() > 0)

func test_information_expose() -> void:
	s.mode.act("conversation_leave")
	var elder = s.word.authorities().front()
	elder._abort()
	elder.tile = p.tile
	elder.traits.honesty = 1
	belief(n,p,"personal")
	assert_true(c.information.npc_demand(n,p))
	assert_true(c.choose("info:expose"))
	assert_eq(c.information.demands.back().result,"reported")
	assert_true(s.word.cases.any(func(cs): return cs.reporter == p.id and cs.authority == elder.id))

func test_information_stale_trade_and_swap() -> void:
	belief(n,friend,"second")
	belief(p,friend,"first")
	select_info("swap","[HEARSAY]")
	n.mind.beliefs.clear()
	assert_true(c.choose("info:confirm"))
	assert_false(n.mind.beliefs.has("first"))
	belief(n,friend,"second")
	select_info("swap","[HEARSAY]")
	assert_true(c.choose("info:confirm"))
	assert_true(n.mind.beliefs.has("first") and p.mind.beliefs.has("second"))

func test_information_favor_and_cancel() -> void:
	belief(p,friend,"first")
	select_info("favor","[HEARSAY]")
	assert_true(c.choose("info:cancel"))
	assert_eq(book.owed(n,p),0)
	select_info("favor","[HEARSAY]")
	assert_true(c.choose("info:confirm"))
	assert_eq(book.owed(n,p),1)

func test_information_lie_request() -> void:
	t.schedule(p,n,"meet",945.0)
	pick("favor")
	assert_true(c.choices().any(func(row): return row[0]=="ask:job:lie" and row[1].begins_with("[LIE]")))
	pick("job:lie")
	pick("target:%d" % friend.id)
	pick("terms:free")
	assert_true(c.preview().begins_with("[LIE]"))
	assert_true(c.choices()[0][1].begins_with("[LIE]"))
	pick("confirm")
	assert_true(c.active.lines[0].marker == "[LIE] ")
	assert_false(book.jobs[1].get("message","").contains("[LIE]"))

func test_information_training_both_directions() -> void:
	t.schedule(p,n,"practice",945.0,"yard",false)
	var plan = t.plans[1]
	s.total_minutes = plan.at
	for d in [p,n]:
		d.tile = t.destination(plan,d)
		d.activity = "train"
		var other = p if d == n else n
		d.rel_to(other.id).affection = 0.12
		d.rel_to(other.id).respect = 0.0
	for i in 5:
		t.step()
		s.total_minutes += 1
	assert_eq(plan.status,"scheduled")
	assert_eq(n.rel_to(p.id).affection,0.12)
	t.step()
	t.step()
	for pair in [[p,n],[n,p]]:
		assert_between(pair[0].rel_to(pair[1].id).affection,0.319,0.321)
		assert_between(pair[0].rel_to(pair[1].id).respect,0.099,0.101)

func test_information_unscheduled_practice_once() -> void:
	s.mode.act("conversation_leave")
	p.activity = "train"
	n.activity = "train"
	for d in [p,n]:
		var o = n if d == p else p
		d.rel_to(o.id).affection = 0.0
		d.rel_to(o.id).respect = 0.0
		d.rel_to(o.id).grudge = 0.0
	for i in 25:
		t.step()
		s.total_minutes += 1
	for pair in [[p,n],[n,p]]:
		assert_between(pair[0].rel_to(pair[1].id).affection,0.199,0.201)
		assert_between(pair[0].rel_to(pair[1].id).respect,0.099,0.101)

func test_information_news_choice_is_exact() -> void:
	belief(p,friend,"first")
	belief(p,friend,"second")
	c.active.opener = n.id
	c.active.other = p.id
	c.active.pending = "news"
	assert_false(c.choose("warm"))
	assert_true(c.choices().any(func(row): return row[0] == "news:second" and row[1].begins_with("[HEARSAY]")))
	assert_true(c.choose("news:second"))
	assert_false(n.mind.beliefs.has("first"))
	assert_true(n.mind.beliefs.has("second"))

func test_information_buy_silence_specific_to_one_record() -> void:
	n.traits.greed = 1
	n.traits.honesty = 0
	s.word.witness(n,p,"property_damage","breaking a screen")
	var first = s.word.incidents.back().id
	s.word.witness(n,p,"theft","taking a coin")
	var second = s.word.incidents.back().id
	s.word.reports[n.id] = [first,second]
	select_info("silence")
	assert_true(c.choose("info:confirm"))
	assert_eq(s.word.reports[n.id],[first])
	assert_true(c.information.sealed(n,"incident:%d" % second))
	assert_false(c.information.sealed(n,"incident:%d" % first))

func test_information_trade_no_cash() -> void:
	belief(p,friend,"first")
	n.coins = 0
	select_info("coin","[HEARSAY]")
	assert_true(c.choose("info:confirm"))
	assert_false(n.mind.beliefs.has("first"))
	assert_eq(n.coins,0)

func test_information_bluff_button_and_transcript() -> void:
	var panel = s.mode._conversation_panel
	for caption in ["Information, silence","Threaten exposure","[BLUFF]","Blunt","Normal"]:
		var buttons = panel._choices.get_children().filter(func(button): return button.text.begins_with(caption))
		assert_eq(buttons.size(),1,caption)
		if buttons.is_empty():
			return
		buttons.front().pressed.emit()
		assert_true(c.information.demands.is_empty())
	assert_true(panel._transcript.get_parsed_text().contains("[BLUFF]"))
	assert_true(panel._choices.get_child(0).text.begins_with("[BLUFF]"))
	panel._choices.get_child(0).pressed.emit()
	assert_true(panel._transcript.get_parsed_text().contains("[BLUFF]"))
	assert_false(c.information.demands.back().words.contains("[BLUFF]"))

func test_information_training_four_people_keep_pairs() -> void:
	s.mode.act("conversation_leave")
	var fourth = s.cast.filter(func(d): return d not in [p,n,friend]).front()
	var group = [p,n,friend,fourth]
	for d in group:
		d._abort()
		d.asleep = false
		d.activity = "train"
		d.tile = s.map.BOARD_FRONT + Vector2i(group.find(d),1)
		for other in group:
			if other != d:
				d.rel_to(other.id).grudge = 0
				d.rel_to(other.id).affection = 0
	for i in 8:
		t.step()
		s.total_minutes += 1
	assert_eq(t.practice_pairs.size(),2)
	for pair in [[p,n],[n,p],[friend,fourth],[fourth,friend]]:
		var a = pair[0]
		assert_true(s.cultivation.training_partner(a) == pair[1])
		for b in group:
			if a != b:
				assert_eq(a.rel_to(b.id).affection,0.2 if b == pair[1] else 0.0)

func test_information_npc_believes_false_rumor_without_creating_evidence() -> void:
	s.mode.act("conversation_leave")
	belief(n,friend,"bad_tip")
	n.mind.beliefs.bad_tip.truth = false
	assert_true(s.minds.choose_partner(n,"secret_target") == friend)
	friend.coins = 0
	friend.traits.courage = 0
	friend.traits.pride = 0
	var cash = n.coins
	var action = s.minds.MindData.action("blackmail")
	s.minds.finish_action(n,action,friend)
	assert_eq(c.information.demands.size(),1)
	if c.information.demands.is_empty():
		return
	assert_false(c.information.demands[0].claim.direct)
	assert_eq(c.information.demands[0].result,"refused")
	assert_eq(n.coins,cash)
	assert_true(s.minds.choose_partner(n,"secret_target") == null)
	assert_false(s.word.recent_observations(n).any(func(r): return r.line.contains("bad_tip")))

func test_information_npc_exchange_both_speakers() -> void:
	s.mode.act("conversation_leave")
	belief(n,p,"first")
	belief(friend,p,"second")
	n.traits.greed = 1
	friend.traits.curiosity = 1
	friend.traits.loyalty = 0
	var session = c._session(n,friend)
	assert_true(c.information.npc_trade(c,session,n,friend))
	assert_true(n.mind.beliefs.has("second"))
	assert_true(friend.mind.beliefs.has("first"))
	assert_eq(session.lines.back().speaker,friend.id)

func _compose(path: Array) -> void:
	for key in path:
		var rows = c.panel_choices().filter(func(row): return row[0].begins_with("compose:" + key))
		if rows.is_empty():
			fail("Missing " + key + " among " + str(c.panel_choices()))
			return
		assert_true(c.choose(rows.front()[0]),key)

func test_composer_back_cancel_and_practice() -> void:
	var original = c.active.duplicate(true)
	var affection = n.rel_to(p.id).affection
	_compose(["ask:favor","ask:practice","ask:at:","tone:1","volume:0"])
	assert_true("Whisper" in c.Composer.preview(c))
	_compose(["back","back","back"])
	assert_eq(c.active.draft.stage,"time")
	_compose(["cancel"])
	assert_eq(c.active,original)
	assert_eq(n.rel_to(p.id).affection,affection)
	assert_false(t._has_plan(p.id,n.id))
	_compose(["ask:favor","ask:practice","ask:at:","tone:0","volume:0","say"])
	assert_true(t._has_plan(p.id,n.id))
	assert_eq(c.active.lines.front().volume,"Whisper")
	assert_false(c.choose("compose:say"))

func test_composer_evidence_and_denial() -> void:
	assert_false(c.panel_choices().any(func(row): return row[0] == "compose:group:accuse"))
	s.word.witness(p,n,"property_damage","breaking a screen")
	s.word.witness(p,friend,"theft","taking a coin")
	_compose(["group:accuse"])
	assert_eq(c.panel_choices().filter(func(row): return row[0].begins_with("compose:witness_show:")).size(),1)
	_compose(["witness_show:","tone:2","volume:1","cancel"])
	assert_true(c.active.lines.is_empty())
	var cash = p.coins
	_compose(["info:menu","intent:coin","claim:","info:pick:","tone:0","volume:1","cancel"])
	assert_eq(cash,p.coins)
	assert_true(n.mind.beliefs.is_empty())
	_compose(["info:menu","intent:deny","claim:","tone:2","volume:1"])
	var preview = c.Composer.preview(c)
	assert_true(preview.begins_with("[LIE]"))
	_compose(["say"])
	assert_eq(c.active.lines.front().marker,"[LIE] ")
	assert_true(c.active.lines.front().text in preview)
	_compose(["group:accuse","witness_show:","tone:1","volume:0","say"])
	assert_eq(c.active.witness_turn.record.who,n.id)
	_compose(["thread:side","tone:0","volume:1","say"])
	assert_true(c.active.heard_side)

func test_composer_incoming_does_not_disclose_until_confirmed() -> void:
	c.active = c._session(n,p)
	c.active.pending = "interests"
	var before = n.mind.interests_known_about(p.id).duplicate()
	_compose(["warm","tone:1","volume:1"])
	var preview = c.Composer.preview(c)
	assert_eq(n.mind.interests_known_about(p.id),before)
	_compose(["cancel"])
	assert_eq(c.active.pending,"interests")
	_compose(["warm","tone:1","volume:1","say"])
	assert_true(c.active.lines.front().text in preview)
	assert_true(n.mind.interests_known_about(p.id).size() > before.size())

func test_composer_all_question_variants_and_hearing() -> void:
	var original = c.active.duplicate(true)
	for topic in c.Composer.SUBJECTS:
		var variants := []
		for tone in 3:
			c.active = original.duplicate(true)
			_compose(["group:questions",topic,"tone:" + str(tone),"volume:0"])
			var preview = c.Composer.preview(c)
			assert_true(c.active.lines.is_empty())
			_compose(["say"])
			var line = c.active.lines.front()
			assert_true(line.text in preview,topic)
			assert_eq(line.volume,"Whisper")
			variants.append(line.text)
		assert_true(variants[0] != variants[1])
		assert_true(variants[1] != variants[2])
	c.active = original.duplicate(true)
	friend.asleep = false
	friend.tile = p.tile
	var start = friend.memories.duplicate(true)
	_compose(["group:questions","check_in","tone:1","volume:0","say"])
	assert_eq(friend.memories,start)
	_compose(["warm","tone:1","volume:2","say"])
	assert_true(friend.memories.any(func(m): return c.active.lines[2].text in m.text))

func test_composer_resume_legacy_draft() -> void:
	assert_true(c.choose("ask:place"))
	assert_true(c.choose("ask:well"))
	assert_true(c.choose(c.choices().front()[0]))
	_compose(["resume","tone:0","volume:0"])
	assert_true("well" in c.Composer.preview(c))
	assert_false(t._has_plan(p.id,n.id))
	_compose(["cancel","discard"])
	assert_false(c.active.has("draft"))
	assert_true(c.active.lines.is_empty())
