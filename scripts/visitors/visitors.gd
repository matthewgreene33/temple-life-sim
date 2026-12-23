extends Node2D
## Guests from outside the walls: visiting sects and envoys, pilgrims and petitioners, and the
## trouble that sometimes follows them up the steps. The Season director (season_director.gd)
## decides which of these storylines a Season gets and on which day; this file plays them out.
##
##   visiting_sect       A rival temple's envoy and two or three disciples. They come for a
##                       DEBATE (a riddle contest before the whole temple), a CHALLENGE (three
##                       friendly bouts), or quietly to POACH talented, unhappy disciples. They
##                       take tea with the Prior, stay the night, and leave the next morning,
##                       sometimes with one of ours.
##   pilgrims            Villagers climb up to pray: an offering for the box, incense, and often a
##                       petition: a fevered child to heal, a wedding to bless, a haunted granary.
##   petitioner_trouble  Trouble from outside: a pickpocket among the pilgrims, a coughing
##                       stranger, a runaway bride begging sanctuary (her family's men come next
##                       day), or a debt collector after a disciple's family.
##
## Disciples answer through tasks: the Prior (or whoever fits) is sent to the visitor with a plan
## ("season:v:task:N"), and free disciples come to watch a debate or a bout ("season:v:watch").

const Why = preload("res://scripts/why/why.gd")
const Visitor = preload("res://scripts/visitors/visitor.gd")

const SECTS := [
	{"name": "the Cloud-Mirror Hermitage", "temper": "scholarly", "robe": Color(0.75, 0.82, 0.9), "sash": Color(0.3, 0.45, 0.7),
		"style": "Mirror Palm", "move": "mirror palm", "verb": "turns aside", "sig": "Moon in the Well", "motto": "We think, therefore we are very calm."},
	{"name": "the Iron Gourd Sect", "temper": "martial", "robe": Color(0.35, 0.33, 0.3), "sash": Color(0.75, 0.55, 0.2),
		"style": "Gourd Fist", "move": "gourd fist", "verb": "thumps", "sig": "Empty Gourd Echo", "motto": "Strong body, strong wine, strong body again."},
	{"name": "the Nine Lantern Society", "temper": "sly", "robe": Color(0.55, 0.2, 0.2), "sash": Color(0.95, 0.75, 0.3),
		"style": "Lantern Step", "move": "lantern step kick", "verb": "flicks a kick at", "sig": "Ninth Lantern Goes Out", "motto": "Nine lanterns. Only we know where is the tenth."},
	{"name": "the Weeping Willow Pavilion", "temper": "scholarly", "robe": Color(0.55, 0.7, 0.5), "sash": Color(0.25, 0.4, 0.25),
		"style": "Willow Sleeve", "move": "willow sleeve", "verb": "whips a sleeve at", "sig": "Willow Bends, Ox Falls", "motto": "We are bend. We are never break. Sometimes we cry."},
	{"name": "the Red Ox Temple", "temper": "martial", "robe": Color(0.7, 0.3, 0.15), "sash": Color(0.2, 0.15, 0.1),
		"style": "Ox Horn Fist", "move": "horn fist", "verb": "butts", "sig": "Ox Plows the Spring Field", "motto": "Ox is not clever. Ox is still here."},
	{"name": "the Jade Abacus Academy", "temper": "sly", "robe": Color(0.3, 0.55, 0.45), "sash": Color(0.9, 0.9, 0.8),
		"style": "Abacus Bead Strike", "move": "bead strike", "verb": "flicks beads at", "sig": "Ten Thousand Sums", "motto": "Everything has a price. Even enlightenment. Especially enlightenment."},
]
const ENVOY_TITLES := ["Elder", "Envoy", "Senior Brother", "Senior Sister", "Third Master"]
const ENVOY_NAMES := ["Mei", "Qiu", "Bai", "Lan", "Gu", "Xiao", "Ren", "Song", "Wei", "Hua"]
const RETINUE_NAMES := ["Little Pan", "Tall Fu", "Quiet Lu", "Second Wen", "Plump Ji", "Swift Yao", "Brother Kong", "Sister Ning"]

const DEBATE_TOPICS := [
	"If a monk sweep the courtyard and no leaf is fall, did he sweep?",
	"Is the soup still vegetarian if the cook is think about pork?",
	"Which is heavier: one jin of iron, or one jin of regret?",
	"When the bell ring in an empty temple, who is late?",
	"Is a cat already enlightened, or only very lazy?",
	"If you meet the Buddha on the road, who is give way?",
	"Can a man step in the same rice porridge twice?",
	"Does the mountain move, or is it only the disciples who are tired?",
]
const DEBATE_WIN := [
	"%s points at the moon. Everyone looks at the finger. The point goes to %s.",
	"%s answers with a single word. Nobody understands it. That is how they know it is profound. Point to %s.",
	"%s quotes a sutra nobody has heard of, with great confidence. Point to %s.",
	"%s asks the question back, slower. The crowd gasps. Point to %s.",
]
const DEBATE_LOSE := [
	"%s begins a long answer and forgets the question halfway.",
	"%s says \"well, it is depend\" and the crowd groans.",
	"%s laughs at their own joke too early.",
	"%s is distracted by a butterfly at the important moment.",
]

const PILGRIM_NAMES := ["Old Farmer Tan", "Widow Liu", "Fisherman Bo", "Grandmother Hu", "Potter Shi", "Young Wife Zeng",
	"Ox-cart Driver Mao", "Tea Picker Yun", "Blacksmith Gong", "Village Head Lü", "Herb Seller Kou", "Schoolteacher Yuan"]
const PETITIONS := {
	"heal": {"text": "My child is burn with fever three days. Please, the temple's medicine.", "who": "healer", "mins": 35.0,
		"act": "Treating the pilgrim's feverish child"},
	"bless": {"text": "My daughter is marry at harvest. Please bless the red string.", "who": "incense", "mins": 20.0,
		"act": "Blessing a red wedding string"},
	"exorcise": {"text": "Something is walk in our granary at night. It eat the millet and sigh.", "who": "brave", "mins": 150.0,
		"act": "Away in the village, chasing whatever haunts the granary"},
	"rain": {"text": "No rain since the dragon boat. Please pray for the fields.", "who": "pious", "mins": 45.0,
		"act": "Praying for rain with the villagers"},
	"letter": {"text": "Nobody in village can read this letter from the magistrate. Please read it for us.", "who": "scholar", "mins": 20.0,
		"act": "Reading a magistrate's letter to a pilgrim"},
}
const TROUBLES := ["pickpocket", "cough", "bride", "debt"]

var sim
var rng: RandomNumberGenerator
var director

var units: Array = []           # Visitor nodes on the map
var sect: Dictionary = {}       # the visiting sect, while it is here
var pilgrims: Array = []        # {unit, petition, state, task}
var trouble: Dictionary = {}    # the day's trouble, if any
var tasks := {}                 # task id -> {id, who, unit, mins, text, act, done, taken, walk}
var bouts: Array = []           # {unit, d, rounds, kind, on_end}
var spectacle: Dictionary = {}  # {center, until, text} while something is worth watching
var offerings := 0              # silver left in the offering box by pilgrims this Season
var log_lines: Array = []       # plain record for tests and the Chronicle
var stats := {"sects": 0, "pilgrims": 0, "petitions": 0, "troubles": 0, "poached": 0}
var _task_n := 0
var _acc := 0.0
var _today := {}                # storylines started today


func setup(s) -> void:
	sim = s
	rng = s.rng
	director = s.get("director")
	z_index = 2
	y_sort_enabled = true


func _gate() -> Vector2i:
	return sim.map.GATE_INSIDE


func _yard() -> Vector2i:
	return sim.map.BURNER + Vector2i(0, 3)


func _note(kind: String) -> void:
	if director != null:
		director.note(kind)


func _rec(text: String, public := true) -> void:
	log_lines.append("Day %d %s: %s" % [sim.day(), sim.fmt_time(sim.minute_of_day()), text])
	sim.log_event(text, public)


func _pin(title: String, by: String, text: String) -> void:
	sim.notices.append({"kind": "visitors", "title": title, "by": by, "text": text})
	sim.notices_version += 1


func _prior():
	for d in sim.cast:
		if d.role == "prior" and _free(d):
			return d
	for d in sim.cast:
		if d.role == "elder" and _free(d):
			return d
	return null


func _free(d) -> bool:
	return not d.is_down() and not d.get("gone") and d.health() > 0.35


func _dist(a: Vector2i, b: Vector2i) -> int:
	return absi(a.x - b.x) + absi(a.y - b.y)


func _pick(a: Array):
	return a[rng.randi_range(0, a.size() - 1)]


# ---------------------------------------------------------------- the day

func new_day() -> void:
	_today.clear()
	if sim.season != null and sim.season.ended:
		return
	var today: int = sim.day()
	# Visitors who stayed the night leave after breakfast (see _minute).
	if director == null:
		return
	if director.day_for("visiting_sect") == today:
		_today["sect"] = 540.0 + rng.randf_range(0.0, 90.0)
	if director.day_for("pilgrims") == today:
		_today["pilgrims"] = 480.0 + rng.randf_range(0.0, 60.0)
	elif today >= 2 and director.request("pilgrims_small", 0.25, 2):
		# A lone pilgrim on an ordinary day: small, cheap, does not need its own storyline.
		_today["pilgrims"] = 600.0 + rng.randf_range(0.0, 120.0)
		_today["lone"] = true
	if director.day_for("petitioner_trouble") == today:
		_today["trouble"] = 560.0 + rng.randf_range(0.0, 120.0)


func step(m: float) -> void:
	if sim.season != null and sim.season.ended:
		return
	_acc += m
	while _acc >= 1.0:
		_acc -= 1.0
		_minute()


func _minute() -> void:
	var mod: float = sim.minute_of_day()
	if _today.has("sect") and mod >= float(_today["sect"]) and sect.is_empty():
		_today.erase("sect")
		_sect_arrives()
	if _today.has("pilgrims") and mod >= float(_today["pilgrims"]):
		var lone: bool = _today.has("lone")
		_today.erase("pilgrims")
		_today.erase("lone")
		_pilgrims_arrive(1 if lone else rng.randi_range(2, 3), not lone)
	if _today.has("trouble") and mod >= float(_today["trouble"]) and trouble.is_empty():
		_today.erase("trouble")
		_trouble_arrives()
	for u in units:
		if is_instance_valid(u) and u.state != "gone":
			u.tick_minute()
	_bouts_minute()
	if not sect.is_empty():
		_sect_minute(mod)
	_pilgrims_minute(mod)
	if not trouble.is_empty():
		_trouble_minute(mod)
	if not spectacle.is_empty() and sim.total_minutes >= float(spectacle["until"]):
		spectacle = {}
	# Nobody stays forever: tasks nobody took by nightfall lapse.
	if mod >= 1260.0:
		for id in tasks.keys():
			if not tasks[id]["taken"]:
				tasks.erase(id)


func _spawn(role: String, name: String, at: Vector2i, to: Vector2i, robe: Color, sash: Color, skill: float):
	var u = Visitor.new()
	u.sim = sim
	u.map = sim.map
	u.rng = rng
	u.kind = "challenger" if role != "thug" else "raider"
	u.role = role
	u.display_name = name
	u.robe = robe
	u.sash = sash
	u.skill = skill
	u.tile = at
	u.target = to
	u.state = "advancing"
	units.append(u)
	add_child(u)
	return u


func _send_home(u, line: String = "") -> void:
	if u == null or not is_instance_valid(u) or u.state == "gone":
		return
	if line != "":
		u.say(line)
	u.down = false
	u.state = "fleeing"   # Outsider: walk to the gate and vanish
	u.path.clear()


# ---------------------------------------------------------------- tasks (someone is sent to a visitor)

func _task(d, u, mins: float, text: String, act: String, done: Callable, walk: Vector2i = Vector2i(-1, -1)) -> int:
	_task_n += 1
	tasks[_task_n] = {"id": _task_n, "who": d.id, "unit": u, "mins": mins, "text": text, "act": act, "done": done,
		"taken": false, "walk": walk}
	return _task_n


func candidates(d) -> Array:
	var c: Array = []
	if d.get("gone") or d.is_down() or sim.is_night_for(d):
		return c
	for id in tasks.keys():
		var t: Dictionary = tasks[id]
		if int(t["who"]) == d.id and not t["taken"]:
			c.append({"key": "season:v:task:%d" % id, "score": 1.18})
			return c
	if not spectacle.is_empty() and d.role != "cook" and d.health() > 0.5:
		var s: float = 0.55 + 0.35 * d.tv("curiosity") + 0.15 * d.tv("sociability")
		if d.role == "prior":
			s += 0.2
		c.append({"key": "season:v:watch", "score": s})
	return c


func plan_for(d, key: String) -> Array:
	if key == "season:v:watch":
		if spectacle.is_empty():
			return []
		var c: Vector2i = spectacle["center"]
		var spot: Vector2i = _near(c + Vector2i(rng.randi_range(-3, 3), rng.randi_range(2, 4)))
		return [{"walk": spot, "text": "Hurrying to watch: %s" % spectacle["text"]},
			{"act": "watch_visitors", "mins": 30.0, "text": "Watching %s" % spectacle["text"]}]
	if key.begins_with("season:v:task:"):
		var id := int(key.substr(14))
		if not tasks.has(id):
			return []
		var t: Dictionary = tasks[id]
		t["taken"] = true
		var where: Vector2i = t["walk"]
		if where.x < 0:
			var u = t["unit"]
			if u == null or not is_instance_valid(u) or u.state == "gone":
				tasks.erase(id)
				return []
			where = _near(u.tile + Vector2i(0, -1))
		return [{"walk": where, "text": t["text"]},
			{"act": t["act"], "mins": float(t["mins"]), "text": t["act"], "done": _task_done.bind(id, d)}]
	return []


func _task_done(id: int, d) -> void:
	if not tasks.has(id):
		return
	var t: Dictionary = tasks[id]
	tasks.erase(id)
	if (t["done"] as Callable).is_valid():
		(t["done"] as Callable).call(d)


func _near(t: Vector2i) -> Vector2i:
	for r in 5:
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				var c := t + Vector2i(dx, dy)
				if sim.map.walkable(c):
					return c
	return t


# ---------------------------------------------------------------- bouts (friendly or not)

## A disciple walks out to face a visitor; the fight runs here a round a minute until one yields.
func _bout(d, u, kind: String, on_end: Callable) -> void:
	_task(d, u, 45.0, "Walking out to face %s" % u.short_name(), "Fighting %s" % u.short_name(), _bout_begin.bind(u, kind, on_end))
	# The plan's act starts when they arrive; the bout itself starts below, on arrival.


func _bout_begin(_d, _u, _kind, _on_end) -> void:
	pass   # the bout ended before the act did (see _bouts_minute)


func _bouts_minute() -> void:
	# Start bouts whose champion has arrived.
	for id in tasks.keys():
		var t: Dictionary = tasks[id]
		if not t["taken"] or not String(t["act"]).begins_with("Fighting "):
			continue
		var d = sim.by_id.get(int(t["who"]))
		var u = t["unit"]
		if d == null or u == null or not is_instance_valid(u):
			continue
		if d.activity == t["act"] and _dist(d.tile, u.tile) <= 2:
			var cb: Callable = t["done"]
			var args: Array = cb.get_bound_arguments()
			tasks.erase(id)
			bouts.append({"unit": u, "d": d, "rounds": 0, "kind": args[1], "on_end": args[2]})
			spectacle = {"center": u.tile, "until": sim.total_minutes + 40.0, "text": "%s against %s" % [d.short_name(), u.short_name()]}
			_rec("[b]%s[/b] (%s) bows to %s. A ring of disciples forms." % [sim.link(d), d.style.get("name", "temple fist"), u.label()])
	for b in bouts.duplicate():
		var d = b["d"]
		var u = b["unit"]
		b["rounds"] = int(b["rounds"]) + 1
		var kind: String = b["kind"]
		sim.combat.exchange(d, u, "spar" if kind == "friendly" else "beast")
		sim.combat.exchange(u, d, "spar" if kind == "friendly" else "beast")
		var yield_at := 0.55 if kind == "friendly" else 0.35
		var d_out: bool = d.is_down() or d.health() < yield_at
		var u_out: bool = u.is_down() or u.health() < yield_at
		if not d_out and not u_out and int(b["rounds"]) < 40:
			continue
		if not d_out and not u_out:
			# Time: the judges look at who is breathing harder.
			if d.health() >= u.health():
				u_out = true
			else:
				d_out = true
		bouts.erase(b)
		spectacle = {}
		if d.activity.begins_with("Fighting"):
			d.activity_left = 0.0
		if u.down and kind == "friendly":
			u.down = false
		u.heal_some(0.5)
		(b["on_end"] as Callable).call(d, u, u_out and not d_out)


func _best_fighters(n: int, exclude := {}) -> Array:
	var pool: Array = sim.cast.filter(func(x): return _free(x) and x.health() > 0.7 and x.role != "cook" and not exclude.has(x.id))
	pool.sort_custom(func(a, b): return a.fighting > b.fighting)
	return pool.slice(0, n)


# ---------------------------------------------------------------- visiting sects

func _sect_purpose(s: Dictionary) -> String:
	var unhappy := 0
	for d in sim.cast:
		if d.mood < -0.15 or d.tv("loyalty") < 0.3:
			unhappy += 1
	var w := {"debate": 1.0, "challenge": 1.0, "poach": 0.4 + 0.25 * unhappy}
	match s["temper"]:
		"scholarly":
			w["debate"] += 2.0
		"martial":
			w["challenge"] += 2.0
		"sly":
			w["poach"] += 1.5
	var total := 0.0
	for k in w:
		total += float(w[k])
	var r := rng.randf() * total
	for k in ["debate", "challenge", "poach"]:
		r -= float(w[k])
		if r <= 0.0:
			return k
	return "debate"


func _sect_arrives() -> void:
	var s: Dictionary = _pick(SECTS).duplicate()
	var purpose := _sect_purpose(s)
	var envoy_name := "%s %s" % [_pick(ENVOY_TITLES), _pick(ENVOY_NAMES)]
	var gate := _gate()
	var stand := _near(_yard())
	var envoy = _spawn("envoy", envoy_name, gate, stand, s["robe"], s["sash"], rng.randf_range(0.55, 0.85))
	envoy.style = {"name": s["style"], "move": s["move"], "verb": s["verb"], "dmg": "bruise"}
	envoy.signature = {"name": s["sig"], "verb": "unleashes the %s on" % s["sig"], "dmg": "internal", "power": 1.8}
	var retinue: Array = []
	var names: Array = RETINUE_NAMES.duplicate()
	for i in rng.randi_range(2, 3):
		var nm: String = names.pop_at(rng.randi_range(0, names.size() - 1))
		var u = _spawn("sect", nm, gate + Vector2i(i - 1, 1), _near(stand + Vector2i(i * 2 - 2, 1)), s["robe"], s["sash"],
			rng.randf_range(0.3, 0.6) + (0.15 if s["temper"] == "martial" else 0.0))
		u.style = envoy.style
		u.signature = envoy.signature
		retinue.append(u)
	sect = {"info": s, "purpose": purpose, "envoy": envoy, "retinue": retinue, "phase": "arriving", "day": sim.day(),
		"score": [0, 0], "debater": null, "courted": {}, "leaving": [], "bout_i": 0, "next": 0.0, "secret_poach": purpose == "poach" or rng.randf() < 0.3}
	stats["sects"] += 1
	_note("visiting_sect")
	envoy.say("Greetings from %s!" % s["name"].trim_prefix("the "))
	var why := {"debate": "to hold a debate on the Dharma", "challenge": "to exchange pointers in the martial way",
		"poach": "to admire the temple's young talents"}
	_rec("[b]Visitors![/b] %s of [b]%s[/b] climbs the steps with %d disciples, %s. Their motto: \"%s\"" % [envoy.label(), s["name"], retinue.size(), why[purpose], s["motto"]])
	_pin("VISITORS", s["name"], "%s is here %s. Please to look clean and wise. Hide the cat." % [envoy_name, why[purpose]])
	spectacle = {"center": stand, "until": sim.total_minutes + 40.0, "text": "the visitors from %s" % s["name"]}
	var p = _prior()
	if p != null:
		_task(p, envoy, 30.0, "Going to greet %s" % envoy_name, "Taking tea with %s" % envoy_name, _sect_tea)
	if not sect["secret_poach"]:
		return
	sim.log_event("[color=#ff8080](secret)[/color] %s has really come to lure away the temple's best young disciples." % envoy.label(), false)


func _sect_tea(p) -> void:
	if sect.is_empty():
		return
	var e = sect["envoy"]
	var lines := ["The tea is very excellent. The cups are very small.", "Your roof is have many tiles. Most of them are still on.",
		"Our temples should be friends. We are already richer, but friends."]
	e.say(_pick(lines))
	var warm: bool = p.tv("sociability") + p.tv("kindness") > rng.randf_range(0.6, 1.4)
	if warm:
		_rec("%s takes tea with %s. Compliments are exchanged, each one with a small knife hidden in it." % [sim.link(p), e.label()])
	else:
		_rec("%s takes tea with %s. It is very polite and very cold. The tea goes cold too." % [sim.link(p), e.label()])
		p.mood -= 0.05
	sect["warm"] = warm
	sect["phase"] = "main"
	sect["next"] = maxf(sim.total_minutes + 30.0, (sim.day() - 1) * 1440.0 + 780.0)


func _sect_minute(mod: float) -> void:
	var e = sect["envoy"]
	if not is_instance_valid(e):
		sect = {}
		return
	match sect["phase"]:
		"arriving":
			# No Prior to greet them? They wait an hour, sniff, and start anyway.
			if sim.total_minutes >= (sim.day() - 1) * 1440.0 + 720.0 and not tasks.values().any(func(t): return t["unit"] == e):
				sect["phase"] = "main"
				sect["next"] = sim.total_minutes
		"main":
			if sim.total_minutes < float(sect["next"]) or mod >= 1080.0:
				if mod >= 1080.0:
					sect["phase"] = "evening"
				return
			match sect["purpose"]:
				"debate":
					_debate_step()
				"challenge":
					_challenge_step()
				"poach":
					sect["phase"] = "evening"
		"evening":
			if sect["secret_poach"] and not sect.get("courted_done", false) and mod >= 1110.0:
				sect["courted_done"] = true
				_court()
			if mod >= 1200.0:
				sect["phase"] = "night"
				e.say("We sleep in your guest room. It is smaller than ours.")
		"night":
			if sim.day() > int(sect["day"]) and mod >= 450.0:
				_sect_leaves()


# A debate: three topics, the temple's champion against the envoy, the whole temple watching.
func _debate_step() -> void:
	var e = sect["envoy"]
	if sect["debater"] == null:
		var best = null
		var best_s := -1.0
		for d in sim.cast:
			if not _free(d):
				continue
			var s := _debate_skill(d)
			if s > best_s:
				best_s = s
				best = d
		if best == null:
			sect["phase"] = "evening"
			return
		sect["debater"] = best
		sect["topic_i"] = 0
		sect["topics"] = DEBATE_TOPICS.duplicate()
		_shuffle(sect["topics"])
		_rec("The Prior names %s to debate %s before the Hall. Cushions are carried into the courtyard." % [sim.link(best), e.label()])
		_task(best, e, 60.0, "Walking out to debate %s" % e.short_name(), "Debating %s" % e.short_name(), func(_d): pass)
		spectacle = {"center": e.tile, "until": sim.total_minutes + 75.0, "text": "the great debate"}
		sect["next"] = sim.total_minutes + 25.0
		return
	var d = sect["debater"]
	if _dist(d.tile, e.tile) > 3 and sim.total_minutes < float(sect["next"]) + 60.0:
		return   # still walking out
	var i: int = sect["topic_i"]
	var topic: String = sect["topics"][i]
	_rec("[b]Debate, question %d:[/b] \"%s\"" % [i + 1, topic])
	var ours: float = _debate_skill(d) + rng.randf_range(0.0, 0.5) + d.fortune * 0.3
	var theirs: float = float(e.skill) + rng.randf_range(0.0, 0.5)
	if ours >= theirs:
		sect["score"][0] += 1
		_rec(_pick(DEBATE_WIN) % [d.short_name(), d.short_name()])
		d.say("Hm. Yes.")
	else:
		sect["score"][1] += 1
		_rec(_pick(DEBATE_LOSE) % d.short_name() + " Point to %s." % e.short_name())
		e.say("Ha! The fan is close.")
	sect["topic_i"] = i + 1
	sect["next"] = sim.total_minutes + 15.0
	if int(sect["topic_i"]) >= 3:
		_debate_end(d, e)


func _debate_skill(d) -> float:
	var scrip: float = float(d.skills.get("scripture", 0.2))
	return scrip * 0.6 + d.tv("curiosity") * 0.2 + d.tv("humour") * 0.1 + d.tv("imagination") * 0.1 + (0.1 if d.role == "prior" else 0.0)


func _debate_end(d, e) -> void:
	var won: bool = int(sect["score"][0]) > int(sect["score"][1])
	sect["phase"] = "evening"
	spectacle = {}
	if d.activity.begins_with("Debating"):
		d.activity_left = 0.0
	if won:
		d.fame += 0.35
		d.face += 0.25
		d.merit += 3.0
		d.add_memory("Out-argued %s of %s before the whole temple." % [e.short_name(), sect["info"]["name"]], 1.0)
		sim.season.add_favour(0.05, "the temple won the debate")
		_rec("[b]%s wins the debate %d to %d![/b] %s snaps the fan shut and bows very slightly." % [sim.link(d), sect["score"][0], sect["score"][1], e.label()])
		sim.season.add_moment("%s out-argued the envoy of %s." % [d.short_name(), sect["info"]["name"]], 0.7, "debate", [d.id])
		for o in sim.cast:
			if o != d and _dist(o.tile, d.tile) <= 6:
				Why.shift(o, d, "respect", float(o.rel_to(d.id).get("respect", 0.0)) + 0.1, "I heard them debate")
	else:
		d.face -= 0.2
		d.mood -= 0.15
		d.add_memory("Lost the great debate to %s. Everyone was watching." % e.short_name(), 0.9)
		sim.season.add_favour(-0.03, "the temple lost the debate")
		_rec("%s loses the debate %d to %d. The visitors smile into their sleeves. Tonight the temple eats in silence." % [sim.link(d), sect["score"][0], sect["score"][1]])
		sim.season.add_moment("The envoy of %s won the debate against %s." % [sect["info"]["name"], d.short_name()], 0.6, "debate", [d.id])


# A challenge: three friendly bouts, best of three.
func _challenge_step() -> void:
	if not bouts.is_empty() or tasks.values().any(func(t): return String(t["act"]).begins_with("Fighting ")):
		return
	var i: int = sect["bout_i"]
	var ret: Array = sect["retinue"]
	if i >= 3 or int(sect["score"][0]) >= 2 or int(sect["score"][1]) >= 2:
		_challenge_end()
		return
	var u = ret[i] if i < ret.size() else sect["envoy"]
	var used: Dictionary = sect.get("fought", {})
	var champs := _best_fighters(1 + i, used)
	if champs.is_empty():
		_challenge_end()
		return
	var d = champs[champs.size() - 1] if i == 0 and champs.size() > 1 else champs[0]
	used[d.id] = true
	sect["fought"] = used
	sect["bout_i"] = i + 1
	if i == 0:
		_rec("[b]Exchange of pointers:[/b] %s proposes three friendly bouts. \"Only friendly. Mostly.\"" % sect["envoy"].label())
	_rec("Bout %d: the Prior sends %s against %s." % [i + 1, sim.link(d), u.label()])
	_bout(d, u, "friendly", _challenge_bout_end)


func _challenge_bout_end(d, u, won: bool) -> void:
	if won:
		sect["score"][0] += 1
		d.fame += 0.25
		d.face += 0.15
		d.add_memory("Beat %s of %s in a friendly bout." % [u.short_name(), sect["info"]["name"]], 0.8)
		_rec("%s puts %s on the flagstones and helps them up. The temple cheers." % [sim.link(d), u.label()])
	else:
		sect["score"][1] += 1
		d.face -= 0.1
		d.add_memory("Lost a bout to %s of %s." % [u.short_name(), sect["info"]["name"]], 0.7)
		_rec("%s yields to %s, rubbing their ribs. \"Very friendly,\" they wheeze." % [sim.link(d), u.label()])
	sect["next"] = sim.total_minutes + 20.0


func _challenge_end() -> void:
	sect["phase"] = "evening"
	var ours: int = sect["score"][0]
	var theirs: int = sect["score"][1]
	if ours > theirs:
		sim.season.add_favour(0.04, "the temple won the exchange of pointers")
		_rec("[b]The temple wins the exchange %d to %d.[/b] %s's disciples go quiet and eat a lot of rice." % [ours, theirs, sect["info"]["name"]])
		sim.season.add_moment("The temple beat %s in an exchange of pointers, %d to %d." % [sect["info"]["name"], ours, theirs], 0.65, "duel", [])
	elif theirs > ours:
		sim.season.add_favour(-0.03, "the temple lost the exchange of pointers")
		_rec("%s wins the exchange %d to %d. They will tell this story at every inn on the road home." % [sect["info"]["name"], theirs, ours])
		sim.season.add_moment("%s beat the temple %d to %d in friendly bouts." % [sect["info"]["name"], theirs, ours], 0.6, "shame", [])
	else:
		_rec("The exchange ends even. Both sides agree this proves they are both excellent.")


# Poaching: the envoy talks quietly with talented, unhappy disciples after supper.
func _court() -> void:
	var e = sect["envoy"]
	var marks: Array = []
	for d in sim.cast:
		if d.role != "outer" and d.role != "inner" and d.rank_level > 1:
			continue
		if not _free(d) or d.role == "prior" or d.role == "cook" or d.role == "incense":
			continue
		var talent: float = d.fighting * 0.5 + float(d.skills.get("scripture", 0.0)) * 0.3 + float(d.fame) * 0.2
		var itch: float = maxf(0.0, -d.mood) * 0.6 + d.tv("ambition") * 0.4 + (1.0 - d.tv("loyalty")) * 0.4
		marks.append([talent + itch, d])
	marks.sort_custom(func(a, b): return a[0] > b[0])
	marks = marks.slice(0, 2)
	if marks.is_empty():
		return
	for m in marks:
		var d = m[1]
		sect["courted"][d.id] = true
		_task(d, e, 20.0, "Answering a quiet summons from %s" % e.short_name(), "Listening to %s's offer" % e.short_name(), _court_done)
	sim.log_event("[color=#ff8080](secret)[/color] After supper, %s sends quiet word to %s." % [e.label(), " and ".join(marks.map(func(x): return x[1].short_name()))], false)


func _court_done(d) -> void:
	if sect.is_empty():
		return
	var e = sect["envoy"]
	var pull: float = d.tv("ambition") * 0.45 + (1.0 - d.tv("loyalty")) * 0.45 + maxf(0.0, -d.mood) * 0.5 + (0.15 if d.face < -0.2 else 0.0)
	# Friends are the strongest wall: the warmer their ties, the harder it is to go.
	var ties := 0.0
	for o in sim.cast:
		if o != d:
			ties += maxf(0.0, float(d.rel_to(o.id).get("affection", 0.0)))
	pull -= minf(0.45, ties * 0.08)
	var offer: String = _pick(["a Core disciple's sash on the first day", "a room with a window and no snoring",
		"their own copy of the %s manual" % sect["info"]["style"], "three meals a day with meat in them, secretly"])
	if pull > rng.randf_range(0.35, 0.9):
		sect["leaving"].append(d)
		d.add_memory("%s offered me %s. I said yes." % [e.short_name(), offer], 1.0)
		sim.log_event("[color=#ff8080](secret)[/color] %s accepts %s's offer of %s, and will leave with them at dawn." % [d.label(), e.label(), offer], false)
		# A close friend may notice the bundle being packed.
		for o in sim.cast:
			if o != d and _free(o) and float(o.rel_to(d.id).get("affection", 0.0)) > 0.4 and rng.randf() < 0.5:
				_task(o, null, 25.0, "Looking for %s" % d.short_name(), "Begging %s to stay" % d.short_name(), _persuade.bind(d), _near(d.tile))
				break
	else:
		d.add_memory("%s tried to lure me away with %s. I am not for sale." % [e.short_name(), offer], 0.8)
		_rec("%s is seen walking away from %s's guest room, looking offended." % [sim.link(d), e.label()])
		if d.tv("honesty") > 0.6:
			var p = _prior()
			if p != null:
				p.add_affection(d, 0.2, "courted me")
				_rec("%s tells the Prior that %s is trying to steal disciples. The Prior's smile at breakfast will be very thin." % [sim.link(d), e.label()])
				sect["exposed"] = true


func _persuade(friend, d) -> void:
	if sect.is_empty() or not sect["leaving"].has(d):
		return
	var a: float = float(d.rel_to(friend.id).get("affection", 0.0))
	if a + friend.tv("sociability") * 0.3 + rng.randf_range(0.0, 0.4) > 0.7:
		sect["leaving"].erase(d)
		d.add_affection(friend, 0.3, "talked me into staying")
		friend.add_affection(d, 0.2, "listened to me and stayed")
		d.add_memory("%s begged me not to go. I unpacked my bundle." % friend.short_name(), 1.0)
		_rec("Late at night, %s finds %s packing a bundle and talks them out of leaving. They sit by the well until the moon goes down." % [sim.link(friend), sim.link(d)])
		sim.season.add_moment("%s talked %s out of leaving with %s." % [friend.short_name(), d.short_name(), sect["info"]["name"]], 0.7, "friendship", [friend.id, d.id])
	else:
		friend.mood -= 0.2
		friend.add_memory("Begged %s not to leave with the visitors. They would not listen." % d.short_name(), 0.9)
		_rec("%s pleads with %s by the dormitory door. %s only shakes their head." % [sim.link(friend), sim.link(d), d.short_name()])


func _sect_leaves() -> void:
	var e = sect["envoy"]
	var s: Dictionary = sect["info"]
	for d in sect["leaving"]:
		if d.get("gone") or d.is_down():
			continue
		stats["poached"] += 1
		if sim.law != null and sim.law.has_method("_vanish"):
			sim.law._vanish(d)
		else:
			d.set("gone", true)
			d.visible = false
		sim.season.fates[d.id] = "Left with %s" % s["name"]
		sim.season.add_favour(-0.04, "a disciple went over to a rival sect")
		_rec("[b]%s walks out of the Mountain Gate with %s[/b], wearing their colours. Nobody waves. Some people cry a little." % [sim.link(d), s["name"]])
		sim.season.add_moment("%s left the temple to join %s." % [d.short_name(), s["name"]], 0.85, "betrayal", [d.id])
		for o in sim.cast:
			if o != d and not o.get("gone"):
				var a: float = float(o.rel_to(d.id).get("affection", 0.0))
				if a > 0.3:
					o.mood -= 0.2
					o.add_memory("%s left us for %s." % [d.short_name(), s["name"]], 0.9)
				elif o.tv("loyalty") > 0.7:
					o.add_grudge(d, 0.3, "turned their back on the temple")
	var bye := "We go. Thank you for the very small cups."
	if not sect["leaving"].is_empty():
		bye = "We go. Some of you come with us. Ha ha."
	elif sect.get("exposed", false):
		bye = "We go. Nobody is steal anybody. Goodbye."
	_send_home(e, bye)
	for u in sect["retinue"]:
		_send_home(u)
	if sect["leaving"].is_empty():
		_rec("%s and the visitors of %s leave after breakfast, bowing all the way down the steps." % [e.label(), s["name"]])
	sect = {}


func _shuffle(a: Array) -> void:
	for i in range(a.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var t = a[i]
		a[i] = a[j]
		a[j] = t


# ---------------------------------------------------------------- pilgrims and petitions

func _pilgrims_arrive(n: int, big: bool) -> void:
	var names: Array = PILGRIM_NAMES.duplicate()
	_shuffle(names)
	var altar: Vector2i = sim.map.INCENSE_SPOT
	var arrived: Array = []
	for i in n:
		var nm: String = names[i]
		var robe := Color(0.55, 0.45, 0.32).lerp(Color(0.35, 0.4, 0.5), rng.randf())
		var u = _spawn("pilgrim", nm, _gate() + Vector2i(i - 1, 0), _near(altar + Vector2i(i * 2 - 2, 2)), robe, Color(0.5, 0.35, 0.2), 0.15)
		var petition := ""
		if rng.randf() < (0.65 if big else 0.4):
			var keys: Array = PETITIONS.keys()
			petition = keys[rng.randi_range(0, keys.size() - 1)]
		pilgrims.append({"unit": u, "petition": petition, "state": "climbing", "left_at": sim.total_minutes + rng.randf_range(300.0, 420.0)})
		arrived.append(nm)
	stats["pilgrims"] += n
	if big:
		_note("pilgrims")
		_rec("[b]Pilgrims[/b] toil up the thousand steps: %s. They carry incense, rice cakes and worries." % ", ".join(arrived))
	else:
		_note("pilgrims_small")
		_rec("A lone pilgrim, %s, climbs up to the Mountain Gate leaning on a stick." % arrived[0])


func _pilgrims_minute(mod: float) -> void:
	for pg in pilgrims.duplicate():
		var u = pg["unit"]
		if not is_instance_valid(u) or u.state == "gone":
			pilgrims.erase(pg)
			continue
		match pg["state"]:
			"climbing":
				if u.state == "holding":
					pg["state"] = "praying"
					_offer(pg)
			"praying", "waiting":
				if sim.total_minutes >= float(pg["left_at"]) or mod >= 1140.0:
					pg["state"] = "going"
					var thanks: bool = pg.get("helped", false)
					_send_home(u, "Thank you, thank you!" if thanks else "Amituofo.")


func _offer(pg: Dictionary) -> void:
	var u = pg["unit"]
	var silver := rng.randi_range(1, 4) + (2 if sim.season.favour > 0.6 else 0)
	offerings += silver
	sim.season.add_favour(0.015, "")
	u.say(_pick(["Please, Buddha, a little help.", "I light three sticks. Is very expensive.", "Amituofo. Also, please make rain."]))
	_rec("%s kneels before %s, lights incense and drops %d silver into the offering box." % [u.label(), sim.focus["name"], silver], false)
	var pet: String = pg["petition"]
	if pet == "":
		return
	stats["petitions"] += 1
	var p: Dictionary = PETITIONS[pet]
	var who = _petition_helper(String(p["who"]))
	_rec("%s has a petition for the temple: \"%s\"" % [u.label(), p["text"]])
	if who == null:
		_rec("Nobody is free to help %s. They wait on the steps, then go home." % u.short_name())
		return
	pg["state"] = "waiting"
	var walk := Vector2i(-1, -1)
	if pet == "exorcise":
		walk = _gate()
	_task(who, u, float(p["mins"]), "Going to hear %s's petition" % u.short_name(), String(p["act"]), _petition_done.bind(pg, pet), walk)
	_rec("The Prior sends %s to help %s." % [sim.link(who), u.short_name()], false)


func _petition_helper(kind: String):
	var best = null
	var best_s := -1.0
	for d in sim.cast:
		if not _free(d) or d.role == "cook":
			continue
		var s := 0.0
		match kind:
			"healer":
				s = (0.5 if String(d.hall).begins_with("Hall of Healing") else 0.0) + d.tv("kindness") * 0.4 + float(d.skills.get("scripture", 0.0)) * 0.3
			"incense":
				s = (1.0 if d.role == "incense" else 0.0) + d.tv("piety") * 0.5
			"brave":
				s = d.tv("courage") * 0.5 + d.fighting * 0.4 + d.tv("curiosity") * 0.2 - (0.5 if d.role == "prior" else 0.0)
			"pious":
				s = d.tv("piety") * 0.7 + (0.3 if d.role == "prior" else 0.0)
			"scholar":
				s = float(d.skills.get("scripture", 0.0)) * 0.7 + d.tv("kindness") * 0.2
		s += rng.randf_range(0.0, 0.15)
		if s > best_s:
			best_s = s
			best = d
	return best


func _petition_done(d, pg: Dictionary, pet: String) -> void:
	var u = pg["unit"]
	pg["helped"] = true
	pg["left_at"] = minf(float(pg["left_at"]), sim.total_minutes + 30.0)
	var good := false
	match pet:
		"heal":
			good = sim.roll(d, 0.45 + 0.35 * d.tv("kindness") + 0.2 * float(d.skills.get("scripture", 0.0)))
			if good:
				_rec("%s brews willow bark and honey for the pilgrim's child. By evening the fever breaks. %s weeps and bows nine times." % [sim.link(d), u.short_name()])
			else:
				_rec("%s does what they can for the feverish child. %s carries the child home, still hot. Everyone is quiet." % [sim.link(d), u.short_name()])
		"bless":
			good = true
			offerings += 2
			_rec("%s chants over the red string and ties it in a lucky knot. %s leaves two more silver, very happy." % [sim.link(d), u.short_name()])
		"exorcise":
			good = sim.roll(d, 0.5 + 0.3 * d.tv("courage"))
			var what: String = _pick(["a goat with a cough", "the miller's nephew, eating millet", "a sad weasel", "a real hungry ghost, which is fed and sent on"])
			if good:
				_rec("%s comes back up the mountain at dusk. The granary ghost was %s. The village sends a basket of pears." % [sim.link(d), what])
			else:
				_rec("%s comes back muddy and spooked. Whatever is in the granary is still there, and now it knows their name." % sim.link(d))
				d.mood -= 0.15
		"rain":
			good = sim.roll(d, 0.35 + 0.4 * d.tv("piety"))
			if good:
				_rec("%s and the pilgrims pray for rain. A cloud looks interested." % sim.link(d))
			else:
				_rec("%s prays for rain for a long time. The sky stays the colour of a tin bowl." % sim.link(d))
		"letter":
			good = true
			_rec("%s reads the magistrate's letter aloud. It is about taxes. %s's face falls, but they thank %s anyway." % [sim.link(d), u.short_name(), d.short_name()])
	if good:
		d.fame += 0.15
		d.merit += 2.0
		d.mood += 0.15
		d.add_memory("Helped a pilgrim, %s, with their petition." % u.short_name(), 0.7)
		sim.season.add_favour(0.03, "a petition answered")
		if pet == "heal" or pet == "exorcise":
			sim.season.add_moment("%s answered %s's petition." % [d.short_name(), u.short_name()], 0.5, "kindness", [d.id])
	else:
		d.add_memory("Could not help the pilgrim %s." % u.short_name(), 0.6)


# ---------------------------------------------------------------- trouble from outside

func _trouble_arrives() -> void:
	var kinds: Array = TROUBLES.duplicate()
	if sim.get("outdoors") == null or sim.outdoors.get("medicine") == null:
		kinds.erase("cough")
	var kind: String = _pick(kinds)
	stats["troubles"] += 1
	_note("petitioner_trouble")
	var gate := _gate()
	match kind:
		"pickpocket":
			var u = _spawn("pilgrim", _pick(["Smiling Pilgrim Cao", "Humble Pilgrim Wu", "Pious Pilgrim Jia"]), gate, _near(_yard()), Color(0.5, 0.45, 0.35), Color(0.3, 0.3, 0.3), 0.35)
			trouble = {"kind": kind, "unit": u, "stolen": [], "until": sim.total_minutes + 240.0, "next": sim.total_minutes + 30.0}
			_rec("A very pious pilgrim, %s, arrives and wanders around the courtyard admiring everything, especially pockets." % u.label())
			sim.log_event("[color=#ff8080](secret)[/color] %s is a pickpocket." % u.label(), false)
		"cough":
			var u = _spawn("petitioner", "Coughing Traveller", gate, _near(_yard()), Color(0.45, 0.42, 0.4), Color(0.4, 0.4, 0.4), 0.1)
			trouble = {"kind": kind, "unit": u, "until": sim.total_minutes + 180.0}
			u.say("*cough* *cough* Water, please...")
			_rec("A traveller collapses on the top step, coughing. %s asks only for water and a place to rest." % u.label())
			var helper = _petition_helper("healer")
			if helper != null:
				_task(helper, u, 30.0, "Helping the coughing traveller", "Nursing the coughing traveller", _nursed)
		"bride":
			var u = _spawn("petitioner", "Runaway Bride Xu", gate, _near(_yard()), Color(0.8, 0.15, 0.15), Color(0.95, 0.8, 0.3), 0.2)
			trouble = {"kind": kind, "unit": u, "stage": "plea", "until": sim.total_minutes + 1440.0, "decided": false}
			u.say("Please! Hide me!")
			_rec("[b]A young woman in a red wedding dress runs through the Mountain Gate[/b] and throws herself down before the Hall. \"My father is sell me to a man of sixty. Please, sanctuary!\"")
			_pin("SANCTUARY?", "the gatekeeper", "Bride is in courtyard. Her family is maybe come. Please do not marry anybody.")
		"debt":
			var outers: Array = sim.cast.filter(func(x): return _free(x) and x.role == "outer")
			if outers.is_empty():
				trouble = {}
				return
			var victim = _pick(outers)
			var u = _spawn("thug", "Debt Collector Fat Zhou", gate, _near(_yard()), Color(0.3, 0.25, 0.2), Color(0.6, 0.1, 0.1), 0.55)
			var owed := rng.randi_range(8, 15)
			trouble = {"kind": kind, "unit": u, "victim": victim, "owed": owed, "raised": 0, "until": sim.total_minutes + 300.0, "donors": [], "next": sim.total_minutes + 30.0}
			u.say("Where is %s?!" % victim.short_name())
			_rec("[b]%s[/b] stomps through the gate with a ledger: %s's family owes %d silver, and he will take it out of %s if he has to." % [u.label(), sim.link(victim), owed, victim.short_name()])
			victim.mood -= 0.25
			victim.add_memory("A debt collector came for my family's debt, in front of everyone.", 0.9)
			victim.face -= 0.15


func _trouble_minute(mod: float) -> void:
	var u = trouble["unit"]
	if not is_instance_valid(u):
		trouble = {}
		return
	match trouble["kind"]:
		"pickpocket":
			if u.state == "gone":
				trouble = {}
				return
			if u.state == "fleeing":
				return
			if sim.total_minutes >= float(trouble["next"]):
				trouble["next"] = sim.total_minutes + rng.randf_range(20.0, 45.0)
				_pickpocket_try(u)
			if sim.total_minutes >= float(trouble["until"]):
				_send_home(u, "Blessings on all your pockets.")
				if not trouble["stolen"].is_empty():
					_rec("The pious pilgrim leaves. That evening %d disciples find their purses lighter." % trouble["stolen"].size())
		"cough":
			if sim.total_minutes >= float(trouble["until"]) and u.state != "fleeing" and u.state != "gone":
				_send_home(u, "*cough* Thank you...")
			if u.state == "gone":
				trouble = {}
		"bride":
			_bride_minute(u, mod)
		"debt":
			_debt_minute(u)


func _pickpocket_try(u) -> void:
	var near: Array = sim.cast.filter(func(x): return _free(x) and not x.asleep and _dist(x.tile, u.tile) <= 6 and x.coins > 0)
	if near.is_empty():
		return
	var mark = _pick(near)
	var take: int = mini(mark.coins, rng.randi_range(1, 3))
	# Someone sharp-eyed might catch the hand in the sleeve.
	for o in sim.cast:
		if o != mark and _free(o) and _dist(o.tile, u.tile) <= 5 and rng.randf() < 0.12 + 0.3 * o.tv("curiosity"):
			o.fame += 0.15
			o.add_memory("Caught a pickpocket dressed as a pilgrim.", 0.8)
			_rec("[b]%s grabs the pious pilgrim's wrist![/b] Out of the sleeve fall %s's coins, two hairpins and a lot of other people's things." % [sim.link(o), mark.short_name()])
			sim.season.add_moment("%s caught a pickpocket disguised as a pilgrim." % o.short_name(), 0.5, "justice", [o.id])
			for v in trouble["stolen"]:
				v[0].coins += int(v[1])
			trouble["stolen"] = []
			_send_home(u, "It was the wind!")
			return
	mark.coins -= take
	trouble["stolen"].append([mark, take])
	sim.log_event("[color=#ff8080](secret)[/color] %s lifts %d coin(s) from %s's sleeve." % [u.label(), take, mark.label()], false)


func _nursed(d) -> void:
	d.add_memory("Nursed a coughing traveller on the steps.", 0.6)
	d.merit += 1.5
	_rec("%s gives the traveller water and a blanket. The traveller sleeps, then goes on their way, still coughing." % sim.link(d))
	var med = sim.outdoors.get("medicine")
	if med != null and med.has_method("catch") and rng.randf() < 0.55:
		med.catch(d, "cold" if rng.randf() < 0.7 else "fever", "after nursing a coughing traveller")
	if trouble.get("kind", "") == "cough":
		trouble["until"] = minf(float(trouble["until"]), sim.total_minutes + 20.0)


func _bride_minute(u, mod: float) -> void:
	match trouble["stage"]:
		"plea":
			if trouble["decided"]:
				return
			var p = _prior()
			if p == null:
				return
			trouble["decided"] = true
			var shelter: float = p.tv("kindness") * 0.6 + p.tv("courage") * 0.3 - p.tv("pride") * 0.1 + rng.randf_range(-0.15, 0.25)
			if shelter > 0.4:
				trouble["stage"] = "sheltered"
				trouble["family_at"] = sim.total_minutes + rng.randf_range(600.0, 900.0)
				_rec("%s raises a hand: \"The gate of the temple is closed to no one who asks for refuge.\" The bride is given the woodshed loft and a bowl of rice." % sim.link(p))
				p.add_memory("Gave sanctuary to a runaway bride.", 0.8)
				u.target = _near(sim.map.INCENSE_SPOT + Vector2i(3, 3))
				u.state = "advancing"
			else:
				trouble["stage"] = "sent"
				_rec("%s shakes their head: \"This is a family matter. The temple cannot.\" The bride walks back down the steps, not crying, which is worse." % sim.link(p))
				for o in sim.cast:
					if o != p and o.tv("kindness") > 0.7 and not o.get("gone"):
						o.add_grudge(p, 0.15, "sent the bride back")
				_send_home(u)
		"sheltered":
			if sim.total_minutes >= float(trouble.get("family_at", 0.0)) and mod > 420.0 and mod < 1140.0:
				trouble["stage"] = "family"
				var men: Array = []
				for i in 3:
					var t = _spawn("thug", ["Brother Xu the Elder", "Hired Fist Dong", "Hired Fist Ba"][i], _gate() + Vector2i(i - 1, 0), _near(_gate() + Vector2i(i - 1, -4)), Color(0.25, 0.22, 0.2), Color(0.6, 0.1, 0.1), rng.randf_range(0.4, 0.6))
					t.style = {"name": "Village Cudgel", "move": "cudgel swing", "verb": "swings a cudgel at", "dmg": "bruise"}
					t.signature = {"name": "Dowry Collector", "verb": "brings the Dowry Collector down on", "dmg": "bruise", "power": 1.6}
					men.append(t)
				trouble["men"] = men
				trouble["won"] = 0
				trouble["lost"] = 0
				_rec("[b]The bride's family has come.[/b] %s and two hired fists stand inside the gate: \"Give her back, or we take her.\"" % men[0].label())
				men[0].say("Give us the girl!")
				var champs := _best_fighters(2)
				if champs.is_empty():
					_bride_taken(u)
					return
				for i in champs.size():
					_bout(champs[i], men[i], "rough", _bride_bout_end)
				trouble["fights"] = champs.size()
		"family":
			if int(trouble["won"]) + int(trouble["lost"]) >= int(trouble["fights"]):
				trouble["stage"] = "done"
				if int(trouble["won"]) >= int(trouble["lost"]):
					_rec("[b]The bride's family is driven back down the mountain.[/b] She ties a broom to her back and joins the morning sweep. \"I am very good at sweep. Better than marry.\"")
					sim.season.add_moment("The temple protected a runaway bride from her family's hired fists.", 0.75, "justice", [])
					sim.season.add_favour(0.04, "sanctuary kept")
					for t in trouble["men"]:
						_send_home(t, "This is not over!")
				else:
					_bride_taken(u)
					for t in trouble["men"]:
						_send_home(t)
				trouble["until"] = sim.total_minutes + 60.0
		"done", "sent":
			if u.state == "gone" or sim.total_minutes >= float(trouble["until"]):
				trouble = {}


func _bride_bout_end(d, t, won: bool) -> void:
	if won:
		trouble["won"] = int(trouble["won"]) + 1
		d.fame += 0.3
		d.face += 0.2
		d.add_memory("Drove off the bride's family's hired fists.", 0.9)
		_rec("%s knocks %s flat on the flagstones." % [sim.link(d), t.label()])
	else:
		trouble["lost"] = int(trouble["lost"]) + 1
		d.add_memory("Was beaten by a hired fist at the gate.", 0.8)
		_rec("%s goes down under %s's cudgel." % [sim.link(d), t.label()])


func _bride_taken(u) -> void:
	_rec("The hired fists drag the bride back through the gate. Her red sleeve catches on the door and tears. Someone keeps the scrap.")
	sim.season.add_moment("The temple could not keep the runaway bride.", 0.65, "shame", [])
	sim.season.add_favour(-0.03, "sanctuary broken")
	_send_home(u)


func _debt_minute(u) -> void:
	if u.state == "gone":
		trouble = {}
		return
	if u.state == "fleeing":
		return
	var victim = trouble["victim"]
	# Kind friends chip in their own coins, one by one.
	if sim.total_minutes >= float(trouble["next"]):
		trouble["next"] = sim.total_minutes + rng.randf_range(15.0, 35.0)
		var givers: Array = sim.cast.filter(func(x): return _free(x) and x != victim and x.coins > 0 and not trouble["donors"].has(x))
		givers.sort_custom(func(a, b): return a.tv("kindness") + float(a.rel_to(victim.id).get("affection", 0.0)) > b.tv("kindness") + float(b.rel_to(victim.id).get("affection", 0.0)))
		if not givers.is_empty():
			var g = givers[0]
			var will: float = g.tv("kindness") * 0.6 + float(g.rel_to(victim.id).get("affection", 0.0)) - g.tv("greed") * 0.5
			trouble["donors"].append(g)
			if will > 0.2:
				var amt: int = mini(g.coins, rng.randi_range(1, 3))
				g.coins -= amt
				trouble["raised"] = int(trouble["raised"]) + amt
				victim.add_affection(g, 0.3, "helped with my family's debt")
				_rec("%s drops %d coin(s) into the debt collector's palm for %s. (%d of %d)" % [sim.link(g), amt, victim.short_name(), trouble["raised"], trouble["owed"]])
	if int(trouble["raised"]) + victim.coins >= int(trouble["owed"]) - 3 and int(trouble["raised"]) > 0:
		victim.coins = maxi(0, victim.coins - maxi(0, int(trouble["owed"]) - int(trouble["raised"])))
		_rec("[b]The debt is paid[/b], mostly in coppers and one button. %s counts it twice and stomps off. %s cannot look anyone in the eye, in a good way." % [u.label(), sim.link(victim)])
		victim.mood += 0.3
		victim.add_memory("My temple brothers and sisters paid my family's debt.", 1.0)
		sim.season.add_moment("The temple paid %s's family debt, coin by coin." % victim.short_name(), 0.65, "kindness", [victim.id])
		_send_home(u, "Hmph. Paid.")
		return
	if sim.total_minutes >= float(trouble["until"]):
		var p = _prior()
		if p != null and p.tv("pride") + p.tv("courage") > 0.9:
			_rec("%s escorts %s to the gate: \"Debts of the world stay in the world.\" The collector spits and goes." % [sim.link(p), u.label()])
		else:
			_rec("%s gives up at sunset, swearing to come back next Season with more men." % u.label())
			victim.mood -= 0.2
		_send_home(u)


# ---------------------------------------------------------------- reporting

func describe() -> String:
	return "Visitors this Season: %d sect(s), %d pilgrim(s), %d petition(s), %d trouble(s), %d disciple(s) poached. Offering box: %d silver." % [
		stats["sects"], stats["pilgrims"], stats["petitions"], stats["troubles"], stats["poached"], offerings]
