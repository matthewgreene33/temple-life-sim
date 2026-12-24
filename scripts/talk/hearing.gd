extends RefCounted
## What a line does to the person who hears it: hear, believe, feel, remember, act.
## Reactions come from what a line means and who is listening. Nobody writes one per sentence.
## Nothing here tells the speaker whether it worked. They read that from what people do and say.

const Why = preload("res://scripts/why/why.gd")
const Provenance = preload("res://scripts/talk/provenance.gd")
const Data = preload("res://scripts/talk/talk_data.gd")
const Word = preload("res://scripts/word.gd")
const DAY := 1440.0
const EMOS := ["joy", "fear", "anger", "shame", "grief", "pride"]

var sim
var sweet := {}      # listener -> speaker -> [{t, used}] kind words and gifts, remembered for motive
var caught := {}     # listener -> speaker -> lies they saw through
var lies := {}       # speaker -> listener -> lies told (what "lied" means when somebody asks)
var small := {}      # "day:listener:speaker:intent" -> times, so small talk fades


## Words that stay with the person who heard them: memory, how deep, how good.
const MOMENTS := {
	"comfort": ["%s sat with me when I was low.", 0.6, 0.5], "encourage": ["%s said I could do it.", 0.45, 0.4],
	"forgive": ["%s forgave me.", 0.6, 0.5], "apologize": ["%s said sorry to me.", 0.45, 0.2],
	"praise": ["%s praised me.", 0.4, 0.3], "confess": ["%s told me what they did.", 0.5, 0.0],
	"swear": ["%s swore an oath to me.", 0.55, 0.3], "mock": ["%s mocked me.", 0.5, -0.5],
	"insult": ["%s insulted me.", 0.5, -0.5], "threaten": ["%s threatened me.", 0.6, -0.6],
	"accuse": ["%s accused me to my face.", 0.5, -0.4], "declare": ["%s told me what is in their heart.", 0.9, 0.6],
}


func _init(world) -> void:
	sim = world


func _c():
	return sim.conversations


static func _count(book: Dictionary, a: int, b: int) -> int:
	return int(book.get(a, {}).get(b, 0))


static func _bump(book: Dictionary, a: int, b: int) -> void:
	var row: Dictionary = book.get_or_add(a, {})
	row[b] = int(row.get(b, 0)) + 1


# ---------------------------------------------------------------- hear

func can_hear(o, sp, volume: int) -> bool:
	if o == sp or o.dead or o.gone or o.asleep or o.is_down() or o.fight != null or o not in sim.cast:
		return false
	var dist: float = o.tile.distance_to(sp.tile)
	var reach: float = [1.5, 4.0, 9.0][volume]
	if not sim.map.in_view(o.tile, sp.tile):
		reach *= 0.4   # through a wall
	return dist <= reach


## How much this line concerns someone who only happens to be near.
func interest(o, sp, li, rec: Dictionary) -> float:
	var s: float = 0.08 + 0.4 * o.tv("curiosity") + 0.05 * int(rec.line.volume)
	for d in rec.line.ideas:
		var tags: Array = Data.intent(d.i).tags
		if "harsh" in tags or "cruel" in tags or "romantic" in tags or "scheming" in tags:
			s += 0.12
		if "group" in tags or "public" in tags:
			s += 0.12
		if d.i in ["greet", "goodbye", "gesture"]:
			s -= 0.25
		for id in people_in(d):
			if id == o.id:
				s += 0.6
			elif id == o.mind.crush_id or float(o.rel_to(id).affection) > 0.3:
				s += 0.25
			elif float(o.rel_to(id).grudge) > 0.3:
				s += 0.2
		var t: Dictionary = d.get("topic", d.get("target", {}))
		if t.get("what", "") is String and (o.mind.loves(str(t.get("what", ""))) or o.mind.fears(str(t.get("what", "")))):
			s += 0.2
	return s


static func people_in(d: Dictionary) -> Array:
	var out := []
	for part in d.values():
		if part is Dictionary:
			for k in ["who", "to"]:
				if part.has(k) and part[k] is int and not part[k] in out:
					out.append(part[k])
			for id in people_in(part):
				if not id in out:
					out.append(id)
	if d.has("person"):
		out.append(int(d.person))
	return out


# ---------------------------------------------------------------- believe

## 0 to 1: how far this listener takes the claim as true.
func credence(li, sp, c: Dictionary, idea := {}) -> float:
	var facts = _c().facts
	var sure: float = facts.knows(li, c)
	if sure >= 0.6:
		return 1.0
	if sure <= -1.0:
		return 0.0
	var r: Dictionary = li.rel_to(sp.id)
	var t: float = 0.48 + float(r.affection) * 0.5 - float(r.grudge) * 0.8 + float(r.respect) * 0.2
	var src := str(c.get("src", ""))
	if src == "saw":
		t += 0.15
	elif src.begins_with("think"):
		t -= 0.08
	elif src.begins_with("told:"):
		var from = sim.by_id.get(int(src.get_slice(":", 1)))
		if from != null:
			t += float(li.rel_to(from.id).affection) * 0.3 - float(li.rel_to(from.id).grudge) * 0.3
		t += {"saw": 0.08, "told": -0.08}.get(c.get("via", ""), 0.0)
	if idea.has("proof"):
		var p: Dictionary = idea.proof
		if p.k == "saw":
			t += 0.1
		elif p.k == "item":
			t += 0.2 if facts.holds(sp, p.name) else -0.3   # they can see your hands are empty
		elif float(li.rel_to(int(p.who)).affection) > 0.1:
			t += 0.1
	if idea.has("witness"):
		t += 0.08
	t -= 0.18 * _count(caught, li.id, sp.id)
	t += 0.12 * (li.tv("imagination") - 0.5) - 0.12 * (li.tv("curiosity") - 0.5)
	if c.has("who") and c.who != sp.id and c.who != li.id:
		var about: Dictionary = li.rel_to(int(c.who))
		var v: float = facts.valence(c)
		t += (float(about.affection) - float(about.grudge)) * 0.4 * signf(v)
	elif c.get("who", -1) == sp.id and facts.valence(c) < 0.0:
		t += 0.35   # nobody lies to look worse
	elif c.get("who", -1) == sp.id and facts.valence(c) < 0.2:
		t += 0.3    # where they grew up, what they like: why would they lie?
	if sure <= -0.6:
		t -= 0.35
	return clampf(t, 0.0, 1.0)


static func story_key(teller, text) -> String:
	return "story:%d:%s" % [teller.id, str(text).md5_text().left(8)]


func needed(li) -> float:
	return 0.62 if sim.word.is_authority(li) else 0.45


# ---------------------------------------------------------------- motive

## Kind words before a favour. Returns how suspicious the listener becomes, 0 to 1.
## Personality, trust, timing, the size of the favour, history and a small swing of chance.
func suspicion(li, sp, size: float) -> float:
	var log: Array = sweet.get(li.id, {}).get(sp.id, []).filter(func(e): return sim.total_minutes - float(e.t) < DAY)
	if log.is_empty():
		return 0.0
	var gap: float = sim.total_minutes - float(log.back().t)
	var s: float = 0.12 + 0.3 * li.tv("curiosity") + 0.2 * (1.0 - li.tv("kindness")) - 0.45 * li.tv("vanity")
	s += 0.3 if gap < 6.0 else (0.15 if gap < 60.0 else 0.0)
	s += 0.45 * clampf(size, 0.0, 1.0)
	s += 0.15 * mini(3, log.filter(func(e): return e.used).size())
	s += 0.15 * mini(2, _count(caught, li.id, sp.id))
	s -= 0.6 * float(li.rel_to(sp.id).affection)
	s += _c().rng.randf_range(-0.08, 0.08)
	return clampf(s, 0.0, 1.0)


func _sweeten(li, sp) -> void:
	var log: Array = sweet.get_or_add(li.id, {}).get_or_add(sp.id, [])
	log.append({"t": sim.total_minutes, "used": false})
	if log.size() > 8:
		log.pop_front()


## Praise, then a favour. It can warm them, do nothing, or sour everything said before.
func read_motive(li, sp, size: float, ctx: Dictionary) -> void:
	var log: Array = sweet.get(li.id, {}).get(sp.id, [])
	if log.is_empty() or sim.total_minutes - float(log.back().t) >= DAY:
		return
	var s := suspicion(li, sp, size)
	for e in log:
		e.used = true
	if s < 0.3:
		ctx.warm = 0.12
		return
	if s < 0.55:
		return
	if li.tv("vanity") > 0.72:
		ctx.warm = 0.12   # the vain never notice
		return
	ctx.seen_through = true
	li.add_affection(sp, -0.05, "I saw what they were after")
	li.mind.feel("suspicion", 0.2)
	Why.shift(li, sp, "respect", clampf(float(li.rel_to(sp.id).respect) - 0.04, -1.0, 1.0), "I saw what they were after")
	li.mind.remember("%s was only nice because they wanted something." % sp.short_name(), 0.5, [], [], [sp.id], -0.3)


# ---------------------------------------------------------------- the whole line lands

## Works through every idea and returns what the listener made of each: a list of ctx dictionaries.
func receive(sp, li, rec: Dictionary, s: Dictionary, watching: Array) -> Array:
	var out := []
	for k in rec.line.ideas.size():
		var d: Dictionary = rec.line.ideas[k]
		var ctx := {"public": watching.size() > 0, "audience": watching.size()}
		out.append(ctx)
		_feel(sp, li, d, rec, ctx, watching)
		for part in ["claim", "mydeed", "mine"]:
			if d.has(part) and d[part].get("p", "") != "stock":
				_claim(sp, li, d, d[part], rec, ctx, s)
		if d.i == "warn" and d.danger.has("p"):
			_claim(sp, li, d, d.danger, rec, ctx, s)
		_special(sp, li, d, rec, ctx, s)
	return out


func _tone(li, tone: int) -> float:
	if tone == 1:
		return 0.01 if float(li.rel_to(sim.conversations.speaking).grudge) < 0.3 else 0.0
	if tone == 2:
		return -0.02 * li.tv("pride")
	return 0.0


## The words themselves, so a feeling can be traced to what was actually said (scripts/why/why.gd).
static func _quote(rec: Dictionary) -> String:
	var said := str(rec.get("text", ""))
	if said == "":
		return "something they said to me"
	return "said to me: \"%s\"" % (said if said.length() <= 90 else said.left(87) + "...")


func _feel(sp, li, d: Dictionary, rec: Dictionary, ctx: Dictionary, watching: Array) -> void:
	var it := Data.intent(d.i)
	var fx: Dictionary = it.fx
	var tags: Array = it.tags
	var r: Dictionary = li.rel_to(sp.id)
	var key := "%d:%d:%d:%s" % [sim.day(), li.id, sp.id, d.i]
	var times: int = small.get(key, 0)
	small[key] = times + 1
	var fade: float = 1.0 / (1.0 + times)
	var sour := 1.0     # how far a kind line is taken kindly
	var hurt := 1.0     # how far a cruel one bites
	if "kind" in tags or "sweet" in tags:
		if float(r.grudge) > 0.35:
			sour = 0.2
		if d.i in ["praise", "thank"]:
			sour *= _deserved(sp, li, d["for"], ctx)
			if d.i == "praise":
				sour *= 0.6 + 0.8 * li.tv("vanity")
	if "funny" in tags and d.i in ["joke", "tease"]:
		var liked: bool = li.tv("humour") > 0.42 and float(r.grudge) < 0.3
		if d.i == "tease" and float(r.affection) < 0.1 and li.tv("pride") > 0.6:
			liked = false
		if d.i == "joke" and d.target.k == "person" and int(d.target.who) != sp.id:
			var butt: Dictionary = li.rel_to(int(d.target.who))
			if int(d.target.who) == li.id:
				liked = liked and li.tv("pride") < 0.7
			elif float(butt.affection) > 0.35:
				liked = false
		ctx.liked = liked
		if not liked:
			li.add_affection(sp, -0.015, "said something I did not like")
			li.mind.feel("anger", 0.06 * li.tv("temper"))
			return
	if "harsh" in tags or "cruel" in tags:
		hurt = 0.7 + 0.6 * li.tv("pride") + minf(0.6, 0.2 * watching.size())
		fade = 1.0
	li.add_affection(sp, (float(fx.get("aff", 0.0)) * (sour if float(fx.get("aff", 0.0)) > 0.0 else hurt) * (fade if times > 0 else 1.0)) + (_tone(li, int(rec.line.tone)) if times == 0 else 0.0), _quote(rec))
	if fx.has("respect"):
		Why.shift(li, sp, "respect", clampf(float(r.respect) + float(fx.respect) * fade, -1.0, 1.0), _quote(rec))
	for e in EMOS:
		if fx.has(e):
			li.mind.feel(e, float(fx[e]) * (hurt if float(fx[e]) > 0.0 and e in ["anger", "shame", "fear"] else sour) * fade)
	for n in ["social", "fun", "novelty"]:
		if li.mind.needs.has(n):
			li.mind.needs[n] = maxf(0.0, float(li.mind.needs[n]) - float(fx.get(n, 0.0)) * fade)
	# Company is company, whatever is said.
	if not "cold" in tags:
		for who in [sp, li]:
			who.mind.needs.social = maxf(0.0, float(who.mind.needs.social) - 0.03)
	if fx.has("grudge"):
		li.add_grudge(sp, float(fx.grudge) * hurt, {"mock": "mocked me", "insult": "insulted me", "threaten": "threatened me", "blame": "blamed me"}.get(d.i, "hurt me"))
	if "cruel" in tags and not watching.is_empty():
		li.face -= float(-fx.get("face", 0.0)) * minf(3.0, watching.size())
		if d.i in ["mock", "insult"]:
			_c().history.remember(li, sp, "insulted", "")
	if "sweet" in tags:
		_sweeten(li, sp)
	if times == 0 and MOMENTS.has(d.i):
		var m: Array = MOMENTS[d.i]
		var felt: float = m[1] * (sour if m[2] > 0.0 else minf(1.4, hurt)) * (0.6 + 0.4 * absf(float(r.affection)))
		if felt >= 0.3:   # small kindnesses pass; the ones that land stay with them
			li.mind.remember(m[0] % sp.short_name(), minf(0.8, felt), [], [], [sp.id], m[2])


## Praise and thanks for a real thing are worth more. A false one is flattery, if they notice.
func _deserved(sp, li, f: Dictionary, ctx: Dictionary) -> float:
	match f.f:
		"claim":
			var truth: float = _c().facts.knows(li, f.claim)
			if truth <= -0.6:
				ctx.flattery = true
				return 0.9 if li.tv("vanity") > 0.6 else (0.1 if li.tv("honesty") > 0.55 else 0.5)
			return 1.3
		"quality":
			var q := Data.row("qualities", f.what)
			var have: float = li.tv(q.trait) if q.high == 1 else 1.0 - li.tv(q.trait)
			if have < 0.4:
				ctx.flattery = true
				return 0.9 if li.tv("vanity") > 0.6 else (0.1 if li.tv("honesty") > 0.55 else 0.5)
			return 1.0
		"memory":
			return 1.4
	return 0.5


func _claim(sp, li, d: Dictionary, c: Dictionary, rec: Dictionary, ctx: Dictionary, s: Dictionary) -> void:
	var facts = _c().facts
	var info = _c().information
	var lie: bool = facts.is_lie(sp, c, d.get("mean", true))
	var asking: bool = d.i in ["check", "interrogate"]
	var sure: float = facts.knows(li, c)
	var bad: bool = facts.valence(c) < 0.0
	ctx.truth = sure
	ctx.valence = facts.valence(c)
	if asking:
		if c.who == li.id and bad:
			li.mind.feel("fear", 0.1 if sure > 0.0 else 0.03)
		# Every question shows what you are curious about.
		if c.who != li.id and c.who != sp.id:
			li.mind.told.get_or_add("asked:%d" % c.who, {})[sp.id] = true
		return
	if lie:
		_bump(lies, sp.id, li.id)
	var key := str(c.get("key", ""))
	if key != "" and info.sealed(sp, key):
		info.break_seal(sp, key, int(rec.line.volume))
	if key.begins_with("leak:"):
		var job: Dictionary = _c().obligations.jobs.get(int(key.get_slice(":", 1)), {})
		if job.get("helper", -1) == sp.id and job.get("state", "") == "active":
			_c().obligations.leaked(job, sp, li, int(rec.line.volume))
	if key.begins_with("care:"):
		sim.outdoors.notify_care(sp, li, int(c.who))
		return
	if key.begins_with("errand:"):
		_c().errands.reported(sp, li, c)
	if c.who == li.id:
		_about_listener(sp, li, d, c, sure, ctx)
		return
	var trust := credence(li, sp, c, d)
	ctx.believed = trust >= needed(li)
	if key.begins_with("leave:"):
		ctx.disbelieved = not ctx.believed
		if ctx.believed:
			_c().deeds.hear_leave(li, sp, sim.word.incident_by_id(int(key.get_slice(":", 1))))
		return
	if sure <= -0.6 and lie:
		_see_lie(sp, li, c, ctx, sure <= -1.0)
	elif sure <= -1.0 and str(c.get("src", "")).begins_with("told:"):
		Why.shift(li, sp, "respect", clampf(float(li.rel_to(sp.id).respect) - 0.03, -1.0, 1.0), "told me an ugly story")   # their name suffers too
		if sim.by_id.has(int(str(c.src).get_slice(":", 1))):
			_bump(caught, li.id, int(str(c.src).get_slice(":", 1)))
	if key.begins_with("incident:") or key.begins_with("suspect:"):
		info._record(sp, li, {"key": key, "text": _c().words.clause(_c().words._flat(c), null, null)}, c.get("not", false))
	var held: Dictionary = facts.held(li, c)
	if not ctx.believed:
		ctx.disbelieved = true
		var charge: Dictionary = facts.held(li, c, true)
		if c.who == sp.id and not charge.is_empty():
			Provenance.denied(sim, charge, li)
		return
	if sure >= 0.6:
		ctx.known = true
		if not held.is_empty():
			Provenance.same_again(sim, held, li, sp)
	else:
		facts.forget(li, c)
		facts.believe(li, sp, c, lie, d.get("secret", false), trust)
		_change_heart(sp, li, c, ctx)
	if c.who != sp.id:
		_c().deeds.note(sp, "tell", c.who, li.id)
	if sim.word.is_authority(li) and bad and c.p == "did":
		_to_authority(sp, li, d, c, lie, ctx)


func _see_lie(sp, li, c: Dictionary, ctx: Dictionary, certain: bool) -> void:
	ctx.caught = true
	# "I think" leaves a way out: you were only mistaken.
	var soft: bool = str(c.get("src", "")).begins_with("think") or not certain
	li.mind.feel("suspicion", 0.12 if soft else 0.3)
	Why.shift(li, sp, "respect", clampf(float(li.rel_to(sp.id).respect) - (0.03 if soft else 0.1), -1.0, 1.0), "lied to me")
	if soft:
		return
	_bump(caught, li.id, sp.id)
	li.add_affection(sp, -0.05, "lied to me")
	_c().history.remember(li, sp, "deceit", _c().words.clause(_c().words._flat(c), null, null))


## A believed thing changes how the listener sees the person it is about.
func _change_heart(sp, li, c: Dictionary, ctx: Dictionary) -> void:
	var who = sim.by_id.get(int(c.get("who", -1)))
	if who == null or who == sp:
		if c.p == "loves" and int(c.get("to", -1)) == li.id:
			ctx.loved = true
		elif c.p == "likes" and c.what is String and li.mind.loves(c.what) and not c.get("not", false):
			li.add_affection(sp, 0.05, "loves what I love")   # somebody who loves the same thing
			for d in [li, sp]:
				d.mind.needs["social"] = maxf(0.0, float(d.mind.needs.get("social", 0.0)) - 0.08)
		return
	var v: float = _c().facts.valence(c)
	var r: Dictionary = li.rel_to(who.id)
	Why.shift(li, who, "respect", clampf(float(r.respect) + 0.08 * v, -1.0, 1.0), "I learned what they did to somebody")
	if c.p == "did" and int(c.get("to", -1)) == li.id and v < 0.0:
		li.add_grudge(who, 0.35 * absf(v), _c().words.clause(_c().words._flat(c), li, null, "they"))
		if c.what == "theft":
			li.mind.feel("anger", 0.3)
	elif c.p == "loves":
		if int(c.get("to", -1)) == li.id:
			li.mind.feel("curiosity", 0.2)
			li.mind.remember("%s told me %s likes me." % [sp.short_name(), who.short_name()], 0.7, [], ["love"], [sp.id, who.id], 0.3)
			ctx.loved = true
		elif li.mind.crush_id == who.id:
			li.mind.feel("envy", 0.4)
			li.mind.feel("grief", 0.2)
	elif v < -0.3 and float(r.affection) > 0.35:
		li.mind.feel("fear", 0.1)


func _about_listener(sp, li, d: Dictionary, c: Dictionary, sure: float, ctx: Dictionary) -> void:
	var v: float = _c().facts.valence(c)
	ctx.about_me = true
	if v < 0.0:
		if sure > 0.0:
			ctx.guilty = true
			li.mind.feel("shame", 0.15 * (0.5 + li.tv("honesty")))
			li.mind.feel("fear", 0.12)
			if str(c.get("key", "")).begins_with("incident:"):
				sim.word.exposed.get_or_add(li.id, {})[sp.id] = int(str(c.key).get_slice(":", 1))
		elif sure < 0.0:
			ctx.innocent = true
			li.mind.feel("anger", 0.2)
			li.add_grudge(sp, 0.05, "said things about me that are not so")
			_bump(caught, li.id, sp.id)
	elif v > 0.0 and d.i != "praise":
		li.mind.feel("pride", 0.1)
		li.add_affection(sp, 0.02, "spoke well of me")
	if d.i in ["defend", "deny"] and v > -0.01:
		li.add_affection(sp, 0.05, "stood up for me")


## Someone in authority believed it. A believed lie punishes the wrong person.
func _to_authority(sp, li, d: Dictionary, c: Dictionary, lie: bool, ctx: Dictionary) -> void:
	var who = sim.by_id.get(int(c.who))
	var row := Data.row("bad", str(c.what))
	if who == null or who == li or not row.has("offence") or c.get("not", false):
		return
	if d.i in ["share", "story", "joke"]:
		return
	ctx.report = true
	sim.word.hear_claim(sp, li, who, row.offence, c, lie)
	if who != sp:
		_c().deeds.note(sp, "report", who.id)


## The answer to a riddle this person asked. A good one earns respect, and nonsense at least a laugh.
func _solved(sp, li, s: Dictionary) -> void:
	var riddle = _c().play.asked_by(s, sp.id)
	if not riddle is Dictionary:
		return
	if _c().play.fit(riddle) >= _c().play.FAIR:
		Why.shift(li, sp, "respect", clampf(float(li.rel_to(sp.id).respect) + 0.02, -1.0, 1.0), "helped me with a worry")
		li.add_affection(sp, 0.01, "helped me with a worry")
	elif li.tv("humour") > 0.42:
		li.add_affection(sp, 0.02, "made a joke of my worry, and it helped")


# ---------------------------------------------------------------- what single intents do beyond that

func _special(sp, li, d: Dictionary, rec: Dictionary, ctx: Dictionary, s: Dictionary) -> void:
	var deeds = _c().deeds
	var r: Dictionary = li.rel_to(sp.id)
	match d.i:
		"request", "bargain", "plead", "threaten", "order", "invite":
			var act: Dictionary = d.get("act", d.get("get", d.get("outing", {})))
			if not act.is_empty() and d.i != "threaten" and d.i != "order":
				read_motive(li, sp, deeds.cost(li, sp, act) if act.a != "favour" else 0.3, ctx)
			if d.i == "threaten":
				_threat(sp, li, d, ctx)
			if d.i == "order" and _c().answers.rank(sp) <= _c().answers.rank(li):
				li.mind.feel("anger", 0.12 * li.tv("pride"))
				li.add_affection(sp, -0.04, "presumed to lecture me")
				deeds.overstep(sp, li, "order")
			if d.i == "invite":
				s.invited = true
		"mock", "tease":
			if d.i == "mock" and deeds.overstep(sp, li, "mock"):
				ctx.overstep = true
			if d.i == "mock":
				deeds.note(sp, "mock", li.id)
		"flirt", "declare":
			deeds.overstep(sp, li, "flirt")
			if li.mind.crush_id == sp.id:
				ctx.crush = true
				li.mind.feel("love", 0.25)
				li.mind.feel("joy", 0.2)
				li.add_affection(sp, 0.05, "told me something sweet")
			elif float(r.affection) < 0.0 or float(r.grudge) > 0.2:
				li.add_affection(sp, -0.03, "made advances I did not want")
			else:
				li.add_affection(sp, 0.02 * li.tv("romance"), "made advances to me")
			if d.i == "declare" and d.get("mean", true):
				var c := {"p": "loves", "who": sp.id, "to": li.id}
				_c().facts.believe(li, sp, c, sp.mind.crush_id != li.id, true)
		"confess":
			var c: Dictionary = d.mydeed
			if ctx.get("believed", false):
				Why.shift(li, sp, "respect", clampf(float(r.respect) + 0.04, -1.0, 1.0), "owned up to what they did")
				if int(c.get("to", -1)) == li.id:
					li.add_grudge(sp, 0.08, "did wrong by me, and said so")
			sp.mind.feel("shame", -0.2)
		"apologize":
			for id in _c().threads.plans:
				if _c().threads._missed_by(sp, li) == id and d.wrong.get("kind", "") in ["missed", ""]:
					_c().threads.plans[id].repaired = true
			deeds.note(sp, "sorry", li.id)
			deeds.note(sp, "peace", li.id)
			ctx.wronged = d.wrong.f != "nothing" and (d.wrong.f == "memory" or _c().facts.knows(li, d.wrong.claim) > 0.0)
			if d.wrong.f == "claim" and _c().facts.knows(sp, d.wrong.claim) > 0.0 and _c().facts.knows(li, d.wrong.claim) <= 0.0:
				_claim(sp, li, {"i": "confess"}, d.wrong.claim, rec, ctx, s)   # they did not know until now
		"blame":
			if d.wrong.f == "memory":
				_spoken(sp, li, d.wrong)
				ctx.guilty = true
				ctx.wronged = true
			elif d.wrong.f == "claim":
				_about_listener(sp, li, d, d.wrong.claim, _c().facts.knows(li, d.wrong.claim), ctx)
		"thank", "forgive":
			var f: Dictionary = d.get("for", d.get("wrong", {}))
			if f.get("f", "") == "memory":
				_spoken(sp, li, f)
			if d.i == "forgive" and d.get("mean", true):
				Why.shift(sp, li, "grudge", maxf(0.0, float(sp.rel_to(li.id).grudge) - 0.12), "they apologised to me")
		"warn":
			if d.danger.get("d", "") == "person":
				var who = sim.by_id.get(int(d.danger.who))
				ctx.believed = float(r.affection) - float(r.grudge) - float(li.rel_to(who.id).affection) * 0.6 > -0.1
				ctx.disbelieved = not ctx.believed
				if ctx.believed:
					li.mind.feel("suspicion", 0.2)
					Why.shift(li, who, "respect", clampf(float(li.rel_to(who.id).respect) - 0.05, -1.0, 1.0), "I was told something bad about them")
		"complain":
			if d.about.k == "person" and int(d.about.who) != li.id:
				var about: Dictionary = li.rel_to(int(d.about.who))
				ctx.fond = float(about.affection) > 0.3
				li.add_affection(sp, -0.03 if ctx.fond else 0.04 * float(about.grudge), "spoke to me about somebody I feel strongly about")
			elif d.about.k == "person":
				li.add_affection(sp, -0.06, "said something about a person I did not care for")
			sp.mind.feel("anger", -0.1)
		"share":
			var row := Data.row("feelings", d.feeling)
			ctx.good = row.good == 1
			if d.get("mean", true):
				if row.emo != "" and row.good == 0:
					sp.mind.feel(row.emo, -0.15)   # it helps to say it aloud
				var c := {"p": "feels", "who": sp.id, "what": d.feeling}
				if d.get("secret", false):
					_c().facts.believe(li, sp, c, false, true)
			# The player decides what they feel. The numbers inside only speak for everybody else.
			ctx.fake = not d.get("mean", true) if not sim.mode.watch and sp == sim.mode.player else _c().facts.knows(sp, {"p": "feels", "who": sp.id, "what": d.feeling}) < 0.0
			ctx.fake_seen = ctx.fake and li.tv("curiosity") * 0.6 + li.tv("kindness") * 0.3 > 0.62
		"introduce":
			var who = sim.by_id.get(int(d.person))
			if who != null and who != li and float(li.rel_to(who.id).affection) < 0.3:
				li.add_affection(who, 0.02, "was spoken well of to me")
		"gesture":
			_gesture(sp, li, d, ctx)
		"story":
			var text: String = _c().play.plain(d.memory)
			var tall: bool = _c().play.is_tall(d)
			li.mind.beliefs[story_key(sp, text)] = {"key": story_key(sp, text), "kind": "rumour",
				"about": sp.id, "partner": -1, "action": "", "level": 1 if tall else 0, "truth": not tall, "secret": false,
				"juicy": 0.4, "valence": 0.2, "source": "told by " + sp.short_name(), "source_id": sp.id, "tall": tall, "day": sim.day(), "text": "{who} says: “%s”" % text}
			for m in sp.mind.memories:
				if m.text == text:
					m.get_or_add("told_to", {})[li.id] = true
			_c().play.hear(sp, li, d, ctx)
			_c().play.told(sp, li, d)
		"inform":
			if d.claim.get("p", "") == "answer":
				_solved(sp, li, s)
		"boundary":
			ctx.wants_space = true
		"rally":
			ctx.merge(_c().answers.side(li, sp, d), true)
		"vote":
			ctx.merge(_c().answers.side(li, sp, d), true)
		"judge":
			_judgment(sp, li, d, ctx)
		"promise", "swear":
			ctx.merge(_vow(sp, li, d), true)
		"walk_away":
			li.add_affection(sp, -0.015, "walked away from me")
	_c().opinions.hear(sp, li, d, ctx, rec)
	_c().opinions.passed_on(sp, li, d)
	if d.i == "nickname":
		_c().opinions.named(sp, li, d, ctx)
	if d.has("item") or d.get("proof", {}).get("k", "") == "item":
		_show(sp, li, d.item.name if d.has("item") else d.proof.name)


func _spoken(a, b, f: Dictionary) -> void:
	for m in _c().history.entries.get(a.id, []):
		if m.id == int(f.get("id", -1)):
			m.spoken = true
	for m in _c().history.entries.get(b.id, []):
		if m.other == a.id and m.kind == f.get("kind", ""):
			m.spoken = true


func _threat(sp, li, d: Dictionary, ctx: Dictionary) -> void:
	var h: String = d.harm.h
	var scare: float = 0.25 + (1.0 - li.tv("courage")) * 0.5 - li.tv("pride") * 0.15
	match h:
		"claim":
			var c: Dictionary = d.harm.claim
			var truth: float = _c().facts.knows(li, c)
			scare += 0.45 if truth > 0.0 else -0.35
			ctx.bluff = truth <= 0.0
		"hurt": scare += 0.35 * (sp.fighting - li.fighting) + 0.1
		"elder", "all":
			scare += 0.2 if not _c().facts.own_deeds(li, false).is_empty() else -0.2
		"friend": scare += float(li.rel_to(sp.id).affection) * 0.5 - 0.2
		"debt": scare += 0.3 if _c().obligations.owed(li, sp) > 0 else -0.3
	ctx.scare = scare
	ctx.scared = scare > 0.5
	_c().information.attempts.get_or_add(sp.id, {})[li.id] = sim.total_minutes
	if h in ["friend", "debt"]:
		return
	var money: bool = d.act.a in ["coin", "favor", "quiet"] and h != "hurt"
	sim.word.witness(li, sp, "blackmail" if money else "intimidation", "demand something with a threat" if money else "threaten somebody", li)


func _gesture(sp, li, d: Dictionary, ctx: Dictionary) -> void:
	match Data.row("gestures", d.gesture).like:
		"kind", "humble": li.add_affection(sp, 0.01, "made a courteous gesture")
		"harsh": li.mind.feel("fear" if li.tv("courage") < 0.4 else "anger", 0.1)
		"cruel":
			li.add_grudge(sp, 0.08, "spat at my feet")
			ctx.insulted = true
		"sweet":
			if d.has("item"):
				var it = sim.gear.hand_of(sp)
				if it != null and it.name == d.item.name and _c().deeds.commit(sp, li, {"a": "hand", "uid": int(it.uid), "name": it.name}):
					li.add_affection(sp, 0.05, "gave me what they showed me")
					_c().history.remember(li, sp, "gift", "the " + it.name)
					_sweeten(li, sp)


## Showing a stolen thing to a witness is custody evidence, whoever it helps.
func _show(sp, li, what: String) -> void:
	var inc: Dictionary = _c().deeds.theft_by(sp)
	if not inc.is_empty() and sp.carrying.name == what and li.id in inc.witnesses:
		_c().encounters.inspect(inc, sp, li)


func _judgment(sp, li, d: Dictionary, ctx: Dictionary) -> void:
	if not sim.word.is_authority(sp):
		sp.face -= 0.03
		ctx.no_rank = true
		return
	var c: Dictionary = d.claim
	var row := Data.row("bad", str(c.get("what", "")))
	if d.verdict == "guilty" and row.has("offence") and int(c.who) == li.id:
		li.mind.feel("fear", 0.2)
		sim.word.pass_judgment(sp, li, row.offence, str(c.get("key", "")))


## A promise binds from the moment it is said. What it is worth depends on whether it was meant.
func _vow(sp, li, d: Dictionary) -> Dictionary:
	var deeds = _c().deeds
	var trust: float = 0.5 + float(li.rel_to(sp.id).affection) * 0.5 - float(li.rel_to(sp.id).grudge) - 0.2 * _count(caught, li.id, sp.id)
	if d.i == "swear":
		trust += 0.2 * li.tv("piety") + 0.1
		if not d.get("mean", true):
			sp.mind.feel("fear", 0.15 * sp.tv("piety"))   # Heaven has ears
	var kept: bool = deeds.commit(sp, li, d.give, d.get("mean", true), float(d.get("when", "180")))
	return {"disbelieved": trust < 0.42 or (not kept and d.give.a in ["coin", "hand"])}


# ---------------------------------------------------------------- an answer settles something

## sp said yes to t, which li had left hanging.
func accepted(sp, li, t: Dictionary, d: Dictionary, s: Dictionary) -> bool:
	var deeds = _c().deeds
	var mean: bool = d.get("mean", true)
	var minutes := float(t.get("when", "180")) if str(t.get("when", "180")).is_valid_int() else 180.0
	match t.i:
		"request", "plead", "order", "threaten":
			if t.act.a == "swear":
				return true
			if str(t.get("reason", "")) == "owe" and _c().obligations.owed(sp, li) > 0:
				_c().obligations.credit(sp, li, -1)
			if t.has("give"):
				return deeds.exchange(li, sp, t.give, t.act, mean, minutes)
			return deeds.commit(sp, li, t.act, mean, minutes)
		"bargain":
			if t.has("also") and t.also.a != t.give.a and not deeds.commit(li, sp, t.also):
				return false
			if t.give.a in ["none", "bring"] or t["get"].a in ["none", "bring"]:
				return deeds.commit(sp, li, t["get"], mean, minutes) if t.give.a in ["none", "bring"] else deeds.commit(li, sp, t.give, t.get("mean", true), minutes)
			return deeds.exchange(li, sp, t.give, t["get"], mean, minutes)
		"offer":
			var done: bool = deeds.commit(li, sp, t.give, t.get("mean", true), minutes)
			if done and t.give.a in ["coin", "hand"]:
				_c().history.remember(sp, li, "gift", _c().words.action(t.give, li, sp, li, sp).trim_prefix("give you ").trim_prefix("hand you "))
				_sweeten(sp, li)
				sp.add_affection(li, 0.04, "said yes to what I asked")
			return done
		"teach":
			var k := str(t.skill)
			var gap: float = float(li.skills.get(k, 0.0)) - float(sp.skills.get(k, 0.0))
			if gap > 0.02:
				sp.skills[k] = clampf(float(sp.skills.get(k, 0.0)) + minf(0.006, gap * 0.1) * (1.5 if t.has("show") else 1.0), 0.0, 1.0)
				sp.mind.needs.novelty = maxf(0.0, float(sp.mind.needs.get("novelty", 0.0)) - 0.1)
			if t.has("get"):
				deeds.commit(sp, li, t["get"], mean, minutes)
			return true
		"invite":
			var ok: bool = deeds.commit(sp, li, t.outing, mean, minutes)
			if ok:
				sp.add_affection(li, 0.02, "we agreed on something")
				li.add_affection(sp, 0.02, "we agreed on something")
			return ok
		"challenge":
			match t.contest:
				"duel":
					sim.combat.issue_challenge(li, sp, true)
					if t.get("stakes", "none") != "none":
						deeds.after.append({"kind": "stakes", "a": li.id, "b": sp.id, "stakes": t.stakes})
				"spar": deeds.after.append({"kind": "spar", "a": li.id, "b": sp.id})
				"dice": s.dice = deeds.dice(li, sp, t.get("stakes", "none"))
				"chores": deeds.race(li, sp, t.get("stakes", "none"))
		"bet": deeds.wager(li, sp, t.wager, t.stakes)
		"plot":
			var plan: Dictionary = t.plan.duplicate()
			plan.does = "" if not t.has("who_does") else (sp.id if t.who_does == "you" else li.id)
			if mean:
				deeds.plot(li, sp, plan)
			else:
				li.mind.told["false_friend"] = {sp.id: true}
		"rally":
			sp.add_affection(li, 0.03, "stood with me when I called")
			Why.shift(li, sp, "respect", clampf(float(li.rel_to(sp.id).respect) + 0.03, -1.0, 1.0), "stood with me when I called")
			if t.cause.has("who") and mean:
				var who: Dictionary = sp.rel_to(int(t.cause.who))
				Why.shift(sp, sim.by_id[int(t.cause.who)], "respect", clampf(float(who.respect) + (0.06 if t.cause.id == "for_person" else -0.08), -1.0, 1.0), "I was asked to take a side about them")
		"boundary":
			if mean:
				deeds.limits.get_or_add(sp.id, {})[li.id] = t.stop
		"apologize": forgiven(sp, li, t)
		"declare": hearts(li, sp)
		"vote": s.get_or_add("votes", {})[sp.id] = true
	return true


func refused(sp, li, t: Dictionary, d: Dictionary, s: Dictionary) -> void:
	match t.i:
		"request", "plead", "bargain", "offer", "order", "threaten":
			var act: Dictionary = t.get("act", t.get("get", {}))
			var pays: Dictionary = t.get("give", {})
			if not act.is_empty() and str(t.get("reason", "")) == "owe" and _c().obligations.owed(sp, li) > 0:
				li.add_grudge(sp, 0.06, "refused to repay a favour")
			elif t.i != "offer" and not sim.word._is_player(li):
				li.add_affection(sp, -0.01, "asked for something I would not give")
			var inc: Dictionary = _c().deeds.incident_of(act) if not act.is_empty() else {}
			if act.get("a", "") == "quiet" and pays.get("a", "") in ["coin", "favor"] and (not inc.is_empty() or sim.word.is_authority(sp)):
				sim.word.witness(sp, li, "bribery", "offer payment for silence", sp)
			if act.get("a", "") == "favour":
				sim.mode.favours._decline(act.f)
		"declare": broken_heart(li, sp)
		"invite":
			li.add_affection(sp, -0.01, "invited me when I did not want to go")
			if li.mind.crush_id == sp.id:
				li.mind.feel("grief", 0.15)
		"challenge":
			if t.contest == "duel":
				sp.face -= 0.15
				li.face += 0.05
				li.challenged[sp.id] = true
				sim.log_event("%s challenges %s to a duel. %s refuses and loses face." % [sim.link(li), sim.link(sp), sim.link(sp)], true)
		"vote": s.get_or_add("votes", {})[sp.id] = false
		"rally":
			if t.cause.has("who") and t.cause.id == "for_person":
				li.add_affection(sp, -0.02, "wanted to pass it on to somebody else")
		"apologize":
			li.mind.feel("shame", 0.1)


func forgiven(sp, li, t: Dictionary) -> void:
	var r: Dictionary = sp.rel_to(li.id)
	if float(r.grudge) > 0.6 or float(r.affection) < -0.35:
		Why.shift(sp, li, "grudge", maxf(0.0, float(r.grudge) - 0.03), "they apologised to me")
	else:
		Why.shift(sp, li, "grudge", maxf(0.0, float(r.grudge) - (0.14 if t.get("wrong", {}).get("f", "") != "nothing" else 0.05)), "they made amends and I forgave them")
		sp.add_affection(li, 0.03, "forgave me")
	if t.get("wrong", {}).get("f", "") == "memory":
		_spoken(sp, li, t.wrong)


## Both of them said it.
func hearts(a, b) -> void:
	sim.log_event("[b]%s and %s have told each other what is in their hearts.[/b]" % [sim.link(a), sim.link(b)], true)
	for pair in [[a, b], [b, a]]:
		pair[0].mind.crush_id = pair[1].id
		pair[0].mind.feel("love", 0.7)
		pair[0].mind.feel("joy", 0.6)
		pair[0].add_affection(pair[1], 0.25, "we are courting")
		pair[0].mind.remember("%s said yes." % pair[1].short_name(), 1.0, [], ["love"], [pair[1].id], 1.0)
		if pair[0].mind.ambition.get("id", "") == "win_crush" and not sim.word._is_player(pair[0]):
			pair[0].mind.complete_ambition()


func broken_heart(a, b) -> void:
	a.mind.feel("grief", 0.5)
	a.mind.feel("shame", 0.3)
	a.mind.remember("%s said no." % b.short_name(), 1.0, ["rejected"], ["love"], [b.id], -1.0)
	if a.mind.crush_id == b.id:
		a.mind.crush_id = -1


## Being accused and talking about something else looks like an answer too.
func skipped(sp, li, t: Dictionary) -> void:
	li.mind.feel("suspicion", 0.12)
	var c: Dictionary = t.get("claim", {})
	if c.get("p", "") == "did" and c.get("who", -1) == sp.id:
		Why.shift(li, sp, "respect", clampf(float(li.rel_to(sp.id).respect) - 0.04, -1.0, 1.0), "claimed something I doubt")
		if _c().facts.knows(li, c) == 0.0 and li.tv("imagination") + li.tv("curiosity") > 0.9:
			_c().facts.believe(li, li, c, _c().facts.knows(sp, c) < 0.0)


# ---------------------------------------------------------------- people nearby

## Who else caught it, and what they do about it. Returns what the speaker can notice.
func bystanders(sp, li, rec: Dictionary, s: Dictionary) -> Array:
	var out := []
	var rng = _c().rng
	for o in sim.cast:
		if o == li or not can_hear(o, sp, int(rec.line.volume)) or o.id in s.get("joined", []):
			continue
		var want := interest(o, sp, li, rec)
		if want < 0.5:
			continue
		var player: bool = sim.word._is_player(o)
		var about_them := false
		for d in rec.line.ideas:
			about_them = about_them or o.id in people_in(d)
			if not player:
				_overhear(o, sp, li, d, rec)
		var doing := "listens"
		if not player and sim.conversations.available(o, true) and not sim.conversations._expected(o):
			var bold: float = want + 0.3 * o.tv("sociability") + 0.2 * o.tv("courage") + rng.randf_range(-0.1, 0.1)
			if (about_them and bold > 1.15) or (rec.line.all and bold > 0.95):
				doing = "joins in"
				s.get_or_add("joined", []).append(o.id)
			elif bold > 0.95 and o.tile.distance_to(sp.tile) > 2.0:
				doing = "comes closer"
				s.get_or_add("closer", []).append(o.id)
		# A person who hides their interest does not show it.
		var hides: bool = not about_them and doing == "listens" and o.tv("honesty") < 0.45 and o.tv("curiosity") > 0.4
		if not player:
			out.append({"id": o.id, "doing": doing, "shown": not hides})
	return out


func _overhear(o, sp, li, d: Dictionary, rec: Dictionary) -> void:
	var facts = _c().facts
	if o == null:
		return
	for part in ["claim", "mydeed", "mine"]:
		if not d.has(part) or d[part].get("p", "") in ["stock", "answer", "clue"] or d.i in ["check", "interrogate"]:
			continue
		var c: Dictionary = d[part]
		if c.who == o.id:
			var ctx := {}
			_about_listener(sp, o, d, c, facts.knows(o, c), ctx)
			continue
		if facts.knows(o, c) < 0.6 and credence(o, sp, c, d) >= needed(o):
			facts.forget(o, c)
			facts.believe(o, sp, c, facts.is_lie(sp, c, d.get("mean", true)), false, credence(o, sp, c, d))
			_change_heart(sp, o, c, {})
		if sim.word.is_authority(o) and part == "mydeed":
			_to_authority(sp, o, d, c, false, {})
	match d.i:
		"plot":
			sim.word.witness(o, sp, "plotting", "plot in low voices with %s" % li.short_name())
		"threaten":
			sim.word.witness(o, sp, "intimidation", "threaten %s" % li.short_name(), li)
		"declare", "flirt":
			var c := {"p": "loves", "who": sp.id, "to": li.id}
			if o.mind.crush_id in [sp.id, li.id]:
				o.mind.feel("envy", 0.4)
				o.add_grudge(li if o.mind.crush_id == sp.id else sp, 0.08, "came between me and somebody")
			facts.believe(o, sp, c, sp.mind.crush_id != li.id)
		"mock", "insult":
			if float(o.rel_to(li.id).affection) > 0.25:
				o.add_affection(sp, -0.04, "courted somebody where I could hear")
			elif o.tv("kindness") < 0.4:
				o.mind.feel("joy", 0.08)
