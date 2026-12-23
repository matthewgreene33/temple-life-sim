extends RefCounted
## Families, clan histories and blood feuds inside the temple (systems-map.md §29).
##
## - Family links give starting relationship modifiers before anyone has spoken (§29b-bis), but
##   only once the other person knows your family: the well connected recognise a surname at once,
##   others hear it through gossip later.
## - Feuds come in with the disciples. Each member takes a stance from their personality and the
##   feud's intensity: proud, vengeful people pursue it, gentle ones want it over, the rest avoid.
## - Continuing a feud: cold shoulders, insults at breakfast, duel challenges, heirloom theft,
##   rumours. Each act raises the intensity and pleases the hard-liners back home. The temple is
##   neutral ground, so the Prior warns repeat offenders.
## - Ending it takes more than one act from BOTH sides: public apologies, saving a life, returning
##   an heirloom, sworn siblinghood, a marriage arranged through letters, mediation by the Prior,
##   fighting a beast together. Hard-liner relatives write to call peacemakers traitors, and some
##   people refuse peace no matter what.
## - New feuds start by accident: a grudge that grows too big, a theft, a forged letter, a death.
## - Everything is written into the families' histories (world memory, §29d).

const Why = preload("res://scripts/why/why.gd")
const FamilySource = preload("res://scripts/kin/family_source.gd")

var kin
var sim
var rng: RandomNumberGenerator
var feuds := {}           # pair key -> feud record
var unknown: Array = []   # [d id, o id, relation] pairs still waiting to learn about each other
var _helped := {}
var _beast_fighters := {}
var _beast_was_active := false
var _accidents := {}


func setup() -> void:
	var people: Array = kin.everyone()
	for d in people:
		for o in people:
			if d == o or d.surname == o.surname:
				continue
			var r: Dictionary = kin.families.relation(d.surname, o.surname)
			if String(r.get("kind", "")) == "":
				continue
			if r["kind"] == "feud":
				_ensure_feud(d.surname, o.surname, r)
			var of: Dictionary = kin.families.family_of(o)
			# The well connected are recognised at once (npc-minds.md §6 decides the rest).
			if float(of.get("status", 0.5)) > 0.6 or rng.randf() < 0.25:
				_learn(d, o, r, true)
			else:
				unknown.append([d.id, o.id])


func _ensure_feud(a: String, b: String, r: Dictionary) -> Dictionary:
	var key := FamilySource.pair_key(a, b)
	if not feuds.has(key):
		feuds[key] = {"key": key, "a": a, "b": b, "intensity": float(r.get("intensity", 0.4)), "story": String(r.get("story", "")),
			"peace": {a: 0.0, b: 0.0}, "ended": false, "insults": {}, "mediation_day": -1, "acts": 0, "marriage": ""}
	return feuds[key]


func feud_between(d, o):
	if d.surname == o.surname:
		return null
	var f = feuds.get(FamilySource.pair_key(d.surname, o.surname))
	if f == null or f["ended"]:
		return null
	return f


## d learns o's family, and the old history kicks in (§29b-bis).
func _learn(d, o, r: Dictionary, at_start: bool) -> void:
	var ks: Dictionary = kin.st(d)
	if ks["knows"].has(o.id):
		return
	ks["knows"][o.id] = true
	if not d.has_method("rel_to"):
		return
	var rr: Dictionary = d.rel_to(o.id)
	var how := "" if at_start else "%s hears the gossip: %s is one of the %s family. " % [kin.link(d), o.short_name(), o.surname]
	match String(r["kind"]):
		"fought_together":
			Why.shift(d, o, "affection", clampf(float(rr["affection"]) + 0.25, -1.0, 1.0), "our families fought side by side")
			Why.shift(d, o, "respect", float(rr["respect"]) + 0.15, "our families fought side by side")
			if not at_start:
				d.say("Our grandfathers held the bridge together!")
			kin.feed("%s%s greets %s warmly: their families fought side by side." % [how, kin.link(d), kin.link(o)], not at_start)
		"allied":
			Why.shift(d, o, "affection", clampf(float(rr["affection"]) + 0.2, -1.0, 1.0), "our families are allies")
			kin.feed("%s%s treats %s almost like a cousin (allied families)." % [how, kin.link(d), kin.link(o)], not at_start)
		"owes_gratitude":
			if String(r.get("debtor", "")) == d.surname:
				Why.shift(d, o, "respect", float(rr["respect"]) + 0.2, "my family owes theirs")
				Why.shift(d, o, "affection", clampf(float(rr["affection"]) + 0.1, -1.0, 1.0), "my family owes theirs")
				kin.feed("%s%s feels obliged to %s: the %s family owes the %s family a great debt." % [how, kin.link(d), kin.link(o), d.surname, o.surname], not at_start)
		"like_minded":
			Why.shift(d, o, "affection", clampf(float(rr["affection"]) + 0.08, -1.0, 1.0), "our families think alike")
		"same_region":
			Why.shift(d, o, "affection", clampf(float(rr["affection"]) + 0.05, -1.0, 1.0), "we come from the same region")
			if not at_start:
				d.say("You also from %s? Finally somebody who cook properly!" % o.home)
		"rivals":
			Why.shift(d, o, "grudge", clampf(float(rr["grudge"]) + 0.1, 0.0, 1.0), "our families are rivals")
			kin.feed("%s%s eyes %s competitively (old family rivals)." % [how, kin.link(d), kin.link(o)], false)
		"feud":
			var i: float = float(r.get("intensity", 0.4))
			var f = feud_between(d, o)
			if f != null:
				i = float(f["intensity"])
			var g: float = (0.12 + 0.35 * i) * (0.5 + kin.tv(d, "pride"))
			if kin.tv(d, "kindness") > 0.7:
				g *= 0.5
			if at_start:
				Why.shift(d, o, "grudge", clampf(float(rr["grudge"]) + g, 0.0, 1.0), "there is a feud between our families")
				kin.feed("%s arrives already distrusting %s: the %s and %s families have a blood feud." % [kin.link(d), kin.link(o), d.surname, o.surname], false)
			else:
				d.add_grudge(o, g, "is a %s, and we remember what the %s did" % [o.surname, o.surname])
				kin.feed("%s[b]%s now knows %s is a %s.[/b] Their families have a blood feud." % [how, kin.link(d), kin.link(o), o.surname], true)


# ---------------------------------------------------------------- clock

func tick_hour() -> void:
	var m: float = sim.minute_of_day()
	if m < 300.0 or m > 1260.0:
		return
	for pair in unknown.duplicate():
		var d = sim.by_id.get(pair[0])
		var o = sim.by_id.get(pair[1])
		if d == null or o == null or not kin.present(d) or not kin.present(o):
			continue
		if rng.randf() < 0.05 + 0.05 * kin.tv(d, "curiosity"):
			unknown.erase(pair)
			_learn(d, o, kin.families.relation(d.surname, o.surname), false)
	_accidental_feuds()


func tick10() -> void:
	_save_lives()
	_shared_enemy()


func new_day() -> void:
	for f in feuds.values():
		if f["ended"]:
			continue
		var sides := _sides(f)
		if sides[0].is_empty() or sides[1].is_empty():
			continue
		# Hard-liners at home keep it alive by letter.
		for side in sides:
			for d in side:
				if rng.randf() < 0.03 + 0.07 * float(f["intensity"]):
					var other: String = f["b"] if d.surname == f["a"] else f["a"]
					var fam: Dictionary = kin.families.family_of(d)
					kin.letters.compose(d, "feud_pressure", {"text": "%s writes: Remember what the %s did. Do not eat at their table. Do not shame us." % [fam.get("hardliner", "Your uncle"), other]})


func step(_m: float) -> void:
	var m: float = sim.minute_of_day()
	if m >= 422.0 and m < 700.0 and sim._once("kin_feud_breakfast"):
		_act_all("breakfast")
	if m >= 900.0 and m < 1000.0 and sim._once("kin_feud_afternoon"):
		_act_all("afternoon")
	if m >= 960.0 and m < 1100.0 and sim._once("kin_mediation"):
		for f in feuds.values():
			if int(f["mediation_day"]) == sim.day() and not f["ended"]:
				_mediate(f)


# ---------------------------------------------------------------- who does what

func _sides(f: Dictionary) -> Array:
	var a: Array = sim.cast.filter(func(d): return d.surname == f["a"] and kin.able(d))
	var b: Array = sim.cast.filter(func(d): return d.surname == f["b"] and kin.able(d))
	return [a, b]


func stance(d, f: Dictionary) -> String:
	var push: float = float(kin.st(d).get("feud_push", 0.0))
	if kin.tv(d, "kindness") > 0.65 or (kin.tv(d, "piety") > 0.7 and kin.tv(d, "temper") < 0.5):
		if push < 0.4:
			return "peace"
	var p: float = kin.tv(d, "pride") * 0.4 + kin.tv(d, "temper") * 0.3 + (1.0 - kin.tv(d, "kindness")) * 0.3 + float(f["intensity"]) * 0.3 - 0.15 + push
	if p > 0.6:
		return "pursue"
	if kin.tv(d, "kindness") > 0.5 and float(f["intensity"]) < 0.5:
		return "peace"
	return "avoid"


func _stubborn(d) -> bool:
	return kin.tv(d, "pride") > 0.85 and kin.tv(d, "kindness") < 0.2


func _act_all(slot: String) -> void:
	for f in feuds.values():
		if f["ended"]:
			continue
		var sides := _sides(f)
		if sides[0].is_empty() or sides[1].is_empty():
			continue
		for i in 2:
			for d in sides[i]:
				var t = sides[1 - i][rng.randi_range(0, sides[1 - i].size() - 1)]
				if _played(d):
					continue   # the player keeps (or ends) their family's feud themselves
				match stance(d, f):
					"pursue":
						if rng.randf() < 0.05 + 0.25 * float(f["intensity"]):
							_escalate(f, d, t, slot)
					"peace":
						if rng.randf() < 0.12:
							_reconcile(f, d, t, slot)
					_:
						if rng.randf() < 0.1:
							kin.feed("%s keeps to the far side of the courtyard from %s." % [kin.link(d), kin.link(t)], false)


## The player's own character: feud acts are theirs to choose, not rolled for them.
func _played(d) -> bool:
	return sim.get("mode") != null and not sim.mode.watch and d == sim.mode.player


func _raise(f: Dictionary, amount: float) -> void:
	f["intensity"] = clampf(float(f["intensity"]) + amount, 0.0, 1.0)
	f["acts"] = int(f["acts"]) + 1


func _escalate(f: Dictionary, d, t, slot: String) -> void:
	var options: Array = ["cold"]
	if slot == "breakfast":
		options.append_array(["insult", "insult"])
	if not d.challenged.has(t.id) and float(d.rel_to(t.id)["grudge"]) >= 0.35 and kin.tv(d, "courage") > 0.4:
		options.append("duel")
	if d.scheme.is_empty() and kin.tv(d, "honesty") < 0.5 and t.items.any(func(it): return it["location"] == "chest"):
		options.append("heirloom")
	options.append("rumour")
	var act: String = options[rng.randi_range(0, options.size() - 1)]
	match act:
		"cold":
			kin.feed("%s stands up and moves tables when %s sits down. \"I do not eat with %ss.\"" % [kin.link(d), kin.link(t), t.surname], true)
			t.add_grudge(d, 0.06, "refused to eat at my table")
			_raise(f, 0.02)
		"insult":
			kin.feed("[b]At breakfast %s insults the whole %s family[/b] to %s's face. The refectory goes silent." % [kin.link(d), t.surname, kin.link(t)], true)
			t.face -= 0.1
			t.add_grudge(d, 0.15, "insulted my family in front of everyone")
			for o in sim.cast:
				if o != d and o != t:
					var r: Dictionary = o.rel_to(d.id)
					Why.shift(o, d, "respect", float(r["respect"]) - 0.03, "refused to eat beside somebody")
			f["insults"][d.id] = int(f["insults"].get(d.id, 0)) + 1
			_raise(f, 0.05)
			if int(f["insults"][d.id]) >= 3:
				_prior_warns(d, t)
		"duel":
			kin.feed("%s calls out %s: the %s family's honour demands it." % [kin.link(d), kin.link(t), d.surname], true)
			sim.combat.issue_challenge(d, t)
			_raise(f, 0.06)
		"heirloom":
			d.scheme = {"type": "steal", "target": t.id, "stage": "waiting", "motive": "feud"}
			kin.feed("%s decides the %s family should know what it is to lose something. (Theft for the feud.)" % [kin.link(d), t.surname], false)
			_raise(f, 0.04)
		"rumour":
			kin.feed("%s whispers that %s cheats at chores and should be expelled." % [kin.link(d), kin.link(t)], false)
			for o in sim.cast:
				if o != d and o != t and rng.randf() < 0.3:
					var r: Dictionary = o.rel_to(t.id)
					Why.shift(o, t, "respect", float(r["respect"]) - 0.05, "was insulted in front of me")
			_raise(f, 0.03)
	kin.memo(d, "Stood up for the %s family against %s." % [d.surname, t.short_name()], 0.5)
	if rng.randf() < 0.1:
		var fam: Dictionary = kin.families.family_of(d)
		kin.letters.compose(d, "praise", {"text": "%s writes: We hear you have not forgotten the %s. Good. Your grandfather would be proud." % [fam.get("hardliner", "Uncle"), t.surname]})


func _prior_warns(d, t) -> void:
	var prior = null
	for o in sim.cast:
		if o.role == "prior":
			prior = o
	var who: String = kin.link(prior) if prior != null else "The Prior"
	kin.feed("[b]%s stops %s in the courtyard:[/b] \"The temple is neutral ground. Leave your family's quarrels at the gate.\" (Precepts, §12)" % [who, kin.link(d)], true)
	d.face -= 0.1
	kin.mood(d, -0.15)
	kin.notify("feud_warning", {"offender": d.id, "victim": t.id})


func _gain(f: Dictionary, sn: String, amount: float, who) -> void:
	var p: Dictionary = f["peace"]
	var cap := 9.0
	for d in sim.cast:
		if d.surname == sn and _stubborn(d):
			cap = 0.9
	var before: float = float(p.get(sn, 0.0))
	p[sn] = minf(cap, before + amount)
	if cap < 9.0 and before + amount > cap and before < cap + 0.001:
		var hold = null
		for d in sim.cast:
			if d.surname == sn and _stubborn(d):
				hold = d
		if hold != null:
			kin.feed("%s will not hear of peace with the %s. \"Never. Not while I live.\"" % [kin.link(hold), f["b"] if sn == f["a"] else f["a"]], true)
	# Hard-liners back home are not pleased.
	if who != null and amount > 0.0 and rng.randf() < 0.15 and int(kin.st(who).get("traitor_day", -9)) < sim.day() - 3:
		kin.st(who)["traitor_day"] = sim.day()
		var fam: Dictionary = kin.families.family_of(who)
		kin.letters.compose(who, "traitor", {"text": "%s writes: We hear you are making friends with the %s. Have you forgotten everything? Traitor." % [fam.get("hardliner", "Uncle"), f["b"] if sn == f["a"] else f["a"]]})
	_check_end(f)


func _reconcile(f: Dictionary, d, t, slot: String) -> void:
	var options: Array = []
	if slot == "breakfast" and not f.get("apologised", {}).has(d.id):
		options.append("apology")
	if int(f["mediation_day"]) < sim.day() - 4:
		options.append("mediation")
	var pair := "%d-%d" % [mini(d.id, t.id), maxi(d.id, t.id)]
	if float(d.rel_to(t.id)["affection"]) >= 0.5 and float(t.rel_to(d.id)["affection"]) >= 0.5 and not f.get("sworn", {}).has(pair):
		options.append_array(["siblings", "siblings"])
	if String(f["marriage"]) == "" and kin.st(d)["writing"] == null:
		options.append("marriage")
	var heir = _held_heirloom(d, t)
	if heir != null:
		options = ["return"]
	if options.is_empty():
		return
	var act: String = options[rng.randi_range(0, options.size() - 1)]
	match act:
		"apology":
			kin.feed("[b]%s bows before %s at breakfast[/b] and apologises for everything the %s family ever did. It costs face. People notice." % [kin.link(d), kin.link(t), d.surname], true)
			d.face -= 0.2
			if not f.has("apologised"):
				f["apologised"] = {}
			f["apologised"][d.id] = true
			_gain(f, d.surname, 0.2, d)
			if stance(t, f) == "pursue" and kin.tv(t, "pride") > 0.75:
				kin.feed("%s turns away without a word." % kin.link(t), true)
			else:
				var r: Dictionary = t.rel_to(d.id)
				Why.shift(t, d, "grudge", maxf(0.0, float(r["grudge"]) - 0.2), "they made peace with me")
				Why.shift(t, d, "respect", float(r["respect"]) + 0.15, "they made peace with me")
				_gain(f, t.surname, 0.1, t)
		"mediation":
			f["mediation_day"] = sim.day() + 1
			kin.feed("%s asks the Prior to mediate between the %s and %s families." % [kin.link(d), f["a"], f["b"]], true)
			kin.notice("mediation", "MEDIATION", "the Prior",
				"MEDIATION. Tomorrow, Hour of the Monkey, in the courtyard: the %s family and the %s family will talk, with witnesses. Please to bring calm face." % [f["a"], f["b"]])
		"siblings":
			kin.feed("[b]%s and %s swear sworn siblinghood[/b] under the old pine, a %s and a %s. Witnesses clap, unsure." % [kin.link(d), kin.link(t), d.surname, t.surname], true)
			if not f.has("sworn"):
				f["sworn"] = {}
			f["sworn"][pair] = true
			d.add_affection(t, 0.2, "we swore to end the feud")
			t.add_affection(d, 0.2, "we swore to end the feud")
			_gain(f, d.surname, 0.4, d)
			_gain(f, t.surname, 0.4, t)
		"marriage":
			f["marriage"] = "proposed"
			kin.letters.write_home(d, "Could the families not end this with a marriage? The %s family has a cousin of age, I hear." % t.surname, "marriage_proposal")
			kin.st(d)["proposal_key"] = f["key"]
			kin.feed("%s writes home proposing a marriage between the %s and %s families." % [kin.link(d), d.surname, t.surname], true)
		"return":
			heir["location"] = "chest"
			heir["missed"] = false
			d.scheme.clear()
			kin.feed("[b]%s returns %s's %s[/b], taken for the feud, and asks forgiveness." % [kin.link(d), kin.link(t), heir["name"]], true)
			t.add_affection(d, 0.15, "returned what was taken in the feud")
			_gain(f, d.surname, 0.5, d)
			_gain(f, t.surname, 0.25, t)


func _held_heirloom(d, t):
	if d.scheme.get("motive", "") != "feud" or int(d.scheme.get("target", -1)) != t.id:
		return null
	for it in t.items:
		if String(it["location"]).begins_with("hidden"):
			return it
	return null


func _mediate(f: Dictionary) -> void:
	var sides := _sides(f)
	if sides[0].is_empty() or sides[1].is_empty():
		return
	var prior = null
	for o in sim.cast:
		if o.role == "prior" and kin.able(o):
			prior = o
	var kind_sum := 0.0
	var n := 0
	var hard := false
	for side in sides:
		for d in side:
			kind_sum += kin.tv(d, "kindness")
			n += 1
			if stance(d, f) == "pursue" and kin.tv(d, "pride") > 0.8:
				hard = true
	var p: float = 0.3 + 0.4 * kind_sum / maxf(1.0, float(n)) + (0.2 * kin.tv(prior, "piety") if prior != null else 0.0) - (0.3 if hard else 0.0)
	kin.feed("[b]Mediation in the courtyard.[/b] %s sits between the %s and the %s. Half the temple pretends to sweep nearby." % [kin.link(prior) if prior != null else "An Elder", f["a"], f["b"]], true)
	if rng.randf() < p:
		kin.feed("After a long silence, both sides bow. Tea is poured. Nobody throws it.", true)
		_gain(f, f["a"], 0.35, sides[0][0])
		_gain(f, f["b"], 0.35, sides[1][0])
	else:
		kin.feed("The mediation ends with shouting about a well, three generations ago.", true)
		_raise(f, 0.05)
	kin.notify("mediation", {"a": f["a"], "b": f["b"]})


func _check_end(f: Dictionary) -> void:
	if f["ended"]:
		return
	if float(f["peace"].get(f["a"], 0.0)) < 1.0 or float(f["peace"].get(f["b"], 0.0)) < 1.0:
		return
	f["ended"] = true
	f["intensity"] = 0.0
	var text := "The %s-%s feud was ended at the mountain temple, Day %d." % [f["a"], f["b"], sim.day()]
	kin.families.record(f["a"], f["b"], "reconciled", 0.0, text)
	kin.chronicle(text)
	kin.feed("[b]The feud between the %s and %s families is over.[/b] It will be remembered in both houses." % [f["a"], f["b"]], true)
	kin.notice("peace", "PEACE", "the Prior", "PEACE. The %s and %s families is no more enemy. Old grudge, please to leave at gate with sandals." % [f["a"], f["b"]])
	var sides := _sides(f)
	for d in sides[0]:
		for o in sides[1]:
			for pair in [[d, o], [o, d]]:
				var r: Dictionary = pair[0].rel_to(pair[1].id)
				Why.shift(pair[0], pair[1], "grudge", maxf(0.0, float(r["grudge"]) - 0.4), "the feud is over")
				Why.shift(pair[0], pair[1], "affection", clampf(float(r["affection"]) + 0.15, -1.0, 1.0), "the feud is over")


# ---------------------------------------------------------------- saving a life, a shared enemy

func _save_lives() -> void:
	for f in feuds.values():
		if f["ended"]:
			continue
		for t in sim.cast:
			if not t.down or (t.surname != f["a"] and t.surname != f["b"]):
				continue
			var k := "%d:%d" % [sim.day(), t.id]
			if _helped.has(k):
				continue
			var other: String = f["b"] if t.surname == f["a"] else f["a"]
			for d in sim.cast:
				if d.surname != other or not kin.able(d):
					continue
				if absi(d.tile.x - t.tile.x) + absi(d.tile.y - t.tile.y) > 8:
					continue
				if rng.randf() < 0.2 + 0.5 * kin.tv(d, "kindness") + 0.2 * kin.tv(d, "courage"):
					_helped[k] = true
					t.heal_some(0.15)
					t.add_affection(d, 0.35, "saved my life")
					kin.memo(t, "%s, a %s, saved my life." % [d.short_name(), d.surname], 1.0)
					kin.feed("[b]%s, a %s, kneels by the fallen %s and binds their wounds.[/b] Everyone sees it." % [kin.link(d), d.surname, kin.link(t)], true)
					_gain(f, d.surname, 0.45, d)
					_gain(f, t.surname, 0.5, t)
					break


func _shared_enemy() -> void:
	var active: bool = sim.combat.beast_active()
	if active:
		for d in sim.cast:
			if d.goal_key == "fight_beast" or d.activity == "fight_beast":
				_beast_fighters[d.id] = d
	elif _beast_was_active:
		for f in feuds.values():
			if f["ended"]:
				continue
			var a: Array = _beast_fighters.values().filter(func(d): return d.surname == f["a"])
			var b: Array = _beast_fighters.values().filter(func(d): return d.surname == f["b"])
			if not a.is_empty() and not b.is_empty():
				kin.feed("[b]%s and %s fought the beast shoulder to shoulder.[/b] Hard to hate someone who guarded your back." % [kin.link(a[0]), kin.link(b[0])], true)
				a[0].add_affection(b[0], 0.15, "we fought the beast shoulder to shoulder")
				b[0].add_affection(a[0], 0.15, "we fought the beast shoulder to shoulder")
				_gain(f, f["a"], 0.25, a[0])
				_gain(f, f["b"], 0.25, b[0])
		_beast_fighters.clear()
	_beast_was_active = active


# ---------------------------------------------------------------- accidents and deaths

func _accidental_feuds() -> void:
	for d in sim.cast:
		for oid in d.rel.keys():
			var o = sim.by_id.get(oid)
			if o == null or o.surname == d.surname or not kin.present(o):
				continue
			if float(d.rel[oid]["grudge"]) >= 0.8:
				accident(d, o, "a grudge that grew too big to keep inside the temple", 0.25)
		for item_id in d.suspects.keys():
			var s = sim.by_id.get(d.suspects[item_id])
			if s != null and s.surname != d.surname:
				accident(s, d, "a theft", 0.3)


## A new feud between two families that had no history (§29c "escalate by accident").
func accident(a, b, why: String, intensity: float) -> void:
	if a.surname == b.surname:
		return
	var key := FamilySource.pair_key(a.surname, b.surname)
	if _accidents.has(key):
		return
	var r: Dictionary = kin.families.relation(a.surname, b.surname)
	if String(r.get("kind", "")) == "feud":
		var f = feuds.get(key)
		if f != null and not f["ended"]:
			_raise(f, intensity * 0.3)
		_accidents[key] = true
		return
	_accidents[key] = true
	var text := "A feud began between the %s and %s families at the mountain temple, over %s (%s and %s)." % [a.surname, b.surname, why, a.short_name(), b.short_name()]
	var nr: Dictionary = kin.families.record(a.surname, b.surname, "feud", intensity, text)
	var f := _ensure_feud(a.surname, b.surname, nr)
	f["intensity"] = intensity
	f["story"] = text
	f["ended"] = false
	kin.chronicle(text)
	kin.feed("[b]A new feud:[/b] word of %s reaches both families. The %s and %s families are now enemies." % [why, a.surname, b.surname], true)
	for d in [a, b]:
		if kin.present(d):
			kin.memo(d, "Our family is now at feud with the %s family." % (b.surname if d == a else a.surname), 0.8)


func on_death(d, cause: String, killer) -> void:
	if killer == null or not ("surname" in killer) or killer.surname == d.surname:
		return
	var f = feud_between(d, killer)
	if f != null:
		_raise(f, 0.4)
		kin.feed("Blood has been spilled. The %s-%s feud burns hotter than ever." % [d.surname, killer.surname], true)
	else:
		accident(killer, d, "a death (%s)" % cause, 0.8)


# ---------------------------------------------------------------- letters

func on_letter(l: Dictionary, d) -> void:
	var ks: Dictionary = kin.st(d)
	match String(l["kind"]):
		"feud_pressure":
			ks["feud_push"] = float(ks.get("feud_push", 0.0)) + 0.15
			kin.mood(d, -0.05)
			kin.feed("%s reads a letter from home reminding them of the family feud." % kin.link(d), false)
		"traitor":
			ks["feud_push"] = float(ks.get("feud_push", 0.0)) + 0.1
			kin.mood(d, -0.2)
			for f in feuds.values():
				if not f["ended"] and (f["a"] == d.surname or f["b"] == d.surname):
					f["peace"][d.surname] = maxf(0.0, float(f["peace"].get(d.surname, 0.0)) - 0.1)
			kin.feed("%s's family calls them a traitor for making peace. They read it twice and put it face down." % kin.link(d), true)
		"praise":
			ks["feud_push"] = float(ks.get("feud_push", 0.0)) + 0.05
			kin.mood(d, 0.1)
		"marriage_answer":
			var f = feuds.get(String(l.get("feud_key", "")))
			if f == null:
				return
			if bool(l.get("accept", false)):
				f["marriage"] = "agreed"
				kin.feed("[b]Both families agree to a marriage![/b] A %s cousin will wed a %s cousin. %s reads it out loud, grinning." % [f["a"], f["b"], kin.link(d)], true)
				kin.notice("engagement", "ENGAGEMENT", "the families %s and %s" % [f["a"], f["b"]], "ENGAGEMENT. The %s family and the %s family will join by marriage at the new year. Peace, and also banquet." % [f["a"], f["b"]])
				_gain(f, f["a"], 0.45, null)
				_gain(f, f["b"], 0.45, null)
			else:
				f["marriage"] = "refused"
				kin.feed("%s's family will not hear of a marriage with the %s." % [kin.link(d), f["b"] if d.surname == f["a"] else f["a"]], true)


## The family has received a letter the disciple wrote; some need an answer.
func on_reply_sent(l: Dictionary, d) -> void:
	if l["kind"] != "marriage_proposal":
		return
	var key: String = kin.st(d).get("proposal_key", "")
	var f = feuds.get(key)
	if f == null:
		return
	var accept := rng.randf() < 0.65 - 0.4 * float(f["intensity"])
	var ans: Dictionary = kin.letters.compose(d, "marriage_answer", {"text": "About the marriage with the %s: %s" % [f["b"] if d.surname == f["a"] else f["a"], "after much shouting, yes." if accept else "never. Do not ask again."]})
	if not ans.is_empty():
		ans["accept"] = accept
		ans["feud_key"] = key


# ---------------------------------------------------------------- watch-mode nudge

func nudge() -> void:
	var open: Array = feuds.values().filter(func(f): return not f["ended"] and not _sides(f)[0].is_empty() and not _sides(f)[1].is_empty())
	if not open.is_empty():
		var f: Dictionary = open[rng.randi_range(0, open.size() - 1)]
		_raise(f, 0.25)
		kin.feed("(Nudge) Letters arrive for every %s and %s in the temple, full of old blood. The feud burns hotter." % [f["a"], f["b"]], true)
		_act_all("breakfast")
		return
	var pool: Array = sim.cast.filter(func(d): return d.role == "outer" and kin.able(d))
	if pool.size() < 2:
		return
	var a = pool[rng.randi_range(0, pool.size() - 1)]
	var b = pool[rng.randi_range(0, pool.size() - 1)]
	if a != b:
		accident(a, b, "an insult at breakfast", 0.35)


# ---------------------------------------------------------------- inspect

func describe_links(d) -> String:
	var s := ""
	var ks: Dictionary = kin.st(d)
	for o in sim.cast:
		if o == d or o.surname == d.surname:
			continue
		if not sim.all_seeing and not ks["knows"].has(o.id):
			continue
		var r: Dictionary = kin.families.relation(d.surname, o.surname)
		var lbl := FamilySource.relation_label(r)
		if lbl == "":
			continue
		s += "  %s: %s\n" % [o.short_name(), lbl]
		if sim.all_seeing:
			var f = feud_between(d, o)
			if f != null:
				s += "    [color=#ff9070]stance: %s, intensity %.2f, peace %s %.1f / %s %.1f[/color]\n" % [stance(d, f), f["intensity"], f["a"], f["peace"].get(f["a"], 0.0), f["b"], f["peace"].get(f["b"], 0.0)]
	if s == "":
		return ""
	return "  [b]Family links:[/b]\n" + s
