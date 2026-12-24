extends RefCounted
## The Hall of Discipline (systems-map.md §12): this temple's generated Precepts, the Ledger of
## Faults, the Investigator, complaints, hearings before the judge, fault marks and punishments.
##
## Every Season writes its own law: which precepts exist, how strict the Hall is, what each tier
## of fault costs, how much proof a conviction needs, whether a search needs the Elder's seal,
## whether duels are honourable or forbidden, and whether a false accuser wears the punishment
## (the old rule of "reverse sitting", 反坐).
##
## The judge is the Prior (acting Discipline Elder). The Investigator is generated from the cast,
## and is not always honest. Judges are biased by who they like (§12 point 4).

const Why = preload("res://scripts/why/why.gd")
const TempleMap = preload("res://scripts/temple_map.gd")

const NUMERALS := ["First", "Second", "Third", "Fourth", "Fifth", "Sixth", "Seventh", "Eighth", "Ninth", "Tenth", "Eleventh"]

## Precept pool. "tier" is the default; strict temples may raise a tier. "always" ones are in every code.
const PRECEPTS := [
	{"id": "theft", "tier": "serious", "always": true, "text": ["Not to take what is not given. Not even one pickle.", "What is not yours, do not let it visit your sleeve."]},
	{"id": "brawl", "tier": "serious", "always": true, "text": ["Fists is for training yard, not for brothers.", "Who strike a brother in anger, strike his own merit."]},
	{"id": "false_accusation", "tier": "serious", "text": ["Who accuse without proof, wear the punishment himself.", "A false tongue is cut by its own words."]},
	{"id": "duel", "tier": "serious", "text": ["No duel between disciples. Sword is for demons, not brothers.", "Challenge is pride. Pride is forbidden. Very simple."]},
	{"id": "slack", "tier": "minor", "text": ["Who sleep in chore time, sweep twice tomorrow.", "Broom is not a pillow."]},
	{"id": "dirty_room", "tier": "minor", "text": ["Duty room must be clean like a monk head.", "Dust left behind is laziness wearing a disguise."]},
	{"id": "late_prayer", "tier": "minor", "text": ["Absent from morning prayer is absent from Heaven.", "The bell is ring for you. Yes, you."]},
	{"id": "wine", "tier": "serious", "text": ["No wine, no meat. Not even on birthday.", "Wine jar in the woodshed is still wine jar."]},
	{"id": "lying", "tier": "minor", "text": ["Lie to the Elder, tongue become heavy.", "Truth before the Hall, even when it bite."]},
]

## What the focus adds to the law: flavour precepts that set the tone of this temple.
const FOCUS_PRECEPTS := {
	"buddha": "Do not touch the Great Buddha. Not even to dust, except the incense keeper.",
	"sword": "No blade is drawn inside the Hall of the Sealed Sword. The Sword is jealous.",
	"lamp": "Let the Lotus Lamp never gutter. Who let it, sit in the dark one night.",
	"pearl": "Do not wish on the Dragon Pearl for selfish things. It is listening.",
	"bell": "Do not ring the Thunder Bell for fun. Last time, the roof come off.",
}

const PUNISHMENTS := {
	"minor": [
		{"kind": "kneel", "mins": 60.0, "text": "kneel in the courtyard for one hour"},
		{"kind": "copy", "mins": 60.0, "text": "copy the Precepts until the brush cries"},
		{"kind": "sweep", "mins": 45.0, "text": "sweep the Hall a second time"},
	],
	"serious": [
		{"kind": "cave", "mins": 600.0, "text": "reflect in the Reflection Cave until the next dawn"},
		{"kind": "buckets", "mins": 120.0, "text": "kneel two hours holding water buckets"},
		{"kind": "reprimand", "mins": 0.0, "text": "a public reprimand and the loss of merit"},
	],
	"grave": [
		{"kind": "expel", "mins": 0.0, "text": "expulsion down the mountain"},
		{"kind": "cave", "mins": 1800.0, "text": "a long confinement in the Reflection Cave"},
	],
}

const HEARING_START := 1110.0   # Hour of the Rooster, after supper
const HEARING_END := 1150.0
var GATE := Vector2i(22, 28)          # the mountain path (to the Reflection Cave, or home)
var COMPLAINT := Vector2i(20, 15)     # the Hall's complaint box beside the notice board
var JUDGE_SPOT := Vector2i(23, 13)
var ACCUSER_SPOT := Vector2i(19, 16)
var ACCUSED_SPOT := Vector2i(23, 16)

const BARKS := {
	"kneel_mock": ["Ha! Knees is learning the Way.", "Comfortable down there?"],
	"kneel_pity": ["Here, a little water. Do not tell.", "Courage, brother. Only one more hour."],
	"serve": ["Knees is now part of the courtyard.", "Precepts... are very... long..."],
	"judge_guilty": ["The Hall has decided. Guilty.", "Evidence is speak loud. Guilty."],
	"judge_free": ["Not enough proof. Go, and be better.", "The Hall find no fault. Accuser, think before speak."],
	"accused_plead": ["I did not! Somebody put it there!", "Heaven is my witness!"],
	"confess": ["I confess. I am small person.", "Yes. Was me. Face is gone already."],
	"expelled": ["Mother... I am coming home.", "This temple will regret!"],
	"investigate": ["Open the chest, please.", "Hm. Interesting dust."],
	"fault": ["Mark is written. Do better tomorrow.", "The Ledger remember everything."],
}

var sim
var rng: RandomNumberGenerator
var precepts: Array = []          # {id, tier, text, number}
var rules := {}
var punish := {}                  # tier -> punishment dict
var ledger := {}                  # id -> {marks, serious, merit, status, history}
var cases: Array = []
var sentences := {}               # id -> Array of {kind, mins, text}
var confined := {}                # id -> release minute
var judge = null
var investigator = null
var stats := {"faults": 0, "cases": 0, "guilty": 0, "acquitted": 0, "wrongful": 0, "expelled": 0, "false_accusations": 0, "confined": 0}
var _case_id := 0
var _duels_seen := {}
var robe_excursions := {}  # person -> whether the Hall has marked this outdoor excursion


## Nearest walkable tile to a hand-made-map coordinate, so fixed spots survive generated layouts.
func _near(t: Vector2i) -> Vector2i:
	var m = sim.map
	if m.walkable(t):
		return t
	for r in range(1, 12):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if absi(dx) + absi(dy) == r and m.walkable(t + Vector2i(dx, dy)):
					return t + Vector2i(dx, dy)
	return m.BOARD_FRONT


## For people who join after setup (the player character).
func register(d) -> void:
	if not ledger.has(d.id):
		ledger[d.id] = {"marks": 0, "serious": 0, "merit": 0, "status": "clean", "history": []}


func setup(s) -> void:
	sim = s
	rng = s.rng
	var b: Vector2i = s.map.BOARD_FRONT   # the hand-made spots hang off the notice board
	GATE = s.map.GATE_INSIDE
	COMPLAINT = _near(b + Vector2i(-1, 0))
	JUDGE_SPOT = _near(b + Vector2i(2, -2))
	ACCUSER_SPOT = _near(b + Vector2i(-2, 1))
	ACCUSED_SPOT = _near(b + Vector2i(2, 1))
	for d in sim.cast:
		ledger[d.id] = {"marks": 0, "serious": 0, "merit": 0, "status": "clean", "history": []}
		if d.role == "prior":
			judge = d
	_generate_law()
	_pick_investigator()
	_post_precepts()


# ---------------------------------------------------------------- generated law

## Separate deterministic draw so this rule does not reshuffle the existing temple.
static func requires_outdoor_robe(seed_value: int) -> bool:
	var draw := RandomNumberGenerator.new()
	draw.seed = seed_value ^ 0x524f4245
	return draw.randf() < 0.99


func _generate_law() -> void:
	var strict: float = rng.randf()
	if judge != null:
		strict = clampf(strict * 0.6 + judge.tv("piety") * 0.2 + (1.0 - judge.tv("kindness")) * 0.2, 0.0, 1.0)
	rules = {
		"strictness": strict,
		"proof": 1.4 + strict * 1.0 if rng.randf() < 0.5 else 2.2,   # evidence needed to convict
		"two_witnesses": rng.randf() < 0.4,
		"search_needs_seal": rng.randf() < 0.6,
		"reflect_false": rng.randf() < 0.5,
		"duels_ok": rng.randf() < 0.55,
		"marks_to_serious": 3 if strict < 0.6 else 2,
		"serious_to_grave": 4 if strict < 0.7 else 3,
		"mercy": rng.randf() < 0.7,        # confession lightens the sentence
		"grave_theft_value": 4 if strict > 0.5 else 99,
	}
	if rules["two_witnesses"]:
		rules["proof"] = maxf(float(rules["proof"]), 2.0)
	for p in PRECEPTS:
		var include: bool = p.get("always", false)
		match p["id"]:
			"false_accusation":
				include = rules["reflect_false"]
			"duel":
				include = not rules["duels_ok"]
			"late_prayer":
				include = strict > 0.55 and rng.randf() < 0.7
			_:
				if not include:
					include = rng.randf() < 0.4 + strict * 0.5
		if include:
			var texts: Array = p["text"]
			var tier: String = p["tier"]
			if tier == "minor" and strict > 0.85 and p["id"] == "slack":
				tier = "serious"
			precepts.append({"id": p["id"], "tier": tier, "text": texts[rng.randi_range(0, texts.size() - 1)]})
	Seeded.shuffle(precepts, rng)
	var focus_id: String = sim.focus.get("id", "buddha")
	precepts.append({"id": "focus", "tier": "grave", "text": FOCUS_PRECEPTS.get(focus_id, FOCUS_PRECEPTS["buddha"])})
	rules["outdoor_robes_required"] = requires_outdoor_robe(sim.season_seed)
	if rules.outdoor_robes_required:
		precepts.append({"id": "outdoor_robe", "tier": "minor", "text": "Before leaving the buildings, don your robes. Do not appear in the open grounds in undergarments."})
	for i in precepts.size():
		precepts[i]["number"] = NUMERALS[mini(i, NUMERALS.size() - 1)]
	for tier in PUNISHMENTS.keys():
		var opts: Array = PUNISHMENTS[tier]
		var pick: int = rng.randi_range(0, opts.size() - 1)
		if tier == "grave":
			pick = 0 if strict > 0.45 else 1
		punish[tier] = opts[pick]


func has_precept(id: String) -> bool:
	for p in precepts:
		if p["id"] == id:
			return true
	return false


func precept(id: String) -> Dictionary:
	for p in precepts:
		if p["id"] == id:
			return p
	return {}


func _pick_investigator() -> void:
	var best = null
	var best_s := -INF
	for d in sim.cast:
		if d.role == "prior":
			continue
		var s: float = d.tv("curiosity") * 0.5 + d.tv("diligence") * 0.3 + (0.3 if d.role != "outer" else 0.0) + rng.randf() * 0.3
		if s > best_s:
			best_s = s
			best = d
	investigator = best
	if investigator != null:
		investigator.hall = "Hall of Discipline (Investigator)"
		sim.log_event("%s serves the Hall of Discipline as its Investigator this Season." % sim.link(investigator), true)


func _strictness_word() -> String:
	var s: float = rules["strictness"]
	if s > 0.75:
		return "iron"
	if s > 0.45:
		return "firm"
	return "gentle"


func _post_precepts() -> void:
	var t := "PRECEPTS OF THE HALL OF DISCIPLINE. Read, remember, obey.\n"
	for p in precepts:
		t += "  %s Precept (%s fault): %s\n" % [p["number"], p["tier"], p["text"]]
	t += "Punishments:  minor, %s.  serious, %s.  grave, %s.\n" % [punish["minor"]["text"], punish["serious"]["text"], punish["grave"]["text"]]
	t += "%d minor marks make a serious fault. To inspect a disciple’s chest, %s. To convict, the Hall need %s.\n" % [
		rules["marks_to_serious"], "the Investigator must first receive the Discipline Elder’s seal" if rules["search_needs_seal"] else "the Hall’s Investigator may act on their own authority",
		"two voices or hard proof" if rules["two_witnesses"] else "good evidence"]
	if rules["mercy"]:
		t += "Who confess, the Hall is gentle with."
	sim.notices.append({"kind": "precepts", "title": "PRECEPTS", "by": "the Hall of Discipline", "text": t})
	sim.notices_version += 1
	sim.log_event("The Hall of Discipline posts this temple's %d Precepts. The Hall is %s this Season%s." % [precepts.size(), _strictness_word(),
		"; duels are forbidden" if not rules["duels_ok"] else "; honourable duels are allowed"], true)


func complaint_spot() -> Vector2i:
	return COMPLAINT if sim.map.walkable(COMPLAINT) else sim.map.BOARD_FRONT


## How much this temple pushes victims toward the Hall instead of their fists.
func report_bias() -> float:
	return float(rules.get("strictness", 0.5)) * 0.2


func pick(kind: String) -> String:
	var options: Array = BARKS.get(kind, ["..."])
	return options[rng.randi_range(0, options.size() - 1)]


# ---------------------------------------------------------------- per-minute upkeep

func step(_m: float) -> void:
	_minute()   # main.gd steps the sim in whole game minutes


func _minute() -> void:
	var now: float = sim.total_minutes
	var mod: float = sim.minute_of_day()
	if sim.live_confrontations:
		for id in sentences:
			var d = sim.by_id.get(id)
			if d != null and serving_sentence(d) and d.path.is_empty() and d.plan.is_empty() and d.activity == "":
				start_sentence(d)
	# Release from the Reflection Cave.
	for id in confined.keys():
		if now >= float(confined[id]):
			_release(sim.by_id[id])
	# Hearings.
	for c in cases:
		if sim.calmer_season_enabled and c["status"] in ["investigating", "ready"] and sim.by_id[c["accused"]].dead:
			_close_for_death(c)
		if c["status"] in ["investigating", "ready"] and int(c["day"]) == sim.day() and mod >= HEARING_START + 8.0 and mod < HEARING_END and _present(judge):
			_hold_hearing(c)
	_check_outdoor_robes()
	if int(now) % 5 != 0:
		return
	_patrol()
	if absf(mod - 690.0) < 0.5:
		_check_duty_rooms()
	if absf(mod - 362.0) < 0.5 and has_precept("late_prayer"):
		_check_prayer()
	_check_duels()
	_kneel_onlookers()


func new_day() -> void:
	# Hearings set for today go on the day's schedule.
	for c in cases:
		if c["status"] in ["investigating", "ready"] and int(c["day"]) < sim.day():
			c["day"] = sim.day()
		if c["status"] in ["investigating", "ready"] and int(c["day"]) == sim.day():
			_add_hearing_event(c)


func _add_hearing_event(c: Dictionary) -> void:
	var id: String = "hearing%d" % c["id"]
	if not sim.event_by_id(id).is_empty():
		return
	sim.events_today.append({"id": id, "name": "Hearing: %s accused of %s" % [sim.by_id[c["accused"]].short_name(), c["charge_text"]],
		"kind": "hearing", "start": HEARING_START, "end": HEARING_END, "room": "courtyard", "case": c["id"]})


## Nobody is left to judge: the case ends and its hearing comes off the day's schedule.
func _close_for_death(c: Dictionary) -> void:
	c["status"] = "closed"
	ledger[c["accused"]]["status"] = "case closed"
	sim.events_today = sim.events_today.filter(func(ev): return ev["id"] != "hearing%d" % c["id"])
	sim.log_event("The Hall closes the case against %s, who has died." % sim.link(sim.by_id[c["accused"]]), true)
	_update_ledger_notice()


# ---------------------------------------------------------------- faults (minor ones are handled on the spot)

## Records a fault against d. Returns true if this temple's law cares.
func fault(d, precept_id: String, why: String, tier_override: String = "") -> bool:
	if not has_precept(precept_id) or d.get("gone"):
		return false
	var p: Dictionary = precept(precept_id)
	var tier: String = tier_override if tier_override != "" else p["tier"]
	var L: Dictionary = ledger[d.id]
	stats["faults"] += 1
	L["history"].append("Day %d: %s (%s fault)" % [sim.day(), why, tier])
	d.add_memory("A %s fault in the Ledger: %s." % [tier, why], 0.6)
	d.mood = maxf(-1.0, d.mood - 0.15)
	if tier == "minor":
		L["marks"] = int(L["marks"]) + 1
		sim.log_event("The Hall marks a minor fault against %s: %s. (%d marks)" % [sim.link(d), why, L["marks"]], true)
		if int(L["marks"]) >= int(rules["marks_to_serious"]):
			L["marks"] = 0
			sim.log_event("Too many marks! %s's faults add up to a serious one." % sim.link(d), true)
			_sentence(d, "serious", "too many faults", false, false)
		else:
			_sentence(d, "minor", why)
	else:
		_sentence(d, tier, why)
	_update_ledger_notice()
	return true


## A misdeed an Elder was told about (word.gd) or saw: written in the Ledger and punished on the
## spot, whether or not this temple's Precepts name it. Returns true if the culprit is expelled.
func punish_offence(d, tier: String, why: String, expel := false) -> bool:
	if d.get("gone") or d.get("dead") == true:
		return false
	register(d)
	var L: Dictionary = ledger[d.id]
	stats["faults"] += 1
	L["history"].append("Day %d: %s (%s fault)" % [sim.day(), why, tier])
	d.add_memory("Disciplined for %s." % why, 0.8)
	d.mood = maxf(-1.0, d.mood - {"minor": 0.15, "serious": 0.3, "grave": 0.5}[tier])
	var out := false
	if expel:
		_dock(d, 5)
		d.face -= 0.4
		sim.log_event("Sentence for %s (%s): [b]expulsion down the mountain[/b]." % [sim.link(d), why], true)
		sentences[d.id] = [{"kind": "expel", "mins": 0.0, "text": "expulsion down the mountain"}]
		out = true
	elif tier == "minor":
		L["marks"] = int(L["marks"]) + 1
		if int(L["marks"]) >= int(rules["marks_to_serious"]):
			L["marks"] = 0
			sim.log_event("Too many marks! %s's faults add up to a serious one." % sim.link(d), true)
			_sentence(d, "serious", "too many faults", false, false)
		else:
			_sentence(d, "minor", why)
	else:
		_sentence(d, tier, why)
		if not sentences.get(d.id, []).is_empty() and sentences[d.id][-1]["kind"] == "expel":
			out = true
	_update_ledger_notice()
	if d.get("controlled") == true:
		start_sentence(d)
	return out


func serving_sentence(d) -> bool:
	return sim.live_confrontations and d.goal_key == "law_serve" and not d.down and not d.gone and not d.dead \
		and d.fight == null and d.rescuer == null and not sentences.get(d.id, []).is_empty()


## Start the sentence after the ruling, including for a controlled disciple.
func start_sentence(d) -> void:
	if not sentences.has(d.id) or sentences[d.id].is_empty():
		return
	var steps := _plan_serve(d)
	if steps.is_empty():
		return
	d._abort()
	if sim.live_confrontations:
		d.goal_key = "law_serve"
		if d.get("controlled") == true:
			d.pos = d.block_pos()   # walk from the journaled spot, which is all a loaded game knows
	d.plan = steps
	d._next_step()
	if sim.ui != null and d.get("controlled") == true:
		sim.ui.toast("Your sentence: %s." % sentences[d.id][0]["text"], 7.0)


## A merit penalty lands in the Ledger and on the merit rank exams use (progression.gd).
func _dock(d, n: int) -> void:
	ledger[d.id]["merit"] = int(ledger[d.id]["merit"]) - n
	d.merit = maxf(0.0, d.merit - float(n))


func _sentence(d, tier: String, why: String, mercy := false, counts := true) -> void:
	var L: Dictionary = ledger[d.id]
	if tier == "serious" and counts:
		L["serious"] = int(L["serious"]) + 1
		_dock(d, 2)
		if int(L["serious"]) >= int(rules["serious_to_grave"]):
			L["serious"] = 0
			sim.log_event("%s has too many serious faults. The Hall treats it as grave." % sim.link(d), true)
			tier = "grave"
	if tier == "grave":
		_dock(d, 5)
	var pun: Dictionary = punish[tier].duplicate()
	if mercy and float(pun["mins"]) > 0.0:
		pun["mins"] = float(pun["mins"]) * 0.5
		pun["text"] += " (halved for confessing)"
	if mercy and pun["kind"] == "expel":
		pun = punish["serious"].duplicate()
		pun["text"] += " (spared expulsion for confessing)"
	d.face -= {"minor": 0.05, "serious": 0.2, "grave": 0.4}[tier]
	sim.log_event("Sentence for %s (%s): %s." % [sim.link(d), why, pun["text"]], true)
	match pun["kind"]:
		"reprimand":
			d.face -= 0.2
			d.say("(head bowed very low)")
			L["status"] = "reprimanded"
		_:
			if not sentences.has(d.id):
				sentences[d.id] = []
			sentences[d.id].append(pun)
			L["status"] = "serving: " + pun["kind"]


# ---------------------------------------------------------------- what the Hall notices on its own

func _watchers() -> Array:
	var out: Array = []
	for w in [judge, investigator]:
		if w != null and not w.get("gone") and not w.asleep and not w.is_down():
			out.append(w)
	return out


## Law follows the actual worn item and location, not a sprite or assumed outfit.
func _check_outdoor_robes() -> void:
	if not has_precept("outdoor_robe"):
		return
	for d in sim.cast:
		if d.dead or d.gone or sim.gear.robes.has(d.id) or not sim.map.walkable(d.tile) or sim.map.is_indoor_floor(d.tile):
			robe_excursions.erase(d.id)
			continue
		if d.asleep or d.is_down() or d.fight != null:
			continue
		if not robe_excursions.has(d.id):
			robe_excursions[d.id] = false
			if d.get("controlled") == true:
				sim.ui.toast("The Precepts require robes in the open grounds.")
		if robe_excursions[d.id]:
			continue
		for w in _watchers():
			if w == d or w.dead or w.fight != null or sim.crime.dist(w.tile, d.tile) > 5 or not sim.map.in_view(w.tile, d.tile):
				continue
			w.say("Disciple, where are your robes?")
			if fault(d, "outdoor_robe", "appeared in the open grounds without a robe before " + w.short_name()):
				robe_excursions[d.id] = true
			break


## A spare must actually exist in the disciple's own bed chest.
func _spare_robe(d) -> int:
	var fallback := -1
	for it in sim.wardrobe.stored.get(d.id, []):
		if it.kind != "robe":
			continue
		if it.wear < sim.wardrobe.WEAR_MINUTES:
			return it.uid
		if fallback == -1:
			fallback = it.uid
	return fallback


func _dress_at_chest(d) -> void:
	if sim.gear.robes.has(d.id) or d.tile != d.bed_tile:
		return
	var uid := _spare_robe(d)
	if uid >= 0 and sim.wardrobe.wear(d, uid):
		sim.log_event("%s puts on a robe at their chest." % sim.link(d), false)


func _patrol() -> void:
	if not has_precept("slack"):
		return
	for w in _watchers():
		for d in sim.cast:
			if d == w or d.activity != "nap" or d.get("gone"):
				continue
			if absi(d.tile.x - w.tile.x) + absi(d.tile.y - w.tile.y) > 5 or rng.randf() < 0.5:
				continue
			# A corrupt or fond watcher looks the other way.
			if w.tv("honesty") < 0.3 or float(w.rel_to(d.id)["affection"]) > 0.4:
				continue
			if _once("slack:%d" % d.id):
				w.say("You! Broom is not a pillow!")
				sim.log_event("%s catches %s napping during chores." % [sim.link(w), sim.link(d)], true)
				fault(d, "slack", "caught napping during chores")


func _check_duty_rooms() -> void:
	if not has_precept("dirty_room"):
		return
	for d in sim.cast:
		if d.role != "outer" or d.duty_room == "" or d.chores_done or d.get("gone"):
			continue
		if sim.map.room_avg_dust(d.duty_room) > 0.5 and _once("dirty:%d" % d.id):
			fault(d, "dirty_room", "left the %s dusty" % sim.map.room_name(d.duty_room))


func _check_prayer() -> void:
	for d in sim.cast:
		if d.role != "outer" or d.get("gone") or d.attending.get("prayer", false):
			continue
		if sentences.has(d.id) or confined.has(d.id):
			continue
		if rng.randf() < 0.5 and _once("prayer:%d" % d.id):
			fault(d, "late_prayer", "absent from morning prayer")


func _check_duels() -> void:
	if not has_precept("duel"):
		return
	for ev in sim.events_today:
		if ev["kind"] == "duel" and ev.get("started", false) and not _duels_seen.has(ev["id"]):
			_duels_seen[ev["id"]] = true
			for id in [ev["a"], ev["b"]]:
				fault(sim.by_id[id], "duel", "fought a forbidden duel")


func _once(key: String) -> bool:
	var k := "%d:law:%s" % [sim.day(), key]
	if sim.fired.has(k):
		return false
	sim.fired[k] = true
	return true


func brawl(a, b, audience: Array) -> void:
	if sim.get("word") != null:   # onlookers carry it to an Elder themselves (word.gd)
		for w in audience:
			sim.word.witness(w, a, "brawl", "brawling with %s" % b.short_name(), b)
			sim.word.witness(w, b, "brawl", "brawling with %s" % a.short_name(), a)
		return
	var seen := false
	for w in audience:
		if w == judge or w == investigator or (w.tv("honesty") > 0.55 and rng.randf() < 0.6):
			seen = true
	if not seen:
		sim.log_event("Nobody reports the scuffle between %s and %s." % [sim.link(a), sim.link(b)], false)
		return
	fault(a, "brawl", "brawling with %s" % b.short_name())
	fault(b, "brawl", "brawling with %s" % a.short_name())


func caught_red_handed(thief, catcher, victim, it: Dictionary) -> void:
	ledger[thief.id]["status"] = "caught"
	var tier: String = "grave" if int(it["value"]) >= int(rules["grave_theft_value"]) else precept("theft").get("tier", "serious")
	fault(thief, "theft", "caught stealing %s's %s" % [victim.short_name(), it["name"]], tier)


# ---------------------------------------------------------------- complaints and investigation

func file_case(accuser, accused, charge: String, it, evidence: Array, false_claim: bool) -> void:
	for c in cases:
		if c["status"] in ["investigating", "ready"] and c["accused"] == accused.id and c["charge"] == charge and c["item"] == it:
			for e in evidence:
				if e not in c.evidence:
					c.evidence.append(e.duplicate(true))
			return
	_case_id += 1
	stats["cases"] += 1
	var charge_text: String = charge
	if charge == "theft" and it != null:
		var own = sim.by_id.get(int(it.get("owner", -1)))
		charge_text = "stealing %s's %s" % [own.short_name(), it["name"]] if own != null else "stealing the temple's %s" % it["name"]
	elif charge == "manual":
		charge_text = "stealing a secret manual"
	elif charge == "wine":
		charge_text = "drinking wine in the woodshed"
	elif charge == "meat":
		charge_text = "eating meat behind the Refectory"
	elif charge == "slack":
		charge_text = "sleeping through chores"
	var dnum: int = sim.day() + (1 if sim.minute_of_day() > HEARING_START - 90.0 else 0)
	var c := {"id": _case_id, "charge": charge, "charge_text": charge_text, "accuser": accuser.id, "accused": accused.id, "item": it,
		"evidence": evidence.duplicate(true), "status": "investigating", "day": dnum, "searched": false, "false": false_claim, "found": false,
		"rec": sim.crime.latest_record(it) if it != null else {}, "interviewed": [], "leads": [], "checked_stashes": [], "discovery": {}}   # word.gd may settle this theft first
	cases.append(c)
	ledger[accused.id]["status"] = "accused"
	accuser.say("I bring this to the Hall.")
	sim.notices.append({"kind": "case", "title": "COMPLAINT", "by": "the Hall of Discipline",
		"text": "COMPLAINT. %s accuse %s of %s. The Hall will hear it at the Hour of the Rooster (6:30 p.m.), %s. Witnesses, come speak." % [
			accuser.full_title(), accused.full_title(), charge_text, "today" if dnum == sim.day() else "tomorrow"]})
	sim.notices_version += 1
	sim.log_event("[b]%s files a complaint[/b] with the Hall of Discipline: %s is accused of %s. Hearing %s." % [sim.link(accuser), sim.link(accused), charge_text,
		"this evening" if dnum == sim.day() else "tomorrow evening"], true)
	if dnum == sim.day():
		_add_hearing_event(c)
	_ask_player_plea(c, accused)


## The player's character is accused: how they plead is the player's choice, not a roll.
func _ask_player_plea(c: Dictionary, accused) -> void:
	if sim.get("mode") == null or not sim.mode.has_method("offer_decision"):
		return
	var at: float = float(int(c["day"]) - 1) * 1440.0 + HEARING_START
	var mercy: String = " The Precepts show mercy to those who confess." if rules["mercy"] else ""
	var lying: String = " Lying to the Hall is a fault of its own." if has_precept("lying") else ""
	var confess := "Confess at the hearing"
	var deny := "Deny the charge"
	if c["false"] or (not c.rec.is_empty() and c.rec.thief != accused.id):
		confess = "[LIE] " + confess
	elif not c.rec.is_empty() and c.rec.thief == accused.id:
		deny = "[LIE] " + deny
	if sim.mode.offer_decision(accused, "plea:%d" % int(c["id"]), "You are accused",
			"%s accuses you of %s. The Hall sits at 6:30 p.m. %s.%s%s How will you plead?" % [
				sim.by_id[c["accuser"]].short_name(), c["charge_text"], "today" if int(c["day"]) == sim.day() else "tomorrow", mercy, lying],
			[[confess, func(): c["plea"] = "confess"], [deny, func(): c["plea"] = "deny"]], at, 1):
		c["plea"] = "deny"   # until you decide


## A false accusation (the ladder's ugliest rung): report someone for a fault they never did.
func false_accusation(d, target) -> void:
	var charges: Array = []
	for id in ["wine", "slack"]:
		if has_precept(id):
			charges.append(id)
	if charges.is_empty() or target.role == "prior":
		return
	stats["false_accusations"] += 1
	var charge: String = charges[rng.randi_range(0, charges.size() - 1)]
	d.scheme = {}
	d.add_memory("Reported %s to the Hall. Let them sweat." % target.short_name(), 0.8)
	sim.log_event("%s decides to accuse %s of something they never did." % [sim.link(d), sim.link(target)], false)
	file_case(d, target, charge, null, [{"kind": "testimony", "text": "%s says they saw it" % d.short_name(), "weight": 0.8, "who": target.id, "witness": d.id}], true)


## Someone who believes a rumour may take it to the Hall themselves (an honest, mistaken accuser).
func maybe_report_rumour(listener, subject, b: Dictionary) -> void:
	if not has_precept(b.get("charge", "")) or listener.role == "prior" or subject.role == "prior":
		return
	if listener.tv("piety") > 0.7 and listener.tv("honesty") > 0.6 and rng.randf() < 0.25:
		sim.log_event("%s believes the story and takes it to the Hall." % sim.link(listener), false)
		file_case(listener, subject, b["charge"], null, [{"kind": "hearsay", "text": "everyone is saying it (%s)" % b["source"], "weight": 0.4}], true)


func _case_by_id(id: int) -> Dictionary:
	for c in cases:
		if c["id"] == id:
			return c
	return {}


## Goals the Hall adds to people's minds: investigating, attending hearings, serving sentences.
func candidates(d, night: bool) -> Array:
	var c: Array = []
	if d.get("gone"):
		return c
	var m: float = sim.minute_of_day()
	# Dress before leaving the dormitory. Actual emergencies retain priority.
	if has_precept("outdoor_robe") and d.get("controlled") != true and not sim.gear.robes.has(d.id) and _spare_robe(d) >= 0 and not sim.combat.beast_active():
		if not night or not sim.map.is_indoor_floor(d.tile):
			c.append({"key": "law_dress", "score": 1.04})
	# Serving a sentence.
	if sentences.has(d.id) and not sentences[d.id].is_empty():
		var pun: Dictionary = sentences[d.id][0]
		match pun["kind"]:
			"cave", "expel":
				c.append({"key": "law_serve", "score": 1.6})
			_:
				if not night and m >= 780.0 and m < 1250.0:
					c.append({"key": "law_serve", "score": 1.3})
	# The Investigator works open cases.
	var inv = investigator if investigator != null and not investigator.get("gone") else judge
	if d == inv and not night:
		for cs in cases:
			if cs["status"] == "investigating" and cs["charge"] == "theft":
				c.append({"key": "law_investigate:%d" % cs["id"], "score": 0.99})
				break
	# Hearings.
	for ev in sim.events_today:
		if ev["kind"] != "hearing" or m < float(ev["start"]) - 25.0 or m >= float(ev["end"]):
			continue
		var cs := _case_by_id(ev["case"])
		if cs.is_empty() or cs["status"] == "closed":
			continue
		if d == judge or d.id == cs["accuser"] or d.id == cs["accused"]:
			c.append({"key": "law_hearing:%d" % cs["id"], "score": 1.08})
		elif d.tv("curiosity") + d.tv("sociability") > 0.9:
			c.append({"key": "law_hearing:%d" % cs["id"], "score": 0.93})
	return c


func make_plan(d, key: String) -> Array:
	if key == "law_dress":
		return [{"walk": d.bed_tile, "text": "Returning to put on robes"},
			{"act": "look", "mins": 1.0, "text": "Putting on a robe", "done": _dress_at_chest.bind(d)}]
	if key == "law_serve":
		return _plan_serve(d)
	if key.begins_with("law_investigate:"):
		var cs := _case_by_id(int(key.split(":")[1]))
		if cs.is_empty():
			return []
		return _investigation_plan(d, cs)
	if key.begins_with("law_hearing:"):
		var cs := _case_by_id(int(key.split(":")[1]))
		if cs.is_empty():
			return []
		var spot := _hearing_spot(d, cs)
		return [{"walk": spot, "text": "Going to the hearing"},
			{"act": "hearing", "until": HEARING_END, "text": "At the hearing", "done": _left_hearing.bind(d)}]
	return []


func _hearing_spot(d, cs: Dictionary) -> Vector2i:
	var spot: Vector2i
	if d == judge:
		spot = JUDGE_SPOT
	elif d.id == cs["accuser"]:
		spot = ACCUSER_SPOT
	elif d.id == cs["accused"]:
		spot = ACCUSED_SPOT
	else:
		spot = _near(sim.map.BOARD_FRONT + Vector2i(-4 + (d.id * 3) % 10, 3 + (d.id % 2)))
	if not sim.map.walkable(spot):
		spot = sim.map.BOARD_FRONT
	return spot


func _left_hearing(_d) -> void:
	pass


## Investigations are separate map actions. A recollection is a lead, not a
## search result, and discovery survives later changes in the object's custody.
func _ready_actor(d) -> bool:
	return d != null and sim.crime.active(d) and not d.asleep and d.fight == null


func _present(d) -> bool:
	if not _ready_actor(d) or not _ready_actor(judge):
		return false
	if d == judge:
		return sim.crime.dist(d.tile, JUDGE_SPOT) <= 1
	return sim.crime.dist(d.tile, judge.tile) <= 6 and sim.map.in_view(d.tile, judge.tile)


func _investigation_plan(inv, cs: Dictionary) -> Array:
	var accused = sim.by_id[cs.accused]
	if not cs.searched:
		if rules.search_needs_seal and inv != judge and not cs.get("seal_granted", false):
			if not _ready_actor(judge):
				return []
			return [inv._approach_step(judge.tile, judge, "Seeking the Discipline Elder’s seal", 1),
				{"act": "chat", "mins": 2.0, "text": "Petitioning the Elder", "done": _request_seal.bind(inv, cs)}]
		return [{"walk": accused.bed_tile, "text": "Going to search " + accused.short_name() + "'s things"},
			{"act": "search", "mins": 6.0, "text": "Searching chest and bedding", "done": _search_accused.bind(inv, cs)}]
	for lead in cs.leads:
		if lead.stash in cs.checked_stashes:
			continue
		for st in sim.crime.stashes:
			if st.id == lead.stash:
				return [{"walk": st.tile, "text": "Following a witness's lead"},
					{"act": "search", "mins": 5.0, "text": "Searching " + st.name, "done": _search_lead.bind(inv, cs, lead, st)}]
	# Approach people, not a global scan for someone with the answer.
	var nearest = null
	for o in sim.cast:
		if o == inv or o.id == cs.accused or o.id in cs.interviewed or not _ready_actor(o):
			continue
		if nearest == null or sim.crime.dist(inv.tile, o.tile) < sim.crime.dist(inv.tile, nearest.tile):
			nearest = o
	if nearest == null or cs.interviewed.size() >= 6:
		cs.status = "ready"
		return []
	return [inv._approach_step(nearest.tile, nearest, "Asking about the missing keepsake", 1),
		{"act": "chat", "mins": 2.0, "text": "Interviewing " + nearest.short_name(), "done": _interview.bind(inv, cs, nearest)}]


func _interview(inv, cs: Dictionary, witness) -> void:
	if cs.status != "investigating" or witness.id in cs.interviewed or not _ready_actor(inv) or not _ready_actor(witness):
		return
	if sim.crime.dist(inv.tile, witness.tile) > 1 or not sim.map.in_view(inv.tile, witness.tile):
		return
	cs.interviewed.append(witness.id)
	var it = cs.item
	if it == null:
		return
	var testimony: Dictionary = witness.beliefs.get("theft:%d" % it.id, {})
	if testimony.get("source", "") == "saw it":
		var subject: int = testimony.thief
		if not cs.evidence.any(func(e): return e.get("witness", -1) == witness.id):
			cs.evidence.append({"kind": "testimony", "who": subject, "witness": witness.id, "weight": 1.0 if subject == cs.accused else -1.0, "text": "%s said they saw %s take the item" % [witness.short_name(), sim.by_id[subject].short_name()]})
	for observation in sim.conversations.encounters.inspections.values():
		if observation.observer == witness.id and observation.item_id == it.item_id and observation.theft == cs.rec.get("id", -2):
			cs.evidence.append({"kind": "possession", "text": "%s inspected the marked item carried by %s" % [witness.short_name(), sim.by_id[observation.holder].short_name()], "weight": 0.0, "observation": observation.duplicate()})
	var b: Dictionary = witness.beliefs.get("stash:%d" % it.id, {})
	if b.is_empty() or b.get("source") != "saw it":
		return
	if not sim.crime.stashes.any(func(st): return st.id == b.get("stash", "")):
		return
	cs.leads.append({"stash": b.stash, "who": b.who, "witness": witness.id, "minute": sim.total_minutes})
	sim.log_event("%s tells %s they saw %s near %s." % [sim.link(witness), sim.link(inv), sim.by_id[b.who].short_name(), b.where], true)


func _request_seal(inv, cs: Dictionary) -> void:
	if cs.status != "investigating" or cs.searched or cs.get("seal_granted", false) or not _ready_actor(inv) or not _ready_actor(judge):
		return
	if sim.crime.dist(inv.tile, judge.tile) > 1 or not sim.map.in_view(inv.tile, judge.tile):
		return
	var accused = sim.by_id[cs.accused]
	var fond: float = float(judge.rel_to(accused.id).affection) - float(judge.rel_to(cs.accuser).affection)
	if rng.randf() < 0.15 + fond:
		sim.log_event("%s withholds the Hall’s seal to inspect %s's belongings." % [sim.link(judge), sim.link(accused)], true)
		cs.status = "ready"
		return
	cs.seal_granted = true
	sim.log_event("%s grants %s the Hall’s seal to inspect %s's belongings." % [sim.link(judge), sim.link(inv), sim.link(accused)], true)


func _search_accused(inv, cs: Dictionary) -> void:
	var accused = sim.by_id[cs.accused]
	if cs.searched or cs.status != "investigating" or not _ready_actor(inv) or inv.tile != accused.bed_tile:
		return
	if rules.search_needs_seal and inv != judge and not cs.get("seal_granted", false):
		return
	cs.searched = true
	var it = cs.item
	for spot in ["chest:%d" % accused.id, "mattress:%d" % accused.id]:
		var container: String = spot if spot.begins_with("chest:") else "stash:" + spot
		if it != null and sim.crime.keepsake_at(it, container):
			_discover(inv, cs, container, accused.bed_tile, 3.0, accused.id)
			return
	sim.log_event("%s searches %s's chest and bedding and finds no matching item." % [sim.link(inv), sim.link(accused)], true)
	cs.evidence.append({"kind": "search", "text": "no matching item in the accused's chest or bedding", "weight": 0.0})


func _search_lead(inv, cs: Dictionary, lead: Dictionary, st: Dictionary) -> void:
	if cs.status != "investigating" or not _ready_actor(inv) or inv.tile != st.tile or lead not in cs.leads or st.id in cs.checked_stashes:
		return
	cs.checked_stashes.append(st.id)
	var container: String = "stash:" + st.id
	if cs.item != null and sim.crime.keepsake_at(cs.item, container):
		_discover(inv, cs, container, st.tile, 2.0 if lead.who == cs.accused else 0.0, lead.who)
	else:
		sim.log_event("%s searches %s and finds no matching item." % [sim.link(inv), st.name], true)


func _discover(inv, cs: Dictionary, container: String, tile: Vector2i, weight: float, subject: int) -> void:
	var it = cs.item
	var accused = sim.by_id[cs.accused]
	var corrupt: bool = inv.id == accused.id or (not cs.rec.is_empty() and cs.rec.thief == inv.id) or (inv.tv("honesty") < 0.25 and float(inv.rel_to(accused.id).affection) > 0.3)
	cs.status = "ready"
	if corrupt:
		sim.log_event("%s finds the %s and conceals the discovery. (Corrupt!)" % [sim.link(inv), it.name], false)
		return
	cs.discovery = {"item_id": it.item_id, "container": container, "tile": tile, "minute": sim.total_minutes, "investigator": inv.id, "subject": subject}
	cs.found = weight > 0.0
	cs.evidence.append({"kind": "found" if weight > 0.0 else "search", "text": "the matching %s was found at %s" % [it.name, container], "weight": weight, "discovery": cs.discovery.duplicate()})
	sim.log_event("%s finds the marked %s at the search site." % [sim.link(inv), it.name], true)
	if sim.crime.collect_keepsake(inv, it, container):
		sim.crime.ground_returns[inv.id] = it.id
		sim.log_event("%s takes the recovered %s into their pouch for return." % [sim.link(inv), it.name], true)
	else:
		sim.log_event("%s leaves the %s at the search site; it was not confiscated." % [sim.link(inv), it.name], true)


# ---------------------------------------------------------------- the hearing

func _hold_hearing(cs: Dictionary) -> void:
	cs["status"] = "closed"
	var accused = sim.by_id[cs["accused"]]
	var accuser = sim.by_id[cs["accuser"]]
	if bool(cs.get("rec", {}).get("judged", false)):
		# An Elder already judged this theft on a witness's word (word.gd): one crime, one punishment.
		sim.log_event("The Hall sets aside %s's complaint against %s: an Elder has already judged the matter." % [sim.link(accuser), sim.link(accused)], true)
		return
	var it = cs["item"]
	# The theft as it was when filed: a stash found and returned since then closes the record, not the truth.
	var rec: Dictionary = cs.get("rec", {}) if not cs.get("rec", {}).is_empty() else (sim.crime.record_for(it) if it != null else {})
	var truly_guilty: bool = (not rec.is_empty() and int(rec["thief"]) == accused.id) and not cs["false"]
	var j = judge
	sim.log_event("[b]The Hall of Discipline sits.[/b] %s is accused of %s by %s." % [sim.link(accused), cs["charge_text"], sim.link(accuser)], true)
	var score := 0.0
	var voices := 0
	var spoken_by := []
	for e in cs["evidence"]:
		var w: float = float(e.get("weight", 0.5))
		if e["kind"] in ["witness", "testimony", "hearsay"] and e.has("who") and int(e["who"]) != accused.id and w >= 0.0:
			continue   # points at someone else
		if e.has("witness"):
			if e.witness in spoken_by:
				continue
			spoken_by.append(e.witness)
		score += w
		if w > 0.0 and e["kind"] in ["witness", "testimony", "found", "flour", "confession"]:
			voices += 1
		sim.log_event("  Evidence: %s." % e["text"], true)
	# Witnesses speak.
	if it != null:
		for o in sim.cast:
			var b: Dictionary = o.beliefs.get("theft:%d" % it["id"], {})
			if b.is_empty() or o == accuser or o.id == cs["accused"] or not _present(o) or o.id in spoken_by:
				continue
			if int(b["thief"]) != accused.id:
				if b["source"] == "saw it":
					score -= 1.0
					sim.log_event("  %s testifies they saw someone else: %s." % [sim.link(o), sim.by_id[b["thief"]].short_name()], true)
				continue
			var lie: bool = o.tv("honesty") < 0.35 and float(o.rel_to(accused.id)["affection"]) > 0.2
			if lie:
				sim.log_event("  %s says they saw nothing at all. (A lie, to protect a friend.)" % sim.link(o), true)
				continue
			var w2: float = 1.0 if b["source"] == "saw it" else 0.4
			score += w2
			voices += 1 if w2 >= 1.0 else 0
			sim.log_event("  %s %s: %s." % [sim.link(o), "testifies" if w2 >= 1.0 else "repeats hearsay", "I saw %s take it" % accused.given_name if w2 >= 1.0 else "I heard %s took it" % accused.given_name], true)
	# The accused speaks: guilty people may confess; the framed protest.
	var confessed := false
	if not _present(accused):
		sim.log_event("  The accused is not present; no plea is heard.", true)
	var plea: String = str(cs.get("plea", "")) if _present(accused) else ""
	if plea != "":
		confessed = plea == "confess"   # the player chose
		if confessed:
			accused.say(pick("confess"))
			sim.log_event("  %s confesses." % sim.link(accused), true)
	elif truly_guilty and _present(accused):
		var c: float = accused.tv("honesty") * 0.5 + (0.3 if score >= 2.5 else 0.0) + accused.tv("piety") * 0.2 - accused.tv("pride") * 0.2
		if rng.randf() < c:
			confessed = true
			accused.say(pick("confess"))
			sim.log_event("  %s confesses." % sim.link(accused), true)
	if not confessed and _present(accused):
		accused.say(pick("accused_plead"))
		sim.log_event("  %s denies everything." % sim.link(accused), true)
	# The judge's heart (§12): who they like, who they respect, who has face.
	var bias := 0.0
	if j != null and not j.get("gone"):
		bias = 0.8 * (float(j.rel_to(accuser.id)["affection"]) - float(j.rel_to(accused.id)["affection"])) \
			+ 0.5 * (float(j.rel_to(accuser.id)["respect"]) - float(j.rel_to(accused.id)["respect"])) \
			+ 0.3 * (accuser.face - accused.face)
	var need: float = rules["proof"]
	if rules["two_witnesses"] and voices < 2 and not cs["found"]:
		need += 0.8
	if rng.randf() < accused.fortune * 2.0:
		score -= 0.4
	var absent: bool = not _present(accused)
	if absent:
		score += 0.3
	var guilty: bool = confessed or (score + bias >= need)
	sim.log_event("  (the Hall weighs evidence %.1f, the judge's heart %+.1f, against %.1f needed)" % [score, bias, need], false)
	if guilty:
		stats["guilty"] += 1
		if not truly_guilty:
			stats["wrongful"] += 1
		if j != null:
			j.say(pick("judge_guilty"))
		sim.conversations.news.happened("guilty", [accused.id], accused.tile, str(cs["charge_text"]))
		sim.log_event("[b]GUILTY.[/b] %s is found guilty of %s.%s" % [sim.link(accused), cs["charge_text"], "" if truly_guilty else " (They did not do it.)"], true)
		if not truly_guilty:
			sim.log_event("An innocent is punished. %s" % ("The real thief smiles." if not rec.is_empty() else "The liar is pleased."), false)
		accused.add_grudge(accuser, 0.3 if truly_guilty else 0.6, "took me before the Hall")
		accuser.face += 0.1
		var tier: String = precept(cs["charge"]).get("tier", "serious")
		if cs["charge"] == "theft" and it != null and int(it["value"]) >= int(rules["grave_theft_value"]):
			tier = "grave"
		if not confessed and has_precept("lying") and truly_guilty:
			fault(accused, "lying", "lied to the Hall")
		ledger[accused.id]["status"] = "guilty"
		_sentence(accused, tier, cs["charge_text"], confessed and rules["mercy"])
		# A verdict never moves an object. Only a real recovery/return action does.
		if it != null and not cs.found and not sim.crime.keepsake_at(it, sim.item_world.chest_of(it.owner)) and not sim.crime.keepsake_at(it, sim.item_world.worn_by(it.owner)):
			sim.log_event("The Hall orders %s to repay the missing %s's worth in merit." % [sim.link(accused), it.name], true)
			_dock(accused, int(it.value))
		if not rec.is_empty() and truly_guilty:
			rec["judged"] = true
		accused.scheme = {}
	else:
		stats["acquitted"] += 1
		if j != null:
			j.say(pick("judge_free"))
		sim.conversations.news.happened("cleared", [accused.id], accused.tile, str(cs["charge_text"]))
		sim.log_event("[b]NOT GUILTY.[/b] %s walks free.%s" % [sim.link(accused), " (They did it.)" if truly_guilty else ""], true)
		ledger[accused.id]["status"] = "cleared"
		accuser.face -= 0.2
		accused.add_grudge(accuser, 0.4, "accused me before the whole temple")
		if has_precept("false_accusation") and score < need * 0.5:
			sim.log_event("By the Precept against false accusation, %s wears the punishment instead." % sim.link(accuser), true)
			fault(accuser, "false_accusation", "accusing %s without proof" % accused.short_name())
	_update_ledger_notice()
	sim.notices = sim.notices.filter(func(n): return not (n["kind"] == "case" and n["text"].contains(accused.full_title()) and n["text"].contains(cs["charge_text"])))
	sim.notices.append({"kind": "judgment", "title": "JUDGMENT", "by": "the Hall of Discipline",
		"text": "JUDGMENT. %s, accused of %s: %s. %s" % [accused.full_title(), cs["charge_text"], "GUILTY" if guilty else "not guilty",
			"Let all remember the Precepts." if guilty else "The accuser should be more careful with mouth."]})
	sim.notices_version += 1
	for ev in sim.events_today:
		if ev.get("case", -1) == cs["id"]:
			ev["resolved"] = true
	for d in sim.cast:
		if d.goal_key == "law_hearing:%d" % cs["id"] and d.activity == "hearing":
			d.activity_left = minf(d.activity_left, 3.0)


func _update_ledger_notice() -> void:
	var t := "LEDGER OF FAULTS. The Hall forget nothing.\n"
	var any := false
	for d in sim.cast:
		var L: Dictionary = ledger[d.id]
		if L["history"].is_empty() and L["status"] == "clean":
			continue
		any = true
		t += "  %s: %s, %d marks, merit %d. Last: %s\n" % [d.short_name(), L["status"], L["marks"], L["merit"],
			L["history"][-1] if not L["history"].is_empty() else "-"]
	if not any:
		return
	sim.notices = sim.notices.filter(func(n): return n["kind"] != "ledger")
	sim.notices.append({"kind": "ledger", "title": "LEDGER OF FAULTS", "by": "the Hall of Discipline", "text": t})
	sim.notices_version += 1


# ---------------------------------------------------------------- serving a sentence

func _plan_serve(d) -> Array:
	var pun: Dictionary = sentences[d.id][0]
	match pun["kind"]:
		"kneel", "buckets":
			var spot := _near(sim.map.BOARD_FRONT + Vector2i(-4 + (d.id * 2) % 10, -4))
			if not sim.map.walkable(spot):
				spot = sim.map.BOARD_FRONT
			var mins: float = minf(float(pun["mins"]), 60.0)
			return [{"walk": spot, "text": "Going to kneel in the courtyard"},
				{"act": "kneel", "mins": mins, "text": "Kneeling in the courtyard%s (punishment)" % (" holding water buckets" if pun["kind"] == "buckets" else ""),
					"done": _served.bind(d, mins)}]
		"copy":
			return [{"walk": d.bed_tile, "text": "Fetching brush and paper"},
				{"act": "copy", "mins": pun["mins"], "text": "Copying the Precepts (punishment)", "done": _served.bind(d, pun["mins"])}]
		"sweep":
			var t: Vector2i = sim.map.dustiest_tile("buddha_hall", d.id)
			return [{"walk": t, "text": "Off to sweep the Hall again"},
				{"act": "dust", "mins": pun["mins"], "text": "Sweeping the Hall a second time (punishment)", "done": _swept.bind(d, t, pun["mins"])}]
		"cave":
			return [{"walk": GATE, "text": "Walking to the Reflection Cave, head down"},
				{"call": _enter_cave.bind(d)}]
		"expel":
			return [{"walk": GATE, "text": "Leaving the temple with a small bundle"},
				{"call": _expel.bind(d)}]
	return []


func _served(d, mins: float) -> void:
	if not sentences.has(d.id) or sentences[d.id].is_empty():
		return
	var pun: Dictionary = sentences[d.id][0]
	pun["mins"] = float(pun["mins"]) - mins
	d.energy = maxf(0.0, d.energy - 0.1)
	if rng.randf() < 0.4:
		d.say(pick("serve"))
	if float(pun["mins"]) <= 0.5:
		sentences[d.id].remove_at(0)
		if sentences[d.id].is_empty():
			sentences.erase(d.id)
			ledger[d.id]["status"] = "served"
			sim.log_event("%s has served their punishment." % sim.link(d), true)


func _swept(d, t: Vector2i, mins: float) -> void:
	sim.map.dust_area(t, 0.9)
	_served(d, mins)


func _enter_cave(d) -> Array:
	var pun: Dictionary = sentences[d.id][0]
	sentences[d.id].remove_at(0)
	if sentences[d.id].is_empty():
		sentences.erase(d.id)
	confined[d.id] = sim.total_minutes + float(pun["mins"])
	stats["confined"] += 1
	ledger[d.id]["status"] = "confined"
	_vanish(d)
	sim.log_event("%s goes up the path into the Reflection Cave." % sim.link(d), true)
	return []


func _release(d) -> void:
	confined.erase(d.id)
	d.set("gone", false)
	d.visible = true
	d.asleep = false
	d.tile = GATE
	d.mood = maxf(-1.0, d.mood - 0.2)
	d.hunger = minf(1.0, d.hunger + 0.3)
	d.add_memory("Came out of the Reflection Cave. Thought about many things.", 0.6)
	ledger[d.id]["status"] = "served"
	sim.log_event("%s comes down from the Reflection Cave, blinking." % sim.link(d), true)
	# Some come out humbler; some come out angrier.
	for oid in d.rel.keys():
		var r: Dictionary = d.rel[oid]
		if d.tv("piety") > 0.5:
			Why.shift(d, sim.by_id[oid], "grudge", maxf(0.0, float(r["grudge"]) - 0.3), "I knelt, prayed on it and let some go")
		elif float(r["grudge"]) > 0.3:
			Why.shift(d, sim.by_id[oid], "grudge", minf(1.0, float(r["grudge"]) + 0.1), "kneeling only made me think about them")


## Public: expel someone at once for a grave act seen by witnesses (e.g. smashing the temple).
## An NPC walks down to the gate; the player is expelled on the spot and the game goes on in watch mode.
func expel_for(d, why: String, by = null) -> void:
	if d == null or d.get("gone") or d.role in ["prior", "elder"]:
		return
	if not ledger.has(d.id):
		ledger[d.id] = {"marks": 0, "serious": 0, "merit": 0, "status": "clean", "history": []}
	ledger[d.id]["history"].append({"day": sim.day(), "why": why, "tier": "grave"})
	d.face -= 0.4
	var judge_name: String = sim.link(by) if by != null else "The Hall of Discipline"
	sim.log_event("[color=#ff8080][b]%s expels %s[/b][/color] for what everyone saw: they %s. \"The temple is not yours to break.\"" % [judge_name, sim.link(d), why], true)
	if d.get("controlled") == true:
		_expel(d)
		if sim.get("mode") != null and sim.mode.has_method("set_watch"):
			sim.mode.set_watch(true)
		sim.log_event("[b]You have been expelled.[/b] The gate closes behind you; the temple goes on without you (watch mode).", true)
		return
	sentences[d.id] = [{"kind": "expel", "mins": 0.0, "text": "expulsion down the mountain"}]
	ledger[d.id]["status"] = "serving: expel"


func _expel(d) -> Array:
	sentences.erase(d.id)
	ledger[d.id]["status"] = "expelled"
	stats["expelled"] += 1
	d.say(pick("expelled"))
	sim.conversations.news.happened("expelled", [d.id], d.tile)
	sim.log_event("[b]%s is expelled.[/b] They walk down the mountain with a small bundle, and the gate closes." % sim.link(d), true)
	_vanish(d)
	_update_ledger_notice()
	return []


func _vanish(d) -> void:
	d._abort()
	d.set("gone", true)
	d.visible = false
	d.asleep = true
	d.activity = ""
	d.scheme = {}
	d.carrying = null
	d.goal_key = ""
	d.goal_text = "Away from the temple"
	d.tile = GATE


func _kneel_onlookers() -> void:
	for d in sim.cast:
		if d.activity != "kneel" or rng.randf() > 0.08:
			continue
		for o in sim.cast:
			if o == d or o.asleep or o.get("gone") or absi(o.tile.x - d.tile.x) + absi(o.tile.y - d.tile.y) > 3:
				continue
			if o.tv("kindness") < 0.3 and o.role != "prior":
				o.say(pick("kneel_mock"))
				d.add_grudge(o, 0.1, "mocked me while I knelt")
				sim.log_event("%s mocks %s, kneeling in the courtyard." % [sim.link(o), sim.link(d)], true)
				sim.conversations.deeds.note(o, "mock", d.id)   # somebody may have been promised this
			elif o.tv("kindness") > 0.7:
				o.say(pick("kneel_pity"))
				d.add_affection(o, 0.15, "brought me water while I knelt")
				sim.log_event("%s slips %s a cup of water." % [sim.link(o), sim.link(d)], true)
			break


# ---------------------------------------------------------------- inspect text

func describe(d) -> String:
	var L: Dictionary = ledger.get(d.id, {})
	if L.is_empty():
		return ""
	var s := ""
	if d == investigator:
		s += "[b]Office:[/b] Investigator of the Hall of Discipline\n"
	if d == judge:
		s += "[b]Office:[/b] sits in judgment for the Hall of Discipline\n"
	if L["status"] != "clean" or int(L["marks"]) > 0:
		s += "[b]Ledger of Faults:[/b] %s, %d marks, merit %d\n" % [L["status"], L["marks"], L["merit"]]
	if sentences.has(d.id) and not sentences[d.id].is_empty():
		s += "[color=#ffb060][b]Must still:[/b] %s[/color]\n" % sentences[d.id][0]["text"]
	return s
