extends RefCounted
## Messages carried by somebody else, and dinners people agreed to.
##
## A message is an idea the asker built. The messenger chooses how to pass it on, the listener
## weighs what arrived and who said it, and the answer has to be carried back.

const Data = preload("res://scripts/talk/talk_data.gd")
const SUPPER := 1050.0

var sim
var jobs: Array = []      # {id, asker, by, who, msg, why, hush, state, until, version, answer}
var dinners: Array = []   # {id, ids, day, state, seen, said, told}
var serial := 0


func _init(world) -> void:
	sim = world


func _c():
	return sim.conversations


func _alive(d) -> bool:
	return d != null and not d.dead and not d.gone


# ---------------------------------------------------------------- messages

func add(asker, by, act: Dictionary, sincere: bool) -> void:
	serial += 1
	jobs.append({"id": serial, "asker": asker.id, "by": by.id, "who": int(act.who), "msg": act.msg.duplicate(true), "why": act.get("why", {}).duplicate(true),
		"hush": act.get("hush", false), "state": "carrying", "sincere": sincere, "until": sim.total_minutes + 1440.0, "version": "", "answer": ""})
	by.add_memory("%s asked me to carry a message to %s." % [asker.short_name(), sim.by_id[int(act.who)].short_name()], 0.6)
	by.think_timer = 0.0


func carrying(by, who = null) -> Dictionary:
	for j in jobs:
		if j.state == "carrying" and j.by == by.id and j.sincere and (who == null or j.who == who.id):
			return j
	return {}


func to_report(by, asker = null) -> Dictionary:
	for j in jobs:
		if j.state == "answered" and j.by == by.id and (asker == null or j.asker == asker.id):
			return j
	return {}


## Whoever this person should go and find about a message.
func wanted(d):
	var j := carrying(d)
	if not j.is_empty() and _alive(sim.by_id.get(j.who)):
		return sim.by_id[j.who]
	j = to_report(d)
	return sim.by_id.get(j.asker) if not j.is_empty() else null


## How this messenger passes it on: faithful, leaving out, teasing, embellishing or betraying.
func version(j: Dictionary, by) -> String:
	if j.why.is_empty():
		return "faithful"
	if j.hush:
		return "betrayed" if by.tv("loyalty") < 0.35 or by.tv("honesty") + by.tv("sociability") > 1.75 else "left out"
	if by.tv("honesty") < 0.35 and by.tv("imagination") > 0.45:
		return "embellished"
	if by.tv("humour") > 0.62 and by.tv("kindness") < 0.6:
		return "teasing"
	return "left out" if by.tv("kindness") > 0.75 and j.why.get("claim", {}).get("p", "") == "loves" else "faithful"


## The line the messenger says to the person it was meant for.
func delivery(j: Dictionary, by, who) -> Dictionary:
	j.version = version(j, by)
	var asker = sim.by_id.get(j.asker)
	var msg: Dictionary = j.msg.duplicate(true)
	msg.behalf = j.asker
	var ideas := [msg]
	var why: Dictionary = {}
	if j.version != "left out" and not j.why.is_empty():
		why = _second_hand(j.why, asker, j.who)
	if j.version == "embellished" and _c().pieces.grown(asker, who) and _c().pieces.grown(by, who):
		why = {"i": "inform", "claim": {"p": "loves", "who": j.asker, "to": j.who, "src": "told:%d" % j.asker, "made": true}}
	if not why.is_empty():
		why.join = "because"
		ideas.append(why)
	if j.version == "teasing":
		ideas.append({"i": "joke", "join": "and", "target": {"k": "person", "who": j.asker}})
	return {"ideas": ideas, "tone": 0, "volume": 1, "all": false}


func _second_hand(why: Dictionary, asker, target: int) -> Dictionary:
	if why.has("claim") and why.claim.get("p", "") != "stock":
		var c: Dictionary = why.claim.duplicate()
		c.src = "told:%d" % asker.id
		c.made = true
		c.erase("via")
		return {"i": "inform", "claim": c}
	if why.get("i", "") == "share":
		return {"i": "inform", "claim": {"p": "feels", "who": asker.id, "what": why.feeling, "src": "told:%d" % asker.id, "made": true}}
	if why.get("reason", "") in ["shy", "lonely", "afraid"]:
		return {"i": "inform", "claim": {"p": "feels", "who": asker.id, "what": why.reason, "src": "told:%d" % asker.id, "made": true}}
	if why.get("reason", "") == "love":
		return {"i": "inform", "claim": {"p": "loves", "who": asker.id, "to": target, "src": "told:%d" % asker.id, "made": true}}
	return {}


## Anyone, the player too, delivers a message simply by saying it for somebody.
func heard(sp, li, d: Dictionary, rec: Dictionary) -> void:
	for j in jobs:
		if j.state == "carrying" and j.by == sp.id and j.who == li.id and int(d.behalf) == j.asker and d.i == j.msg.i:
			j.state = "delivered"
			j.said = rec.line.duplicate(true)
			if j.version == "":
				j.version = "faithful"
			return


func answered(li, sp, yes: bool) -> void:
	for j in jobs:
		if j.state == "delivered" and j.by == sp.id and j.who == li.id:
			j.state = "answered"
			j.answer = "yes" if yes else "no"
			sp.think_timer = 0.0


func answer_claim(j: Dictionary, yes: bool) -> Dictionary:
	return {"p": "fact", "who": j.who, "key": "errand:%d" % j.id, "val": 0.0,
		"text": "{who} say %s to what you asked" % ("yes" if yes else "no")}


## What this person can tell the one who sent them. The false answer is there too.
func reports(sp, li) -> Array:
	var out := []
	for j in jobs:
		if j.by == sp.id and j.asker == li.id and j.state in ["answered", "delivered", "carrying"]:
			for yes in [true, false]:
				out.append(answer_claim(j, yes))
	return out


func reported(sp, li, c: Dictionary) -> void:
	for j in jobs:
		if "errand:%d" % j.id == str(c.get("key", "")) and j.by == sp.id and j.asker == li.id and j.state != "done":
			j.state = "done"
			li.add_affection(sp, 0.04, "did an errand for me")
			_c().history.remember(li, sp, "kept", "carrying my message")
			li.mind.feel("joy" if " yes " in str(c.text) else "grief", 0.2)


## 1 it is so, -1 it is not, 0 nobody by that number.
func truth(p, c: Dictionary) -> float:
	for j in jobs:
		if "errand:%d" % j.id == str(c.get("key", "")) and p.id in [j.by, j.who]:
			return 1.0 if j.answer == ("yes" if " yes " in str(c.text) else "no") else -1.0
	return 0.0


# ---------------------------------------------------------------- dinner

func dinner_day() -> int:
	return sim.day() if sim.minute_of_day() < SUPPER - 10.0 else sim.day() + 1


func plan_for(d, day := -1) -> Dictionary:
	for p in dinners:
		if p.state == "planned" and d.id in p.ids and (day < 0 or p.day == day):
			return p
	return {}


func can_dine(a, b) -> bool:
	var day := dinner_day()
	return day <= sim.season.length_days and plan_for(a, day).is_empty() and plan_for(b, day).is_empty() and _alive(a) and _alive(b)


func dine(a, b) -> void:
	serial += 1
	var told := {}
	for j in jobs:   # what each of them has heard about why
		if j.state in ["delivered", "answered"] and j.asker == a.id and j.who == b.id:
			told = j.get("said", {})
	dinners.append({"id": serial, "ids": [a.id, b.id], "day": dinner_day(), "state": "planned", "seen": [], "said": false, "told": told,
		"by": jobs.back().by if not told.is_empty() else -1})
	sim.log_event("%s and %s agree to eat the evening meal together on Day %d." % [sim.link(a), sim.link(b), dinner_day()], true)
	if sim.word._is_player(a) or sim.word._is_player(b):
		sim.mode.note_read([entry(dinners.back(), sim.mode.player)])


func entry(p: Dictionary, person) -> Dictionary:
	var other = sim.by_id[p.ids[1] if p.ids[0] == person.id else p.ids[0]]
	return {"key": "dinner:%d" % p.id, "name": "Eat with " + other.short_name(), "day": p.day, "start": SUPPER, "where": sim.map.room_name("refectory")}


## Dinners this person has agreed to, for their journal.
func entries(person) -> Array:
	return dinners.filter(func(p): return p.state == "planned" and person.id in p.ids).map(func(p): return entry(p, person))


func companion(d) -> int:
	var p := plan_for(d, sim.day())
	if p.is_empty() or sim.minute_of_day() < SUPPER - 30.0:
		return -1
	return p.ids[1] if p.ids[0] == d.id else p.ids[0]


func step() -> void:
	for j in jobs:
		if j.state == "carrying" and sim.total_minutes >= float(j.until):
			j.state = "dropped"
			var asker = sim.by_id.get(j.asker)
			var by = sim.by_id.get(j.by)
			if _alive(asker) and _alive(by):
				asker.add_grudge(by, 0.06, "never carried my message")
	for p in dinners:
		if p.state != "planned" or p.day != sim.day():
			if p.state == "planned" and p.day < sim.day():
				_over(p)
			continue
		var m: float = sim.minute_of_day()
		if m < SUPPER:
			continue
		var pair: Array = p.ids.map(func(id): return sim.by_id.get(id))
		if not _alive(pair[0]) or not _alive(pair[1]):
			p.state = "cancelled"
			continue
		for d in pair:
			if d.activity == "eat" and not d.id in p.seen:
				p.seen.append(d.id)
		if pair[0].activity == "eat" and pair[1].activity == "eat" and pair[0].tile.distance_to(pair[1].tile) <= 3.0:
			p.state = "kept"
			for i in 2:
				pair[i].add_affection(pair[1 - i], 0.08, "we had the dinner that was arranged")
				_c().history.remember(pair[i], pair[1 - i], "meeting", "evening meal")
				pair[i].mind.needs.social = maxf(0.0, float(pair[i].mind.needs.social) - 0.25)
				pair[i].add_memory("%s and I ate together, as we said." % pair[1 - i].short_name(), 0.65)
			sim.log_event("%s and %s eat together, as they agreed." % [sim.link(pair[0]), sim.link(pair[1])], true)
			_c().at_table(pair[1], pair[0], p)
		elif m >= SUPPER + 45.0:
			_over(p)


func _over(p: Dictionary) -> void:
	p.state = "missed"
	if p.seen.size() != 1:
		return
	var waited = sim.by_id.get(p.seen[0])
	var absent = sim.by_id.get(p.ids[1] if p.ids[0] == p.seen[0] else p.ids[0])
	if _alive(waited) and _alive(absent) and not absent.is_down():
		waited.add_grudge(absent, 0.06, "did not come to dinner")
		_c().history.remember(waited, absent, "missed", "dinner")


func summary(p) -> Array:
	var out := []
	for j in jobs:
		if j.by == p.id and j.state == "carrying":
			out.append("Tell %s what %s asked you to say" % [sim.by_id[j.who].short_name(), sim.by_id[j.asker].short_name()])
		elif j.by == p.id and j.state == "answered":
			out.append("Tell %s what %s answered" % [sim.by_id[j.asker].short_name(), sim.by_id[j.who].short_name()])
		elif j.asker == p.id and j.state in ["carrying", "delivered", "answered"]:
			out.append("%s carries your message to %s" % [sim.by_id[j.by].short_name(), sim.by_id[j.who].short_name()])
	return out
