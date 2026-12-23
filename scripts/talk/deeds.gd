extends RefCounted
## What people can ask of each other and what really happens when somebody says yes.
##
## An act is a small dictionary: {a: kind, ...}. Words only propose it. commit() is the one place
## where a yes turns into coins, a task, a meeting, a closed mouth or a pledge that can be broken.

const Data = preload("res://scripts/talk/talk_data.gd")
const TASKS := ["dust", "guard", "distract", "fetch", "secret"]
const Learning = preload("res://scripts/kungfu/learning.gd")
const SELLABLE := ["form", "tell", "quiet", "dust", "guard", "distract", "fetch", "carry", "report", "back", "hand"]
const PLEDGES := ["report", "sorry", "peace", "avoid", "stop", "tell", "back", "physician"]
const DAY := 1440.0

var sim
var pledges: Array = []   # {id, who, to, act, until, state} promises kept by behaviour, not by a task
var bets: Array = []      # {a, b, wager, stakes, day, state}
var plots: Array = []     # {a, b, plan, day}
var races: Array = []     # {a, b, stakes, day}
var limits := {}          # person -> who asked -> what they were told to stop
var serial := 0
var after: Array = []     # what starts once the talking is over: {kind, a, b}


func _init(world) -> void:
	sim = world


func book():
	return sim.conversations.obligations


func ground_tools(who) -> Array:
	var out := []
	for tile in sim.gear.ground:
		if who.tile.distance_to(tile) > 6 or not sim.map.in_view(who.tile, tile):
			continue
		for it in sim.gear.ground_at(tile):
			if it.kind in ["bucket", "rake", "hatchet", "broom"] and not it.has("valuable"):
				out.append({"a": "fetch", "uid": int(it.uid), "tile": [tile.x, tile.y], "name": it.name})
	return out


static func coins(a) -> int:
	return int(a.get("n", 1)) if a is Dictionary and a.get("a", "") == "coin" else 0


static func same(a, b) -> bool:
	return a is Dictionary and b is Dictionary and a.get("a") == b.get("a") and a.get("who", -1) == b.get("who", -1) and a.get("key", "") == b.get("key", "")


func incident_of(a: Dictionary) -> Dictionary:
	var key := str(a.get("key", ""))
	return sim.word.incident_by_id(int(key.get_slice(":", 1))) if key.begins_with("incident:") else {}


# ---------------------------------------------------------------- can it be done at all?

func can(doer, asker, a: Dictionary) -> bool:
	var t = sim.conversations.threads
	match a.a:
		"coin": return doer.coins >= int(a.get("n", 1))
		"favor": return book().owed(doer, asker) < 2
		"hand":
			var it = sim.gear.hand_of(doer)
			return it != null and int(it.uid) == int(a.uid) and sim.gear.hand_of(asker) == null and sim.gear.offhand_of(asker) == null
		"meet", "together", "train":
			return a.has("at") and not t._has_plan(doer.id, asker.id) and t.open_times(asker, doer, a.a == "train").has(float(a.at))
		"dinner":
			return sim.conversations.errands.can_dine(doer, asker)
		"putback":
			return not theft_by(doer).is_empty()
		"carry":
			var target = sim.by_id.get(int(a.get("who", -1)))
			return target != null and a.has("msg") and not target.dead and not target.gone and target != doer
		"tell":
			return not news_for(doer, asker, int(a.who)).is_empty() or sim.word._is_player(doer)
		"report":
			return not sim.word.is_authority(doer)
		"form": return not Learning.meant(sim, doer, asker, str(a.get("id", ""))).is_empty()
		"physician":
			var patient = sim.by_id.get(int(a.who))
			return patient != null and sim.outdoors.can_promise_care(doer, patient)
	if a.a in TASKS:
		var j: Dictionary = book().make(asker, doer, a)
		return not j.is_empty() and book().valid(asker, doer, j)
	return true


## What they know about somebody that they could pass on.
func news_for(p, li, who: int) -> Dictionary:
	for c in sim.conversations.facts.known(p):
		if c.who == who and who != li.id and not sim.conversations.information.sealed(p, str(c.key)):
			return c
	return {}


## A theft this person is still carrying the proof of.
func theft_by(p) -> Dictionary:
	for i in range(sim.word.incidents.size() - 1, -1, -1):
		var inc: Dictionary = sim.word.incidents[i]
		if inc.culprit == p.id and inc.offence == "theft" and not inc.judged and inc.extra.has("item_id") and sim.conversations.restitution.carrying(p, inc):
			return inc
	return {}


## How much this costs the person who has to do it, 0 to 1 or so. Their own nature decides.
func cost(doer, asker, a: Dictionary) -> float:
	var who = sim.by_id.get(int(a.get("who", -1)))
	var fond: float = float(doer.rel_to(who.id).affection) if who != null else 0.0
	var sore: float = float(doer.rel_to(who.id).grudge) if who != null else 0.0
	match a.a:
		"coin": return (0.22 + 0.25 * doer.tv("greed")) * int(a.get("n", 1))
		"favor": return 0.35
		"quiet":
			var inc := incident_of(a)
			if inc.is_empty():
				return 0.12
			return 0.2 + 0.5 * doer.tv("honesty") + 0.25 * doer.tv("piety") + (0.35 if inc.victim == doer.id else 0.0)
		"hand": return 0.2
		"dust": return 0.55 - 0.25 * doer.tv("diligence") + (0.15 if doer.job != "" and not doer.chores_done else 0.0)
		"guard": return 0.45 - 0.25 * doer.tv("courage") + (0.5 if doer.health() < 0.45 else 0.0)
		"distract": return 0.3 + 0.2 * fond
		"fetch": return 0.15
		"carry":
			return 0.12 + (0.25 * sore) + (0.15 if a.get("msg", {}).get("i", "") in ["threaten", "warn"] else 0.0)
		"dinner", "meet", "together": return 0.12 + 0.1 * (1.0 - doer.tv("sociability"))
		"train": return 0.25 - 0.2 * doer.tv("diligence")
		"tell":
			var c := news_for(doer, asker, int(a.who))
			return 0.1 if c.is_empty() else clampf(0.1 + (0.5 * doer.tv("loyalty") * maxf(0.0, fond) * 2.0) + (0.25 if sim.conversations.facts.is_secret(c) else 0.0) - sore * 0.4, 0.0, 1.0)
		"report": return clampf(0.35 + maxf(0.0, fond) - sore * 0.6 - 0.15 * doer.tv("honesty"), 0.0, 1.2)
		"sorry", "peace": return 0.15 + 0.35 * doer.tv("pride") + sore * 0.3
		"avoid": return clampf(0.15 + fond, 0.0, 1.0)
		"back": return 0.2
		"putback": return 0.25 + 0.3 * doer.tv("greed")
		"stop": return 0.15 + 0.2 * doer.tv("pride")
		"swear": return 0.15
		"form":
			var form: Dictionary = Learning.meant(sim, doer, asker, str(a.get("id", "")))
			return 0.3 if form.is_empty() else Learning.price(sim, doer, asker, form)
		"spar": return 0.3 - 0.2 * doer.tv("courage")
	return 0.05


## What the same thing is worth to the person who gets it.
func worth(getter, giver, a: Dictionary) -> float:
	match a.a:
		"coin": return minf(1.2, (0.15 + 0.75 * getter.tv("greed")) * sqrt(float(a.get("n", 1))))
		"favor": return 0.35 + 0.1 * getter.tv("ambition")
		"dust": return 0.45
		"form":
			var form: Dictionary = Learning.meant(sim, giver, getter, str(a.get("id", "")))
			return 0.0 if form.is_empty() else 0.15 + 0.2 * int(form.tier) * (0.4 + getter.tv("ambition"))
		"putback": return 0.6
		"quiet":
			var inc := incident_of(a)
			return 0.7 if not inc.is_empty() and inc.culprit == getter.id else 0.15
		"tell": return 0.15 + 0.5 * getter.tv("curiosity")
		"dinner", "meet", "together": return 0.1 + float(getter.rel_to(giver.id).affection) * 0.5
	return 0.25


# ---------------------------------------------------------------- it happens

## Both halves of a bargain at once. Coins for a task stay reserved until the task is done.
func exchange(p, q, give: Dictionary, get_: Dictionary, sincere := true, until := 180.0) -> bool:
	for pair in [[p, q, give, get_], [q, p, get_, give]]:
		if pair[2].a in TASKS and pair[3].a in ["coin", "favor"]:
			if not can(pair[1], pair[0], pair[3]) or not can(pair[0], pair[1], pair[2]):
				return false
			var j: Dictionary = book().make(pair[1], pair[0], pair[2], until)
			j.terms = "coin" if pair[3].a == "coin" else "owe"
			j.n = coins(pair[3])
			if not sincere and pair[0] == q:
				j.shirk = true
			return book().agree(pair[1], pair[0], j)
	if not can(p, q, give) or not can(q, p, get_):
		return false
	for pair in [[give, get_, p, q], [get_, give, q, p]]:
		var inc := incident_of(pair[1])
		if pair[0].a == "dust" and pair[1].a == "quiet" and not inc.is_empty():
			var j: Dictionary = book().make(pair[3], pair[2], pair[0], until)
			j.silence_incident = inc.id
			j.had_report = sim.word.reports.get(pair[3].id, []).has(inc.id)
			if not sincere and pair[2] == q:
				j.shirk = true
			return book().agree(pair[3], pair[2], j) and commit(pair[3], pair[2], pair[1])
		if pair[0].a == "putback" and pair[1].a == "quiet" and not inc.is_empty():
			sim.conversations.restitution.start(inc, pair[3], "return")
			return commit(pair[3], pair[2], pair[1])
	return commit(p, q, give) and commit(q, p, get_, sincere)


func commit(doer, asker, a: Dictionary, sincere := true, until := 180.0) -> bool:
	if not can(doer, asker, a):
		return false
	if a.a in TASKS:
		var j: Dictionary = book().make(asker, doer, a, until)
		if not sincere and not sim.word._is_player(doer):
			j.shirk = true
		return book().agree(asker, doer, j)
	if not sincere and a.a in ["coin", "hand", "favor", "form"]:
		asker.add_grudge(doer, 0.1, "said yes and gave nothing")
		return false
	match a.a:
		"coin":
			var n := int(a.get("n", 1))
			doer.coins -= n
			asker.coins += n
			sim.log_event("%s gives %s %s." % [sim.link(doer), sim.link(asker), "one coin" if n == 1 else "%d coins" % n], false)
		"favor":
			book().credit(doer, asker)
		"hand":
			sim.gear.hands[asker.id] = sim.gear._take_off(doer, "hand")
			sim.gear._changed()
		"quiet":
			if sincere:
				_quiet(doer, asker, a)
		"meet":
			sim.conversations.threads.schedule(asker, doer, "meet", float(a.at), a.place, true)
		"train":
			sim.conversations.threads.schedule(asker, doer, "practice", float(a.at), "yard", true)
		"together":
			sim.conversations.threads.schedule(asker, doer, a.topic, float(a.at), "well", true)
		"dinner":
			sim.conversations.errands.dine(asker, doer)
		"carry":
			sim.conversations.errands.add(asker, doer, a, sincere)
		"putback":
			var inc := theft_by(doer)
			sim.conversations.restitution.start(inc, asker, "return")
			if not sim.word.reports.get(asker.id, []).is_empty():
				sim.conversations.information._seal(asker, doer, {"key": "incident:%d" % inc.id, "inc": inc.id, "text": inc.detail})
		"physician":
			sim.outdoors.promise_care(doer, sim.by_id[int(a.who)])
		"spar":
			after.append({"kind": "spar", "a": asker.id, "b": doer.id})
		"form":
			var form: Dictionary = Learning.meant(sim, doer, asker, str(a.get("id", "")))
			after.append({"kind": "lesson", "a": asker.id, "b": doer.id, "id": form.id, "until": sim.total_minutes + 90.0})
		"favour":
			sim.mode.favours._accept(a.f)
		"stop":
			if sincere:
				limits.get_or_add(doer.id, {})[asker.id] = a.what
	if a.a in PLEDGES and a.a != "physician":
		serial += 1
		pledges.append({"id": serial, "who": doer.id, "to": asker.id, "act": a.duplicate(true), "sincere": sincere,
			"until": sim.total_minutes + (DAY if a.a != "tell" else 60.0), "state": "open"})
		doer.add_memory("I told %s I would %s." % [asker.short_name(), sim.conversations.words.action(a, doer, asker, doer, null)], 0.5)
	return true


func _quiet(holder, buyer, a: Dictionary) -> void:
	var key := str(a.get("key", ""))
	if key == "":
		for b in holder.mind.beliefs.values():
			if int(b.get("source_id", -1)) == buyer.id and b.get("secret", false):
				b.confided = true
		return
	var inc := incident_of(a)
	var c: Dictionary = sim.conversations.words._known_by_key(key, holder)
	sim.conversations.information._seal(holder, buyer, {"key": key, "inc": int(inc.get("id", -1)), "text": sim.conversations.words.clause(c, null, null) if not c.is_empty() else "it"})
	if not inc.is_empty():
		sim.conversations.encounters.settled[Vector2i(int(inc.id), holder.id)] = "quiet"


## They will hold their tongue until they have asked the owner whether it is so.
func hear_leave(witness, thief, inc: Dictionary) -> void:
	if inc.is_empty() or inc.judged or not witness.id in inc.witnesses or sim.word.is_authority(witness):
		return
	sim.conversations.restitution.start(inc, witness, "permission")
	_quiet(witness, thief, {"a": "quiet", "key": "incident:%d" % inc.id})


## Someone did or said a thing that keeps or breaks what they pledged.
func note(who, kind: String, about := -1, to := -1) -> void:
	for p in pledges:
		if p.state != "open" or p.who != who.id:
			continue
		if p.act.a == kind and (int(p.act.get("who", -1)) == about):
			if kind == "tell" and to != p.to:
				continue
			_close(p, true)
		elif p.act.a == "avoid" and kind == "talk" and int(p.act.get("who", -1)) == about:
			_close(p, false)


func _close(p: Dictionary, kept: bool) -> void:
	p.state = "kept" if kept else "broken"
	var a = sim.by_id.get(p.to)
	var b = sim.by_id.get(p.who)
	if a == null or b == null or a.dead or a.gone:
		return
	# The one it was promised to only learns of it if they are close enough to notice.
	if not kept and p.act.a in ["avoid", "report", "sorry", "peace"] and a.tile.distance_to(b.tile) > 7.0:
		p.state = "broken, unseen"
		return
	sim.conversations.history.remember(a, b, "kept" if kept else "broken", sim.conversations.words.action(p.act, b, a, b, a).replace("you ", "me "))
	if kept:
		a.add_affection(b, 0.04, "kept a promise")
	else:
		a.add_grudge(b, 0.1, "broke a promise")


## Somebody told to stop did it again.
func overstep(who, to, what: String) -> bool:
	if limits.get(who.id, {}).get(to.id, "") != what:
		return false
	to.add_grudge(who, 0.1, "I told them to stop")
	return true


func wager(a, b, w: String, stakes: String) -> void:
	bets.append({"a": a.id, "b": b.id, "wager": w, "stakes": stakes, "day": sim.day() + 1, "state": "open", "seen": false})


func pay(loser, winner, stakes: String) -> void:
	var n := int(Data.row("stakes", stakes).get("coins", 0))
	if n > 0:
		n = mini(n, loser.coins)
		loser.coins -= n
		winner.coins += n
		if n == 0:
			winner.add_grudge(loser, 0.1, "could not pay what they bet")
	elif stakes == "favor":
		book().credit(loser, winner)
	loser.add_memory("I lost a wager to %s." % winner.short_name(), 0.45)
	winner.mind.feel("joy", 0.2)
	sim.log_event("%s wins %s from %s." % [sim.link(winner), Data.row("stakes", stakes).words, sim.link(loser)], true)


## Dice settle at once. Fortune leans on them, like every other game of chance here.
func dice(a, b, stakes: String) -> Dictionary:
	var ra: int = sim.conversations.rng.randi_range(2, 12)
	var rb: int = sim.conversations.rng.randi_range(2, 12)
	if ra == rb:
		return {"a": ra, "b": rb, "winner": null}
	var winner = a if ra > rb else b
	pay(b if winner == a else a, winner, stakes)
	return {"a": ra, "b": rb, "winner": winner}


func plot(a, b, plan: Dictionary) -> void:
	plots.append({"a": a.id, "b": b.id, "plan": plan.duplicate(), "day": sim.day()})
	var who = sim.by_id.get(int(plan.get("who", -1)))
	for d in [a, b]:
		d.mind.told.get_or_add("plot:%d" % plots.size(), {})[b.id if d == a else a.id] = true
		d.add_memory("%s and I agreed to %s." % [(b if d == a else a).short_name(), str(Data.row("plans", plan.id).words).replace("{who}", who.short_name() if who != null else "")], 0.75)
		if sim.word._is_player(d):
			continue
		match plan.id:
			"steal":
				if d.scheme.is_empty() and who != null and (plan.get("does", "") == "" or plan.does == d.id):
					sim.crime._start_scheme(d, who, "steal", who)
			"expose", "humble":
				if who != null:
					pledges.append({"id": 0, "who": d.id, "to": (b if d == a else a).id, "sincere": true, "state": "open", "until": sim.total_minutes + DAY,
						"act": {"a": "report" if plan.id == "expose" else "mock", "who": who.id}})
			"sneak":
				d.mind.feel("curiosity", 0.4)


func race(a, b, stakes: String) -> void:
	races.append({"a": a.id, "b": b.id, "stakes": stakes, "day": sim.day()})


## A duel somebody agreed to by talking, with something riding on it.
func duel_over(winner, loser) -> void:
	for e in after.duplicate():
		if e.kind == "stakes" and winner.id in [e.a, e.b] and loser.id in [e.a, e.b]:
			after.erase(e)
			pay(loser, winner, e.stakes)


func _won(w: String) -> bool:
	match w:
		"bell": return sim.season.state != "living"
		"beast": return sim.chronicle.moments.any(func(m): return m.kind == "beast_arrives" and int(m.day) == sim.day())
		"duel": return sim.events_today.any(func(e): return e.kind == "duel")
		"rain": return sim.outdoors.weather.is_raining()
	return false


func step() -> void:
	for p in pledges:
		if p.state == "open" and sim.total_minutes >= float(p.until):
			_close(p, p.act.a in ["avoid", "stop", "back"])
	for b in bets:
		if b.state != "open" or sim.day() < b.day:
			continue
		b.seen = b.seen or _won(b.wager)
		if b.seen or sim.day() > b.day or sim.minute_of_day() > 1260.0:
			b.state = "settled"
			var one = sim.by_id.get(b.a)
			var two = sim.by_id.get(b.b)
			if one != null and two != null and not one.dead and not two.dead:
				pay(two if b.seen else one, one if b.seen else two, b.stakes)
	for r in races.duplicate():
		var one = sim.by_id.get(r.a)
		var two = sim.by_id.get(r.b)
		if one == null or two == null or sim.day() != r.day:
			races.erase(r)
		elif one.chores_done != two.chores_done:
			races.erase(r)
			pay(two if one.chores_done else one, one if one.chores_done else two, r.stakes)
	for e in after.duplicate():
		if not e.kind in ["spar", "lesson"] or sim.conversations.talking(e.a) or sim.conversations.talking(e.b):
			continue
		var a = sim.by_id.get(e.a)
		var b = sim.by_id.get(e.b)
		if e.kind == "lesson":
			# Two people who traded lessons give them one after the other.
			if a == null or b == null or sim.total_minutes >= float(e.until):
				after.erase(e)
			elif a.goal_key != "kungfu:lesson" and b.goal_key != "kungfu:lesson" or a.activity != "train" and b.activity != "train":
				after.erase(e)
				Learning.begin(sim, b, a, str(e.id))
			continue
		after.erase(e)
		if a == null or b == null or a.fight != null or b.fight != null or a.is_down() or b.is_down() or a.asleep or b.asleep:
			continue
		if a.tile.distance_to(b.tile) <= 4.0:
			sim.combat.start_fight("spar", a, b, {})


func summary(p) -> Array:
	var out := []
	for g in pledges:
		if g.state == "open" and g.who == p.id and g.act.a != "mock":
			var to = sim.by_id.get(g.to)
			out.append("You told %s you would %s" % [to.short_name(), sim.conversations.words.action(g.act, p, to, p, null)])
	return out
