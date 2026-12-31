extends RefCounted
## What people can say about the world, and what each of them knows of it.
##
## A claim is a small dictionary, the same for everyone who says or hears it:
##   p      did, at, has, likes, feels, is, wants, loves, will, fact, answer, stock
##   who    the person it is about          what   the deed, place, topic, feeling, quality...
##   to     whom it was done to             not    true when it says the opposite
##   where, when                            key    the evidence it came from, if any
##   src    "" (stated flatly), "saw", "told:<id>", "think" (honest guess), "think_lie"
##   via    with "told": how the teller knew ("saw" or "told"), if they said
## Nothing in the game reads the words of a line. It reads this.

const Data = preload("res://scripts/talk/talk_data.gd")
const Word = preload("res://scripts/word.gd")
const MindData = preload("res://scripts/mind/mind_data.gd")
const Provenance = preload("res://scripts/talk/provenance.gd")

const INNER := ["feels", "likes", "loves", "wants", "will"]   # only the person themselves can be sure

var sim


func _init(world) -> void:
	sim = world


func deed(what: String) -> Dictionary:
	if what.begins_with("act:"):
		var a: Dictionary = MindData.action(what.trim_prefix("act:"))
		var r: Dictionary = a.get("rumour", {})
		return {"id": what, "label": a.get("name", what), "weight": float(r.get("juicy", 0.4)),
			"good": float(r.get("valence", 0.0)) >= 0.0, "act": a.get("id", ""), "secret": a.get("secret", false) or a.get("forbidden", false)}
	var bad := Data.row("bad", what)
	if not bad.is_empty():
		return bad
	var good := Data.row("good", what)
	if not good.is_empty():
		good["good"] = true
	return good


## Does this claim make the person it is about look good (+), bad (-) or neither?
func valence(c: Dictionary) -> float:
	var v := 0.0
	match c.p:
		"did":
			var d := deed(c.what)
			v = float(d.get("weight", 0.3)) * (1.0 if d.get("good", false) else -1.0)
		"is":
			v = 0.35 if Data.row("qualities", c.what).get("good", 0) == 1 else -0.35
		"fact":
			v = float(c.get("val", 0.0))
	return -v if c.get("not", false) else v


func is_secret(c: Dictionary) -> bool:
	return c.p in ["loves", "feels", "wants"] or valence(c) < -0.25


# ---------------------------------------------------------------- what someone could bring up

## How the holder would say they know it: src, and via when they can tell how their teller knew.
func _source_of(b: Dictionary, p) -> Dictionary:
	var h: Dictionary = Provenance.of(sim, b, p)
	if int(h.saw) == p.id:
		return {"src": "saw"}
	if h.chain.is_empty():
		return {"src": "think"}
	var out := {"src": "told:%d" % int(h.chain.back().id)}
	if h.chain.back().said in ["saw", "told"]:
		out.via = h.chain.back().said
	return out


func from_observation(r: Dictionary) -> Dictionary:
	var c := {"who": r.who, "key": Word.observation_key(r), "src": "saw"}
	var off: String = r.get("offence", "")
	if off != "" and not Data.row("bad", off).is_empty():
		c.merge({"p": "did", "what": off})
		var inc: Dictionary = sim.word.incident_by_id(r.get("inc", -1))
		if int(inc.get("victim", -1)) >= 0:
			c.to = inc.victim
	else:
		for g in Data.rows("good"):
			if g.get("seen", []).any(func(s): return str(r.what).begins_with(s)):
				c.merge({"p": "did", "what": g.id})
				break
		if not c.has("p"):
			c.merge({"p": "fact", "text": str(r.line), "val": -0.4 if off != "" else 0.0})
	var days: int = sim.day() - (int(float(r.t) / 1440.0) + 1)
	c.when = "today" if days <= 0 else "yesterday"
	for id in sim.map.rooms:
		if sim.map.room_name(id) == r.get("room", ""):
			c.where = id
	return c


func from_belief(b: Dictionary, p) -> Dictionary:
	if b.has("claim"):
		var known: Dictionary = b.claim.duplicate()
		known.merge(_source_of(b, p), true)
		known.key = b.key
		return known
	var c := {"who": int(b.about), "key": b.key}
	c.merge(_source_of(b, p))
	if str(b.get("action", "")) != "" and not b.has("text"):
		c.merge({"p": "did", "what": "act:" + b.action})
		if int(b.get("partner", -1)) >= 0:
			c.to = int(b.partner)
	else:
		c.merge({"p": "fact", "text": sim.minds.rumour_text(b), "val": float(b.get("valence", 0.0))})
	return c


## Everything this person has seen, heard or worked out about other people, freshest first.
func known(p) -> Array:
	var out := []
	var seen := {}
	for r in sim.word.recent_observations(p):
		if r.who == p.id or not sim.by_id.has(r.who):
			continue
		var c := from_observation(r)
		if not seen.has(c.key):
			seen[c.key] = true
			out.append(c)
	for item_id in p.suspects:
		var thief: int = int(p.suspects[item_id])
		if sim.by_id.has(thief) and thief != p.id:
			out.append({"p": "did", "what": "theft", "who": thief, "to": p.id, "src": "think", "key": "suspect:%s" % str(item_id)})
	var beliefs: Array = p.mind.beliefs.values()
	for i in range(beliefs.size() - 1, -1, -1):
		var b: Dictionary = beliefs[i]
		if seen.has(b.key) or str(b.key).begins_with("story:") or int(b.about) == p.id or not sim.by_id.has(int(b.about)):
			continue
		var c := from_belief(b, p)
		if c.p == "fact" and c.text in ["", "something happened"]:
			continue
		seen[b.key] = true
		out.append(c)
	return out


## Things this person has done, true ones only.
func own_deeds(p, good: bool) -> Array:
	var out := []
	if good:
		for g in Data.rows("good"):
			if _did(p, {"p": "did", "who": p.id, "what": g.id}):
				out.append({"p": "did", "who": p.id, "what": g.id, "src": ""})
	else:
		for i in range(sim.word.incidents.size() - 1, -1, -1):
			var inc: Dictionary = sim.word.incidents[i]
			if inc.culprit == p.id and not Data.row("bad", inc.offence).is_empty() and out.size() < 6:
				var c := {"p": "did", "who": p.id, "what": inc.offence, "src": "", "key": "incident:%d" % inc.id}
				if inc.victim >= 0:
					c.to = inc.victim
				if not out.has(c):
					out.append(c)
	return out


## The plain things anyone could be asked about themselves. Each has the true answer and the false
## one, so a person can say either and the game knows which it was.
func self_facts(p) -> Array:
	var out := []
	var put := func(id: String, yes: String, no: String, truth: bool, val := 0.0) -> void:
		for row in [[yes, truth], [no, not truth]]:
			if row[0] != "":
				out.append({"id": id, "ok": row[1], "c": {"p": "fact", "who": p.id, "key": "me:%d:%s" % [p.id, id], "val": val, "text": row[0]}})
	put.call("health", "{who} {is} well", "{who} {is} not well", not sim.outdoors.medicine.needs_care(p) and p.health() > 0.75 and p.energy > 0.25)
	if p.job != "":
		put.call("work", "{who} finished today’s work", "{who} still have work to do", p.chores_done)
	else:
		put.call("work", "{who} have no work today", "", true)
	put.call("rest", "{who} slept enough", "{who} have not slept enough", p.energy >= 0.4)
	var trouble := _awake(p)
	put.call("awake", trouble if trouble != "" else "nothing keeps {whom} awake", "nothing keeps {whom} awake" if trouble != "" else "the snoring keeps {whom} awake", true)
	put.call("last_night", "{who} slept the whole night", "{who} walked about in the night", not _out_last_night(p))
	put.call("food", "{who} think the food here is good", "{who} think the food here is a punishment", p.mind.affinity_of("food") >= 0.0)
	put.call("faith", "{who} believe in the practices", "{who} only pretend to believe in the practices", p.tv("piety") >= 0.4)
	put.call("hall", "{who} belong to no hall yet" if p.hall == "No hall" else "{who} serve in %s" % p.hall, "", true)
	if str(p.home) != "":
		put.call("home", "{who} come from %s" % p.home, "{who} come from nowhere special", true)
	var best := "stance"
	for k in ["strength", "striking", "footwork", "breathing"]:
		if float(p.skills.get(k, 0.0)) > float(p.skills.get(best, 0.0)):
			best = k
	put.call("training", "{who} {is} strongest in %s" % best, "{who} {is} strong in everything", true)
	if p.mind.ambition.is_empty():
		put.call("wants", "{who} do not know yet what {who} want", "", true)
	put.call("next", "{who} go to finish the work after this" if p.job != "" and not p.chores_done else "{who} have nothing to do after this", "", true)
	return out


## A meeting this person promised to keep quiet about.
func leak(p, li) -> Dictionary:
	var j: Dictionary = sim.conversations.obligations.leaky(p, li)
	return {} if j.is_empty() else {"p": "fact", "who": j.asker, "key": "leak:%d" % j.id, "val": 0.0, "text": "{who} and I arranged " + j.subject}


## The usual story of somebody caught with a stolen thing: the owner said they could.
func leave(p, li) -> Dictionary:
	var inc: Dictionary = sim.conversations.deeds.theft_by(p)
	if inc.is_empty() or inc.victim == li.id or not sim.by_id.has(inc.victim):
		return {}
	return {"p": "fact", "who": p.id, "key": "leave:%d" % inc.id, "val": 0.0,
		"text": "{who} took the %s because %s said {who} can" % [p.carrying.name, sim.by_id[inc.victim].short_name()]}


## Somebody sick whom this person promised to tell the physician about.
func sick_people(p, doc) -> Array:
	return sim.outdoors.care_to_report(p, doc).map(func(id):
		return {"p": "fact", "who": id, "key": "care:%d" % id, "val": 0.0, "text": "{who} {is} sick and need you to look"})


func self_fact(p, id: String) -> Dictionary:
	for f in self_facts(p):
		if f.id == id and f.ok:
			return f.c
	return {}


## What somebody lies awake over, or "" when they sleep well.
func _awake(p) -> String:
	if float(p.mind.emo.get("grief", 0.0)) > 0.3:
		return "grief sits on the end of the bed and keeps {whom} awake"
	if float(p.mind.emo.get("fear", 0.0)) > 0.3:
		return "every small noise at night is a beast to {whom}"
	if p.hunger > 0.6:
		return "an empty stomach keeps {whom} awake"
	if p.mind.crush_id >= 0:
		return "somebody keeps {whom} awake, only by being in the world"
	var r = p.mind.rival()
	if r != null and float(p.rel_to(r.id).grudge) > 0.4:
		return "{who} lie there and argue with somebody who is not in the room"
	if p.tv("ambition") > 0.65:
		return "{who} think about this Season and cannot stop"
	return ""


## Did p sleep in the same room last night, and see whether the other bed was empty?
func shared_room(p, who) -> bool:
	return p != who and p.dorm == who.dorm and not _out_last_night(p)


func _out_last_night(p) -> bool:
	var dawn: float = float(sim.day() - 1) * 1440.0 + 300.0
	return sim.word.incidents.any(func(i): return i.culprit == p.id and float(i.t) > dawn - 420.0 and float(i.t) < dawn)


# ---------------------------------------------------------------- what is true, as one person knows it

func _did(p, c: Dictionary) -> bool:
	var d := deed(c.what)
	if d.has("offence"):
		if str(c.get("key", "")).begins_with("incident:"):
			var inc: Dictionary = sim.word.incident_by_id(int(c.key.get_slice(":", 1)))
			return not inc.is_empty() and inc.culprit == p.id and inc.offence == d.offence and not inc.get("false", false)
		return sim.word.incidents.any(func(i): return i.culprit == p.id and i.offence == d.offence \
			and not i.get("false", false) and (int(c.get("to", -1)) < 0 or i.victim == c.to))
	if d.has("act"):
		return p.mind.action_op.has(d.act)
	var book = sim.conversations
	match c.what:
		"lied": return book.lies_by(p.id, int(c.get("to", -1))) > 0
		"broke_word", "kept_word":
			var want: Array = ["kept"] if c.what == "kept_word" else ["broken", "betrayed"]
			return book.obligations.jobs.values().any(func(j): return j.helper == p.id and j.state in want)
		"chores": return p.chores_done
		"trained": return book.history.entries.get(p.id, []).any(func(m): return m.kind == "practice") or p.activity == "train"
		"prayed": return p.prayed_minutes > 0.0
		"served": return sim.word.public_deeds_seen.values().any(func(list): return list.any(func(r): return r.who == p.id and not str(r.what).begins_with("finishes ")))
		"won_fight": return p.memories.any(func(m): return str(m.text).to_lower().contains("won a duel"))
	return false


func _saw(p, c: Dictionary) -> bool:
	for r in sim.word.recent_observations(p):
		if r.who != c.who:
			continue
		var seen := from_observation(r)
		if c.has("key") and str(c.key) == str(seen.key):
			return _agrees(c, seen)
		if seen.p != c.p or seen.get("what", "") != c.get("what", ""):
			continue
		if _agrees(c, seen):
			return true
	if str(c.get("what", "")).begins_with("act:"):
		return p.mind.beliefs.values().any(func(b): return int(b.about) == c.who and "act:" + str(b.get("action", "")) == c.what and str(b.get("source", "")) == "saw it")
	return false


## Same deed, but do the place, day and victim that were claimed fit what was seen?
func _agrees(c: Dictionary, seen: Dictionary) -> bool:
	if c.p != seen.p or c.get("what", "") != seen.get("what", ""):
		return false
	for part in ["where", "to"]:
		if c.has(part) and seen.has(part) and c[part] != seen[part]:
			return false
	if c.has("when") and seen.has("when"):
		return (Data.row("when", c.when).get("days", 0) == 0) == (seen.when == "today")
	return true


## The belief behind a claim, or the belief in its opposite.
func held(p, c: Dictionary, opposite := false) -> Dictionary:
	for b in p.mind.beliefs.values():
		if int(b.about) == c.who:
			var k := from_belief(b, p)
			if k.p == c.p and k.get("what", k.get("text", "")) == c.get("what", c.get("text", "")) \
					and (k.get("not", false) == c.get("not", false)) != opposite:
				return b
	return {}


func _heard(p, c: Dictionary, from := -1) -> bool:
	return p.mind.beliefs.values().any(func(b):
		if int(b.about) != c.who:
			return false
		var k := from_belief(b, p)
		return (from < 0 or k.src == "told:%d" % from) and k.p == c.p and k.get("what", k.get("text", "")) == c.get("what", c.get("text", "")) \
			and k.get("not", false) == c.get("not", false))


func _about_self(p, c: Dictionary) -> float:
	var yes := false
	match c.p:
		"did": yes = _did(p, c)
		"at": yes = sim.map.room_at(p.tile) == c.what if c.get("when", "now") == "now" else false
		"has": yes = holds(p, c.what)
		"likes": yes = (not c.get("not", false) if sim.conversations.opinions.decides(p) else p.mind.loves(str(c.what))) if c.what is String else float(p.rel_to(c.what).affection) > 0.15
		"feels": yes = _feels(p, c.what)
		"is":
			var q := Data.row("qualities", c.what)
			yes = p.tv(q.trait) >= 0.58 if q.high == 1 else p.tv(q.trait) <= 0.42
		"wants": yes = not p.mind.ambition.is_empty()
		"loves": yes = p.mind.crush_id == int(c.get("to", -1))
		"will", "answer", "clue": return 0.0
		"fact":
			if str(c.get("key", "")).begins_with("me:"):
				return 1.0 if self_facts(p).any(func(f): return f.ok and f.c.text == c.text) else -1.0
			for d in sim.cast:   # a story about them: they know whether it happened
				var b: Dictionary = d.mind.beliefs.get(str(c.get("key", "")), {})
				if not b.is_empty():
					yes = b.get("truth", false)
					break
	return 1.0 if yes else -1.0


func _feels(p, id: String) -> bool:
	match id:
		"tired": return p.energy < 0.4
		"lonely": return float(p.mind.needs.get("social", 0.0)) > 0.55
		"shy": return p.tv("sociability") < 0.45
		"in_love": return p.mind.crush_id >= 0
	return float(p.mind.emo.get(Data.row("feelings", id).emo, 0.0)) > 0.12


func holds(p, what: String) -> bool:
	for it in p.items:
		if it.name == what and it.location in ["chest", "worn", "pouch"]:
			return true
	if p.carrying != null and p.carrying.name == what:
		return true
	var hand = sim.gear.hand_of(p)
	return hand != null and hand.name == what


func in_sight(a, b) -> bool:
	return a in sim.cast and b in sim.cast and not a.asleep and a.tile.distance_to(b.tile) <= 7.0 and sim.map.in_view(a.tile, b.tile)


## How sure p is of a claim: 1 they know it, 0.6 they believe it, 0 no idea, -0.6 and -1 the reverse.
func knows(p, c: Dictionary) -> float:
	var plain := c.duplicate()
	plain.erase("not")
	var v := _knows(p, plain)
	return -v if c.get("not", false) else v


func _knows(p, c: Dictionary) -> float:
	if c.p in ["stock", "answer", "clue"]:
		return 0.0
	if str(c.get("key", "")).begins_with("errand:"):
		return sim.conversations.errands.truth(p, c)
	if str(c.get("key", "")).begins_with("care:"):
		return 1.0 if sim.outdoors.social_care.get(int(c.who), {}).get("speaker", -1) == p.id else 0.0
	if str(c.get("key", "")).begins_with("leave:"):
		var inc: Dictionary = sim.word.incident_by_id(int(str(c.key).get_slice(":", 1)))
		return -1.0 if p.id in [inc.get("culprit", -1), inc.get("victim", -1)] else 0.0
	if str(c.get("key", "")).begins_with("leak:"):
		var j: Dictionary = sim.conversations.obligations.jobs.get(int(str(c.key).get_slice(":", 1)), {})
		return 1.0 if p.id in [j.get("asker", -1), j.get("helper", -1)] else 0.0
	var who = sim.by_id.get(int(c.get("who", -1)))
	if who == null:
		return 0.0
	if who == p:
		return _about_self(p, c)
	if str(c.get("key", "")) == "me:%d:last_night" % who.id and shared_room(p, who):
		return _about_self(who, c)   # the bed beside theirs was full or empty
	match c.p:
		"did", "fact":
			if _saw(p, c):
				return 1.0
			if int(c.get("to", -1)) == p.id and Data.row("bad", str(c.get("what", ""))).get("victim", false) \
					and not c.what in ["theft", "lied"] and not _did(who, c):
				return -1.0   # you would have noticed being beaten
			if c.has("where") and _elsewhere(p, c):
				return -1.0
			if _heard(p, c):
				return 0.6
			var flat := c.duplicate()
			flat["not"] = true
			return -0.6 if _heard(p, flat) else 0.0
		"at":
			if c.get("when", "now") == "now" and in_sight(p, who):
				return 1.0 if sim.map.room_at(who.tile) == c.what else -1.0
		"has":
			if in_sight(p, who):
				var hand = sim.gear.hand_of(who)
				if hand != null and hand.name == c.what:
					return 1.0
		"likes":
			if c.what is String and c.what in p.mind.interests_known_about(who.id):
				return 1.0
		"feels":
			if in_sight(p, who) and who.mind.dominant_emotion(0.4) == Data.row("feelings", c.what).emo and Data.row("feelings", c.what).emo != "":
				return 1.0
		"is":
			var r: Dictionary = p.rel_to(who.id)
			var warm: float = float(r.affection) - float(r.grudge)
			if absf(warm) > 0.12 or p.mind.interests_known_about(who.id).size() > 0:
				var q := Data.row("qualities", c.what)
				var t: float = who.tv(q.trait) if q.high == 1 else 1.0 - who.tv(q.trait)
				t += warm * (0.25 if q.good == 1 else -0.25)   # you see friends kindly
				return 0.6 if t > 0.55 else (-0.6 if t < 0.4 else 0.0)
	if _heard(p, c):
		return 0.6
	return 0.0


func _elsewhere(p, c: Dictionary) -> bool:
	return sim.word.recent_observations(p).any(func(r):
		if r.who != c.who:
			return false
		var seen := from_observation(r)
		return seen.p == c.p and seen.get("what", "") == c.get("what", "") and seen.has("where") and seen.where != c.where)


## A claim is a lie when the speaker knows it is false, or says it as known without knowing it.
## What someone feels, wants or means to do is theirs to say: "mean" decides, for them.
func is_lie(p, c: Dictionary, mean := true) -> bool:
	if c.p in ["stock", "answer", "clue"]:
		return false
	if c.who == p.id and c.p in INNER:
		return not mean
	var sure := knows(p, c)
	if str(c.get("key", "")).begins_with("errand:"):
		return sure < 1.0
	var src: String = c.get("src", "")
	if src == "think_lie":
		return true
	if src == "think":
		return sure <= -0.6
	if src == "saw":
		return c.who != p.id and not _saw(p, c) and not (c.p in ["at", "has", "feels"] and sure >= 1.0)
	if src.begins_with("told:"):
		return not _heard(p, c, int(src.get_slice(":", 1)))
	return sure < 0.6


# ---------------------------------------------------------------- holding a belief

func belief_key(c: Dictionary) -> String:
	if c.has("key") and not str(c.key).begins_with("suspect:"):
		return str(c.key) + (":not" if c.get("not", false) else "")
	return "talk:%s:%s:%s:%s%s" % [c.p, c.who, str(c.get("what", c.get("text", ""))), c.get("to", -1), ":not" if c.get("not", false) else ""]


func believe(p, teller, c: Dictionary, lie: bool, secret := false, sure := 0.7) -> Dictionary:
	var k := belief_key(c)
	var bare := c.duplicate()
	for part in ["src", "via", "key"]:
		bare.erase(part)
	var b := {"key": k, "kind": "rumour", "about": c.who, "partner": int(c.get("to", -1)),
		"action": str(c.get("what", "")).trim_prefix("act:") if str(c.get("what", "")).begins_with("act:") else "",
		"level": 0, "truth": not lie, "secret": is_secret(c), "juicy": clampf(absf(valence(c)) + (0.5 if c.p == "loves" else 0.2), 0.1, 1.0),
		"valence": valence(c), "source": "heard from " + teller.short_name(), "source_id": teller.id, "day": sim.day(),
		"claim": bare, "text": sim.conversations.words.clause(bare, null, null, "{who}"),
		"how": Provenance.told(sim, teller, c, sure, secret) if teller != p else Provenance._blank(sure)}
	if secret:
		b.confided = true
	p.mind.beliefs[k] = b
	teller.mind.told.get_or_add(k, {})[p.id] = true
	if c.p == "likes" and c.what is String and not c.get("not", false):
		p.mind.learn_interest(c.who, c.what)
	return b


func forget(p, c: Dictionary) -> void:
	for k in p.mind.beliefs.keys():
		var b: Dictionary = p.mind.beliefs[k]
		if int(b.about) == c.who:
			var old := from_belief(b, p)
			if old.p == c.p and old.get("what", "") == c.get("what", "") and old.get("not", false) != c.get("not", false):
				p.mind.beliefs.erase(k)
