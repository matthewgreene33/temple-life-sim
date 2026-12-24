extends RefCounted
## What people do because of something they were told. Talk that changes nothing is only noise.
##
##   look   go and see the place where something happened
##   visit  go to a room somebody spoke well of
##   tell   warn a friend what is being said behind their back
##   face   go to somebody: "you are to blame", or "am I greedy?" after hearing they said so
##
## An urge is only a reason to walk over. What is said there is an ordinary line, and it can go wrong.

const Small = preload("res://scripts/talk/small_talk.gd")
const Why = preload("res://scripts/why/why.gd")
const LASTS := 2 * 1440.0
const PRIVATE := ["quarters", "court", "dorm", "cave", "ossuary"]   # nobody strolls into these

var sim
var urges := {}       # person -> [{do, at, who, idea, event, place}], newest first


func _init(world) -> void:
	sim = world


func _c():
	return sim.conversations


func _want(p, u: Dictionary) -> void:
	if _c().opinions.decides(p):
		return   # the player decides where to go and whom to warn
	var mine: Array = urges.get_or_add(p.id, [])
	if mine.any(func(o): return _same(o, u)):
		return
	u.at = sim.total_minutes
	mine.push_front(u)
	if mine.size() > 4:
		mine.pop_back()


static func _same(a: Dictionary, b: Dictionary) -> bool:
	if a.do != b.do or a.get("who", -1) != b.get("who", -1):
		return false
	return a.get("event", -1) == b.get("event", -1) and a.get("place", "") == b.get("place", "") and _about(a.get("idea", {})) == _about(b.get("idea", {}))


static func _about(d: Dictionary) -> String:
	match str(d.get("i", "")):
		"chat": return "chat|%s|%s" % [Small.key(d.subject), Small.sig(d.think)]
		"ask":
			var s = Small.topic_subject(d.topic)
			return "ask|%s|%s" % [Small.key(s) if s != null else "", d.topic.get("ask", "")]
	return ""


# ---------------------------------------------------------------- where urges come from

## Called after somebody has heard a thought and made up their mind about it.
func heard(sp, li, d: Dictionary, s, th: Dictionary, ctx: Dictionary) -> void:
	if Small.is_event(s):
		var e: Dictionary = _c().news.event(s)
		if ctx.get("news", false) and _c().news.row(e.kind).get("site", false) and li.tv("curiosity") > 0.35:
			_want(li, {"do": "look", "event": int(s.event), "from": sp.id})
	elif s is Dictionary and s.has("place") and Small.valence(th) > 0 and (ctx.get("agrees", false) or ctx.get("convinced", false)):
		if not PRIVATE.any(func(w): return w in str(s.place)):
			_want(li, {"do": "visit", "place": s.place, "from": sp.id})
	_behind_their_back(sp, li, d, s, th)
	_face(sp, li, d, s, th)


## Who is spoken badly of in this, or null.
func _victim(s, th: Dictionary):
	if th.get("not", false) and th.k in ["there", "blame"]:
		return null
	if th.k == "blame" and Small.is_person(th.thing):
		return sim.by_id.get(int(th.thing.who))
	if Small.is_person(s) and th.k in ["is", "want"] and Small.valence(th) < 0:
		return sim.by_id.get(int(s.who))
	return null


func _behind_their_back(sp, li, d: Dictionary, s, th: Dictionary) -> void:
	var who = _victim(s, th)
	if who == null or who == li or who == sp or d.has("heard") or who.dead or who.gone:
		return
	var loyal: float = float(li.rel_to(who.id).affection) * 1.5 + 0.4 * li.tv("loyalty") - float(li.rel_to(sp.id).affection)
	if float(li.rel_to(who.id).affection) > 0.15 and loyal > 0.3:
		_want(li, {"do": "tell", "from": sp.id, "who": who.id, "idea": {"i": "chat", "subject": s, "think": th.duplicate(true), "heard": sp.id}})


func _face(sp, li, d: Dictionary, s, th: Dictionary) -> void:
	var who = _victim(s, th)
	if who == null:
		return
	if who == li:
		# Somebody says X called them greedy. The bold go and ask X.
		if d.has("heard") and int(d.heard) != li.id and sim.by_id.has(int(d.heard)) and li.tv("courage") + li.tv("pride") > 0.85:
			var q := {"on": "idea", "what": s, "ask": "blame", "thing": {"who": li.id}}
			if th.k != "blame":
				q = {"on": "person", "who": li.id, "ask": th.k, "with": th.v}
				if not th.k in _c().small.kinds({"who": li.id}, li):
					return
			_want(li, {"do": "face", "from": sp.id, "who": int(d.heard), "idea": {"i": "ask", "topic": q}})
	elif th.k == "blame" and who != sp and li.tv("temper") + li.tv("courage") > 1.0 and _c().opinions.lean(li, s, th) > 0.2 and not who.dead and not who.gone:
		_want(li, {"do": "face", "from": sp.id, "who": who.id, "idea": {"i": "chat", "subject": s, "think": th.duplicate(true)}})


# ---------------------------------------------------------------- acting on them

func _open(p) -> Array:
	var mine: Array = urges.get(p.id, [])
	return mine.filter(func(u): return sim.total_minutes - float(u.at) < LASTS)


func candidates(p, night: bool, in_chores: bool) -> Array:
	if night or _c().opinions.decides(p):
		return []
	var slower := 0.6 if in_chores else 1.0
	for u in _open(p):
		match str(u.do):
			"look":
				if sim.total_minutes - float(_c().news.events[u.event].at) > 120.0:
					return [{"key": "after:look", "score": (0.3 + 0.4 * p.tv("curiosity")) * slower}]
			"visit": return [{"key": "after:visit", "score": 0.38 * slower}]
			_:
				var b = sim.by_id.get(u.who)
				if b != null and not b.dead and not b.gone and _c().can_approach(p, b):
					return [{"key": "after:" + u.do, "score": (0.6 + (0.2 * p.tv("temper") if u.do == "face" else 0.2 * p.tv("loyalty"))) * slower}]
	return []


func make_plan(p, what: String) -> Array:
	for u in _open(p):
		if u.do != what:
			continue
		if what in ["look", "visit"]:
			var e: Dictionary = _c().news.events[u.event] if what == "look" else {}
			var room: String = e.room if what == "look" else u.place
			var spot: Vector2i = p.free_spot_near(sim.map.rooms[room].rect.get_center() if sim.map.rooms.has(room) else e.get("tile", p.tile), 4)
			var where: String = _c().words.place(room) if sim.map.rooms.has(room) else "the yard"
			return [{"walk": spot, "text": "Going to see %s" % where},
				{"act": "look", "mins": 6.0, "text": "Looking around %s" % where, "done": _looked.bind(p, u)}]
		var b = sim.by_id.get(u.who)
		if b == null or not _c().can_approach(p, b):
			continue
		var step := {"walk": p.free_spot_near(b.tile, 1), "text": "Looking for %s" % b.short_name()}
		if sim.live_confrontations:
			step["approach"] = b
		return [step, {"call": _c().approach.bind(p, b)}]
	return []


func _looked(p, u: Dictionary) -> void:
	urges.get(p.id, []).erase(u)
	if p.mind.needs.has("novelty"):
		p.mind.needs.novelty = maxf(0.0, float(p.mind.needs.novelty) - 0.15)
	if u.do == "visit":
		p.mood = minf(1.0, p.mood + 0.05)
		return
	var e: Dictionary = _c().news.events[u.event]
	if not p.id in e.looked:
		e.looked.append(p.id)
	p.mind.feel("curiosity", 0.1)
	p.mind.remember("Went to see what was left after %s." % _c().news.name({"event": u.event}, null, null), 0.4)


## Who said what, behind the urge candidates() and make_plan() are acting on (scripts/why/why.gd).
func reasons(p, what: String, out: Array) -> void:
	for u in _open(p):
		if u.do != what:
			continue
		var sp = sim.by_id.get(int(u.get("from", -1)))
		if sp == null:
			return
		match what:
			"look":
				Why.bond_part(p, sp, out, 0.3, "%s heard from %s what happened")
				Why.trait_part(p, out, 0.4 * p.tv("curiosity"), "curiosity")
			"visit":
				Why.bond_part(p, sp, out, 0.38, "%s heard %s speak well of " + str(_c().words.place(u.place)).replace("%", ""))
			"tell":
				var b = sim.by_id.get(u.who)
				Why.bond_part(p, sp, out, 0.6, "%s heard %s speak against " + (b.short_name() if b != null else "a friend"))
				if b != null:
					Why.bond_part(p, b, out, 0.2 * p.tv("loyalty"), "%s is a friend to %s")
			"face":
				Why.bond_part(p, sp, out, 0.6, "%s heard %s say something that cannot be let pass")
				Why.trait_part(p, out, 0.2 * p.tv("temper"), "temper")
		return


## Lines a has been meaning to say to b.
func lines(a, b) -> Array:
	return _open(a).filter(func(u): return u.get("who", -1) == b.id).map(func(u): return {"ideas": [u.idea.duplicate(true)], "tone": 2 if u.do == "face" and a.tv("temper") > 0.6 else 0, "volume": 1, "all": false})


## Once it has been said, it is off their chest.
func said(a, b, d: Dictionary) -> void:
	for u in urges.get(a.id, []).duplicate():
		if u.get("who", -1) == b.id and _about(u.idea) == _about(d):
			urges[a.id].erase(u)
