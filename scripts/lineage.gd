extends RefCounted
## Lineage: masters and personal disciples, secret technique manuals, and pushing cultivation too
## hard (systems-map.md §6, §10, §13).
##
## None of this is meant to happen every Season. Each thread is driven by the state of the world
## (who an Elder actually likes, who was passed over, who is stuck behind a rival, who knows a
## manual exists) and every story beat asks the Season director (sim.pacing, if present) for a
## slot first. Without a director it falls back to small per-Season caps.
##
## Masters and personal disciples: an Elder (or the Prior) may take one person they like and
## rate as their personal disciple. The bowing and the tea are public; the lessons are not. On
## some evenings master and disciple slip off to a quiet corner and the master teaches their
## FAMILY TECHNIQUE, a move nobody else in the temple is shown. Those passed over get jealous:
## envy, grudges (which climb crime.gd's grudge ladder) and a reason to force their own cultivation.
##
## Secret manuals: one to three scrolls hidden on the Scripture Pavilion's shelves (or behind the
## altar, in temples without a Pavilion). Some hold a lost technique; some are forbidden methods that
## trade safety for speed. People who know they exist and have a motive steal them at night or sit
## copying one under cover of reading. Witnesses report the theft (sim.word when present, otherwise
## the Hall of Discipline directly). Studying a forbidden manual strains the meridians, and now and
## then someone dies trying.
##
## Pushing too hard: the jealous, the ambitious and holders of forbidden manuals sometimes sit up at
## night forcing their qi. It fills faster but builds STRAIN, which makes every breakthrough riskier
## and, past a point, turns into qi deviation on its own: injury, a wild temper, a rampage, or (new
## here) MADNESS, days of delusion that a healer can shorten. The player can do all of this too.

const Why = preload("res://scripts/why/why.gd")
const FAMILY_STYLES := [
	{"name": "Withered Plum Fist", "kind": "strike", "dmg": "bruise", "power": 1.7, "effect": "", "verb": "lands a withered-plum fist on", "need": {"striking": 0.3}, "desc": "looks feeble, hits like a falling branch"},
	{"name": "Nine-Turn Palm", "kind": "strike", "dmg": "internal", "power": 1.75, "effect": "", "verb": "turns a palm nine times into", "need": {"striking": 0.3}, "desc": "the ninth turn is the one that hurts"},
	{"name": "Cloud-Splitting Finger", "kind": "strike", "dmg": "cut", "power": 1.8, "effect": "", "verb": "splits the air with one finger at", "need": {"striking": 0.35}, "desc": "one finger, very rude, very effective"},
	{"name": "Ninth Turnip Push", "kind": "strike", "dmg": "bruise", "power": 1.65, "effect": "stun", "verb": "unleashes the Ninth Turnip Push on", "need": {"strength": 0.3}, "desc": "an ancestor invented it pulling turnips. Nobody laughs twice"},
	{"name": "Sleeping Crane Steps", "kind": "movement", "evasion": 0.1, "need": {"footwork": 0.3}, "desc": "stand on one leg, look asleep, be somewhere else"},
	{"name": "Old Tortoise Breathing", "kind": "internal", "qi": 1.35, "ward": 0.06, "heal": 1.3, "need": {"breathing": 0.3}, "desc": "the family that breathes slowest lives longest"},
	{"name": "Hidden Needle Palm", "kind": "strike", "dmg": "internal", "power": 1.6, "effect": "drain", "verb": "slips a hidden-needle palm into", "need": {"striking": 0.3}, "desc": "the bruise appears three days later"},
]

## Manuals. "forbidden" ones are fast and dangerous; "shortcut" lets a Body Tempering disciple force
## open the first layer without ever sensing qi properly.
const MANUAL_TEMPLATES := [
	{"name": "Lost Ninefold Sword Scroll", "kind": "strike", "dmg": "cut", "power": 1.9, "effect": "", "verb": "draws the ninefold sword through", "need": {"striking": 0.4}, "realm": 1, "forbidden": false, "desc": "a founder's technique, lost when its last student fell off the mountain"},
	{"name": "Jade Lotus Heart Method", "kind": "internal", "qi": 1.45, "ward": 0.08, "need": {"breathing": 0.4}, "realm": 1, "forbidden": false, "desc": "a gentle method, copied so often the ink has gone grey"},
	{"name": "Heart-Devouring Demon Scripture", "kind": "internal", "qi": 1.9, "ward": -0.15, "need": {"breathing": 0.3}, "realm": 1, "forbidden": true, "desc": "the qi comes very fast. Some of it is yours"},
	{"name": "Blood Lotus Palm Sutra", "kind": "strike", "dmg": "internal", "power": 2.2, "effect": "drain", "verb": "blooms a blood lotus palm in", "need": {"striking": 0.35}, "realm": 1, "forbidden": true, "ward": -0.1, "desc": "the palm feeds on the one who uses it, a little"},
	{"name": "Heaven-Stealing Shortcut", "kind": "internal", "qi": 1.2, "ward": -0.08, "need": {}, "realm": 0, "forbidden": true, "shortcut": true, "desc": "skip the years of chores. What could go wrong"},
]

const DELUSIONS := [
	{"id": "emperor", "text": "believes they are a reincarnated Immortal Emperor", "lines": ["Kneel. KNEEL. I was emperor ten thousand years.", "This rice is not fit for an immortal.", "When I ascend, I will remember who was rude."]},
	{"id": "fox", "text": "is sure everyone around them is a fox spirit in disguise", "lines": ["I see your tail. I SEE it.", "Show me your ears, brother. Show them!", "Nobody is human here. Only me. Maybe."]},
	{"id": "dead", "text": "thinks they already died and are a ghost", "lines": ["Do not mind me. I am dead.", "Why nobody burn paper money for me?", "Ghost does not need to sweep. Very sorry."]},
	{"id": "voice", "text": "hears the temple's holy focus speaking to them", "lines": ["Yes. Yes. I will tell them.", "It says the Prior is a turnip.", "Quiet! It is speaking!"]},
	{"id": "cat", "text": "thinks a stray cat is their old master reborn", "lines": ["Master! You came back as cat!", "Master, please, what is the next form? *meow* ...Yes.", "I will bring you the best fish, Master."]},
]

const BARKS := {
	"kowtow": ["Master, accept this disciple's three bows.", "This tea is poor, but my heart is not, Master.", "I will not shame your name."],
	"accept": ["Get up. Kneeling is for temples, not for tea.", "From today you carry my name. Carry it carefully.", "You are slow. I like slow. Slow learns properly."],
	"lesson": ["No. Again. The wrist, not the shoulder.", "Nobody sees this. Nobody. Understand?", "My grandmother did it better. With a cane."],
	"jealous": ["Why them? I sweep better.", "Personal disciple. Hmph. Personal tea-boy.", "One day the Elder will see who is better."],
	"push": ["More. More. The wall is RIGHT THERE.", "Sleep is for the untalented.", "My meridians are fine. They are just warm."],
	"steal": ["Just borrowing. For the good of the sect.", "Shh. Shhhh. Scroll, do not rustle."],
	"study": ["...the qi goes up the back and... where? WHERE?", "Ink is smudged. I will guess.", "This character is either 'heart' or 'explode'."],
}

const CAPS := {"discipleship": 1, "manual_theft": 1, "manual_found": 1, "qi_deviation_madness": 1}

var sim
var map
var rng := RandomNumberGenerator.new()

var family := {}        # master id -> technique id of their family technique
var bonds := {}         # master id -> {disciple, day, lessons, last_lesson_day}
var master_of := {}     # disciple id -> master id
var manuals: Array = [] # see _make_manual
var strain := {}        # person id -> how far their qi has been forced past what the meridians carry
var crippled := {}      # person id -> true: meridians can no longer fully mend this Season
var jealous := {}       # person id -> {of: id, why}
var lessons := {}       # student id -> {master, spot, until}: summoned to a secret lesson
var pushing_day := {}   # person id -> last day they forced their qi
var known_by := {}      # person id -> true: knows the Pavilion hides a secret manual
var intent := {}        # thief id -> {manual index, method: steal|copy}
var paced := {}         # fallback caps when there is no Season director
var stats := {"disciples": 0, "lessons": 0, "seen_lessons": 0, "thefts": 0, "copies": 0, "caught": 0,
	"learned": 0, "pushes": 0, "madness": 0, "crippled": 0, "deaths": 0}
var _day := 0
var _hour := 0.0
var _evening_check_day := 0


func setup(s) -> void:
	sim = s
	map = s.map
	rng.seed = int(s.season_seed) ^ 0x11E4A6E   # own stream: the main rng sequence is unchanged
	_make_family_techniques()
	_make_manuals()


# ---------------------------------------------------------------- pacing

func _player():
	var md = sim.get("mode")
	return md.player if md != null else null


## Asks the Season director for a slot; without one, at most CAPS[kind] per Season.
func pace(kind: String, weight: float, min_day: int = 1) -> bool:
	var p = sim.get("pacing")
	if p != null and p.has_method("request"):
		return bool(p.request(kind, weight, min_day))
	if sim.day() < min_day or int(paced.get(kind, 0)) >= int(CAPS.get(kind, 1)):
		return false
	return rng.randf() < weight


func paced_happened(kind: String) -> void:
	paced[kind] = int(paced.get(kind, 0)) + 1
	var p = sim.get("pacing")
	if p != null and p.has_method("note"):
		p.note(kind)


# ---------------------------------------------------------------- generation

func _masters() -> Array:
	var out: Array = []
	for d in sim.cast:
		if (d.role == "prior" or d.rank_level >= 3) and d != _player():
			out.append(d)
	return out


func _make_family_techniques() -> void:
	var cult = sim.cultivation
	var styles: Array = FAMILY_STYLES.duplicate()
	for e in _masters():
		if styles.is_empty() or rng.randf() < 0.25:
			continue   # not every Elder comes from a family with a secret
		var st: Dictionary = styles[rng.randi_range(0, styles.size() - 1)]
		styles.erase(st)
		var id := "family_%d" % e.id
		var t: Dictionary = st.duplicate(true)
		t["id"] = id
		t["name"] = "%s Family %s" % [e.surname, st["name"]]
		t["tag"] = ""
		t["realm"] = 0
		t["secret"] = true
		cult.by_id[id] = t
		cult.learn(e, id, false)
		family[e.id] = id


func _make_manuals() -> void:
	var spots := _hiding_spots()
	if spots.is_empty():
		return
	var n: int = 1 + (1 if rng.randf() < 0.5 else 0) + (1 if rng.randf() < 0.2 else 0)
	var pool: Array = MANUAL_TEMPLATES.duplicate()
	for i in n:
		if pool.is_empty():
			break
		var tpl: Dictionary = pool[rng.randi_range(0, pool.size() - 1)]
		pool.erase(tpl)
		var spot: Dictionary = spots[i % spots.size()]
		var id := "manual_%d" % i
		var t: Dictionary = tpl.duplicate(true)
		t["id"] = id
		t["tag"] = ""
		t["secret"] = true
		sim.cultivation.by_id[id] = t
		manuals.append({"i": i, "name": tpl["name"], "tech": id, "forbidden": bool(tpl.get("forbidden", false)),
			"shortcut": bool(tpl.get("shortcut", false)), "tile": spot["tile"], "stand": spot["stand"], "where": spot["where"],
			"holder": -1, "copies": [], "missed": false, "readers": {}})
	# The Prior and the Elder of Scripture know what the shelves hide.
	for e in _masters():
		if e.role == "prior" or (sim.elders != null and str(sim.elders.info.get(e.id, {}).get("title", "")) == "Scripture"):
			known_by[e.id] = true


func _hiding_spots() -> Array:
	var shelves: Array = []
	var other: Array = []
	for t in map.objects.keys():
		var what: String = map.objects[t]
		if what == "shelf" or what == "desk":
			var stand := _stand_near(t)
			if stand.x < 0:
				continue
			var room: String = map.room_at(t)
			var entry := {"tile": t, "stand": stand, "where": map.room_name(room) if room != "" else "a shelf"}
			if room == "scripture_pavilion":
				shelves.append(entry)
			else:
				other.append(entry)
	shelves.sort_custom(func(a, b): return a["tile"].x * 100 + a["tile"].y < b["tile"].x * 100 + b["tile"].y)
	if not shelves.is_empty():
		return shelves
	# No Pavilion: behind the altar of the main hall.
	var altar: Vector2i = map.PRIOR_SPOT
	return [{"tile": altar, "stand": altar if map.walkable(altar) else map.BOARD_FRONT, "where": "behind the altar in the " + map.room_name("buddha_hall")}]


func _stand_near(t: Vector2i) -> Vector2i:
	if map.walkable(t):
		return t
	for off in [Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 0), Vector2i(-1, 0), Vector2i(1, 1), Vector2i(-1, 1)]:
		if map.walkable(t + off):
			return t + off
	return Vector2i(-1, -1)


func manual_at(t: Vector2i) -> Dictionary:
	for mn in manuals:
		if mn["tile"] == t or mn["stand"] == t:
			return mn
	return {}


func manual_held_by(d) -> Dictionary:
	for mn in manuals:
		if mn["holder"] == d.id:
			return mn
	for mn in manuals:
		if mn["copies"].has(d.id):
			return mn
	return {}


func tech_name(id: String) -> String:
	return str(sim.cultivation.by_id.get(id, {}).get("name", id))


# ---------------------------------------------------------------- the clock

func step(m: float) -> void:
	if sim.day() != _day:
		_day = sim.day()
		_new_day()
	var mod: float = sim.minute_of_day()
	if mod >= 1110.0 and _evening_check_day != _day:
		_evening_check_day = _day
		_consider_discipleship()
	for d in sim.cast:
		if d.get("gone"):
			continue
		var s: float = float(strain.get(d.id, 0.0))
		if d.activity == "push_qi":
			_push_tick(d, m)
		elif s > 0.0:
			strain[d.id] = maxf(0.0, s - m * (0.0005 if d.asleep else 0.00012))
		if crippled.has(d.id) and d.meridians > 0.5:
			d.meridians = 0.5
	_hour += m
	if _hour >= 60.0:
		_hour = 0.0
		_hourly()


func _new_day() -> void:
	_notice_missing()
	_spread_word()
	_consider_theft()


func _hourly() -> void:
	for d in sim.cast:
		if d.get("gone") or d.asleep or d.is_down():
			continue
		if d.deviation.get("kind", "") == "madness":
			_mad_flare(d)


# ---------------------------------------------------------------- masters and disciples

func talent(d) -> float:
	var sk := 0.0
	for k in sim.cultivation.SKILLS:
		sk += float(d.skills.get(k, 0.0))
	return sk / 6.0 + 0.08 * float(d.realm) + 0.01 * float(d.layer)


## How much master e wants d as a personal disciple.
func fit(e, d) -> float:
	var r_e: Dictionary = e.rel_to(d.id)
	var r_d: Dictionary = d.rel_to(e.id)
	return 0.5 * float(r_e["affection"]) + 0.3 * float(r_d["respect"]) + 0.2 * float(r_d["affection"]) \
		+ 0.6 * talent(d) + 0.15 * d.tv("diligence") + 0.1 * d.tv("loyalty") - 0.5 * float(r_e["grudge"])


func _consider_discipleship() -> void:
	if sim.day() < 2:
		return
	for e in _masters():
		if bonds.has(e.id) or e.is_down() or e.get("gone"):
			continue
		var best = null
		var best_fit := -1.0
		for d in sim.cast:
			if d == e or d.rank_level >= 3 or d.role == "prior" or master_of.has(d.id) or d.get("gone"):
				continue
			if d == _player() and sim.mode != null and not sim.mode.watch:
				continue   # the player asks for themselves (right-click an Elder)
			var f := fit(e, d)
			if f > best_fit:
				best_fit = f
				best = d
		# World state, not the calendar: only an Elder who has found someone worth it.
		if best == null or best_fit < 0.42:
			continue
		if not pace("discipleship", clampf(0.25 + best_fit * 0.5, 0.0, 0.85), 2):
			continue
		bind(e, best)
		return


## The kowtow and the tea: master e takes d as their personal disciple.
func bind(e, d) -> void:
	bonds[e.id] = {"disciple": d.id, "day": sim.day(), "lessons": 0, "last_lesson_day": sim.day()}
	master_of[d.id] = e.id
	stats["disciples"] += 1
	paced_happened("discipleship")
	d.say(_pick("kowtow"))
	e.say(_pick("accept"))
	d.add_memory("Kowtowed three times to %s. I am their personal disciple now." % e.short_name(), 1.0)
	e.add_memory("Took %s as my personal disciple." % d.short_name(), 0.8)
	d.add_affection(e, 0.25, "took me as a personal disciple")
	e.add_affection(d, 0.2, "became my personal disciple")
	Why.shift(d, e, "respect", float(d.rel_to(e.id)["respect"]) + 0.2, "took me as a personal disciple")
	d.face += 0.15
	d.fame += 0.05
	if d.mind != null:
		d.mind.feel("pride", 0.5)
		d.mind.feel("joy", 0.6)
	sim.log_event("[b]%s takes %s as their personal disciple.[/b] %s kowtows three times and offers a cup of tea; %s drinks it. From today they carry the %s name." % [
		sim.link(e), sim.link(d), d.given_name, e.given_name, e.surname], true)
	sim.notices.append({"kind": "lineage", "title": "PERSONAL DISCIPLE", "by": e.full_title(),
		"text": "Let it be known: %s is accepted as the personal disciple of %s. Treat them as you would treat me." % [d.full_title(), e.full_title()]})
	sim.notices_version += 1
	if family.has(e.id):
		sim.log_event("%s means to pass on the %s, a technique nobody else here is shown." % [sim.link(e), tech_name(family[e.id])], false)
	_stir_jealousy(e, d)


## Everyone who wanted it, or thinks they deserved it more.
func _stir_jealousy(e, chosen) -> void:
	var t_chosen := talent(chosen)
	for o in sim.cast:
		if o == chosen or o == e or o.rank_level >= 3 or o.role == "prior" or o.get("gone"):
			continue
		var wanted: float = float(o.rel_to(e.id)["respect"]) + float(o.rel_to(e.id)["affection"])
		var amt: float = 0.18 * o.tv("pride") + 0.18 * o.tv("ambition") + 0.12 * maxf(0.0, wanted) \
			+ (0.15 if talent(o) >= t_chosen else 0.0) - 0.15 * o.tv("kindness") \
			+ 0.2 * float(o.rel_to(chosen.id)["grudge"]) - 0.15 * float(o.rel_to(chosen.id)["affection"])
		if amt < 0.2:
			continue
		jealous[o.id] = {"of": chosen.id, "master": e.id}
		if o.mind != null:
			o.mind.feel("envy", 0.5 + amt)
		o.say(_pick("jealous"))
		o.add_grudge(chosen, clampf(amt * 0.6, 0.05, 0.35), "was made %s's personal disciple instead of me" % e.short_name())
		sim.log_event("%s watches %s pour the tea and says nothing. Their jaw is very tight." % [sim.link(o), sim.link(chosen)], false)


func disciple_of(e):
	if not bonds.has(e.id):
		return null
	return sim.by_id.get(int(bonds[e.id]["disciple"]))


func _lesson_spot(e) -> Vector2i:
	var opts: Array = [map.NAP_SPOT, map.WELL_SIDE]
	var bed: Dictionary = {}
	for b in map.elder_beds:
		bed = b
		break
	if not bed.is_empty():
		opts.push_front(_stand_near(bed["tile"]))
	for o in opts:
		if map.walkable(o):
			return o
	return map.BOARD_FRONT


## The player asks an Elder to take them on.
func player_ask(e, p) -> String:
	if master_of.has(p.id):
		return "You already have a master."
	if bonds.has(e.id):
		return "%s already has a personal disciple: %s." % [e.short_name(), disciple_of(e).short_name()]
	var f := fit(e, p)
	if f >= 0.42 or (f >= 0.3 and sim.roll(p, 0.3)):
		bind(e, p)
		return "%s looks at you for a long time, then nods. You kowtow three times and pour the tea. You are their personal disciple." % e.short_name()
	e.say("Not yet. Show me something first.")
	p.face -= 0.03
	return "%s is not convinced. (Earn their regard: help with chores, train, attend lectures.)" % e.short_name()


# ---------------------------------------------------------------- manuals

## Word that the shelves hide something spreads slowly: told by the Elders who know, overheard,
## or read about in an old index. Mostly among the curious.
func _spread_word() -> void:
	if manuals.is_empty():
		return
	for d in sim.cast:
		if known_by.has(d.id) or d.get("gone"):
			continue
		var chance: float = 0.03 + 0.08 * d.tv("curiosity") + 0.06 * float(d.skills.get("scripture", 0.0))
		if jealous.has(d.id):
			chance += 0.08
		if master_of.has(d.id):
			chance += 0.1   # a master lets things slip
		if rng.randf() < chance:
			known_by[d.id] = true
			d.add_memory("Heard the %s hides a secret manual." % manuals[0]["where"], 0.6)


func _motive(d) -> float:
	var m: float = 0.3 * d.tv("ambition") + 0.25 * (1.0 - d.tv("honesty")) + 0.15 * d.tv("curiosity") + 0.1 * d.tv("greed")
	if jealous.has(d.id):
		m += 0.3
	if d.mind != null and d.mind.dominant_emotion() == "envy":
		m += 0.1
	if d.realm == 0 and d.rank_level >= 1:
		m += 0.1   # stuck
	return m


func _consider_theft() -> void:
	if sim.day() < 3 or not intent.is_empty():
		return
	var free: Array = manuals.filter(func(mn): return mn["holder"] < 0)
	if free.is_empty():
		return
	var best = null
	var best_m := 0.0
	for d in sim.cast:
		if not known_by.has(d.id) or d.role == "prior" or d.rank_level >= 3 or d.get("gone") or manual_held_by(d).size() > 0:
			continue
		if d == _player() and sim.mode != null and not sim.mode.watch:
			continue
		var mv := _motive(d)
		if mv > best_m:
			best_m = mv
			best = d
	if best == null or best_m < 0.55:
		return
	if not pace("manual_theft", clampf(best_m - 0.2, 0.1, 0.8), 3):
		return
	var mn: Dictionary = free[rng.randi_range(0, free.size() - 1)]
	var method := "copy" if float(best.skills.get("scripture", 0.0)) > 0.45 and best.tv("honesty") > 0.35 else "steal"
	intent[best.id] = {"manual": mn["i"], "method": method}
	paced_happened("manual_theft")
	best.add_memory("I will have the %s. Tonight." % mn["name"], 0.8)
	sim.log_event("%s has decided to %s the [b]%s[/b] from the %s." % [sim.link(best), "secretly copy" if method == "copy" else "steal", mn["name"], mn["where"]], false)


func _witnesses(d, radius: int) -> Array:
	var out: Array = []
	for o in sim.cast:
		if o == d or o.asleep or o.is_down() or o.get("gone"):
			continue
		if absi(o.tile.x - d.tile.x) + absi(o.tile.y - d.tile.y) <= radius:
			out.append(o)
	return out


## The theft itself (NPC plan or player action). Returns a line for the player.
func take_manual(d, mn: Dictionary) -> String:
	intent.erase(d.id)
	if mn["holder"] >= 0:
		return "The shelf is empty. Someone got here first."
	mn["holder"] = d.id
	stats["thefts"] += 1
	known_by[d.id] = true
	d.say(_pick("steal"))
	d.add_memory("Took the %s from the shelf." % mn["name"], 0.9)
	sim.log_event("%s slides the [b]%s[/b] off a shelf in the %s." % [sim.link(d), mn["name"], mn["where"]], false)
	var seen: Array = _report(d, "steal a secret manual from the %s" % mn["where"], 5)
	for w in seen:
		if w.rank_level >= 3 or w.role == "prior":
			# Caught by an Elder: the scroll goes straight back.
			mn["holder"] = -1
			stats["caught"] += 1
			d.face -= 0.2
			sim.log_event("[b]%s catches %s with the %s![/b] The scroll goes back on its shelf." % [sim.link(w), sim.link(d), mn["name"]], true)
			if sim.get("word") == null and sim.law != null:
				sim.law.fault(d, "theft", "caught taking a secret manual from the %s" % mn["where"], "serious")
			return "%s catches you red-handed! The scroll goes back on the shelf." % w.short_name()
	if not seen.is_empty():
		return "You have it. But %s saw you." % seen[0].short_name()
	return "You have the %s. Nobody saw. Probably." % mn["name"]


## Copying: an hour at a desk, under cover of reading. The original stays on its shelf.
func copy_manual(d, mn: Dictionary) -> String:
	intent.erase(d.id)
	if mn["holder"] >= 0:
		return "The scroll is gone from its shelf."
	if not mn["copies"].has(d.id):
		mn["copies"].append(d.id)
	stats["copies"] += 1
	known_by[d.id] = true
	d.add_memory("Copied the %s in secret." % mn["name"], 0.8)
	sim.log_event("%s spends an hour 'reading' in the %s and leaves with a fresh copy of the [b]%s[/b] up their sleeve." % [sim.link(d), mn["where"], mn["name"]], false)
	var seen: Array = _report(d, "copy a forbidden manual in the %s" % mn["where"], 3)
	if not seen.is_empty():
		return "You finish your copy. %s was watching over your shoulder." % seen[0].short_name()
	return "You finish your copy of the %s. The original goes back exactly where it was." % mn["name"]


## Witnesses: through sim.word (witness reports to the Elders) when it exists, else to the Hall.
func _report(d, detail: String, radius: int) -> Array:
	var w = sim.get("word")
	if w != null and w.has_method("saw_deed"):
		var r = w.saw_deed(d, "theft", detail, null, {}, radius)
		return r if r is Array else []
	var seen := _witnesses(d, radius)
	for o in seen:
		o.add_memory("Saw %s %s." % [d.short_name(), detail], 0.8)
		sim.log_event("%s sees %s %s." % [sim.link(o), sim.link(d), detail], false)
		if sim.law != null and o.rank_level < 3 and o.role != "prior" and o.tv("honesty") + o.tv("loyalty") * 0.5 > 0.55 and float(o.rel_to(d.id)["affection"]) < 0.4:
			sim.law.file_case(o, d, "manual", null, [{"kind": "testimony", "text": "%s saw it" % o.short_name(), "weight": 0.9, "who": d.id}], false)
		break
	return seen


## Next morning the Elders notice an empty shelf.
func _notice_missing() -> void:
	for mn in manuals:
		if mn["holder"] < 0 or mn["missed"]:
			continue
		mn["missed"] = true
		sim.log_event("[b]A secret manual is missing![/b] The %s's shelf is empty where the %s should be." % [mn["where"], mn["name"]], true)
		sim.notices.append({"kind": "lineage", "title": "MISSING SCROLL", "by": "the Elders",
			"text": "A scroll is missing from the %s. Whoever returns it quietly will be shown mercy. Whoever reads it will not need mercy, only a healer." % mn["where"]})
		sim.notices_version += 1
		for d in sim.cast:
			known_by[d.id] = true


## Study, alone at night. The good stuff, and the dangerous stuff.
func study_manual(d, mn: Dictionary) -> String:
	var cult = sim.cultivation
	var t: Dictionary = cult.by_id[mn["tech"]]
	d.say(_pick("study"))
	if d.techniques.has(mn["tech"]):
		return "You already know every line of it."
	var line := ""
	if mn["shortcut"] and d.realm == 0:
		d.realm = 1
		d.layer = 1
		d.qi = 0.0
		add_strain(d, 0.7)
		sim.log_event("%s forces their qi open with the %s. They have reached Qi Condensation, the wrong way." % [sim.link(d), mn["name"]], false)
		line = "Something tears open below your navel. You can feel qi. It burns. "
	if mn["forbidden"]:
		add_strain(d, 0.22)
		if d.realm >= 1:
			d.qi += 0.25
	if not cult.meets(d, t, 0.0):
		for k in t.get("need", {}).keys():
			cult.practise(d, k, 0.02)
		return line + "Most of it makes no sense to you yet. (You need more %s.)" % ", ".join(t.get("need", {}).keys())
	var prog: float = float(d.tech_progress.get(mn["tech"], 0.0)) + 0.3 * (0.6 + 0.6 * float(d.skills["scripture"]))
	d.tech_progress[mn["tech"]] = prog
	if prog >= 1.0:
		cult.learn(d, mn["tech"], false)
		stats["learned"] += 1
		d.add_memory("Mastered the %s from a stolen scroll." % mn["name"], 1.0)
		sim.log_event("%s has secretly mastered the [b]%s[/b]." % [sim.link(d), mn["name"]], false)
		line += "You have it. The %s is yours. " % mn["name"]
	else:
		line += "You understand a little more (%d%%). " % int(minf(prog, 1.0) * 100.0)
	if mn["forbidden"]:
		line += _check_strain(d, true)
	return line


# ---------------------------------------------------------------- pushing too hard

func add_strain(d, amount: float) -> void:
	strain[d.id] = clampf(float(strain.get(d.id, 0.0)) + amount, 0.0, 1.6)


func strain_of(d) -> float:
	return float(strain.get(d.id, 0.0))


## Extra breakthrough risk (cultivation.breakthrough asks for it).
func extra_risk(d) -> float:
	var r: float = 0.3 * strain_of(d)
	for mn in manuals:
		if mn["forbidden"] and d.techniques.has(mn["tech"]):
			r += 0.05
	return r


## Forcing qi: three times the gain, at a price.
func _push_tick(d, m: float) -> void:
	var cult = sim.cultivation
	if d.realm == 0:
		cult._try_sense(d, m * 2.0)
	else:
		cult._meditate(d, m * 2.0)
	add_strain(d, 0.0035 * m * (1.3 - 0.6 * float(d.skills.get("breathing", 0.0))))
	d.meridians = maxf(0.0, d.meridians - 0.0003 * m)
	d.energy = maxf(0.0, d.energy - m / 900.0)
	if rng.randf() < 0.01 * m:
		d.say(_pick("push"))
	_check_strain(d, false)


## Too much strain turns into deviation by itself. Returns a line for the player.
func _check_strain(d, from_manual: bool) -> String:
	var s := strain_of(d)
	if s < 1.0 or not d.deviation.is_empty():
		return ""
	if rng.randf() > (s - 0.9) * 0.6:
		return "Your meridians ache like strings pulled too tight."
	strain[d.id] = 0.5
	# Dying trying: only the forbidden road, with meridians already in tatters.
	if from_manual and d.meridians < 0.3 and rng.randf() < 0.35 and d != _player():
		_die_trying(d)
		return ""
	sim.log_event("The forced qi in %s's meridians has nowhere left to go." % sim.link(d), true)
	sim.cultivation.deviate(d, true)
	if d.meridians < 0.2 and not crippled.has(d.id):
		crippled[d.id] = true
		stats["crippled"] += 1
		d.add_memory("My meridians are scarred. I will never cultivate as I did.", 1.0)
		sim.log_event("[b]%s's meridians are scarred.[/b] Their cultivation is crippled for the rest of the Season." % sim.link(d), true)
	return "Your qi turns on you!"


func _die_trying(d) -> void:
	stats["deaths"] += 1
	var mn := manual_held_by(d)
	var what: String = mn.get("name", "a forbidden method") if not mn.is_empty() else "a forbidden method"
	var seen := _witnesses(d, 6)
	sim.log_event("[color=#ff6050][b]%s is found cold at dawn[/b][/color], a scroll of the %s still in their hands, every meridian burst. They died trying to learn it." % [sim.link(d), what], true)
	if not mn.is_empty():
		mn["holder"] = -1
		mn["copies"].erase(d.id)
		mn["missed"] = true
		sim.log_event("The %s is carried back to the %s with long sleeves over the hands." % [mn["name"], mn["where"]], true)
	for o in sim.cast:
		if o != d and float(o.rel_to(d.id)["affection"]) > 0.2:
			o.add_memory("%s died learning a forbidden scroll." % d.short_name(), 1.0)
			if o.mind != null:
				o.mind.feel("grief", 0.7)
	d._abort()
	d.set("gone", true)
	d.visible = false
	d.asleep = true
	d.goal_text = "Dead"
	if sim.get("kin") != null and sim.kin.has_method("report_death"):
		sim.kin.report_death(d, "qi deviation", null, seen)
	if sim.rituals != null and sim.rituals.has_method("on_death"):
		sim.rituals.on_death(d)


## Called by cultivation.deviate: a share of forced or forbidden deviations become madness.
func maybe_madness(d, major: bool) -> bool:
	var push: float = strain_of(d) + (0.4 if manual_held_by(d).size() > 0 and manual_held_by(d)["forbidden"] else 0.0)
	if not major or push < 0.5 or d.realm < 1:
		return false
	if rng.randf() > 0.45 or not pace("qi_deviation_madness", 0.6):
		return false
	paced_happened("qi_deviation_madness")
	stats["madness"] += 1
	var del: Dictionary = DELUSIONS[rng.randi_range(0, DELUSIONS.size() - 1)]
	d.meridians = maxf(0.0, d.meridians - 0.25)
	d.take_hit("internal", 0.08)
	d.deviation = {"kind": "madness", "left": 2400.0 + rng.randf_range(0.0, 1200.0), "acc": 0.0, "delusion": del["id"], "text": del["text"]}
	d.mood = maxf(-1.0, d.mood - 0.5)
	d.say(del["lines"][0])
	d.add_memory("Something in my head broke when my qi turned. Now I see the truth: I %s." % del["text"].replace("believes they are", "am").replace("thinks", "know"), 1.0)
	sim.log_event("[color=#d080ff][b]QI DEVIATION: MADNESS.[/b][/color] %s's breakthrough fails and their mind slips its moorings. They now %s." % [sim.link(d), del["text"]], true)
	return true


func _delusion(d) -> Dictionary:
	for del in DELUSIONS:
		if del["id"] == d.deviation.get("delusion", ""):
			return del
	return DELUSIONS[0]


func _mad_flare(d) -> void:
	var del := _delusion(d)
	d.say(del["lines"][rng.randi_range(0, del["lines"].size() - 1)])
	var near = sim.cultivation._nearest(d, 3)
	if near == null:
		return
	if rng.randf() < 0.3:
		near.add_memory("%s %s. They said so, to my face." % [d.short_name(), del["text"]], 0.4)
		if del["id"] == "fox" or del["id"] == "emperor":
			near.add_grudge(d, 0.04, "called me names in their madness")
		elif near.tv("kindness") > 0.6:
			near.add_affection(d, 0.03, "raved at me in their madness, and I pitied them")
		sim.log_event("%s, who %s, corners %s about it." % [sim.link(d), del["text"], sim.link(near)], true)


# ---------------------------------------------------------------- goals and plans

func candidates(d, m: float, night: bool) -> Array:
	var c: Array = []
	if d.get("gone") or d.is_down():
		return c
	var dev: String = d.deviation.get("kind", "")
	# Summoned to a secret lesson.
	if lessons.has(d.id):
		if sim.total_minutes < float(lessons[d.id]["until"]):
			c.append({"key": "lineage:student", "score": 1.3})
		else:
			lessons.erase(d.id)
	if dev == "madness" and night and int(sim.total_minutes / 60.0) % 3 == d.id % 3:
		c.append({"key": "lineage:mad_wander", "score": 1.08})
	# A master's evening lesson, every other day or so.
	if bonds.has(d.id) and m >= 1110.0 and m < 1230.0 and family.has(d.id):
		var b: Dictionary = bonds[d.id]
		var s = disciple_of(d)
		if s != null and not s.get("gone") and not s.is_down() and int(b["last_lesson_day"]) < sim.day() - (0 if int(b["lessons"]) == 0 else 1) \
				and not s.techniques.has(family[d.id]):
			c.append({"key": "lineage:teach", "score": 1.0})
	# The thief's night.
	if intent.has(d.id):
		var it: Dictionary = intent[d.id]
		if it["method"] == "steal" and (m >= 1350.0 or m < 200.0):
			c.append({"key": "lineage:steal", "score": 1.15})
		elif it["method"] == "copy" and m >= 1110.0 and m < 1250.0:
			c.append({"key": "lineage:copy", "score": 0.95})
	# Studying a stolen scroll, late, by the bed.
	var mn := manual_held_by(d)
	if not mn.is_empty() and not d.techniques.has(mn["tech"]) and m >= 1270.0 and m < 1360.0 and int(mn["readers"].get(d.id, 0)) != sim.day() and dev == "":
		c.append({"key": "lineage:study", "score": 1.05})
	# Forcing qi at night.
	if dev == "" and m >= 1265.0 and m < 1350.0 and d.energy > 0.25 and d.health() > 0.6 and int(pushing_day.get(d.id, -9)) < sim.day() - 1:
		var why := _push_motive(d)
		if why > 0.5 and d != _player():
			c.append({"key": "lineage:push", "score": 1.02 + 0.1 * why})
	return c


func _push_motive(d) -> float:
	if d.realm < 1 and d.rank_level < 1:
		return 0.0
	var p: float = 0.25 * d.tv("ambition") + 0.15 * d.tv("pride") - 0.2 * d.tv("piety") + 0.1 * (1.0 - d.tv("diligence"))
	if jealous.has(d.id):
		p += 0.35
	var mn := manual_held_by(d)
	if not mn.is_empty() and mn["forbidden"]:
		p += 0.25
	var rv = d.mind.rival() if d.mind != null else null
	if rv != null and (rv.realm > d.realm or (rv.realm == d.realm and rv.layer > d.layer)):
		p += 0.2
	if crippled.has(d.id):
		p -= 0.5
	return p


func make_plan(d, key: String) -> Array:
	match key:
		"lineage:teach":
			var s = disciple_of(d)
			if s == null:
				return []
			var spot := _lesson_spot(d)
			return [{"call": Callable(self, "_summon").bind(d, s, spot)},
				{"walk": spot, "text": "Walking somewhere quiet"},
				{"act": "secret_teach", "mins": 40.0, "text": "Teaching %s something" % s.short_name(), "cover": "Taking the evening air",
					"done": Callable(self, "_lesson_done").bind(d, s)}]
		"lineage:student":
			var L: Dictionary = lessons.get(d.id, {})
			if L.is_empty():
				return []
			var near: Vector2i = L["spot"] + Vector2i(1, 0)
			if not map.walkable(near):
				near = L["spot"]
			return [{"walk": near, "text": "Answering Master's summons"},
				{"act": "secret_learn", "mins": maxf(10.0, float(L["until"]) - sim.total_minutes),
					"text": "Learning in secret", "cover": "Keeping Master company", "done": Callable(self, "_student_done").bind(d)}]
		"lineage:steal":
			var mn: Dictionary = manuals[int(intent[d.id]["manual"])] if intent.has(d.id) else {}
			if mn.is_empty():
				return []
			return [{"walk": mn["stand"], "text": "Creeping through the dark", "cover": "Going to the latrine"},
				{"act": "steal_manual", "mins": 6.0, "text": "Feeling along the shelves", "cover": "Going to the latrine",
					"done": func(): take_manual(d, mn)}]
		"lineage:copy":
			var mc: Dictionary = manuals[int(intent[d.id]["manual"])] if intent.has(d.id) else {}
			if mc.is_empty():
				return []
			return [{"walk": mc["stand"], "text": "Going to read"},
				{"act": "copy_manual", "mins": 60.0, "text": "Copying a forbidden scroll, very fast", "cover": "Reading quietly",
					"done": func(): copy_manual(d, mc)}]
		"lineage:study":
			var ms := manual_held_by(d)
			if ms.is_empty():
				return []
			ms["readers"][d.id] = sim.day()
			var spot: Vector2i = d.bed_tile if map.walkable(d.bed_tile) else map.NAP_SPOT
			return [{"walk": spot, "text": "Going to bed early"},
				{"act": "study_manual", "mins": 45.0, "text": "Reading %s under the blanket" % ms["name"], "cover": "Going to bed early",
					"done": func(): study_manual(d, ms)}]
		"lineage:push":
			pushing_day[d.id] = sim.day()
			stats["pushes"] += 1
			var c: Vector2i = sim.claim_cushion(d)
			var spot2: Vector2i = c if c.x >= 0 else map.WELL_SIDE
			sim.log_event("%s sits up late forcing their qi, long after the lamps are out." % sim.link(d), false)
			return [{"walk": spot2, "text": "Going to meditate (late)"},
				{"act": "push_qi", "mins": 50.0 + 30.0 * d.tv("ambition"), "text": "Forcing qi through the meridians", "cover": "Meditating late",
					"done": func(): sim.release_cushion(d)}]
		"lineage:mad_wander":
			return [{"walk": map.random_courtyard_tile(rng), "text": "Wandering the courtyard at night, talking to nobody"},
				{"act": "mad", "mins": 40.0, "text": "Muttering at the moon", "bark": ""}]
	return []


func _summon(e, s, spot: Vector2i) -> Array:
	bonds[e.id]["last_lesson_day"] = sim.day()
	lessons[s.id] = {"master": e.id, "spot": spot, "until": sim.total_minutes + 75.0}
	if s == _player() and sim.mode != null and not sim.mode.watch:
		sim.mode._toast("%s beckons you: come to the %s, now. Tell nobody." % [e.short_name(), map.room_name(map.room_at(spot))], 8.0)
	else:
		s.think_timer = 0.0
	return []


func _student_done(_s) -> void:
	pass


func _lesson_done(e, s) -> void:
	lessons.erase(s.id)
	if absi(s.tile.x - e.tile.x) + absi(s.tile.y - e.tile.y) > 3:
		e.say("...Hm. Late. Lazy. I will remember.")
		Why.shift(e, s, "affection", float(e.rel_to(s.id)["affection"]) - 0.05, "came late to my lesson")
		return
	var cult = sim.cultivation
	var id: String = family[e.id]
	var t: Dictionary = cult.by_id[id]
	bonds[e.id]["lessons"] = int(bonds[e.id]["lessons"]) + 1
	stats["lessons"] += 1
	e.say(_pick("lesson"))
	for k in t.get("need", {}).keys():
		cult.practise(s, k, 0.025)
	var prog: float = float(s.tech_progress.get(id, 0.0)) + 0.34 * (0.7 + 0.5 * s.tv("diligence"))
	s.tech_progress[id] = prog
	s.add_affection(e, 0.05, "gave me a lesson")
	if prog >= 1.0 and cult.meets(s, t, 0.0):
		cult.learn(s, id, false)
		s.add_memory("%s taught me the %s. It is ours alone." % [e.short_name(), t["name"]], 1.0)
		sim.log_event("%s has learned the [b]%s[/b] from %s, in secret." % [sim.link(s), t["name"], sim.link(e)], false)
	else:
		sim.log_event("%s teaches %s part of the %s, behind the %s." % [sim.link(e), sim.link(s), t["name"], map.room_name(map.room_at(e.tile))], false)
	# Anyone awake nearby sees a lesson they were never offered.
	for o in _witnesses(e, 5):
		if o == s:
			continue
		stats["seen_lessons"] += 1
		o.add_memory("Saw %s secretly teaching %s a family technique." % [e.short_name(), s.short_name()], 0.7)
		sim.log_event("%s sees %s teaching %s something that is not on any syllabus." % [sim.link(o), sim.link(e), sim.link(s)], true)
		if o.rank_level < 3 and o.role != "prior" and (o.tv("pride") + o.tv("ambition")) * 0.5 > 0.45:
			jealous[o.id] = {"of": s.id, "master": e.id}
			o.add_grudge(s, 0.12, "gets secret lessons the rest of us never will")
			if o.mind != null:
				o.mind.feel("envy", 0.5)
		break


# ---------------------------------------------------------------- the player

## Right-click on yourself.
func player_meditate(p, push: bool) -> String:
	if push:
		pushing_day[p.id] = sim.day()
		stats["pushes"] += 1
		p._start("push_qi", 45.0, "Forcing qi through your meridians", Callable())
		return "You force your qi. It fills fast, and your meridians start to ache. (Strain %d%%)" % int(strain_of(p) * 100.0)
	p._start("meditate", 40.0, "Meditating (%s)" % sim.cultivation.realm_name(p), Callable())
	return "You sit and breathe. %s" % ("Sense the warmth below the navel..." if p.realm == 0 else "Qi gathers, slowly.")


func describe(d, all_seeing: bool) -> String:
	var s := ""
	if bonds.has(d.id):
		var dis = disciple_of(d)
		if dis != null:
			s += "[b]Personal disciple:[/b] %s\n" % dis.short_name()
	if master_of.has(d.id):
		var mm = sim.by_id.get(int(master_of[d.id]))
		if mm != null:
			s += "[b]Master:[/b] %s (personal disciple)\n" % mm.short_name()
	var dev: String = d.deviation.get("kind", "")
	if dev == "madness":
		s += "[color=#d080ff][b]Mad:[/b][/color] %s\n" % d.deviation.get("text", "")
	if crippled.has(d.id):
		s += "[color=#ff9070]Meridians scarred: cultivation crippled.[/color]\n"
	if all_seeing or d == _player():
		if strain_of(d) > 0.05:
			s += "[b]Qi strain:[/b] %d%%\n" % int(strain_of(d) * 100.0)
		if jealous.has(d.id):
			var who = sim.by_id.get(int(jealous[d.id]["of"]))
			if who != null:
				s += "[color=#c08060]Jealous of %s[/color]\n" % who.short_name()
		var mn := manual_held_by(d)
		if not mn.is_empty():
			s += "[color=#c08060]Has the %s%s[/color]\n" % [mn["name"], " (a copy)" if mn["holder"] != d.id else ""]
		if intent.has(d.id):
			s += "[color=#ff8080]Scheme:[/color] %s a secret manual\n" % ("copy" if intent[d.id]["method"] == "copy" else "steal")
	return s


func _pick(kind: String) -> String:
	var options: Array = BARKS.get(kind, ["..."])
	return options[rng.randi_range(0, options.size() - 1)]
