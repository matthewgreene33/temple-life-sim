extends "res://tests/lib/talk_case.gd"
## Talk makes people do things: look for themselves, warn a friend, ask the one who said it.
const GREEDY := {"k": "is", "v": "greedy"}


func _say(from, to, subject, think: Dictionary, more := {}) -> Dictionary:
	var d := {"i": "chat", "subject": subject, "think": think}
	d.merge(more)
	return c.say(from, to, one(d), {"id": -1, "opener": from.id, "other": to.id, "log": [], "closed": {}, "met": true, "pending": []})


func _dos(d) -> Array:
	return c.afterwards.urges.get(d.id, []).map(func(u): return u.do)


func test_news_of_a_fire_makes_people_go_and_look() -> void:
	n.traits.curiosity = 0.9
	var room: String = "refectory"
	c.news.happened("fire", [], Vector2i(-50, -50), "", room)
	c.news.events[0].saw = [p.id]
	c.news.events[0].slept = []
	_say(p, n, {"event": 0}, {"k": "there", "v": "saw"})
	assert_eq(_dos(n), ["look"])
	s.total_minutes += 180
	assert_eq(c.afterwards.candidates(n, false, false)[0].key, "after:look")
	var plan: Array = c.afterwards.make_plan(n, "look")
	assert_eq(s.map.room_at(plan[0].walk), room, "they walk to the burned room")
	plan[1].done.call()
	assert_true(c.news.was(n, {"event": 0}, "went"), "and can say so afterwards")
	assert_eq(_dos(n), [])


func test_a_friend_warns_a_friend() -> void:
	n.rel_to(friend.id).affection = 0.7
	friend.traits.humour = 0.0
	n.rel_to(p.id).affection = 0.0
	_say(p, n, {"who": friend.id}, GREEDY)
	assert_eq(_dos(n), ["tell"])
	var line: Dictionary = c.afterwards.lines(n, friend)[0]
	assert_eq(c.pieces.problem(line, n, friend, func(_re): return {}), "")
	var before: float = friend.rel_to(p.id).affection
	c.say(n, friend, line, {"id": -1, "opener": n.id, "other": friend.id, "log": [], "closed": {}, "met": true, "pending": []})
	assert_true(friend.rel_to(p.id).affection < before, "they hold it against you, not against the messenger")
	assert_eq(_dos(n), [], "said once is enough")


func test_the_bold_go_and_ask() -> void:
	friend.traits.courage = 0.9
	friend.traits.pride = 0.9
	_say(p, n, {"who": friend.id}, GREEDY)
	_say(n, friend, {"who": friend.id}, GREEDY, {"heard": p.id})
	assert_true("face" in _dos(friend))
	var line: Dictionary = c.afterwards.lines(friend, p)[0]
	assert_eq(line.ideas[0].i, "ask")
	assert_eq(c.pieces.problem(line, friend, p, func(_re): return {}), "", str(line))
	assert_eq(c.words.topic(line.ideas[0].topic, friend, p), "Am I greedy?")


func test_a_false_messenger_is_found_out() -> void:
	_say(p, n, {"who": n.id}, GREEDY, {"heard": friend.id})
	var before: float = n.rel_to(p.id).affection
	var no := GREEDY.duplicate()
	no["not"] = true
	_say(friend, n, {"who": n.id}, no)
	assert_true(n.rel_to(p.id).affection < before, "the friend says the opposite, so somebody lied")


func test_praise_for_a_room_brings_visitors() -> void:
	n.rel_to(p.id).affection = 0.9
	c.opinions.swayed[n.id] = {"place:buddha_hall|" + c.small.sig({"k": "is", "v": "beautiful"}): 0.8}
	_say(p, n, {"place": "buddha_hall"}, {"k": "is", "v": "beautiful"})
	assert_eq(_dos(n), ["visit"])


func test_the_player_is_never_sent_anywhere() -> void:
	c.news.happened("fire", [], Vector2i(-50, -50), "", "refectory")
	_say(n, p, {"event": 0}, {"k": "blame", "thing": {"who": friend.id}})
	assert_eq(_dos(p), [])


func test_somebody_who_talks_about_themselves_is_not_named_twice() -> void:
	assert_eq(c.words._about_teller("Song Hua wants one thing", "Song Hua"), "they want one thing")
	assert_eq(c.words._about_teller("Tang Li salted Bai Li's tea", "Bai Li"), "Tang Li salted their tea")
	assert_eq(c.words._about_teller("Tang Li is kind", "Bai Li"), "Tang Li is kind")


func test_small_talk_does_not_stop_somebody_who_is_expected() -> void:
	n.goal_key = "elders:call_drill"
	n.activity = ""
	friend.activity = ""
	friend.tile = s.word._near_tile(n.tile)
	assert_true(c.open_with(friend, n, one(_line("frogs"))))
	c._hold(c.talks.back())
	assert_true(n.activity != "conversation", "they answer on the way")


func test_nobody_stands_talking_in_a_doorway() -> void:
	var gap := Vector2i(-1, -1)
	for y in range(1, s.map.H - 1):
		for x in range(1, s.map.W - 1):
			var t := Vector2i(x, y)
			if s.map.walkable(t) and not s.map.walkable(t + Vector2i.LEFT) and not s.map.walkable(t + Vector2i.RIGHT) and s.map.walkable(t + Vector2i.DOWN):
				gap = t
	assert_true(gap.x > 0, "the temple has a doorway")
	n.goal_key = ""
	n.activity = ""
	friend.activity = ""
	n.tile = gap
	friend.tile = gap + Vector2i.DOWN
	assert_true(c.open_with(friend, n, one(_line("frogs"))))
	c._hold(c.talks.back())
	assert_true(n.activity != "conversation", "they answer, and leave the way free")


func _line(subject) -> Dictionary:
	return {"i": "chat", "subject": subject, "think": {"k": "is", "v": "honest"}}
