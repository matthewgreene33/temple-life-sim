extends RefCounted
## Word of wrongdoing: news of a misdeed has to travel on foot.
##
## Somebody who SEES a misdeed (theft, wilful damage, poison, arson, a spy's sabotage, a beating...)
## does not tell the temple by magic. If they decide to speak up they must walk to an Elder, the
## Prior or the Hall's Investigator and tell them. Only then does that authority come looking for
## the culprit and discipline them, from a mark in the Ledger up to expulsion.
##
## Until the report lands, the culprit can try to stop it: bribe the witness, threaten them, hold
## them back, knock them out, or (the coldest hearts) kill them. Every one of those is a misdeed
## too, so anyone who sees the silencing becomes a new witness with their own run to make.
## The player is in this like anyone else: they can be seen, chased, judged and expelled, and they
## can be a witness who has to reach an Elder (right-click an Elder, "Report what you saw").
##
## OFFENCES is the one table to edit. Tiers follow the draft agreed in the project chat:
##   minor    a Ledger mark (marks add up to a serious fault)
##   serious  the temple's serious punishment, and serious faults add up to grave
##   grave    the temple's grave punishment; "expel": true always means expulsion
## Callers:
##   witness(o, culprit, offence, detail, victim, extra)  someone already decided o saw it
##   saw_deed(culprit, offence, detail, victim, extra, radius)  look around for anyone who saw it

const Provenance = preload("res://scripts/talk/provenance.gd")

const OFFENCES := {
	# minor
	"slack": {"tier": "minor", "name": "sleeping through chores"},
	"plotting": {"tier": "minor", "name": "plotting in secret"},
	"mischief": {"tier": "minor", "name": "forbidden mischief"},
	"brawl": {"tier": "minor", "name": "brawling"},
	"trespass": {"tier": "minor", "name": "creeping where they should not be"},
	# serious
	"theft": {"tier": "serious", "name": "theft"},
	"property_damage": {"tier": "serious", "name": "wilful damage to temple property"},
	"wasting_stores": {"tier": "serious", "name": "raiding the temple stores"},
	"blackmail": {"tier":"serious","name":"blackmail"},
	"bribery": {"tier": "serious", "name": "bribing a witness"},
	"intimidation": {"tier": "serious", "name": "threatening a witness"},
	"obstruction": {"tier": "serious", "name": "holding a witness back by force"},
	"assault": {"tier": "serious", "name": "beating a fellow disciple"},
	"hostile_drag": {"tier": "serious", "name": "dragging a fellow disciple by force"},
	"drawn_blade": {"tier": "serious", "name": "drawing a blade outside a sanctioned duel"},
	"desecration": {"tier": "serious", "name": "desecrating the altar"},
	# grave
	"armed_assault": {"tier": "grave", "name": "cutting down a fellow disciple"},
	"arson": {"tier": "grave", "name": "setting fire to the temple", "expel": true},
	"poisoning": {"tier": "grave", "name": "poisoning food", "expel": true},
	"array_sabotage": {"tier": "grave", "name": "sabotaging the Guardian Array"},
	"wrecking": {"tier": "grave", "name": "smashing temple property to pieces", "expel": true},
	"aiding_raiders": {"tier": "grave", "name": "helping raiders", "expel": true},
	"murder": {"tier": "grave", "name": "murder", "expel": true},
}
const TIER_WEIGHT := {"minor": 0.0, "serious": 0.2, "grave": 0.45}

const SIGHT := 7
const NIGHT_SIGHT := 3
const SEEK_TRIES := 14            # re-aims while chasing a moving Elder or culprit
const SEARCH_MINUTES := 90.0     # repeated interruptions do not reset the search
const REPEAT_WINDOW := 45.0       # the same deed by the same hands within this is one incident

const LINES := {
	"set_off": ["I must tell the Elder. Now.", "Elder! ELDER! I saw something!", "This is not right. The Hall must know."],
	"keep_quiet": ["(pretends not to have seen)", "(looks away very hard)"],
	"tell": ["Elder, I saw it with my own eyes.", "Elder, please listen. I saw %s."],
	"elder_go": ["Show me. I will see to this myself.", "Enough. I will find them."],
	"elder_arrive": ["%s. A word.", "%s! Stand where you are."],
	"bribe": ["Here. Your eyes were tired today, yes?", "A little silver for a short memory."],
	"bribe_yes": ["...I saw nothing.", "(coins vanish into a sleeve)"],
	"bribe_no": ["Keep your dirty coins!", "You think I am for sale?!"],
	"threat": ["Say one word, and you will not say another.", "Elder is far. I am near. Think."],
	"threat_blade": ["(the blade whispers out of its sheath)", "You see this edge? Keep your mouth shut."],
	"threat_yes": ["(goes pale) I... I saw nothing.", "Y-yes. Nothing. Nothing happened."],
	"threat_no": ["Threaten me? Now I run faster!", "Do your worst. The Elder will hear."],
	"hold": ["Wait, wait! Let us talk first!", "(grabs a sleeve and will not let go)"],
	"hit": ["You should have stayed quiet.", "Sleep a while, little bird."],
	"kill": ["(no words at all)", "Nobody will hear you now."],
}

var sim
var rng: RandomNumberGenerator
var incidents: Array = []         # {id, culprit, offence, detail, victim, t, tile, extra, judged, reported}
var distress_alerts := {}         # listener id -> last cry they heard
var reports := {}                 # witness id -> Array of incident ids they are carrying
var exposed := {}                 # culprit id -> {witness id: incident id} the culprit knows about
var tried := {}                   # "culprit:witness" -> methods already tried
var player_saw: Array = []        # what the player's own eyes saw: {who, what, offence, t, inc}
var public_deeds_seen := {}       # observer id -> recent ordinary deeds the observer could see
var cases: Array = []             # {inc, reporter, authority, t, tries, status}
var confrontations := {}          # case id -> a spoken charge awaiting a response
var stats := {"seen": 0, "set_off": 0, "kept_quiet": 0, "delivered": 0, "judged": 0, "expelled": 0,
	"bribed": 0, "threatened": 0, "held": 0, "knocked_out": 0, "killed": 0, "refused": 0, "buried": 0, "fled": 0}
var _inc_id := 0
var _case_id := 0


func setup(s) -> void:
	sim = s
	rng = RandomNumberGenerator.new()
	rng.seed = int(s.season_seed) ^ 0x3E9047


static func tier_of(offence: String) -> String:
	return OFFENCES.get(offence, {"tier": "minor"})["tier"]


## Which offence a forbidden mind action (data/mind/actions) counts as.
static func offence_for_action(action_id: String) -> String:
	return {"sabotage_rival": "property_damage", "raid_kitchen": "wasting_stores", "steal_manual": "theft",
		"frame_rival": "theft", "smuggle_wine": "mischief"}.get(action_id, "mischief")


static func name_of(offence: String) -> String:
	return OFFENCES.get(offence, {"name": offence})["name"]


func _pick(kind: String) -> String:
	var a: Array = LINES[kind]
	return a[rng.randi_range(0, a.size() - 1)]


static func _dist(a: Vector2i, b: Vector2i) -> int:
	return absi(a.x - b.x) + absi(a.y - b.y)


func _is_player(d) -> bool:
	return d != null and d.get("controlled") == true


func _alive(d) -> bool:
	return d != null and not d.get("gone") and d.get("dead") != true


func _active(d) -> bool:
	return _alive(d) and not d.is_down()


## Can o see d? Uses the map's shared line-of-sight rule (same room, or one step across a doorway),
## so every system agrees on what "seeing through walls" means.
func can_see(o, d) -> bool:
	if sim.map.has_method("in_view"):
		return sim.map.in_view(o.tile, d.tile)
	if _dist(o.tile, d.tile) <= 1:
		return true
	var m = sim.map
	var ra: String = m.room_at(o.tile)
	var rb: String = m.room_at(d.tile)
	if ra != "" and ra == rb:
		return true
	return not m.is_indoor_floor(o.tile) and not m.is_indoor_floor(d.tile)


# ---------------------------------------------------------------- authorities

func authorities() -> Array:
	var out: Array = []
	if sim.elders != null:
		for e in sim.elders.elders:
			if not out.has(e):
				out.append(e)
	if sim.law != null:
		for w in [sim.law.judge, sim.law.investigator]:
			if w != null and not out.has(w):
				out.append(w)
	return out


func is_authority(d) -> bool:
	return authorities().has(d)


## Nearest authority this witness can tell, who is not the culprit themselves.
func nearest_authority(from, culprit_ids: Array):
	var best = null
	var best_d := 1 << 30
	for a in authorities():
		if a == from or not _active(a) or culprit_ids.has(a.id):
			continue
		var dd := _dist(from.tile, a.tile)
		if dd < best_d:
			best_d = dd
			best = a
	return best


# ---------------------------------------------------------------- seeing it happen

func _incident(culprit, offence: String, detail: String, victim, extra: Dictionary) -> Dictionary:
	var now: float = sim.total_minutes
	var vid: int = victim.id if victim != null else -1
	for inc in incidents:
		if inc["culprit"] == culprit.id and inc["offence"] == offence and inc["victim"] == vid and not inc["judged"] \
				and inc.extra.get("theft_id",-1) == extra.get("theft_id",-1) and inc.extra.get("item_id",-1) == extra.get("item_id",-1) \
				and now - float(inc["t"]) <= REPEAT_WINDOW:
			return inc
	_inc_id += 1
	var inc := {"id": _inc_id, "culprit": culprit.id, "offence": offence, "detail": detail, "victim": vid,
		"t": now, "tile": culprit.tile, "extra": extra, "judged": false, "reported": false, "witnesses": []}
	incidents.append(inc)
	return inc


func incident_by_id(id: int) -> Dictionary:
	for inc in incidents:
		if inc["id"] == id:
			return inc
	return {}


## Look around: everyone awake, close and with a line of sight may see it. Returns who saw.
func saw_deed(culprit, offence: String, detail: String, victim = null, extra: Dictionary = {}, radius: int = -1, skip: Array = []) -> Array:
	if culprit == null or not _alive(culprit):
		return []
	var night: bool = sim.is_night_for(culprit)
	var r: int = radius if radius > 0 else (NIGHT_SIGHT if night else SIGHT)
	var seen: Array = []
	for o in sim.cast:
		if o == culprit or skip.has(o) or not _active(o) or o.asleep:
			continue
		var dd := _dist(o.tile, culprit.tile)
		if dd > r or not can_see(o, culprit):
			continue
		var chance: float = 0.9 - 0.08 * float(dd) + 0.2 * o.tv("curiosity")
		if o == victim:
			chance += 0.3
		if not sim.roll(culprit, 1.0 - clampf(chance, 0.05, 0.98)):
			witness(o, culprit, offence, detail, victim, extra)
			seen.append(o)
	return seen


func observe_hostile_drag(carrier, patient) -> void:
	saw_deed(carrier, "hostile_drag", "dragging %s by force" % patient.short_name(), patient, {}, -1, [patient])


func hear_drag_distress(patient) -> void:
	var carrier = patient.rescuer
	# The victim can later report firsthand. Listeners only identify the culprit if they also see.
	witness(patient, carrier, "hostile_drag", "dragging %s by force" % patient.short_name(), patient)
	for listener in sim.cast:
		if listener == patient or listener == carrier or not _active(listener) or listener.rescuer != null \
			or listener.fight != null or _dist(listener.tile, patient.tile) > 7:
			continue
		var path: Array = sim.map.find_path(listener.tile, patient.tile)
		if listener.tile != patient.tile and (path.is_empty() or path.size() > 7):
			continue
		if listener.asleep:
			listener._abort()
		if _dist(listener.tile, carrier.tile) <= (NIGHT_SIGHT if sim.is_night_for(carrier) else SIGHT) and can_see(listener, carrier):
			witness(listener, carrier, "hostile_drag", "dragging %s by force" % patient.short_name(), patient)
		elif _is_player(listener):
			sim.ui.toast("You hear a cry for help nearby.", 4.0)
		else:
			distress_alerts[listener.id] = {"tile": patient.tile, "victim": patient.id, "until": sim.total_minutes + 18.0}
			listener.think_timer = 0.0


func _investigate_distress(d) -> void:
	var alert: Dictionary = distress_alerts.get(d.id, {})
	distress_alerts.erase(d.id)
	if alert.is_empty() or sim.total_minutes >= float(alert["until"]):
		return
	var patient = sim.by_id.get(alert["victim"])
	if not _active(patient) or not patient.hostile_drag or patient.rescuer == null:
		return
	var carrier = patient.rescuer
	if _dist(d.tile, carrier.tile) <= (NIGHT_SIGHT if sim.is_night_for(carrier) else SIGHT) and can_see(d, carrier):
		witness(d, carrier, "hostile_drag", "dragging %s by force" % patient.short_name(), patient)


## o saw culprit do it. Decide whether to speak up, and if so start the run to an Elder.
func witness(o, culprit, offence: String, detail: String, victim = null, extra: Dictionary = {}) -> void:
	if o == null or culprit == null or o == culprit or not _alive(o) or o.get("gone"):
		return
	var inc := _incident(culprit, offence, detail, victim, extra)
	if inc["witnesses"].has(o.id):
		return
	inc["witnesses"].append(o.id)
	stats["seen"] += 1
	o.add_memory("Saw %s %s." % [culprit.short_name(), detail], 0.85)
	# The culprit may notice they were seen (the player always does).
	if _is_player(culprit) or rng.randf() < 0.45 + 0.3 * culprit.tv("curiosity"):
		exposed.get_or_add(culprit.id, {})[o.id] = inc["id"]
		if _is_player(culprit) and sim.ui != null:
			sim.ui.toast("%s saw you %s!" % [o.short_name(), detail], 5.0)
	# An authority who sees it needs no messenger.
	if is_authority(o) and o.id != culprit.id:
		_open_case(inc, o, o)
		return
	if _is_player(o):
		reports.get_or_add(o.id, []).append(inc["id"])
		note_player_saw(culprit, detail, offence, inc["id"])
		sim.log_event("You saw %s %s. Find an Elder and tell them (right-click the Elder: Report someone)." % [sim.link(culprit), detail], true)
		if sim.ui != null:
			sim.ui.toast("You saw %s %s. Tell an Elder before anyone stops you." % [culprit.short_name(), detail], 6.0)
		return
	if _will_report(o, culprit, offence, victim):
		reports.get_or_add(o.id, []).append(inc["id"])
		stats["set_off"] += 1
		o.say(_pick("set_off"))
		o.think_timer = 0.0
		sim.log_event("%s saw %s %s, and sets off to tell an Elder." % [sim.link(o), sim.link(culprit), detail], true)
	else:
		stats["kept_quiet"] += 1
		if rng.randf() < 0.4:
			o.say(_pick("keep_quiet"))
		sim.log_event("%s saw %s %s, and keeps quiet about it." % [sim.link(o), sim.link(culprit), detail], false)


func _will_report(o, culprit, offence: String, victim) -> bool:
	var r: Dictionary = o.rel_to(culprit.id)
	var s: float = 0.2 + 0.35 * o.tv("honesty") + 0.2 * o.tv("piety") + float(TIER_WEIGHT[tier_of(offence)])
	s -= 0.6 * maxf(0.0, float(r["affection"]))
	s += 0.3 * maxf(0.0, float(r["grudge"]))
	if o == victim:
		s += 0.5
	s -= 0.35 * clampf(culprit.fighting - o.tv("courage"), 0.0, 1.0)
	if culprit.role in ["prior", "elder"]:
		s -= 0.2
	return s + rng.randf_range(-0.15, 0.15) >= 0.5


func carrying_report(o) -> bool:
	return not reports.get(o.id, []).is_empty()


func reports_about(o, culprit) -> Array:
	var out: Array = []
	for iid in reports.get(o.id, []):
		var inc := incident_by_id(iid)
		if not inc.is_empty() and inc["culprit"] == culprit.id:
			out.append(iid)
	return out


func _drop_reports_about(o, culprit) -> void:
	if not reports.has(o.id):
		return
	reports[o.id] = reports[o.id].filter(func(iid): return incident_by_id(iid).get("culprit", -1) != culprit.id)
	if exposed.has(culprit.id):
		exposed[culprit.id].erase(o.id)


func _drop_all_reports(o) -> void:
	for iid in reports.get(o.id, []):
		var inc := incident_by_id(iid)
		if not inc.is_empty() and exposed.has(inc["culprit"]):
			exposed[inc["culprit"]].erase(o.id)
	reports.erase(o.id)


# ---------------------------------------------------------------- goals for the utility mind

func candidates(d, night: bool) -> Array:
	var c: Array = []
	if not _active(d) or _is_player(d):
		return c
	var alert: Dictionary = distress_alerts.get(d.id, {})
	if not alert.is_empty():
		if sim.total_minutes < float(alert["until"]):
			c.append({"key": "word_distress", "score": 1.15})
		else:
			distress_alerts.erase(d.id)
	if sim.social_threads_enabled and sim.conversations.encounters.has_event(d) and not sim.conversations.encounters.pending[d.id].started and sim.map.in_view(d.tile,sim.mode.player.tile):
		c.append({"key":"word_talk","score":1.45})
	if sim.social_threads_enabled and not sim.conversations.restitution.job(d).is_empty():
		c.append({"key":"word_verify","score":1.08})
	# A witness with something to tell runs for an Elder, day or night.
	if carrying_report(d):
		c.append({"key": "word_report", "score": 1.25})
	# An Elder who has been told comes for the culprit.
	var open := _cases_for(d)
	if not open.is_empty():
		var score := 0.99 if not night else 0.9
		if sim.live_confrontations:
			var incident := incident_by_id(open[0]["inc"])
			var tier := tier_of(incident.get("offence", ""))
			score = maxf(score, {"minor": 0.0, "serious": 1.04, "grave": 1.14}[tier])
		c.append({"key": "word_discipline", "score": score})
	# A culprit who knows they were seen may try to stop the witness.
	var w = _silence_target(d)
	if w != null:
		c.append({"key": "word_silence", "score": 1.3})
	return c


func make_plan(d, key: String) -> Array:
	match key:
		"word_distress":
			var alert: Dictionary = distress_alerts.get(d.id, {})
			if alert.is_empty():
				return []
			return [{"walk": alert["tile"], "text": "Investigating a cry for help"},
				{"call": _investigate_distress.bind(d)}]
		"word_verify":
			return sim.conversations.restitution.plan(d)
		"word_talk":
			return sim.conversations.encounters.approach(d)
		"word_report":
			return [{"call": _seek_authority.bind(d, 0)}]
		"word_discipline":
			var cs: Array = _cases_for(d)
			if cs.is_empty():
				return []
			return [{"call": _seek_culprit.bind(d, cs[0]["id"], 0)}]
		"word_silence":
			var w = _silence_target(d)
			if w == null:
				return []
			return [{"call": _chase_witness.bind(d, w.id, 0)}]
	return []


func _near_tile(t: Vector2i) -> Vector2i:
	for off in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		if sim.map.walkable(t + off):
			return t + off
	return t


# ---------------------------------------------------------------- the witness's run

func _culprits_of(d) -> Array:
	var ids: Array = []
	for iid in reports.get(d.id, []):
		var inc := incident_by_id(iid)
		if not inc.is_empty():
			ids.append(inc["culprit"])
	return ids


func _seek_authority(d, tries: int) -> Array:
	if not carrying_report(d) or not _active(d):
		return []
	var a = nearest_authority(d, _culprits_of(d))
	if a == null:
		if tries == 0:
			sim.log_event("%s has nobody above the culprit to tell." % sim.link(d), false)
		_drop_all_reports(d)
		return []
	if _dist(d.tile, a.tile) <= 2:
		return [{"act": "report", "mins": 3.0, "text": "Telling %s what they saw" % a.short_name(), "done": _deliver.bind(d, a)}]
	if tries >= SEEK_TRIES:
		return []
	var approach := {"walk": _near_tile(a.tile), "text": "Hurrying to tell %s something" % a.short_name(), "cover": "Hurrying somewhere"}
	if sim.live_confrontations and _is_player(a):
		approach["approach"] = a
	return [approach,
		{"call": _seek_authority.bind(d, tries + 1)}]


## The report lands. The authority takes it on.
func _deliver(d, a) -> void:
	if not _active(d) or not _alive(a) or _dist(d.tile, a.tile) > 3:
		return
	var told: Array = []
	for iid in reports.get(d.id, []):
		var inc := incident_by_id(iid)
		if inc.is_empty() or inc["judged"]:
			continue
		told.append(inc)
	_drop_all_reports(d)
	if told.is_empty():
		return
	if a.asleep:
		a.asleep = false
		a.activity_left = 0.0
		sim.log_event("%s shakes %s awake." % [sim.link(d), sim.link(a)], false)
	var line: String = _pick("tell")
	d.say(line % sim.by_id[told[0]["culprit"]].given_name if line.contains("%s") else line)
	for inc in told:
		stats["delivered"] += 1
		var c = sim.by_id[inc["culprit"]]
		sim.log_event("[b]Word reaches %s:[/b] %s tells them they saw %s %s." % [sim.link(a), sim.link(d), c.short_name(), inc["detail"]], true)
		_open_case(inc, d, a)
	a.add_memory("%s reported a misdeed to me." % d.short_name(), 0.6)
	if _is_player(d) and sim.ui != null:
		sim.ui.toast("%s has heard you. They will see to it." % a.short_name(), 4.0)


## The player tells an Elder in person (right-click menu).
func player_report(player, a) -> void:
	if not carrying_report(player):
		if sim.ui != null:
			sim.ui.toast("You have nothing to report.", 3.0)
		return
	if _culprits_of(player).has(a.id):
		if sim.ui != null:
			sim.ui.toast("You can't report %s to themselves. Find another Elder." % a.short_name(), 4.0)
		return
	_deliver(player, a)


# ---------------------------------------------------------------- tattling: the player reports someone

const PLAYER_MEMORY := 2880.0     # "recently": the last two days
## Feed lines the player saw with their own eyes, read for what they show. First match wins.
const CLASSIFY := [
	["murder", ["kills ", "killing "]],
	["poisoning", ["rubs rat bane", "rubbing something into", "pockets a twist of rat bane", "slipping something into"]],
	["arson", ["lighting rags", "sets a fire", "setting a fire"]],
	["array_sabotage", ["chips the inscription", "chipping the inscription"]],
	["armed_assault", ["cuts down", "draws a blade", "with a knife"]],
	["assault", ["knocks ", "beats ", "beating ", "hits ", "strikes ", "attacking "]],
	["theft", ["from the chest", "lifts the", "from their chest", "'s sleeve", "pockets ", "stealing ", "taking "]],
	["property_damage", ["smashes", "smashing", "kicks dust", "kicking dust", "damaging the"]],
	["brawl", ["come to blows", "brawling"]],
	["desecration", ["defiles", "defiling", "smears ash", "defacing"]],
	["slack", ["napping", "naps ", "instead of dusting", "sleeping through chores"]],
	["wasting_stores", ["raids the kitchen", "raid the kitchen"]],
	["mischief", ["drinks wine", "smuggle", "sneaks ", "nails ", "draws a moustache", "rings the bell at", "plays dice"]],
]


static func classify(text: String) -> String:
	var t := " " + text.to_lower()
	for row in CLASSIFY:
		for k in row[1]:
			if t.contains(k):
				return row[0]
	return ""


## The player saw `who` do something (an incident, or a feed line their own eyes caught).
func note_player_saw(who, what: String, offence: String = "", inc_id: int = -1, line: String = "") -> void:
	if who == null or _is_player(who):
		return
	var now: float = sim.total_minutes
	var observer: int = sim.mode.player.id if sim.witness_conversations_enabled else -1
	for r in player_saw:
		if r.get("observer", -1) == observer and r["who"] == who.id and r["what"] == what and now - float(r["t"]) < 30.0:
			return
	var label: String = line if line != "" else "%s %s" % [who.short_name(), what]
	var record := {"who": who.id, "what": what, "line": label, "offence": offence if offence != "" else classify(what), "t": now, "inc": inc_id}
	if observer >= 0:
		record["observer"] = observer
		record["room"] = sim.map.room_name(sim.map.room_at(who.tile))
	player_saw.append(record)
	while player_saw.size() > 80:
		player_saw.remove_at(0)


## What the player has seen this person do recently, newest first.
func player_seen_of(who) -> Array:
	var now: float = sim.total_minutes
	var out: Array = []
	for i in range(player_saw.size() - 1, -1, -1):
		var r: Dictionary = player_saw[i]
		if r["who"] == who.id and now - float(r["t"]) <= PLAYER_MEMORY and not r.get("told", false) \
				and (not sim.witness_conversations_enabled or r.get("observer", -1) == sim.mode.player.id):
			out.append(r)
	return out


static func observation_key(record: Dictionary) -> String:
	var incident: int = record.get("inc", -1)
	if incident >= 0:
		return "incident:%d" % incident
	return "seen:%d:%d:%s" % [record["who"], int(record["t"]), str(record["what"]).sha256_text().substr(0, 12)]


## Capture visible day-to-day actions. Crimes still go through the incident witnesses above.
func note_public_deed(actor, text: String) -> void:
	var link: String = sim.link(actor)
	var at := text.find(link)
	if at < 0:
		return
	var what := text.substr(at + link.length()).strip_edges()
	if not ["finishes ", "sets a tray ", "lays "].any(func(verb): return what.begins_with(verb)):
		return
	var plain := RegEx.new()
	plain.compile("\\[[^\\]]*\\]")
	what = plain.sub(what, "", true).left(140)
	var record := {"who": actor.id, "what": what, "line": "%s %s" % [actor.short_name(), what],
		"offence": "", "t": sim.total_minutes, "inc": -1,
		"room": sim.map.room_name(sim.map.room_at(actor.tile))}
	var sight := NIGHT_SIGHT if sim.is_night_for(actor) else SIGHT
	for observer in sim.cast:
		if observer == actor or _is_player(observer) or not _active(observer) or observer.asleep \
				or _dist(observer.tile, actor.tile) > sight or not can_see(observer, actor):
			continue
		var deeds: Array = public_deeds_seen.get_or_add(observer.id, [])
		deeds.append(record)
		if deeds.size() > 16:
			deeds.pop_front()


## The same firsthand records used for reports. Talking about a deed leaves its report status alone.
func recent_observations(observer) -> Array:
	var out: Array = []
	var seen := {}
	var cutoff: float = sim.total_minutes - PLAYER_MEMORY
	for r in player_saw:
		if r.get("observer", -1) == observer.id and float(r["t"]) >= cutoff and not str(r["line"]).ends_with("stop to talk."):
			out.append(r)
			seen[observation_key(r)] = true
	for r in public_deeds_seen.get(observer.id, []):
		if float(r["t"]) >= cutoff and not seen.has(observation_key(r)):
			out.append(r)
			seen[observation_key(r)] = true
	for i in range(incidents.size() - 1, -1, -1):
		var inc: Dictionary = incidents[i]
		if float(inc["t"]) < cutoff:
			break
		if not inc["witnesses"].has(observer.id) or seen.has("incident:%d" % inc["id"]):
			continue
		var subject = sim.by_id.get(inc["culprit"])
		if subject != null:
			out.append({"who": inc["culprit"], "what": inc["detail"],
				"line": "%s %s" % [subject.short_name(), inc["detail"]], "offence": inc["offence"],
				"t": inc["t"], "inc": inc["id"], "room": sim.map.room_name(sim.map.room_at(inc["tile"]))})
	out.sort_custom(func(a, b): return float(a["t"]) > float(b["t"]))
	return out


## The player tells an Elder: "I saw so-and-so do this." The Elder decides if it is worth acting on.
## Returns "taken", "not_an_offence", "already", or "refused".
func player_tattle(player, a, who, rec: Dictionary) -> String:
	if who == a:
		a.say("You report me, to me? Bold.")
		return "refused"
	if sim.conversations != null:
		sim.conversations.information.break_seal(player,observation_key(rec))
	rec["told"] = true
	var off: String = rec.get("offence", "")
	var when: String = "today" if sim.day() == int(float(rec["t"]) / 1440.0) + 1 else "the other day"
	player.say("Elder, %s I saw this: %s" % [when, rec["line"]])
	if off == "" or not OFFENCES.has(off):
		a.say(["That is not against the Precepts. Go and sweep something.", "And? Is that a crime now?", "Tattling is not a virtue, disciple."][rng.randi_range(0, 2)])
		player.face -= 0.03
		a.add_memory("%s came to me tattling about %s over nothing." % [player.short_name(), who.short_name()], 0.3)
		sim.log_event("%s tells %s about %s. The Elder does not think it worth a punishment." % [sim.link(player), sim.link(a), sim.link(who)], true)
		return "not_an_offence"
	var inc: Dictionary = incident_by_id(int(rec.get("inc", -1)))
	if inc.is_empty():
		inc = _incident(who, off, "%s (%s)" % [name_of(off), rec["line"].trim_suffix(".")], null, {})
	if inc["judged"]:
		a.say("Already dealt with. The Ledger remembers.")
		return "already"
	if reports.has(player.id):
		reports[player.id].erase(inc["id"])
	stats["delivered"] += 1
	sim.log_event("[b]Word reaches %s:[/b] %s reports %s for %s." % [sim.link(a), sim.link(player), sim.link(who), name_of(off)], true)
	_open_case(inc, player, a)
	return "taken"


## Someone told an authority a thing they believed (Talk To). It may not be true: the Elder
## judges on the word they were given, so a believed lie punishes the wrong person.
func hear_claim(reporter, authority, culprit, offence: String, c: Dictionary, lie: bool) -> void:
	if not OFFENCES.has(offence) or culprit == authority:
		return
	var key := str(c.get("key", ""))
	var inc: Dictionary = incident_by_id(int(key.get_slice(":", 1))) if key.begins_with("incident:") else {}
	if inc.is_empty() or inc["culprit"] != culprit.id:
		for i in range(incidents.size() - 1, -1, -1):   # a real deed told without saying how they know
			if not lie and incidents[i]["culprit"] == culprit.id and incidents[i]["offence"] == offence and not incidents[i]["judged"]:
				inc = incidents[i]
				break
	if inc.is_empty() or inc["culprit"] != culprit.id:
		inc = _incident(culprit, offence, name_of(offence), sim.by_id.get(int(c.get("to", -1))), {})
		if inc["witnesses"].is_empty():
			inc["false"] = lie
			inc["said_by"] = reporter.id
	if inc["judged"]:
		return
	if reports.has(reporter.id):
		reports[reporter.id].erase(inc["id"])
	if inc["reported"]:
		return
	if reporter == culprit:
		inc["confessed"] = true
	stats["delivered"] += 1
	sim.log_event("[b]Word reaches %s:[/b] %s %s." % [sim.link(authority), sim.link(reporter), ("confesses to " + name_of(offence)) if reporter == culprit else "names %s for %s%s" % [sim.link(culprit), name_of(offence), _how_told(c)]], true)
	_open_case(inc, reporter, authority, Provenance.told(sim, reporter, c, 1.0, false))


func _how_told(c: Dictionary) -> String:
	var src := str(c.get("src", ""))
	if src.begins_with("told:") and sim.by_id.has(int(src.get_slice(":", 1))):
		return ", on the word of %s" % sim.link(sim.by_id[int(src.get_slice(":", 1))])
	return {"saw": ", as a witness", "think": ", on a suspicion", "think_lie": ", on a suspicion"}.get(src, ", without saying how they know")


## An authority says guilty to somebody's face (Talk To).
func pass_judgment(a, target, offence: String, key: String) -> void:
	var inc: Dictionary = incident_by_id(int(key.get_slice(":", 1))) if key.begins_with("incident:") else {}
	if inc.is_empty() or inc["culprit"] != target.id:
		inc = _incident(target, offence, name_of(offence), null, {})
		inc["false"] = inc["witnesses"].is_empty()
	for cs in cases:
		if cs["inc"] == inc["id"] and cs["status"] == "open":
			_judge(a, cs["id"], false, true)
			return
	_open_case(inc, a, a)
	if not cases.is_empty() and cases.back()["inc"] == inc["id"]:
		_judge(a, cases.back()["id"], false, true)


# ---------------------------------------------------------------- the authority comes

## how is what the reporter said about how they know (provenance.gd).
func _open_case(inc: Dictionary, reporter, authority, how := {}) -> void:
	inc["reported"] = true
	for cs in cases:
		if cs["inc"] == inc["id"] and cs["status"] == "open":
			return
	var culprit = sim.by_id[inc["culprit"]]
	# A crooked authority may bury a report about a friend.
	var r: Dictionary = authority.rel_to(culprit.id)
	if authority.tv("honesty") < 0.35 and float(r["affection"]) > 0.4 and reporter != authority:
		stats["buried"] += 1
		authority.say("I will look into it. (They will not.)")
		sim.log_event("%s hears the report about %s, and quietly buries it." % [sim.link(authority), sim.link(culprit)], false)
		inc["judged"] = true
		return
	_case_id += 1
	cases.append({"id": _case_id, "inc": inc["id"], "reporter": reporter.id, "authority": authority.id, "t": sim.total_minutes, "status": "open", "how": how if not how.is_empty() else Provenance.seen(reporter)})
	if reporter == authority:
		sim.log_event("%s saw %s %s with their own eyes." % [sim.link(authority), sim.link(culprit), inc["detail"]], true)
	authority.say(_pick("elder_go"))
	authority.think_timer = 0.0
	if _is_player(culprit) and sim.ui != null:
		sim.ui.toast("%s knows what you did, and is coming for you." % authority.short_name(), 6.0)


func _cases_for(a) -> Array:
	return cases.filter(func(cs): return cs["status"] == "open" and cs["authority"] == a.id)


## Only cases actually delivered to this authority appear in their player menu.
func reported_cases(a) -> Array:
	var open: Array = []
	for cs in _cases_for(a):
		var inc := incident_by_id(cs["inc"])
		if inc.is_empty() or inc["judged"]:
			continue
		var culprit = sim.by_id.get(inc["culprit"])
		if _alive(culprit):
			open.append({"id": cs["id"], "target": culprit, "offence": name_of(inc["offence"])})
	return open


func start_report_confrontation(a, case_id: int) -> bool:
	if not _active(a) or a.fight != null or not is_authority(a):
		return false
	for item in reported_cases(a):
		var target = item["target"]
		if item["id"] == case_id and _dist(a.tile, target.tile) <= 2:
			if sim.live_confrontations:
				return _begin_confrontation(a, case_id, target)
			a._abort()
			a.plan = [_confrontation_step(a, case_id, target)]
			a._next_step()
			return true
	return false


func _can_confront(a, target) -> bool:
	return _active(a) and _active(target) and a.fight == null and target.fight == null \
		and a.rescuer == null and target.rescuer == null and a.rescue_patient == null and target.rescue_patient == null \
		and _dist(a.tile, target.tile) <= 2 and can_see(a, target)


func confronting(d) -> bool:
	return confrontations.values().any(func(session): return d.id in [session["opener"], session["other"]])


func _begin_confrontation(a, case_id: int, target) -> bool:
	if not _can_confront(a, target) or confronting(a) or confronting(target):
		return false
	var cs := _case(case_id)
	var inc := incident_by_id(cs.get("inc", -1))
	if cs.get("status") != "open" or inc.is_empty() or inc["judged"]:
		return false
	var session: Dictionary = sim.conversations.discipline_session(a, target, inc)
	session["discipline_case"] = case_id
	session["due"] = sim.total_minutes + 4.0
	confrontations[case_id] = session
	for d in [a, target]:
		d._abort()
		d.activity = "court"
		d.activity_left = 5.0
		d.hold_until = session["due"] + 1.0
	a.face_who = target
	target.face_who = a
	a.goal_text = "Bringing a charge against %s" % target.short_name()
	target.goal_text = "Hearing %s's charge" % a.short_name()
	a.say(session["log"][0]["text"])
	if _is_player(target):
		sim.mode.open_discipline_conversation(session)
	return true


func _release_confrontation(case_id: int) -> Dictionary:
	var session: Dictionary = confrontations.get(case_id, {})
	confrontations.erase(case_id)
	if session.is_empty():
		return session
	for id in [session["opener"], session["other"]]:
		var d = sim.by_id.get(id)
		if _alive(d) and d.activity == "court":
			d._abort()
			d.hold_until = 0.0
			d.think_timer = 0.0
	return session


func resolve_confrontation(case_id: int, answer: String) -> bool:
	var session: Dictionary = confrontations.get(case_id, {})
	if session.is_empty():
		return false
	var a = sim.by_id.get(session["opener"])
	var target = sim.by_id.get(session["other"])
	var present := _can_confront(a, target)
	_release_confrontation(case_id)
	if not present:
		return false
	var inc := incident_by_id(_case(case_id).get("inc", -1))
	if answer == "" and not _is_player(target):
		answer = sim.conversations.discipline_answer(session, a, target)
	var verdict := ""
	if answer == "deny" and _believes_denial(a, target, inc, _case(case_id).get("how", {})):
		_case(case_id)["status"] = "closed"
		inc["judged"] = true
		sim.log_event("%s hears %s out about %s, and lets the charge drop." % [sim.link(a), sim.link(target), name_of(inc["offence"])], true)
	else:
		inc["confessed"] = answer == "confess" or inc.get("confessed", false)
		verdict = _judge(a, case_id, false, true)
		if verdict.is_empty():
			return false
	sim.conversations.discipline_ruling(session, a, target, answer, verdict)
	if not _is_player(target):
		target.say(session["log"][-2]["text"])
		a.say(session["log"][-1]["text"])
		sim.law.start_sentence(target)
	return true


func step_confrontations() -> void:
	for id in confrontations.keys():
		var session: Dictionary = confrontations[id]
		var a = sim.by_id.get(session["opener"])
		var target = sim.by_id.get(session["other"])
		if not _can_confront(a, target):
			_release_confrontation(id)
		elif not _is_player(target) and sim.total_minutes >= float(session["due"]):
			resolve_confrontation(id, "")


## A denial never works on somebody who saw it. Otherwise the authority goes by how the reporter
## said they know: hearsay is easy to deny, a claimed witness is hard. Nobody here knows the truth.
func _believes_denial(a, target, inc: Dictionary, how: Dictionary) -> bool:
	if inc.is_empty() or a.id in inc["witnesses"]:
		return false
	var saw: bool = not how.is_empty() and not how.chain.is_empty() and how.chain.back().said == "saw" or how.is_empty() or how.chain.is_empty()
	var trust: float = 0.45 + 0.5 * float(target.rel_to(a.id)["respect"]) + 0.4 * float(a.rel_to(target.id)["respect"]) \
		+ 0.3 * float(a.rel_to(target.id)["affection"]) - 0.4 * float(a.rel_to(target.id)["grudge"])
	return trust > (0.7 if saw else 0.4)


func _confrontation_step(a, case_id: int, target) -> Dictionary:
	return {"act": "court", "mins": 4.0, "text": "Confronting %s" % target.short_name(),
		"done": _finish_confrontation.bind(a, case_id, target)}


func _finish_confrontation(a, case_id: int, target) -> void:
	if _active(a) and a.fight == null and _alive(target) and _dist(a.tile, target.tile) <= 2:
		_judge(a, case_id, false)


func _case(id: int) -> Dictionary:
	for cs in cases:
		if cs["id"] == id:
			return cs
	return {}


func _seek_culprit(a, case_id: int, tries: int) -> Array:
	var cs := _case(case_id)
	if cs.is_empty() or cs["status"] != "open":
		return []
	var inc := incident_by_id(cs["inc"])
	var c = sim.by_id[inc["culprit"]]
	if not _alive(c) or inc["judged"]:
		cs["status"] = "closed"
		return []
	if sim.live_confrontations:
		if _begin_confrontation(a, case_id, c):
			return []
		if confronting(a) or confronting(c):
			return []
		var started: float = cs.get_or_add("search_started", sim.total_minutes)
		if tries < SEEK_TRIES and sim.total_minutes - started < SEARCH_MINUTES:
			if can_see(a, c):
				cs["last_seen"] = c.tile
			var spot: Vector2i = cs.get("last_seen", inc["tile"])
			if (spot == a.tile or not sim.map.walkable(spot)) and not can_see(a, c):
				var search := [sim.map.BOARD_FRONT, sim.map.REFECTORY_ENTRY, sim.map.GATE_INSIDE]
				spot = search[tries % search.size()]
			return [{"walk": spot, "approach": c, "case": cs, "text": "Looking for %s" % c.short_name()},
				{"call": _seek_culprit.bind(a, case_id, tries + 1)}]
		tries = SEEK_TRIES
	if not sim.live_confrontations and _dist(a.tile, c.tile) <= 2:
		if sim.fullplay_rules:
			return [_confrontation_step(a, case_id, c)]
		return [{"act": "court", "mins": 4.0, "text": "Confronting %s" % c.short_name(), "done": _judge.bind(a, case_id, false)}]
	if tries >= SEEK_TRIES:
		# They kept slipping away: judged without them, and harder for it.
		stats["fled"] += 1
		_judge(a, case_id, true)
		return []
	return [{"walk": _near_tile(c.tile), "text": "Looking for %s" % c.short_name()},
		{"call": _seek_culprit.bind(a, case_id, tries + 1)}]


func _judge(a, case_id: int, absent: bool, spoken := false) -> String:
	var cs := _case(case_id)
	if cs.is_empty() or cs["status"] != "open":
		return ""
	cs["status"] = "closed"
	var inc := incident_by_id(cs["inc"])
	if inc.is_empty() or inc["judged"]:
		return ""
	var c = sim.by_id[inc["culprit"]]
	if not _alive(c):
		return ""
	inc["judged"] = true
	stats["judged"] += 1
	# Every other open report against them for the same deed is settled with this one.
	for other in incidents:
		if other["culprit"] == c.id and other["offence"] == inc["offence"] and not other["judged"]:
			if inc.offence == "theft" and (other.extra.get("item_id", -1) != inc.extra.get("item_id", -1) or other.extra.get("theft_id", -1) != inc.extra.get("theft_id", -1)):
				continue
			other["judged"] = true
	var off: String = inc["offence"]
	var o: Dictionary = OFFENCES.get(off, {"tier": "minor", "name": off})
	var tier: String = o["tier"]
	if absent and tier == "minor":
		tier = "serious"
	elif inc.get("confessed", false) and tier == "serious" and spoken:
		tier = "minor"   # owning up is worth something
	if not absent and not spoken:
		var line: String = _pick("elder_arrive")
		a.say(line % c.given_name if line.contains("%s") else line)
	sim.log_event("[b]%s disciplines %s[/b] for %s%s." % [sim.link(a), sim.link(c), o["name"], " (they kept out of the Elder's way)" if absent else ""], true)
	# Stolen things go home.
	if off == "theft" and inc["extra"].has("item_id"):
		var it = sim.crime._item_by_id(int(inc["extra"]["item_id"]))
		var rec: Dictionary = sim.crime.latest_record(it) if it != null else {}
		if not rec.is_empty() and (rec.thief != c.id or inc.extra.get("theft_id", rec.id) != rec.id):
			rec = {}
		if it != null and c.carrying == it and sim.crime.keepsake_at(it, sim.item_world.pouch_of(c.id)):
			sim.crime.ground_returns[c.id] = it.id
			sim.log_event("%s orders %s to return the %s to its owner's chest." % [sim.link(a), sim.link(c), it.name], true)
		if not rec.is_empty():
			rec["judged"] = true   # discipline.gd will not hear this theft again
		c.scheme = {}
	var expel: bool = bool(o.get("expel", false))
	var earlier: int = sim.law.sentences.get(c.id, []).size()
	var expelled: bool = sim.law.punish_offence(c, tier, o["name"], expel)
	if expelled:
		stats["expelled"] += 1
	c.add_grudge(sim.by_id[cs["reporter"]], 0.3, "ran to the Elder about me")
	if exposed.has(c.id):
		exposed.erase(c.id)
	var sentence: Array = sim.law.sentences.get(c.id, [])
	if not sentence.is_empty() and (expelled or sentence.size() > earlier):
		return sentence.back()["text"]
	return "a formal reprimand"


# ---------------------------------------------------------------- silencing a witness

func _silence_target(d):
	if not exposed.has(d.id) or is_authority(d):
		return null
	var ruth: float = sim.kitchen.ruthlessness(d) if sim.kitchen != null else 0.5
	for wid in exposed[d.id].keys():
		var w = sim.by_id.get(wid)
		if _is_player(w) and sim.social_threads_enabled and sim.conversations.encounters.has_event(d):
			continue
		if w == null or not _active(w) or reports_about(w, d).is_empty():
			continue
		var inc := incident_by_id(exposed[d.id][wid])
		var tw: float = float(TIER_WEIGHT[tier_of(inc.get("offence", "mischief"))])
		if ruth * 0.6 + tw * 0.6 + (1.0 - d.tv("honesty")) * 0.2 < 0.55:
			continue
		if tried.get("%d:%d" % [d.id, wid], []).size() >= 2:
			continue
		return w
	return null


func _chase_witness(d, wid: int, tries: int) -> Array:
	var w = sim.by_id.get(wid)
	if w == null or not _active(w) or reports_about(w, d).is_empty() or not _active(d):
		return []
	if _dist(d.tile, w.tile) <= 1:
		return [{"act": "chat", "mins": 1.0, "text": "Catching up with %s" % w.short_name(), "cover": "Chatting with %s" % w.short_name(),
			"done": silence.bind(d, w, "")}]
	if tries >= SEEK_TRIES:
		return []
	return [{"walk": _near_tile(w.tile), "text": "Going after %s" % w.short_name(), "cover": "Walking briskly"},
		{"call": _chase_witness.bind(d, wid, tries + 1)}]


func _choose_method(d, w) -> String:
	var used: Array = tried.get("%d:%d" % [d.id, w.id], [])
	var ruth: float = sim.kitchen.ruthlessness(d) if sim.kitchen != null else 0.5
	var inc_grave := false
	for iid in reports_about(w, d):
		if tier_of(incident_by_id(iid)["offence"]) == "grave":
			inc_grave = true
	var opts: Array = []
	if ruth > 0.72 and inc_grave and d.fighting >= w.fighting - 0.1:
		opts.append("kill")
	if d.fighting > w.fighting + 0.05 and d.tv("temper") > 0.45:
		opts.append("knock_out")
	if d.coins >= 2:
		opts.append("bribe")
	if d.fighting + (0.3 if d.blade != null else 0.0) > w.tv("courage") * 0.8:
		opts.append("threaten")
	opts.append("hold")
	for m in opts:
		if not used.has(m):
			return m
	return ""


## Try to stop w from reaching an Elder. method "" lets the culprit's character choose.
## Returns what happened: "bribed", "refused", "scared", "stood_firm", "held", "knocked_out", "killed", "".
func silence(d, w, method: String = "") -> String:
	if not _active(d) or not _alive(w) or _dist(d.tile, w.tile) > 2:
		return ""
	if method == "" and sim.social_threads_enabled and sim.conversations.restitution.npc_offer(d,w):
		return "restitution"
	if method == "":
		method = _choose_method(d, w)
	if method == "":
		return ""
	tried.get_or_add("%d:%d" % [d.id, w.id], []).append(method)
	var res := ""
	match method:
		"bribe":
			var pay: int = mini(maxi(2, d.coins / 2 + 1), d.coins)
			d.say(_pick("bribe"))
			var take: float = 0.35 + 0.5 * w.tv("greed") - 0.55 * w.tv("honesty") + 0.08 * float(pay)
			if _is_player(w):
				take = 0.0   # the player is never forced: the coins go into your sleeve, the choice stays yours
			if pay > 0 and rng.randf() < take:
				d.coins -= pay
				w.coins += pay
				w.say(_pick("bribe_yes"))
				_drop_reports_about(w, d)
				stats["bribed"] += 1
				res = "bribed"
				sim.log_event("%s slips %d coins to %s. %s's memory gets suddenly short." % [sim.link(d), pay, sim.link(w), w.short_name()], false)
			else:
				w.say(_pick("bribe_no"))
				stats["refused"] += 1
				res = "refused"
				sim.log_event("%s tries to buy %s's silence. %s refuses." % [sim.link(d), sim.link(w), w.short_name()], true)
				witness(w, d, "bribery", "offer a bribe to keep quiet", w)
			saw_deed(d, "bribery", "slip coins to %s to keep quiet" % w.short_name(), w, {}, 4, [w])
		"threaten":
			var armed: bool = d.blade != null
			d.say(_pick("threat_blade" if armed else "threat"))
			var off: String = "drawn_blade" if armed else "intimidation"
			var fear: float = 0.3 + (d.fighting - w.tv("courage")) * 0.8 + (0.25 if armed else 0.0)
			if not _is_player(w) and rng.randf() < fear:
				w.say(_pick("threat_yes"))
				w.add_grudge(d, 0.4, "threatened me")
				w.add_memory("%s threatened me into silence." % d.short_name(), 0.9)
				_drop_reports_about(w, d)
				stats["threatened"] += 1
				res = "scared"
				sim.log_event("%s threatens %s into silence." % [sim.link(d), sim.link(w)], false)
			else:
				if not _is_player(w):
					w.say(_pick("threat_no"))
				res = "stood_firm"
				sim.log_event("%s threatens %s, who will not be scared off." % [sim.link(d), sim.link(w)], true)
				witness(w, d, off, "draw a blade on them" if armed else "threaten them", w)
			saw_deed(d, off, ("draw a blade on %s" if armed else "threaten %s") % w.short_name(), w, {}, 5, [w])
		"hold":
			d.say(_pick("hold"))
			var mins: float = 25.0 + 30.0 * clampf(d.fighting - w.fighting + 0.5, 0.0, 1.0)
			for p in [d, w]:
				if _is_player(p):
					continue
				p._abort()
				p.goal_key = "word_held"
				p.hold_until = sim.total_minutes + mins
				p.activity = "held"
				p.activity_left = mins
				p.goal_text = "Holding %s back" % w.short_name() if p == d else "Held back by %s" % d.short_name()
			stats["held"] += 1
			res = "held"
			sim.log_event("%s grabs %s and will not let them go." % [sim.link(d), sim.link(w)], true)
			saw_deed(d, "obstruction", "hold %s back by force" % w.short_name(), w, {}, -1, [w])
		"knock_out":
			d.say(_pick("hit"))
			w.take_hit("bruise", w.health() / 0.6 + 0.05)
			if w.is_down():
				w.on_downed(d)
				w.add_grudge(d, 0.6, "beat me senseless to keep me quiet")
				_drop_all_reports(w)
				stats["knocked_out"] += 1
				res = "knocked_out"
				sim.log_event("[b]%s knocks %s senseless.[/b] Whatever %s was going to say, it will not be said today." % [sim.link(d), sim.link(w), w.given_name], true)
			var armed2: bool = d.blade != null and rng.randf() < 0.5
			saw_deed(d, "armed_assault" if armed2 else "assault", "beat %s senseless" % w.short_name(), w, {}, -1, [w])
		"kill":
			d.say(_pick("kill"))
			kill(d, w, "murder")
			res = "killed"
	if res != "":
		d.add_memory({"bribed": "Bought %s's silence.", "refused": "%s would not take my coins.", "scared": "Frightened %s into silence.",
			"stood_firm": "%s would not be frightened.", "held": "Held %s back.", "knocked_out": "Knocked %s senseless to keep them quiet.",
			"killed": "Killed %s. Nobody must know."}[res] % w.short_name(), 0.95)
	return res


## A death by someone's hand. Bystanders who see it become witnesses to murder.
func kill(d, w, cause: String = "murder") -> void:
	if not _alive(w):
		return
	_drop_all_reports(w)
	reports.erase(w.id)
	stats["killed"] += 1
	if w.has_method("die"):
		w.die(cause, d)   # disciple.gd: grief, funeral, kin; and it asks us to look for witnesses
		return
	if not w.is_down():
		w.take_hit("cut", 2.0)
	w.set("dead", true)
	w.set("death_cause", cause)
	w.set("killer", d)
	sim.log_event("[color=#ff9090][b]%s kills %s.[/b][/color]" % [sim.link(d), sim.link(w)], true)
	var seen: Array = saw_deed(d, "murder", "killing %s" % w.short_name(), w, {}, -1, [w])
	if sim.kin != null:
		sim.kin.report_death(w, cause, d, seen)


## A witness who has been held, beaten or killed no longer carries anything: the culprit's
## exposure to them is gone too. Called by kin/death hooks and by tests.
func forget_witness(w) -> void:
	_drop_all_reports(w)
