extends RefCounted
## Plans two people make in talk, and then really carry out together.
##
## A yes to a plot is an appointment: both must turn up at the place and time that was said. Then each
## has a part to do, in the open world, where they can be seen, be caught, come late or stay away.
## What comes of it is only what happened. The rows are in data/talk/pieces.json, "plans":
##
##   steal   one opens the chest, the other keeps watch outside the room
##   face    both go to somebody, one speaks and the other stands by them (mock, cheer up, press)
##   shadow  both keep an eye on somebody until they see something worth telling an Elder
##   work    both clean the room somebody was given to clean
##   search  both look through the hiding places for what somebody lost
##   night   both leave their beds and meet where nobody goes

const Data = preload("res://scripts/talk/talk_data.gd")
const Why = preload("res://scripts/why/why.gd")
const GATHER := 25.0          # how long before the hour people set out (conversation_threads.gd)
const NIGHT_AT := 1350.0      # 10:30 p.m., when the others sleep
const LASTS := {"steal": 150.0, "face": 240.0, "shadow": 1.5 * 1440.0, "work": 120.0, "search": 180.0, "night": 100.0}
const SHIFTS := 6             # turns of watching somebody before giving up
const PATCHES := 6
const NEAR := 5.0
## What counts as doing it, when the one who speaks is the player and picks the words.
const LINES := {
	"humble": ["mock", "insult", "tease", "joke", "nickname"],
	"cheer": ["comfort", "encourage", "praise", "joke", "offer", "thank", "flirt", "story"],
	"press": ["interrogate", "accuse", "blame", "check", "ask"],
}

var sim
var list: Array = []   # {id, ids, does, plan, stage, state, meet, liar, until, count, ...}


func _init(world) -> void:
	sim = world


func _c():
	return sim.conversations


func _kind(v: Dictionary) -> String:
	return str(Data.row("plans", v.plan.id).get("do", ""))


func _who(v: Dictionary):
	return sim.by_id.get(int(v.plan.get("who", -1)))


func _other(v: Dictionary, d):
	return sim.by_id.get(v.ids[1] if v.ids[0] == d.id else v.ids[0])


func words(plan: Dictionary) -> String:
	var who = sim.by_id.get(int(plan.get("who", -1)))
	return str(Data.row("plans", plan.id).words).replace("{who}", who.short_name() if who != null else "")


func current(d) -> Dictionary:
	for v in list:
		if v.stage != "over" and d.id in v.ids:
			return v
	return {}


## Hours that suit both, for this plan. Nights are for slipping out only.
func times(id: String, a, b) -> Array:
	if Data.row("plans", id).get("do", "") != "night":
		return _c().threads.open_times(a, b)
	var today := floorf(sim.total_minutes / 1440.0) * 1440.0
	return [today + NIGHT_AT, today + 1440.0 + NIGHT_AT].filter(func(at): return at >= sim.total_minutes + 30.0 and at + 90.0 < sim.season.length_days * 1440.0)


# ---------------------------------------------------------------- a yes

## b said yes to a. Somebody who did not mean it goes and tells instead.
func agree(a, b, plan: Dictionary, sincere := true) -> void:
	var at := float(plan.get("at", -1.0))
	var open := times(plan.id, a, b)
	if not open.has(at):
		if open.is_empty():
			return   # the Season ends before they could
		at = open.front()
	var v := {"id": list.size() + 1, "ids": [a.id, b.id], "does": int(plan.get("does", a.id)), "plan": {"id": plan.id},
		"stage": "meet", "state": "", "liar": -1 if sincere else b.id, "count": 0, "by": {}, "backed": false}
	if plan.has("who"):
		v.plan.who = int(plan.who)
	_c().threads.schedule(a, b, "plot", at, "well", false)
	v.meet = _c().threads.serial
	list.append(v)
	for d in [a, b]:
		if d.id != v.liar:
			d.add_memory("%s and I agreed to %s." % [_other(v, d).short_name(), words(v.plan)], 0.75)
	if not sincere:
		_betray(b, a, v)


## They were told of it to their face, so they can say so to an Elder and to the one it is aimed at.
func _betray(liar, plotter, v: Dictionary) -> void:
	var row := Data.row("plans", v.plan.id)
	if not row.get("bad", false):
		return
	var who = _who(v)
	var inc: Dictionary = sim.word._incident(plotter, "plotting", "planning to %s" % words(v.plan), who, {})
	if not liar.id in inc.witnesses:
		inc.witnesses.append(liar.id)
	liar.add_memory("%s wanted my help to %s. I said yes and did not mean it." % [plotter.short_name(), words(v.plan)], 0.85)
	if sim.word._is_player(liar):
		sim.word.note_player_saw(plotter, inc.detail, "plotting", inc.id)
	elif sim.word.is_authority(liar):
		sim.word._open_case(inc, liar, liar)
		return
	sim.word.reports.get_or_add(liar.id, []).append(inc.id)
	if who != null and who != liar and float(liar.rel_to(who.id).affection) > 0.1:
		_c().afterwards._want(liar, {"do": "tell", "from": plotter.id, "who": who.id, "idea": {"i": "inform", "claim": _c().openers._incident_claim(inc)}})


# ---------------------------------------------------------------- doing it

func _present(d) -> bool:
	return d != null and not d.dead and not d.gone


func _near(a, b, far := NEAR) -> bool:
	return a != null and b != null and not a.asleep and not a.is_down() and a.tile.distance_to(b.tile) <= far


func step() -> void:
	for v in list:
		if v.stage == "over":
			continue
		var a = sim.by_id.get(v.ids[0])
		var b = sim.by_id.get(v.ids[1])
		if not _present(a) or not _present(b) or v.plan.has("who") and not _present(_who(v)):
			_end(v, "off")
		elif v.stage == "meet":
			var status: String = _c().threads.plans[v.meet].status
			if status == "kept":
				_start(v, a, b)
			elif status != "scheduled":
				_end(v, "nobody")
		else:
			_watch(v, a, b)
			if v.stage == "act" and sim.total_minutes >= float(v.until):
				_out_of_time(v)


func _start(v: Dictionary, a, b) -> void:
	v.stage = "act"
	v.since = sim.total_minutes
	v.until = sim.total_minutes + LASTS[_kind(v)]
	match _kind(v):
		"steal": v.thefts = sim.crime.thefts.size()
		"search":
			v.lost = []
			for it in sim.items:
				if int(it.owner) == int(v.plan.who) and not sim.crime.record_for(it).is_empty() and str(it.get("stash", "")) != "":
					v.lost.append(int(it.id))
		"face", "shadow":
			_compare(a, b, _who(v))
			_compare(b, a, _who(v))
	for d in [a, b]:
		if sim.word._is_player(d):
			sim.ui.toast(part(v, d), 8.0)
		else:
			d._abort()
			d.goal_key = ""
			d.think_timer = 0.0
	var lead = b if sim.word._is_player(a) else a
	lead.say("You came. Good. Now we %s." % words(v.plan))


## Before they go, each tells the other what they know about that person, and how they know it.
func _compare(from, to, who) -> void:
	for k in _c().facts.known(from):
		if int(k.who) == who.id and k.p == "did" and _c().facts.valence(k) < 0.0 and _c().facts.knows(to, k) == 0.0 and not _c().information.sealed(from, str(k.key)):
			_c().facts.believe(to, from, k, false)


## What somebody has to do now, in words for the player.
func part(v: Dictionary, d) -> String:
	var o = _other(v, d)
	var who = _who(v)
	var name: String = who.short_name() if who != null else ""
	var mine: bool = v.does == d.id
	if v.stage == "meet":
		return "You and %s: %s. Meet at the well, %s" % [o.short_name(), words(v.plan), _c().threads.time_label(_c().threads.plans[v.meet].at)]
	match _kind(v):
		"steal": return "Take something from %s’s chest while %s keeps watch" % [name, o.short_name()] if mine else "Keep watch outside the %s while %s goes to %s’s chest" % [sim.map.room_name(who.dorm), o.short_name(), name]
		"face": return "Go to %s with %s and speak first: %s" % [name, o.short_name(), words(v.plan)] if mine else "Stand by %s when they speak to %s" % [o.short_name(), name]
		"shadow": return "Keep an eye on %s, with %s. If you see something, tell an Elder" % [name, o.short_name()]
		"work": return "Clean the %s with %s, for %s" % [sim.map.room_name(_room(who)), o.short_name(), name]
		"search": return "Look through the hiding places with %s for what %s lost" % [o.short_name(), name]
	return "Go with %s to %s, and do not be seen" % [o.short_name(), hideout()]


func hideout() -> String:
	var secret := str(sim.map.layout.get("secret_place", ""))
	return "the " + (secret if secret != "" else "place behind the Woodshed")


func summary(p) -> Array:
	return list.filter(func(v): return v.stage != "over" and p.id in v.ids and v.liar != p.id).map(func(v): return part(v, p))


## What the world shows about it this minute, whoever did it.
func _watch(v: Dictionary, a, b) -> void:
	var doer = sim.by_id[v.does]
	var other = _other(v, doer)
	match _kind(v):
		"steal":
			for rec in sim.crime.thefts.slice(v.thefts):
				if rec.thief == doer.id and rec.victim == int(v.plan.who):
					v.backed = _on_watch(v, other)
					var caught: bool = rec.resolved and doer.carrying == null
					if caught and v.backed:
						sim.word.saw_deed(other, "plotting", "keeping watch while %s stole" % doer.short_name(), _who(v))
					_end(v, "caught" if caught else "done")
					return
		"shadow":
			for d in [a, b]:
				for inc in sim.word.incidents:
					if inc.culprit == int(v.plan.who) and d.id in inc.witnesses and not inc.judged and not inc.reported:
						var mine: Array = sim.word.reports.get_or_add(d.id, [])
						if not inc.id in mine:
							mine.append(inc.id)
						v.finder = d.id
						_end(v, "done")
						return
			if v.count >= SHIFTS:
				_nothing_seen(v, doer)
		"search":
			for d in [a, b]:
				if d.carrying != null and int(d.carrying.id) in v.lost:
					v.finder = d.id
					_end(v, "done")
					return
			if v.count >= sim.crime.stashes.size():
				_end(v, "nothing")
		"work":
			if v.count >= PATCHES or v.count > 0 and sim.map.room_avg_dust(_room(_who(v))) <= 0.02:
				_end(v, "done")
			elif v.count == 0 and sim.map.room_avg_dust(_room(_who(v))) <= 0.02:
				_end(v, "nothing")
		"night":
			if [a, b].all(func(d): return not d.asleep and not d.is_down() and d.tile.distance_to(sim.map.HIDE_SPOT) <= 3.0):
				v.count += 1
				if v.count >= 15:
					_end(v, "done")
			for d in [a, b]:
				# They pass sleeping rooms and lamps. Each is at risk of being seen once.
				if not v.by.has(d.id) and not d.asleep and d.tile.distance_to(sim.map.WELL_SIDE) > 6.0:
					v.by[d.id] = sim.word.saw_deed(d, "trespass", "creeping about after the evening drum", null, {}, -1, [_other(v, d)]).size()


func _nothing_seen(v: Dictionary, doer) -> void:
	var who = _who(v)
	if not sim.word._is_player(doer) and doer.tv("honesty") < 0.35 and doer.tv("kindness") < 0.5 and who.role != "prior":
		sim.law.false_accusation(doer, who)
		_end(v, "lied")
	else:
		_end(v, "nothing")


func _out_of_time(v: Dictionary) -> void:
	if _kind(v) == "shadow":
		_nothing_seen(v, sim.by_id[v.does])
	else:
		_end(v, "done" if _kind(v) == "work" and v.count > 0 else "late")


# ---------------------------------------------------------------- what computer characters do

func candidates(d, night: bool) -> Array:
	if sim.word._is_player(d) and not sim.mode.watch:
		return []
	var v := current(d)
	if v.is_empty() or v.liar == d.id:
		return []
	if v.stage == "meet":
		# By day an appointment is an ordinary goal ("social_meeting"). At night only this gets them up.
		return [{"key": "plot", "score": 1.25}] if night and sim.total_minutes >= float(_c().threads.plans[v.meet].at) - GATHER else []
	var kind := _kind(v)
	if night != (kind == "night"):
		return []
	match kind:
		"night": return [{"key": "plot", "score": 1.25}]
		"steal":
			if not d.scheme.is_empty() and d.scheme.get("stage", "") == "carrying":
				return []
			return [{"key": "plot", "score": 1.2 if sim.crime.theft_window(sim.by_id[v.does], _who(v)) else 1.0}]
		"shadow": return [{"key": "plot", "score": 0.7}] if sim.total_minutes >= float(v.by.get(d.id, 0.0)) else []
	return [{"key": "plot", "score": 1.0}]


func make_plan(d) -> Array:
	var v := current(d)
	if v.is_empty():
		return []
	if v.stage == "meet":
		return _c().threads.meeting_steps(d)
	var who = _who(v)
	var o = _other(v, d)
	match _kind(v):
		"steal":
			var at := post(v)
			if v.does == d.id and sim.crime.theft_window(d, who):
				return [{"walk": who.bed_tile, "text": "Slipping to %s’s chest" % who.short_name()},
					{"act": "steal", "mins": 3.0, "text": "Opening %s’s chest" % who.short_name(), "cover": "Rummaging near a bed", "done": _rob.bind(v, d)}]
			var watching: bool = v.does != d.id
			return [{"walk": d.free_spot_near(at, 2), "text": "Going to the door of the %s" % sim.map.room_name(who.dorm)},
				{"act": "look", "mins": 5.0 if watching else 2.0, "text": "Keeping watch for %s" % o.short_name() if watching else "Waiting for the room to empty", "cover": "Admiring the wall"}]
		"face":
			if who.asleep or not _c().available(who):
				return [{"walk": d.free_spot_near(who.tile, 4), "text": "Waiting for %s" % who.short_name()}, {"act": "look", "mins": 3.0, "text": "Waiting for %s" % who.short_name()}]
			if v.does != d.id:
				return [{"walk": d.free_spot_near(who.tile, 3), "text": "Going to %s with %s" % [who.short_name(), o.short_name()]},
					{"act": "look", "mins": 4.0, "text": "Standing by %s" % o.short_name()}]
			var walk := {"walk": d.free_spot_near(who.tile, 1), "text": "Going to %s with %s" % [who.short_name(), o.short_name()]}
			if sim.live_confrontations:
				walk["approach"] = who
			return [walk, {"call": _speak.bind(v, d)}]
		"shadow":
			return [{"walk": d.free_spot_near(who.tile, 4), "text": "Keeping an eye on %s" % who.short_name()},
				{"act": "look", "mins": 8.0, "text": "Watching what %s does" % who.short_name(), "cover": "Idling, admiring the roof tiles", "done": _shift.bind(v, d)}]
		"work":
			var t: Vector2i = sim.map.dustiest_tile(_room(who), d.id)
			if t.x < 0:
				return []
			return [{"walk": t, "text": "Cleaning the %s for %s" % [sim.map.room_name(_room(who)), who.short_name()]},
				{"act": "dust", "mins": 6.0, "text": "Cleaning the %s for %s" % [sim.map.room_name(_room(who)), who.short_name()], "done": d._dusted.bind(t)}]
		"search":
			var spots: Array = sim.crime.stashes
			if int(v.get("next", 0)) >= spots.size():
				return [{"act": "look", "mins": 3.0, "text": "Looking about once more"}]
			var st: Dictionary = spots[int(v.get("next", 0))]
			v.next = int(v.get("next", 0)) + 1
			return [{"walk": st.tile, "text": "Looking for what %s lost" % who.short_name()},
				{"act": "look", "mins": 4.0, "text": "Searching %s" % st.name, "done": _searched.bind(v, d, st)}]
		"night":
			return [{"walk": d.free_spot_near(sim.map.HIDE_SPOT, 2), "text": "Slipping out with %s" % o.short_name(), "cover": "Walking softly"},
				{"act": "look", "mins": 15.0, "text": "Whispering with %s under the stars" % o.short_name()}]
	return []


## The last step before the room, on the way in: where a lookout sees whoever comes.
func post(v: Dictionary) -> Vector2i:
	if not v.has("post"):
		var who = _who(v)
		var last: Vector2i = sim.map.WELL_SIDE
		for t in sim.map.find_path(sim.map.WELL_SIDE, who.bed_tile):
			if sim.map.room_at(t) == who.dorm:
				break
			last = t
		v.post = last
	return v.post


func _on_watch(v: Dictionary, d) -> bool:
	return not d.asleep and not d.is_down() and d.fight == null and d.tile.distance_to(post(v)) <= NEAR


## A lookout keeps passers-by talking, so most of them see nothing. Asked once for each who would have.
func covers(thief, witness) -> bool:
	var v := current(thief)
	if v.is_empty() or v.stage != "act" or _kind(v) != "steal" or v.does != thief.id:
		return false
	var o = _other(v, thief)
	if o == witness:
		return true
	if not _on_watch(v, o) or sim.map.room_at(witness.tile) == _who(v).dorm or _c().rng.randf() > 0.75:
		return false
	sim.log_event("%s steps in front of %s and talks loudly about the weather." % [sim.link(o), sim.link(witness)], false)
	return true


func _rob(v: Dictionary, d) -> void:
	var who = _who(v)
	if v.stage != "act" or not sim.crime.theft_window(d, who) or d.carrying != null:
		return
	d.scheme = {"type": "steal", "target": who.id, "owner": who.id, "stage": "start", "method": "empty_room"}
	sim.crime.do_theft(d, who)


func _shift(v: Dictionary, d) -> void:
	v.count += 1
	v.by[d.id] = sim.total_minutes + 45.0   # nobody stares all day


func _searched(v: Dictionary, d, st: Dictionary) -> void:
	v.count += 1
	if d.carrying == null:
		sim.crime._search_spot(d, st.id, st.name)


## They are looking for this person's things, so they know whose it is when they find it.
func seeks_for(d, owner) -> bool:
	var v := current(d)
	return not v.is_empty() and _kind(v) == "search" and int(v.plan.who) == owner.id


func _speak(v: Dictionary, d) -> Array:
	var who = _who(v)
	var o = _other(v, d)
	# Give the other one half the time to get there. After that, go alone.
	if v.stage != "act" or not _near(o, who) and sim.total_minutes < (float(v.since) + float(v.until)) * 0.5:
		return []
	if _c().talking(who.id) or not _c().can_approach(d, who):
		return []
	var l := line_for(v.plan.id, d, who)
	if l.is_empty():
		_end(v, "nothing")
		return []
	if not _c().open_with(d, who, l):
		return []
	return [{"act": "conversation", "mins": 3.0, "text": "Talking with %s" % who.short_name(), "face_who": who}]


## An ordinary line, like any the player could build. {} when they find they have nothing to say.
func line_for(id: String, d, who) -> Dictionary:
	var c = _c()
	var tries := []
	match id:
		"humble": tries = [{"i": "mock", "flaw": c.answers.flaw(who)}]
		"cheer":
			var low: String = c.answers.feeling(who)
			if Data.row("feelings", low).get("good", 1) == 0:
				tries.append({"i": "comfort", "trouble": {"k": "feeling", "what": low}})
			for k in c.facts.known(d):
				if int(k.who) == who.id and c.facts.valence(k) > 0.0:
					tries.append({"i": "praise", "for": {"f": "claim", "claim": c.pieces._bare(k)}})
			tries.append({"i": "joke", "target": {"k": "food"}})
		"press":
			for k in c.facts.known(d):
				if int(k.who) == who.id and k.p == "did" and c.facts.valence(k) < 0.0:
					tries.append({"i": "interrogate", "claim": c.pieces._bare(k)})
	for t in tries:
		var l := {"ideas": [t], "tone": {"humble": 2, "cheer": 1}.get(id, 0), "volume": 2 if id == "humble" else 1, "all": false}
		if c.pieces.problem(l, d, who, func(_re): return {}) == "":
			return l
	return {}


## Something was said (conversation.gd). For a plan to face somebody, this is the deed itself.
func said(sp, li, line: Dictionary) -> void:
	var v := current(sp)
	if v.is_empty() or v.stage != "act" or _kind(v) != "face" or v.does != sp.id or int(v.plan.who) != li.id:
		return
	if not line.ideas.any(func(d): return d.i in LINES[v.plan.id]):
		return
	var o = _other(v, sp)
	v.backed = _near(o, li)
	if v.backed:
		match v.plan.id:
			"humble":
				li.face -= 0.1
				li.mind.feel("shame", 0.2)
				li.add_grudge(o, 0.12, "stood there and laughed at me")
				o.say("Ha! Is true!")
			"cheer":
				li.mind.feel("joy", 0.25)
				li.add_affection(o, 0.06, "came to cheer me up")
				li.add_affection(sp, 0.04, "came to cheer me up")
			"press":
				li.mind.feel("fear", 0.2)
	_end(v, "done")


## Two people stand in front of p and want the truth.
func cornered(p, by) -> bool:
	return list.any(func(v): return v.plan.id == "press" and v.state == "done" and v.backed and v.does == by.id and int(v.plan.who) == p.id and sim.total_minutes - float(v.ended) < 10.0)


func dusted(d, tile: Vector2i, removed: float) -> void:
	var v := current(d)
	if v.is_empty() or v.stage != "act" or _kind(v) != "work" or removed <= 0.0 or sim.map.room_at(tile) != _room(_who(v)):
		return
	v.count += 1
	v.by[d.id] = int(v.by.get(d.id, 0)) + 1


func _room(who) -> String:
	return who.duty_room if who.duty_room != "" else who.dorm


# ---------------------------------------------------------------- what comes of it

func _end(v: Dictionary, state: String) -> void:
	v.stage = "over"
	v.state = state
	v.ended = sim.total_minutes
	var a = sim.by_id.get(v.ids[0])
	var b = sim.by_id.get(v.ids[1])
	if state in ["off", "nobody"] or not _present(a) or not _present(b):
		return   # a meeting nobody kept has its own hard feelings (conversation_threads.gd)
	var who = _who(v)
	var name: String = who.short_name() if who != null else ""
	var pair := "%s and %s" % [sim.link(a), sim.link(b)]
	var what := words(v.plan)
	var doer = sim.by_id[v.does]
	var other = _other(v, doer)
	for d in [a, b]:
		if d.goal_key == "plot" and _kind(v) != "face":   # there they are still talking
			d._abort()
			d.goal_key = ""
		var o = _other(v, d)
		match state:
			"done", "lied":
				d.add_memory("%s and I set out to %s, and we did it." % [o.short_name(), what] if state == "done" else "%s and I saw nothing, so a story was told instead." % o.short_name(), 0.8)
				d.add_affection(o, 0.06, "we did it together")
			"caught": d.add_memory("%s and I tried to %s. %s was caught." % [o.short_name(), what, doer.short_name()], 0.9)
			"late", "nothing": d.add_memory("%s and I meant to %s. Nothing came of it." % [o.short_name(), what], 0.45)
	if state in ["done", "caught", "late"] and not v.backed and _kind(v) in ["steal", "face"] and (state != "late" or not _near(doer, other, 12.0)):
		doer.add_grudge(other, 0.1, "left me to do it alone")
	var tell := ""
	match _kind(v) + ":" + state:
		"steal:done":
			_c().obligations.credit(doer, other)
			tell = "%s got into %s’s chest while %s kept watch. %s owes them for it." % [sim.link(doer), name, sim.link(other), doer.short_name()] if v.backed else "%s got into %s’s chest. %s was not at the door." % [sim.link(doer), name, sim.link(other)]
		"steal:caught": tell = "The plan of %s to rob %s has failed." % [pair, name]
		"face:done": tell = "%s went to %s together, to %s." % [pair, sim.link(who), what] if v.backed else "%s went to %s alone. %s never came." % [sim.link(doer), sim.link(who), sim.link(other)]
		"shadow:done": tell = "%s kept an eye on %s, and %s saw enough to tell an Elder." % [pair, sim.link(who), sim.by_id[v.finder].short_name()]
		"shadow:lied": tell = "%s saw nothing wrong in %s, so %s made something up." % [pair, sim.link(who), doer.short_name()]
		"search:done": tell = "%s searched together, and %s found what %s lost." % [pair, sim.by_id[v.finder].short_name(), sim.link(who)]
		"work:done": tell = _thanks(v, a, b, who, pair)
		"night:done":
			for d in [a, b]:
				d.add_affection(_other(v, d), 0.06, "we slipped out together")
				d.mind.feel("joy", 0.3)
				for need in ["social", "novelty"]:
					if d.mind.needs.has(need):
						d.mind.needs[need] = maxf(0.0, float(d.mind.needs[need]) - 0.3)
			tell = "%s sat together at %s while the temple slept." % [pair, hideout()]
		_: tell = "%s meant to %s. Nothing came of it." % [pair, what]
	sim.log_event(tell, state != "late" and state != "nothing" and not Data.row("plans", v.plan.id).get("bad", false))
	for d in [a, b]:
		if sim.word._is_player(d):
			sim.ui.toast("Your plan with %s is over: %s." % [_other(v, d).short_name(), {"done": "you did it", "caught": "%s was caught" % doer.short_name(),
				"lied": "nothing was seen, and a lie was told"}.get(state, "nothing came of it")], 6.0)


func _thanks(v: Dictionary, a, b, who, pair: String) -> String:
	var room: String = sim.map.room_name(_room(who))
	for d in [a, b]:
		if int(v.by.get(d.id, 0)) == 0:
			_other(v, d).add_grudge(d, 0.06, "left the cleaning to me")
	if not [a, b].any(func(d): return _near(who, d, 9.0) and sim.map.in_view(who.tile, d.tile)):
		who.add_memory("Somebody cleaned the %s for me. I do not know who." % room, 0.6)
		who.mind.feel("joy", 0.15)
		return "%s cleaned the %s for %s, who does not know who it was." % [pair, room, sim.link(who)]
	for d in [a, b]:
		if int(v.by.get(d.id, 0)) > 0:
			who.add_affection(d, 0.1, "cleaned the %s for me" % room)
	who.add_memory("%s and %s cleaned the %s for me." % [a.short_name(), b.short_name(), room], 0.7)
	return "%s cleaned the %s for %s, who saw them at it." % [pair, room, sim.link(who)]


# ---------------------------------------------------------------- where the idea comes from

## A plan a would put to b today, or {}. It fits who they are and what they have against, or for, somebody.
func idea(a, b) -> Dictionary:
	if hash([a.id, sim.day(), "plot"]) % 3 == 0 or not current(a).is_empty() or not current(b).is_empty():
		return {}
	if list.any(func(v): return a.id in v.ids and _c().threads.plans[v.meet].at > sim.total_minutes - 1440.0):
		return {}
	var warm: float = float(a.rel_to(b.id).affection) - float(a.rel_to(b.id).grudge)
	if warm < 0.08 or sim.word.is_authority(a) or _c().openers._night():
		return {}
	var plan := {}
	var rival = _sore_at(a)
	var private: bool = _c()._distance(a, b) <= 1 or _c().openers._alone(a, b)
	if rival != null and rival != b and _present(rival) and not sim.word.is_authority(rival) and not sim.word.is_authority(b) \
			and float(b.rel_to(rival.id).affection) < 0.25 and private:
		if a.tv("greed") > 0.5 and a.tv("honesty") < 0.45 and sim.crime._chest_loot(rival).size() > 0:
			plan = {"id": "steal", "who": rival.id}
		elif not line_for("press", a, rival).is_empty() and a.tv("courage") > 0.5:
			plan = {"id": "press", "who": rival.id}
		elif a.tv("kindness") < 0.45 and a.tv("courage") > 0.45:
			plan = {"id": "humble", "who": rival.id}
		elif a.tv("kindness") < 0.6:
			plan = {"id": "expose", "who": rival.id}
	if plan.is_empty() and a.tv("kindness") > 0.4:
		for d in sim.cast:
			if d == a or d == b or not _present(d) or float(a.rel_to(d.id).affection) < 0.1:
				continue
			if sim.items.any(func(it): return int(it.owner) == d.id and not sim.crime.record_for(it).is_empty() and sim.crime.record_for(it).discovered):
				plan = {"id": "search", "who": d.id}
			elif Data.row("feelings", _c().answers.feeling(d)).get("good", 1) == 0 and a.tv("sociability") > 0.35:
				plan = {"id": "cheer", "who": d.id}
			elif d.job == "dust" and not d.chores_done and d.duty_room != "" and a.tv("diligence") > 0.45 and sim.map.room_avg_dust(d.duty_room) > 0.1:
				plan = {"id": "work", "who": d.id}
			if not plan.is_empty():
				break
	if plan.is_empty() and a.tv("curiosity") > 0.45 and a.tv("piety") < 0.6 and warm > 0.2 and private:
		plan = {"id": "sneak"}
	if plan.is_empty() or times(plan.id, a, b).is_empty():
		return {}
	var row := Data.row("plans", plan.id)
	var d := {"i": "plot", "plan": plan}
	if row.has("you"):
		d.who_does = "you" if a.tv("courage") < b.tv("courage") - 0.2 and row.get("bad", false) else "me"
	# Mid-afternoon suits most people: no lecture, no meal, no evening rite.
	var hours := times(plan.id, a, b)
	var quiet := hours.filter(func(at): return fmod(at, 1440.0) == _c().threads.MEET_TIME)
	d.meet_at = int((quiet if not quiet.is_empty() else hours).front())
	return {"ideas": [d], "tone": 0, "volume": 0 if row.get("bad", false) and _c()._distance(a, b) <= 1 else 1, "all": false}


## Whoever they hold the most against, even if it is not yet a feud.
func _sore_at(a):
	var best = null
	var most := 0.1
	for d in sim.cast:
		if d != a and float(a.rel_to(d.id).grudge) > most:
			most = float(a.rel_to(d.id).grudge)
			best = d
	return best


func reasons(d, out: Array) -> void:
	var v := current(d)
	if v.is_empty():
		return
	var o = _other(v, d)
	Why.bond_part(d, o, out, 0.6, "%s agreed with %s to " + words(v.plan).replace("%", ""))
	if _who(v) != null:
		Why.bond_part(d, _who(v), out, 0.4, "%s has %s in mind")
