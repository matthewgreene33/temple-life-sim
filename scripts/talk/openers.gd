extends RefCounted
## Why a computer character starts talking. Unfinished business first, then what is on their mind,
## then small talk that fits who they are. Every opener is a line the player could have built.

const Learning = preload("res://scripts/kungfu/learning.gd")
const Data = preload("res://scripts/talk/talk_data.gd")

var sim
var last := {}        # speaker -> listener -> intent of their last opener, so they vary
var spoke_day := {}   # speaker -> listener -> day they last greeted
var hearts := {}      # speaker -> listener -> day they last spoke of love, so a no is left alone for a while


func _init(world) -> void:
	sim = world


func _c():
	return sim.conversations


func _rel(a, b) -> Dictionary:
	return a.rel_to(b.id)


static func one(idea: Dictionary, tone := 0, volume := 1) -> Dictionary:
	return {"ideas": [idea], "tone": tone, "volume": volume, "all": false}


## Finds the first line that makes sense and can really be said. {} when there is nothing.
func line_for(a, b, s: Dictionary) -> Dictionary:
	var night := _night()
	var warm: float = float(_rel(a, b).affection) - float(_rel(a, b).grudge)
	for list in [business(a, b), private_matters(a, b), idle(a, b)]:
		for l in list:
			if night and not l.is_empty() and not _whispered(l, warm):
				continue   # it can wait until the Bell
			if _fine(l, a, b, s):
				return _greet(l, a, b) if s.log.is_empty() else l
	if not s.log.is_empty():
		return {}
	var plain := one({"i": "greet", "warmth": _c().answers.warmth(a, b)})
	return plain if _fine(plain, a, b, s) else {}


## After the last bell and before the first, when most people sleep.
func _night() -> bool:
	var m: float = sim.minute_of_day()
	return m >= 1290.0 or m < 270.0


## Can anybody else hear them talk quietly?
func _alone(a, b) -> bool:
	return not sim.cast.any(func(o): return o != a and o != b and _c().hearing.can_hear(o, a, 1))


func _fine(l: Dictionary, a, b, s: Dictionary) -> bool:
	if l.is_empty() or l.ideas.any(func(d): return _raised(d, s)):
		return false
	return _c().pieces.problem(l, a, b, func(re): return _c().target_of(s, re)) == ""


## Already talked about today, by either of them.
func _raised(d: Dictionary, s: Dictionary) -> bool:
	for rec in s.log:
		for o in rec.line.ideas:
			if o.i == d.i and (not d.i in ["ask", "inform", "request", "chat", "would"] or _core(o) == _core(d)):
				return true
			if d.i == "ask" and d.topic.get("on", "") in ["person", "temple"] and d.topic.get("ask", "") == o.get("topic", {}).get("ask", "-"):
				return true
	return false


## What an idea is about, without how it is joined or answered.
static func _core(d: Dictionary) -> String:
	return str(d.get("topic", d.get("claim", d.get("act", [d.get("subject"), d.get("think"), d.get("suppose")]))))


func _greet(l: Dictionary, a, b) -> Dictionary:
	last.get_or_add(a.id, {})[b.id] = l.ideas[0].i
	if l.ideas[0].i == "declare":
		hearts.get_or_add(a.id, {})[b.id] = sim.day()
	var fresh: bool = spoke_day.get(a.id, {}).get(b.id, 0) != sim.day()
	spoke_day.get_or_add(a.id, {})[b.id] = sim.day()
	if fresh and _c().rng.randf() < 0.7 and l.ideas.size() < 3 and a.tv("sociability") > 0.55 and l.ideas[0].i in ["ask", "request", "invite", "inform", "bargain", "story", "advice"]:
		l.ideas.push_front({"i": "greet", "warmth": _c().answers.warmth(a, b)})
		if not l.ideas[1].has("join"):
			l.ideas[1].join = "and"
	if a.mind and l.tone == 0:
		l.tone = _c().answers.manner(a, b)
	return l


# ---------------------------------------------------------------- unfinished business

func urgent(a, b) -> bool:
	return not business(a, b).is_empty()


func business(a, b) -> Array:
	var out := []
	var c = _c()
	out.append_array(c.afterwards.lines(a, b))
	var j: Dictionary = c.errands.carrying(a, b)
	if not j.is_empty():
		out.append(c.errands.delivery(j, a, b))
	j = c.errands.to_report(a, b)
	if not j.is_empty():
		out.append(one({"i": "inform", "claim": c.errands.answer_claim(j, j.answer == "yes")}))
	for k in c.facts.sick_people(a, b):
		out.append(one({"i": "inform", "claim": k}))
	for p in c.deeds.pledges:
		if p.state == "open" and p.who == a.id and int(p.act.get("who", -1)) == b.id and p.sincere:
			match p.act.a:
				"sorry", "peace": out.append(one({"i": "apologize", "wrong": _wrong("apologize", a, b)}))
		elif p.state == "open" and p.who == a.id and p.act.a == "report" and sim.word.is_authority(b) and p.sincere:
			for k in c.facts.known(a):
				if k.who == int(p.act.who) and c.facts.valence(k) < 0.0 and k.p == "did":
					out.append(one({"i": "inform", "claim": k}))
					break
	out.append_array(_callbacks(a, b))
	return out


## What this is really about. Somebody who only carries a grudge names nothing they did not see or hear of.
func _wrong(intent: String, a, b) -> Dictionary:
	var rows: Array = _c().pieces.grievances(intent, a, b)
	return rows.front()[1] if not rows.is_empty() else {"f": "nothing"}


func _callbacks(a, b) -> Array:
	var out := []
	var c = _c()
	var t = c.threads
	if t._missed_by(a, b) >= 0 and a.tv("kindness") >= 0.45:
		var w: Dictionary = {"f": "nothing"}
		for r in c.pieces._wrongs("apologize", a, b):
			if r[1].get("kind", "") == "missed":
				w = r[1]
				break
		out.append(one({"i": "apologize", "wrong": w}, 1))
	for row in t._follow_options(b, a):
		if row[0] == "thread:return":
			out.append(one({"i": "share", "feeling": "proud" if t.returns[a.id].state in ["success", "costly"] else "sad", "about": {"k": "escort", "text": t.road_words(a, b)}}))
	var m: Dictionary = c.history.recent(a, b)
	if not m.is_empty() and sim.total_minutes - float(m.at) >= 30.0:
		var intent: String = "blame" if m.kind in c.pieces.DARK else ("praise" if m.kind == "practice" else "thank")
		var slot: String = "wrong" if intent == "blame" else "for"
		var rows: Array = c.pieces._wrongs("blame", a, b) if intent == "blame" else c.pieces._merits({"i": intent}, a, b)
		for r in rows:
			if r[1].get("id", -1) == m.id:
				out.append(one({"i": intent, slot: r[1]}))
				break
	for row in t._follow_options(a, b):
		if str(row[0]).begins_with("thread:check:"):
			var ask: String = {"check_in": "health", "duty": "work", "training": "training", "rest": "rest", "meal": "health", "plans": "wants"}[str(row[0]).get_slice(":", 2)]
			out.append(one({"i": "ask", "topic": {"on": "person", "who": b.id, "ask": ask}}, 1))
	return out


# ---------------------------------------------------------------- what they want

func private_matters(a, b) -> Array:
	var out := []
	var c = _c()
	var r := _rel(a, b)
	var warm: float = float(r.affection) - float(r.grudge)
	var today: int = sim.day()
	var leak: Dictionary = c.facts.leak(a, b)
	if not leak.is_empty() and a.tv("loyalty") < 0.25 and a.tv("honesty") < 0.35:
		out.append(one({"i": "inform", "secret": true, "claim": leak}, 0, 0 if c._distance(a, b) <= 1 else 1))
	# Work they cannot finish alone, or a favour they are owed.
	if a.job == "dust" and not a.chores_done and a.duty_room != "" and not c.obligations.jobs.values().any(func(k): return k.asker == a.id and k.state == "active" and k.kind == "dust") \
			and c.obligations.called_today.get(Vector2i(a.id, a.id), -1) != today:
		var owed: int = c.obligations.owed(b, a)
		var act := {"a": "dust", "room": a.duty_room}
		if (owed > 0 or a.energy < 0.35) and c.deeds.can(b, a, act):
			c.obligations.called_today[Vector2i(a.id, a.id)] = today
			out.append(one({"i": "request", "act": act, "reason": "owe"} if owed > 0 else {"i": "request", "act": act, "reason": "need", "give": {"a": "favor"}}))
	if not c.obligations.shared(a, b).is_empty() and a.tv("sociability") < 0.5 and c.deeds.can(b, a, {"a": "secret"}) and c.obligations.called_today.get(Vector2i(a.id, b.id), -1) != today:
		c.obligations.called_today[Vector2i(a.id, b.id)] = today
		out.append(one({"i": "request", "act": {"a": "secret"}, "reason": "shy"}))
	# Matters of the heart: bold ones speak, shy ones send a friend.
	var crush = a.mind.crush()
	if crush != null and c.pieces.grown(a, crush) and _once(a, "heart:%d" % b.id):
		var bold: float = a.tv("courage") * 0.6 + a.tv("sociability") * 0.4
		if crush == b and warm > 0.0:
			if warm > 0.35 and bold > 0.55 and not _night() and _alone(a, b) and today - int(hearts.get(a.id, {}).get(b.id, -9)) >= 4:
				out.append(one({"i": "declare", "how": ["plain", "poem", "hint"][posmod(a.id, 3)]}, 1, 0 if c._distance(a, b) <= 1 else 1))
			elif bold > 0.4:
				out.append(one({"i": "invite", "outing": {"a": "dinner"}, "because": "love"}, 1))
				out.append(one({"i": "flirt", "admire": c.answers.token("look", a, b, {}, {"log": []})}, 1))
		elif crush != b and bold < 0.55 and warm > 0.2 and c.pieces.grown(a, b) and c.errands.can_dine(a, crush) and not c.errands.jobs.any(func(e): return e.asker == a.id and e.state in ["carrying", "delivered"]):
			var ask := {"i": "request", "act": {"a": "carry", "who": crush.id, "msg": {"i": "invite", "outing": {"a": "dinner"}}}, "because": "shy"}
			if a.tv("pride") > 0.5:
				out.append(one(ask, 0, 0 if c._distance(a, b) <= 1 else 1))
			else:
				out.append({"ideas": [ask, {"i": "inform", "join": "because", "secret": true, "claim": {"p": "loves", "who": a.id, "to": crush.id}}], "tone": 0, "volume": 0 if c._distance(a, b) <= 1 else 1, "all": false})
	# Accounts to settle.
	if float(r.grudge) > 0.25 and _once(a, "sore:%d" % b.id):
		if c.answers.flaw(b) != "" and a.tv("temper") > 0.6 and a.tv("kindness") < 0.5:
			out.append(one({"i": "insult" if a.tv("temper") > 0.75 else "mock", "name": c.answers.insult(b)} if a.tv("temper") > 0.75 else {"i": "mock", "flaw": c.answers.flaw(b)}, 2))
		elif a.tv("honesty") > 0.5:
			out.append(one({"i": "blame", "wrong": _wrong("blame", a, b)}, 2))
		else:
			out.append(one({"i": "blame", "wrong": _wrong("blame", a, b)}))
	# Something they saw this person do.
	for k in c.facts.known(a):
		if k.who == b.id and k.p == "did" and c.facts.valence(k) < -0.25 and str(k.src) == "saw" and not c.information.sealed(a, str(k.key)) and _once(a, "face:" + str(k.key)):
			if a.tv("honesty") > 0.55 and a.tv("courage") > 0.45:
				out.append(one({"i": "accuse", "claim": k, "proof": {"k": "saw"}}))
			break
	# Something to do together, for somebody or against them.
	out.append(c.ventures.idea(a, b))
	# News as merchandise.
	if a.tv("greed") > 0.7 and warm > -0.2 and b.coins > 0 and _once(a, "sell:%d" % b.id):
		for k in c.facts.known(a):
			if k.who != b.id and c.facts.valence(k) != 0.0 and not c.information.sealed(a, str(k.key)) and not k.who == a.id and c.facts.knows(b, k) == 0.0:
				out.append(one({"i": "bargain", "give": {"a": "tell", "who": k.who}, "get": {"a": "coin", "n": 1}}))
				break
	return out


## True once a day per subject, so nobody repeats the same approach.
func _once(a, what: String) -> bool:
	return hash([a.id, sim.day(), what, "today"]) % 3 != 0 or a.tv("sociability") > 0.7


# ---------------------------------------------------------------- what is on their mind

func idle(a, b) -> Array:
	var c = _c()
	var r := _rel(a, b)
	var warm: float = float(r.affection) - float(r.grudge)
	var night := _night()
	var bag := []    # [weight, line]
	var put := func(w: float, l: Dictionary) -> void:
		if w > 0.0 and not l.is_empty() and (not night or _whispered(l, warm)):
			bag.append([w * (0.25 if last.get(a.id, {}).get(b.id, "") == l.ideas[0].i else 1.0), l])
	if night:
		put.call(1.2 * a.tv("curiosity") + 0.5, one({"i": "ask", "topic": {"on": "person", "who": b.id, "ask": "awake"}}))
	# Company that both would enjoy.
	if c.threads.can_invite(a, b) and a.tv("sociability") >= 0.5 and warm >= 0.1:
		var times: Array = c.threads.open_times(a, b)
		var shared: Array = a.mind.shared_interests_with(b.id)
		if not times.is_empty() and not shared.is_empty():
			put.call(0.6, one({"i": "invite", "outing": {"a": "together", "topic": shared.front(), "at": int(times.front())}}, 1))
	if a.tv("diligence") > 0.6 and warm > 0.05 and not c.threads._has_plan(a.id, b.id):
		var times: Array = c.threads.open_times(a, b, true)
		if not times.is_empty():
			put.call(0.35, one({"i": "invite", "outing": {"a": "train", "at": int(times.front())}}))
	if warm > 0.2 and c.errands.can_dine(a, b):
		put.call(0.3 * a.tv("sociability"), one({"i": "invite", "outing": {"a": "dinner"}}, 1))
	# How the other one looks.
	var state: String = b.mind.dominant_emotion(0.4)
	for f in Data.rows("feelings"):
		if f.emo == state and state != "" and f.good == 0:
			put.call(0.9 * a.tv("kindness"), one({"i": "comfort" if state == "grief" or warm > 0.3 else "encourage", "trouble": {"k": "feeling", "what": f.id}}, 1))
	# How they are themselves.
	var own: String = c.answers.feeling(a)
	if own != "" and own != "in_love" and warm > 0.05:
		put.call(0.45, one({"i": "share", "feeling": own}))
		if Data.row("feelings", own).good == 0 and warm > 0.2:
			put.call(0.25, one({"i": "advice", "problem": {"k": "feeling", "what": own}}))
	var rival = a.mind.rival()
	if rival != null and rival != b and warm > 0.0:
		put.call(0.35 * (1.0 - a.tv("kindness")), one({"i": "complain", "about": {"k": "person", "who": rival.id}}))
	if a.tv("diligence") < 0.45:
		put.call(0.25, one({"i": "complain", "about": {"k": "other", "what": ["work", "food", "rest"][posmod(hash([a.id, sim.day()]), 3)]}}))
	# What they know.
	if a.tv("sociability") > 0.45:
		var news: Dictionary = c.answers.answer(a, b, {"i": "ask", "topic": {"on": "temple", "ask": "news"}}, {"log": []})
		if news.get("i", "") == "inform":
			put.call(0.55 + 0.4 * a.tv("sociability"), one(news, 0, 0 if news.get("secret", false) and c._distance(a, b) <= 1 else 1))
	var memories: Array = c.pieces._memories(a)
	memories = memories.filter(func(m): return not b.mind.beliefs.has(c.hearing.story_key(a, m[1].text)))   # not the same tale twice
	if not memories.is_empty():
		var tale := {"i": "story", "memory": memories[c.rng.randi_range(0, memories.size() - 1)][1]}
		if a.tv("imagination") > 0.55 and a.tv("honesty") < 0.6:
			tale.embroider = c.play._embellishment(a, b, c.rng)
		put.call(0.25 * a.tv("sociability") + 0.2 * a.tv("imagination"), one(tale))
	if a.tv("imagination") > 0.5 and a.tv("humour") > 0.4:
		put.call(0.35 * a.tv("imagination"), one({"i": "story", "memory": c.play.new_story(a, b, c.rng)}))
	var heard: Dictionary = c.play.retell(a, b, c.rng)
	if not heard.is_empty():
		put.call(0.7 * a.tv("sociability"), one(heard))
	for row in c.opinions.openers(a, b, c.rng):
		if warm > -0.1:
			put.call(row[0], {"ideas": row[1], "tone": 0, "volume": 1, "all": false})
	# Play.
	put.call(0.7 * maxf(0.0, a.tv("humour") - 0.3), one({"i": "joke", "target": {"k": "food"} if posmod(a.id + sim.day(), 2) == 0 else {"k": "person", "who": a.id}}))
	put.call(0.4 * maxf(0.0, a.tv("imagination") - 0.4), one({"i": "riddle", "riddle": c.play.new_riddle(a, b, c.rng) if c.rng.randf() < 0.6 else Data.rows("riddles")[posmod(hash([a.id, sim.day()]), Data.rows("riddles").size())].id}))
	if warm > 0.15:
		put.call(0.6 * maxf(0.0, a.tv("humour") - 0.35), one({"i": "tease", "flaw": c.answers.flaw(b)}, 1))
	if a.coins > 0 and b.coins > 0:
		put.call(0.5 * maxf(0.0, a.tv("greed") - 0.5), one({"i": "bet", "wager": Data.rows("wagers")[posmod(hash([a.id, sim.day()]), 4)].id, "stakes": "coin1"}))
	# Standing.
	var good: Array = c.facts.own_deeds(a, true)
	if not good.is_empty():
		put.call(0.6 * maxf(0.0, a.tv("pride") - 0.45), one({"i": "boast", "mine": good.front()}))
	for k in c.facts.known(a):
		if k.who == b.id and c.facts.valence(k) > 0.0:
			put.call(0.5 * a.tv("kindness"), one({"i": "praise", "for": {"f": "claim", "claim": c.pieces._bare(k)}}))
			break
	if a.tv("courage") > 0.6 and a.tv("temper") > 0.55 and b.health() > 0.7 and a.health() > 0.7:
		put.call(0.2, one({"i": "challenge", "contest": "spar", "stakes": "none"}))
	for k in ["stance", "strength", "striking", "footwork", "breathing"]:
		if float(a.skills.get(k, 0.0)) - float(b.skills.get(k, 0.0)) > 0.25 and warm > 0.0:
			put.call(0.25 * a.tv("kindness"), one({"i": "teach", "skill": k}))
			break
	# Kung fu: wanting what somebody else can do, and passing on what you can.
	if a.tv("diligence") + a.tv("ambition") > 1.0 and warm > -0.1:
		var wish: Array = Learning.heard_of(sim, b, a)
		if not wish.is_empty():
			# A stranger asks for something small. A friend asks for the good one.
			for f in wish:
				if a.kungfu_half.has(f.id):
					wish = [f]        # finish what you started
			var act := {"a": "form", "id": wish.front().id if warm > 0.4 else wish.back().id}
			var ask := {"i": "request", "act": act}
			if warm < 0.25 and a.coins > 1:
				ask = {"i": "bargain", "give": {"a": "coin", "n": 2}, "get": act}
			put.call((0.8 if a.kungfu_half.has(act.id) else 0.35) * (a.tv("diligence") + a.tv("ambition")), one(ask))
	if warm > 0.3 and a.tv("kindness") > 0.5:
		var gift: Dictionary = Learning.meant(sim, a, b, "")
		if not gift.is_empty() and Learning.price(sim, a, b, gift) < 0.3:
			put.call(0.35 * a.tv("kindness"), one({"i": "offer", "give": {"a": "form", "id": gift.id}}))
	if a.tv("loyalty") > 0.7 and a.tv("courage") > 0.6:
		put.call(0.1, one({"i": "rally", "cause": {"id": "for_work" if a.job != "" else "for_temple"}}, 1, 2))
	# Simple curiosity.
	for ask in ["health", "likes", "work", "home", "wants", "training"]:
		if ask == "likes" and not a.mind.interests_known_about(b.id).is_empty():
			continue
		put.call(0.10 + 0.10 * a.tv("curiosity"), one({"i": "ask", "topic": {"on": "person", "who": b.id, "ask": ask}}))
	put.call(0.2 * a.tv("curiosity"), one({"i": "ask", "topic": {"on": "temple", "ask": "news"}}))
	var out := []
	while not bag.is_empty() and out.size() < 5:
		var total := 0.0
		for e in bag:
			total += e[0]
		var roll: float = c.rng.randf() * total
		for e in bag:
			roll -= e[0]
			if roll <= 0.0 or e == bag.back():
				out.append(e[1])
				bag.erase(e)
				break
	return out


## What people say to each other when the lamps are out: little, and only friends open up.
func _whispered(l: Dictionary, warm: float) -> bool:
	match str(l.ideas[0].i):
		"ask": return l.ideas[0].topic.get("ask", "") in ["awake", "rest", "health"]
		"share", "comfort", "encourage", "advice": return warm > 0.35
	return l.ideas.any(func(d): return d.has("behalf") or str(d.get("claim", {}).get("key", "")).get_slice(":", 0) in ["care", "errand"])


# ---------------------------------------------------------------- special meetings

func _incident_claim(inc: Dictionary, seen := true) -> Dictionary:
	var c := {"p": "did", "who": inc.culprit, "what": inc.offence, "key": "incident:%d" % inc.id}
	if inc.victim >= 0:
		c.to = inc.victim
	if seen:
		c.src = "saw"
	return c


## A theft was seen. The witness accuses, or the thief comes to buy silence.
func theft(who, player, inc: Dictionary, w) -> Dictionary:
	var c := _incident_claim(inc)
	if who == w:
		return one({"i": "accuse", "claim": c, "proof": {"k": "saw"}}, 2 if who.tv("temper") > 0.6 else 0)
	var quiet := {"a": "quiet", "key": c.key}
	if who.coins > 0 and who.tv("greed") < 0.6:
		return one({"i": "bargain", "give": {"a": "coin", "n": 1}, "get": quiet})
	if _c().obligations.owed(who, player) == 0 and who.tv("pride") > 0.35:
		return one({"i": "bargain", "give": {"a": "favor"}, "get": quiet})
	return one({"i": "plead", "act": quiet, "reason": "afraid"})


## Pay me, or everybody hears it.
func demand(a, b) -> Dictionary:
	for k in _c().facts.known(a):
		if k.who == b.id and _c().facts.is_secret(k) and not _c().information.sealed(a, str(k.key)):
			return one({"i": "threaten", "act": {"a": "coin", "n": 1}, "harm": {"h": "claim", "claim": _c().pieces._bare(k)}}, 0, 0 if _c()._distance(a, b) <= 1 else 1)
	return {}


## What people say when they finally sit down to the dinner somebody arranged.
func table(a, b, plan: Dictionary) -> Dictionary:
	for d in plan.told.get("ideas", []):
		if d.i == "inform" and d.claim.get("who", -1) == b.id and sim.by_id.has(plan.by):
			var c: Dictionary = d.claim.duplicate()
			c.src = "told:%d" % plan.by
			c.made = true
			return one({"i": "check", "claim": c}, 1)
	return one({"i": "ask", "topic": {"on": "person", "who": b.id, "ask": "health"}}, 1)
