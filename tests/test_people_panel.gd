extends "res://tests/lib/talk_case.gd"
## The people page: only what you know, reachable during a talk.


func test_only_people_you_have_met_and_the_talked_about_come_first() -> void:
	var panel = s.ui.people
	for d in s.cast:
		s.mode.knowledge.record(d.id).met = d in [n, friend]
	c.facts.believe(p, n, {"p": "did", "who": friend.id, "what": "theft", "src": "saw"}, false)
	assert_eq(panel.people().filter(func(d): return d.role != "prior").map(func(d): return d.id), [friend.id, n.id])
	assert_eq(panel.people(friend.short_name().to_upper())[0], friend)
	panel.open(friend.id)
	assert_true("%s told you" % n.short_name() in panel._page.text, panel._page.text)


func test_it_says_where_you_saw_them_not_where_they_are() -> void:
	var k = s.mode.knowledge
	k.record(friend.id).merge({"met": true, "last_room": "kitchen", "last_time": s.total_minutes}, true)
	friend.tile = s.map.rooms["scripture"]["rect"].get_center() if s.map.rooms.has("scripture") else s.map.GATE_INSIDE
	if not k.can_see_person(friend):
		assert_eq(s.ui.people._where(friend), s.map.room_name("kitchen"))
		s.mode.go_to_person(friend.id)
		assert_eq(s.map.room_at(s.mode._pending.tile), "kitchen")
	else:
		assert_true(false, "the test needs them out of sight")


func test_a_question_starts_from_the_page_without_ending_the_talk() -> void:
	talk()
	s.mode.show_conversation()
	s.mode.knowledge.record(friend.id).met = true
	s.ui.people.open(friend.id)
	assert_true(s.ui.people._ask.visible)
	s.ui.people._ask_about()
	assert_false(s.ui.people.visible)
	assert_false(c.active.is_empty(), "still talking")
	assert_eq(s.mode._conversation_panel.line.ideas[0].topic.who, friend.id)


func test_a_talk_opened_before_the_first_frame_shows_the_real_portrait() -> void:
	assert_true(n._art == null, "nothing has been drawn yet")
	talk()
	s.mode.show_conversation()
	assert_eq(s.mode._conversation_panel._portrait.subject, n)
	assert_not_null(n.get_portrait("calm"), "not the plain stand-in")


func test_something_that_happened_has_its_own_way_in() -> void:
	c.news.events.clear()
	c.news.happened("fire", [], p.tile)
	talk()
	s.mode.show_conversation()
	var panel = s.mode._conversation_panel
	panel.group = panel.NEWS
	panel._start_news({"event": 0}, "tell")
	assert_eq(c.problem(panel.line, n), "", "one tap makes a whole sentence")
	panel._fill_builder()
	assert_eq(c.small.events(p, n).size(), 1)
	panel._start_news({"event": 0}, "ask")
	assert_eq(c.problem(panel.line, n), "")
	assert_eq(panel._news_way(panel.line.ideas[0]), "ask")
	panel._start_news({"event": 0}, "opinion")
	panel._fill_builder()
	assert_true(c.problem(panel.line, n) != "", "an opinion is theirs to choose")
