extends RefCounted
## How a computer character answers: what is hanging, then stance, then content they really know
## (or a lie made from it). Every answer is a line built from the same pieces the player has.

const Data = preload("res://scripts/talk/talk_data.gd")
const Join = {"push": "but", "refuse": "but", "help": "and", "dodge": "and"}

var sim


func _init(world) -> void:
	sim = world


func _c():
	return sim.conversations


func rank(d) -> int:
	if sim.word.is_authority(d):
		return 3
	return 2 if d.role in ["prior", "elder", "incense", "physician", "cook"] else (1 if d.role in ["inner", "senior"] else 0)


# ---------------------------------------------------------------- willingness

## Would this person do it, all things considered? Above 0.12 is a yes in their heart.
func willing(p, asker, act: Dictionary, idea := {}, ctx := {}, s := {}) -> float:
	var r: Dictionary = p.rel_to(asker.id)
	var v: float = 0.2 + float(r.affection) * 0.55 - float(r.grudge) * 0.9 + float(r.respect) * 0.15 + 0.3 * p.tv("kindness")
	v -= _c().deeds.cost(p, asker, act)
	if idea.has("give"):
		v += _c().deeds.worth(p, asker, idea.give)
	match str(idea.get("i", "")):
		"plead": v += 0.25 * p.tv("kindness") + (0.08 if idea.has("cost") else 0.0)
		"order": v += (0.45 if rank(asker) > rank(p) else -0.25 * p.tv("pride")) + (0.1 if idea.has("penalty") else 0.0)
		"threaten": v += maxf(0.0, float(ctx.get("scare", 0.0)) - 0.35) * 2.0 - 0.15 * p.tv("pride")
	if idea.has("reason"):
		var row := Data.row("reasons", idea.reason)
		match str(row.moves):
			"affection": v += float(r.affection) * 0.4
			"": v += 0.0
			_: v += 0.18 * p.tv(row.moves)
		if idea.reason == "owe":
			v += 0.6 if _c().obligations.owed(p, asker) > 0 else -0.15
	v += float(ctx.get("warm", 0.0)) - (0.3 if ctx.get("seen_through", false) else 0.0)
	v += [0.03, 0.06, -0.08 * p.tv("pride")][int(ctx.get("tone", 0))]
	v -= 0.12 * int(s.get("no", {}).get(p.id, 0))
	if _c().deeds.limits.get(asker.id, {}).get(p.id, "") == "ask":
		v -= 0.2
	return v


## Which side somebody takes in a rally, a plot or a vote.
func side(p, asker, idea: Dictionary) -> Dictionary:
	var v: float = 0.15 + float(p.rel_to(asker.id).affection) * 0.4 - float(p.rel_to(asker.id).grudge) * 0.5
	var t: Dictionary = idea.get("cause", idea.get("plan", idea.get("motion", {})))
	var who = sim.by_id.get(int(t.get("who", -1)))
	var fond: float = float(p.rel_to(who.id).affection) - float(p.rel_to(who.id).grudge) * 1.2 if who != null and who != p else (0.8 if who == p else 0.0)
	match str(t.get("id", "")):
		"for_temple": v += 0.3 * p.tv("loyalty") + 0.1 * p.tv("piety")
		"for_work", "chores": v += 0.2 if p.job != "" else -0.1
		"for_person", "trust": v += fond
		"cheer", "work", "search": v += fond * 0.6 + 0.35 * p.tv("kindness")
		"press": v += 0.2 * p.tv("honesty") + 0.2 * p.tv("courage") - 0.15 - fond * 0.6
		"against_person", "punish", "expose", "humble": v -= fond + 0.25 * p.tv("kindness")
		"steal": v += 0.4 * p.tv("greed") - 0.6 * p.tv("honesty") - fond
		"sneak": v += 0.4 * p.tv("curiosity") - 0.4 * p.tv("piety")
		"watch": v += 0.25 * p.tv("diligence") + 0.1 * (1.0 - p.tv("courage"))
	return {"side": v > 0.25, "against": v < 0.05}


# ---------------------------------------------------------------- what is true about this moment

func context(p, sp, t: Dictionary, heard: Dictionary, s: Dictionary, rec: Dictionary) -> Dictionary:
	var ctx: Dictionary = heard.duplicate()
	var facts = _c().facts
	var deeds = _c().deeds
	var r: Dictionary = p.rel_to(sp.id)
	ctx.tone = int(rec.line.get("tone", 0))
	ctx.rank = rank(sp) > rank(p)
	ctx.authority = sim.word.is_authority(sp)
	ctx.authority_me = sim.word.is_authority(p)
	ctx.elder = rank(sp) >= 2
	ctx.child = sp.age < 16 or p.age < 16
	ctx.crush = p.mind.crush_id == sp.id
	ctx.taken = p.mind.crush_id >= 0 and p.mind.crush_id != sp.id
	ctx.heart = ctx.crush or (float(r.affection) > 0.3 and p.tv("romance") > 0.45)
	ctx.lonely = float(p.mind.needs.get("social", 0.0)) > 0.6
	ctx.grieving = float(p.mind.emo.get("grief", 0.0)) > 0.3
	ctx.known = ctx.get("known", false)
	ctx.has_reason = t.has("reason") or t.has("because")
	for k in ["asked_why", "asked_source", "asked_proof", "asked_catch", "asked_again", "asked_more", "asked_hint", "asked_oath"]:
		if s.get("asks", {}).get(p.id, {}).has(k):
			ctx[k] = true
	ctx.stock = t.get("claim", {}).get("p", "") == "stock"
	ctx.sourced = str(t.get("claim", {}).get("src", "")) != ""
	var truth: float = float(ctx.get("truth", 0.0))
	ctx["true"] = truth >= 0.6
	ctx["false"] = truth <= -0.6
	ctx.suspicious = p.tv("curiosity") * 0.5 + (1.0 - p.tv("kindness")) * 0.4 - float(r.affection) * 0.8 + float(r.grudge) > 0.45
	var act: Dictionary = {}
	match str(t.get("i", "")):
		"request", "plead", "threaten", "order": act = t.act
		"invite": act = t.outing
	if t.get("i", "") == "bargain":
		act = t["get"]
	if t.get("i", "") == "invite":
		ctx.dinner = act.a == "dinner"
	if not act.is_empty() and act.a != "none":
		var v := willing(p, sp, act, t, ctx, s)
		ctx.score = v
		ctx.can = deeds.can(p, sp, act)
		ctx.willing = v >= 0.12
		ctx.unwilling = v < -0.08
		ctx.costly = v < 0.12 and v > -0.45
		ctx.paid = t.has("give")
		ctx.sellable = act.a in deeds.SELLABLE and (act.a != "quiet" or p.tv("honesty") < 0.7)
	else:
		ctx.can = true
		ctx.sellable = t.get("i", "") in ["ask", "plead"]
		ctx.willing = float(r.affection) - float(r.grudge) > -0.05
	if t.get("i", "") in ["offer", "teach", "bet", "challenge"]:
		var v: float = 0.25 + float(r.affection) * 0.4 - float(r.grudge) * 0.8 + (deeds.worth(p, sp, t.give) * 0.4 if t.has("give") else 0.0)
		if t.i == "challenge":
			v = {"duel": 0.55 * p.tv("courage") + 0.35 * p.tv("pride") + 0.3 * float(r.grudge) - 0.35, "spar": 0.5 * p.tv("courage") + 0.2 * p.tv("diligence") - 0.1}.get(t.contest, 0.2 + 0.2 * p.tv("greed") - 0.3 * p.tv("piety"))
			if p.health() < 0.6:
				v = -0.5
		if t.i in ["bet", "challenge"] and int(Data.row("stakes", t.get("stakes", "none")).get("coins", 0)) > p.coins:
			ctx.can = false
		ctx.willing = v > 0.12
		ctx.unwilling = v < -0.08
		if t.i == "offer":
			ctx.can = deeds.can(sp, p, t.give) or t.give.a in ["back", "favor"]
		if t.i == "teach":
			ctx.better = float(p.skills.get(t.skill, 0.0)) > float(sp.skills.get(t.skill, 0.0))
	ctx.asker_can_pay = sp.coins > 0
	ctx.tight = p.tv("greed") > 0.62 and float(r.affection) < 0.35
	ctx.can_raise = t.get("stakes", "") in ["coin1", "coin2"] and p.coins >= int(Data.row("stakes", t.get("stakes", "")).get("coins", 0)) + 1
	ctx.orig_act = t.get("i", "") in ["request", "plead", "invite"]
	if t.get("i", "") == "plot":
		ctx.merge(side(p, sp, t), true)
	if ctx.get("guilty", false) and p.tv("courage") < 0.6 and _c().ventures.cornered(p, sp):
		ctx.cornered = true
	if t.get("i", "") == "boundary":
		ctx.unwilling = float(r.grudge) > 0.5
	return ctx


# ---------------------------------------------------------------- filling a shortcut in

## Builds one shortcut as a real idea, or {} when there is nothing true or sensible to fill it with.
## Everything here can also be built by hand from the drop-downs.
func build(id: String, p, sp, t: Dictionary, ref: Dictionary, s: Dictionary, preview := false) -> Dictionary:
	var row := Data.reply(id)
	if row.is_empty():
		return {}
	var d: Dictionary = row.idea.duplicate(true)
	if str(d.i) == "$answer":
		d = answer(p, sp, t, s)
	elif str(d.i) == "$because":
		var mine: Dictionary = _c().target_of(s, t.get("re", {}))
		d = _c().opinions.because(p, sp, mine, s) if mine.get("i", "") == "chat" else {}
	elif str(d.i).begins_with("$say_"):
		d = _choices(p, sp, t, s).get(str(d.i).trim_prefix("$"), {}).duplicate(true)
	elif str(d.i) == "$repeat":
		var old: Dictionary = _c().target_of(s, t.get("re", {})) if t.has("re") else {}
		if old.is_empty() or _c().owner_of(s, t.get("re", {})) != p.id:
			old = last_open(p, s)
		if old.is_empty() or Data.intent(old.i).get("reply", false):
			return {}
		d = old.duplicate(true)
		d.erase("re")
		d.erase("join")
	elif str(d.i) == "$raise":
		if not t.has("stakes"):
			return {}
		d = t.duplicate(true)
		d.erase("re")
		d.erase("join")
		d.stakes = {"coin1": "coin2", "coin2": "coin3"}.get(t.stakes, "coin1")
	else:
		for k in d.keys():
			if d[k] is String and str(d[k]).begins_with("$"):
				var v = token(str(d[k]).trim_prefix("$"), p, sp, t, s)
				if v == null or (v is Dictionary and v.is_empty()):
					return {}
				d[k] = v
		if d.has("give") and d.give is Dictionary and d.give.has("$"):
			return {}
	if id == "dunno" and t.i in ["ask", "check", "interrogate"] or id == "keep_private" and private(p, sp, t):
		var said := about_that("no_idea" if id == "dunno" else "wont_say", p, sp, t)
		if s.log.any(func(r): return r.speaker == p.id and r.line.ideas.any(func(o): return o.get("claim", {}).has("lead"))):
			said.erase("lead")   # once is enough
		if said.has("on"):
			d = _say(said)
	if d.is_empty():
		return {}
	if id == "thank" and t.i in ["inform", "warn", "praise", "comfort", "encourage"]:
		d["for"] = {"f": "telling" if t.i in ["inform", "warn"] else "kind_words"}
	if id == "me_too":
		d.too = true
	d.re = ref.duplicate()
	return d


## "I do not know" and "I will not say" that name what was asked, and who might know instead.
func about_that(what: String, p, sp, t: Dictionary) -> Dictionary:
	var q: Dictionary = t.get("topic", {})
	var c := {"p": "stock", "what": what}
	if t.has("claim"):
		if t.claim.has("p") and what == "no_idea":
			c.on = {"ask": "claim", "who": int(t.claim.get("who", -1))}
	elif q.get("on", "") == "person" and int(q.who) != p.id and q.has("ask") and not _c().small.is_open_talk(q):
		c.on = {"ask": q.ask, "who": int(q.who)}
	elif q.get("on", "") in ["place", "item"] and what == "no_idea":
		c.on = {"ask": q.on, "who": -1}
	if what == "no_idea" and c.has("on") and q.get("ask", "") in ["last_night", "seen", "secrets", "work"]:
		var who = sim.by_id.get(int(q.who))
		for by in ["room", "job"]:
			for d in sim.cast:
				if c.has("lead") or who == null or who == sp or d in [p, sp, who] or d.dead or d.gone:
					continue
				if by == "room" and d.dorm == who.dorm and p.dorm != who.dorm or by == "job" and who.job != "" and d.job == who.job:
					c.lead = {"who": d.id, "by": by}
	return c


## How hard this question leans on them: rank, a good reason, a hard voice.
func press(p, sp, t: Dictionary, tone: int) -> float:
	var v := 0.0
	if rank(sp) > rank(p):
		v += 0.2
	match str(t.get("reason", t.get("because", ""))):
		"duty", "temple": v += 0.15 + (0.15 if rank(sp) > rank(p) else 0.0)
		"owe": v += 0.3 if _c().obligations.owed(p, sp) > 0 else 0.0
		"friend": v += maxf(0.0, float(p.rel_to(sp.id).affection)) * 0.3
	if tone == 2:   # it opens a timid mouth and closes a proud one
		v += 0.35 * (1.0 - p.tv("courage")) - 0.3 * p.tv("pride")
	elif tone == 1:
		v += 0.1 * p.tv("kindness")
	return v


func last_open(p, s: Dictionary) -> Dictionary:
	for i in range(s.log.size() - 1, -1, -1):
		var rec: Dictionary = s.log[i]
		if rec.speaker != p.id:
			continue
		for d in rec.line.ideas:
			if Data.intent(d.i).hang in ["request", "question", "offer"] and not Data.intent(d.i).get("reply", false):
				return d
	return {}


func _flat(c: Dictionary) -> Dictionary:
	return _c().pieces._bare(c)


func token(name: String, p, sp, t: Dictionary, s: Dictionary):
	var facts = _c().facts
	match name:
		"claim":
			var c: Dictionary = t.get("claim", t.get("mydeed", t.get("mine", t.get("danger", {}))))
			if not c.has("p") and t.has("wrong") and t.wrong.f == "claim":
				c = t.wrong.claim
			return _flat(c) if c.has("p") and c.p != "stock" else null
		"claim_back":
			var old: Dictionary = _c().target_of(s, t.get("re", {}))
			var c: Dictionary = old.get("claim", t.get("claim", {}))
			return c if c.has("p") and c.get("who", -1) != p.id and not c.p in ["stock", "answer", "clue"] else null
		"proof":
			for i in range(s.log.size() - 1, -1, -1):
				for d in s.log[i].line.ideas:
					if s.log[i].speaker == p.id and d.has("claim") and d.claim.p != "stock":
						var src := str(facts_source(p, d.claim).get("src", ""))
						return {"k": "saw"} if src == "saw" else ({"k": "told", "who": int(src.get_slice(":", 1))} if src.begins_with("told:") else null)
			return null
		"other_claim":
			var c: Dictionary = t.get("claim", {})
			for k in facts.known(p):
				if k.who == c.get("who", -1) and not (k.p == c.p and k.get("what", "") == c.get("what", "")) and _tellable(p, sp, k):
					return k
			return null
		"scapegoat":
			var c: Dictionary = t.get("claim", {})
			if c.get("p", "") != "did":
				return null
			for k in facts.known(p):
				if k.p == "did" and k.get("what", "") == c.what and k.who != p.id and k.who != sp.id:
					return k
			var r = p.mind.rival()
			if r == null or r == sp or r.dead or r.gone:
				return null
			var out := {"p": "did", "who": r.id, "what": c.what, "made": true}
			if c.has("to") and c.to != r.id:
				out.to = c.to
			return out
		"their_deed", "defence":
			var want: int = sp.id if name == "their_deed" else int(t.get("about", {}).get("who", t.get("about", {}).get("claim", {}).get("who", -1)))
			if name == "defence":
				if not sim.by_id.has(want) or want == p.id or float(p.rel_to(want).affection) < 0.15:
					return null
				for q in ["kind", "hardworking", "honest"]:
					if facts.knows(p, {"p": "is", "who": want, "what": q}) > 0.0:
						return {"p": "is", "who": want, "what": q}
				return null
			for k in facts.known(p):
				if k.who == want and facts.valence(k) < 0.0 and k.p == "did" and not _c().information.sealed(p, str(k.key)):
					return k
			return null
		"same_act":
			if t.has("act"):
				return t.act.duplicate(true)
			if t.get("i", "") == "bargain":
				return t["get"].duplicate(true)
			if t.has("topic") and t.topic.on == "person" and int(t.topic.who) != p.id and int(t.topic.who) != sp.id:
				return {"a": "tell", "who": int(t.topic.who)} if not _c().deeds.news_for(p, sp, int(t.topic.who)).is_empty() else null
			return null
		"echo_give":
			return t.give.duplicate(true) if t.has("give") and t.give.a in ["quiet", "back", "avoid", "favor"] and _c().deeds.can(p, sp, t.give) else null
		"their_give":
			return t.give.duplicate(true) if t.has("give") else null
		"my_quiet":
			var inc: Dictionary = _c().deeds.theft_by(p)
			return {"a": "quiet", "key": "incident:%d" % inc.id} if not inc.is_empty() and t.get("claim", {}).get("key", "") == "incident:%d" % inc.id else null
		"putback":
			return {"a": "putback", "name": p.carrying.name} if p.carrying != null else null
		"leave": return facts.leave(p, sp)
		"orig_act":
			var old: Dictionary = _c().target_of(s, t.get("re", {}))
			return old.act.duplicate(true) if old.has("act") else (old.outing.duplicate(true) if old.has("outing") else null)
		"price", "better":
			if name == "better" and t.get("i", "") == "bargain":
				var n: int = _c().deeds.coins(t.give)
				if n >= 3:
					return null
				return {"a": "coin", "n": 2 if n == 1 else (3 if n == 2 else 1)} if sp.coins > n else null
			var payer = p if t.get("i", "") in ["refuse", "accuse", "interrogate"] else sp
			return {"a": "coin", "n": 1} if payer.coins > 0 else {"a": "favor"}
		"help":
			var pr: Dictionary = t.get("problem", t.get("about", {}))
			match str(pr.get("k", "")):
				"person", "claim": return {"a": "back"}
			match str(pr.get("what", "")):
				"debt": return {"a": "coin", "n": 1} if p.coins > 0 else {"a": "favor"}
				"work":
					if sp.job == "dust" and not sp.chores_done and sp.duty_room != "":
						return {"a": "dust", "room": sp.duty_room}
			return {"a": "favor"}
		"advice": return advice(p, sp, t)
		"report": return {"a": "report", "who": sp.id}
		"flaw": return flaw(sp)
		"name": return insult(sp)
		"warmth": return warmth(p, sp)
		"gently": return "cold" if float(p.rel_to(sp.id).grudge) > 0.35 else ("gentle" if p.tv("kindness") > 0.45 else "plain")
		"look":
			return ["eyes", "laugh", "stance", "voice", "hands", "courage"][posmod(hash([p.id, sp.id, sim.day()]), 6)]
		"harm": return harm(p, sp)
		"their_wrong": return _matching("forgive", p, sp, t.get("wrong", {}))
		"my_wrong": return _matching("apologize", p, sp, t.get("wrong", {}))
		"my_feeling":
			var f := feeling(p, true)
			return f if f != "" else null
		"same_taste":
			var c: Dictionary = t.get("claim", {})
			if c.get("p", "") == "likes" and c.what is int:
				return {"p": "likes", "who": p.id, "what": sp.id} if c.what == p.id and not c.get("not", false) and float(p.rel_to(sp.id).affection) > 0.1 else null
			return _c().opinions.own_taste(p, t, true, s)
		"other_taste": return _c().opinions.own_taste(p, t, false, s)
		"subject": return _c().small.subject_of(t)
		"think": return _c().opinions.thought(p, sp, _about_it(p, t), s)
		"differ": return _flip(t.think) if t.get("i", "") == "chat" and not t.has("heard") and t.think.k in _c().small.CAN_NOT else null
		"same_did":
			if t.get("i", "") != "chat" or t.has("heard") or t.think.k != "did" or t.think.get("not", false):
				return null
			return _c().opinions.also_did(p, t.subject, t.think.v) if _c().opinions.decides(p) or _c().opinions.lean(p, t.subject, t.think) > 0.0 else null
		"suppose": return t.suppose.duplicate(true) if t.has("suppose") else null
		"would": return _c().opinions.would(p, t.suppose) if t.has("suppose") else null
		"ask_taste": return _c().opinions.why(t, s)
		"ask_subject": return _c().opinions.question(_c().small.subject_of(t), p, sp, s)
		"ask_subject2": return _c().opinions.question(_c().small.subject_of(t), p, sp, s, 1)
		"solution":
			var right: String = _c().facts_answer(s, t)
			return {"p": "answer", "who": p.id, "what": right} if right != "" else null
		"their_trouble":
			var key := str(t.get("claim", {}).get("key", ""))
			if key.get_slice(":", 2) in ["health", "work", "rest"] and (str(t.claim.text).contains(" not ") or str(t.claim.text).contains("still have")):
				return {"k": "other", "what": {"health": "health", "rest": "health"}.get(key.get_slice(":", 2), "work")}
			if t.has("feeling"):
				return {"k": "feeling", "what": t.feeling} if Data.row("feelings", t.feeling).good == 0 else null
			return null
		"their_good":
			return {"f": "claim", "claim": _flat(t.mine)} if t.has("mine") and _c().facts.valence(t.mine) > 0.0 else null
		"my_good":
			var good: Array = facts.own_deeds(p, true)
			return good.front() if not good.is_empty() else null
		"excuse":
			var c: Dictionary = t.get("claim", {})
			if float(p.rel_to(int(c.get("to", -1))).grudge) > 0.2 if sim.by_id.has(int(c.get("to", -1))) else false:
				return "deserved"
			return "hungry" if c.get("what", "") in ["theft", "wasting_stores"] else ("afraid" if p.tv("courage") < 0.4 else "need")
		"topic":
			for o in ["temple"]:
				return {"on": o, "ask": ["food", "news", "faith"][posmod(hash([p.id, sim.day(), s.log.size()]), 3)]}
		"guess":
			var riddle = t.get("riddle", _c().play.asked_by(s, sp.id))
			return {"p": "answer", "who": p.id, "what": _c().play.guess(p, sp, riddle)} if riddle != null else null
		"hint":
			var clue: String = _c().play.hint(_c().target_of(s, t.re).get("riddle", "")) if t.has("re") else ""
			return {"p": "clue", "who": p.id, "what": clue} if clue != "" else null
		"bigger":
			var dice := RandomNumberGenerator.new()   # its own dice, so looking at the choices changes nothing
			dice.seed = hash([p.id, sp.id, int(sim.total_minutes), s.log.size()])
			return _c().play.new_story(p, sp, dice)
		"friend":
			var best = null
			for d in sim.cast:
				if d != p and d != sp and not d.dead and not d.gone and float(p.rel_to(d.id).affection) > 0.25 and (best == null or float(p.rel_to(d.id).affection) > float(p.rel_to(best.id).affection)):
					best = d
			return {"a": "bring", "who": best.id} if best != null else null
		"gesture": return t.get("gesture", "nod") if t.get("gesture", "nod") in ["bow", "deep_bow", "nod", "smile", "pat", "laugh"] else ("glare" if t.get("gesture") == "glare" else null)
	return null


func _matching(intent: String, p, sp, f: Dictionary) -> Dictionary:
	for r in _c().pieces._wrongs(intent, p, sp):
		var w: Dictionary = r[1]
		if f.get("f", "") == "memory" and w.f == "memory" and (w.id == f.id or w.kind == f.kind):
			return w
		if f.get("f", "") == "claim" and w.f == "claim" and w.claim.get("what", "") == f.claim.get("what", "") and w.claim.who == f.claim.who:
			return w
	return {"f": "nothing"}


## How they really know a claim: src and via, or nothing.
func facts_source(p, c: Dictionary) -> Dictionary:
	for k in _c().facts.known(p):
		if k.who == c.get("who", -1) and k.p == c.p and k.get("what", k.get("text", "")) == c.get("what", c.get("text", "")):
			return {"src": str(k.src), "via": k.via} if k.has("via") else {"src": str(k.src)}
	return {}


func _tellable(p, sp, c: Dictionary) -> bool:
	return c.who != sp.id and not _c().information.sealed(p, str(c.get("key", "")))


func flaw(d) -> String:
	var best := "sociability"
	var low := 1.0
	var flaws: Dictionary = Data.file("words").flaws
	for t in flaws:
		var v: float = float(d.traits.get(t, 0.5)) if t in d.traits else 0.5
		if t in ["pride", "greed", "temper", "curiosity", "vanity", "ambition", "romance"]:
			v = 1.0 - v
		if v < low:
			low = v
			best = t
	return best


func insult(d) -> String:
	var best := "melon"
	var low := 2.0
	for r in Data.rows("names"):
		var v: float = d.tv(r.trait)
		if r.trait in ["pride", "greed", "curiosity"]:
			v = 1.0 - v
		if v < low:
			low = v
			best = r.id
	return best


func warmth(p, sp) -> String:
	var r: Dictionary = p.rel_to(sp.id)
	if float(r.grudge) > 0.3 or float(r.affection) < -0.2:
		return "cold"
	return "warm" if float(r.affection) > 0.2 else "plain"


func harm(p, sp) -> Dictionary:
	for c in _c().facts.known(p):
		if c.who == sp.id and _c().facts.valence(c) < 0.0 and c.p == "did":
			return {"h": "claim", "claim": _flat(c)}
	return {"h": "hurt"} if p.fighting >= sp.fighting else {"h": "all"}


func feeling(p, honest_only := false) -> String:
	var emo: String = p.mind.dominant_emotion(0.2)
	if emo != "":
		for r in Data.rows("feelings"):
			if r.emo == emo:
				return r.id if r.id != "in_love" else ("shy" if honest_only else r.id)
	if p.energy < 0.3:
		return "tired"
	if float(p.mind.needs.get("social", 0.0)) > 0.6:
		return "lonely"
	return ""


func advice(p, sp, t: Dictionary) -> Dictionary:
	var pr: Dictionary = t.get("problem", {})
	match str(pr.get("k", "")):
		"person":
			if float(p.rel_to(int(pr.who)).affection) > 0.1 or p.tv("kindness") > 0.55:
				return {"a": "peace", "who": int(pr.who)}
			return {"a": "avoid", "who": int(pr.who)}
		"claim":
			return {"a": "report", "who": int(pr.claim.who)} if int(pr.claim.who) != p.id and p.tv("honesty") > 0.45 else {"a": "careful"}
	match str(pr.get("what", "")):
		"health": return {"a": "physician", "who": sp.id} if sim.outdoors.medicine.needs_care(sp) and _c().deeds.can(p, sp, {"a": "physician", "who": sp.id}) else {"a": "rest"}
		"work", "tired", "exam", "sad", "ashamed", "lonely": return {"a": "rest"}
	return {"a": "careful"}


# ---------------------------------------------------------------- answering a question

func _say(c: Dictionary) -> Dictionary:
	return {"i": "inform", "claim": c} if not c.is_empty() else {}


## Is this something they would keep to themselves, with this person asking?
func private(p, sp, t: Dictionary) -> bool:
	var ask := str(t.get("topic", {}).get("ask", ""))
	var near: float = float(p.rel_to(sp.id).affection) - float(p.rel_to(sp.id).grudge)
	if int(t.get("topic", {}).get("who", -1)) == p.id:
		if ask in ["loves", "secrets"]:
			return near < 0.45 - 0.2 * (1.0 - p.tv("loyalty"))
		if ask == "awake":
			return near < 0.1 and not str(_c().facts.self_fact(p, "awake").text).begins_with("nothing")
		if ask in ["wants", "home"]:
			return near < 0.0
		if ask == "last_night":
			return _c().facts._out_last_night(p)
	if t.get("topic", {}).get("on", "") == "person" and near < 0.2:
		return _guarded(p, sp, int(t.topic.who), ask)
	return ask == "secrets" and near < 0.4


## Something true about somebody they like, asked by somebody they do not know well.
func _guarded(p, sp, who: int, ask: String) -> bool:
	if not ask in ["last_night", "seen", "secrets", "work"] or not sim.by_id.has(who) or who == sp.id:
		return false
	var fond: float = float(p.rel_to(who).affection) - float(p.rel_to(sp.id).affection)
	if fond < 0.15 or p.tv("loyalty") < 0.4:
		return false
	var c: Dictionary = _about_other(p, sp, {"on": "person", "who": who, "ask": ask}).get("claim", {})
	return c.has("p") and (_c().facts.valence(c) < -0.1 or str(c.get("text", "")).contains("walked about"))


## What they really have to say about it. {} means they have nothing.
func answer(p, sp, t: Dictionary, s: Dictionary) -> Dictionary:
	if t.get("i", "") in ["check", "interrogate"]:
		var c: Dictionary = _flat(t.claim)
		var sure: float = _c().facts.knows(p, c)
		if sure >= 0.6:
			return _say(c)
		return {"i": "deny", "claim": c} if sure <= -0.6 else {}
	if t.get("i", "") == "vote":
		return {"i": "accept"} if side(p, sp, t).side else {"i": "refuse"}
	var q: Dictionary = t.get("topic", {})
	if q.is_empty():
		return {}
	if _c().small.topic_subject(q) != null and q.on == "person":
		return _c().opinions.answer(p, sp, q, s)
	match str(q.on):
		"suppose": return _c().opinions.would_answer(p, sp, q)
		"line": return _about_line(p, sp, t, q, s)
		"person": return _about_self(p, sp, q) if int(q.who) == p.id else _about_other(p, sp, q)
		"temple":
			match str(q.ask):
				"news":
					for c in _newsworthy(p):
						if c.who != sp.id and _tellable(p, sp, c) and not _said(p, s, c) and not p.mind.told.get(str(c.key), {}).has(sp.id) and not c.p == "likes" and not str(c.key).begins_with("story:"):
							if _c().facts.is_secret(c) and p.tv("loyalty") > 0.6 and float(p.rel_to(int(c.who)).affection) > 0.25:
								continue
							return _tell(p, sp, c)
					return {}
				"story":
					var list: Array = _c().pieces._memories(p)
					for r in list:
						if not s.log.any(func(rec): return rec.line.ideas.any(func(d): return d.get("memory", {}).get("text", "") == r[1].text)):
							return {"i": "story", "memory": r[1]}
					return {}
			return _say(_c().facts.self_fact(p, str(q.ask)))
		"idea":
			if q.ask != "love_it":
				return _c().opinions.answer(p, sp, q, s)
			var c := {"p": "likes", "who": p.id, "what": q.what}
			if not p.mind.loves(q.what):
				c["not"] = true
			return _say(c)
		"item":
			if q.ask == "who_has":
				if _c().facts.holds(p, q.what):
					return _say({"p": "has", "who": p.id, "what": q.what})
				for id in p.suspects:
					var it = sim.crime._item_by_id(int(id))
					if it != null and it.name == q.what and int(p.suspects[id]) != sp.id:
						return _say({"p": "has", "who": int(p.suspects[id]), "what": q.what, "src": "think"})
				for d in sim.cast:
					if d != p and d != sp and _c().facts.knows(p, {"p": "has", "who": d.id, "what": q.what}) >= 1.0:
						return _say({"p": "has", "who": d.id, "what": q.what, "src": "saw"})
			return {}
		"place":
			for c in _c().facts.known(p):
				if c.get("where", "") == q.what and _tellable(p, sp, c) and not _said(p, s, c):
					return _tell(p, sp, c)
	return {}


## What is worth telling: trouble and wonders first. That the cook cooked is not news.
func _newsworthy(p) -> Array:
	# How somebody slept or where they grew up is not news.
	var out: Array = _c().facts.known(p).filter(func(c): return not c.get("what", "") in ["chores", "served", "trained", "prayed"] and not str(c.get("key", "")).contains("me:%d:" % int(c.who)))
	out.sort_custom(func(a, b): return absf(_c().facts.valence(a)) > absf(_c().facts.valence(b)))
	return out


func _said(p, s: Dictionary, c: Dictionary) -> bool:
	return s.get("said", {}).get(p.id, []).any(func(o): return o.p == c.p and o.get("who", -1) == c.get("who", -1) and o.get("what", o.get("text", "")) == c.get("what", c.get("text", "")))


## A rival makes a tempting name to put in a story.
func _tell(p, sp, c: Dictionary) -> Dictionary:
	var r = p.mind.rival()
	if r != null and r != sp and r.id != c.who and _c().facts.valence(c) < -0.2 and p.tv("honesty") < 0.35 and float(p.rel_to(r.id).grudge) > 0.35 and c.p == "did" and int(c.get("to", -1)) != r.id:
		var out := _flat(c)
		out.who = r.id
		out.erase("key")
		out.src = "saw"
		out.made = true
		return _say(out)
	var d := _say(c.duplicate())
	if _c().facts.is_secret(c):
		d.secret = true
	return d


func _about_self(p, sp, q: Dictionary) -> Dictionary:
	var facts = _c().facts
	var near: float = float(p.rel_to(sp.id).affection) - float(p.rel_to(sp.id).grudge)
	match str(q.ask):
		"health":
			var f := feeling(p)
			if f != "" and near > 0.0 and f != "in_love":
				return {"i": "share", "feeling": f}
			return _say(facts.self_fact(p, "health"))
		"where": return _say(facts.self_fact(p, "next"))
		"last_night":
			var truth: Dictionary = facts.self_fact(p, "last_night")
			if facts._out_last_night(p) and p.tv("honesty") < 0.65:
				for f in facts.self_facts(p):
					if f.id == "last_night" and not f.ok:
						return _say(f.c)
			return _say(truth)
		"think_me":
			var c := {"p": "likes", "who": p.id, "what": sp.id}
			if near < -0.1:
				if p.tv("honesty") < 0.4 and p.tv("temper") < 0.5:
					var d := _say(c)
					d.mean = false
					return d
				c["not"] = true
			elif near < 0.15:
				return _say({"p": "is", "who": sp.id, "what": quality(p, sp)})
			return _say(c)
		"likes":
			var liked: Array = p.mind.favorite_topics()
			var known: Array = sp.mind.interests_known_about(p.id)
			for l in liked:
				if not known.has(l):
					return _say({"p": "likes", "who": p.id, "what": l})
			return _say({"p": "likes", "who": p.id, "what": liked.front()}) if not liked.is_empty() else {}
		"wants": return _say({"p": "wants", "who": p.id, "what": "ambition"}) if not p.mind.ambition.is_empty() else _say(facts.self_fact(p, "wants"))
		"loves":
			if p.mind.crush_id == sp.id and _c().pieces.grown(p, sp):
				return {"i": "declare", "how": "hint"}
			return _say({"p": "loves", "who": p.id, "to": p.mind.crush_id}) if p.mind.crush_id >= 0 else {}
		"secrets":
			var bad: Array = facts.own_deeds(p, false)
			if not bad.is_empty():
				return {"i": "confess", "mydeed": bad.front(), "secret": true}
			return _say({"p": "stock", "what": "no_wrong"})
		"seen":
			var good: Array = facts.own_deeds(p, true)
			return _say(good.front()) if not good.is_empty() else _say(facts.self_fact(p, "work"))
	return _say(facts.self_fact(p, str(q.ask)))


## The truest thing they would say of somebody. Friends are seen kindly.
func quality(p, who) -> String:
	var best := "calm"
	var top := -1.0
	var warm: float = float(p.rel_to(who.id).affection) - float(p.rel_to(who.id).grudge)
	for q in Data.rows("qualities"):
		var v: float = who.tv(q.trait) if q.high == 1 else 1.0 - who.tv(q.trait)
		v += warm * (0.4 if q.good == 1 else -0.4)
		if v > top:
			top = v
			best = q.id
	return best


func _about_other(p, sp, q: Dictionary) -> Dictionary:
	var facts = _c().facts
	var who = sim.by_id.get(int(q.who))
	if who == null:
		return {}
	var known: Array = facts.known(p).filter(func(c): return c.who == who.id and _tellable(p, sp, c))
	if who == sp:
		known = facts.known(p).filter(func(c): return c.who == who.id)
	match str(q.ask):
		"seen", "secrets", "last_night", "work":
			for c in known:
				if q.ask == "secrets" and not facts.is_secret(c):
					continue
				if q.ask == "last_night" and not c.get("when", "") in ["yesterday", "last_night"]:
					continue
				if q.ask == "work" and c.get("what", "") != "chores":
					continue
				if not str(c.key).begins_with("story:"):
					return _tell(p, sp, c) if who != sp else _say(c)
			if q.ask == "last_night" and facts.shared_room(p, who):
				return _say(facts.self_fact(who, "last_night"))
		"where":
			if facts.in_sight(p, who):
				return _say({"p": "at", "who": who.id, "what": sim.map.room_at(who.tile), "src": "saw"}) if sim.map.rooms.has(sim.map.room_at(who.tile)) else {}
		"health":
			var emo: String = who.mind.dominant_emotion(0.4)
			for r in Data.rows("feelings"):
				if facts.in_sight(p, who) and r.emo == emo and emo != "" and r.id != "in_love":
					return _say({"p": "feels", "who": who.id, "what": r.id, "src": "think"})
		"opinion": return _say({"p": "is", "who": who.id, "what": quality(p, who)})
		"think_me":
			for c in known:
				if c.p == "likes" and c.what is int and c.what == sp.id:
					return _say(c)
		"likes":
			var topics: Array = p.mind.interests_known_about(who.id)
			return _say({"p": "likes", "who": who.id, "what": topics.front()}) if not topics.is_empty() else {}
		"loves", "wants":
			for c in known:
				if c.p == q.ask:
					return _tell(p, sp, c)
	return {}


## "Why?", "Who say so?", "Show me the proof." about something this person said earlier.
func _about_line(p, sp, t: Dictionary, q: Dictionary, s: Dictionary) -> Dictionary:
	var said: Dictionary = _c().target_of(s, t.get("re", {}))
	if said.is_empty() or _c().owner_of(s, t.get("re", {})) != p.id:
		return {}
	var c: Dictionary = said.get("claim", said.get("danger", {}))
	match str(q.ask):
		"source", "proof":
			if not c.has("p") or c.p in ["stock", "answer", "clue"]:
				return {"i": "justify", "reason": "private"}
			var out: Dictionary = c.duplicate()
			var real := facts_source(p, c)
			out.erase("via")
			if not real.is_empty():
				out.merge(real, true)
			elif _c().facts.is_lie(p, c, said.get("mean", true)):
				out.src = "saw" if p.tv("honesty") < 0.3 else "think_lie"
			elif c.who == p.id:
				return _say({"p": "stock", "what": "said"})
			else:
				out.src = "think"
			if q.ask == "proof" and out.src == "saw" and c.who != p.id:
				return {"i": "accuse" if _c().facts.valence(c) < 0.0 and c.p == "did" else "defend", "claim": out, "proof": {"k": "saw"}} if _c().facts.valence(c) < 0.0 and c.p == "did" else _say(out)
			return _say(out)
		"again":
			var again := said.duplicate(true)
			again.erase("re")
			again.erase("join")
			return again if not Data.intent(said.i).get("reply", false) else {}
		"more", "what_happened":
			if said.i in ["ask", "would", "check"] and said.get("topic", {}).get("on", "") != "idea":
				return _behind(p, sp, said, s)
			if c.has("p") and not c.p in ["stock", "answer", "clue"]:
				# First the rest of the same thing, then anything else about the same person.
				for k in _c().facts.known(p):
					if k.who == c.get("who", -1) and k.p == c.p and k.get("what", k.get("text", "")) == c.get("what", c.get("text", "")) \
							and ["where", "when", "to"].any(func(part): return k.has(part) and not c.has(part)):
						return _tell(p, sp, k)
				for k in _c().facts.known(p):
					if k.who == c.get("who", -1) and c.who != sp.id and _tellable(p, sp, k) and not _said(p, s, k):
						return _tell(p, sp, k)
				return _say({"p": "stock", "what": "all_i_know"})
			if said.i in ["chat", "would"]:
				return _c().opinions.because(p, sp, said, s) if said.i == "chat" else _behind(p, sp, said, s)
			return _say({"p": "stock", "what": "said"})
		"hint": return _say({"p": "stock", "what": "easy"})
		"threat": return _say({"p": "stock", "what": "agree"}) if said.i == "threaten" else {"i": "justify", "reason": "friend" if float(p.rel_to(sp.id).affection) > 0.1 else "temple"}
		"catch": return _say({"p": "stock", "what": "no_catch"})
		"why", "care":
			if said.i == "chat":
				return _c().opinions.because(p, sp, said, s)
			if said.i == "ask" and said.topic.get("on", "") in ["suppose", "person"] and not (said.topic.has("who") and int(said.topic.who) in [p.id, sp.id]):
				return _behind(p, sp, said, s)
			return {"i": "justify", "reason": why(p, sp, said)}
	return {}


## What is behind a question: the thing they know about that person, a refusal to say it, or nothing.
func _behind(p, sp, said: Dictionary, s: Dictionary) -> Dictionary:
	var id: int = int(said.get("topic", said.get("suppose", said.get("claim", {}))).get("who", -1))
	if sim.by_id.has(id) and not id in [p.id, sp.id]:
		for c in _newsworthy(p):
			if c.who == id and _tellable(p, sp, c) and not _said(p, s, c) and not str(c.key).begins_with("story:"):
				if _guarded(p, sp, id, "seen") and press(p, sp, {}, int(s.log.back().line.get("tone", 0))) < 0.25:
					return _say({"p": "stock", "what": "wont_say", "on": {"ask": "seen", "who": id}})
				return _tell(p, sp, c)
	return _say({"p": "stock", "what": "only_wondered"})


## The honest reason behind something they said, from who they are.
func why(p, sp, said: Dictionary) -> String:
	if said.has("because"):
		return said.because
	var r: Dictionary = p.rel_to(sp.id)
	match str(said.get("i", "")):
		"refuse":
			if float(r.grudge) > 0.3:
				return "dislike"
			return "wrong" if p.tv("honesty") > 0.6 else "busy"
		"invite": return "fun" if p.tv("humour") > 0.6 else ("friend" if float(r.affection) > 0.2 else "lonely")
		"accuse", "blame", "judge", "warn", "defend": return "temple" if p.tv("loyalty") > 0.45 else "honour"
		"threaten", "mock", "insult": return "deserved"
		"ask", "check", "interrogate": return "private" if p.tv("honesty") < 0.4 else "duty"
	if p.mind.crush_id == sp.id and _c().pieces.grown(p, sp) and p.tv("courage") > 0.6:
		return "love"
	return "friend" if float(r.affection) > 0.2 else "need"


# ---------------------------------------------------------------- choosing

func _score(row: Dictionary, p, sp, ctx: Dictionary, s: Dictionary, id: String) -> float:
	for k in row.get("need", []):
		if not ctx.get(k, false):
			return -INF
	for k in row.get("no", []):
		if ctx.get(k, false):
			return -INF
	var v: float = row.base
	for t in row.get("traits", {}):
		v += float(row.traits[t]) * (p.tv(t) - 0.35)
	var r: Dictionary = p.rel_to(sp.id)
	if row.has("rel"):
		v += float(row.rel.get("aff", 0.0)) * float(r.affection) + float(row.rel.get("grudge", 0.0)) * float(r.grudge) + float(row.rel.get("respect", 0.0)) * float(r.respect)
	for k in row.get("ctx", {}):
		if ctx.get(k, false):
			v += float(row.ctx[k])
	v -= 0.45 * int(s.get("used", {}).get(p.id, {}).get(id, 0))
	return v + _c().rng.randf_range(-0.07, 0.07)


## Would saying this contradict what they said a moment ago?
func _clash(p, s: Dictionary, d: Dictionary) -> bool:
	if d.i == "chat":
		var small = _c().small
		return s.log.any(func(r): return r.speaker == p.id and r.line.ideas.any(func(o): return o.i == "chat" and small.key(o.subject) == small.key(d.subject) and small.sig(o.think) == small.sig(d.think)))
	if d.get("claim", {}).has("on") and d.claim.what == "no_idea":
		# "I will not say it" cannot turn into "I saw nothing".
		return s.log.any(func(r): return r.speaker == p.id and r.line.ideas.any(func(o):
			var old: Dictionary = o.get("claim", {})
			return old.has("on") and old.what == "wont_say" and old.on.who == d.claim.on.who and d.claim.on.ask in ["seen", "secrets", old.on.ask]))
	for part in ["claim", "mydeed"]:
		var c: Dictionary = d.get(part, {})
		if not c.has("p") or c.p in ["stock", "answer", "clue"]:
			continue
		var no: bool = c.get("not", false) != (d.i == "deny")
		for o in s.get("said", {}).get(p.id, []):
			if o.p == c.p and o.get("who", -1) == c.get("who", -1) and o.get("what", o.get("text", "")) == c.get("what", c.get("text", "")) and o.get("not", false) != no:
				return d.i != "confess"   # giving in and admitting it is a reason of its own
	return false


## The shortcuts that fit one hanging idea. Most intents have their own list in intents.json.
## What someone tells you gets a finer one: news, a taste, a mood and a set phrase each want
## different answers. An empty list means nothing needs saying.
func options(p, sp, t: Dictionary, s: Dictionary) -> Array:
	if t.has("condition"):
		return ["take", "decline"]
	if t.i == "accept":
		# Thanks belong to the one who gains by the yes.
		var yes: Dictionary = _c().target_of(s, t.re) if t.has("re") else {}
		var what: String = str(yes.get("act", {}).get("a", ""))
		if yes.get("i", "") == "invite":
			return ["rejoice"]
		return ["thank"] if yes.get("i", "") in ["request", "plead", "bargain"] and not what in ["rest", "careful", "hide", "sorry", "physician"] else []
	if t.i == "share" and t.get("feeling", "") != "":
		return ["rejoice", "ask_taste", "share_back"] if Data.row("feelings", t.feeling).good == 1 else ["sympathize", "sympathy", "ask_taste", "share_back"]
	if t.i == "ask" and (t.topic.get("on", "") in ["idea", "suppose"] or _c().small.is_open_talk(t.topic)):
		if t.topic.get("ask", "") == "love_it" and _c().opinions.decides(p):
			return ["say_yes", "say_no", "dunno"]
		return ["say_a", "say_b", "say_c", "ask_why"] if _c().opinions.decides(p) else ["tell", "dunno"]
	if t.i == "comfort" and s.log.any(func(r): return r.speaker == p.id and r.line.ideas.any(func(d): return d.i == "share")):
		return ["thank", "pull_away"]   # they have already opened up
	if t.i == "ask" and t.topic.get("ask", "") == "hint":
		return ["give_hint"]
	if t.i == "thank" and t.has("re") and _c().target_of(s, t.re).get("i", "") in ["praise", "comfort", "encourage"]:
		return ["meant_it", "nod"]   # thanked for words, not for work
	if t.i == "gesture" and t.gesture in ["nod", "shrug", "laugh", "groan", "blush"]:
		return []
	if t.i == "greet" and s.log.any(func(r): return r.speaker == p.id and r.line.ideas.any(func(d): return d.i == "greet")):
		return []
	if t.i != "inform":
		var ids: Array = Data.intent(t.i).replies.duplicate()
		if t.i in ["accuse", "interrogate"] and token("my_quiet", p, sp, t, s) != null:
			ids = ids.slice(0, 2) + ["return_it", "buy_quiet", "beg_quiet", "had_leave"] + ids.slice(2)
		if _c().opinions.decides(p):
			var got := _heard_as(p, t, s)
			ids = ids.filter(func(id): return not id in ONLY_IF or Data.reply(id).need.all(func(f): return got.get(f, false)))
		return ids
	var c: Dictionary = t.claim
	var asked: Dictionary = _c().target_of(s, t.re) if t.has("re") else {}
	if asked.get("i", "") == "riddle" and (c.p == "answer" or c.get("what", "") == "dunno"):
		return ["riddle_right", "riddle_wrong"]
	if c.p == "answer":
		return ["admire_riddle", "laugh_riddle", "not_a_riddle", "groan"] if _c().play.asked_by(s, sp.id) != null else []
	if c.p == "clue":
		var asked_first = _c().play.asked_by(s, sp.id)
		return ["guess", "give_up"] if asked_first != null else []
	if c.p == "stock":
		return {"doubt": ["press_on", "drop_it"], "bluff": ["threaten_back", "drop_it"], "motive": ["no_wrong", "drop_it"],
			"what": ["press_on", "drop_it"], "suspect": ["no_wrong", "stall"], "easy": ["sympathy", "drop_it"], "wont_say": ["press_on", "drop_it"], "no_idea": ["nod"], "all_i_know": ["nod"], "only_wondered": ["nod"], "unsure": ["cheer"], "stay_away": ["press_on", "drop_it"]}.get(c.what, [])
	if int(c.who) == sp.id:
		if c.p == "likes" and c.what is String:
			return (["caught_taste"] if _c().opinions.heard.get(p.id, {}).get(sp.id, {}).has(c.what) and s.log.back().get("heard", {}).get(p.id, [{}])[0].get("changed_mind", false) else []) + ["me_too", "not_for_me", "ask_taste", "ask_subject", "ask_subject2", "noted", "nod"]
		if c.p == "likes":
			return ["me_too", "thank", "nod"] if not c.get("not", false) else ["shrug", "ask_why", "drop_it"]
		if c.p == "loves":
			return ["thank", "doubt", "noted", "keep_secret"]
		if str(c.get("text", "")).begins_with("{who} do not know yet"):
			return ["sympathy", "nod", "ask_subject", "chat_back"]
		if str(c.get("key", "")).begins_with("me:") or c.p in ["feels", "wants", "is"]:
			var bad: bool = token("their_trouble", p, sp, t, s) != null
			var plain: bool = str(c.get("key", "")).get_slice(":", 2) in ["home", "hall", "training", "next"]   # nothing to be glad about
			return (["sympathize", "sympathy", "nod"] if bad else (["noted", "nod"] if plain else ["rejoice", "noted", "nod"])) + ["ask_subject", "ask_subject2", "chat_back"] + (["doubt"] if _c().facts.knows(p, c) <= -0.6 else [])
	return ["thank", "doubt", "who_said", "knew", "shrug", "noted"]


## Shortcuts that only make sense after something that happened in the line itself.
const ONLY_IF := ["not_there", "was_news", "never_said", "our_joke", "turned", "caught_taste"]


## What this line was to the one who heard it: news, an old joke, a false quote.
func _heard_as(p, t: Dictionary, s: Dictionary) -> Dictionary:
	for rec in s.get("log", []):
		var at: int = rec.line.ideas.find(t)
		var got: Array = rec.get("heard", {}).get(p.id, [])
		if at >= 0 and at < got.size():
			return got[at]
	return {}


## What a thought in reply is about. Asked what they think of the speaker's cat, they talk about the cat.
func _about_it(p, t: Dictionary):
	var subj = _c().small.subject_of(t)
	return null if _c().small.is_person(subj) and int(subj.who) == p.id else subj


static func _flip(th: Dictionary) -> Dictionary:
	var out := th.duplicate(true)
	for part in ["place", "when"]:
		out.erase(part)
	if out.get("not", false):
		out.erase("not")
	else:
		out["not"] = true
	return out


## Up to three ready answers when somebody asks what you think. Anything else can be built.
func _choices(p, sp, t: Dictionary, s: Dictionary) -> Dictionary:
	var o = _c().opinions
	var q: Dictionary = t.get("topic", {})
	var list := []
	if q.get("on", "") == "suppose":
		var e: Dictionary = q.duplicate()
		e.erase("on")
		e.erase("ask")
		for id in _c().small.piece("suppose", e.e).would.slice(0, 3):
			list.append({"i": "would", "suppose": e, "would": id})
	else:
		var first: Dictionary = o.answer(p, sp, q, s)
		if not first.is_empty():
			list.append(first)
			if q.get("with") != null or q.get("thing") != null:
				var no: Dictionary = first.duplicate(true)
				no.think = _flip(first.think)
				list.append(no)
		# Pretend each one was said, so the next is another.
		var tried: Dictionary = {"log": s.log.duplicate()}
		for i in 3:
			for d in list:
				tried.log.append({"line": {"ideas": [d]}})
			var good: int = {"why_like": 1, "why_not": -1}.get(q.get("ask", ""), 0)
			var kind: String = q.ask if q.get("ask", "") in _c().small.KINDS and q.get("with") == null and q.get("thing") == null else ""
			var th: Dictionary = o.thought(p, sp, _c().small.topic_subject(q), tried, kind, good)
			if not th.is_empty() and list.size() < 3:
				list.append({"i": "chat", "subject": _c().small.topic_subject(q), "think": th})
	var out := {}
	for i in mini(list.size(), 3):
		out[["say_a", "say_b", "say_c"][i]] = list[i]
	return out


## What a shortcut is called. Talk shows the words, because the words are the fun of it.
func label(id: String, d: Dictionary, p, li) -> String:
	var w = _c().words
	if d.i == "chat":
		return w.cap(_c().small.quoted(d.subject, d.think, d.get("heard"), p, li))
	if d.i == "would" and not d.has("heard"):
		return w.cap(_c().small.piece("would", d.would).words)
	if d.i == "ask" and (d.topic.get("on", "") == "suppose" or _c().small.is_open_talk(d.topic)):
		return w.topic(d.topic, p, li)
	if d.i == "inform" and d.claim.get("p", "") == "likes" and d.claim.what is String:
		return "Say you %s %s" % ["do not like" if d.claim.get("not", false) else "like", w.topic_name(d.claim.what)]
	return Data.reply(id).label


## The best shortcut for one hanging idea: {id, idea, score}.
func pick(p, sp, t: Dictionary, ref: Dictionary, heard: Dictionary, s: Dictionary, rec: Dictionary) -> Dictionary:
	var ctx := context(p, sp, t, heard, s, rec)
	var ids := options(p, sp, t, s)
	if ids.is_empty():
		return {}
	if t.i in ["ask", "check", "vote", "interrogate", "change"]:
		var known := answer(p, sp, t, s)
		ctx.can_answer = not known.is_empty()
		ctx["private"] = private(p, sp, t)
		var pushed := press(p, sp, t, int(rec.line.get("tone", 0)))
		if ctx.private and pushed >= 0.35:
			ctx.private = false
			ctx.pressed = true
		ctx.nothing_to_say = known.is_empty() and t.i == "ask" and t.topic.get("on", "") in ["person", "place", "item"] and not _c().small.is_open_talk(t.topic)
		if ctx.private and not ctx.has("costly"):
			ctx.costly = true
	if t.i == "vote":
		ctx.merge(side(p, sp, t), true)
	for name in ["same_did", "same_taste", "solution", "their_trouble", "defence", "their_good", "my_good", "their_deed", "proof", "my_feeling"]:
		var v = token(name, p, sp, t, s)
		ctx[name] = v != null and not (v is Dictionary and v.is_empty())
	var was: Dictionary = _c().target_of(s, t.get("re", {})) if t.i == "chat" and t.has("re") else {}
	ctx.contested = was.get("i", "") == "chat" and _c().owner_of(s, t.re) == p.id and _c().small.sig(was.think) == _c().small.sig(t.think) and was.think.get("not", false) != t.think.get("not", false)
	ctx.personal = t.i == "chat" and t.think.k in ["did", "want", "cause", "feel", "there"]
	ctx.mocked = t.i in ["tease", "mock", "insult"] or (t.i == "nickname" and int(t.person) == p.id and not ctx.get("liked", false)) or (t.i == "joke" and int(t.target.get("who", -1)) == p.id)
	ctx.small = t.has("claim") and not ctx.get("about_me", false) and absf(_c().facts.valence(t.claim)) < 0.2 if t.get("claim", {}).has("p") else false
	if ctx.solution and t.has("claim"):
		ctx.riddle_right = t.claim.get("what", "") == _c().facts_answer(s, t)
		ctx.riddle_wrong = not ctx.riddle_right
	var riddle = _c().play.asked_by(s, sp.id)
	ctx.fair_riddle = riddle != null and _c().play.fit(riddle) >= _c().play.FAIR
	ctx.topped = s.log.filter(func(r): return r.line.ideas.any(func(d): return d.i == "story")).size() > 2
	ctx.wronged = ctx.get("wronged", false)
	# A limit is set once; saying it again to somebody silent only sounds broken.
	ctx.again = int(s.get("rounds", {}).get(p.id, 0)) > 1 or (t.i == "silent" and s.log.any(func(r): return r.speaker == p.id and r.line.ideas.any(func(d): return d.i == "boundary")))
	ctx.cornered = ctx.get("guilty", false) and s.log.any(func(x): return x.speaker == sp.id and x.line.ideas.any(func(d): return d.has("proof")))
	if t.i in ["boast", "confess"] and ctx.get("caught", false):
		ctx.disbelieved = true
	var best := {}
	for id in ids:
		var row := Data.reply(id)
		var v := _score(row, p, sp, ctx, s, id)
		if v == -INF or (not best.is_empty() and v <= best.score):
			continue
		var d := build(id, p, sp, t, ref, s)
		if d.is_empty() or _clash(p, s, d):
			continue
		if _c().pieces.idea_problem(d, p, sp, t) != "":
			continue
		best = {"id": id, "idea": d, "score": v, "tone": int(row.get("tone", -1)), "stance": row.stance}
	return best


## The whole reply to a line: at most two ideas, and anything that has to follow from a yes.
func reply(p, sp, rec: Dictionary, s: Dictionary) -> Dictionary:
	var heard: Array = rec.get("heard", {}).get(p.id, [])
	var hang := []
	for k in rec.line.ideas.size():
		var t: Dictionary = _c().target_of(s, {"n": rec.n, "k": k})
		var h: String = "offer" if t.has("condition") else Data.intent(t.i).hang
		var weight: float = {"request": 5.0, "offer": 4.5, "question": 4.0, "claim": 3.0, "feeling": 2.0, "none": 1.0}[h]
		if t.i in ["greet", "goodbye"]:
			weight = 0.8
		hang.append([weight - 0.1 * k, k, t])
	hang.sort_custom(func(a, b): return a[0] > b[0])
	var ideas := []
	var tone := -1
	for h in hang.slice(0, 2):
		if not ideas.is_empty() and (h[0] < 1.5 and h[2].i != "greet"):
			continue
		var got := pick(p, sp, h[2], {"n": rec.n, "k": h[1]}, heard[h[1]] if h[1] < heard.size() else {}, s, rec)
		if got.is_empty() or (not ideas.is_empty() and (got.idea.i in ["walk_away", "silent", "gesture"] or ideas[0].i in ["walk_away", "silent", "gesture"] or got.id == ideas[0].get("_id", ""))):
			continue
		var used: Dictionary = s.get_or_add("used", {}).get_or_add(p.id, {})
		used[got.id] = int(used.get(got.id, 0)) + 1
		if str(got.id).begins_with("ask_") or got.id in ["who_said", "again", "more", "hint", "whats_catch", "argue_it", "why_protect"]:
			var key: String = {"ask_why": "asked_why", "argue_it": "asked_why", "why_protect": "asked_why", "who_said": "asked_source", "ask_proof": "asked_proof", "whats_catch": "asked_catch", "again": "asked_again", "more": "asked_more", "hint": "asked_hint", "ask_oath": "asked_oath"}.get(got.id, "")
			s.get_or_add("asks", {}).get_or_add(p.id, {})[key] = true
		if tone < 0:
			tone = got.tone
		if not ideas.is_empty():
			got.idea.join = Join[got.stance]
		got.idea._id = got.id
		if h[2].i == "greet" and not ideas.is_empty():
			ideas[0].join = "and"   # greet first, business second
			got.idea.erase("join")
			ideas.push_front(got.idea)
		else:
			ideas.append(got.idea)
	if ideas.size() == 1:
		_carry_on(p, sp, rec, s, ideas)
	for d in ideas:
		d.erase("_id")
	if ideas.is_empty():
		return {}
	return {"ideas": ideas, "tone": tone if tone >= 0 else manner(p, sp), "volume": volume(p, sp, ideas), "all": false}


## Nodding is polite, but a talk lives on the next question. People who like company, or are curious,
## or are fond of the other, add one. The longer it has gone on, the less they do.
func _carry_on(p, sp, rec: Dictionary, s: Dictionary, ideas: Array) -> void:
	var t: Dictionary = rec.line.ideas.back()
	if not ideas[0].get("_id", "") in ["agree_with", "laugh", "noted", "nod", "same_here", "turned", "our_joke", "differ", "tell", "me_too", "not_for_me", "same_would", "rejoice", "chat_back"]:
		return
	var topic = _about_it(p, t)
	if topic == null or s.has("passing"):
		return
	var r: Dictionary = p.rel_to(sp.id)
	var will: float = 0.15 + 0.35 * p.tv("sociability") + 0.35 * p.tv("curiosity") + 0.3 * float(r.affection) - 0.8 * float(r.grudge) - 0.06 * s.log.size()
	if _c().rng.randf() > will:
		return
	var asks: bool = p.tv("curiosity") + _c().rng.randf() * 0.6 > p.tv("sociability") + 0.2 or ideas[0]._id == "chat_back"
	var id: String = "ask_subject" if asks and ideas[0]._id != "tell" else ("chat_back" if ideas[0]._id != "tell" else "")
	var d: Dictionary = {}
	if id != "":
		d = build(id, p, sp, t, {"n": rec.n, "k": rec.line.ideas.size() - 1}, s)
	elif t.i == "ask" and p.tv("curiosity") + float(r.affection) > 0.45:
		d = _and_you(t)   # the same question, handed back
	if d.is_empty() or _clash(p, s, d) or _c().pieces.idea_problem(d, p, sp, t) != "":
		return
	d.join = "and"
	if ideas[0].i == "chat" and d.i == "chat" and _c().small.sig(ideas[0].think) == _c().small.sig(d.think):
		return
	ideas.append(d)


## "And you?": the question they were asked, asked back.
func _and_you(t: Dictionary) -> Dictionary:
	if not _c().small.is_open_talk(t.topic) or t.topic.on != "idea" or t.topic.what is Dictionary:
		return {}
	return {"i": "ask", "topic": t.topic.duplicate(true)}


func manner(p, sp) -> int:
	var r: Dictionary = p.rel_to(sp.id)
	if float(r.grudge) > 0.3 or (p.tv("temper") > 0.7 and p.tv("kindness") < 0.45):
		return 2
	return 1 if float(r.affection) > 0.25 else 0


func volume(p, sp, ideas: Array) -> int:
	if ideas.any(func(d): return d.i in ["insult", "challenge", "rally"]) and p.tv("temper") > 0.5:
		return 2
	if _c()._distance(p, sp) <= 1 and ideas.any(func(d): return d.get("secret", false) or d.i in ["plot", "confess", "declare"]):
		return 0
	return 1
