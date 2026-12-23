extends RefCounted
## Letters From Home (systems-map.md §28).
##
## The porter climbs to the Mountain Gate every other morning with letters up and takes replies down.
## Letters create goals and drama (npc-minds.md §7): news, debts, arranged marriages, requests and
## pressure. Some letters make people leave. Letters are objects: they sit in the chest as an item,
## can be snooped on, stolen from the porter's bag, forged by a schemer, or lost in the rain.

const Why = preload("res://scripts/why/why.gd")
const PORTER_BAG := "post:porter_bag"
const PORTER_MINUTE := 600.0          # Hour of the Snake
const KINDS := ["ill", "visit", "harvest", "debt", "marriage", "money", "funeral", "pressure", "gift"]
const WEIGHTS := [10, 8, 8, 9, 3, 8, 2, 10, 14]
const GIFTS := ["a jar of mother's pickles", "dried persimmons", "new cloth socks", "a little sack of sesame candy", "a lucky red string"]

var kin
var sim
var rng: RandomNumberGenerator
var all: Array = []          # every letter this Season
var bag: Array = []          # waiting at the bottom of the mountain for the next porter
var outbox: Array = []       # written, waiting to go down
var forgeries := {}          # forger id -> letter
var _next_id := 1
var _item_id := 50000


func setup() -> void:
	for d in kin.everyone():
		kin.st(d)["next_letter"] = rng.randi_range(1, 4)


func is_porter_day() -> bool:
	return sim.day() % 2 == 0


# ---------------------------------------------------------------- making letters

func _relative(d, prefer := "") -> Dictionary:
	var f: Dictionary = kin.families.family_of(d)
	var rels: Array = f.get("relatives", [])
	for r in rels:
		if prefer != "" and r["relation"] == prefer:
			return r
	if rels.is_empty():
		return {"name": "your family", "relation": "family"}
	return rels[rng.randi_range(0, rels.size() - 1)]


func _pick_kind() -> String:
	var total := 0
	for w in WEIGHTS:
		total += w
	var r := rng.randi_range(0, total - 1)
	for i in KINDS.size():
		r -= WEIGHTS[i]
		if r < 0:
			return KINDS[i]
	return "gift"


## Writes a letter from d's family into the porter's bag. kind "" picks one.
func compose(d, kind := "", extra := {}) -> Dictionary:
	if kind == "":
		kind = _pick_kind()
		# Elders and the temple staff have given their lives to the Way: no matches, no funerals.
		if kind in ["marriage", "funeral"] and d.get("role") != "outer":
			kind = "gift"
	var rel := _relative(d)
	var who: String = rel["name"]
	var text := ""
	var amount := 0
	match kind:
		"ill":
			rel = _relative(d, "mother")
			who = rel["name"]
			text = "Your %s is sick with the cough and cannot get up. Please pray for her. If you have a healing pill, send it." % ("mother" if rel["relation"] == "mother" else rel["relation"])
		"visit":
			text = "Your %s is coming up the mountain to visit! In two or three days. Do not be embarrassing." % rel["relation"]
		"harvest":
			text = "The harvest failed. The rain came at the wrong time. We will manage. Do not worry (we are worrying)."
		"debt":
			amount = rng.randi_range(4, 9)
			text = "The family owes %d silver to the moneylender Huang. He comes every week now. Anything you can send..." % amount
		"marriage":
			text = "Good news! We found you a match: the second child of the Pei family, very good teeth. Come home and marry before the new year."
		"money":
			amount = rng.randi_range(1, 3)
			text = "Please send %d silver if you can. The roof is leaking again." % amount
		"funeral":
			text = "Your grandfather has passed. Come home for the funeral. The family must be together."
		"pressure":
			text = "Your cousin is already an Inner Disciple. Why not you? The neighbours are asking. We are not asking. We are just saying."
		"gift":
			text = "We send you %s. Eat well. Wear your socks. Write more." % GIFTS[rng.randi_range(0, GIFTS.size() - 1)]
		_:
			text = String(extra.get("text", "We think of you."))
	if extra.has("text"):
		text = extra["text"]
	var l := {"id": _next_id, "to": d.id, "from": who, "relation": rel["relation"], "kind": kind, "text": text,
		"amount": amount, "forged_by": int(extra.get("forged_by", -1)), "state": "bag", "read_by": {},
		"day": sim.day(), "item": null}
	_next_id += 1
	# The object exists even while it is off the mountain in the porter's bag.
	sim.item_world.add_container(PORTER_BAG,"merchant",-1,{"name":"porter's letter bag"})
	var it := {"id":_item_id,"name":"letter from %s" % who,"value":1,"owner":d.id,
		"mark":"a family seal","location":"in the porter's bag","missed":false,"letter_id":l.id,"awaiting_delivery":true}
	_item_id += 1
	if not sim.register_legacy_item(it,PORTER_BAG):
		return {}
	l.item = it
	all.append(l)
	bag.append(l)
	return l


func forged_by(d):
	return forgeries.get(d.id)


func forged_by_ghost(g: Dictionary) -> String:
	if g["of"] >= 0 and forgeries.has(g["of"]):
		var l: Dictionary = forgeries[g["of"]]
		var victim = sim.by_id.get(l["to"])
		return "%s forged the letter that sent %s home" % [g["name"], victim.short_name() if victim != null else "someone"]
	return ""


# ---------------------------------------------------------------- the clock

func new_day() -> void:
	for d in kin.everyone():
		var ks: Dictionary = kin.st(d)
		if sim.day() >= int(ks["next_letter"]):
			ks["next_letter"] = sim.day() + rng.randi_range(4, 9)
			compose(d)
	_debts_daily()
	_forgers_daily()
	_pill_goals_daily()


## "Find a healing pill to send home": ask the Medicine Hall. A pill on the shelf goes home in the
## next letter; none in time, and the worry sits heavy.
func _pill_goals_daily() -> void:
	var od = sim.get("outdoors")
	var med = od.get("medicine") if od != null else null
	for d in kin.everyone():
		var ks: Dictionary = kin.st(d)
		if String(ks.get("goal", "")) != "find a healing pill to send home" or not kin.able(d):
			continue
		var got := ""
		if med != null:
			for rid in ["orchid_pill", "mending_pill", "qi_pill"]:
				if int(med.stock.get(rid, 0)) > 0:
					got = rid
					break
		if got != "":
			med._use(got)
			ks["goal"] = ""
			var doc = sim.by_id.get(od.physician_id) if od.physician_id >= 0 else null
			if doc != null and doc != d:
				d.add_affection(doc, 0.25, "gave me medicine for someone at home")
				d.add_memory("%s gave me a %s for my sick family." % [doc.short_name(), med.remedy_name(got)], 0.8)
			kin.mood(d, 0.3)
			_write(d, "I send a %s from the temple. Take it with warm water. Get well." % med.remedy_name(got), "pill_sent")
			kin.feed("%s wraps a %s from the Medicine Hall in a letter home." % [kin.link(d), med.remedy_name(got)], true)
		elif sim.day() >= int(ks.get("goal_until", 0)):
			ks["goal"] = ""
			kin.mood(d, -0.25)
			d.add_memory("There was no pill to send home. I could do nothing.", 0.7)
			kin.feed("%s could not find a pill to send home and stops talking at meals." % kin.link(d), false)


func step(_m: float) -> void:
	var m: float = sim.minute_of_day()
	if is_porter_day() and m >= PORTER_MINUTE and sim._once("kin_porter"):
		_porter()
	if m >= 1140.0 and sim._once("kin_write"):
		_evening_writing()
	if m >= 1290.0 and sim._once("kin_snoop"):
		_snoops()


func tick10() -> void:
	tick_sell()


## Watch-mode nudge: a letter arrives now for someone.
func nudge() -> void:
	var people: Array = sim.cast.filter(func(d): return kin.able(d))
	if people.is_empty():
		return
	var d = people[rng.randi_range(0, people.size() - 1)]
	var l := compose(d)
	if l.is_empty():
		return
	bag.erase(l)
	kin.feed("(Nudge) A runner comes up with an urgent letter for %s." % kin.link(d), true)
	_deliver(l)


# ---------------------------------------------------------------- the porter

func _porter() -> void:
	var up := bag.size()
	var down := outbox.size()
	if up == 0 and down == 0:
		return
	kin.feed("The porter puffs up to the Mountain Gate with %d letter%s%s." % [up, "" if up == 1 else "s", (" and takes %d down" % down) if down > 0 else ""], true)
	# Letters up first; replies to what goes down now come with a later porter.
	var names: Array = []
	var arriving := bag.duplicate()
	bag.clear()
	var going := outbox.duplicate()
	outbox.clear()
	for l in going:
		l["state"] = "sent"
		var w = sim.by_id.get(l["from_id"])
		if w != null and kin.st(w)["writing"] == l:
			kin.st(w)["writing"] = null
		_reply_effects(l)
	var wx = sim.get("weather")
	var rain: bool = wx != null and wx.has_method("is_raining") and wx.is_raining()
	for l in arriving:
		var d = sim.by_id.get(l["to"])
		if rng.randf() < (0.15 if rain else 0.03) and sim.item_world.contains(l.item.item_id,PORTER_BAG) and sim.item_world.destroy(l.item.item_id,"rain ruined the letter"):
			l["state"] = "lost"
			l.item.location = "lost to rain"
			kin.feed("One letter in the porter's bag is a soggy lump. The ink has run. It was for %s." % (d.short_name() if d != null else "someone"), true)
			continue
		if d == null or not kin.present(d):
			if d != null and kin.alive(d) and not kin.gone.has(d.id):
				bag.append(l)   # they're away: it waits
			continue
		if _intercepted(l, d):
			continue
		if _deliver(l):
			names.append(d.short_name())
	if not names.is_empty():
		kin.notice("letters", "LETTERS", "the Gatekeeper", "LETTERS came today for: %s. Collect at the gate. Porter say his knees is finish." % ", ".join(PackedStringArray(names)))


## A schemer with a grudge lifts the letter out of the porter's bag.
func _intercepted(l: Dictionary, d) -> bool:
	for s in sim.cast:
		if s == d or not kin.able(s) or s.asleep or s.carrying != null or sim.crime.dist(s.tile,sim.map.GATE_INSIDE) > 2 or not sim.map.in_view(s.tile,sim.map.GATE_INSIDE):
			continue
		var g: float = float(s.rel_to(d.id)["grudge"])
		if g < 0.5 or kin.tv(s, "honesty") > 0.35:
			continue
		if rng.randf() < 0.25 + 0.3 * kin.tv(s,"curiosity") and sim.item_world.move_from(l.item.item_id,PORTER_BAG,sim.item_world.pouch_of(s.id),s.id,"steal"):
			l["state"] = "stolen"
			l["read_by"][s.id] = true
			s.carrying = l.item
			l.item.location = "carried by " + s.short_name()
			kin.memo(s, "Took %s's letter from the porter's bag. It says: %s" % [d.short_name(), l["text"]], 0.8)
			kin.feed("%s slips %s's letter out of the porter's bag while he drinks his tea." % [kin.link(s), kin.link(d)], false)
			return true
	return false


# ---------------------------------------------------------------- reading a letter

## The existing porter delivery represents a logistics transfer, not a claimed
## walked route. Reading and family effects only follow successful delivery.
func _deliver(l: Dictionary) -> bool:
	var d = sim.by_id.get(l["to"])
	if d == null or not kin.present(d) or l.get("state") != "bag" or l.get("item") == null:
		return false
	var it: Dictionary = l.item
	var dst: String = sim.item_world.chest_of(d.id)
	if sim.wardrobe.used(d) >= sim.wardrobe.CAPACITY or not sim.item_world.move_from(it.item_id,PORTER_BAG,dst,d.id,"delivery"):
		if sim.item_world.contains(it.item_id,PORTER_BAG) and l not in bag:
			bag.append(l)
		return false
	bag.erase(l)
	it.location = "chest"
	it.awaiting_delivery = false
	l["state"] = "read"
	l["read_by"][d.id] = true
	kin.st(d)["letters_in"].append(l["id"])
	kin.memo(d, "Letter from %s: %s" % [l["from"], l["text"]], 0.7)
	if l["forged_by"] >= 0:
		_read_forgery(l,d)
	else:
		_effects(l,d)
	return true


func _effects(l: Dictionary, d) -> void:
	var ks: Dictionary = kin.st(d)
	var who: String = kin.link(d)
	match l["kind"]:
		"ill":
			kin.mood(d, -0.3)
			d.say("Mother...")
			kin.feed("%s reads a letter from home: %s is sick. They go pale." % [who, l["from"]], true)
			var pill_goal := func():
				ks["goal"] = "find a healing pill to send home"
				ks["goal_until"] = sim.day() + 4
			if _offer_leave(d, l, "a sick parent", rng.randi_range(2, 4), "%s is sick at home." % l["from"],
					"Stay, and look for a healing pill to send home", pill_goal):
				pass
			elif rng.randf() < 0.25 + 0.3 * kin.tv(d, "kindness"):
				kin.feed("%s asks the Prior for leave to go home and nurse %s." % [who, l["from"]], true)
				kin.depart(d, "a sick parent", rng.randi_range(2, 4))
			else:
				ks["goal"] = "find a healing pill to send home"
				ks["goal_until"] = sim.day() + 4
		"visit":
			kin.mood(d, 0.2)
			ks["visit_day"] = sim.day() + rng.randi_range(2, 3)
			ks["visitor"] = l["from"]
			kin.feed("%s's letter says %s is coming to visit. They pretend not to be excited." % [who, l["from"]], true)
		"harvest":
			kin.mood(d, -0.15)
			kin.feed("%s reads that the harvest failed at home and stares at their rice for a long time." % who, true)
		"debt":
			ks["debt"] = int(ks["debt"]) + int(l["amount"])
			ks["debt_family"] = l["from"]
			ks["goal"] = "find %d silver for the family debt" % int(ks["debt"])
			kin.mood(d, -0.25)
			kin.feed("%s reads that the family owes %d silver. Now they need silver." % [who, l["amount"]], true)
		"marriage":
			_marriage(l, d)
		"money":
			if int(d.coins) >= int(l["amount"]) and _player_choice(d, "money:%d" % int(l["id"]), "A letter asking for silver",
					"The family needs %d silver for the roof. You have %d." % [l["amount"], d.coins],
					[["Send %d silver home" % l["amount"], func():
						if int(d.coins) < int(l["amount"]):
							kin.feed("%s no longer has the silver to send." % who, true)
							return
						d.coins = int(d.coins) - int(l["amount"])
						kin.mood(d, 0.1)
						_write(d, "Here is %d silver for the roof. Do not tell uncle." % l["amount"], "money_sent")
						kin.feed("%s wraps %d silver in a reply for the roof at home." % [who, l["amount"]], true)],
					["Keep it", func():
						kin.mood(d, -0.15)
						kin.feed("%s folds the letter away and keeps their silver." % who, true)]], 1):
				pass
			elif int(d.coins) >= int(l["amount"]) and kin.tv(d, "kindness") + rng.randf() * 0.5 > 0.5:
				d.coins = int(d.coins) - int(l["amount"])
				_write(d, "Here is %d silver for the roof. Do not tell uncle." % l["amount"], "money_sent")
				kin.feed("%s wraps %d silver in a reply for the roof at home." % [who, l["amount"]], true)
			else:
				kin.mood(d, -0.15)
				kin.feed("%s reads a request for silver and has none to spare. They feel terrible." % who, true)
		"funeral":
			kin.mood(d, -0.4)
			if _offer_leave(d, l, "a funeral at home", 3, "Your grandfather has died. The family calls you home for the funeral.",
					"Stay, and burn incense for him here", func():
						kin.memo(d, "Did not go home for grandfather's funeral.", 0.8)
						kin.feed("%s burns incense for their grandfather at the altar instead of going home." % who, true)):
				kin.feed("[b]%s's grandfather has died.[/b]" % who, true)
			else:
				kin.feed("[b]%s's grandfather has died.[/b] They are called home for the funeral." % who, true)
				kin.depart(d, "a funeral at home", 3)
		"pressure":
			kin.mood(d, -0.1)
			var rival = null
			for o in sim.cast:
				if o != d and o.role == "outer" and (rival == null or o.fame + o.fighting > rival.fame + rival.fighting):
					rival = o
			if rival != null and kin.tv(d, "pride") > 0.5:
				d.add_grudge(rival, 0.12, "everyone says I should be more like them")
			kin.feed("%s reads a letter about a cousin who is already an Inner Disciple, and sulks." % who, true)
		"gift":
			kin.mood(d, 0.25)
			d.say("Mother's pickles! Nobody touch.")
			kin.feed("%s gets a parcel from home with their letter and hugs it." % who, true)
		"debt_paid":
			kin.mood(d, 0.3)
			kin.feed("%s reads that the family debt is paid. They sleep well for the first time in days." % who, true)
		"feud_pressure", "traitor", "praise", "marriage_answer":
			kin.feuds.on_letter(l, d)
		_:
			kin.mood(d, 0.05)
	# Every letter that isn't a summons home gets a reply eventually.
	if kin.present(d) and kin.st(d)["writing"] == null and rng.randf() < 0.3 + 0.4 * kin.tv(d, "diligence"):
		kin.st(d)["reply_to"] = l["id"]


func _marriage(l: Dictionary, d) -> void:
	var who: String = kin.link(d)
	var ks: Dictionary = kin.st(d)
	# Someone they already love here?
	var love = null
	for oid in d.rel.keys():
		var o = sim.by_id.get(oid)
		if o != null and kin.able(o) and float(d.rel[oid]["affection"]) >= 0.65 and float(o.rel_to(d.id)["affection"]) >= 0.6:
			love = o
	kin.feed("%s reads that the family has arranged a marriage for them." % who, true)
	if _player_choice(d, "marriage:%d" % int(l["id"]), "An arranged marriage", "Your family has arranged a match for you.",
			[["Refuse: you have given your life to the Way", func():
				ks["wedding"] = "refused"
				kin.mood(d, -0.2)
				_write(d, "I will not marry. I have given my life to the Way. Please apologise to the Pei family.", "refusal")
				kin.feed("%s writes back at once, pressing hard with the brush: they will not marry." % who, true)],
			["Agree, but ask them to wait until the Season ends", func():
				ks["wedding"] = "after the Season"
				kin.mood(d, 0.1)
				_write(d, "I agree. Please let me finish this Season at the temple first.", "reply")
				kin.feed("%s writes home agreeing to the match, after the Season." % who, true)]], -1):
		return
	if love != null and sim.get("mode") != null and love == sim.mode.player:
		love = null   # the player decides their own elopements
	if love != null and kin.tv(d, "courage") + kin.tv(love, "courage") > 1.2 and kin.tv(d, "piety") < 0.6:
		ks["elope_with"] = love.id
		kin.memo(d, "Will not marry a stranger. Will run away with %s." % love.short_name(), 1.0)
		kin.feed("%s and %s whisper by the well, very serious." % [who, kin.link(love)], false)
		return
	var wants: float = (1.0 - kin.tv(d, "piety")) * 0.5 + kin.tv(d, "sociability") * 0.3 + rng.randf() * 0.3
	if wants > 0.78:
		ks["wedding"] = "going home to marry"
		kin.feed("%s smiles at the letter and starts folding their spare robe." % who, true)
		ks["leave_day"] = sim.day() + 1
	else:
		ks["wedding"] = "refused"
		kin.mood(d, -0.2)
		_write(d, "I will not marry. I have given my life to the Way. Please apologise to the Pei family.", "refusal")
		kin.feed("%s writes back at once, pressing hard with the brush: they will not marry." % who, true)


## A forged letter: "come home at once". The victim may spot the wrong brush strokes.
func _read_forgery(l: Dictionary, d) -> void:
	var forger = sim.by_id.get(l["forged_by"])
	var spot: float = 0.15 + 0.5 * kin.tv(d, "curiosity")
	if rng.randf() < spot:
		kin.feed("%s frowns at a letter from home. The brush strokes are wrong. Mother never writes like this. [b]It is a forgery.[/b]" % kin.link(d), true)
		kin.memo(d, "Somebody forged a letter from my family to send me away.", 1.0)
		kin.mood(d, -0.2)
		if forger != null and kin.present(forger) and rng.randf() < 0.5:
			_expose_forger(forger, d)
		return
	if _offer_leave(d, l, "an urgent letter from home", 4, "The letter says %s is dying and you must come home at once." % l["from"],
			"Stay: something about the brush strokes feels wrong", func():
				kin.memo(d, "Did not trust the urgent letter.", 0.6)):
		kin.st(d)["forged_trip"] = l["id"]
		return
	kin.feed("%s reads that %s is dying and must come home at once. They run for the gate in tears." % [kin.link(d), l["from"]], true)
	kin.st(d)["forged_trip"] = l["id"]
	kin.depart(d, "an urgent letter from home", 4)


func _expose_forger(forger, d) -> void:
	kin.feed("[b]%s works out who forged the letter: %s![/b] The whole refectory hears about it." % [kin.link(d), kin.link(forger)], true)
	forger.face -= 0.3
	d.add_grudge(forger, 0.5, "forged a letter from my family")
	for o in sim.cast:
		if o != forger:
			var r: Dictionary = o.rel_to(forger.id)
			Why.shift(o, forger, "respect", float(r["respect"]) - 0.15, "forged a letter")
	kin.notify("forgery_exposed", {"forger": forger.id, "victim": d.id})
	kin.feuds.accident(forger, d, "a forged letter", 0.35)


func on_returned(d, entry: Dictionary) -> void:
	var ks: Dictionary = kin.st(d)
	if ks.has("forged_trip"):
		var lid: int = ks["forged_trip"]
		ks.erase("forged_trip")
		kin.feed("%s is back. Mother was perfectly well, and very confused. Somebody here sent that letter." % kin.link(d), true)
		kin.mood(d, -0.2)
		for l in all:
			if l["id"] == lid:
				var forger = sim.by_id.get(l["forged_by"])
				if forger != null and kin.present(forger) and rng.randf() < 0.4 + 0.3 * kin.tv(d, "curiosity"):
					_expose_forger(forger, d)
	elif entry["reason"] == "a sick parent":
		if rng.randf() < 0.75:
			kin.feed("%s says their parent is mending." % kin.link(d), true)
			kin.mood(d, 0.2)
		else:
			kin.feed("%s does not want to talk about it." % kin.link(d), true)
			kin.mood(d, -0.3)


# ---------------------------------------------------------------- writing home

func _write(d, text: String, kind: String) -> void:
	var l := {"id": _next_id, "from_id": d.id, "to_family": d.surname, "kind": kind, "text": text, "state": "outbox", "day": sim.day()}
	_next_id += 1
	all.append(l)
	outbox.append(l)
	kin.st(d)["writing"] = l


func write_home(d, text: String, kind: String) -> void:
	_write(d, text, kind)


func _evening_writing() -> void:
	for d in sim.cast:
		var ks: Dictionary = kin.st(d)
		if ks.has("reply_to") and ks["writing"] == null and kin.able(d):
			ks.erase("reply_to")
			_write(d, "I am well. The food is congee. Please do not worry.", "reply")
			kin.feed("%s writes a letter home by lamplight." % kin.link(d), false)
		# Leave-taking decided earlier.
		if ks.get("leave_day", -1) >= 0 and sim.day() >= int(ks["leave_day"]) and kin.able(d):
			ks["leave_day"] = -1
			kin.depart(d, "gone home to be married", 0)
		elif ks.has("elope_with") and kin.able(d):
			var o = sim.by_id.get(ks["elope_with"])
			ks.erase("elope_with")
			if o != null and kin.able(o):
				kin.feed("[b]Scandal![/b] %s and %s are missing at lights out. Their beds are empty. The back gate is open." % [kin.link(d), kin.link(o)], true)
				kin.chronicle("Day %d: %s and %s eloped down the mountain." % [sim.day(), d.short_name(), o.short_name()])
				kin.depart(d, "eloped", 0)
				kin.depart(o, "eloped", 0)
		elif ks.has("visit_day") and sim.day() >= int(ks["visit_day"]):
			ks.erase("visit_day")
			kin.feed("A visitor at the gate: %s, come to see %s! They walk the courtyard together until supper." % [ks.get("visitor", "family"), kin.link(d)], true)
			kin.mood(d, 0.35)
			kin.memo(d, "%s visited me at the temple." % ks.get("visitor", "Family"), 0.8)


## What the family does with a reply when it reaches them.
func _reply_effects(l: Dictionary) -> void:
	var d = sim.by_id.get(l["from_id"])
	if d == null:
		return
	match l["kind"]:
		"debt_payment":
			compose(d, "debt_paid", {"text": "The silver came. Huang has gone away happy. You are a good child."})
		"refusal":
			if rng.randf() < 0.5:
				compose(d, "pressure", {"text": "How can you shame us in front of the Pei family? Your uncle has not spoken since."})
		_:
			kin.feuds.on_reply_sent(l, d)


# ---------------------------------------------------------------- debts: hunting for silver

func _debts_daily() -> void:
	for d in sim.cast:
		var ks: Dictionary = kin.st(d)
		if int(ks["debt"]) <= 0 or not kin.able(d):
			continue
		if int(d.coins) >= int(ks["debt"]):
			d.coins = int(d.coins) - int(ks["debt"])
			_write(d, "Here is the silver for Huang. All of it.", "debt_payment")
			kin.feed("%s has scraped together the family debt and wraps it in a letter home." % kin.link(d), true)
			ks["debt"] = 0
			ks["goal"] = ""
			continue
		var honest: float = kin.tv(d, "honesty")
		var greed: float = kin.tv(d, "greed")
		if honest < 0.35 and greed > 0.5 and d.scheme.is_empty():
			var rich = null
			for o in sim.cast:
				if o == d or o.role == "prior":
					continue
				var v := 0
				for it in o.items:
					if it["location"] == "chest":
						v += int(it["value"])
				if v > 0 and (rich == null or v > rich[1]):
					rich = [o, v]
			if rich != null:
				d.scheme = {"type": "steal", "target": rich[0].id, "stage": "waiting", "motive": "debt"}
				kin.memo(d, "The family needs silver. %s has things worth selling." % rich[0].short_name(), 0.9)
				kin.feed("%s eyes %s's chest. The family needs silver. (A theft for debt.)" % [kin.link(d), kin.link(rich[0])], false)
		elif kin.tv(d, "diligence") < 0.4 and rng.randf() < 0.5:
			_gamble(d)
		else:
			if rng.randf() < 0.5:
				d.coins = int(d.coins) + 1
				kin.feed("%s carries firewood for the village below on their free afternoon. One silver." % kin.link(d), false)


func _gamble(d) -> void:
	var others: Array = sim.cast.filter(func(o): return o != d and kin.able(o) and kin.tv(o, "greed") > 0.4)
	if others.is_empty():
		return
	var o = others[rng.randi_range(0, others.size() - 1)]
	var ks: Dictionary = kin.st(d)
	var stake := 1
	if sim.roll(d, 0.45):
		d.coins = int(d.coins) + stake
		o.coins = maxi(0, int(o.coins) - stake)
		kin.feed("Dice behind the Woodshed: %s wins a silver from %s. Gambling breaks the precepts." % [kin.link(d), kin.link(o)], false)
	else:
		d.coins = maxi(0, int(d.coins) - stake)
		o.coins = int(o.coins) + stake
		kin.feed("Dice behind the Woodshed: %s loses a silver to %s and the debt grows heavier." % [kin.link(d), kin.link(o)], false)
		if kin.tv(d, "pride") > 0.6:
			d.add_grudge(o, 0.1, "won my silver at dice")
	if sim.get("standing") != null:
		sim.standing.caught_gambling([d, o])


## A debt thief sells the loot to the porter instead of keeping it in a log.
func tick_sell() -> void:
	for d in sim.cast:
		if d.scheme.get("motive", "") == "debt" and d.scheme.get("stage", "") == "done":
			for it in sim.items:
				if String(it["location"]).begins_with("hidden") and int(it.get("owner", -1)) == int(d.scheme["target"]):
					it["location"] = "sold to the porter, somewhere down the mountain"
					d.coins = int(d.coins) + int(it["value"])
					kin.feed("%s quietly sells the %s to the porter. %d silver toward the debt." % [kin.link(d), it["name"], int(it["value"])], false)
			d.scheme.clear()


# ---------------------------------------------------------------- snoops and forgers

func _snoops() -> void:
	for s in sim.cast:
		if not kin.able(s) or kin.tv(s, "curiosity") < 0.7 or kin.tv(s, "honesty") > 0.4:
			continue
		if rng.randf() > 0.3:
			continue
		var victims: Array = sim.cast.filter(func(o): return o != s and o.dorm == s.dorm and not kin.st(o)["letters_in"].is_empty())
		if victims.is_empty():
			continue
		var v = victims[rng.randi_range(0, victims.size() - 1)]
		var lid: int = kin.st(v)["letters_in"].back()
		for l in all:
			if l["id"] == lid and not l["read_by"].has(s.id) and s.tile == v.bed_tile and l.get("item") != null and sim.item_world.contains(l.item.item_id,sim.item_world.chest_of(v.id)):
				l["read_by"][s.id] = true
				kin.memo(s, "Read %s's letter in the dark: %s" % [v.short_name(), l["text"]], 0.6)
				kin.feed("%s reads %s's letter by moonlight while they sleep." % [kin.link(s), kin.link(v)], false)
				# Gossip it to a friend next day; it gets back to the victim.
				if rng.randf() < 0.4:
					v.face -= 0.05
					v.add_grudge(s, 0.25, "read my letter and told everyone")
					kin.feed("By breakfast everyone knows what was in %s's letter. %s knows who to blame." % [kin.link(v), v.given_name], true)
				return


func _forgers_daily() -> void:
	for s in sim.cast:
		if forgeries.has(s.id) or not kin.able(s) or kin.tv(s, "honesty") > 0.3:
			continue
		for oid in s.rel.keys():
			var o = sim.by_id.get(oid)
			if o == null or not kin.present(o) or o.role == "prior":
				continue
			if float(s.rel[oid]["grudge"]) >= 0.6 and rng.randf() < 0.12 + 0.2 * kin.tv(s, "pride"):
				var l := compose(o, "forged", {"forged_by": s.id,
					"text": "Come home AT ONCE. Your mother is dying and asks for you. Do not delay one day."})
				if l.is_empty():
					continue
				forgeries[s.id] = l
				kin.memo(s, "Forged a letter to send %s down the mountain." % o.short_name(), 1.0)
				kin.feed("%s practises another family's handwriting late at night. A letter for %s goes into the porter's bag." % [kin.link(s), kin.link(o)], false)
				break


# ---------------------------------------------------------------- inspect

func describe(d) -> String:
	var ks: Dictionary = kin.st(d)
	var mine: Array = all.filter(func(l): return l.get("to", -1) == d.id and l["state"] in ["read", "stolen", "lost"])
	if mine.is_empty() and ks["writing"] == null:
		return ""
	var s := "\n[b]Letters[/b]\n"
	for l in mine.slice(maxi(0, mine.size() - 3)):
		if l["state"] == "read":
			if sim.all_seeing:
				s += "  Day %d, from %s%s: \"%s\"\n" % [l["day"], l["from"], " [color=#ff8080](FORGED)[/color]" if l["forged_by"] >= 0 else "", l["text"]]
			else:
				s += "  Day %d, a letter from %s.\n" % [l["day"], l["from"]]
		elif sim.all_seeing:
			s += "  [color=#ff8080]Day %d, from %s: %s, never arrived.[/color]\n" % [l["day"], l["from"], l["state"]]
	if ks["writing"] != null:
		s += "  Writing a letter home, waiting for the porter.\n"
	return s


# ---------------------------------------------------------------- the player decides for themselves

## Asks the player instead of rolling for their character. False for anyone else (or in watch mode).
func _player_choice(d, key: String, title: String, text: String, options: Array, default: int) -> bool:
	if sim.get("mode") == null or not sim.mode.has_method("offer_decision"):
		return false
	return sim.mode.offer_decision(d, key, title, text, options, sim.total_minutes + 720.0, default)


## Going home: the player chooses; leave is granted as it would be for anyone. Staying is the default.
func _offer_leave(d, l: Dictionary, reason: String, days: int, text: String, stay_label: String, on_stay: Callable) -> bool:
	var go := func():
		kin.feed("%s asks the Prior for leave to go home (%s)." % [kin.link(d), reason], true)
		kin.depart(d, reason, days)
		if sim.get("mode") != null and d == sim.mode.player and not kin.present(d):
			# Days at home pass quickly: the temple runs on while you are away.
			sim.mode.skipping = true
			sim.mode.skip_until = sim.total_minutes + 1440.0 * days
			sim.mode.skip_reason = "you are home from %s" % reason
	return _player_choice(d, "leave:%d" % int(l["id"]), "A letter from home", "%s Go home for %d days, or stay?" % [text, days],
		[["Ask for leave: go home for %d days" % days, go], [stay_label, on_stay]], 1)
