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

func _compose(path: Array) -> void:
	for key in path:
		var rows = c.panel_choices().filter(func(row): return row[0].begins_with("compose:" + key))
		if rows.is_empty():
			fail("Missing " + key + " among " + str(c.panel_choices()))
			return
		assert_true(c.choose(rows.front()[0]),key)
