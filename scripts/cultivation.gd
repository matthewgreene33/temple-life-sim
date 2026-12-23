extends RefCounted
## Skills, meditation, qi, techniques and qi deviation (systems-map.md §6, §10).
##
## The road the design describes: chores build the body (sweeping trains stance, carrying water
## trains strength, chopping wood trains striking), then forms and sparring, then meditation and
## meridian opening. Everything a person practises gets a little better, and a little slower to
## improve the better it gets.
##
## Cultivation is a ladder of realms, each with layers:
##   Body Tempering -> (first sensing of qi) -> Qi Condensation 1..9 -> Foundation Establishment 1..3
##   -> Core Formation 1..3.
## Meditating fills a layer with qi. A full layer is a small breakthrough (low risk); the top layer of
## a realm is a great breakthrough (high risk). A failed breakthrough is **qi deviation**: a cough of
## blood, a few hours of wild temper, or (rarely, and only for real cultivators) a rampage.
##
## Techniques come from a pool shaped by the temple's holy focus and, when the pantheon exists, by its
## god's domains. Teachers know some; they pass them on in lectures and in the training yard.
##
## Per-person state lives on the disciple (skills, realm, layer, qi, meridians, techniques,
## deviation) so the inspect panel and other systems can read it. This object holds the rules.

const Learning = preload("res://scripts/kungfu/learning.gd")
const TrainingStations = preload("res://scripts/training_stations.gd")
## Training at the Elder's chosen station while they lead the drill (elders.gd under_drill).
const DRILL_BONUS := 1.5
const TempleMap = preload("res://scripts/temple_map.gd")
const Why = preload("res://scripts/why/why.gd")

## Skills are stored 0..1 (combat, learning and exams all read that). On screen they show as
## whole points out of 1000, so a loop of practice reads "+1 Breathing" rather than "+0.1".
const SKILL_DISPLAY := 1000.0
const SKILLS := ["stance", "strength", "striking", "footwork", "breathing", "scripture"]
const SKILL_NAMES := {"stance": "Stance", "strength": "Strength", "striking": "Striking",
	"footwork": "Footwork", "breathing": "Breathing", "scripture": "Scripture"}

const REALMS := [
	{"name": "Body Tempering", "layers": 1},
	{"name": "Qi Condensation", "layers": 9},
	{"name": "Foundation Establishment", "layers": 3},
	{"name": "Core Formation", "layers": 3},
]

## What each activity trains: skill -> weight. Rates are per game minute before multipliers.
const PRACTICE := {
	"dust": {"footwork": 1.0},
	"train": {"stance": 1.0, "striking": 0.6},
	"chop": {"striking": 1.0, "strength": 0.4},
	"fight": {"footwork": 1.5, "striking": 1.5},
	"meditate": {"breathing": 0.8},
	"breathe": {"breathing": 1.0},
	"pray": {"breathing": 0.3},
	"listen": {"scripture": 0.8},
	"lecture": {"scripture": 0.3},
	"teach": {"scripture": 0.2},
}
## Chores and hall jobs (progression.gd JOBS) train the body the design names.
const JOB_PRACTICE := {
	"sweep": {"stance": 1.0},
	"water": {"strength": 1.0},
	"wood": {"striking": 1.0, "strength": 0.3},
	"kitchen": {"strength": 0.6, "striking": 0.4},
	"repair": {"strength": 0.7, "striking": 0.5},
	"patrol": {"footwork": 1.0},
	"copy": {"scripture": 1.0},
	"herbs": {"scripture": 0.6, "breathing": 0.4},
}
const BASE_RATE := 0.0006
## Training burns food: extra hunger per minute on top of the everyday rate (disciple.gd tick).
const TRAIN_HUNGER := {"train": 0.0025, "fight": 0.004, "meditate": 0.0008, "breathe": 0.0008}
const FULL_STOMACH := 0.25      # hunger below this: training on a full stomach
const EMPTY_STOMACH := 0.7      # hunger above this: training hungry
const MARTIAL := ["stance", "striking", "footwork"]

## Which technique tags the temple's focus favours.
const FOCUS_TAGS := {"buddha": ["vajra"], "sword": ["sword"], "lamp": ["flame"], "pearl": ["water"], "bell": ["thunder"]}
## And the god's domains (pantheon.md §2), when a god exists.
const DOMAIN_TAGS := {
	"Thunder": "thunder", "War": "sword", "Swords": "sword", "Courage": "sword", "Victory": "sword",
	"Fire": "flame", "the Hearth": "flame", "Hearth": "flame", "Sun": "flame", "Smithing": "flame",
	"Sea": "water", "Rivers": "water", "Rain": "water", "Springs": "healing", "Healing": "healing",
	"Medicine": "healing", "Longevity": "healing", "Snow": "frost", "Moon": "frost", "Music": "sound",
	"Dreams": "dream", "Meditation": "dream", "Death": "yin", "Ghosts": "yin", "Graves": "yin",
	"Vengeance": "yin", "Mountains": "earth", "Earthquakes": "earth", "Caves": "earth",
	"Protection": "vajra", "Wisdom": "vajra", "Wind": "wind", "Clouds": "wind",
}

## kind: strike (used in fights), movement (evasion), internal (qi, healing, deviation ward), utility.
## tag "" = taught everywhere. need = {skill: minimum}. realm = minimum realm.
const TECHNIQUES := [
	{"id": "arhat_fist", "name": "Arhat Fist", "kind": "strike", "tag": "", "realm": 0, "need": {"striking": 0.25},
		"dmg": "bruise", "power": 1.25, "effect": "", "verb": "pummels", "desc": "eighteen plain punches, done properly"},
	{"id": "light_body", "name": "Light-Body Steps", "kind": "movement", "tag": "", "realm": 0, "need": {"footwork": 0.3},
		"evasion": 0.05, "desc": "walk on rice paper without tearing it (in theory)"},
	{"id": "iron_shirt", "name": "Iron Shirt", "kind": "movement", "tag": "", "realm": 0, "need": {"strength": 0.35},
		"evasion": 0.04, "desc": "be hit by a broom handle every morning until it stops hurting"},
	{"id": "turtle_breath", "name": "Turtle Breathing", "kind": "internal", "tag": "", "realm": 1, "need": {"breathing": 0.3},
		"qi": 1.15, "heal": 1.3, "desc": "breathe so slowly that mosquitoes lose interest"},
	{"id": "calm_heart", "name": "Calm Heart Sutra", "kind": "internal", "tag": "", "realm": 0, "need": {"scripture": 0.3},
		"ward": 0.06, "desc": "recite when the qi is boiling, and it boils a little less"},
	{"id": "pulse_reading", "name": "Pulse Reading", "kind": "utility", "tag": "", "realm": 0, "need": {"scripture": 0.35},
		"treat": 1.5, "desc": "three fingers on the wrist tell where the qi went wrong"},
	# the Great Buddha: vajra
	{"id": "diamond_palm", "name": "Diamond Palm", "kind": "strike", "tag": "vajra", "realm": 1, "need": {"striking": 0.4},
		"dmg": "internal", "power": 1.5, "effect": "", "verb": "strikes with a palm like a falling temple bell at", "desc": "the palm that does not break, only shatters"},
	{"id": "golden_bell", "name": "Golden Bell Shield", "kind": "movement", "tag": "vajra", "realm": 1, "need": {"strength": 0.45},
		"evasion": 0.08, "desc": "qi wrapped round the body like a bell round its clapper"},
	{"id": "lion_roar", "name": "Lion's Roar", "kind": "strike", "tag": "vajra", "realm": 2, "need": {"breathing": 0.5},
		"dmg": "internal", "power": 1.3, "effect": "stun", "verb": "roars a sutra into", "desc": "one syllable, very loud, very holy"},
	# the Sealed Sword: sword
	{"id": "sword_intent", "name": "Sealed Sword Intent", "kind": "strike", "tag": "sword", "realm": 1, "need": {"striking": 0.45},
		"dmg": "cut", "power": 1.6, "effect": "", "verb": "cuts the air, and the air cuts", "desc": "a hand held like a blade becomes one"},
	{"id": "mountain_slash", "name": "Mountain-Splitting Slash", "kind": "strike", "tag": "sword", "realm": 2, "need": {"striking": 0.6},
		"dmg": "cut", "power": 2.0, "effect": "", "verb": "brings a mountain-splitting slash down on", "desc": "the move the sword in the mountain is said to remember"},
	{"id": "still_edge", "name": "Edge-of-Stillness Meditation", "kind": "internal", "tag": "sword", "realm": 1, "need": {"breathing": 0.35},
		"qi": 1.1, "ward": 0.08, "desc": "sit like a sword in its scabbard"},
	# the Lotus Lamp: flame
	{"id": "lotus_flame", "name": "Lotus Flame Palm", "kind": "strike", "tag": "flame", "realm": 1, "need": {"striking": 0.4},
		"dmg": "burn", "power": 1.5, "effect": "", "verb": "presses a burning lotus palm into", "desc": "the palm that leaves a flower-shaped blister"},
	{"id": "lamp_heart", "name": "Lamp-Heart Meditation", "kind": "internal", "tag": "flame", "realm": 1, "need": {"breathing": 0.35},
		"qi": 1.3, "desc": "watch the flame until the flame watches back"},
	{"id": "ember_steps", "name": "Ember Steps", "kind": "movement", "tag": "flame", "realm": 1, "need": {"footwork": 0.4},
		"evasion": 0.06, "desc": "never stand still long enough to catch fire"},
	# the Dragon Pearl: water
	{"id": "tide_palm", "name": "Tide Palm", "kind": "strike", "tag": "water", "realm": 1, "need": {"striking": 0.4},
		"dmg": "bruise", "power": 1.45, "effect": "", "verb": "rolls a tide palm into", "desc": "the second wave is always bigger"},
	{"id": "pearl_breath", "name": "Dragon Pearl Breathing", "kind": "internal", "tag": "water", "realm": 1, "need": {"breathing": 0.35},
		"qi": 1.25, "heal": 1.5, "desc": "the breath of a dragon asleep on its pearl"},
	{"id": "coiling_dragon", "name": "Coiling Dragon Grasp", "kind": "strike", "tag": "water", "realm": 2, "need": {"striking": 0.55},
		"dmg": "internal", "power": 1.6, "effect": "stun", "verb": "coils round and crushes", "desc": "grab, twist, apologise"},
	# the Thunder Bell: thunder
	{"id": "thunder_palm", "name": "Thunder Bell Palm", "kind": "strike", "tag": "thunder", "realm": 1, "need": {"striking": 0.4},
		"dmg": "internal", "power": 1.4, "effect": "stun", "verb": "rings a thunder palm off", "desc": "hit someone so that their bones hum"},
	{"id": "drum_heart", "name": "Drum-Heart Breathing", "kind": "internal", "tag": "thunder", "realm": 1, "need": {"breathing": 0.35},
		"qi": 1.2, "desc": "breathe in time with the evening drum"},
	{"id": "storm_steps", "name": "Storm-Front Steps", "kind": "movement", "tag": "thunder", "realm": 1, "need": {"footwork": 0.4},
		"evasion": 0.06, "desc": "arrive before your own sound does"},
	# god domains
	{"id": "cold_moon", "name": "Cold Moon Palm", "kind": "strike", "tag": "frost", "realm": 1, "need": {"striking": 0.4},
		"dmg": "chill", "power": 1.5, "effect": "", "verb": "lays a frost-white palm on", "desc": "it is always winter where this palm lands"},
	{"id": "ice_marrow", "name": "Ice Marrow Breathing", "kind": "internal", "tag": "frost", "realm": 1, "need": {"breathing": 0.35},
		"ward": 0.1, "desc": "cool the blood before it can boil"},
	{"id": "seven_string", "name": "Seven-String Palm", "kind": "strike", "tag": "sound", "realm": 1, "need": {"striking": 0.4},
		"dmg": "internal", "power": 1.3, "effect": "stun", "verb": "plucks a discord out of", "desc": "a chord played on someone's ribs"},
	{"id": "butterfly_dream", "name": "Butterfly Dream Meditation", "kind": "internal", "tag": "dream", "realm": 1, "need": {"breathing": 0.35},
		"qi": 1.4, "ward": -0.05, "desc": "fast, deep, and you may wake up as someone else"},
	{"id": "spring_hands", "name": "Spring-Water Hands", "kind": "utility", "tag": "healing", "realm": 1, "need": {"breathing": 0.3},
		"treat": 2.0, "heal": 1.3, "desc": "push qi into a hurt body like water into dry earth"},
	{"id": "ghost_claw", "name": "Hungry Ghost Claw", "kind": "strike", "tag": "yin", "realm": 1, "need": {"striking": 0.4},
		"dmg": "cut", "power": 1.3, "effect": "drain", "verb": "rakes a hungry claw across", "desc": "takes a little of what it touches", "ward": -0.06},
	{"id": "mountain_root", "name": "Mountain-Root Stance", "kind": "movement", "tag": "earth", "realm": 1, "need": {"stance": 0.45},
		"evasion": 0.07, "desc": "a stance the size of a hill"},
	{"id": "earth_stomp", "name": "Earth-Shaking Stomp", "kind": "strike", "tag": "earth", "realm": 1, "need": {"strength": 0.45},
		"dmg": "bruise", "power": 1.4, "effect": "stun", "verb": "stamps the ground out from under", "desc": "the courtyard tiles complain for days"},
	{"id": "willow_wind", "name": "Willow-in-Wind Steps", "kind": "movement", "tag": "wind", "realm": 1, "need": {"footwork": 0.4},
		"evasion": 0.08, "desc": "bend, and nothing lands"},
]

const BARKS := {
	"sense": ["...Warm. Something is move under my navel. Is qi? Or is lunch?", "I feel it! A thread! Very small thread!"],
	"meditate": ["(breathing like a sleepy turtle)", "Qi in. Thoughts out. Thoughts, please, out.", "Mind is lake. Lake is... is a duck on it?"],
	"breathe": ["In for four. Out for four. Elder never teach me but I copy.", "Breathing secretly. Very advanced."],
	"breakthrough": ["The wall is gone! Ha! HA!", "Heaven and earth is wider today.", "I am one layer more. Tell everybody."],
	"deviate": ["Hot! Inside is too hot!", "*cough* ...is fine. Blood is normal colour for mouth.", "Meridians is tie in knot!"],
	"wild": ["WHO IS LOOKING AT ME.", "Everything is too loud. The SPARROW is too loud.", "Do not talk to me. My qi is upside down."],
	"rampage": ["RAAAH!", "Heaven! Earth! FIST!", "Nobody is safe! Not even the broom!"],
	"teach": ["Knees is not for decoration. Lower.", "Breathe from the belly, not from the opinion.", "Again. Again. Good. Again."],
	"treat": ["Sit. Do not argue with the needle.", "Your qi is go left when it should go right. I fix."],
	"subdue": ["Sleep, little brother. Sleep.", "Two fingers. Here. And here. Done."],
}

var sim
var rng: RandomNumberGenerator
var map
var temple_tags: Array = []      # tags of techniques this temple favours
var pool: Array = []             # technique ids this temple can teach
var by_id := {}                  # technique id -> def


func setup(s) -> void:
	sim = s
	rng = s.rng
	map = s.map
	for t in TECHNIQUES:
		by_id[t["id"]] = t
	temple_tags = FOCUS_TAGS.get(str(sim.focus.get("id", "")), []).duplicate()
	for dom in god_domains():
		var tag: String = DOMAIN_TAGS.get(dom, "")
		if tag != "" and not temple_tags.has(tag):
			temple_tags.append(tag)
	for t in TECHNIQUES:
		if t["tag"] == "" or temple_tags.has(t["tag"]):
			pool.append(t["id"])
	for d in sim.cast:
		setup_disciple(d)


## The god's domain names, if another system has given the temple a god (pantheon.md).
func god_domains() -> Array:
	var out: Array = []
	var god = sim.get("god")
	if god is Dictionary:
		for dom in god.get("domains", []):
			if dom is Dictionary:
				out.append(str(dom.get("name", "")))
			else:
				out.append(str(dom))
	return out


func setup_disciple(d) -> void:
	var lvl: int = d.rank_level
	for k in SKILLS:
		d.skills[k] = clampf(rng.randf_range(0.04, 0.18) + lvl * 0.14, 0.0, 0.95)
	d.skills["stance"] = minf(0.95, d.skills["stance"] + 0.08 * d.tv("diligence"))
	d.skills["strength"] = minf(0.95, d.skills["strength"] + 0.08 * d.tv("courage"))
	d.skills["striking"] = minf(0.95, maxf(d.skills["striking"], d.fighting * 0.8))
	d.skills["breathing"] = minf(0.95, d.skills["breathing"] + 0.1 * d.tv("piety"))
	d.skills["scripture"] = minf(0.95, d.skills["scripture"] + 0.1 * d.tv("curiosity"))
	match lvl:
		0:
			d.realm = 0
			d.layer = 1
		1:
			d.realm = 1
			d.layer = rng.randi_range(1, 3)
		2:
			d.realm = 1
			d.layer = rng.randi_range(5, 9)
		_:
			d.realm = 2
			d.layer = rng.randi_range(1, 2)
	d.qi = rng.randf_range(0.0, 0.5) if d.realm > 0 else 0.0
	d.meridians = 1.0
	# Seniors already know a little. Elders know enough to teach.
	var n_tech := 0
	if lvl == 1:
		n_tech = 1
	elif lvl == 2:
		n_tech = 2
	elif lvl >= 3:
		n_tech = 4
	var options: Array = pool.duplicate()
	# Elders always know something of their own temple's way, if it has one.
	if lvl >= 3:
		for id in options:
			if by_id[id]["tag"] != "":
				learn(d, id, false)
				n_tech -= 1
				break
	for i in 12:
		if n_tech <= 0 or options.is_empty():
			break
		var id: String = options[rng.randi_range(0, options.size() - 1)]
		options.erase(id)
		if d.techniques.has(id) or not meets(d, by_id[id], 0.1):
			continue
		learn(d, id, false)
		n_tech -= 1


# ---------------------------------------------------------------- skills

func learn_mult(d, act: String) -> float:
	var mult: float = 0.6 + 0.8 * d.tv("diligence")
	if d.energy < 0.2:
		mult *= 0.5
	if d.health() < 0.6:
		mult *= 0.6
	mult *= 1.0 + d.fortune
	if TRAIN_HUNGER.has(act):
		mult *= stomach_mult(d)
	if (act == "train" or act == "meditate" or act == "breathe") and teacher_near(d) != null:
		mult *= 1.5
	if sim.focus.get("blessing", "") == "combat" and (act == "train" or act == "fight"):
		mult *= 1.3
	if act == "train" and training_partner(d) != null:
		mult *= 1.25   # someone to match your stance against: training together sticks better
	if act == "train" and sim.get("elders") != null and sim.elders.stations_on() and sim.elders.under_drill(d):
		mult *= DRILL_BONUS   # at today's station while the Elder leads the drill
	return mult


func can_train_together(a,b) -> bool:
	return a != b and b.activity == "train" and not b.dead and not b.gone and not b.is_down() and not b.asleep \
		and b.fight == null and a.tile.distance_to(b.tile) <= 3.0 and sim.map.in_view(a.tile,b.tile) \
		and a.rel_to(b.id).grudge < 0.3 and b.rel_to(a.id).grudge < 0.3


func training_partner(d):
	if sim.social_threads_enabled:
		for key in sim.conversations.threads.practice_pairs:
			if d.id == key.x or d.id == key.y:
				var mate = sim.by_id.get(key.y if d.id == key.x else key.x)
				if mate != null and mate in sim.cast and can_train_together(d,mate):
					return mate
	for o in sim.cast:
		if can_train_together(d,o):
			return o
	return null


## A full stomach makes training stick; an empty one makes it a struggle.
func stomach_mult(d) -> float:
	if d.hunger < FULL_STOMACH:
		return 1.3
	if d.hunger > EMPTY_STOMACH:
		return 0.3
	return 1.0


func practise(d, skill: String, amount: float) -> void:
	var before: float = float(d.skills.get(skill, 0.0))
	# Diminishing returns: the last steps of mastery take the longest.
	var gain: float = amount * (1.0 - before) * (1.0 - 0.5 * before)
	d.skills[skill] = minf(1.0, before + gain)
	if MARTIAL.has(skill):
		d.fighting = minf(1.0, d.fighting + gain * 0.35)


## A 0..1 skill as the whole number the player sees (0-1000).
static func skill_points(v: float) -> int:
	return int(floorf(v * SKILL_DISPLAY))


## Called every minute a disciple spends in an activity (disciple.gd _do_activity).
func on_activity(d, act: String, m: float) -> void:
	var weights: Dictionary = {}
	if act == "job":
		weights = JOB_PRACTICE.get(d.job, {})
	elif act == "train" and str(d.get("train_kind")) not in ["", "stances", "<null>"]:
		weights = TrainingStations.skills_for(str(d.train_kind))   # dummies, posts, weights
	else:
		weights = PRACTICE.get(act, {})
	if TRAIN_HUNGER.has(act):
		d.hunger = minf(1.0, d.hunger + float(TRAIN_HUNGER[act]) * m)
	var practice_minutes := m
	if act == "meditate" and d.mind != null and d.mind.comfort_limits_meditation():
		practice_minutes *= 0.75
	if not weights.is_empty():
		var mult := learn_mult(d, act) * BASE_RATE * practice_minutes
		for k in weights.keys():
			practise(d, k, float(weights[k]) * mult)
	if act == "train":
		Learning.practise(sim, d, m)
	if act == "train" and not sim.social_threads_enabled:
		var mate = training_partner(d)
		if mate != null:
			var r: Dictionary = mate.rel_to(d.id)
			Why.shift(mate, d, "affection", minf(1.0, float(r["affection"]) + 0.0015 * m), "we trained side by side")   # sweat shared is a bond
	match act:
		"meditate":
			_meditate(d, practice_minutes)
		"breathe":
			_breathe(d, m)
		"teach":
			_teach_tick(d, m)


# ---------------------------------------------------------------- qi and meditation

func realm_name(d) -> String:
	var r: Dictionary = REALMS[clampi(d.realm, 0, REALMS.size() - 1)]
	if d.realm == 0:
		return r["name"]
	return "%s, layer %d" % [r["name"], d.layer]


## How much qi a spot holds (systems-map.md §4 qi density). Another system may provide map.qi_at().
func qi_density(d) -> float:
	if map.has_method("qi_at"):
		return float(map.qi_at(d.tile))
	var room: String = map.room_at(d.tile)
	var base: float = {"buddha_hall": 1.0, "courtyard": 0.75, "west_dorm": 0.55, "east_dorm": 0.55,
		"refectory": 0.5, "woodshed": 0.6}.get(room, 0.7)
	var fid: String = sim.focus.get("id", "")
	if room == "buddha_hall":
		base += 0.25 * (1.0 - map.room_avg_dust("buddha_hall")) + (0.15 if sim.incense_lit else 0.0)
		if fid == "buddha" or fid == "lamp":
			base += 0.1
	var near_well: bool = absi(d.tile.x - map.WELL.x) + absi(d.tile.y - map.WELL.y) <= 2
	if near_well:
		base += 0.3 if fid == "pearl" else 0.15
	if fid == "sword" and room == "courtyard":
		base += 0.1
	var mod: float = sim.minute_of_day()
	if fid == "lamp" and (mod >= 1095.0 or mod < 300.0):
		base += 0.15
	if fid == "bell" and mod >= 280.0 and mod < 420.0:
		base += 0.15
	return base


func tech_mult(d, key: String) -> float:
	var v := 1.0
	for id in d.techniques:
		var t: Dictionary = by_id.get(id, {})
		if t.has(key):
			v = maxf(v, float(t[key]))
	return v


func tech_ward(d) -> float:
	var w := 0.0
	for id in d.techniques:
		w += float(by_id.get(id, {}).get("ward", 0.0))
	return w


func _meditate(d, m: float) -> void:
	if d.realm == 0:
		_try_sense(d, m)
		return
	var calm: float = 1.0 - 0.5 * absf(d.mood) * (1.0 if d.mood < 0.0 else 0.3) - 0.3 * d.tv("temper")
	var gain: float = 0.0022 * m * (0.4 + d.skills["breathing"]) * qi_density(d) * maxf(0.2, calm) * tech_mult(d, "qi")
	gain *= 1.0 + d.fortune
	if teacher_near(d) != null:
		gain *= 1.3
	gain /= 1.0 + 1.5 * float(d.realm - 1)
	if not d.deviation.is_empty():
		gain *= 0.3
	d.qi += gain
	if d.qi >= 1.0:
		breakthrough(d)


func _breathe(d, m: float) -> void:
	if d.realm == 0:
		_try_sense(d, m)


## The first time someone feels qi: the step from chores and forms into inner cultivation.
func _try_sense(d, m: float) -> void:
	var b: float = d.skills["breathing"]
	if b < 0.28:
		return
	var chance: float = 0.0015 * m * (b - 0.2) * 10.0 * qi_density(d) * (1.5 if teacher_near(d) != null else 1.0)
	if rng.randf() < chance + d.fortune * 0.01:
		d.realm = 1
		d.layer = 1
		d.qi = 0.0
		d.say(_pick("sense"))
		d.add_memory("Felt qi move inside me for the first time.", 0.9)
		d.mood = minf(1.0, d.mood + 0.4)
		d.merit += 1.0
		sim.log_event("[b]%s feels qi stir for the first time[/b], a warm thread below the navel. They have entered %s." % [sim.link(d), realm_name(d)], true)


## A full layer: a small breakthrough, or a great one at the top of a realm.
func breakthrough(d) -> void:
	var r: Dictionary = REALMS[d.realm]
	var major: bool = d.layer >= int(r["layers"])
	if major and d.realm >= REALMS.size() - 1:
		d.qi = 1.0
		return
	var risk: float = (0.32 if major else 0.1)
	risk += 0.2 * (1.0 - d.meridians)
	risk += 0.12 * maxf(0.0, -d.mood)
	risk += 0.06 * d.tv("temper")
	risk -= 0.1 * d.skills["breathing"]
	risk -= tech_ward(d)
	risk -= 0.05 * (qi_density(d) - 1.0)
	if teacher_near(d) != null:
		risk -= 0.1
	if d.blade != null and str(d.blade.get("effect", "")) == "drain":
		risk += 0.1
	if not d.deviation.is_empty():
		risk += 0.2
	if sim.get("lineage") != null:
		risk += sim.lineage.extra_risk(d)   # forced qi and forbidden methods (lineage.gd)
	risk = clampf(risk, 0.02, 0.9)
	if sim.roll(d, 1.0 - risk):
		d.qi = 0.0
		if major:
			d.realm += 1
			d.layer = 1
			d.fame += 0.1
			d.face += 0.1
			d.merit += 3.0
			d.add_memory("Broke through into %s." % REALMS[d.realm]["name"], 1.0)
			sim.log_event("[b]BREAKTHROUGH![/b] Qi roars through %s's meridians: they have reached [b]%s[/b]." % [sim.link(d), REALMS[d.realm]["name"]], true)
		else:
			d.layer += 1
			d.merit += 0.5
			sim.log_event("%s breaks through to %s." % [sim.link(d), realm_name(d)], true)
		if sim.get("conversations") != null:
			sim.conversations.news.happened("breakthrough", [d.id], d.tile)
		d.mood = minf(1.0, d.mood + 0.3)
		d.say(_pick("breakthrough"))
	else:
		d.qi = 0.3
		deviate(d, major)


## Qi deviation (systems-map.md §10): internal injury, wild behaviour, or a rampage.
func deviate(d, major: bool) -> void:
	if sim.get("lineage") != null and sim.lineage.maybe_madness(d, major):
		return
	var r := rng.randf()
	var rampage_p: float = (0.15 + 0.15 * d.tv("temper")) if major else 0.02
	if r < rampage_p and d.realm >= 1:
		d.meridians = maxf(0.0, d.meridians - 0.35)
		d.take_hit("internal", 0.1)
		d.deviation = {"kind": "rampage", "left": 45.0}
		d.mood = -1.0
		d.say(_pick("rampage"))
		d.add_memory("My qi turned on me and I lost myself.", 1.0)
		sim.log_event("[color=#ff7060][b]QI DEVIATION![/b][/color] %s's breakthrough fails. Red veins crawl up their neck, their eyes burn like embers, and they [b]rampage[/b]!" % sim.link(d), true)
		d.think_timer = 0.0
	elif r < rampage_p + 0.35:
		d.meridians = maxf(0.0, d.meridians - 0.25)
		d.take_hit("internal", 0.12)
		d.deviation = {"kind": "wild", "left": 180.0, "acc": 0.0}
		d.mood = maxf(-1.0, d.mood - 0.6)
		d.say(_pick("wild"))
		d.add_memory("A breakthrough went wrong. Everything is too loud.", 0.8)
		sim.log_event("[color=#ff9070]Qi deviation:[/color] %s's breakthrough fails and their qi runs backwards. Their temper is wild." % sim.link(d), true)
	else:
		d.meridians = maxf(0.0, d.meridians - 0.15)
		d.take_hit("internal", rng.randf_range(0.1, 0.2))
		d.say(_pick("deviate"))
		d.add_memory("Coughed blood after a failed breakthrough.", 0.6)
		sim.log_event("%s's breakthrough fails. They cough up blood (minor qi deviation)." % sim.link(d), true)


## Runs every game minute for everyone: meridians mend, wild tempers flare, rampages burn out.
func step(m: float) -> void:
	for d in sim.cast:
		var mend: float = 0.00012 * m * (3.0 if d.asleep else 1.0) * tech_mult(d, "heal")
		d.meridians = minf(1.0, d.meridians + mend)
		if d.deviation.is_empty():
			continue
		d.deviation["left"] = float(d.deviation["left"]) - m
		if d.deviation["kind"] == "rampage":
			if d.is_down() or d.health() < 0.4:
				_end_deviation(d, "collapses, the fire in their veins burned out")
				continue
		elif d.deviation["kind"] == "wild" and not d.asleep:
			d.deviation["acc"] = float(d.deviation.get("acc", 0.0)) + m
			if float(d.deviation["acc"]) >= 30.0:
				d.deviation["acc"] = 0.0
				_wild_flare(d)
		if float(d.deviation["left"]) <= 0.0:
			if d.deviation["kind"] == "madness":
				d.add_memory("Woke from a long fever of the mind. I said terrible things, I think.", 0.8)
				_end_deviation(d, "blinks, looks around, and comes back to their senses. Their madness has passed")
			else:
				_end_deviation(d, "calms down; the red fades from their veins")


func _end_deviation(d, how: String) -> void:
	var was: String = d.deviation.get("kind", "")
	d.deviation = {}
	sim.log_event("%s %s." % [sim.link(d), how], true)
	if was == "rampage":
		d.energy = 0.05
		if d.goal_key == "rampage":
			d.goal_key = ""
			d.plan.clear()
			d.path.clear()
			d.activity = ""


func _wild_flare(d) -> void:
	var near = _nearest(d, 3)
	if near == null:
		return
	d.say(_pick("wild"))
	if rng.randf() < 0.35:
		d.add_grudge(near, 0.08, "looked at me while my qi was boiling")
		near.add_memory("%s snapped at me for nothing. Qi deviation, they say." % d.short_name(), 0.4)


func _nearest(d, max_dist: int):
	var best = null
	var best_dist := max_dist + 1
	for o in sim.cast:
		if o == d or o.is_down() or o.asleep:
			continue
		var dist: int = absi(o.tile.x - d.tile.x) + absi(o.tile.y - d.tile.y)
		if dist < best_dist:
			best_dist = dist
			best = o
	return best


# ---------------------------------------------------------------- teachers nearby

func is_teacher(d) -> bool:
	return d.rank_level >= 2 or d.role == "prior"


## A senior teaching or meditating close by makes practice go faster and safer.
func teacher_near(d):
	for o in sim.cast:
		if o == d or not is_teacher(o) or o.is_down() or o.asleep or o.fight != null:
			continue
		if o.activity != "teach" and o.activity != "meditate" and o.activity != "lecture":
			continue
		if absi(o.tile.x - d.tile.x) + absi(o.tile.y - d.tile.y) <= 6:
			return o
	return null


func _teach_tick(t, m: float) -> void:
	t.teach_acc += m
	if t.teach_acc < 25.0:
		return
	t.teach_acc = 0.0
	var students: Array = []
	for o in sim.cast:
		if o != t and (o.activity == "train" or o.activity == "breathe" or o.activity == "meditate") \
				and absi(o.tile.x - t.tile.x) + absi(o.tile.y - t.tile.y) <= 8:
			students.append(o)
	if students.is_empty():
		return
	var s = students[rng.randi_range(0, students.size() - 1)]
	var skill: String = "breathing" if s.activity != "train" else ["stance", "striking", "footwork"][rng.randi_range(0, 2)]
	practise(s, skill, 0.012 * (0.5 + float(t.skills.get(skill, 0.5))))
	var r: Dictionary = s.rel_to(t.id)
	Why.shift(s, t, "respect", float(r["respect"]) + 0.04, "taught me")
	var line := _pick("teach")
	t.say(line)
	sim.log_event("%s corrects %s's %s: \"%s\"" % [sim.link(t), sim.link(s), skill, line], true)
	# Now and then a private lesson in one of the teacher's techniques.
	var teachable: Array = t.techniques.filter(func(id): return not s.techniques.has(id) and not by_id[id].get("secret", false) and meets(s, by_id[id], 0.0))
	if not teachable.is_empty() and rng.randf() < 0.15 + 0.2 * t.tv("kindness"):
		var id: String = teachable[rng.randi_range(0, teachable.size() - 1)]
		study(s, id, 0.5, t)
	# And one of the school's fighting techniques, for whoever is sweating over the basics.
	if s.activity == "train" and s.goal_key != "kungfu:lesson" and rng.randf() < 0.3 + 0.3 * t.tv("kindness"):
		var form: Dictionary = Learning.meant(sim, t, s, "")
		if not form.is_empty() and Learning.price(sim, t, s, form) < 0.4:
			Learning.lesson(sim, t, s, form.id)


# ---------------------------------------------------------------- techniques

func meets(d, t: Dictionary, slack: float) -> bool:
	if d.realm < int(t["realm"]):
		return false
	var need: Dictionary = t["need"]
	for k in need.keys():
		if float(d.skills.get(k, 0.0)) + slack < float(need[k]):
			return false
	return true


## Progress toward a technique: a lecture gives about a half, private teaching less. 1.0 = learned.
func study(d, id: String, amount: float, teacher) -> bool:
	if d.techniques.has(id):
		return false
	var t: Dictionary = by_id[id]
	if not meets(d, t, 0.0):
		return false
	var prog: float = float(d.tech_progress.get(id, 0.0)) + amount * (0.6 + 0.6 * d.skills["scripture"] + 0.3 * d.tv("curiosity"))
	d.tech_progress[id] = prog
	if prog >= 1.0:
		learn(d, id, true)
		if teacher != null:
			d.add_memory("%s taught me the %s." % [teacher.short_name(), t["name"]], 0.7)
			d.add_affection(teacher, 0.1, "taught me a technique")
		return true
	return false


func learn(d, id: String, announce: bool) -> void:
	if d.techniques.has(id):
		return
	var t: Dictionary = by_id[id]
	d.techniques.append(id)
	d.tech_progress.erase(id)
	d.evasion += float(t.get("evasion", 0.0))
	if announce:
		sim.log_event("%s has learned the [b]%s[/b] (%s)." % [sim.link(d), t["name"], t["desc"]], true)


## Used by disciple.pick_move: sometimes a fighter reaches for a technique instead of their style.
func pick_technique(d, r: RandomNumberGenerator) -> Dictionary:
	var strikes: Array = []
	for id in d.techniques:
		if by_id.has(id) and by_id[id]["kind"] == "strike":
			strikes.append(by_id[id])
	if strikes.is_empty() or r.randf() > 0.3:
		return {}
	var t: Dictionary = strikes[r.randi_range(0, strikes.size() - 1)]
	var power: float = float(t["power"]) * (1.0 + 0.1 * float(d.realm))
	return {"name": t["name"], "verb": t["verb"], "dmg": t["dmg"], "power": power, "effect": t["effect"], "signature": true}


func tech_names(d) -> Array:
	var out: Array = []
	for id in d.techniques:
		if by_id.has(id):
			out.append(by_id[id]["name"])
	return out


# ---------------------------------------------------------------- goals and plans

func candidates(d, m: float, night: bool, in_chores: bool) -> Array:
	var c: Array = []
	if d.deviation.get("kind", "") == "rampage" and not d.is_down():
		c.append({"key": "rampage", "score": 2.0})
		return c
	if night:
		return c
	var afternoon := m >= 780.0 and m < 1020.0
	var evening := m >= 1095.0 and m < 1250.0
	var free_mult := 0.6 if in_chores else 1.0
	if (afternoon or evening) and d.health() > 0.5 and d.energy > 0.2 and not d.deviation.get("kind", "") in ["wild", "madness"]:
		if d.rank_level >= 1 or d.role == "prior":
			var s: float = 0.25 + 0.3 * d.tv("piety") + 0.2 * d.tv("diligence") + d._jitter("meditate")
			if evening:
				s += 0.15
			elif is_teacher(d):
				s *= 0.7   # afternoons belong to the students
			c.append({"key": "meditate", "score": s * free_mult})
		elif evening:
			# Outer disciples are not taught meditation, but the pious and curious copy what they see.
			c.append({"key": "breathe", "score": (0.1 + 0.3 * d.tv("piety") + 0.2 * d.tv("curiosity") + d._jitter("breathe")) * free_mult})
	if afternoon and is_teacher(d) and d.role != "cook":
		var trainees := 0
		for o in sim.cast:
			if o.activity == "train" or o.activity == "breathe":
				trainees += 1
		if trainees > 0:
			c.append({"key": "teach", "score": (0.3 + 0.3 * d.tv("kindness") + 0.2 * d.tv("diligence") + d._jitter("teach")) * free_mult})
	if (is_teacher(d) or tech_mult(d, "treat") > 1.0) and _patient(d) != null:
		c.append({"key": "treat", "score": 0.9})
	return c


func _patient(healer):
	for o in sim.cast:
		if o == healer or o.is_down() or o.fight != null:
			continue
		if o.deviation.get("kind", "") == "rampage":
			continue
		if o.meridians < 0.6 or o.deviation.get("kind", "") in ["wild", "madness"]:
			if o.treated_day != sim.day():
				return o
	return null


func make_plan(d, key: String) -> Array:
	match key:
		"meditate":
			var c: Vector2i = sim.claim_cushion(d)
			var spot: Vector2i = c if c.x >= 0 else map.WELL_SIDE
			return [{"walk": spot, "text": "Going to meditate"},
				{"act": "meditate", "mins": 40.0 + 20.0 * d.tv("diligence"), "text": "Meditating (%s)" % realm_name(d),
					"done": Callable(self, "_finish_sit").bind(d)}]
		"breathe":
			var spot2: Vector2i = map.WELL_SIDE if rng.randf() < 0.5 else map.random_courtyard_tile(rng)
			return [{"walk": spot2, "text": "Finding a quiet spot"},
				{"act": "breathe", "mins": 30.0, "text": "Copying the seniors' breathing exercises"}]
		"teach":
			var spot3: Vector2i = map.training_spots[(d.id * 3) % map.training_spots.size()] + Vector2i(0, -1)
			if not map.walkable(spot3):
				spot3 = map.BOARD_FRONT
			return [{"walk": spot3, "text": "Walking to the training yard to teach"},
				{"act": "teach", "mins": 45.0, "text": "Watching the disciples train, stick in hand"}]
		"treat":
			var p = _patient(d)
			if p == null:
				return []
			var near: Vector2i = p.tile + Vector2i(1, 0)
			if not map.walkable(near):
				near = p.tile
			return [d._approach_step(near, p, "Going to treat %s" % p.short_name(), 1),
				{"act": "treat", "mins": 15.0, "text": "Pushing qi into %s's back" % p.short_name(),
					"done": Callable(self, "_finish_treat").bind(d, p)}]
		"rampage":
			return [{"call": Callable(self, "_rampage_plan").bind(d)}]
	return []


func _finish_sit(d) -> void:
	sim.release_cushion(d)


func _finish_treat(healer, p) -> void:
	if absi(p.tile.x - healer.tile.x) + absi(p.tile.y - healer.tile.y) > 3:
		return
	var power: float = maxf(tech_mult(healer, "treat"), 1.0) * (0.5 + float(healer.skills.get("breathing", 0.5)))
	p.meridians = minf(1.0, p.meridians + 0.2 * power)
	p.wounds["internal"] = maxf(0.0, float(p.wounds["internal"]) - 0.1 * power)
	p.treated_day = sim.day()
	if p.deviation.get("kind", "") == "wild":
		p.deviation = {}
	elif p.deviation.get("kind", "") == "madness":
		p.deviation["left"] = float(p.deviation["left"]) - 900.0   # needles and herbs shorten it
		sim.log_event("%s sets needles in %s's scalp. The madness loosens its grip a little." % [sim.link(healer), sim.link(p)], true)
	p.add_affection(healer, 0.15, "treated my qi deviation")
	p.add_memory("%s pushed qi into me and untied my meridians." % healer.short_name(), 0.6)
	healer.say(_pick("treat"))
	sim.log_event("%s pushes qi into %s's back. Their meridians settle (%d%%)." % [sim.link(healer), sim.link(p), int(p.meridians * 100.0)], true)


func _rampage_plan(d) -> Array:
	if d.deviation.get("kind", "") != "rampage":
		return []
	var v = _nearest(d, 40)
	if v == null:
		return [{"act": "rage", "mins": 5.0, "text": "Raging at the sky"}]
	var dist: int = absi(v.tile.x - d.tile.x) + absi(v.tile.y - d.tile.y)
	var steps: Array = []
	if dist > 1:
		var near: Vector2i = v.tile
		for off in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			if map.walkable(v.tile + off):
				near = v.tile + off
				break
		steps.append(d._approach_step(near, v, "Rampaging toward %s" % v.short_name(), 1))
	steps.append({"act": "rampage", "mins": 1.0, "text": "Rampaging, eyes like embers",
		"done": Callable(self, "_rampage_strike").bind(d, v)})
	return steps


func _rampage_strike(d, v) -> void:
	if d.deviation.get("kind", "") != "rampage" or d.is_down():
		return
	if absi(v.tile.x - d.tile.x) + absi(v.tile.y - d.tile.y) <= 2 and not v.is_down():
		if rng.randf() < 0.3:
			d.say(_pick("rampage"))
		sim.combat.exchange(d, v, "rampage")
		if not v.is_down() and v.fight == null and v.tv("courage") > 0.55:
			sim.combat.exchange(v, d, "rampage")
		v.mood = maxf(-1.0, v.mood - 0.15)
	# Seniors nearby try to seal the rampager's acupoints.
	for o in sim.cast:
		if o == d or o.is_down() or o.asleep or o.fight != null:
			continue
		if not (is_teacher(o) or (o.fighting > 0.5 and o.tv("courage") > 0.6)):
			continue
		if absi(o.tile.x - d.tile.x) + absi(o.tile.y - d.tile.y) > 4:
			continue
		if sim.roll(o, 0.3 + 0.3 * o.fighting - 0.1 * float(d.realm)):
			o.say(_pick("subdue"))
			o.fame += 0.1
			d.add_memory("%s sealed my acupoints and stopped me." % o.short_name(), 0.8)
			sim.log_event("[b]%s seals %s's acupoints[/b] with two fingers. The rampage ends; %s drops like a sack of rice." % [sim.link(o), sim.link(d), d.given_name], true)
			d.deviation = {"kind": "wild", "left": 90.0, "acc": 0.0}
			d.energy = 0.05
			d.goal_key = ""
			d.plan.clear()
			d.path.clear()
			return


func _pick(kind: String) -> String:
	var options: Array = BARKS.get(kind, ["..."])
	return options[rng.randi_range(0, options.size() - 1)]


# ---------------------------------------------------------------- drawing (placeholder)

## Drawn inside disciple._draw(): meditation glow and the red veins of qi deviation.
static func draw_overlays(d) -> void:
	if d.activity == "meditate":
		d.draw_arc(Vector2(0, 2), 15, 0, TAU, 24, Color(1.0, 0.85, 0.35, 0.35 + 0.25 * clampf(d.qi, 0.0, 1.0)), 2.0)
	if not d.deviation.is_empty():
		var red := Color(1.0, 0.15, 0.1, 0.9)
		d.draw_line(Vector2(-5, -3), Vector2(-3, 6), red, 1.5)
		d.draw_line(Vector2(4, -3), Vector2(6, 5), red, 1.5)
		d.draw_line(Vector2(-2, -2), Vector2(1, -5), red, 1.0)
		d.draw_circle(Vector2(-2.5, -9), 1.4, Color(1.0, 0.55, 0.1))
		d.draw_circle(Vector2(2.5, -9), 1.4, Color(1.0, 0.55, 0.1))
		if d.deviation.get("kind", "") == "rampage":
			d.draw_arc(Vector2.ZERO, 18, 0, TAU, 20, Color(1.0, 0.2, 0.1, 0.7), 3.0)
		elif d.deviation.get("kind", "") == "madness":
			d.draw_arc(Vector2(0, -16), 5, 0, TAU * 0.8, 12, Color(0.8, 0.5, 1.0, 0.9), 1.5)
			d.draw_arc(Vector2(0, -16), 2.5, 0, TAU * 0.8, 8, Color(0.8, 0.5, 1.0, 0.9), 1.2)
	if d.activity == "push_qi":
		d.draw_arc(Vector2(0, 2), 15, 0, TAU, 24, Color(1.0, 0.35, 0.2, 0.5), 2.5)
