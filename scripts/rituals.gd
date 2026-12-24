extends Node2D
## Temple rituals, festivals and the scheduled-event calendar.
##   systems-map.md §25  the calendar, the notice board, who attends, hosts who remember, disruption
##   systems-map.md §30a divination sticks: a daily poem that secretly hints at today's real events
##   systems-map.md §30b the morning drum, bell and wooden fish (a rhythm chore)
##   systems-map.md §30c the Hearth Spirit's report, which judges Divine Favour
##   systems-map.md §30d Ghost Month
##   pantheon.md §5      Divine Favour
##
## Everything lives here so other systems only need a few hooks:
##   main.gd     → setup(), new_day(), step(), adjust_fortune(), describe_person(), status_line()
##   disciple.gd → candidates_for() and make_plan() for goal keys that start with "rite:"
## Public API for other systems:
##   schedule(), postpone(), cancel(), disrupt(), on_death(), hearth_note(), change_favour(),
##   ghost_chance(), is_ghost_month(), favour_word()

const Why = preload("res://scripts/why/why.gd")
const TempleMap = preload("res://scripts/temple_map.gd")

## Season length in days. Nothing else defines it yet; the calendar is laid out on it.
var SEASON_DAYS := 7   # set from the Season in setup()
const PERIODS := ["Rat", "Ox", "Tiger", "Rabbit", "Dragon", "Snake", "Horse", "Goat", "Monkey", "Rooster", "Dog", "Pig"]

var DRUM_SPOT := Vector2i(17, 11)    # the ringer stands here; drum drawn beside, bell across the steps
var BELL_SPOT := Vector2i(27, 11)
var STICKS_SPOT := Vector2i(24, 3)   # the bamboo cup of fortune sticks, by the altar
var TALISMAN_SPOT := Vector2i(18, 3) # red lacquer box of yellow fu talismans, the other side of the altar

# ---------------------------------------------------------------- talismans (fu 符)
## Yellow paper strips painted in cinnabar. Sealing a beast burns them up; the box by the altar
## holds the temple's stock, Elders carry one in their sleeve, and anyone can try to paint more.
## They are real items (scripts/items/gear.gd): in the box, in someone's sleeve, or anywhere else.
const TALISMANS_AT_START := 5
var talisman_box: int:                # how many are in the red box right now
	get:
		return sim.gear.count_in(_box(), "talisman") if sim != null and sim.get("gear") != null else 0
const SEAL_ROUNDS_PER_TALISMAN := 6
var GATE_ALTAR := Vector2i(20, 27)   # Ghost Month offerings for the hungry ones, inside the gate
var OPERA_CENTER := Vector2i(21, 21)
var GHOST_SEAT_ROW := 23             # front row of the ghost opera, left empty for the dead
var LANTERN_FROM := Vector2i(29, 17)
var LANTERN_TO := Vector2i(21, 28)

## Event types that the Prior posts and announces at prayer.
const OFFICIAL := ["festival", "lecture", "ceremony", "funeral", "hearth", "ghost"]
## Event types that are about one person, who notices who came.
const PERSONAL := ["birthday", "ceremony", "funeral"]

const RATINGS := [
	{"name": "Great Fortune", "nudge": 0.04},
	{"name": "Middle Fortune", "nudge": 0.025},
	{"name": "Small Fortune", "nudge": 0.01},
	{"name": "Even Fortune", "nudge": 0.0},
	{"name": "Small Misfortune", "nudge": -0.01},
	{"name": "Misfortune", "nudge": -0.025},
	{"name": "Great Misfortune", "nudge": -0.04},
]

const ROOM_DIR := {"buddha_hall": "north", "west_dorm": "west", "east_dorm": "east",
	"refectory": "south-west", "woodshed": "south-east", "courtyard": "middle"}

## Fortune-poem templates by what they secretly hint at. {dir} {hour} {item} {meal}.
const POEMS := {
	"theft": ["When crane is fly from the {dir}, keep your {item} near the heart.",
		"Empty room is open mouth. From the {dir}, your {item} look very tasty.",
		"Fox of the {dir} is count your treasures while you are away. Count them first."],
	"beast": ["At hour of the {hour}, something hungry climb the stair. Stand behind the brave.",
		"Many scales is come to the gate when the {hour} is wake. Do not be first to say hello."],
	"duel_self": ["Two tigers on one mountain at hour of the Monkey. One tiger is you.",
		"Your fist will meet another fist before supper. Breathe from the belly."],
	"duel_friend": ["A friend stand in the ring when the Monkey laugh. Go and shout loud."],
	"own_rite": ["Lamp is lit for you at hour of the {hour}. Who come, remember. Who not come, remember also.",
		"Today many feet walk toward you. Count them, but do not count out loud."],
	"grudge": ["A smiling face at the {meal} hide a sour plum.",
		"Somebody is chew your name like old gristle. Be kind, or be careful."],
	"rite_today": ["When the {hour} bell ring in the {dir}, many feet go one way. Follow them.",
		"At hour of the {hour}, the {dir} is full of voices. A quiet ear hear the most."],
	"ghost": ["Do not sit in a seat that nobody is sit in.",
		"Tonight the cold ones is hungry. Share your rice, keep your shadow."],
	"hearth": ["Kitchen has an eye above the stove. Sweet words cost honey, bitter words cost more."],
	"favour_high": ["Heaven smile on this roof. Even the crows is polite today."],
	"favour_low": ["Roof tile crack, bird fall, incense go out. Somebody upstairs is not happy."],
	"none": ["Rice in the bowl is better than rice in the dream.", "The turtle is late, but the turtle arrive.",
		"Plum blossom do not ask permission. Neither should you.", "Mountain is not move. Maybe you move.",
		"Wind from nowhere, tea go cold. Drink tea first."],
}
const HINT_VALENCE := {"theft": -2, "beast": -2, "duel_self": 0, "duel_friend": 0, "own_rite": 2, "grudge": -1,
	"rite_today": 1, "ghost": -1, "hearth": 0, "favour_high": 2, "favour_low": -2, "none": 0}

const LECTURE_TOPICS := ["Why the Mind Is Like a Muddy Pond", "The Three Poisons, and Also Laziness",
	"How to Sweep Without Sweeping", "The Seventh Precept (and Why Bun-Stealing Counts)",
	"Breathing: You Are All Doing It Wrong", "The Founder and the Talking Turnip",
	"Patience, Explained Slowly", "Humility, and Why I Am So Good At It"]
const GIFTS := ["a carved figure", "a peach", "a paper flower", "a jar of pickles", "a little wooden fish", "a hand-copied sutra"]

const LINES := {
	"drum_perfect": ["(drum is sing)", "Boom... boom... BONG. Perfect."],
	"drum_bad": ["Aiya, wrong beat!", "Hand is still asleep!"],
	"cower": ["Stick say misfortune. Blanket say safe.", "I stay here today. Floor is dangerous."],
	"redraw": ["Again. That one did not count.", "Cup was not shake properly."],
	"redraw_angry": ["Twice?! Heaven is see that!", "Aiya, shaking the god like a piggy bank."],
	"great_fortune": ["Great Fortune! Today I am a dragon.", "Ha! Heaven know my name."],
	"whistle": ["(whistles nervously)", "(walks very fast past the dark corner)", "Not looking. Not looking."],
	"mock": ["Ghosts? I eat ghosts for breakfast.", "Boo! Ha. Nobody is there, see?"],
	"came": ["You came to my {what}! I will not forget.", "You came! Here, sit, sit."],
	"stay_in": ["Sun is go down. I go in.", "Ghosts is out. I am in."],
}

var sim
var map
var rng: RandomNumberGenerator

var calendar: Array = []        # every scheduled rite this Season; today's are also in sim.events_today
var next_event_id := 0
var _favour_local := 10.0
## Divine Favour, -100..100 (pantheon.md §5). There is one meter for the whole temple: it lives on
## the Season (0..1, where 0 is "the god turns away" and ends the Season). This is the same meter on a
## -100..100 scale, so rites, festivals and offerings all move the number that can end the Season.
var favour: float:
	get:
		var se = sim.get("season") if sim != null else null
		if se != null:
			return float(se.favour) * 200.0 - 100.0
		return _favour_local
	set(v):
		v = clampf(v, -100.0, 100.0)
		var se = sim.get("season") if sim != null else null
		if se != null:
			se.favour = (v + 100.0) / 200.0
		else:
			_favour_local = v
var ledger: Array = []          # the Hearth Spirit's notes: {day, text, w}
var chronicle: Array = []       # attendance at big events (for the Chronicle, systems-map.md §1)
var faults := {}                # disciple id -> fault marks
var rumours: Array = []         # {text, culprit, accused, days_left}
var ghost_start := 0
var ghost_end := -1
var birthdays := {}             # disciple id -> day of the Season (may fall outside it)
var drum_practice := {}         # disciple id -> how many times they've struck the morning drum
var neglect := 0                # nights of Ghost Month with no offerings
var god_turned_away := false
var report_scheme := {"bribe": -1, "sabotage": -1, "method": ""}

# ---- today
var ringer = null
const BELL_BACKUP_TIME := 278.0
const BELL_TIME := 300.0
const BELL_LATEST := 318.0
var drum_result := ""           # "", perfect, steady, shaky, disaster, silent
var morning_focus := 0.0
var sticks := {}                # disciple id -> {num, rating, poem, hint, why, redrawn}
var wants_sticks := {}
var wary := {}                  # id -> true: heeded a theft warning and stays near their chest
var cowering := {}              # id -> total_minutes until which they hide in bed
var offering_keeper = null
var offerings_made := false
var stay_in := {}               # id -> true (too superstitious to go out after dark tonight)
var cursed := {}                # id -> last day an offended ghost follows them
var _fired := {}
var _think := 0.0
var _redraw := 0.0


# ================================================================ setup

## The hand-made map's fixed spots, moved onto this temple's layout.
func _relocate() -> void:
	var anchor: Vector2i = map.BOARD_FRONT
	GATE_ALTAR = _walkable_near(map.GATE_INSIDE + Vector2i(0, -1))
	OPERA_CENTER = _walkable_near(map.DUEL_SPOT_A)
	GHOST_SEAT_ROW = OPERA_CENTER.y + 2
	LANTERN_FROM = _walkable_near(map.WELL_SIDE)
	LANTERN_TO = _walkable_near(map.GATE_INSIDE)
	STICKS_SPOT = _walkable_near(map.PRIOR_SPOT + Vector2i(3, 0))
	TALISMAN_SPOT = _walkable_near(map.PRIOR_SPOT + Vector2i(-3, 0))
	DRUM_SPOT = _walkable_near(anchor + Vector2i(-4, -3))
	BELL_SPOT = _walkable_near(anchor + Vector2i(6, -3))


func setup(s) -> void:
	sim = s
	map = s.map
	rng = s.rng
	favour = 10.0 + rng.randf_range(-6.0, 6.0)
	ghost_start = rng.randi_range(2, maxi(2, sim.season.length_days - 5))
	ghost_end = ghost_start + 4
	SEASON_DAYS = sim.season.length_days
	_relocate()
	if sim.get("gear") != null:
		var box: Dictionary = sim.gear.add_container(TALISMAN_SPOT, "talisman_box")
		for i in TALISMANS_AT_START:
			box["items"].append(sim.gear.make("talisman"))
		for d in sim.cast:
			if d.role in ["elder", "prior"]:
				sim.gear.receive(d, sim.gear.make("talisman"))
	var hall: String = "buddha_hall"
	var prior = _prior()
	var pid: int = prior.id if prior != null else -1
	# The Season's calendar (systems-map.md §25c: festivals come from the calendar).
	schedule("festival", "Founder's Day", 2, 1110, 1200, "courtyard", map.BURNER, pid)
	schedule("festival", "Feast of the %s" % sim.focus["short"], maxi(2, SEASON_DAYS - 2), 840, 920, hall, map.PRIOR_SPOT, pid)
	schedule("festival", "Lantern Festival", maxi(3, SEASON_DAYS - 3), 1110, 1210, "courtyard", map.BURNER, pid)
	schedule("ghost", "Opening of the Ghost Gates", ghost_start, 1110, 1160, "courtyard", GATE_ALTAR, pid, -1, {"rite": "open"})
	schedule("ghost", "River Lanterns for the Dead", ghost_start + 1, 1170, 1250, "courtyard", LANTERN_FROM, pid, -1, {"rite": "lanterns"})
	schedule("ghost", "Ghost Opera", ghost_start + 2, 1110, 1200, "courtyard", OPERA_CENTER, pid, -1, {"rite": "opera"})
	schedule("ghost", "Closing of the Ghost Gates", ghost_end, 1110, 1150, "courtyard", GATE_ALTAR, pid, -1, {"rite": "close"})
	schedule("hearth", "The Hearth Spirit's Report", SEASON_DAYS - 1, 1140, 1200, "refectory", map.COOK_SPOT, pid)
	# Ordination: the most devoted outer disciple has their head shaved (systems-map.md §25b).
	var best = null
	for d in sim.cast:
		if d.role == "outer" and (best == null or d.tv("piety") + d.tv("diligence") > best.tv("piety") + best.tv("diligence")):
			best = d
	if false and best != null:   # ordination comes from progression.gd
		schedule("ceremony", "Head-shaving of %s" % best.full_title(), rng.randi_range(9, 12), 960, 1010, hall, map.PRIOR_SPOT, best.id, best.id)
	# Birthdays: generated from each person's data. Most fall outside this Season.
	for d in sim.cast:
		birthdays[d.id] = rng.randi_range(1, SEASON_DAYS * 3)
	var any := false
	for d in sim.cast:
		var bd: int = birthdays[d.id]
		if bd >= 2 and bd <= SEASON_DAYS:
			any = true
	if not any:
		var lucky = sim.cast[rng.randi_range(3, sim.cast.size() - 1)]
		birthdays[lucky.id] = rng.randi_range(4, SEASON_DAYS - 2)
	for d in sim.cast:
		var bd: int = birthdays[d.id]
		if bd >= 2 and bd <= SEASON_DAYS:
			var public: bool = d.tv("sociability") > 0.45
			schedule("birthday", "%s's birthday" % d.short_name(), bd, 1110, 1170, "refectory", map.REFECTORY_ENTRY, d.id, d.id, {"public": public})


## Adds an event to the calendar, shifting it to a later day if the slot is taken.
func schedule(type: String, ev_name: String, day: int, start: int, end: int, room: String, center: Vector2i,
		host_id: int, subject_id: int = -1, extra: Dictionary = {}) -> Dictionary:
	next_event_id += 1
	var official: bool = type in OFFICIAL
	var ev := {"id": "rite%d" % next_event_id, "kind": "rite", "type": type, "name": ev_name,
		"day": day, "start": start, "end": end, "main_end": start + int(float(end - start) * 0.55),
		"room": room, "center": center, "host": host_id, "subject": subject_id,
		"subject_name": "", "official": official, "public": true, "status": "scheduled",
		"post_day": maxi(1, day - (1 if type in ["lecture", "birthday"] else 2)),
		"notice": null, "notice_version": 1 << 30, "invited": false, "stage": "",
		"knows": {}, "decided": {}, "plans": {}, "reasons": {}, "attendees": {}, "left": {}, "spots": {},
		"postponed": 0, "_social": 0.0}
	ev.merge(extra, true)
	if subject_id >= 0 and sim.by_id.has(subject_id):
		ev["subject_name"] = sim.by_id[subject_id].full_title()
	if not ev.has("rite"):
		ev["rite"] = type
	ev["day"] = _free_day(ev, day)
	for id in [host_id, subject_id]:
		if id >= 0:
			ev["knows"][id] = true
	calendar.append(ev)
	if sim.day_started == sim.day() and ev["day"] == sim.day():
		sim.events_today.append(ev)
	return ev


func _free_day(ev: Dictionary, from_day: int) -> int:
	var d := from_day
	for _i in 30:
		var clash := false
		for o in calendar:
			if o != ev and o["status"] == "scheduled" and o["day"] == d and o["start"] < ev["end"] + 20 and ev["start"] < o["end"] + 20:
				clash = true
		if not clash:
			return d
		d += 1
	return d


# ================================================================ daily

## Called by main after everyone's daily plans reset and today's duels are added.
func new_day() -> void:
	var today: int = sim.day()
	sticks.clear()
	wants_sticks.clear()
	wary.clear()
	cowering.clear()
	stay_in.clear()
	drum_result = ""
	morning_focus = 0.0
	offerings_made = false
	# Take down notices for rites that are over.
	sim.notices = sim.notices.filter(func(n): return not (n.get("kind", "") == "rite" and _notice_stale(n, today)))
	# Lectures: the Prior decides to teach every few days (systems-map.md §25c).
	var prior = _prior()
	if false and prior != null and today % 4 == 1:   # lectures come from progression.gd
		var topic: String = LECTURE_TOPICS[rng.randi_range(0, LECTURE_TOPICS.size() - 1)]
		schedule("lecture", "Lecture: \"%s\"" % topic, today + 1, 840, 900, "buddha_hall", map.PRIOR_SPOT, prior.id, -1, {"topic": topic})
	for ev in calendar:
		if ev["day"] == today and ev["status"] == "scheduled" and not sim.events_today.has(ev):
			ev["stage"] = ""
			sim.events_today.append(ev)
	for d in sim.cast:
		if birthdays.get(d.id, -1) == today:
			d.age += 1
	_tally_hearth()
	_spread_rumours()
	# The morning drum (§30b): one disciple on the rota strikes it before dawn.
	var pool: Array
	if sim.elder_duties_enabled:
		pool = sim.elders.elders.filter(func(d): return sim.elders.available(d))
	else:
		pool = sim.cast.filter(func(d): return (d.role == "outer" or d.role == "incense") and not d.is_down())
	ringer = null
	if not pool.is_empty():
		ringer = pool[(today * 5 + 3) % pool.size()]
		if sim.roll(ringer, 0.55 + 0.45 * ringer.tv("diligence")):
			ringer.wake_minute = 268.0
			sim.log_event("%s is on the drum rota and sets their mind to wake before the bell." % sim.link(ringer), false)
		else:
			sim.log_event("%s is on the drum rota, and is going to sleep right through it." % sim.link(ringer), false)
	for elder in pool:
		if sim.elder_duties_enabled and elder != ringer and elder.get("controlled") != true:
			elder.wake_minute = minf(elder.wake_minute, BELL_BACKUP_TIME)
	# Fortune sticks (§30a): who fancies a draw today.
	for d in sim.cast:
		var chance: float = 0.15 + 0.45 * d.tv("piety") + 0.2 * d.tv("curiosity") + (0.15 if is_ghost_month() else 0.0)
		if rng.randf() < chance:
			wants_sticks[d.id] = true
	# Ghost Month (§30d).
	offering_keeper = null
	if is_ghost_month():
		for d in sim.cast:
			if d.role == "incense" and not d.is_down():
				offering_keeper = d
		if offering_keeper == null:
			for d in sim.cast:
				if not d.is_down() and (offering_keeper == null or d.tv("piety") > offering_keeper.tv("piety")):
					offering_keeper = d
		for d in sim.cast:
			if _superstitious(d) and rng.randf() < 0.8:
				stay_in[d.id] = true
		if today == ghost_start:
			sim.log_event("[b]Ghost Month begins.[/b] The gates of the underworld stand open until Day %d." % ghost_end, true)
	elif today == ghost_end + 1:
		sim.log_event("Ghost Month is over. Everyone whistles again.", true)


func _notice_stale(n: Dictionary, today: int) -> bool:
	for ev in calendar:
		if ev["id"] == n.get("event", ""):
			return ev["status"] != "scheduled" and ev["day"] < today
	return false


## Called every simulated minute (or less) by main.
func step(m: float) -> void:
	if sim == null:
		return
	var mod: float = sim.minute_of_day()
	var today: int = sim.day()
	_think += m
	if _think >= 5.0:
		_think = 0.0
		_post_notices(mod, today)
		_spread_knowledge(mod, today)
	for ev in sim.events_today.duplicate():
		if ev.get("kind", "") == "rite" and ev["day"] == today and ev["status"] == "scheduled":
			_run_event(ev, mod)
	_drum_and_fish(mod)
	_favour_daily(mod)
	_ghost_month(mod)


func _once(key: String) -> bool:
	var k := "%d:%s" % [sim.day(), key]
	if _fired.has(k):
		return false
	_fired[k] = true
	return true


# ================================================================ the notice board (§25b)

func _post_notices(mod: float, today: int) -> void:
	if mod < 300.0:
		return
	for ev in calendar:
		if ev["status"] != "scheduled" or ev["day"] < today or ev["post_day"] > today:
			continue
		if ev["public"]:
			if ev["notice"] == null and (sim.daily_posted or mod >= 330.0):
				_post(ev)
		elif not ev["invited"] and mod >= 600.0:
			_invite_privately(ev)


func _post(ev: Dictionary) -> void:
	var by: String = "the Prior"
	if not ev["official"] and sim.by_id.has(ev["host"]):
		by = sim.by_id[ev["host"]].full_title()
	var n := {"kind": "rite", "title": _notice_title(ev), "by": by, "text": _notice_text(ev), "event": ev["id"]}
	sim.notices.append(n)
	sim.notices_version += 1
	ev["notice"] = n
	ev["notice_version"] = sim.notices_version
	if ev["official"]:
		sim.log_event("A new notice on the board: [b]%s[/b] (%s)." % [ev["name"], _when(ev)], true)
	else:
		sim.log_event("%s pins an invitation on the board: [b]%s[/b] (%s)." % [sim.link(sim.by_id[ev["host"]]), ev["name"], _when(ev)], true)


## A word-of-mouth gathering: never posted, only friends are told (§25c private gathering).
func _invite_privately(ev: Dictionary) -> void:
	ev["invited"] = true
	var host = sim.by_id.get(ev["host"])
	if host == null:
		return
	var rows: Array = []
	for o in sim.cast:
		if o != host:
			rows.append([float(host.rel_to(o.id)["affection"]), o])
	rows.sort_custom(func(a, b): return a[0] > b[0])
	var names: Array = []
	for i in mini(4, rows.size()):
		if rows[i][0] > 0.08 or i < 2:
			ev["knows"][rows[i][1].id] = true
			names.append(sim.link(rows[i][1]))
	if not names.is_empty():
		sim.log_event("%s quietly invites %s to %s (word of mouth only)." % [sim.link(host), ", ".join(PackedStringArray(names)), ev["name"]], false)


func _notice_title(ev: Dictionary) -> String:
	match ev["type"]:
		"birthday":
			return "INVITATION"
		"funeral":
			return "WITH HEAVY HEART"
		"ghost":
			return "GHOST MONTH"
	return "NOTICE"


func _notice_text(ev: Dictionary) -> String:
	var when := "%s, Hour of the %s (%s), %s" % [_day_word(ev["day"]), _hour(ev["start"]), sim.fmt_time(ev["start"]), _place(ev)]
	var host_name := ""
	if sim.by_id.has(ev["host"]):
		host_name = sim.by_id[ev["host"]].full_title()
	match ev["type"]:
		"festival":
			if ev["name"] == "Founder's Day":
				return "NOTICE. Founder's Day! %s. Lanterns, sweet buns, story of First Abbot (long version). All are invite. Please not to eat the offerings, they are for Founder." % when
			if ev["name"] == "Lantern Festival":
				return "NOTICE. Lantern Festival! %s. Paper lantern and riddles. Who guess most riddles win a bun. Who set robe on fire, lose a bun." % when
			return "NOTICE. %s. %s. Chant, bow, chant again. Bring clean robe and quiet stomach." % [ev["name"], when]
		"lecture":
			return "NOTICE. %s will be speak on \"%s\". %s. Questions is welcome. Snoring is not." % [host_name, ev.get("topic", "the Way"), when]
		"ceremony":
			return "NOTICE. Disciple %s will be shave the head and become true monk. %s. All are invite to witness. Please not to be late, the razor is wait for nobody." % [ev["subject_name"], when]
		"birthday":
			var age: int = sim.by_id[ev["host"]].age + (0 if ev["day"] <= sim.day() else 1)
			return "%s is turn %d! Longevity noodles %s. Come eat, say nice things. Gift is not necessary. (Gift is little bit necessary.)" % [host_name, age, when]
		"funeral":
			return "Funeral rites for %s. %s. Wear plain robe. Speak soft." % [ev["subject_name"], when]
		"hearth":
			return "NOTICE. The Hearth Spirit is go up to report on us to %s. Burning of the paper image %s. Everybody be good until then. Especially in kitchen." % [sim.focus["name"], when]
		"ghost":
			match ev["rite"]:
				"open":
					return "NOTICE. Gates of the underworld is open from Day %d to Day %d. Please feed the hungry ones at the Mountain Gate. No whistling after dark. No swimming. No sitting in empty seat. Opening rite %s." % [ghost_start, ghost_end, when]
				"lanterns":
					return "River lanterns for the dead, %s. Light one for who you miss. Do not light one for who you do not miss, they will come anyway." % when
				"opera":
					return "Ghost Opera, %s. Front row is reserve for guests. You know which guests. DO NOT SIT." % when
				_:
					return "Gates is close %s. Last offerings. Say goodbye politely, then do not look back." % when
	return "NOTICE. %s, %s." % [ev["name"], when]


func _place(ev: Dictionary) -> String:
	if ev["rite"] in ["open", "close"]:
		return "by the Mountain Gate"
	if ev["rite"] == "lanterns":
		return "by the well"
	if ev["rite"] == "opera":
		return "in the Training Yard"
	return "in the " + map.room_name(ev["room"])


func _when(ev: Dictionary) -> String:
	return "%s at %s" % [_day_word(ev["day"]), sim.fmt_time(ev["start"])]


func _day_word(day: int) -> String:
	if day == sim.day():
		return "today"
	if day == sim.day() + 1:
		return "tomorrow"
	return "Day %d" % day


static func _hour(m: float) -> String:
	var h := int(fmod(m, 1440.0) / 60.0)
	return PERIODS[int((h + 1) / 2) % 12]


# ================================================================ who knows, who goes (§25d)

func _spread_knowledge(mod: float, today: int) -> void:
	for ev in calendar:
		if ev["status"] != "scheduled" or ev["day"] < today:
			continue
		for d in sim.cast:
			if ev["knows"].has(d.id):
				continue
			if d.notices_read >= int(ev["notice_version"]):
				ev["knows"][d.id] = true
			elif ev["official"] and ev["day"] == today and mod >= 360.0:
				ev["knows"][d.id] = true   # announced at morning prayer
		# Word of mouth: once a day, people tell their friends.
		if mod >= 760.0 and _once("tell:" + ev["id"]):
			for d in sim.cast:
				if not ev["knows"].has(d.id):
					continue
				for o in sim.cast:
					if o != d and not ev["knows"].has(o.id) and float(d.rel_to(o.id)["affection"]) > 0.2 and rng.randf() < 0.5:
						ev["knows"][o.id] = true
		# People make up their minds a couple of hours ahead, when needs and mood are about right.
		if ev["day"] != today or mod < maxf(380.0, float(ev["start"]) - 120.0) or mod > float(ev["start"]) - 10.0:
			continue
		for d in sim.cast:
			if ev["knows"].has(d.id) and not ev["decided"].has(d.id):
				_decide(d, ev)


## Scores whether one person goes, using needs, duty, relationships and personality.
func _decide(d, ev: Dictionary) -> void:
	ev["decided"][d.id] = true
	var t: String = ev["type"]
	var go := false
	var why := ""
	var duty := false
	if d.is_down():
		why = "hurt"
	elif d.id == ev["host"] or d.id == ev["subject"]:
		go = true
		why = "hosting" if d.id == ev["host"] and ev["official"] else "it is theirs"
	elif d.role == "prior" and ev["official"]:
		go = true
		duty = true
		why = "duty"
	elif d.role == "incense" and t in ["ceremony", "funeral", "hearth", "ghost"]:
		go = true
		duty = true
		why = "duty"
	elif d.role == "cook" and t == "hearth":
		go = true
		duty = true
		why = "the stove is theirs"
	elif d.role == "cook" and _clashes_with_cooking(ev):
		why = "the stove"
	else:
		var base := {"festival": 0.6, "ghost": 0.4, "lecture": 0.25, "ceremony": 0.4, "birthday": 0.1,
			"funeral": 0.5, "hearth": 0.5}
		var score: float = float(base.get(t, 0.3))
		var soc: float = d.tv("sociability")
		score += 0.35 * soc - 0.15
		if soc < 0.2:
			score -= 0.2
			why = "a loner"
		if t != "birthday":
			score += 0.3 * d.tv("piety") * (0.5 if t == "festival" else 1.0)
		if t == "lecture":
			score += 0.25 * d.tv("curiosity") + 0.15 * d.tv("diligence")
		var host = sim.by_id.get(ev["host"])
		if host != null and host != d and not (host.role == "prior" and t != "birthday"):
			var r: Dictionary = d.rel_to(host.id)
			score += float(r["affection"]) * 0.9
			if float(r["affection"]) >= 0.3:
				score += 0.35
				why = "a friend"
			if float(r["grudge"]) > 0.35 and d.tv("pride") > 0.6 and t == "ceremony":
				score += 0.25
				why = "to watch them fail"
			else:
				score -= float(r["grudge"]) * 0.6
		if d.energy < 0.25:
			score -= 0.3
			why = "too tired"
		if d.hunger > 0.8:
			score -= 0.2
			why = "too hungry"
		if d.mood < -0.4:
			score -= 0.25
			why = "too sad"
		if wary.has(d.id):
			score -= 0.5
			why = "guarding their chest (the sticks warned them)"
		if is_ghost_month() and ev["start"] >= 1100 and t != "ghost" and _superstitious(d):
			score -= 0.4
			why = "afraid of the dark in Ghost Month"
		if t == "ghost" and ev["rite"] == "opera" and _sceptic(d):
			score += 0.2
			why = "to laugh at the ghost seats"
		# A schemer stays behind on purpose: everyone else will be away (§25d competing goals).
		if not d.scheme.is_empty() and d.scheme.get("stage", "") == "waiting":
			var target = sim.by_id.get(d.scheme["target"])
			if target != null and (ev["plans"].has(target.id) or target.id == ev["host"]):
				score -= 0.6
				why = "the dormitories will be empty"
		go = score + rng.randf_range(-0.15, 0.15) > 0.5
		if go and why in ["too tired", "too hungry", "too sad", "a loner", "afraid of the dark in Ghost Month",
				"guarding their chest (the sticks warned them)", "the dormitories will be empty"]:
			why = "goes anyway"
		elif go and why == "":
			why = "likes a gathering" if soc > 0.6 else "goes along"
		elif not go and why == "":
			why = "can't be bothered"
	ev["reasons"][d.id] = why
	if not go:
		if duty:
			ev["reasons"][d.id] = "excused"
		return
	# Clockwork arrival: punctual people come early, lazy ones late, some run in at the last second.
	var early: float = lerpf(-8.0, 25.0, d.tv("diligence")) + rng.randf_range(-4.0, 4.0)
	if rng.randf() < 0.1:
		early = rng.randf_range(-1.0, 1.0)
	if d.id == ev["host"] or d.id == ev["subject"]:
		early = 35.0
	elif d.role == "prior" and ev["official"]:
		early = 25.0
	ev["plans"][d.id] = float(ev["start"]) - early


func _clashes_with_cooking(ev: Dictionary) -> bool:
	for e in sim.events_today:
		if e.get("kind", "") == "meal" and float(ev["start"]) < float(e["end"]) and float(e["start"]) - 45.0 < float(ev["end"]):
			return true
	return false


func _superstitious(d) -> bool:
	return (d.tv("piety") > 0.65 or d.tv("courage") < 0.3) and not _sceptic(d)


func _sceptic(d) -> bool:
	return d.tv("courage") > 0.7 and d.tv("piety") < 0.3


# ================================================================ goals for disciple.gd

## Extra goals this person could pursue now. Keys start with "rite:".
func candidates_for(d, m: float, night: bool) -> Array:
	var c: Array = []
	if sim == null or d.is_down():
		return c
	var last_call := BELL_LATEST - 1.0 if sim.elder_duties_enabled else BELL_TIME
	if d == ringer and drum_result == "" and m >= d.wake_minute and m >= 266.0 and m < last_call:
		c.append({"key": "rite:drum", "score": 1.19 if sim.elder_duties_enabled else 1.02})
	if float(cowering.get(d.id, -1.0)) > sim.total_minutes:
		c.append({"key": "rite:cower", "score": 0.99})
	if night:
		return c
	var today: int = sim.day()
	for ev in sim.events_today:
		if ev.get("kind", "") != "rite" or ev["day"] != today or ev["status"] != "scheduled":
			continue
		if not ev["plans"].has(d.id) or ev["left"].has(d.id):
			continue
		var leave_at: float = float(ev["plans"][d.id]) - _travel(d, ev["center"])
		if m >= leave_at and m < float(ev["end"]) - 2.0:
			var mine: bool = d.id == ev["host"] or d.id == ev["subject"]
			c.append({"key": "rite:ev:" + ev["id"], "score": 0.99 if mine else 0.96})
	if wants_sticks.has(d.id) and not sticks.has(d.id) and m >= 365.0 and m < 1000.0:
		c.append({"key": "rite:sticks", "score": 0.45 + 0.3 * d.tv("piety")})
	if d == offering_keeper and not offerings_made and m >= 990.0 and m < 1230.0:
		c.append({"key": "rite:offering", "score": 0.55 + 0.45 * d.tv("diligence")})
	if stay_in.has(d.id) and m >= 1140.0:
		c.append({"key": "rite:stay_in", "score": 0.93})
	return c


func make_plan(d, key: String) -> Array:
	if key.begins_with("ev:"):
		var ev: Dictionary = _event(key.substr(3))
		if ev.is_empty() or ev["status"] != "scheduled":
			return []
		return [{"walk": _spot(ev, d), "text": "Walking to %s" % ev["name"]}, {"call": _arrive.bind(d, ev)}]
	match key:
		"drum":
			return [{"walk": DRUM_SPOT, "text": "Hurrying to the drum in the dark"},
				{"act": "drum", "until": BELL_TIME, "text": "Waiting at the morning drum and bell", "done": _drum_done.bind(d)}]
		"cower":
			var until: float = fmod(float(cowering.get(d.id, sim.total_minutes)), 1440.0)
			return [{"walk": d.bed_tile, "text": "Going back to bed (bad fortune)"},
				{"act": "nap", "until": until, "text": "Hiding under the blanket from a bad fortune stick"}]
		"sticks":
			return [{"walk": STICKS_SPOT, "text": "Going to draw a fortune stick"},
				{"act": "shake", "mins": 4.0, "text": "Shaking the bamboo cup of fortune sticks", "done": _draw_stick.bind(d)}]
		"offering":
			return [{"walk": map.INCENSE_SPOT, "text": "Fetching rice and paper money for the ghosts"},
				{"act": "offer", "mins": 3.0, "text": "Setting out offerings in the hall"},
				{"walk": GATE_ALTAR, "text": "Carrying offerings to the Mountain Gate"},
				{"act": "offer", "mins": 6.0, "text": "Feeding the hungry ghosts at the gate", "done": _offered.bind(d)}]
		"stay_in":
			return [{"walk": d.bed_tile, "text": "Hurrying indoors before dark"},
				{"act": "sit", "until": 1260.0, "text": "Staying in. The ghosts are out."}]
	return []


func _travel(d, to: Vector2i) -> float:
	var dist := absi(to.x - d.tile.x) + absi(to.y - d.tile.y)
	return float(dist) / (3.0 * (0.8 + 0.4 * d.tv("diligence"))) * 1.5 + 2.0


func _event(id: String) -> Dictionary:
	for ev in calendar:
		if ev["id"] == id:
			return ev
	return {}


## A standing spot for this event: the host up front, early arrivals get the front rows.
func _spot(ev: Dictionary, d) -> Vector2i:
	if ev["spots"].has(d.id):
		return ev["spots"][d.id]
	var taken := {}
	for v in ev["spots"].values():
		taken[v] = true
	var center: Vector2i = ev["center"]
	var spot := Vector2i(-1, -1)
	if d.id == ev["host"] or (d.role == "prior" and ev["official"]):
		spot = _walkable_near(center, taken)
	else:
		var options: Array = []
		match ev["room"]:
			"buddha_hall":
				options = map.cushions.duplicate()
			"refectory":
				options = map.seats.duplicate()
			_:
				for y in range(center.y - 5, center.y + 6):
					for x in range(center.x - 6, center.x + 7):
						var t := Vector2i(x, y)
						var dist := absi(x - center.x) + absi(y - center.y)
						if dist >= 2 and dist <= 6 and map.walkable(t) and map.room_at(t) == "courtyard":
							if ev["rite"] == "opera" and y >= GHOST_SEAT_ROW:
								continue
							options.append(t)
		options.sort_custom(func(a, b): return absi(a.x - center.x) + absi(a.y - center.y) < absi(b.x - center.x) + absi(b.y - center.y))
		for t in options:
			if not taken.has(t) and map.walkable(t):
				spot = t
				break
		if spot.x < 0:
			spot = _walkable_near(center, taken)
	ev["spots"][d.id] = spot
	return spot


func _walkable_near(t: Vector2i, taken: Dictionary = {}) -> Vector2i:
	if map.walkable(t) and not taken.has(t):
		return t
	for r in range(1, 6):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				var c := t + Vector2i(dx, dy)
				if absi(dx) + absi(dy) == r and map.walkable(c) and not taken.has(c):
					return c
	return map.BOARD_FRONT


func _arrive(d, ev: Dictionary) -> Array:
	if ev["status"] != "scheduled" or ev["day"] != sim.day():
		return []
	var m: float = sim.minute_of_day()
	if not ev["attendees"].has(d.id):
		ev["attendees"][d.id] = m
		if m > float(ev["start"]) + 4.0 and d.id != ev["host"]:
			d.face -= 0.03
			sim.log_event("%s slips in late to %s, still tying their sash." % [sim.link(d), ev["name"]], true)
	return [{"act": "attend", "until": float(ev["end"]), "text": _attend_text(ev, d), "done": _left.bind(d, ev)}]


func _left(d, ev: Dictionary) -> void:
	ev["left"][d.id] = true


func _attend_text(ev: Dictionary, d) -> String:
	if d.id == ev["host"] and ev["type"] == "birthday":
		return "Celebrating their birthday"
	if d.id == ev["subject"] and ev["type"] == "ceremony":
		return "Kneeling for the razor"
	if d.id == ev["host"] and ev["type"] == "lecture":
		return "Giving a lecture"
	match ev["type"]:
		"lecture":
			return "Listening to the lecture (mostly)"
		"birthday":
			return "Eating longevity noodles at %s" % ev["name"]
		"funeral":
			return "Mourning at the funeral"
		"hearth":
			return "Watching the Hearth Spirit's image burn"
	return "At %s" % ev["name"]


# ================================================================ running an event (§25d stages)

func _present(ev: Dictionary) -> Array:
	var key: String = "rite:ev:" + ev["id"]
	var out: Array = []
	for d in sim.cast:
		if d.goal_key == key and d.activity == "attend":
			out.append(d)
	return out


func _run_event(ev: Dictionary, mod: float) -> void:
	# Interruptions (§25f): a beast in the temple, or the host hurt.
	if mod >= float(ev["start"]) - 30.0 and mod < float(ev["end"]):
		if sim.combat.beast_active():
			postpone(ev, "a beast is in the temple")
			return
		var host = sim.by_id.get(ev["host"])
		if host != null and host.is_down() and ev["type"] != "funeral":
			postpone(ev, "%s is hurt" % host.short_name())
			return
	if ev["stage"] == "" and mod >= float(ev["start"]) - 25.0:
		ev["stage"] = "gathering"
		_announce_gathering(ev)
	if ev["stage"] == "gathering" and mod >= float(ev["start"]):
		ev["stage"] = "main"
		_begin_main(ev)
	if ev["stage"] == "main" and mod >= float(ev["main_end"]):
		ev["stage"] = "milling"
		_end_main(ev)
	if ev["stage"] == "milling" and mod >= float(ev["end"]):
		ev["stage"] = "done"
		_finish(ev)
		return
	if ev["stage"] == "gathering" or ev["stage"] == "milling":
		ev["_social"] = float(ev["_social"]) + 1.0
		if float(ev["_social"]) >= 6.0:
			ev["_social"] = 0.0
			_socialise(ev)


func _announce_gathering(ev: Dictionary) -> void:
	var going: Array = []
	var skipping: Array = []
	for id in ev["reasons"].keys():
		var d = sim.by_id[id]
		if ev["plans"].has(id):
			going.append("%s (%s)" % [d.short_name(), ev["reasons"][id]])
		else:
			skipping.append("%s (%s)" % [d.short_name(), ev["reasons"][id]])
	sim.log_event("Who goes to %s: %s. Staying away: %s." % [ev["name"], ", ".join(PackedStringArray(going)) if not going.is_empty() else "nobody",
		", ".join(PackedStringArray(skipping)) if not skipping.is_empty() else "nobody"], false)
	if ev["plans"].size() >= 3:
		sim.log_event("People drift in from all over the temple for %s, %s." % [ev["name"], _place(ev)], true)


## Small talk while waiting and afterwards (§25e: gatherings are where relationships happen).
func _socialise(ev: Dictionary) -> void:
	var here := _present(ev)
	if here.size() < 2:
		return
	var a = here[rng.randi_range(0, here.size() - 1)]
	var b = here[rng.randi_range(0, here.size() - 1)]
	if a == b or float(a.rel_to(b.id)["grudge"]) > 0.4:
		return
	var amount: float = 0.025 + 0.04 * (a.tv("sociability") + b.tv("sociability")) * 0.5
	a.add_affection(b, amount, "we spent a festival together")
	b.add_affection(a, amount, "we spent a festival together")
	sim.share_gossip(a, b)
	sim.share_gossip(b, a)
	if rng.randf() < 0.25:
		a.bark("chat")


func _begin_main(ev: Dictionary) -> void:
	var here := _present(ev)
	var n := here.size()
	var host = sim.by_id.get(ev["host"])
	match ev["type"]:
		"festival":
			sim.log_event("[b]%s begins![/b] %d people gather; lanterns are lit and buns go round." % [ev["name"], n], true)
			for d in here:
				d.mood = minf(1.0, d.mood + 0.15)
			change_favour(1.5 + 0.15 * n, "")
			hearth_note("%s is keep properly, %d people come" % [ev["name"], n], 1.0 + 0.1 * n)
		"lecture":
			if host != null:
				host.say("Today: %s." % ev.get("topic", "the Way"))
			sim.log_event("%s begins the lecture \"%s\" before %d listeners." % [sim.link(host) if host != null else "The Prior", ev.get("topic", ""), n - 1], true)
		"ceremony":
			var subj = sim.by_id.get(ev["subject"])
			if subj != null:
				subj.rank = "Ordained monk"
				subj.face += 0.2
				subj.mood = minf(1.0, subj.mood + 0.4)
				subj.add_memory("My head was shaved. I am a true monk now.", 0.95)
				sim.log_event("[b]The razor falls.[/b] %s kneels and rises a true monk, before %d witnesses." % [sim.link(subj), n - 1], true)
			change_favour(2.0, "")
			hearth_note("A disciple become true monk", 1.5)
		"birthday":
			var guests: String = "One guest slurps" if n - 1 == 1 else ("%d guests slurp" % (n - 1) if n > 2 else "Nobody else is here yet to slurp")
			sim.log_event("Longevity noodles for %s! %s loudly for luck." % [sim.link(host) if host != null else ev["name"], guests], true)
			if host != null:
				host.mood = minf(1.0, host.mood + 0.05 * float(n - 1))
		"funeral":
			sim.log_event("Funeral rites for %s. Incense, a long chant, and %d bowed heads." % [ev["subject_name"], n], true)
			for d in here:
				d.mood = maxf(-1.0, d.mood - 0.15)
			change_favour(1.0, "")
		"hearth":
			_hearth_report(ev, here)
		"ghost":
			_ghost_rite(ev, here)


func _end_main(ev: Dictionary) -> void:
	var here := _present(ev)
	if ev["type"] == "lecture" and not here.is_empty():
		var host = sim.by_id.get(ev["host"])
		var best = null
		for d in here:
			if d == host:
				continue
			if d.energy < 0.3 and rng.randf() < 0.6:
				d.face -= 0.05
				sim.log_event("%s nods off during the lecture and snores. Everyone hears." % sim.link(d), true)
			elif d.tv("curiosity") > 0.5 and (best == null or rng.randf() < 0.5):
				best = d
		# Catch an Elder's eye at a lecture (§25e).
		if best != null and host != null:
			Why.shift(best, host, "respect", float(best.rel_to(host.id)["respect"]) + 0.1, "hosted a fine occasion")
			host.add_affection(best, 0.08, "did well at my occasion")
			best.face += 0.05
			best.add_memory("Asked a good question at the lecture. The Elder nodded.", 0.5)
			sim.log_event("%s asks a sharp question. %s strokes their beard and looks pleased." % [sim.link(best), sim.link(host)], true)


func _finish(ev: Dictionary) -> void:
	ev["status"] = "done"
	var host = sim.by_id.get(ev["host"])
	var came: Array = []
	for id in ev["attendees"].keys():
		if id != ev["host"] and sim.by_id.has(id):
			came.append(sim.by_id[id])
	var personal: bool = ev["type"] in PERSONAL and ev["type"] != "funeral"
	var what: String = "birthday" if ev["type"] == "birthday" else ("shaving" if ev["type"] == "ceremony" else ev["name"])
	if host != null and ev["type"] != "funeral":
		var friends_came: Array = []
		for a in came:
			var friend: bool = float(host.rel_to(a.id)["affection"]) >= 0.3
			var amount: float = (0.1 if personal else 0.02) + (0.1 if friend and personal else 0.0)
			host.add_affection(a, amount, "came to my occasion")
			a.mood = minf(1.0, a.mood + 0.05)
			if personal and friend:
				friends_came.append(a.short_name())
				a.add_memory("Went to %s's %s." % [host.short_name(), what], 0.4)
			# Bringing a gift adds more (§25e).
			if personal and a.tv("kindness") > 0.55 and float(a.rel_to(host.id)["affection"]) > 0.15 and rng.randf() < 0.6:
				var gift: String = GIFTS[rng.randi_range(0, GIFTS.size() - 1)]
				host.add_affection(a, 0.08, "brought me a gift")
				sim.log_event("%s gives %s %s." % [sim.link(a), sim.link(host), gift], true)
		if personal:
			if not friends_came.is_empty():
				host.say(Lines_pick("came", {"what": what}, rng))
				host.add_memory("You came to my %s! I will not forget: %s." % [what, ", ".join(PackedStringArray(friends_came))], 0.7)
			elif came.is_empty():
				host.mood = maxf(-1.0, host.mood - 0.3)
				host.add_memory("Nobody came to my %s." % what, 0.8)
				sim.log_event("Nobody comes to %s. %s eats the noodles alone." % [ev["name"], sim.link(host)], true)
			# Not attending is noticed too, especially by close friends.
			for o in sim.cast:
				if o == host or ev["attendees"].has(o.id):
					continue
				if float(host.rel_to(o.id)["affection"]) < 0.3:
					continue
				var why: String = ev["reasons"].get(o.id, "never heard")
				if o.is_down() or why in ["hurt", "the stove", "excused"]:
					continue
				host.add_grudge(o, 0.05 + 0.08 * host.tv("pride"), "did not come to my %s" % what)
	if ev["official"] and ev["type"] != "lecture":
		var names: Array = []
		for a in came:
			names.append(a.short_name())
		chronicle.append({"day": ev["day"], "event": ev["name"], "attended": names})
	sim.log_event("%s is over. %d came." % [ev["name"], came.size() + (1 if host != null and ev["attendees"].has(host.id) else 0)], true)


static func Lines_pick(kind: String, subs: Dictionary, r: RandomNumberGenerator) -> String:
	var opts: Array = LINES.get(kind, ["..."])
	var line: String = opts[r.randi_range(0, opts.size() - 1)]
	for k in subs.keys():
		line = line.replace("{" + str(k) + "}", str(subs[k]))
	return line


func _line(kind: String) -> String:
	var opts: Array = LINES.get(kind, ["..."])
	return opts[rng.randi_range(0, opts.size() - 1)]


# ================================================================ disruption (§25f)

## Moves an event to a later day and updates its notice. Others can call this too.
func postpone(ev: Dictionary, reason: String) -> void:
	if ev.is_empty() or ev["status"] != "scheduled":
		return
	ev["postponed"] = int(ev["postponed"]) + 1
	var last_day: int = ghost_end if ev["type"] == "ghost" else 9999
	if int(ev["postponed"]) >= 3 or ev["day"] + 1 > last_day:
		cancel(ev, reason)
		return
	_scatter(ev)
	ev["day"] = _free_day(ev, int(ev["day"]) + 1)
	for k in ["decided", "plans", "reasons", "attendees", "left", "spots"]:
		ev[k] = {}
	ev["stage"] = ""
	sim.events_today.erase(ev)
	var msg := "%s is delay. Because of %s. Sorry. New day: %s, %s." % [ev["name"], reason, _day_word(ev["day"]), sim.fmt_time(ev["start"])]
	_update_notice(ev, "DELAYED", msg)
	if ev["official"]:
		change_favour(-0.5, "")
	sim.log_event("[b]%s is postponed[/b] (%s). The board is updated: \"%s\"" % [ev["name"], reason, msg], true)


func cancel(ev: Dictionary, reason: String) -> void:
	if ev.is_empty() or ev["status"] != "scheduled":
		return
	_scatter(ev)
	ev["status"] = "cancelled"
	var msg := "%s is cancel. Because of %s. Sorry." % [ev["name"], reason]
	_update_notice(ev, "CANCELLED", msg)
	sim.log_event("[b]%s is cancelled[/b] (%s)." % [ev["name"], reason], true)


## Postpones every rite happening right now (fire, raid, tremor...).
func disrupt(reason: String) -> void:
	var mod: float = sim.minute_of_day()
	for ev in sim.events_today.duplicate():
		if ev.get("kind", "") == "rite" and ev["status"] == "scheduled" and ev["day"] == sim.day() \
				and mod >= float(ev["start"]) - 30.0 and mod < float(ev["end"]):
			postpone(ev, reason)


## Someone died: their own rites are cancelled forever and a funeral is posted (§25c, §25f).
func on_death(d) -> void:
	for ev in calendar:
		if ev["status"] == "scheduled" and (ev["host"] == d.id or ev["subject"] == d.id) and ev["type"] != "funeral":
			cancel(ev, "%s is gone" % d.short_name())
	var prior = _prior()
	var fun := schedule("funeral", "Funeral of %s" % d.full_title(), sim.day() + 2, 600, 660, "buddha_hall", map.PRIOR_SPOT,
		prior.id if prior != null and prior != d else -1)
	fun["subject_name"] = d.full_title()
	fun["subject"] = d.id
	for o in sim.cast:
		if o != d and float(o.rel_to(d.id)["affection"]) > 0.2:
			fun["knows"][o.id] = true


func _update_notice(ev: Dictionary, title: String, text: String) -> void:
	var n = ev["notice"]
	if n == null:
		return
	n["title"] = title
	n["text"] = text
	sim.notices_version += 1


func _scatter(ev: Dictionary) -> void:
	var key: String = "rite:ev:" + ev["id"]
	for d in sim.cast:
		if d.goal_key == key:
			d._abort()
			d.goal_key = ""
			d.goal_text = "Looking around"
			d.think_timer = 0.0


# ================================================================ divination sticks (§30a)

func _draw_stick(d) -> void:
	var first := _fortune_for(d)
	var res := first
	var idx: int = res["rating"]
	# Shaking again for a better result angers pious onlookers (and the god).
	if idx >= 4 and d.tv("pride") > 0.6 and d.tv("honesty") < 0.45 and rng.randf() < 0.6:
		d.say(_line("redraw"))
		var second := _fortune_for(d)
		second["rating"] = rng.randi_range(0, 6)
		second["redrawn"] = true
		res = second
		change_favour(-2.0, "")
		hearth_note("%s shake the fortune sticks twice to cheat Heaven" % d.short_name(), -1.5)
		sim.log_event("%s draws %s, scowls, and [b]shakes the cup again[/b] for a better stick." % [sim.link(d), RATINGS[idx]["name"]], true)
		for o in sim.cast:
			if o == d or o.asleep or o.tv("piety") < 0.55:
				continue
			if absi(o.tile.x - d.tile.x) + absi(o.tile.y - d.tile.y) <= 8:
				o.say(_line("redraw_angry"))
				o.add_grudge(d, 0.06, "shook the fortune sticks twice")
	sticks[d.id] = res
	var rating: Dictionary = RATINGS[res["rating"]]
	d.fortune += float(rating["nudge"])
	d.add_memory("Fortune stick %d: %s. \"%s\"" % [res["num"], rating["name"], res["poem"]], 0.4)
	sim.log_event("%s shakes the bamboo cup. Stick %d falls out: [b]%s[/b]. \"%s\"" % [sim.link(d), res["num"], rating["name"], res["poem"]], true)
	if res["why"] != "":
		sim.log_event("(The stick knows: %s)" % res["why"], false)
	var r: int = res["rating"]
	if r == 0:
		d.mood = minf(1.0, d.mood + 0.2)
		d.say(_line("great_fortune"))
	elif r >= 4:
		d.mood = maxf(-1.0, d.mood - 0.1)
		if d.tv("courage") < 0.35 and sim.minute_of_day() < 720.0:
			cowering[d.id] = sim.total_minutes + rng.randf_range(90.0, 180.0)
			d.say(_line("cower"))
			sim.log_event("%s reads the stick twice, turns pale, and goes straight back to bed." % sim.link(d), true)
	if res["hint"] == "theft" and d.tv("curiosity") > 0.55:
		wary[d.id] = true
		sim.log_event("%s takes the poem to heart and means to stay close to their chest today." % sim.link(d), false)
	# Decisions already made today can change.
	if wary.has(d.id):
		for ev in sim.events_today:
			if ev.get("kind", "") == "rite" and ev["decided"].has(d.id) and d.id != ev["host"]:
				ev["decided"].erase(d.id)
				ev["plans"].erase(d.id)


## Reads today's real and likely events and turns the most pressing one into a cryptic poem.
func _fortune_for(d) -> Dictionary:
	var hints: Array = []   # [kind, subs, why]
	var today: int = sim.day()
	var day_start: float = float(today - 1) * 1440.0
	for o in sim.cast:
		if o != d and not o.scheme.is_empty() and o.scheme.get("target", -1) == d.id and o.scheme.get("stage", "") == "waiting":
			var item := "bowl"
			var best_v := -1.0
			for it in d.items:
				if it["location"] == "chest" and float(it["value"]) > best_v:
					best_v = float(it["value"])
					item = String(it["name"]).replace("carved ", "").replace("lacquered ", "")
			hints.append(["theft", {"dir": ROOM_DIR.get(o.dorm, "east"), "item": item}, "%s plans to steal from them" % o.short_name()])
	if sim.beast_at >= day_start and sim.beast_at < day_start + 1440.0:
		hints.append(["beast", {"hour": _hour(fmod(sim.beast_at, 1440.0))}, "a beast comes to the gate at %s" % sim.fmt_time(fmod(sim.beast_at, 1440.0))])
	for ev in sim.events_today:
		if ev.get("kind", "") == "duel" and not ev.get("resolved", false):
			if ev["a"] == d.id or ev["b"] == d.id:
				hints.append(["duel_self", {}, "they fight a duel at 4 p.m."])
			elif float(d.rel_to(ev["a"])["affection"]) >= 0.3 or float(d.rel_to(ev["b"])["affection"]) >= 0.3:
				hints.append(["duel_friend", {}, "a friend fights a duel today"])
	for ev in sim.events_today:
		if ev.get("kind", "") == "rite" and ev["status"] == "scheduled" and ev["day"] == today:
			if ev["host"] == d.id or ev["subject"] == d.id:
				hints.append(["own_rite", {"hour": _hour(ev["start"])}, "%s is today" % ev["name"]])
	var worst := 0.0
	for o in sim.cast:
		if o != d:
			worst = maxf(worst, float(o.rel_to(d.id)["grudge"]))
	if worst > 0.45:
		hints.append(["grudge", {"meal": ["breakfast", "midday meal", "evening meal"][rng.randi_range(0, 2)]}, "someone holds a heavy grudge against them"])
	for ev in sim.events_today:
		if ev.get("kind", "") == "rite" and ev["status"] == "scheduled" and ev["day"] == today and ev["host"] != d.id:
			hints.append(["rite_today", {"hour": _hour(ev["start"]), "dir": ROOM_DIR.get(ev["room"], "middle")}, "%s is at %s" % [ev["name"], sim.fmt_time(ev["start"])]])
	if is_ghost_month():
		hints.append(["ghost", {}, "it is Ghost Month"])
	if today >= SEASON_DAYS - 3 and today <= SEASON_DAYS - 1:
		hints.append(["hearth", {}, "the Hearth Spirit reports soon"])
	if favour >= 50.0:
		hints.append(["favour_high", {}, "Divine Favour is high"])
	elif favour <= -20.0:
		hints.append(["favour_low", {}, "Divine Favour is low"])
	var pick: Array = ["none", {}, ""]
	if not hints.is_empty() and rng.randf() < 0.85:
		pick = hints[0]   # the list is in order of urgency; sometimes a lesser truth comes up instead
		if hints.size() > 1 and rng.randf() < 0.35:
			pick = hints[rng.randi_range(1, hints.size() - 1)]
	var kind: String = pick[0]
	var opts: Array = POEMS[kind]
	var poem: String = opts[rng.randi_range(0, opts.size() - 1)]
	var subs: Dictionary = pick[1]
	for k in subs.keys():
		poem = poem.replace("{" + str(k) + "}", str(subs[k]))
	var valence: int = HINT_VALENCE.get(kind, 0)
	if kind == "none":
		valence = rng.randi_range(-2, 2)
	var rating: int = clampi(3 - valence + rng.randi_range(-1, 1), 0, 6)
	return {"num": rng.randi_range(1, 100), "rating": rating, "poem": poem, "hint": kind, "why": pick[2], "redrawn": false}


# ================================================================ drum, bell and wooden fish (§30b)

func _drum_done(d) -> void:
	if drum_result != "":
		return
	if sim.elder_duties_enabled and (not sim.elders.is_elder(d) or not sim.elders.available(d) \
		or d.asleep or d.tile != DRUM_SPOT or sim.minute_of_day() < BELL_TIME):
		return
	var late: bool = sim.minute_of_day() > 301.0
	var skill: float = 0.3 + 0.3 * d.tv("diligence") + 0.1 * d.tv("piety") + 0.15 * d.energy \
		+ minf(0.15, 0.03 * float(drum_practice.get(d.id, 0))) + rng.randf_range(-0.25, 0.25) - (0.25 if late else 0.0)
	drum_practice[d.id] = int(drum_practice.get(d.id, 0)) + 1
	if skill > 0.8:
		drum_result = "perfect"
		morning_focus = 0.4
		change_favour(1.5, "")
		hearth_note("Morning drum is ring perfect by %s" % d.short_name(), 0.5)
		d.face += 0.05
		d.say(_line("drum_perfect"))
		sim.log_event("The morning drum and bell ring out clean and true under %s's hands. Even the crows keep time." % sim.link(d), true)
		for o in sim.cast:
			if not o.asleep:
				o.mood = minf(1.0, o.mood + 0.05)
	elif skill > 0.55:
		drum_result = "steady"
		morning_focus = 0.2
		change_favour(0.5, "")
		sim.log_event("%s beats the morning drum, steady as a heart, and rings the bell." % sim.link(d), true)
	elif skill > 0.35:
		drum_result = "shaky"
		d.face -= 0.05
		sim.log_event("%s strikes the morning drum. The rhythm wobbles like a drunk goose." % sim.link(d), true)
	else:
		drum_result = "disaster"
		morning_focus = -0.2
		d.face -= 0.2
		change_favour(-1.0, "")
		hearth_note("%s ring the morning drum very wrong" % d.short_name(), -0.5)
		d.say(_line("drum_bad"))
		sim.log_event("[b]BONG-ba-BOOM-bong.[/b] A wrong drumbeat at %s. The whole temple heard %s's mistake." % [sim.fmt_time(sim.minute_of_day()), sim.link(d)], true)
		for o in sim.cast:
			if o != d and not o.asleep and rng.randf() < 0.3:
				Why.shift(o, d, "respect", float(o.rel_to(d.id)["respect"]) - 0.05, "woke me with the drum")


func can_ring_morning_bell(d) -> bool:
	var now: float = sim.minute_of_day()
	if not sim.elder_duties_enabled:
		return drum_result == "" and now <= 330.0
	return sim.elders.is_elder(d) and sim.elders.available(d) and not d.asleep and d.tile == DRUM_SPOT \
		and drum_result == "" and now >= 266.0 and now < BELL_LATEST


func _cover_morning_bell() -> void:
	if ringer != null and sim.elders.available(ringer) and not ringer.asleep:
		if ringer.tile == DRUM_SPOT or (ringer.goal_key == "rite:drum" and not ringer.path.is_empty()):
			return
	var best = null
	var shortest := 1000000
	for elder in sim.elders.elders:
		if not sim.elders.available(elder) or elder.asleep or elder.get("controlled") == true:
			continue
		var path: Array = map.find_path(elder.tile, DRUM_SPOT)
		if (elder.tile == DRUM_SPOT or not path.is_empty()) and path.size() < shortest:
			shortest = path.size()
			best = elder
	if best != null and best != ringer:
		if ringer != null and ringer.asleep and not ringer.is_down():
			# Covering for them doesn't excuse sleeping through it (§30b).
			add_fault(ringer, "slept through the morning drum")
			ringer.face -= 0.15
		ringer = best
		ringer.think_timer = 0.0
		sim.log_event("%s takes over the morning bell duty." % sim.link(ringer), false)


func _drum_and_fish(mod: float) -> void:
	if sim.elder_duties_enabled and mod >= BELL_BACKUP_TIME and mod < BELL_LATEST and drum_result == "":
		_cover_morning_bell()
	var deadline := BELL_LATEST if sim.elder_duties_enabled else 302.0
	if mod >= deadline and drum_result == "" and _once("drum_silent"):
		drum_result = "silent"
		morning_focus = -0.1
		if ringer != null:
			add_fault(ringer, "slept through the morning drum")
			ringer.face -= 0.15
			hearth_note("No morning drum. %s is snoring" % ringer.short_name(), -1.0)
			sim.log_event("[b]No drum this morning.[/b] %s is still snoring. The Prior writes a fault mark." % sim.link(ringer), true)
		change_favour(-1.0, "")
	# The wooden fish keeps time for the chanting at morning prayer.
	if mod >= 316.0 and _once("fish"):
		var keeper = null
		for d in sim.cast:
			if d.role == "incense" and d.activity == "pray":
				keeper = d
		if keeper == null:
			for d in sim.cast:
				if d.activity == "pray" and (keeper == null or d.tv("piety") > keeper.tv("piety")):
					keeper = d
		if keeper != null:
			var q: float = keeper.tv("diligence") * 0.6 + keeper.energy * 0.4 + rng.randf_range(-0.2, 0.2)
			if q > 0.55:
				morning_focus += 0.1
				sim.log_event("%s keeps time on the wooden fish: tok, tok, tok. The chant flows like water." % sim.link(keeper), true)
			elif q < 0.3:
				morning_focus -= 0.05
				sim.log_event("%s loses the beat on the wooden fish. The chant tangles." % sim.link(keeper), true)
	# Sleeping through the drum earns a minor fault mark from the Discipline Hall.
	if mod >= 330.0 and _once("sleepers"):
		var marked: Array = []
		for d in sim.cast:
			if d.asleep and d.attending.get("prayer", false) and d.role != "prior" and d != ringer and rng.randf() < 0.5:
				add_fault(d, "slept through the drum and missed prayer")
				marked.append(sim.link(d))
		if not marked.is_empty():
			sim.log_event("The Prior walks the dormitories and marks a fault against %s for sleeping through the drum." % ", ".join(PackedStringArray(marked)), true)


func add_fault(d, why: String) -> void:
	faults[d.id] = int(faults.get(d.id, 0)) + 1
	d.add_memory("Fault mark: %s." % why, 0.5)


# ================================================================ Divine Favour (pantheon.md §5)

func change_favour(amount: float, why: String) -> void:
	favour = clampf(favour + amount, -100.0, 100.0)
	if why != "":
		sim.log_event("Divine Favour %+.1f (%s)." % [amount, why], false)


func favour_word() -> String:
	if favour >= 60.0:
		return "radiant"
	if favour >= 25.0:
		return "warm"
	if favour > -15.0:
		return "neutral"
	if favour > -50.0:
		return "cold"
	return "wrathful"


## Called by main.grant_fortune: the drum, Favour and ghosts all shape morning Fortune.
func adjust_fortune(d, f: float) -> float:
	var out: float = f * (1.0 + morning_focus)
	if favour >= 25.0:
		out += 0.02
	if favour >= 60.0:
		out += 0.02
	if favour <= -15.0:
		out *= 0.5        # prayer stops helping
	if favour <= -50.0 or god_turned_away:
		out = 0.0
	if int(cursed.get(d.id, -1)) >= sim.day():
		out -= 0.03
	return out


func _favour_daily(mod: float) -> void:
	if mod >= 365.0 and _once("prayer_favour"):
		var n := 0
		for d in sim.cast:
			if d.prayed_minutes >= 20.0:
				n += 2 if bool(d.get("ordained")) else 1   # an ordained monk's prayer weighs double
		var amt: float = 0.15 * float(n) - 0.6
		change_favour(amt, "")
		hearth_note("%d people pray at dawn" % n, amt)
	if mod < 420.0 or not _once("omens"):
		return
	if favour >= 50.0 and rng.randf() < 0.2:
		var today_start: float = float(sim.day() - 1) * 1440.0
		if sim.beast_at >= sim.total_minutes and sim.beast_at < today_start + 1440.0:
			sim.beast_at = -1.0
			sim.log_event("[b]A miracle?[/b] A crane circles the gate three times. Whatever was climbing the stair turns back.", true)
		else:
			for d in sim.cast:
				d.heal_some(0.2)
				d.mood = minf(1.0, d.mood + 0.1)
			sim.log_event("[b]A miracle?[/b] Sweet rain falls on the courtyard from a clear sky. Aches fade, hearts lift.", true)
	elif favour <= -60.0 and rng.randf() < 0.3:
		var worst = null
		for d in sim.cast:
			if worst == null or int(faults.get(d.id, 0)) > int(faults.get(worst.id, 0)):
				worst = d
		if worst != null:
			worst.take_hit("burn", 0.2)
			sim.log_event("[b]Divine punishment![/b] Lightning strikes the roof above %s. Everyone knows why." % sim.link(worst), true)
		if favour <= -90.0 and not god_turned_away:
			god_turned_away = true
			sim.log_event("[b]%s has turned away from this temple.[/b] The incense will not stay lit." % sim.focus["name"], true)
	elif favour <= -20.0 and rng.randf() < 0.4:
		var omens := ["A dead sparrow lies on the hall steps.", "A crack runs across the altar overnight.",
			"The incense burns crooked, then goes out.", "Three people dream of a crying statue."]
		sim.log_event("[b]Bad omen.[/b] %s" % omens[rng.randi_range(0, omens.size() - 1)], true)
		for d in sim.cast:
			d.mood = maxf(-1.0, d.mood - 0.05 - 0.05 * d.tv("piety"))


# ================================================================ the Hearth Spirit's report (§30c)

## Other systems can tell the Hearth Spirit something worth reporting.
func hearth_note(text: String, w: float) -> void:
	ledger.append({"day": sim.day(), "text": text, "w": w})


func _tally_hearth() -> void:
	for it in sim.items:
		var loc: String = it["location"]
		if loc.begins_with("hidden") and not it.get("_hearth_seen", false):
			it["_hearth_seen"] = true
			var owner = sim.by_id.get(it["owner"])
			hearth_note("Somebody take %s's %s and hide it in a log" % [owner.short_name() if owner != null else "someone", it["name"]], -3.0)
			change_favour(-1.0, "")
	for ev in sim.events_today:
		if ev.get("kind", "") == "duel" and ev.get("resolved", false) and not ev.get("_hearth_seen", false):
			ev["_hearth_seen"] = true
			hearth_note("Two disciples fight in the yard over a grudge", -0.5)
	if sim.day() == SEASON_DAYS - 2:
		_hearth_schemes()


## The night before the report, someone may try to sweeten or sour the Spirit.
func _hearth_schemes() -> void:
	var prior = _prior()
	var briber = null
	var bscore := 0.0
	var saboteur = null
	var sscore := 0.0
	for d in sim.cast:
		if d.role == "prior" or d.is_down():
			continue
		var b: float = 0.3 * float(faults.get(d.id, 0)) + 0.4 * d.tv("greed") + 0.4 * (1.0 - d.tv("honesty")) + (0.3 if not d.scheme.is_empty() else 0.0)
		if b > bscore:
			bscore = b
			briber = d
		var s: float = (float(d.rel_to(prior.id)["grudge"]) if prior != null else 0.0) * 1.5 + (0.4 if not d.scheme.is_empty() and d.tv("piety") < 0.35 else 0.0)
		if s > sscore:
			sscore = s
			saboteur = d
	if briber != null and bscore > 0.75 and rng.randf() < 0.75:
		var caught: bool = prior != null and rng.randf() < 0.2 + 0.4 * prior.tv("curiosity")
		if caught:
			briber.face -= 0.5
			add_fault(briber, "smeared honey on the Hearth Spirit's lips")
			add_fault(briber, "lied about it")
			change_favour(-3.0, "")
			hearth_note("%s try to bribe me with honey" % briber.short_name(), -3.0)
			briber.add_memory("Caught smearing honey on the Hearth Spirit. Disgrace.", 0.95)
			sim.log_event("[b]Disgrace![/b] %s catches %s in the kitchen at night, smearing honey on the Hearth Spirit's lips." % [sim.link(prior), sim.link(briber)], true)
			rumours.append({"text": "smeared honey on the Hearth Spirit", "culprit": briber.id, "accused": briber.id, "days_left": 3})
		else:
			report_scheme["bribe"] = briber.id
			sim.log_event("%s creeps into the kitchen at night and smears sweet malt on the Hearth Spirit's paper lips." % sim.link(briber), false)
			rumours.append({"text": "sweetened the Hearth Spirit's lips", "culprit": briber.id, "accused": -1, "days_left": 4})
	if saboteur != null and saboteur != briber and sscore > 0.5 and rng.randf() < 0.6:
		var methods := ["smears bitter gall on the Hearth Spirit's lips", "swaps the Hearth Spirit's image for a scowling one", "plans to kick out the fire at the wrong moment"]
		var mi := rng.randi_range(0, methods.size() - 1)
		report_scheme["sabotage"] = saboteur.id
		report_scheme["method"] = ["gall", "swap", "fire"][mi]
		sim.log_event("%s %s." % [sim.link(saboteur), methods[mi]], false)
		rumours.append({"text": "soured the Hearth Spirit's report", "culprit": saboteur.id, "accused": -1, "days_left": 4})


func _hearth_report(ev: Dictionary, here: Array) -> void:
	var god: String = sim.focus["name"]
	var score := 0.0
	var good: Array = []
	var bad: Array = []
	for e in ledger:
		score += float(e["w"])
		if float(e["w"]) > 0.0:
			good.append(e)
		elif float(e["w"]) < 0.0:
			bad.append(e)
	good.sort_custom(func(a, b): return float(a["w"]) > float(b["w"]))
	bad.sort_custom(func(a, b): return float(a["w"]) < float(b["w"]))
	score = clampf(score * 0.5, -20.0, 20.0)
	sim.log_event("[b]The Hearth Spirit's paper image is burned at the stove.[/b] Its smoke rises to %s with the Season's report. %d watch." % [god, here.size()], true)
	var sweet: bool = report_scheme["bribe"] >= 0
	var said: Array = []
	for i in mini(2, good.size()):
		said.append("\"%s\" (good)" % good[i]["text"])
	if sweet:
		said.append("\"Everything else is sweet. Very sweet. So sweet.\"")
		score += 8.0
	else:
		for i in mini(2, bad.size()):
			said.append("\"%s\" (bad)" % bad[i]["text"])
	match report_scheme["method"]:
		"gall":
			said.append("\"Everything is bitter. Bitter, bitter!\"")
			score -= 8.0
		"swap":
			said.append("(the scowling image mutters curses)")
			score -= 8.0
		"fire":
			sim.log_event("The stove fire coughs and dies halfway. The image only half burns.", true)
			score = score * 0.5 - 5.0
	if not said.is_empty():
		sim.log_event("The Hearth Spirit reports: %s" % " ".join(PackedStringArray(said)), true)
	change_favour(score, "the Hearth Spirit's report")
	god = god.substr(0, 1).to_upper() + god.substr(1)
	var verdict := "is very pleased. Divine Favour rises greatly" if score >= 10.0 else (
		"is pleased" if score > 0.0 else ("frowns. Divine Favour falls" if score > -10.0 else "is angry. Divine Favour falls hard"))
	sim.log_event("[b]%s %s.[/b]" % [god, verdict], true)
	sim.notices.append({"kind": "rite", "title": "JUDGEMENT", "by": "the Prior", "event": ev["id"],
		"text": "The Hearth Spirit has report. %s %s. %s" % [god, verdict, "Well done everybody." if score > 0.0 else "Everybody, please behave."]})
	sim.notices_version += 1
	ledger.clear()


func _spread_rumours() -> void:
	for r in rumours:
		if int(r["days_left"]) <= 0:
			continue
		r["days_left"] = int(r["days_left"]) - 1
		var teller = sim.cast[rng.randi_range(0, sim.cast.size() - 1)]
		var accused = sim.by_id.get(r["accused"])
		if accused == null:
			# Most people guess. Some guess right.
			if rng.randf() < 0.4:
				accused = sim.by_id.get(r["culprit"])
			else:
				var worst = null
				for d in sim.cast:
					if d != teller and (worst == null or int(faults.get(d.id, 0)) > int(faults.get(worst.id, 0))):
						worst = d
				accused = worst
		if accused == null or accused == teller:
			continue
		accused.face -= 0.05
		sim.log_event("Whispers in the refectory: somebody %s. %s says it was %s." % [r["text"], sim.link(teller), sim.link(accused)], true)
		if accused.id != r["culprit"]:
			accused.add_grudge(teller, 0.1, "spread lies about me and the Hearth Spirit")


# ================================================================ Ghost Month (§30d)

func is_ghost_month() -> bool:
	return sim != null and sim.day() >= ghost_start and sim.day() <= ghost_end


## The chance that a death leaves a ghost (systems-map.md §27), for whoever builds ghosts.
func ghost_chance() -> float:
	return 0.06 if is_ghost_month() else 0.02


func _offered(d) -> void:
	offerings_made = true
	change_favour(0.5, "")
	sim.log_event("%s sets out rice, paper money and incense for the hungry ghosts at the Mountain Gate." % sim.link(d), true)


func _ghost_month(mod: float) -> void:
	if not is_ghost_month():
		return
	if mod >= 1150.0 and mod < 1255.0 and _once("ghost_evening"):
		for d in sim.cast:
			if _sceptic(d) and not d.asleep and rng.randf() < 0.5:
				d.say(_line("mock"))
				sim.log_event("%s mocks the Ghost Month rules, loudly." % sim.link(d), true)
				if rng.randf() < 0.35:
					cursed[d.id] = sim.day() + 2
					sim.log_event("Something cold takes note of %s." % sim.link(d), false)
	if mod >= 1150.0 and mod < 1255.0 and int(mod) % 20 == 0 and _once("whistle%d" % int(mod)):
		for d in sim.cast:
			if stay_in.has(d.id) and not d.asleep and rng.randf() < 0.3:
				d.say(_line("whistle"))
				break
	if mod >= 1230.0 and _once("ghost_night"):
		if offerings_made:
			neglect = maxi(0, neglect - 1)
		else:
			neglect += 1
			change_favour(-1.5, "")
			hearth_note("Hungry ghosts at the gate is not fed", -2.0)
			sim.log_event("Nobody fed the hungry ghosts at the gate tonight.", true)
		var hauntings: int = neglect + (1 if rng.randf() < 0.1 else 0)
		for _i in hauntings:
			_haunt()
		for d in sim.cast:
			if int(cursed.get(d.id, -1)) >= sim.day() and rng.randf() < 0.5:
				d.energy = maxf(0.0, d.energy - 0.25)
				d.add_memory("Nightmares. A pale face in the front row.", 0.6)
				sim.log_event("%s wakes screaming from a nightmare. Maybe they should not have mocked." % sim.link(d), true)


func _haunt() -> void:
	if sim.cast.is_empty():
		return   # nobody left to haunt
	var kind: int = rng.randi_range(0, 3)
	match kind:
		0:
			var dorm: String = ["west_dorm", "east_dorm"][rng.randi_range(0, 1)]
			for d in sim.cast:
				if d.dorm == dorm:
					d.mood = maxf(-1.0, d.mood - 0.15)
			sim.log_event("The %s goes cold as a well tonight. Breath steams. Nobody can say why." % map.room_name(dorm), true)
		1:
			var dorm2: String = ["west_dorm", "east_dorm"][rng.randi_range(0, 1)]
			sim.log_event("By morning every sandal in the %s is found pointing at the door." % map.room_name(dorm2), true)
		2:
			for d in sim.cast:
				if d.tv("courage") < 0.4:
					d.energy = maxf(0.0, d.energy - 0.2)
			sim.log_event("Half the temple dreams of a hungry stranger knocking at the gate.", true)
		_:
			var d = sim.cast[rng.randi_range(0, sim.cast.size() - 1)]
			d.take_hit("chill", 0.12)
			sim.log_event("%s wakes with a ghost-chill fever." % sim.link(d), true)


func _ghost_rite(ev: Dictionary, here: Array) -> void:
	var n := here.size()
	match ev["rite"]:
		"open":
			offerings_made = true
			change_favour(1.0, "")
			sim.log_event("[b]The Ghost Gates open.[/b] Paper money burns at the Mountain Gate; %d people bow to the hungry dead." % n, true)
		"lanterns":
			change_favour(1.0 + 0.1 * n, "")
			sim.log_event("[b]River lanterns[/b] float from the well down toward the gate, to guide the dead home. %d people watch in silence." % n, true)
			for d in here:
				d.mood = minf(1.0, d.mood + 0.1)
				d.add_memory("Floated a lantern for the dead.", 0.5)
		"opera":
			sim.log_event("[b]The Ghost Opera begins.[/b] The front row sits empty, for the guests nobody can see.", true)
			for d in here:
				if (_sceptic(d) or (d.tv("curiosity") > 0.7 and d.tv("piety") < 0.4)) and rng.randf() < 0.5:
					cursed[d.id] = sim.day() + 3
					change_favour(-1.0, "")
					hearth_note("%s sit in a seat for the dead" % d.short_name(), -1.0)
					sim.log_event("%s plops down in an empty front-row seat. The whole audience gasps." % sim.link(d), true)
					for o in here:
						if o != d and o.tv("piety") > 0.6:
							o.add_grudge(d, 0.05, "sat in a ghost's seat at the opera")
					break
		"close":
			change_favour(1.0, "")
			sim.log_event("[b]The Ghost Gates close.[/b] Last offerings, polite goodbyes, and nobody looks back.", true)


# ================================================================ inspect and status text

func describe_person(d) -> String:
	var s := ""
	if sticks.has(d.id):
		var st: Dictionary = sticks[d.id]
		s += "[b]Fortune stick today:[/b] #%d, %s: \"%s\"\n" % [st["num"], RATINGS[st["rating"]]["name"], st["poem"]]
	if int(faults.get(d.id, 0)) > 0:
		s += "[b]Fault marks:[/b] %d\n" % int(faults[d.id])
	if d == ringer:
		s += "[b]On the drum rota today[/b]%s\n" % ("" if drum_result == "" else " (" + drum_result + ")")
	if birthdays.get(d.id, -1) == sim.day():
		s += "[b]Birthday today![/b]\n"
	if sim.all_seeing:
		var going: Array = []
		for ev in sim.events_today:
			if ev.get("kind", "") == "rite" and ev["day"] == sim.day() and ev["reasons"].has(d.id):
				going.append("%s: %s (%s)" % [ev["name"], "going" if ev["plans"].has(d.id) else "not going", ev["reasons"][d.id]])
		if not going.is_empty():
			s += "[b]Today's gatherings:[/b] %s\n" % "; ".join(PackedStringArray(going))
		if int(cursed.get(d.id, -1)) >= sim.day():
			s += "[color=#a0c0ff][b]Followed by something cold[/b][/color]\n"
		if stay_in.has(d.id):
			s += "[b]Too scared to go out after dark[/b]\n"
	return s


func status_line() -> String:
	var s := "Favour: %s" % favour_word()
	if sim.all_seeing:
		s += " (%d)" % int(favour)
	if is_ghost_month():
		s += "  ·  Ghost Month"
	var next = null
	for ev in calendar:
		if ev["status"] != "scheduled" or ev["day"] < sim.day():
			continue
		if ev["day"] == sim.day() and float(ev["end"]) <= sim.minute_of_day():
			continue
		if not ev["public"] and not sim.all_seeing:
			continue
		if next == null or ev["day"] < next["day"] or (ev["day"] == next["day"] and ev["start"] < next["start"]):
			next = ev
	if next != null:
		s += "  ·  Next: %s, %s %s" % [next["name"], _day_word(next["day"]), sim.fmt_time(next["start"])]
	return s


func _prior():
	for d in sim.cast:
		if d.role == "prior":
			return d
	return null


# ================================================================ drawing (placeholder art)

func _process(delta: float) -> void:
	_redraw -= delta
	if _redraw <= 0.0:
		_redraw = 0.1
		queue_redraw()


func _box() -> Variant:
	return sim.gear.container_at(TALISMAN_SPOT)


## Talismans in their sleeves (or in their hand).
func talismans_of(d) -> int:
	if d == null:
		return 0
	var other = sim.gear.offhand_of(d)
	return sim.gear.count_sleeve(d, "talisman") + int(sim.gear.holding(d, "talisman")) + int(other != null and other.kind == "talisman")


## Take a talisman from the box into the sleeve. False if the box is empty or there's no room.
func take_talisman(d) -> bool:
	return bool(sim.gear.take(d, TALISMAN_SPOT, "talisman")["ok"])


## Burn one carried talisman (sealing). False if they had none.
func burn_talisman(d) -> bool:
	for it in sim.gear.sleeve_of(d):
		if it["kind"] == "talisman":
			sim.gear.sleeve_of(d).erase(it)
			return true
	if sim.gear.holding(d, "talisman"):
		sim.gear.hands.erase(d.id)
		return true
	var other = sim.gear.offhand_of(d)
	if other != null and other.kind == "talisman":
		sim.gear.offhands.erase(d.id)
		return true
	return false


## Half an hour with brush and cinnabar. Scripture and piety decide whether the strokes take.
## Returns true if a working talisman went into the box.
func painted_talisman(d) -> bool:
	var chance: float = 0.25 + 0.5 * float(d.skills.get("scripture", 0.0)) + 0.25 * d.tv("piety")
	if sim.roll(d, clampf(chance, 0.1, 0.95)):
		var box = _box()
		var it: Dictionary = sim.gear.make("talisman")
		if box != null and sim.gear.room_in(box) > 0:
			box["items"].append(it)
			sim.log_event("%s paints a talisman in cinnabar and lays it in the box by the altar." % sim.link(d), true)
		elif sim.gear.receive(d, it) != "":
			var where := "in a sleeve" if sim.gear.sleeve_of(d).has(it) else "in hand"
			sim.log_event("%s paints a talisman in cinnabar and keeps it %s." % [sim.link(d),where],true)
		else:
			sim.gear._to_ground(d.tile, it)
			sim.log_event("%s paints a talisman in cinnabar and, with nowhere to put it, sets it down." % sim.link(d), true)
		if sim.get("cultivation") != null:
			sim.cultivation.practise(d, "scripture", 0.01)
		return true
	sim.log_event("%s paints a talisman, but the strokes are wrong. It is only paper now." % sim.link(d), true)
	return false


func _draw() -> void:
	if sim == null or map == null:
		return
	var font := ThemeDB.fallback_font
	# The morning drum and the bell, either side of the hall steps.
	var drum: Vector2 = map.tile_center(DRUM_SPOT + Vector2i(-1, 0))
	draw_circle(drum, 12, Color(0.45, 0.16, 0.10))
	draw_circle(drum, 9, Color(0.86, 0.78, 0.60))
	var bell: Vector2 = map.tile_center(BELL_SPOT)
	draw_colored_polygon(PackedVector2Array([bell + Vector2(-6, -12), bell + Vector2(6, -12), bell + Vector2(11, 10), bell + Vector2(-11, 10)]), Color(0.55, 0.47, 0.22))
	draw_string(font, drum + Vector2(-14, 26), "Drum", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(1, 0.92, 0.75, 0.8))
	draw_string(font, bell + Vector2(-10, 26), "Bell", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(1, 0.92, 0.75, 0.8))
	# The bamboo cup of fortune sticks by the altar.
	var cup: Vector2 = map.tile_center(STICKS_SPOT + Vector2i(1, 0))
	draw_rect(Rect2(cup + Vector2(-5, -4), Vector2(10, 12)), Color(0.55, 0.66, 0.32))
	for i in 4:
		draw_line(cup + Vector2(-3 + i * 2, -4), cup + Vector2(-4 + i * 3, -12), Color(0.85, 0.75, 0.45), 1.5)
	# The red lacquer talisman box, yellow strips sticking out of it.
	var box: Vector2 = map.tile_center(TALISMAN_SPOT + Vector2i(-1, 0))
	draw_rect(Rect2(box + Vector2(-8, -4), Vector2(16, 10)), Color(0.62, 0.10, 0.08))
	draw_rect(Rect2(box + Vector2(-8, -4), Vector2(16, 2)), Color(0.85, 0.65, 0.2))
	for i in mini(talisman_box, 5):
		draw_rect(Rect2(box + Vector2(-6 + i * 3, -12), Vector2(2, 8)), Color(0.95, 0.85, 0.3))
	draw_string(font, box + Vector2(-22, 18), "Talismans", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(1, 0.92, 0.75, 0.8))
	var mod: float = sim.minute_of_day()
	# Ghost Month: the offering table inside the gate, glowing when fed.
	if is_ghost_month():
		var alt: Vector2 = map.tile_center(GATE_ALTAR + Vector2i(-1, 0))
		draw_rect(Rect2(alt + Vector2(-13, -6), Vector2(26, 14)), Color(0.35, 0.12, 0.10))
		var glow := Color(1.0, 0.6, 0.2, 0.9) if offerings_made else Color(0.5, 0.5, 0.6, 0.5)
		draw_circle(alt + Vector2(0, -8), 3, glow)
		if offerings_made:
			draw_circle(alt + Vector2(0, -8), 8, Color(1.0, 0.6, 0.2, 0.25))
	var t: float = float(Time.get_ticks_msec()) / 1000.0
	for ev in sim.events_today:
		if ev.get("kind", "") != "rite" or ev["day"] != sim.day() or ev["status"] != "scheduled":
			continue
		var live: bool = mod >= float(ev["start"]) - 25.0 and mod < float(ev["end"])
		if ev["rite"] == "opera" and mod >= float(ev["start"]) - 60.0 and mod < float(ev["end"]):
			# Stage, and a front row of empty stools for the dead.
			var st: Vector2 = map.tile_center(OPERA_CENTER + Vector2i(-3, 4))
			draw_rect(Rect2(st + Vector2(-16, -8), Vector2(7 * TempleMap.TILE, 24)), Color(0.55, 0.15, 0.12))
			for x in range(OPERA_CENTER.x - 3, OPERA_CENTER.x + 4):
				var sp: Vector2 = map.tile_center(Vector2i(x, GHOST_SEAT_ROW))
				draw_rect(Rect2(sp + Vector2(-7, -4), Vector2(14, 10)), Color(0.6, 0.18, 0.15))
				draw_circle(sp + Vector2(0, -10), 5, Color(0.85, 0.9, 1.0, 0.12 + 0.08 * sin(t * 2.0 + x)))
		if not live:
			continue
		if ev["rite"] == "lanterns" and mod >= float(ev["start"]):
			var a: Vector2 = map.tile_center(LANTERN_FROM)
			var b: Vector2 = map.tile_center(LANTERN_TO)
			for i in 12:
				var k: float = fposmod(t * 0.04 + float(i) / 12.0, 1.0)
				var p: Vector2 = a.lerp(b, k) + Vector2(sin(t + i) * 10.0, cos(t * 0.7 + i) * 6.0)
				draw_circle(p, 9, Color(1.0, 0.55, 0.2, 0.18))
				draw_circle(p, 4, Color(1.0, 0.8, 0.4, 0.9))
		elif ev["type"] == "festival" and ev["room"] == "courtyard":
			var c: Vector2 = map.tile_center(ev["center"])
			for i in 10:
				var ang: float = TAU * float(i) / 10.0
				var p2: Vector2 = c + Vector2(cos(ang), sin(ang)) * 70.0
				draw_circle(p2, 6, Color(0.9, 0.15, 0.1))
				draw_circle(p2, 3, Color(1.0, 0.8, 0.3))
		# A paper banner over the gathering.
		var bc: Vector2 = map.tile_center(ev["center"]) + Vector2(0, -34)
		var label: String = ev["name"]
		var w: float = font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x + 12.0
		draw_rect(Rect2(bc + Vector2(-w * 0.5, -10), Vector2(w, 18)), Color(0.75, 0.12, 0.10, 0.9))
		draw_string(font, bc + Vector2(-w * 0.5 + 6, 4), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(1, 0.9, 0.6))
