extends RefCounted
## Hidden Hearts (systems-map.md §15): the Season's secret antagonists, and the raids.
##
## Eight kinds of hidden heart, each with secret goals and a way to be found out:
##   spy          Planted Disciple from a rival sect. Buys tools from a village contact, then works
##                at night: chips Guardian Array stones, steals a sutra, poisons the Prior, defiles the altar.
##   inside_man   Black Banner Inside Man. Signals the raiders from the back cliff the night before the
##                raid (they come by surprise), then loots the offering box while the temple fights.
##   schism       Schism Leader. An Elder who whispers disciples into a faction, then revolts.
##   carrier      Carrier of the Restless Dead. Spreads corpse qi; the taken get up at night.
##   night_blade  Night Blade. An assassin among the outer disciples: smoke, then a knife at a bedside.
##   gate_kicker  Gate Kicker. An outsider who challenges the temple's honour at the gate, hiding a reason.
##   yaoguai      Yaoguai in Disguise. A fox/snake/tiger/crane spirit living as a disciple; not always evil.
##   thief        Petty Thief. Uses the slice's existing theft-and-footprints system.
## Plus the raid itself: the Black Banner Sect at night, or an invading army at dawn.
##
## Being found out: witnesses and light sleepers add suspicion; at 1.0 the heart is exposed.
## Some have their own reveal (the cure burns the carrier's brow, a beaten Gate Kicker confesses,
## a Night Blade's target sees a face, a yaoguai's tells under the Great Bell).

const Outsider = preload("res://scripts/outsider.gd")
const TempleMap = preload("res://scripts/temple_map.gd")

const TITLES := {
	"spy": "Planted Disciple", "inside_man": "Black Banner Inside Man", "schism": "Schism Leader",
	"carrier": "Carrier of the Restless Dead", "night_blade": "Night Blade", "gate_kicker": "Gate Kicker",
	"yaoguai": "Yaoguai in Disguise", "thief": "Petty Thief",
}
const RIVAL_SECTS := ["the Withered Plum Sect", "the Nine Lantern Society", "the Iron Gourd Sect", "the Weeping Willow Pavilion"]
const SPY_GOALS := {
	"chip": "Chip a stone of the Guardian Array",
	"sutra": "Steal the sutra from the altar",
	"poison": "Put sleeping-death powder in the Prior's tea",
	"defile": "Defile the altar of the temple's focus",
}
const YAO := {
	"fox": {"tells": ["a red tail is glimpsed under their robe", "their shadow has pointed ears", "they eat a chicken raw, bones and all"]},
	"snake": {"tells": ["they shed a thin skin in the woodshed", "their tongue flicks out, forked", "their eyes do not blink for an hour"]},
	"tiger": {"tells": ["striped hairs are found on their pillow", "the temple dog will not go near them", "they growl in their sleep"]},
	"crane": {"tells": ["a long white feather falls from their sleeve", "they stand on one leg to read the board", "they eat fish whole"]},
}
const YAO_DESIRES := {
	"feed": "Drink the qi of four sleepers",
	"hide": "Stay hidden from the temple until the Season's end",
	"human": "Pray at five dawns and become human",
}
const KICKER_NAMES := ["Iron-Shin Gao", "Red Headband Lu", "Lonely Peak Yan", "Laughing Wolf Pei", "Barefoot Shen"]
const KICKER_SECRETS := {
	"scout": "Count the temple's fighters for the Black Banner",
	"master": "Find out what this temple did to their old master",
	"debt": "Repay a debt of honour without anyone knowing",
}
const NAMES_A := ["One-Eye", "Black", "Scar", "Crow", "Iron", "Mad", "Pale", "Big"]
const NAMES_B := ["Hu", "Zhang", "Ma", "Dog", "Lin", "Chu", "Bao", "Fang"]

var sim
var season
var rng: RandomNumberGenerator

var hearts: Array = []      # see _new_heart()
var raid: Dictionary = {}   # the Season's raid, if any
var units: Array = []       # Outsider nodes on the map (raiders, soldiers, the Gate Kicker)
var infection := {}         # disciple id -> corpse qi, 0..1 (1 = taken)
var cure := 0.0
var cure_started := false
var fallen := {}            # disciple id -> true: struck down for good by a Night Blade


# ---------------------------------------------------------------- setup

func _new_heart(type: String, d) -> Dictionary:
	var h := {"type": type, "title": TITLES[type], "who": -1 if d == null else d.id,
		"who_name": "" if d == null else d.full_title(), "goals": [], "suspicion": 0.0,
		"exposed": false, "fate": "", "data": {}}
	hearts.append(h)
	return h


func _goal(h: Dictionary, id: String, text: String) -> void:
	(h["goals"] as Array).append({"id": id, "text": text, "done": false})


func _set_done(h: Dictionary, id: String) -> void:
	for g in h["goals"]:
		if g["id"] == id and not g["done"]:
			g["done"] = true
			sim.log_event("[color=#ff8080](hidden heart)[/color] %s's goal done: %s." % [h["who_name"], g["text"]], false)


func _is_done(h: Dictionary, id: String) -> bool:
	for g in h["goals"]:
		if g["id"] == id:
			return g["done"]
	return false


func setup() -> void:
	# Never the player's own character: a secret role the game plays for you, and never tells you about,
	# is not a role at all.
	var you = sim.mode.player if sim.get("mode") != null else null
	var outers: Array = sim.cast.filter(func(d): return d.role == "outer")
	Seeded.shuffle(outers, rng)
	var taken := {}
	if you != null:
		taken[you.id] = true
	var pick := func(pred: Callable):
		for d in outers:
			if not taken.has(d.id) and pred.call(d):
				taken[d.id] = true
				return d
		return null

	# The raid: the Black Banner by night, or an invading army at dawn.
	# The Season director (season_director.gd) decides whether this Season has a raid at all, and
	# when: not every Season gets one. Without a director, the old odds.
	var director = sim.get("director")
	var r := rng.randf()
	if director != null:
		if director.planned("raid"):
			_plan_raid("banner" if r < 0.7 else "army", director.day_for("raid"))
	elif r < 0.6:
		_plan_raid("banner")
	elif r < 0.85:
		_plan_raid("army")

	# A Petty Thief nearly every Season.
	if rng.randf() < 0.85:
		var t = pick.call(func(d): return d.tv("honesty") < 0.55)
		if t != null:
			_setup_thief(t)
	# Two or three of the bigger hearts.
	var pool := ["spy", "schism", "carrier", "night_blade", "yaoguai"]
	Seeded.shuffle(pool, rng)
	var n := rng.randi_range(2, 3)
	if director != null:
		# A quiet Season keeps fewer secrets; a troubled one more.
		match String(director.flavour["id"]):
			"quiet":
				n = rng.randi_range(1, 2)
			"troubled":
				n = 3
			_:
				n = rng.randi_range(1, 3)
	for type in pool.slice(0, n):
		match type:
			"spy":
				var d = pick.call(func(x): return x.tv("honesty") < 0.6)
				if d != null:
					_setup_spy(d)
			"carrier":
				var d = pick.call(func(_x): return true)
				if d != null:
					_setup_carrier(d)
			"night_blade":
				var d = pick.call(func(_x): return true)
				if d != null:
					_setup_night_blade(d)
			"yaoguai":
				if rng.randf() < 0.6:
					var d = pick.call(func(_x): return true)
					if d != null:
						_setup_yaoguai(d)
			"schism":
				var leader = null
				for d in sim.cast:
					if (d.role == "incense" or d.role == "cook") and not taken.has(d.id) and d.tv("pride") + d.tv("sociability") > 0.9:
						leader = d
				if leader == null:
					leader = pick.call(func(x): return x.tv("pride") > 0.5)
				if leader != null:
					taken[leader.id] = true
					_setup_schism(leader)
	if not raid.is_empty() and raid["kind"] == "banner" and rng.randf() < 0.7:
		var d = pick.call(func(x): return x.tv("greed") > 0.45)
		if d != null:
			_setup_inside_man(d)
	var kicker_day := -1
	if director != null:
		kicker_day = director.day_for("gate_kicker")
	elif rng.randf() < 0.55:
		kicker_day = rng.randi_range(2, maxi(2, mini(4, season.length_days - 1)))
	if kicker_day > 0:
		var kh := _new_heart("gate_kicker", null)
		var secrets := KICKER_SECRETS.keys()
		var secret: String = secrets[rng.randi_range(0, secrets.size() - 1)]
		kh["who_name"] = KICKER_NAMES[rng.randi_range(0, KICKER_NAMES.size() - 1)]
		kh["data"] = {"arrive": kicker_day, "unit": null,
			"wins": 0, "losses": 0, "fought": {}, "secret": secret, "champion": -1, "bout": {}, "next": 0.0}
		_goal(kh, "honour", "Defeat three disciples at the gate")
		_goal(kh, "secret", KICKER_SECRETS[secret])
		sim.log_event("[color=#ff8080](hidden heart)[/color] A martial artist called %s is on the road, meaning to kick the temple's gate on Day %d. Secret reason: %s." % [kh["who_name"], kh["data"]["arrive"], KICKER_SECRETS[secret].to_lower()], false)


func _announce(h: Dictionary, d, extra: String) -> void:
	var goals: Array = []
	for g in h["goals"]:
		goals.append(g["text"].to_lower())
	sim.log_event("[color=#ff8080](hidden heart)[/color] %s is secretly a [b]%s[/b]%s. Goals: %s." % [d.label(), h["title"], extra, "; ".join(PackedStringArray(goals))], false)


func _setup_thief(d) -> void:
	var others: Array = sim.cast.filter(func(o): return o != d and o.role == "outer")
	if others.is_empty():
		return
	var victim = others[rng.randi_range(0, others.size() - 1)]
	var h := _new_heart("thief", d)
	h["data"] = {"victim": victim.id}
	_goal(h, "steal", "Steal something precious from %s" % victim.short_name())
	d.scheme = {"type": "steal", "target": victim.id, "stage": "waiting"}
	_announce(h, d, " with sticky fingers")


func _setup_spy(d) -> void:
	var h := _new_heart("spy", d)
	var keys := SPY_GOALS.keys()
	Seeded.shuffle(keys, rng)
	h["data"] = {"sect": RIVAL_SECTS[rng.randi_range(0, RIVAL_SECTS.size() - 1)], "contact": false, "night": -1, "todo": keys.slice(0, rng.randi_range(2, 3))}
	for k in h["data"]["todo"]:
		_goal(h, k, SPY_GOALS[k])
	_announce(h, d, " sent by " + h["data"]["sect"])


func _setup_inside_man(d) -> void:
	var h := _new_heart("inside_man", d)
	h["data"] = {"paid": rng.randi_range(20, 60)}
	_goal(h, "signal", "Signal the Black Banner from the back cliff the night before the raid")
	_goal(h, "loot", "Steal the offering silver while the temple fights")
	_announce(h, d, " (paid %d silver)" % h["data"]["paid"])


func _setup_schism(d) -> void:
	var h := _new_heart("schism", d)
	h["data"] = {"faction": {d.id: true}, "next": 0.0, "revolt": false}
	_goal(h, "faction", "Win over two in every five of the temple")
	_goal(h, "seat", "Take the Prior's seat")
	_announce(h, d, ", convinced the Prior has strayed from the Way")


func _setup_carrier(d) -> void:
	var h := _new_heart("carrier", d)
	var origins := ["touched a corpse on the mountain road", "nursed a coughing pilgrim", "slept in a ruined shrine", "practises a forbidden corpse-qi manual"]
	h["data"] = {"origin": origins[rng.randi_range(0, origins.size() - 1)], "spread": 0, "risen": false, "night": -1}
	_goal(h, "spread", "Spread corpse qi to four disciples")
	_goal(h, "raise", "Raise the dead before the Great Bell")
	_announce(h, d, " who %s" % h["data"]["origin"])


func _setup_night_blade(d) -> void:
	var h := _new_heart("night_blade", d)
	var target = null
	for o in sim.cast:
		if o.role == "prior" and rng.randf() < 0.5:
			target = o
	if target == null:
		var others: Array = sim.cast.filter(func(o): return o != d)
		others.sort_custom(func(a, b): return a.fighting + (0.5 if a.blade != null else 0.0) > b.fighting + (0.5 if b.blade != null else 0.0))
		target = others[0]
	d.fighting = maxf(d.fighting, rng.randf_range(0.55, 0.75))
	h["data"] = {"target": target.id, "smoke": false, "night": -1, "tries": 0}
	var knife = sim.gear.make("knife")
	h.data["knife_uid"] = knife.uid
	if sim.gear.receive(d,knife)=="":
		sim.gear._to_ground(d.tile,knife)
	_goal(h, "strike", "Strike down %s" % target.short_name())
	_goal(h, "unseen", "Never be unmasked")
	_announce(h, d, " hired to kill %s" % target.short_name())


func _setup_yaoguai(d) -> void:
	var h := _new_heart("yaoguai", d)
	var kinds := YAO.keys()
	var desires := YAO_DESIRES.keys()
	var desire: String = desires[rng.randi_range(0, desires.size() - 1)]
	h["data"] = {"kind": kinds[rng.randi_range(0, kinds.size() - 1)], "desire": desire, "fed": 0, "dawns": 0, "night": -1, "human": false}
	_goal(h, desire, YAO_DESIRES[desire])
	_announce(h, d, " (a %s spirit)" % h["data"]["kind"])


func _plan_raid(kind: String, on_day: int = -1) -> void:
	var slen: int = season.length_days
	var day := rng.randi_range(maxi(3, slen - 3), maxi(3, slen - 1))
	if on_day >= 3:
		day = on_day
	if kind == "banner":
		raid = {"kind": "banner", "name": "the Black Banner Sect", "day": day, "minute": 1320.0 + rng.randf_range(0.0, 60.0),
			"size": rng.randi_range(4, 6), "from": season.GATE, "target_kind": "altar" if rng.randf() < 0.5 else "node",
			"node": -1, "state": "pending", "surprise": false, "warned": false, "hold": 0.0, "heroes": {}, "alarm_at": 0.0, "end_at": 0.0}
	else:
		var warlords := ["Warlord Kang", "the Prince of Qiao", "General Iron Ox"]
		raid = {"kind": "army", "name": "the army of " + warlords[rng.randi_range(0, warlords.size() - 1)], "day": day,
			"minute": 330.0, "size": rng.randi_range(7, 10), "from": season.GATE, "target_kind": "altar", "node": -1,
			"state": "pending", "surprise": false, "warned": false, "hold": 0.0, "heroes": {}, "alarm_at": 0.0, "end_at": 0.0}
	sim.log_event("[color=#ff8080](secret)[/color] %s will attack on Day %d at %s." % [_cap(raid["name"]), day, sim.fmt_time(raid["minute"])], false)


# ---------------------------------------------------------------- helpers

func _by(id: int):
	return sim.by_id.get(id, null)


func _dude(h: Dictionary):
	return _by(int(h["who"])) if int(h["who"]) >= 0 else null


func heart_of(d) -> Dictionary:
	for h in hearts:
		if int(h["who"]) == d.id:
			return h
	return {}


func held(d) -> bool:
	var h := heart_of(d)
	return not h.is_empty() and (h["fate"] == "confined" or h["fate"] == "banished" or h["fate"] == "fled")


func is_disgraced(d) -> bool:
	return d.rank.begins_with("Disgraced")


func _night_window() -> bool:
	var m: float = sim.minute_of_day()
	return m >= 1380.0 or m < 210.0


func _night_key() -> int:
	return sim.day() if sim.minute_of_day() >= 1380.0 else sim.day() - 1


func _cap(t: String) -> String:
	return t.left(1).to_upper() + t.substr(1)


func _dist(a: Vector2i, b: Vector2i) -> int:
	return absi(a.x - b.x) + absi(a.y - b.y)


func _free_time() -> bool:
	var m: float = sim.minute_of_day()
	return (m >= 780.0 and m < 1020.0) or (m >= 1095.0 and m < 1250.0)


## Who notices the actor doing something they shouldn't. Awake people nearby may see it;
## sleepers in the same room may wake to an empty bed or a shadow. Good Fortune helps the actor.
## offence: a word.gd offence id; anyone who sees it may run to an Elder. "" = only suspicion.
func _witness(h: Dictionary, actor, radius: int, what: String, offence: String = "") -> void:
	for d in sim.cast:
		if d == actor or d.is_down() or d.gone or d.dead:
			continue
		if _dist(d.tile, actor.tile) > radius or not sim.map.in_view(d.tile, actor.tile):
			continue
		var add := 0.0
		if d.asleep:
			if sim.map.room_at(d.tile) == sim.map.room_at(actor.tile) and not sim.roll(actor, 1.0 - (0.06 + 0.12 * d.tv("curiosity"))):
				add = 0.2
				d.add_memory("Woke in the night and saw a shadow near the %s. It looked like %s." % [sim.map.room_name(sim.map.room_at(actor.tile)), actor.short_name()], 0.6)
		elif not sim.roll(actor, 1.0 - (0.3 + 0.4 * d.tv("curiosity"))):
			add = 0.45
			d.add_memory("Saw %s %s." % [actor.short_name(), what], 0.8)
			d.bark("witness", {"thief": actor.given_name, "victim": "someone"})
		if add > 0.0 and offence != "" and sim.get("word") != null and sim.word.can_see(d, actor):
			sim.word.witness(d, actor, offence, what)
		if add > 0.0:
			h["suspicion"] = float(h["suspicion"]) + add * (0.6 + 0.6 * d.tv("honesty"))
			sim.log_event("%s notices %s %s. (Suspicion of the %s: %.2f)" % [d.label(), actor.label(), what, h["title"], h["suspicion"]], false)
			if float(h["suspicion"]) >= 0.5 and not h["data"].get("whispered", false):
				h["data"]["whispered"] = true
				sim.log_event("Whispers at the well: somebody has been seen creeping about where they should not be.", true)


# ---------------------------------------------------------------- per-minute

func minute() -> void:
	var m: float = sim.minute_of_day()
	_raid_minute(m)
	if season.ended:
		return
	_infection_minute()
	if season.ended:
		return
	for h in hearts:
		match h["type"]:
			"gate_kicker":
				_kicker_minute(h, m)
			"yaoguai":
				_yaoguai_minute(h, m)
			"schism":
				_schism_minute(h, m)
				if season.ended:
					return
			"thief":
				_thief_minute(h)
		if not h["exposed"] and float(h["suspicion"]) >= 1.0 and int(h["who"]) >= 0:
			_expose(h, "The Hall of Discipline puts the whispers together")
	# Those struck down by a Night Blade stay down.
	for id in fallen.keys():
		var v = _by(id)
		if v != null and not v.is_down():
			v.take_hit("cut", 1.0)


func new_day() -> void:
	for h in hearts:
		var d = _dude(h)
		match h["type"]:
			"spy":
				var data: Dictionary = h["data"]
				if data.get("poisoned", false):
					data["poisoned"] = false
					_poison_takes(h)
				if data.get("defiled", false):
					data["defiled"] = false
					sim.log_event("[color=#ff8080][b]Sacrilege![/b][/color] The altar of %s is found smeared with dog's blood. The incense keeper weeps." % sim.focus["name"], true)
					season.add_moment("The altar was found defiled.", 0.7, "sacrilege", [])
				if data.get("sutra_gone", false):
					data["sutra_gone"] = false
					sim.log_event("The sutra case on the altar is empty! The temple's oldest sutra is gone.", true)
			"yaoguai":
				if d != null and h["data"]["desire"] == "human" and not h["exposed"] and d.prayed_minutes >= 10.0:
					h["data"]["dawns"] = int(h["data"]["dawns"]) + 1
					if int(h["data"]["dawns"]) >= 5 and not h["data"]["human"]:
						h["data"]["human"] = true
						_set_done(h, "human")
						sim.log_event("[color=#ff8080](hidden heart)[/color] At dawn prayer, %s feels the last of the %s's tail slip away. They are human now." % [d.label(), h["data"]["kind"]], false)
						season.add_moment("A %s spirit became human at dawn prayer." % h["data"]["kind"], 0.8, "yaoguai", [d.id])
	# Corpse qi: the temple researches a cure once it has noticed.
	if cure_started and cure < 1.0:
		var prior_up := false
		for d in sim.cast:
			if d.role == "prior" and not d.is_down():
				prior_up = true
		cure = minf(1.0, cure + 0.3 + (0.15 if prior_up else 0.0))
		if cure >= 1.0:
			sim.log_event("[b]The cure is found:[/b] sticky rice poultices and yellow talismans brushed in cinnabar. The sick are treated.", true)
			sim.notices.append({"kind": "cure", "title": "CURE", "by": "the Prior",
				"text": "Corpse qi is cure by sticky rice. Please do not eat the medicine rice. It is not lunch."})
			sim.notices_version += 1
			for h in hearts:
				if h["type"] == "carrier" and not h["exposed"]:
					var c = _dude(h)
					if c != null:
						_expose(h, "A talisman pressed to %s's brow smokes and blackens" % c.short_name())
	# The army sends word ahead; scouts may glimpse the Black Banner.
	if not raid.is_empty() and raid["state"] == "pending":
		var until: int = int(raid["day"]) - sim.day()
		if raid["kind"] == "army" and until == 2 and not raid["warned"]:
			raid["warned"] = true
			sim.log_event("[b]A refugee reaches the gate:[/b] %s marches up the valley and will be here in two days." % raid["name"], true)
			sim.notices.append({"kind": "warning", "title": "ARMY", "by": "the Gatekeeper",
				"text": "ARMY is come. Two days. Many spear. Please to sharpen broom."})
			sim.notices_version += 1
		elif raid["kind"] == "banner" and until == 1 and not raid["warned"] and not raid["surprise"] and rng.randf() < 0.5:
			raid["warned"] = true
			sim.log_event("A woodcutter swears he saw black banners in the pines below the back cliff.", true)


func on_great_bell() -> void:
	for h in hearts:
		if h["type"] == "yaoguai" and not h["exposed"] and not h["data"]["human"]:
			var d = _dude(h)
			if d != null:
				d.say("(clutches their ears)")
				h["suspicion"] = float(h["suspicion"]) + 0.35
				sim.log_event("At the first stroke of the Great Bell, %s cries out and clutches their ears." % d.label(), true)


func danger_reason() -> String:
	# An army on the way: the Prior may decide to descend rather than fight (not always).
	if not raid.is_empty() and raid["kind"] == "army" and raid["warned"] and raid["state"] == "pending" and int(raid["day"]) - sim.day() <= 1 and rng.randf() < 0.08:
		return "an army is marching on the temple"
	if not raid.is_empty() and raid["state"] == "active":
		var standing := 0
		var downed := 0
		for d in sim.cast:
			if d.goal_key == "season:defend" or d.is_down():
				if d.is_down():
					downed += 1
				else:
					standing += 1
		if downed > standing and downed >= 3:
			return "the raiders are winning"
	if _taken_fraction() >= 0.25:
		return "corpse qi is emptying the halls"
	return ""


# ---------------------------------------------------------------- candidates and plans

func candidates(d) -> Array:
	var c: Array = []
	var h := heart_of(d)
	if not h.is_empty():
		if h["fate"] == "confined":
			return [{"key": "season:confined", "score": 3.0}]
		if h["fate"] == "banished" or h["fate"] == "fled":
			return [{"key": "season:banished", "score": 3.0}]
		if not h["exposed"]:
			c.append_array(_own_candidates(h, d))
	# Raids: the brave defend, the rest hide.
	if not raid.is_empty() and raid["state"] == "active" and sim.total_minutes >= float(raid["alarm_at"]):
		var brave: float = 0.6 * d.tv("courage") + 0.4 * d.fighting + (0.2 if d.blade != null else 0.0) + (0.3 if d.role == "prior" else 0.0)
		if brave >= 0.45 and d.health() > 0.4:
			c.append({"key": "season:defend", "score": 1.15})
		else:
			c.append({"key": "season:hide", "score": 1.12})
	# The Gate Kicker's chosen opponent.
	for kh in hearts:
		if kh["type"] == "gate_kicker" and int(kh["data"]["champion"]) == d.id and kh["data"]["bout"].is_empty():
			c.append({"key": "season:h:answer", "score": 1.2})
	return c


func _own_candidates(h: Dictionary, d) -> Array:
	var c: Array = []
	var data: Dictionary = h["data"]
	match h["type"]:
		"spy":
			if not data["contact"] and _free_time():
				c.append({"key": "season:h:contact", "score": 0.92})
			elif data["contact"] and _night_window() and int(data["night"]) != _night_key() and _next_spy_goal(h) != "":
				c.append({"key": "season:h:spy_night", "score": 1.25})
		"inside_man":
			if not raid.is_empty() and raid["state"] == "pending" and not _is_done(h, "signal") and _night_window() and _night_key() == int(raid["day"]) - 1:
				c.append({"key": "season:h:signal", "score": 1.25})
			if not raid.is_empty() and raid["state"] == "active" and not _is_done(h, "loot"):
				c.append({"key": "season:h:loot", "score": 1.3})
		"schism":
			if _free_time() and sim.total_minutes >= float(data["next"]) and not data["revolt"]:
				c.append({"key": "season:h:recruit", "score": 0.94})
		"carrier":
			if _night_window() and int(data["night"]) != _night_key() and sim.day() % 2 == 0:
				c.append({"key": "season:h:breathe", "score": 1.2})
		"night_blade":
			if not _is_done(h, "strike") and _night_window() and int(data["night"]) != _night_key() and sim.day() >= 2:
				c.append({"key": "season:h:strike", "score": 1.25})
		"yaoguai":
			if data["desire"] == "feed" and _night_window() and int(data["night"]) != _night_key():
				c.append({"key": "season:h:feed", "score": 1.22})
	return c


func plan_for(d, key: String) -> Array:
	var h := heart_of(d)
	match key:
		"season:confined":
			return [{"walk": sim.map.spot_in(["woodshed"], Vector2i(38, 25), 2), "text": "Led to the Woodshed under guard"},
				{"act": "kneel", "mins": 120.0, "text": "Kneeling in confinement, awaiting judgement"}]
		"season:banished":
			var spot: Vector2i = season.BACK_CLIFF if h.get("fate", "") == "fled" else season.GATE
			return [{"walk": spot, "text": "Leaving the temple"},
				{"act": "gone", "mins": 240.0, "text": "Gone from the temple" if h.get("fate", "") == "fled" else "Cast out, sitting outside the Mountain Gate"}]
		"season:defend":
			return [{"call": _approach_raider.bind(d)}]
		"season:hide":
			return [{"walk": d.bed_tile, "text": "Running to hide"},
				{"act": "cower", "mins": 30.0, "text": "Hiding from the raiders, barely breathing"}]
		"season:h:answer":
			return [{"call": _approach_kicker.bind(d)}]
	if h.is_empty():
		return []
	var data: Dictionary = h["data"]
	match key:
		"season:h:contact":
			return [{"walk": season.GATE, "text": "Strolling to the Mountain Gate"},
				{"act": "haggle", "mins": 20.0, "text": "Buying sleeping incense and a fake waist token from the %s's village contact" % h["title"],
					"cover": "Buying pears from a pedlar at the gate", "done": _spy_contact.bind(h, d)}]
		"season:h:spy_night":
			var goal := _next_spy_goal(h)
			data["night"] = _night_key()
			var spot: Vector2i = season.ALTAR_SPOT
			var text := ""
			match goal:
				"chip":
					var i: int = season.strongest_node()
					data["node"] = i
					spot = season.node_tile(i)
					text = "Chipping the inscription off the %s" % season.node_name(i)
				"sutra":
					text = "Lifting the sutra from the altar"
				"defile":
					text = "Smearing dog's blood on the altar"
				"poison":
					var prior = _prior()
					if prior == null:
						_set_done(h, "poison")
						return []
					spot = prior.bed_tile
					text = "Dripping powder into the Prior's bedside tea"
			return [{"walk": spot, "text": "Creeping out in the dark"},
				{"act": "sabotage", "mins": 12.0, "text": text, "cover": "Sleepwalking?", "done": _spy_deed.bind(h, d, goal)}]
		"season:h:signal":
			return [{"walk": season.BACK_CLIFF, "text": "Slipping out to the back cliff with a shuttered lantern"},
				{"act": "signal", "mins": 10.0, "text": "Flashing a lantern to the Black Banner below", "cover": "Looking at the stars", "done": _signal_done.bind(h, d)}]
		"season:h:loot":
			return [{"walk": season.ALTAR_SPOT, "text": "Running for the Great Hall while everyone fights"},
				{"act": "loot", "mins": 5.0, "text": "Prying open the offering box", "cover": "Guarding the altar", "done": _loot_done.bind(h, d)}]
		"season:h:recruit":
			data["next"] = sim.total_minutes + 60.0
			var target = _recruit_target(h, d)
			if target == null:
				return []
			var near: Vector2i = target.tile + Vector2i(1, 0)
			if not sim.map.walkable(near):
				near = target.tile
			return [d._approach_step(near, target, "Seeking out %s for a quiet word" % target.short_name()),
				{"act": "whisper", "mins": 15.0, "text": "Whispering to %s that the Prior has strayed from the Way" % target.short_name(),
					"cover": "Chatting with %s" % target.short_name(), "done": _recruit.bind(h, d, target)}]
		"season:h:breathe":
			data["night"] = _night_key()
			var victim = _sleeper_victim(d)
			if victim == null:
				return []
			return [{"walk": victim.bed_tile, "text": "Drifting between the beds"},
				{"act": "breathe", "mins": 5.0, "text": "Breathing grave-cold qi over %s's face" % victim.short_name(), "cover": "Sleepwalking?",
					"done": _breathe.bind(h, d, victim)}]
		"season:h:feed":
			data["night"] = _night_key()
			var victim = _sleeper_victim(d)
			if victim == null:
				return []
			return [{"walk": victim.bed_tile, "text": "Padding silently between the beds"},
				{"act": "feed", "mins": 6.0, "text": "Drinking %s's qi as they sleep" % victim.short_name(), "cover": "Sleepwalking?",
					"done": _feed.bind(h, d, victim)}]
		"season:h:strike":
			data["night"] = _night_key()
			var target = _by(int(data["target"]))
			if target == null or target.gone or target.dead or _knife_slot(h,d)=="":
				return []
			var steps: Array = []
			if not data["smoke"]:
				steps.append({"walk": sim.map.spot_in(["woodshed"], Vector2i(37, 24)), "text": "Carrying oily rags to the Woodshed"})
				steps.append({"act": "smoke", "mins": 4.0, "text": "Lighting a smoky fire as a distraction", "cover": "Fetching firewood", "done": _smoke.bind(h, d)})
			steps.append({"call": _stalk.bind(h, d)})
			return steps
	return []


func _prior():
	for d in sim.cast:
		if d.role == "prior":
			return d
	return null


func _sleeper_victim(d):
	var best = null
	var best_d := 9999
	for o in sim.cast:
		if o == d or not o.asleep or o.is_down():
			continue
		var dist := _dist(o.tile, d.tile) + rng.randi_range(0, 8)
		if dist < best_d:
			best_d = dist
			best = o
	return best


# ---------------------------------------------------------------- the Planted Disciple

func _next_spy_goal(h: Dictionary) -> String:
	for k in h["data"]["todo"]:
		if not _is_done(h, k) and not h["data"].get("tried_" + k, false):
			return k
	return ""


func _spy_contact(h: Dictionary, d) -> void:
	h["data"]["contact"] = true
	sim.log_event("%s buys sleeping incense, a lock pick and a fake waist token from a pedlar nobody knows. (%s's contact)" % [d.label(), h["data"]["sect"]], false)
	for o in sim.cast:
		if o != d and not o.asleep and _dist(o.tile, d.tile) <= 4 and sim.map.in_view(o.tile, d.tile) and rng.randf() < 0.3 * o.tv("curiosity"):
			h["suspicion"] = float(h["suspicion"]) + 0.15
			o.add_memory("Saw %s buy something odd from a pedlar nobody knows." % d.short_name(), 0.4)


func _spy_deed(h: Dictionary, d, goal: String) -> void:
	var data: Dictionary = h["data"]
	data["tried_" + goal] = true
	match goal:
		"chip":
			var i: int = data.get("node", 0)
			season.sabotage_node(i, 0.45, d)
			sim.log_event("%s chips the inscription off the %s." % [d.label(), season.node_name(i)], false)
			_set_done(h, "chip")
		"sutra":
			data["sutra_gone"] = true
			season.add_favour(-0.04, "sutra stolen")
			_set_done(h, "sutra")
		"defile":
			data["defiled"] = true
			season.add_favour(-0.25, "the altar defiled")
			_set_done(h, "defile")
		"poison":
			data["poisoned"] = true
	var deed: Dictionary = {"chip": ["array_sabotage", "chipping the inscription off a Guardian Array stone"],
		"sutra": ["theft", "stealing a sutra from the Pavilion"], "defile": ["desecration", "defiling the altar"],
		"poison": ["poisoning", "slipping something into the Prior's tea"]}.get(goal, ["trespass", "creeping about at night"])
	_witness(h, d, 5, deed[1], deed[0])


func _poison_takes(h: Dictionary) -> void:
	var prior = _prior()
	if prior == null:
		return
	if sim.roll(prior, 0.35):
		sim.log_event("%s sips the morning tea, frowns at the bitter taste and spits it out. \"Who brew this? It taste of almonds and betrayal.\"" % prior.label(), true)
		h["suspicion"] = float(h["suspicion"]) + 0.3
		return
	prior.take_hit("internal", 1.2)
	_set_done(h, "poison")
	sim.log_event("[color=#ff8080][b]%s collapses at dawn, lips blue![/b][/color] Poison. The Prior is Down." % prior.label(), true)
	season.add_moment("The Prior was poisoned.", 0.85, "poison", [prior.id])


# ---------------------------------------------------------------- the Inside Man and the raid

func _signal_done(h: Dictionary, d) -> void:
	_set_done(h, "signal")
	raid["surprise"] = true
	raid["from"] = season.BACK_CLIFF
	raid["size"] = int(raid["size"]) + 1
	sim.log_event("%s flashes a shuttered lantern three times from the back cliff. Below, black banners answer." % d.label(), false)
	_witness(h, d, 6, "signalling with a lantern from the back cliff", "aiding_raiders")


func _loot_done(h: Dictionary, d) -> void:
	_set_done(h, "loot")
	season.add_favour(-0.05, "the offering box robbed")
	h["fate"] = "fled"
	sim.log_event("%s pries open the offering box, stuffs their sleeves with silver and runs for the back cliff!" % d.label(), true)
	season.add_moment("%s robbed the offering box and fled with the Black Banner." % d.short_name(), 0.75, "betrayal", [d.id])
	h["exposed"] = true


func start_raid_now() -> void:
	if raid.is_empty():
		_plan_raid("banner" if rng.randf() < 0.6 else "army")
	if raid["state"] != "pending":
		return
	raid["day"] = sim.day()
	raid["minute"] = sim.minute_of_day()
	_begin_raid()


func _raid_minute(m: float) -> void:
	if raid.is_empty():
		return
	if raid["state"] == "pending":
		if sim.day() > int(raid["day"]) or (sim.day() == int(raid["day"]) and m >= float(raid["minute"])):
			_begin_raid()
		return
	if raid["state"] != "active":
		if float(raid["end_at"]) > 0.0 and sim.total_minutes >= float(raid["end_at"]):
			raid["end_at"] = 0.0
			for u in units.duplicate():
				if u.kind != "challenger":
					units.erase(u)
					u.queue_free()
			sim.log_event("The captured raiders are roped together and marched down to the magistrate.", true)
		return
	var standing := 0
	for u in units:
		if u.kind == "challenger" or not u.active():
			continue
		u.tick_minute()
		standing += 1
		# The brave who stand beside a raider hit it; the raider hits back at anyone in reach.
		var fighting := false
		for d in sim.cast:
			if d.goal_key == "season:defend" and not d.is_down() and _dist(d.tile, u.tile) <= 1:
				raid["heroes"][d.id] = true
				sim.combat.exchange(d, u, "beast")
				fighting = true
		if u.is_down():
			sim.log_event("%s falls and is tied up with bell rope." % u.label(), true)
			continue
		var near: Array = sim.cast.filter(func(x): return not x.is_down() and _dist(x.tile, u.tile) <= 1)
		if not near.is_empty():
			sim.combat.exchange(u, near[rng.randi_range(0, near.size() - 1)], "beast")
			fighting = true
		# Beaten raiders give up. At a stone of the Array they break off at once: nobody chips
		# at a seal with the temple's fists in their ribs.
		var beaten: bool = u.health() < 0.25
		if beaten and u.state != "fleeing" and (raid["target_kind"] == "node" or rng.randf() < 0.05):
			u.state = "fleeing"
			u.path.clear()
			u.say("Retreat!")
			sim.log_event("%s breaks and runs for the wall!" % u.label(), true)
		elif u.state == "holding":
			if raid["target_kind"] == "node":
				if not fighting and not beaten:
					season.sabotage_node(int(raid["node"]), 0.012, u)
			else:
				raid["hold"] = float(raid["hold"]) + 1.0 / 3.0
			if rng.randf() < 0.004:
				u.say("Burn it!")
				season.start_fire(u.tile, u, "a raider's torch")
	if raid["target_kind"] == "altar" and float(raid["hold"]) >= 90.0:
		raid["state"] = "won"
		season.end_season("ruin", "raid" if raid["kind"] == "banner" else "army", _cap(raid["name"]))
		return
	if standing == 0:
		_end_raid()


func _begin_raid() -> void:
	raid["state"] = "active"
	if sim.get("director") != null:
		sim.director.note("raid")
	var n: int = raid["size"]
	for kh in hearts:
		if kh["type"] == "gate_kicker" and kh["data"]["secret"] == "scout" and not kh["exposed"] and int(kh["data"]["arrive"]) <= sim.day():
			n += 2
			_set_done(kh, "secret")
	for h in hearts:
		if h["type"] == "inside_man" and h["exposed"]:
			raid["surprise"] = false
			raid["from"] = season.GATE
			raid["warned"] = true
	if raid["target_kind"] == "node":
		raid["node"] = season.strongest_node()
	var target: Vector2i = season.ALTAR_SPOT if raid["target_kind"] == "altar" else season.node_tile(int(raid["node"]))
	var banner: bool = raid["kind"] == "banner"
	for i in n:
		var u := Outsider.new()
		u.sim = sim
		u.map = sim.map
		u.rng = rng
		u.kind = ("captain" if i == 0 else "raider") if banner else ("officer" if i == 0 else "soldier")
		u.display_name = ("%s %s" % [NAMES_A[rng.randi_range(0, NAMES_A.size() - 1)], NAMES_B[rng.randi_range(0, NAMES_B.size() - 1)]])
		if i == 0:
			u.display_name = ("Black Banner Captain " if banner else "Captain ") + u.display_name
		u.skill = rng.randf_range(0.4, 0.6) + (0.25 if i == 0 else 0.0)
		if banner:
			u.robe = Color(0.1, 0.1, 0.12)
			u.banner = Color(0.02, 0.02, 0.02)
		else:
			u.robe = Color(0.45, 0.2, 0.15)
			u.banner = Color(0.8, 0.1, 0.1)
			u.style = {"name": "Army Spear", "move": "spear thrust", "verb": "spears", "dmg": "cut"}
			u.signature = {"name": "Phalanx Charge", "verb": "charges with the Phalanx Charge into", "dmg": "bruise", "power": 1.8}
		var from: Vector2i = raid["from"]
		u.tile = season._walkable_near(from + Vector2i(i % 3 - 1, 0))
		u.target = season._walkable_near(target + Vector2i(i % 3 - 1, i / 3))
		units.append(u)
		sim.add_child(u)
	raid["alarm_at"] = sim.total_minutes + (15.0 if raid["surprise"] else 0.0)
	var where := "over the back cliff, in silence" if raid["surprise"] else "through the Mountain Gate"
	var aim := "the altar and the temple's treasures" if raid["target_kind"] == "altar" else "the %s of the Guardian Array" % season.node_name(int(raid["node"]))
	sim.log_event("[color=#ff6060][b]RAID! %s comes %s![/b][/color] %d of them, heading for %s." % [_cap(raid["name"]), where, n, aim], true)
	sim.notices.append({"kind": "warning", "title": "RAID", "by": "the Gatekeeper",
		"text": "RAID. %s is inside. Brave ones, take staff. Others, please to hide under bed, quietly." % _cap(raid["name"])})
	sim.notices_version += 1
	sim.conversations.news.happened("raid", [], raid["from"], str(raid["name"]))
	season.add_moment("%s attacked the temple." % _cap(raid["name"]), 0.9, "raid", [])


func _end_raid() -> void:
	raid["state"] = "repelled"
	raid["end_at"] = sim.total_minutes + 60.0
	var names: Array = []
	for id in raid["heroes"].keys():
		var d = _by(id)
		if d == null:
			continue
		names.append(d.short_name())
		d.fame += 0.3
		d.face += 0.2
		d.mood = minf(1.0, d.mood + 0.4)
		d.add_memory("Fought off %s." % raid["name"], 1.0)
	var captured := 0
	for u in units:
		if u.kind != "challenger" and u.down:
			captured += 1
	var heroes := ", ".join(PackedStringArray(names)) if not names.is_empty() else "nobody in particular"
	sim.log_event("[b]The raid is driven off![/b] %d raiders captured. Heroes: %s." % [captured, heroes], true)
	sim.notices.append({"kind": "heroes", "title": "HEROES", "by": "the Prior",
		"text": "HEROES. %s is run away. Thank you to %s. Tonight everybody get extra pickle and also tofu." % [_cap(raid["name"]), heroes]})
	sim.notices_version += 1
	season.add_favour(0.1, "the temple defended")
	sim.conversations.news.happened("raid_over", raid["heroes"].keys(), season.GATE, str(raid["name"]))
	season.add_moment("%s was driven off by %s." % [_cap(raid["name"]), heroes], 0.9, "raid", raid["heroes"].keys())


func _approach_raider(d) -> Array:
	var best = null
	var best_d := 9999
	for u in units:
		if u.kind == "challenger" or not u.active():
			continue
		var dist := _dist(u.tile, d.tile)
		if dist < best_d:
			best_d = dist
			best = u
	if best == null:
		return []
	var target: Vector2i = best.tile
	for off in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		if sim.map.walkable(best.tile + off):
			target = best.tile + off
			break
	if d.blade != null and rng.randf() < 0.3:
		d.say("%s, wake up!" % d.blade["name"])
	return [d._approach_step(target, best, "Charging %s" % best.short_name(), 1),
		{"act": "fight_raider", "mins": 2.0, "text": "Fighting %s" % best.short_name()}]


# ---------------------------------------------------------------- the Gate Kicker

func _kicker_minute(h: Dictionary, m: float) -> void:
	var data: Dictionary = h["data"]
	var u = data["unit"]
	if u == null:
		if sim.day() == int(data["arrive"]) and m >= 600.0 and not data.get("came", false):
			data["came"] = true
			if sim.get("director") != null:
				sim.director.note("gate_kicker")
			u = Outsider.new()
			u.sim = sim
			u.map = sim.map
			u.rng = rng
			u.kind = "challenger"
			u.display_name = h["who_name"]
			u.skill = rng.randf_range(0.7, 0.95)
			u.robe = Color(0.55, 0.45, 0.3)
			u.style = {"name": "Mountain-Splitting Kick", "move": "gate kick", "verb": "kicks", "dmg": "bruise"}
			u.signature = {"name": "Kick That Shames the Gate", "verb": "unleashes the Kick That Shames the Gate on", "dmg": "internal", "power": 2.0}
			u.tile = season.GATE
			u.target = season._walkable_near(season.GATE + Vector2i(0, -4))
			data["unit"] = u
			units.append(u)
			sim.add_child(u)
			u.say("Is anybody here know kung fu?")
			sim.log_event("[b]BANG![/b] %s kicks the Mountain Gate open: \"Your temple is famous? I will see. Send me your best, one by one.\"" % u.label(), true)
			sim.notices.append({"kind": "challenge", "title": "CHALLENGE", "by": h["who_name"],
				"text": "CHALLENGE. %s is wait at the gate. Beat me or your temple is lose face in nine provinces." % h["who_name"]})
			sim.notices_version += 1
		return
	if not u.active():
		return
	if u.state == "advancing" and _dist(u.tile, u.target) <= 1:
		u.state = "waiting"
	u.tick_minute()
	var bout: Dictionary = data["bout"]
	if not bout.is_empty():
		_kicker_bout(h, u, bout)
		return
	# During free time, once an hour, the Prior sends the next champion.
	if m >= 780.0 and m < 1020.0 and sim.total_minutes >= float(data["next"]) and int(data["champion"]) < 0:
		var best = null
		for d in sim.cast:
			if data["fought"].has(d.id) or d.is_down() or d.health() < 0.6 or held(d) or d.role == "cook":
				continue
			if best == null or d.fighting > best.fighting:
				best = d
		if best == null:
			_kicker_leaves(h, u, "Nobody else is left to fight. Temple of cowards!")
			return
		data["champion"] = best.id
		sim.log_event("The Prior sends %s to answer the challenge at the gate." % best.label(), true)
	# Gives up after the second day of nobody beating them.
	if sim.day() >= int(data["arrive"]) + 2 and m >= 1020.0:
		_kicker_leaves(h, u, "This temple is boring. I go.")


func _approach_kicker(d) -> Array:
	for kh in hearts:
		if kh["type"] == "gate_kicker" and int(kh["data"]["champion"]) == d.id:
			var u = kh["data"]["unit"]
			if u == null or not u.active():
				return []
			var spot: Vector2i = u.tile
			for off in [Vector2i(0, -1), Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(1, -1), Vector2i(-1, -1)]:
				if sim.map.walkable(u.tile + off):
					spot = u.tile + off
					break
			return [{"walk": spot, "text": "Walking out to face %s" % u.short_name()},
				{"call": _start_bout.bind(kh, d)}]
	return []


func _start_bout(h: Dictionary, d) -> Array:
	var data: Dictionary = h["data"]
	var u = data["unit"]
	if u != null and u.active() and _dist(d.tile, u.tile) > 2 and int(data.get("chase", 0)) < 6:
		data["chase"] = int(data.get("chase", 0)) + 1   # the Kicker paces about: follow them
		return _approach_kicker(d)
	data["chase"] = 0
	if u == null or _dist(d.tile, u.tile) > 2:
		data["champion"] = -1
		return []
	data["bout"] = {"d": d.id, "rounds": 0}
	data["fought"][d.id] = true
	sim.log_event("[b]At the gate:[/b] %s (%s) bows to %s. The temple gathers on the steps to watch." % [d.label(), d.style["name"], u.label()], true)
	return [{"act": "fight_kicker", "mins": 40.0, "text": "Fighting %s at the gate" % u.short_name()}]


func _kicker_bout(h: Dictionary, u, bout: Dictionary) -> void:
	var data: Dictionary = h["data"]
	var d = _by(int(bout["d"]))
	bout["rounds"] = int(bout["rounds"]) + 1
	sim.combat.exchange(d, u, "beast")
	sim.combat.exchange(u, d, "beast")
	var d_out: bool = d.is_down() or d.health() < 0.4
	var u_out: bool = u.is_down() or u.health() < 0.2   # too proud to yield early
	if not d_out and not u_out and int(bout["rounds"]) < 30:
		return
	data["bout"] = {}
	data["champion"] = -1
	data["next"] = sim.total_minutes + 60.0
	if d.activity == "fight_kicker":
		d.activity_left = 0.0
	if u_out and not d_out:
		data["losses"] = int(data["losses"]) + 1
		d.fame += 0.4
		d.face += 0.3
		d.add_memory("Beat %s at the Mountain Gate." % u.short_name(), 1.0)
		sim.log_event("[b]%s defeats %s at the gate![/b] The temple's honour holds." % [d.label(), u.label()], true)
		season.add_moment("%s defeated the Gate Kicker %s." % [d.short_name(), u.short_name()], 0.8, "duel", [d.id])
		_kicker_confess(h, u)
	elif d_out and not u_out:
		data["wins"] = int(data["wins"]) + 1
		d.face -= 0.2
		d.add_memory("Lost to %s at the gate, in front of everyone." % u.short_name(), 0.9)
		season.add_favour(-0.04, "lost face at the gate")
		u.heal_some(0.25)   # a cup of tea and a stretch between challengers
		u.say("Next!")
		sim.log_event("%s beats %s. \"Next!\" (%d wins)" % [u.label(), d.label(), data["wins"]], true)
		if int(data["wins"]) >= 3:
			_set_done(h, "honour")
			season.add_favour(-0.2, "the temple's honour broken at the gate")
			sim.log_event("[color=#ff8080][b]The temple loses face across nine provinces.[/b][/color] Pilgrims will hear of this. Donations will dry up.", true)
			season.add_moment("%s beat three disciples and shamed the temple." % u.short_name(), 0.85, "shame", [])
			_kicker_leaves(h, u, "Your temple is famous for nothing. Goodbye!")
	else:
		sim.log_event("%s and %s fight to a standstill and bow, panting." % [d.label(), u.label()], true)


func _kicker_confess(h: Dictionary, u) -> void:
	h["exposed"] = true
	h["fate"] = "beaten, confessed and left"
	match h["data"]["secret"]:
		"scout":
			sim.log_event("On their knees, %s confesses: the Black Banner paid them to count your fighters." % u.label(), true)
			if not raid.is_empty() and raid["state"] == "pending":
				raid["warned"] = true
				raid["surprise"] = false
				raid["size"] = maxi(3, int(raid["size"]) - 1)
		"master":
			sim.log_event("%s wipes their mouth: \"My master was expelled from this temple thirty years ago. I wanted to know if you were worth it. You are.\"" % u.label(), true)
			_set_done(h, "secret")
		"debt":
			sim.log_event("%s laughs and leaves a jade token at the gate: \"A debt of honour, repaid. Your old Abbot saved my father.\"" % u.label(), true)
			season.add_favour(0.1, "an old debt repaid")
			_set_done(h, "secret")
	season.add_moment("The Gate Kicker %s confessed why they came." % u.short_name(), 0.6, "exposure", [])
	u.state = "fleeing"
	u.path.clear()


func _kicker_leaves(h: Dictionary, u, line: String) -> void:
	u.say(line)
	u.state = "fleeing"
	u.path.clear()
	if h["fate"] == "":
		h["fate"] = "left unbeaten"
		if h["data"]["secret"] != "scout":
			_set_done(h, "secret")
	sim.log_event("%s: \"%s\" They walk out of the Mountain Gate." % [u.label(), line], true)


# ---------------------------------------------------------------- the Schism

func _recruit_target(h: Dictionary, d):
	var best = null
	var best_s := -9.0
	for o in sim.cast:
		if o == d or o.role == "prior" or h["data"]["faction"].has(o.id) or o.asleep or o.is_down() or held(o):
			continue
		var s: float = float(d.rel_to(o.id)["affection"]) - 0.02 * float(_dist(o.tile, d.tile)) + rng.randf() * 0.2
		if s > best_s:
			best_s = s
			best = o
	return best


func _recruit(h: Dictionary, d, o) -> void:
	var prior = _prior()
	var to_prior := 0.0
	if prior != null:
		to_prior = float(o.rel_to(prior.id)["grudge"]) - float(o.rel_to(prior.id)["affection"])
	var chance: float = 0.3 + 0.5 * float(o.rel_to(d.id)["affection"]) + 0.4 * to_prior - 0.2 * o.mood - 0.25 * o.tv("piety") + 0.15 * d.tv("sociability")
	if sim.roll(d, clampf(chance, 0.05, 0.9)):
		h["data"]["faction"][o.id] = true
		o.add_memory("%s told me the Prior has strayed. They may be right." % d.short_name(), 0.7)
		o.add_affection(d, 0.1, "confided in me about the Prior")
		sim.log_event("%s wins %s over to the faction. (%d of %d)" % [d.label(), o.label(), h["data"]["faction"].size(), sim.cast.size()], false)
	else:
		o.add_memory("%s said strange things about the Prior." % d.short_name(), 0.6)
		var add := 0.35 if o.tv("honesty") > 0.6 else 0.1
		h["suspicion"] = float(h["suspicion"]) + add
		sim.log_event("%s refuses %s's whispers%s. (Suspicion %.2f)" % [o.label(), d.label(), " and tells the Prior" if add > 0.3 else "", h["suspicion"]], false)
	_witness(h, d, 3, "whispering about the Prior")


func _schism_minute(h: Dictionary, m: float) -> void:
	var data: Dictionary = h["data"]
	if data["revolt"] or h["fate"] != "":
		return
	var frac := float(data["faction"].size()) / float(sim.cast.size())
	if frac >= 0.4:
		_set_done(h, "faction")
		if m >= 960.0 and m < 1000.0:
			_revolt(h)


func _revolt(h: Dictionary) -> void:
	var data: Dictionary = h["data"]
	data["revolt"] = true
	var leader = _dude(h)
	var faction := 0.0
	var loyal := 0.0
	var nf := 0
	for d in sim.cast:
		if d.is_down() or held(d):
			continue
		var s: float = d.fighting + 0.5 * d.tv("courage") + (0.2 if d.blade != null else 0.0)
		if data["faction"].has(d.id):
			faction += s
			nf += 1
		else:
			loyal += s
	faction *= rng.randf_range(0.8, 1.2)
	loyal *= rng.randf_range(0.8, 1.2)
	h["exposed"] = true
	sim.log_event("[color=#ff8080][b]SCHISM![/b][/color] At the Hour of the Monkey, %s stands on the steps of the Great Hall: \"The Prior has strayed from the Way! Who stands with me?\" %d step forward." % [leader.label(), nf], true)
	season.add_moment("%s led a schism against the Prior." % leader.short_name(), 0.9, "schism", data["faction"].keys())
	var prior = _prior()
	if faction > loyal:
		_set_done(h, "seat")
		if float(nf) / float(sim.cast.size()) >= 0.6:
			season.end_season("ruin", "schism", leader.short_name())
			return
		h["fate"] = "took the Prior's seat"
		leader.rank = "Abbot (by schism)"
		leader.role = "prior"   # the seat really changes hands: authority, the Hall and the rota go by role
		leader.rank_level = 3
		if prior != null:
			prior.rank = "Disgraced Prior"
			prior.role = "outer"
			prior.rank_level = 0
			prior.face -= 0.5
		season.add_favour(-0.15, "the sect torn by schism")
		sim.log_event("The faction wins the courtyard. %s takes the Prior's seat. The old Prior is sent to sweep the latrines." % leader.label(), true)
	else:
		h["fate"] = "confined"
		for id in data["faction"].keys():
			var d = _by(id)
			if d != null and d != leader:
				d.face -= 0.2
				d.add_memory("Stood with %s in the schism, and lost." % leader.short_name(), 0.8)
		sim.log_event("The loyal disciples hold the steps. The schism is crushed and %s is led away to confinement." % leader.label(), true)
		leader.switch_goal("season:confined")


# ---------------------------------------------------------------- the Restless Dead

func _breathe(h: Dictionary, d, victim) -> void:
	_infect(victim, 0.25, h)
	_witness(h, d, 4, "bending over a sleeper's face", "trespass")


func _infect(v, amount: float, h: Dictionary) -> void:
	if fallen.has(v.id):
		return
	var was: float = infection.get(v.id, 0.0)
	infection[v.id] = minf(1.0, was + amount)
	if was == 0.0 and not h.is_empty():
		h["data"]["spread"] = int(h["data"]["spread"]) + 1
		sim.log_event("Corpse qi settles into %s's lungs. (%d spread)" % [v.label(), h["data"]["spread"]], false)
		if int(h["data"]["spread"]) >= 4:
			_set_done(h, "spread")


func _carrier() -> Dictionary:
	for h in hearts:
		if h["type"] == "carrier":
			return h
	return {}


func _infection_minute() -> void:
	var ch := _carrier()
	if ch.is_empty() and infection.is_empty():
		return
	var c = _dude(ch) if not ch.is_empty() else null
	var sources: Array = []
	if c != null and not ch["exposed"]:
		sources.append(c)
	for id in infection.keys():
		if float(infection[id]) > 0.3:
			sources.append(_by(id))
	for s in sources:
		if s == null:
			continue
		for o in sim.cast:
			if o == s or o == c or _dist(o.tile, s.tile) > 1:
				continue
			if rng.randf() < (0.0015 if s == c else 0.0006):
				_infect(o, 0.05, ch)
	var newly_sick := 0
	for id in infection.keys():
		var d = _by(id)
		var lvl: float = infection[id]
		if cure >= 1.0:
			lvl = maxf(0.0, lvl - 0.004)
		else:
			lvl = minf(1.0, lvl + 0.00025)
		var before: float = infection[id]
		infection[id] = lvl
		if before < 0.35 and lvl >= 0.35:
			newly_sick += 1
			d.add_memory("Cold to the bone. Cannot get warm.", 0.6)
			sim.log_event("%s is pale and cold to the touch, and will not eat." % d.label(), true)
			if not ch.is_empty() and c != null and float(d.rel_to(c.id)["affection"]) > -1.0:
				ch["suspicion"] = float(ch["suspicion"]) + 0.12
		if lvl >= 1.0 and not d.is_down():
			d.take_hit("internal", 1.2)
			if before >= 1.0:
				continue
			sim.log_event("[color=#a0ffa0][b]%s is taken by corpse qi[/b][/color] and falls stiff to the floor." % d.label(), true)
		if lvl >= 1.0 and d.is_down() and sim.minute_of_day() < 180.0 and rng.randf() < 0.004:
			sim.log_event("[color=#a0ffa0]In the dark, %s sits up stiffly and hops toward the dormitory, arms out straight.[/color] Screams. Sticky rice is thrown." % d.label(), true)
			for o in sim.cast:
				if o != d and _dist(o.tile, d.tile) <= 4:
					_infect(o, 0.1, ch)
			if not ch.is_empty() and not ch["data"]["risen"]:
				ch["data"]["risen"] = true
				_set_done(ch, "raise")
				season.add_moment("%s rose from the dead in the night." % d.short_name(), 0.9, "restless_dead", [d.id])
		if cure >= 1.0 and lvl < 0.6 and d.is_down() and float(d.wounds["internal"]) >= 1.0:
			d.wounds["internal"] = 0.3
			sim.log_event("%s's fingers twitch warm again. The sticky rice is working." % d.label(), true)
	if newly_sick > 0 and not cure_started and _sick_count() >= 2:
		cure_started = true
		sim.log_event("[b]Corpse qi![/b] The Prior orders the Scripture Pavilion searched for a cure.", true)
		sim.notices.append({"kind": "warning", "title": "SICKNESS", "by": "the Prior",
			"text": "Corpse qi is in the temple. If your friend is cold and hop, do not hug."})
		sim.notices_version += 1
	if _taken_fraction() >= 0.5:
		season.end_season("ruin", "plague", "" if ch.is_empty() else ch["who_name"])


func _sick_count() -> int:
	var n := 0
	for id in infection.keys():
		if float(infection[id]) >= 0.35:
			n += 1
	return n


func _taken_fraction() -> float:
	var n := 0
	for id in infection.keys():
		if float(infection[id]) >= 1.0:
			n += 1
	return float(n) / maxf(1.0, float(sim.cast.size()))


func is_sick(d) -> bool:
	return float(infection.get(d.id, 0.0)) >= 0.35


# ---------------------------------------------------------------- the Night Blade

func _smoke(h: Dictionary, d) -> void:
	h["data"]["smoke"] = true
	season.start_fire(sim.map.spot_in(["woodshed"], Vector2i(38, 24), 1), d, "a smoky fire of oily rags")
	_witness(h, d, 3, "lighting rags in the Woodshed", "arson")


func _knife_slot(h: Dictionary,d) -> String:
	var uid: int = int(h.data.get("knife_uid",-1))
	for slot in ["hand","offhand"]:
		var it = sim.gear.hand_of(d) if slot=="hand" else sim.gear.offhand_of(d)
		if it!=null and it.kind=="knife" and it.uid==uid:
			return slot
	for it in sim.gear.sleeve_of(d):
		if it.kind=="knife" and it.uid==uid:
			return "sleeve:%d" % uid
	return ""


func _ready_night_knife(h: Dictionary,d) -> bool:
	var slot := _knife_slot(h,d)
	if slot=="hand":
		return true
	if slot=="offhand":
		return sim.gear.swap_hands(d).ok
	if slot.begins_with("sleeve:"):
		var held = sim.gear.hand_of(d)
		if held!=null:
			if sim.gear.offhand_of(d)!=null or sim.gear.two_handed(held):
				return false
			sim.gear.offhands[d.id]=sim.gear._take_off(d,"hand")
		return sim.gear.from_sleeve(d,int(h.data.knife_uid)).ok
	return false


func _stalk(h: Dictionary, d) -> Array:
	var target = _by(int(h["data"]["target"]))
	if target == null or target.gone or target.dead or target.is_down() or d.gone or _knife_slot(h,d)=="":
		return []
	var strike := {"act": "strike", "mins": 1.0, "text": "Reaching for the knife",
		"cover": "Sleepwalking?", "done": _strike.bind(h, d)}
	if sim.drag_distress_enabled and target.asleep:
		var hiding_place: Vector2i = sim.map.HIDE_SPOT
		if hiding_place != target.tile and not sim.map.find_path(target.tile, hiding_place).is_empty():
			var prep: Array = []
			if not sim.outdoors.has_drag_cloth(d):
				prep = sim.gear.plan_fetch(d, "wet_rag")
			return prep + [{"walk": target.tile, "text": "Moving through the smoke and shadows"},
				{"call": _drag_night_target.bind(h, d, target, hiding_place, strike)}]
	return [{"walk": target.tile, "text": "Moving through the smoke and shadows"}, strike]


func _drag_night_target(h: Dictionary, d, target, hiding_place: Vector2i, fallback: Dictionary) -> Array:
	if _dist(d.tile, target.tile) > 1 or target.dead or target.gone or d.gone or _knife_slot(h,d)=="":
		return []
	if not target.asleep or d.tile == hiding_place or sim.map.find_path(d.tile, hiding_place).is_empty():
		return [fallback]
	if not sim.outdoors.start_drag(d, target, true, sim.outdoors.has_drag_cloth(d)):
		return [fallback]
	return [{"walk": hiding_place, "text": "Dragging someone through the shadows"},
		{"call": _finish_night_drag.bind(h, d, target, hiding_place)}]


func _finish_night_drag(h: Dictionary, d, target, hiding_place: Vector2i) -> void:
	if d.rescue_patient != target:
		return
	d._abort()
	if d.tile == hiding_place:
		_strike(h, d, true)


func _strike(h: Dictionary, d, dragged := false) -> void:
	var target = _by(int(h["data"]["target"]))
	if target == null or target.gone or target.dead or target.fight!=null or d.gone or d.dead or d.is_down() or d.fight!=null:
		return
	h["data"]["tries"] = int(h["data"]["tries"]) + 1
	if _dist(target.tile, d.tile) > 1 or not sim.map.in_view(target.tile,d.tile):
		sim.log_event("%s reaches the bedside, but %s is not there." % [d.label(), target.label()], false)
		return
	if not _ready_night_knife(h,d):
		return
	var chance: float = 0.45 + 0.4 * d.fighting - 0.3 * target.fighting + (0.15 if target.asleep else 0.0)
	if sim.roll(d, clampf(chance, 0.15, 0.9)):
		if not dragged:
			target.take_hit("cut", 1.4)
		if dragged:
			sim.word.kill(d, target)
		else:
			_witness(h, d, 4, "standing with a knife", "armed_assault")
		if target.is_down():
			fallen[target.id] = true
			_set_done(h, "strike")
		var knife = sim.gear.hand_of(d)
		if knife!=null and knife.uid==int(h.data.knife_uid):
			sim.gear.drop(d,"hand")
			sim.log_event("A thin black knife falls to the ground near %s." % target.label(), true)
		sim.log_event("%s is struck in the dark." % target.label(),true)
		if target.is_down():
			season.add_moment("%s was struck down by a Night Blade." % target.short_name(), 0.95, "death" if target.dead else "danger", [target.id])
	else:
		target.take_hit("cut", 0.2)
		target.say("ASSASSIN!")
		sim.log_event("%s wakes with a knife at their throat and fights it off! They saw the face: %s!" % [target.label(), d.label()], true)
		_expose(h, "%s saw their face" % target.short_name())


# ---------------------------------------------------------------- the Yaoguai

func _feed(h: Dictionary, d, victim) -> void:
	var weak: bool = season.seal_strength() < 0.4
	victim.energy = maxf(0.0, victim.energy - (0.7 if weak else 0.35))
	victim.wounds["internal"] = float(victim.wounds["internal"]) + (0.12 if weak else 0.06)
	victim.add_memory("Dreamed a %s sat on my chest all night." % h["data"]["kind"], 0.5)
	h["data"]["fed"] = int(h["data"]["fed"]) + 1
	if int(h["data"]["fed"]) >= 4:
		_set_done(h, "feed")
	_witness(h, d, 4, "crouched over a sleeper with glowing eyes")


func _yaoguai_minute(h: Dictionary, m: float) -> void:
	if h["exposed"] or h["data"]["human"]:
		return
	var d = _dude(h)
	if d == null or d.asleep or d.is_down():
		return
	# The morning bell stings.
	if int(m) == 300 and rng.randf() < 0.4:
		h["suspicion"] = float(h["suspicion"]) + 0.12
		d.say("(winces)")
		sim.log_event("%s winces at the morning bell as if struck." % d.label(), true)
	if int(m) % 60 != 0:
		return
	var chance := 0.05 * (0.5 if season.seal_strength() < 0.4 else 1.0) * (0.5 if h["data"]["desire"] == "hide" else 1.0)
	if rng.randf() >= chance:
		return
	var tells: Array = YAO[h["data"]["kind"]]["tells"]
	var tell: String = tells[rng.randi_range(0, tells.size() - 1)]
	var seen := 0
	var add := 0.0
	for o in sim.cast:
		if o != d and not o.asleep and not o.is_down() and _dist(o.tile, d.tile) <= 5 and sim.map.in_view(o.tile, d.tile):
			seen += 1
			o.add_memory("Swear I saw it: %s, %s." % [d.short_name(), tell], 0.6)
			add += 0.05 + 0.05 * o.tv("curiosity")
	h["suspicion"] = float(h["suspicion"]) + minf(add, 0.25)
	if seen > 0:
		sim.log_event("Gossip spreads: %s... %s. (seen by %d)" % [d.label(), tell, seen], true)


func _yaoguai_exposed(h: Dictionary, d) -> void:
	var defenders: Array = []
	var accusers := 0
	for o in sim.cast:
		if o == d or o.is_down():
			continue
		if float(o.rel_to(d.id)["affection"]) > 0.25 or float(d.rel_to(o.id)["affection"]) > 0.4:
			defenders.append(o.short_name())
		elif o.tv("courage") > 0.5 or o.tv("piety") > 0.6:
			accusers += 1
	var kind: String = h["data"]["kind"]
	sim.log_event("The temple splits. \"Kill it!\" shout %d. \"It saved my life!\" cry %s." % [accusers, ", ".join(PackedStringArray(defenders)) if not defenders.is_empty() else "nobody"], true)
	if float(defenders.size()) * 1.5 >= float(accusers) and not defenders.is_empty():
		h["fate"] = "spared"
		sim.log_event("The Prior rules: the %s may stay, if it keeps the precepts like anyone else." % kind, true)
	else:
		h["fate"] = "banished"
		sim.log_event("Talismans are pasted on its robe and the %s is driven out of the Mountain Gate." % kind, true)
	season.add_moment("%s was exposed as a %s spirit and %s." % [d.short_name(), kind, h["fate"]], 0.9, "yaoguai", [d.id])


# ---------------------------------------------------------------- the Petty Thief

func _thief_minute(h: Dictionary) -> void:
	var d = _dude(h)
	if d == null:
		return
	if not _is_done(h, "steal") and d.scheme.get("stage", "") == "done":
		_set_done(h, "steal")
	if h["exposed"]:
		return
	var victim = _by(int(h["data"]["victim"]))
	if victim != null:
		for k in victim.suspects.keys():
			if int(victim.suspects[k]) == d.id:
				_expose(h, "%s read the footprints in the dust" % victim.short_name())
				return


# ---------------------------------------------------------------- exposure

func _expose(h: Dictionary, how: String) -> void:
	if h["exposed"]:
		return
	h["exposed"] = true
	var d = _dude(h)
	if d == null:
		return
	sim.log_event("[color=#ff8080][b]EXPOSED![/b][/color] %s. %s is a [b]%s[/b]!" % [how, d.label(), h["title"]], true)
	sim.notices.append({"kind": "exposed", "title": "EXPOSED", "by": "the Hall of Discipline",
		"text": "EXPOSED. %s is %s. Please to not lend this person your bowl." % [d.short_name(), h["title"].to_lower()]})
	sim.notices_version += 1
	season.add_moment("%s was exposed as the %s." % [d.short_name(), h["title"]], 0.85, "exposure", [d.id])
	d.face -= 0.6
	match h["type"]:
		"yaoguai":
			_yaoguai_exposed(h, d)
		"thief":
			h["fate"] = "caught"
		"night_blade":
			if sim.roll(d, 0.5):
				h["fate"] = "fled"
				sim.log_event("%s leaps the wall and vanishes into the night." % d.label(), true)
			else:
				h["fate"] = "confined"
				sim.log_event("%s is wrestled down and bound with bell rope." % d.label(), true)
		"schism":
			if float(h["data"]["faction"].size()) / float(sim.cast.size()) >= 0.25:
				_revolt(h)
			else:
				h["fate"] = "confined"
		_:
			h["fate"] = "confined"
	if h["fate"] == "confined" or h["fate"] == "fled" or h["fate"] == "banished":
		var key := "season:confined" if h["fate"] == "confined" else "season:banished"
		d.switch_goal(key)


# ---------------------------------------------------------------- end of Season

func fate_of(d) -> String:
	if fallen.has(d.id):
		return "struck down by a Night Blade"
	if float(infection.get(d.id, 0.0)) >= 1.0:
		return "taken by corpse qi"
	var h := heart_of(d)
	if h.is_empty():
		return ""
	match h["fate"]:
		"confined":
			return "led down the mountain in chains"
		"banished":
			return "cast out of the temple"
		"fled":
			return "fled over the back cliff"
	return ""


func blame_for(cause: String) -> String:
	for h in hearts:
		if cause == "seal" and h["type"] == "spy" and _is_done(h, "chip"):
			return h["who_name"]
		if cause == "forsaken" and h["type"] == "spy" and _is_done(h, "defile"):
			return h["who_name"]
	if cause == "seal" and not raid.is_empty() and raid["target_kind"] == "node" and raid["state"] != "pending":
		return _cap(raid["name"])
	return ""


func finalize(_kind: String) -> void:
	for h in hearts:
		match h["type"]:
			"night_blade":
				if not h["exposed"]:
					_set_done(h, "unseen")
			"yaoguai":
				if h["data"]["desire"] == "hide" and not h["exposed"]:
					_set_done(h, "hide")
		if h["fate"] == "":
			h["fate"] = "exposed" if h["exposed"] else "never caught"


func chronicle_rows() -> Array:
	var rows: Array = []
	for h in hearts:
		var goals: Array = []
		for g in h["goals"]:
			goals.append({"text": g["text"], "done": g["done"]})
		rows.append({"type": h["type"], "title": h["title"], "who": h["who"], "who_name": h["who_name"],
			"goals": goals, "exposed": h["exposed"], "fate": h["fate"] if h["fate"] != "" else "never caught"})
	return rows


func describe(d, all_seeing: bool) -> String:
	var s := ""
	if is_sick(d):
		s += "[color=#a0ffa0][b]Sick:[/b] pale and cold (corpse qi)[/color]\n"
	var h := heart_of(d)
	if h.is_empty():
		return s
	if h["exposed"]:
		s += "[color=#ff8080][b]Exposed as a %s[/b][/color] (%s)\n" % [h["title"], h["fate"]]
	elif all_seeing:
		s += "[color=#ff8080][b]Hidden heart:[/b] %s[/color]  suspicion %.2f\n" % [h["title"], h["suspicion"]]
		for g in h["goals"]:
			s += "  %s %s\n" % ["[x]" if g["done"] else "[ ]", g["text"]]
	return s


func hud_line(all_seeing: bool) -> String:
	var s := ""
	if not raid.is_empty() and raid["state"] == "active":
		var n := 0
		for u in units:
			if u.kind != "challenger" and u.active():
				n += 1
		s = "RAID: %s, %d still fighting" % [raid["name"], n]
		if raid["target_kind"] == "altar":
			s += " (hall held %d%%)" % int(float(raid["hold"]) / 90.0 * 100.0)
	var sick := _sick_count()
	if sick > 0:
		s += ("\n" if s != "" else "") + "Corpse qi: %d sick" % sick
	if all_seeing:
		var hidden := 0
		for h in hearts:
			if not h["exposed"]:
				hidden += 1
		s += ("\n" if s != "" else "") + "Hidden hearts still hidden: %d" % hidden
	return s


func draw_marks(canvas: CanvasItem, font: Font, t: float) -> void:
	for id in infection.keys():
		if float(infection[id]) < 0.35:
			continue
		var d = _by(id)
		if d == null:
			continue
		var p: Vector2 = d.position + Vector2(0, -18)
		for k in 3:
			var a := t * 2.0 + float(k) * 2.1
			canvas.draw_circle(p + Vector2(cos(a) * 8.0, sin(a * 1.3) * 4.0 - float(k) * 3.0), 2.5, Color(0.5, 1.0, 0.6, 0.6))
	for h in hearts:
		var d = _dude(h)
		if d == null:
			continue
		if h["exposed"]:
			canvas.draw_string(font, d.position + Vector2(10, -16), "!", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(1, 0.3, 0.3))
		elif sim.all_seeing:
			canvas.draw_string(font, d.position + Vector2(10, -16), "?", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(1, 0.5, 0.5, 0.85))
