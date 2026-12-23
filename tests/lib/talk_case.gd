extends "res://tests/lib/test_case.gd"
## A player (p), somebody to talk to (n) and a third person (friend), standing together and free.
const H = preload("res://tests/lib/sim_harness.gd")
const Data = preload("res://scripts/talk/talk_data.gd")
const Pieces = preload("res://scripts/talk/pieces.gd")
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
	book = c.obligations
	p = s.mode.player
	var outers: Array = s.cast.filter(func(d): return d != p and d.role == "outer" and d.age >= 18 and s.gear.hand_of(d) == null)
	n = outers[0]
	friend = outers[1]
	p.age = maxi(p.age, 20)
	for d in [p, n, friend]:
		settle(d, s.map.BOARD_FRONT)
	n.tile += Vector2i.DOWN
	friend.tile = s.map.BOARD_FRONT + Vector2i(0, 9)
	for d in [n, friend]:
		d.energy = 1.0
		d.rel_to(p.id).affection = 0.3
		d.rel_to(p.id).grudge = 0.0
	n.traits.kindness = 0.8
	n.traits.greed = 0.3
	s.word.player_saw.clear()
	s.word.public_deeds_seen.clear()
	for d in [p, n]:
		d.mind.beliefs.clear()
	c.next_invitation_at = 1.0e9


func after_each() -> void:
	H.stop(s)


func settle(d, tile: Vector2i) -> void:
	d._abort()
	d.asleep = false
	d.goal_key = ""
	d.tile = tile
	d.sync_pos()


func talk() -> void:
	c.cooldowns.clear()
	c.finish()
	assert_true(c.begin(p, n), "the talk opens")


static func one(d: Dictionary, tone := 0, volume := 1) -> Dictionary:
	return {"ideas": [d], "tone": tone, "volume": volume, "all": false}


## The player says a whole line, a minute passes and the answer comes back (its record).
func say(line: Dictionary) -> Dictionary:
	var wrong: String = c.problem(line)
	assert_eq(wrong, "", "can be said: %s" % str(line))
	if wrong != "":
		return {}
	assert_true(s.mode.say_line(line), "said")
	return c.active.log.back() if not c.active.is_empty() else {}


## The other person says something to the player.
func hear(d: Dictionary) -> void:
	assert_eq(c.pieces.idea_problem(d, n, p, c.target_of(c.active, d.get("re", {}))), "", "they can say it: %s" % str(d))
	c.say(n, p, one(d), c.active)


func last() -> Dictionary:
	return {"n": c.active.log.size() - 1, "k": 0}


## Answers whatever they just said, as the player.
func answer(d: Dictionary) -> Dictionary:
	d.re = last()
	return say(one(d))


## Fills a line in from the drop-downs alone, choosing rows with this dice.
func fill(intent: String, sp, li, target: Dictionary, re: Dictionary, dice: RandomNumberGenerator, avoid := []) -> Dictionary:
	var d := {"i": intent}
	if not target.is_empty():
		d.re = re
	for turn in 14:
		var open: Array = c.pieces.fields(d, sp, li, target).filter(func(f): return f.needed and (f.value == null or not f.rows.any(func(r): return c.pieces._same(f.value, r[1]))))
		if open.is_empty():
			return d
		var rows: Array = open[0].rows.filter(func(r): return not (r[1] is Dictionary and r[1].get("a", "-") in avoid))
		if rows.is_empty():
			return {}
		Pieces.put(d, open[0].path, rows[dice.randi_range(0, rows.size() - 1)][1])
	return {}
