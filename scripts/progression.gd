extends RefCounted
## Ranks, jobs, duty rotas, promotions, the head-shaving ordination, and lectures
## (systems-map.md §2, §17, §25; disciple-sprites.md on hair).
##
## The ladder: Outer disciple (chores) -> Inner disciple (a hall and a hall job) -> Core disciple
## (no chores, cultivates and teaches) -> Elder (lectures, examines, officiates).
##
##   * Merit is earned by finishing chores, going to prayer, being praised, listening well at
##     lectures and breaking through. Slacking costs merit.
##   * Each evening the Prior reviews who is ready. Ready disciples are examined next afternoon in the
##     training yard, in front of whoever turns up. Pass, and the Prior ties a new sash on the spot.
##   * Lay disciples keep their own hair. Once an Inner disciple with a vocation is approved, a
##     head-shaving ceremony goes on the board. Friends who come are remembered; friends who don't,
##     too. A god who forbids cutting hair gets a jade crown ceremony instead.
##   * Teachers (Core and Elder) give lectures that teach skills and techniques.
##
## Per-person state lives on the disciple (rank_level, merit, job, ordained, hair...).

const Why = preload("res://scripts/why/why.gd")
const TempleMap = preload("res://scripts/temple_map.gd")
const LectureTopics = preload("res://scripts/elders/lecture_topics.gd")
const Cultivation = preload("res://scripts/cultivation.gd")

const RANKS := ["Outer disciple", "Inner disciple", "Core disciple", "Elder"]
## Sash colours by rank (robe colours stay with the sprite system).
const SASH := [Color(0.62, 0.6, 0.55), Color(0.78, 0.52, 0.18), Color(0.95, 0.72, 0.15), Color(0.6, 0.1, 0.12)]

const DUST_ROOMS := ["buddha_hall", "west_dorm", "east_dorm", "refectory", "woodshed"]
## Outer chores beyond dusting, and the hall jobs Inner disciples take. quota = repetitions.
const JOBS := {
	"dust": {"name": "Dusting", "quota": 0},
	"sweep": {"name": "Sweeping the courtyard", "quota": 10, "mins": 5.0, "act_text": "Sweeping the courtyard, stance low", "bark": "sweep"},
	"water": {"name": "Carrying water", "quota": 6, "mins": 3.0, "act_text": "Carrying two buckets from the well", "bark": "water"},
	"wood": {"name": "Chopping firewood", "quota": 10, "mins": 4.0, "act_text": "Chopping firewood", "bark": "wood"},
	"kitchen": {"name": "Kitchen hand", "quota": 6, "mins": 7.0, "act_text": "Chopping turnips for the cook", "bark": "kitchen"},
	"repair": {"name": "Repairs", "quota": 5, "mins": 9.0, "act_text": "Mending a loose roof tile", "bark": "repair"},
	"patrol": {"name": "Gate and grounds watch", "quota": 8, "mins": 4.0, "act_text": "Watching the grounds", "bark": "patrol"},
	"copy": {"name": "Copying sutras", "quota": 5, "mins": 14.0, "act_text": "Copying a sutra, tongue out", "bark": "copy"},
	"guard": {"name": "Guarding the Hall of Swords", "quota": 6, "mins": 15.0, "act_text": "Standing guard over the famous blades", "bark": "patrol"},
	"herbs": {"name": "Grinding herbs", "quota": 6, "mins": 10.0, "act_text": "Grinding herbs for the Hall of Healing", "bark": "herbs"},
}
const OUTER_JOBS := ["sweep", "water", "wood"]
## Halls an Inner disciple can be sent to, with the job they do there (systems-map.md §2).
const HALLS := [
	{"hall": "Refectory and Gardens", "title": "kitchen hand", "job": "kitchen"},
	{"hall": "Hall of Works", "title": "carpenter's helper", "job": "repair"},
	{"hall": "Hall of Discipline", "title": "gate watcher", "job": "patrol"},
	{"hall": "Scripture Pavilion", "title": "copyist", "job": "copy"},
	{"hall": "Hall of Healing", "title": "herb grinder", "job": "herbs"},
]
const HAIR_STYLES := ["topknot", "ponytail", "buns", "braid", "loose"]
const HAIR_COLORS := [Color(0.08, 0.07, 0.06), Color(0.22, 0.14, 0.08), Color(0.32, 0.22, 0.12)]
const DHARMA_GEN := ["Hui", "Jing", "Miao", "Yuan", "Zhi", "Ding", "Kong", "Xu"]
const DHARMA_SECOND := ["ming", "shan", "de", "xin", "neng", "guang", "yi", "chan", "ran", "jue"]

## Lecture times sit in the afternoon training block; ordination in the Hour of the Monkey (as in the
## design's sample notice), before the duels.
const LECTURE := {"start": 795, "end": 845}
const EXAM := {"start": 870, "end": 915}
const ORDINATION := {"start": 925, "end": 955}
const MY_KINDS := ["lecture", "exam", "ordination"]
# Set in setup() from the temple's own spots (on the hand-made map: (21, 19), (20, 21), (21, 6)).
var EXAM_SPOT := Vector2i(21, 19)
var CANDIDATE_ROW := Vector2i(20, 21)
var KNEEL_SPOT := Vector2i(21, 6)

const LECTURE_TITLES := {
	"breathing": ["On the Breathing of the Turtle", "Where Qi Goes When You Sneeze", "The Dantian Is Not a Soup Pot"],
	"stance": ["The Horse Stance Is a Mountain That Sits", "Why Knees Is Holy"],
	"striking": ["Why the Fist Is Last", "Hitting Without Anger, Mostly"],
	"footwork": ["Walking Without Disturbing Dust", "The Crane Does Not Hurry"],
	"scripture": ["The Sutra of the Patient Broom", "Precepts, and Why Is Not Suggestions", "On Reading Slowly"],
	"strength": ["Carry Water, Carry Heaven", "The Bucket and the Way"],
}

const BARKS := {
	"sweep": ["Sweep left, sweep right. Stance is low.", "Leaves, I am sorry, but you must go."],
	"water": ["Bucket number... I forget. Many.", "Shoulders is crying. Water is not."],
	"wood": ["Hya! Log is split. Log is enlightened.", "Wood, you are my teacher today."],
	"kitchen": ["Turnip, you are a worthy opponent.", "Chop chop. Cook is watching."],
	"repair": ["Roof is fix. Mostly fix.", "Hammer, nail, prayer."],
	"patrol": ["Nothing to report. Except a cat.", "I am watching. Everything. The wall also."],
	"copy": ["Character is crooked. Again.", "Ink is on sutra. Also on face."],
	"herbs": ["Smell is very bitter. Must be healthy.", "Grind, grind. Like time."],
	"lecture": ["Listen well. I will say it only five times.", "Who is sleeping at the back. I see you."],
	"listen": ["(writing very fast)", "Hm. Hm. ...hm?", "(nodding wisely, understanding half)"],
	"doze": ["Zzz... yes, Elder... zzz", "(head falling slowly onto neighbour)"],
	"exam_nerves": ["Legs is shaking. Is part of stance.", "If I fail, I go home and sell tofu."],
	"promoted": ["New sash! Look, look!", "I will not be proud. I am a little proud."],
	"failed": ["Next time. Next time, Heaven.", "Face is gone. Somebody find it, please."],
	"shaved": ["Head is so cold! And so light!", "Goodbye, hair. You were good hair."],
	"came": ["You came to my shaving! I will not forget.", "My friends is here. Hair is not, but friends is."],
}

var sim
var rng: RandomNumberGenerator
var map
var upcoming: Array = []         # {"day": int, "ev": Dictionary}
var fired := {}
var postponed := {}              # event id -> times postponed
var exam_cooldown := {}          # disciple id -> first day they may be examined again
var hair_taboo := false
var lectures_given := 0
var promotions := 0
var ordinations := 0


func setup(s) -> void:
	sim = s
	rng = s.rng
	map = s.map
	EXAM_SPOT = map.walkable_near(map.DUEL_SPOT_A + Vector2i(0, -2))
	CANDIDATE_ROW = map.walkable_near(map.DUEL_SPOT_A + Vector2i(-1, 0))
	KNEEL_SPOT = map.walkable_near(map.PRIOR_SPOT + Vector2i(0, 2))
	var god = sim.get("god")
	if god is Dictionary:
		for t in god.get("taboos", []):
			if "hair" in str(t).to_lower():
				hair_taboo = true
	for d in sim.cast:
		setup_disciple(d)


func setup_disciple(d) -> void:
	d.rank_level = maxi(0, RANKS.find(d.rank))
	if d.role == "prior":
		d.rank_level = 3
	d.sister = d.honorific.ends_with("Sister")
	d.rank_since = 1
	d.merit = rng.randf_range(0.0, 2.0)
	d.hair_color = HAIR_COLORS[rng.randi_range(0, HAIR_COLORS.size() - 1)]
	if d.age >= 50:
		d.hair_color = Color(0.75, 0.75, 0.72)
	d.hair = HAIR_STYLES[rng.randi_range(0, HAIR_STYLES.size() - 1)]
	# Lay students keep their hair (decided). Seniors with a vocation were ordained long ago.
	var ordained: bool = d.role == "prior" or (d.rank_level >= 1 and d.tv("piety") > 0.55)
	if ordained:
		_ordain_quietly(d)
	d.vocation = d.ordained or d.tv("piety") > 0.4 or (d.tv("piety") > 0.25 and rng.randf() < 0.4)


func _ordain_quietly(d) -> void:
	d.ordained = true
	d.hair = "crowned" if hair_taboo else "shaved"
	d.dharma_name = _dharma_name()


func _dharma_name() -> String:
	var gen: String = DHARMA_GEN[int(sim.season_seed) % DHARMA_GEN.size()]
	return gen + DHARMA_SECOND[rng.randi_range(0, DHARMA_SECOND.size() - 1)]


func rank_name(lvl: int) -> String:
	return RANKS[clampi(lvl, 0, RANKS.size() - 1)]


# ---------------------------------------------------------------- the day

## Replaces the slice's dusting-only rotation: outer disciples rotate through dusting and the
## heavier chores; Inner disciples work in their hall; Core disciples and Elders have no chores.
func assign_duties() -> void:
	var outers: Array = sim.cast.filter(func(d): return d.role == "outer" and d.rank_level == 0)
	var slots: Array = []
	for r in DUST_ROOMS:
		slots.append({"job": "dust", "room": r})
	for j in OUTER_JOBS:
		slots.append({"job": j, "room": ""})
	if map.rooms.has("sword_hall"):
		slots.push_front({"job": "guard", "room": "sword_hall"})   # somebody always watches the blades
	var n: int = outers.size()
	if n > 0:
		# Fewer people than slots: drop the extra chores first, then the least-used rooms.
		while slots.size() > n:
			slots.remove_at(slots.size() - 1 if slots.size() > DUST_ROOMS.size() else slots.size() - 1)
		var i := 0
		while slots.size() < n:
			slots.append({"job": "dust", "room": DUST_ROOMS[i % DUST_ROOMS.size()]})
			i += 1
	# Mix the chores up once per Season (same order every day, so it is still a fair rotation);
	# otherwise the first few people dust every room for the first five days.
	var mix := RandomNumberGenerator.new()
	mix.seed = int(sim.season_seed) * 31 + 7
	for k in range(slots.size() - 1, 0, -1):
		var j2 := mix.randi_range(0, k)
		var tmp = slots[k]
		slots[k] = slots[j2]
		slots[j2] = tmp
	for idx in n:
		var slot: Dictionary = slots[(idx + sim.day()) % n]
		var d = outers[idx]
		d.job = slot["job"]
		d.duty_room = slot["room"]
		d.job_count = 0
	for d in sim.cast:
		if d.role == "incense":
			d.job = "dust"
			d.duty_room = "buddha_hall"
		elif d.role == "outer" and d.rank_level == 1:
			d.job = d.hall_job
			d.duty_room = ""
		elif d.role == "outer" and d.rank_level >= 2:
			d.job = ""
			d.duty_room = ""
		elif d.role != "outer":
			if d.role != "incense":
				d.job = ""
		d.job_count = 0


## After every disciple's own new_day(): put today's ceremonies on the schedule and decide lectures.
func new_day() -> void:
	practice_merit.clear()
	var today: int = sim.day()
	sim.notices = sim.notices.filter(func(n): return n.get("kind", "") != "progress" or int(n.get("expires", 0)) >= today)
	var keep: Array = []
	for u in upcoming:
		if int(u["day"]) == today:
			sim.events_today.append(u["ev"])
		elif int(u["day"]) > today:
			keep.append(u)
	upcoming = keep
	_plan_lecture()
	for ev in sim.events_today:
		if MY_KINDS.has(ev["kind"]):
			_decide_attendance(ev)
	sim.notices_version += 1


func _plan_lecture() -> void:
	var teachers: Array = sim.cast.filter(func(d): return (d.rank_level >= 2 or d.role == "prior") and not d.is_down())
	if teachers.is_empty():
		return
	var t = teachers[rng.randi_range(0, teachers.size() - 1)]
	if sim.elder_duties_enabled and t.get("controlled") == true:
		for other in teachers:
			if other.get("controlled") != true:
				t = other
				break
	var chance: float = 0.3 + 0.35 * t.tv("diligence") + 0.15 * t.tv("sociability")
	if rng.randf() > chance:
		return
	var topic := {}
	var cult = sim.cultivation
	var teachable: Array = t.techniques.duplicate()
	if not teachable.is_empty() and rng.randf() < 0.5:
		var id: String = teachable[rng.randi_range(0, teachable.size() - 1)]
		topic = {"tech": id, "title": "Secrets of the %s" % cult.by_id[id]["name"]}
	else:
		var skill: String = LECTURE_TITLES.keys()[rng.randi_range(0, LECTURE_TITLES.size() - 1)]
		var titles: Array = LECTURE_TITLES[skill]
		topic = {"skill": skill, "title": titles[rng.randi_range(0, titles.size() - 1)]}
	var ev := {"id": "lecture_d%d" % sim.day(), "kind": "lecture", "name": "Lecture: %s" % topic["title"],
		"start": LECTURE["start"], "end": LECTURE["end"], "room": "buddha_hall", "teacher": t.id, "topic": topic}
	sim.events_today.append(ev)
	_notice("LECTURE", t.full_title(), "LECTURE. %s will speak on \"%s\". %s, %s.\nInner disciples must come. Outer disciples may listen from the back if they are quiet like mouse." % [t.full_title(), topic["title"], sim.fmt_time(ev["start"]), map.room_name("buddha_hall")], sim.day())
	sim.log_event("%s pins up a notice: a lecture on \"%s\" this afternoon." % [sim.link(t), topic["title"]], true)


func _decide_attendance(ev: Dictionary) -> void:
	for d in sim.cast:
		var go := false
		match ev["kind"]:
			"lecture":
				if d.id == ev["teacher"]:
					go = true
				elif d.role == "cook":
					go = false
				elif d.rank_level >= 1:
					go = rng.randf() < 0.85 + 0.15 * d.tv("diligence")
				else:
					go = rng.randf() < 0.2 + 0.4 * d.tv("curiosity") + 0.2 * d.tv("diligence")
			"exam":
				if ev["candidates"].has(d.id) or d.id == ev["examiner"]:
					go = true
				else:
					var friend := false
					for cid in ev["candidates"]:
						if float(d.rel_to(cid)["affection"]) >= 0.3:
							friend = true
					go = rng.randf() < 0.15 + 0.35 * d.tv("sociability") + (0.4 if friend else 0.0)
			"ordination":
				var cand: int = ev["candidate"]
				if d.id == cand or d.id == ev["officiant"]:
					go = true
				elif d.rank_level >= 2 or d.role == "prior":
					go = true   # Elders must attend ordinations (§25d)
				elif d.role == "cook":
					go = rng.randf() < 0.3
				else:
					var aff: float = d.rel_to(cand)["affection"]
					go = rng.randf() < (0.85 if aff >= 0.3 else 0.2 + 0.4 * d.tv("piety") + 0.2 * d.tv("sociability"))
		d.attending[ev["id"]] = go


## Runs every game minute.
func step(_m: float) -> void:
	var m: float = sim.minute_of_day()
	if m >= 362.0 and _once("prayer_merit"):
		for d in sim.cast:
			if d.done_events.has("prayer"):
				d.merit += 0.3
	if m >= 1062.0 and _once("praise_merit"):
		var best = null
		var best_amt := 0.0
		for id in sim.dust_credit.keys():
			if float(sim.dust_credit[id]) > best_amt:
				best_amt = float(sim.dust_credit[id])
				best = sim.by_id[id]
		if best != null:
			best.merit += 1.0
	if m >= 691.0 and _once("chore_merit"):
		_judge_chores()
	if m >= 1150.0 and _once("review"):
		_evening_review()
	for ev in sim.events_today:
		if ev["kind"] == "lecture" and m >= float(ev["start"]) and m < float(ev["end"]) - 3.0 and _once("speak:%d" % int(m / 4.0)):
			_lecture_speaks(ev)
		if not MY_KINDS.has(ev["kind"]):
			continue
		if m >= float(ev["start"]) and _once("start:" + ev["id"]):
			_on_start(ev)
		# Resolve while attendees are still in place (they stop wanting to attend at end - 3).
		if m >= float(ev["end"]) - 4.0 and _once("end:" + ev["id"]):
			_resolve(ev)


const LECTURE_IMAGES := [
	["Bamboo bending in rain", "the Bamboo in the Rain", "Bamboo bends under the rain, then rises when it passes."],
	["A crooked ladle", "the Crooked Ladle", "A crooked ladle can still carry water all the way to the stove."],
	["A pine branch shedding snow", "the Snow on the Pine", "Watch the pine bend, shed its snow, and slowly stand upright."],
	["Mist hiding a stone bridge", "the Bridge in the Mist", "When mist hides the bridge, the first step matters more than the far shore."],
	["A lantern in a mountain pass", "the Lantern at the Pass", "A single lantern shows enough of the pass for one careful step."],
	["A crane waiting by the reeds", "the Crane Among the Reeds", "The crane stands so quietly the reeds forget it is there."],
	["Tea cooling in a clay cup", "the Cooling Tea", "A cup of tea cools while two friends argue over who should drink first."],
	["A plum branch in winter", "the Winter Plum", "The plum tree flowers before anyone has thought to put away their winter coat."],
	["Rain polishing a roof tile", "the Rain-Washed Tile", "Rain runs over the same roof tile a thousand times and leaves it shining."],
	["A carp below the moon", "the Carp and the Moon", "A carp parts the moon's reflection and the moon comes back together."],
	["A bell fading across the valley", "the Bell Across the Valley", "We can still hear the bell after the hand that rang it has come to rest."],
	["An inkstone worn smooth", "the Worn Inkstone", "An inkstone grows smooth under a patient hand."],
	["A broom beside the gate", "the Broom at the Gate", "Each morning the same broom sweeps a courtyard of new leaves."],
	["An empty bowl after supper", "the Empty Bowl", "The empty bowl has room for tomorrow's rice."],
]
const LECTURE_LESSONS := [
	["Yielding preserves strength", "Yield before your strength is spent, and you will have strength when you need it.", "stance"],
	["Watch before you move", "Watch where the weight settles before you decide where to move.", "footwork"],
	["Patience is practised", "Patience grows through the small tasks we repeat when nobody is watching.", "scripture"],
	["Begin with the breath", "Settle your breath before you try to settle the world around you.", "breathing"],
	["Power comes from balance", "Power starts in a steady base. The hands only carry it the last little way.", "striking"],
]
const LECTURE_PRACTICES := [
	["Hold Bow Stance", "In the yard today, hold Bow Stance and notice where you carry extra tension."],
	["Cross the hall in silence", "Cross the length of this hall and see how few of us can hear your feet."],
	["Copy one line slowly", "Copy one line of scripture tonight. Leave enough room for each stroke."],
	["Count ten breaths", "Before your next chore, stop long enough to count ten steady breaths."],
	["Teach a younger disciple", "Show one younger disciple how to do an ordinary chore. See what they notice that you missed."],
]

func lecture_images() -> Array:
	var draw: Array = range(LECTURE_IMAGES.size())
	var options := RandomNumberGenerator.new()
	options.seed = int(sim.season_seed) ^ (int(sim.day()) * 7187)
	Seeded.shuffle(draw, options)
	return draw.slice(0, 10)


func lecture_title(image: int) -> String:
	var formats := ["On %s", "Lessons from %s", "What We Learn from %s"]
	return formats[(int(sim.day()) + image) % formats.size()] % LECTURE_IMAGES[image][1]


func can_compose_lecture(d, ev: Dictionary) -> bool:
	var now: float = sim.minute_of_day()
	return sim.elder_duties_enabled and sim.elders.is_elder(d) and sim.elders.available(d) and not d.asleep \
		and ev.get("kind") == "lecture" and not ev.has("composed") and not ev.get("resolved", false) \
		and now >= float(ev["start"]) and now < float(ev["end"]) - 12.0 and map.room_at(d.tile) == ev["room"]


func compose_lecture(d, ev: Dictionary, image: int, point: int, practice: int) -> bool:
	if not can_compose_lecture(d, ev) or not lecture_images().has(image) \
		or point < 0 or point >= LECTURE_LESSONS.size() or practice < 0 or practice >= LECTURE_PRACTICES.size():
		return false
	return _deliver_composed_lecture(d, ev, {"title": lecture_title(image), "skill": LECTURE_LESSONS[point][2]},
		[LECTURE_IMAGES[image][2], LECTURE_LESSONS[point][1], LECTURE_PRACTICES[practice][1]])


func lecture_effects(d) -> Array:
	return LectureTopics.options(d, sim.cultivation)


func lecture_effect(d, effect: String) -> Dictionary:
	return LectureTopics.definition(effect, d, sim.cultivation)


func draft_lecture(d, effect: String, image: int, point: int, closing: int) -> Dictionary:
	var data := lecture_effect(d, effect)
	if data.is_empty() or not lecture_images().has(image):
		return {}
	var points: Array = data["points"]
	var closings: Array = data["closings"]
	if point < 0 or point >= points.size() or closing < 0 or closing >= closings.size():
		return {}
	var topic := {"title": lecture_title(image), "effect": effect, "label": data["label"]}
	if data.has("tech"):
		topic["tech"] = data["tech"]
	elif effect in LECTURE_TITLES:
		topic["skill"] = effect
	return {"topic": topic, "lines": [
		LECTURE_IMAGES[image][2],
		LectureTopics.spoken_line(data, points[point]),
		LectureTopics.spoken_line(data, closings[closing]),
	]}


func compose_lecture_effect(d, ev: Dictionary, effect: String, image: int, point: int, closing: int) -> bool:
	if not can_compose_lecture(d, ev):
		return false
	var draft := draft_lecture(d, effect, image, point, closing)
	if draft.is_empty():
		return false
	return _deliver_composed_lecture(d, ev, draft["topic"], draft["lines"])


func _deliver_composed_lecture(d, ev: Dictionary, topic: Dictionary, lines: Array) -> bool:
	var old = sim.by_id.get(ev["teacher"])
	if old != null and old != d and old.goal_key == "attend:" + ev["id"]:
		old._abort()
		old.think_timer = 0.0
	var title: String = topic["title"]
	ev["teacher"] = d.id
	ev["topic"] = topic
	ev["name"] = "Lecture: " + title
	ev["composed"] = {"lines": lines, "said": 0}
	for n in sim.notices:
		if n.get("kind") == "progress" and n.get("title") == "LECTURE" and int(n.get("expires", 0)) == sim.day():
			n["by"] = d.full_title()
			n["text"] = "%s spoke on \"%s\" in the Buddha Hall." % [d.full_title(), title]
	sim.notices_version += 1
	sim.log_event("%s takes the floor to give %s." % [sim.link(d), title], true)
	_say_composed(d, ev)
	return true


func _say_composed(t, ev: Dictionary) -> void:
	var speech: Dictionary = ev["composed"]
	var i: int = speech["said"]
	if i >= speech["lines"].size():
		return
	var line: String = speech["lines"][i]
	speech["said"] += 1
	t.say(line)
	sim.log_event("%s says, \"%s\"" % [sim.link(t), line], true)


const LECTURE_SPEECH := [
	"\"Breath first. The sword, the brush and the broom all start with breath.\"",
	"\"A student who is certain has stopped learning. Sit lower.\"",
	"\"Again: %s. Listen to what I do not say.\"",
	"\"The old masters wrote it down so you would not have to suffer finding it out. Suffer anyway, but read first.\"",
	"\"Pain is the cheapest teacher and the most expensive. Choose a cheaper one.\"",
	"\"On %s: three mistakes, and you will make all three. I did.\"",
	"\"Who is sleeping? No one? Good. The fan stays in my sleeve.\"",
]


## The teacher actually lectures: a line every few minutes, heard by anyone in the hall.
func _lecture_speaks(ev: Dictionary) -> void:
	var t = sim.by_id.get(ev["teacher"])
	if t == null or t.is_down() or map.room_at(t.tile) != ev["room"]:
		return
	if ev.has("composed"):
		_say_composed(t, ev)
		return
	if sim.elder_duties_enabled and t.get("controlled") == true:
		return
	var line: String = LECTURE_SPEECH[rng.randi_range(0, LECTURE_SPEECH.size() - 1)]
	if "%s" in line:
		line = line % ev["topic"]["title"]
	t.say(line.trim_prefix("\"").trim_suffix("\""))
	var p = sim.mode.player if sim.get("mode") != null else null
	if p != null and map.room_at(p.tile) == ev["room"] and sim.ui != null:
		sim.ui.toast("%s: %s" % [t.full_title(), line], 6.0)


## True while a lecture is on and this person is sitting through it (not the teacher):
## ambient chatter and barks are held back so the lecture can be heard.
func lecture_hush(d) -> bool:
	var m: float = sim.minute_of_day()
	for ev in sim.events_today:
		if ev["kind"] != "lecture" or m < float(ev["start"]) or m >= float(ev["end"]):
			continue
		if d.id == ev["teacher"]:
			return false
		return d.goal_key == "attend:" + ev["id"] or map.room_at(d.tile) == ev["room"]
	return false


func _once(key: String) -> bool:
	var k := "%d:%s" % [sim.day(), key]
	if fired.has(k):
		return false
	fired[k] = true
	return true


func _judge_chores() -> void:
	var slackers: Array = []
	for d in sim.cast:
		if d.job == "":
			continue
		if d.chores_done:
			d.merit += 1.0
		else:
			d.merit = maxf(0.0, d.merit - 0.5)
			slackers.append(d)
	if not slackers.is_empty() and rng.randf() < 0.5:
		var who = slackers[rng.randi_range(0, slackers.size() - 1)]
		sim.log_event("The Prior notes that %s's %s is not finished. Merit is lost." % [sim.link(who), JOBS[who.job]["name"].to_lower()], true)


# ---------------------------------------------------------------- jobs

func job_text(d) -> String:
	if d.job == "":
		return "no chores (free to cultivate)" if d.rank_level >= 2 else "no chores"
	if d.job == "dust":
		return "Dusting the %s" % map.room_name(d.duty_room)
	var j: Dictionary = JOBS[d.job]
	return "%s (%d/%d)" % [j["name"], d.job_count, j["quota"]]


## One repetition of a chore or hall job: walk, work, count. disciple.gd calls this for every job
## except dusting, which keeps the slice's own dust plan.
func plan_job(d) -> Array:
	if not JOBS.has(d.job) or d.job == "dust":
		return []
	var j: Dictionary = JOBS[d.job]
	if d.job_count >= int(j["quota"]):
		if not d.chores_done:
			d.chores_done = true
			sim.log_event("%s finishes %s." % [sim.link(d), j["name"].to_lower()], true)
		return []
	var done := Callable(self, "_job_rep").bind(d)
	return steps_for(d, d.job, done)


## The steps of one repetition of a chore. done runs when the repetition counts.
func steps_for(d, job: String, done: Callable) -> Array:
	var j: Dictionary = JOBS[job]
	var mins: float = float(j["mins"]) * (1.3 - 0.5 * d.tv("diligence"))
	match job:
		"water":
			# Two full buckets are heavy: the walk back is slow until strength catches up.
			var k = sim.kitchen
			return [{"walk": map.WELL_SIDE, "text": "Fetching water from the well"},
				{"act": "job", "mins": 2.0, "text": "Drawing water", "done": func(): d.burden = "water"},
				{"walk": k.VAT_SPOT if k != null else map.REFECTORY_ENTRY, "text": "Staggering back with two full buckets"},
				{"act": "job", "mins": mins, "text": j["act_text"], "bark": j["bark"], "done": func():
					d.burden = ""
					if k != null:
						k.water = minf(k.VAT_MAX, k.water + 2.0)
					done.call()}]
		"wood":
			return wood_steps(d, mins, j, done)
		"kitchen":
			return [{"walk": map.spot_in(["refectory"], Vector2i(9, 26)), "text": "Reporting to the kitchen"},
				{"act": "job", "mins": mins, "text": j["act_text"], "bark": j["bark"], "done": done}]
		"guard":
			return [{"walk": map.spot_in(["sword_hall"], map.random_courtyard_tile(rng), d.job_count % 3), "text": "Going to stand guard in the Hall of Swords"},
				{"act": "job", "mins": mins, "text": j["act_text"], "bark": j["bark"], "done": done}]
		"herbs":
			return [{"walk": map.spot_in(["healing_hall", "medicine_hall", "refectory"], Vector2i(4, 27)), "text": "Going to grind herbs"},
				{"act": "job", "mins": mins, "text": j["act_text"], "bark": j["bark"], "done": done}]
		"copy":
			return [{"walk": map.spot_in(["scripture_pavilion", "buddha_hall"], Vector2i(16, 8) + Vector2i(d.job_count % 2, 0), d.job_count % 2), "text": "Fetching brush and paper"},
				{"act": "job", "mins": mins, "text": j["act_text"], "bark": j["bark"], "done": done}]
	# sweep, patrol, repair: somewhere in the courtyard
	return [{"walk": map.random_courtyard_tile(rng), "text": j["name"]},
		{"act": "job", "mins": mins, "text": j["act_text"], "bark": j["bark"], "done": done}]


## Splitting wood, one log at a time: axe from its peg (first time), a log from the pile, onto
## the stump, split, then the halves into the basket. Each log in the basket counts.
func wood_steps(d, mins: float, j: Dictionary, done: Callable) -> Array:
	var k = sim.kitchen
	var steps: Array = []
	var g = sim.get("gear")
	if g != null and not g.holding(d, "hatchet"):
		steps.append_array(g.plan_fetch(d, "hatchet"))   # the hatchet lives in the tool chest
	steps.append({"walk": k.LOG_SPOT, "text": "Going for a log"})
	steps.append({"act": "job", "mins": 1.0, "text": "Picking up a log", "face": k.LOG_SPOT + Vector2i(0, 1)})
	steps.append({"walk": k.CHOP_SPOT, "text": "Carrying a log to the stump"})
	steps.append({"act": "job", "mins": 1.0, "text": "Setting the log on the stump", "face": k.CHOP_SPOT + Vector2i(0, 1)})
	steps.append({"act": "chop", "mins": mins, "text": j["act_text"], "bark": j["bark"], "face": k.CHOP_SPOT + Vector2i(0, 1)})
	steps.append({"walk": k.BASKET_SPOT, "text": "Carrying split wood to the basket"})
	steps.append({"act": "job", "mins": 1.0, "text": "Stacking split wood in the basket", "face": k.BASKET_SPOT + Vector2i(0, 1),
		"done": func():
			k.split_wood += 1.0
			done.call()})
	return steps


func _job_rep(d) -> void:
	d.job_count += 1


# ---------------------------------------------------------------- promotions and ordination

func _examiner():
	var best = null
	for d in sim.cast:
		if d.is_down():
			continue
		if d.role == "prior":
			return d
		if best == null or d.rank_level > best.rank_level:
			best = d
	return best if best != null and best.rank_level >= 2 else null


func _avg(d, keys: Array) -> float:
	var s := 0.0
	for k in keys:
		s += float(d.skills.get(k, 0.0))
	return s / float(keys.size())


func exam_skills(lvl: int) -> Array:
	match lvl:
		0:
			return ["stance", "strength", "striking"]
		1:
			return ["footwork", "breathing", "striking"]
	return ["scripture", "breathing", "striking"]


## Ready for the next rank? (the Prior's judgement, before the exam itself)
func ready_for_exam(d) -> bool:
	if d.role != "outer" or d.rank_level >= 3:
		return false
	if sim.day() - d.rank_since < 2 or int(exam_cooldown.get(d.id, 0)) > sim.day():
		return false
	var avg: float = _avg(d, exam_skills(d.rank_level))
	match d.rank_level:
		0:
			return d.merit >= 5.0 and avg >= 0.27
		1:
			return d.merit >= 9.0 and avg >= 0.4 and (d.realm >= 2 or (d.realm == 1 and d.layer >= 4)) and not d.techniques.is_empty()
		2:
			return d.merit >= 15.0 and avg >= 0.55 and d.realm >= 2
	return false


const RANK_NAMES := ["Outer disciple", "Inner disciple", "Core disciple", "Elder"]
const PRACTICE_MERIT := 0.15        # a finished training, breathing or meditation session
const PRACTICE_MERIT_DAY := 0.6     # at most this much a day from practice
var practice_merit := {}            # disciple id -> merit from practice today


## Merit for practice: the Prior notices who trains in their free time (capped per day).
func on_practice(d) -> void:
	if sim.get("elders") != null and sim.elders.drill_active():
		return   # a called drill has its own reward
	var got: float = float(practice_merit.get(d.id, 0.0))
	if got >= PRACTICE_MERIT_DAY:
		return
	practice_merit[d.id] = got + PRACTICE_MERIT
	d.merit += PRACTICE_MERIT


## What the next rank asks of you, for the player's goal line and sheet.
## {next, rows: [{label, have, need, done}], ready, waiting}
func path_status(d) -> Dictionary:
	if d.role != "outer" or d.rank_level >= 3:
		return {}
	var lvl: int = d.rank_level
	var need_merit: float = [5.0, 9.0, 15.0][lvl]
	var need_skill: float = [0.27, 0.4, 0.55][lvl]
	var keys: Array = exam_skills(lvl)
	var cult = sim.cultivation
	var names: Array = []
	for k in keys:
		names.append(cult.SKILL_NAMES[k])
	var rows: Array = [
		{"label": "Merit", "have": d.merit, "need": need_merit, "done": d.merit >= need_merit},
		{"label": "/".join(PackedStringArray(names)), "have": floorf(_avg(d, keys) * Cultivation.SKILL_DISPLAY), "need": roundf(need_skill * Cultivation.SKILL_DISPLAY), "done": _avg(d, keys) >= need_skill},
		{"label": "Days at this rank", "have": float(sim.day() - d.rank_since), "need": 2.0, "done": sim.day() - d.rank_since >= 2},
	]
	if lvl == 1:
		var deep: bool = d.realm >= 2 or (d.realm == 1 and d.layer >= 4)
		rows.append({"label": "Qi Condensation layer 4", "have": float(d.layer if d.realm == 1 else (9 if d.realm >= 2 else 0)), "need": 4.0, "done": deep})
		rows.append({"label": "A technique", "have": float(d.techniques.size()), "need": 1.0, "done": not d.techniques.is_empty()})
	elif lvl == 2:
		rows.append({"label": "Foundation realm", "have": float(d.realm), "need": 2.0, "done": d.realm >= 2})
	return {"next": RANK_NAMES[lvl + 1], "rows": rows, "ready": ready_for_exam(d), "waiting": _scheduled_for(d.id)}


## One line for the HUD: "Next: Inner disciple · Merit 3.2/5 · Stance/Strength/Striking 21/27 ..."
func path_line(d) -> String:
	var ps: Dictionary = path_status(d)
	if ps.is_empty():
		return ""
	if ps["waiting"]:
		return "Next: %s · your examination is posted on the board" % ps["next"]
	var bits: Array = []
	for r in ps["rows"]:
		if r["label"] == "Days at this rank" and r["done"]:
			continue
		var mark := "✓ " if r["done"] else ""
		var fmt := "%s%s %.1f/%d" if r["label"] == "Merit" else "%s%s %d/%d"
		bits.append(fmt % [mark, r["label"], r["have"], int(r["need"])])
	var tail := "  (ready: the Prior will post your exam)" if ps["ready"] else ""
	return "Next: %s · %s%s" % [ps["next"], " · ".join(PackedStringArray(bits)), tail]


func ready_for_ordination(d) -> bool:
	return not d.ordained and d.vocation and d.rank_level >= 1 and sim.day() - d.rank_since >= 1


func _scheduled_for(id: int) -> bool:
	for u in upcoming:
		var ev: Dictionary = u["ev"]
		if ev.get("candidates", []).has(id) or ev.get("candidate", -1) == id:
			return true
	return false


## Each evening the Prior (or the most senior person standing) decides who is ready.
func _evening_review() -> void:
	var ex = _examiner()
	if ex == null:
		return
	var tomorrow: int = sim.day() + 1
	var cands: Array = []
	var escorts = sim.elders.escorts
	var candidates_for_review: Array = sim.cast
	if escorts != null and not escorts.recommended.is_empty():
		candidates_for_review = sim.cast.filter(func(d): return escorts.is_recommended(d.id))
		candidates_for_review.append_array(sim.cast.filter(func(d): return not escorts.is_recommended(d.id)))
	for d in candidates_for_review:
		if cands.size() == 2:
			break
		if _scheduled_for(d.id) or not ready_for_exam(d):
			continue
		if escorts != null and escorts.is_recommended(d.id):
			escorts.recommended.erase(d.id)
			cands.append(d.id)
		elif sim.roll(ex, 0.6 + 0.1 * float(ex.rel_to(d.id)["respect"])):
			cands.append(d.id)
	if not cands.is_empty():
		var ev := {"id": "exam_d%d" % tomorrow, "kind": "exam", "name": "Rank examination",
			"start": EXAM["start"], "end": EXAM["end"], "room": "courtyard", "candidates": cands, "examiner": ex.id}
		upcoming.append({"day": tomorrow, "ev": ev})
		var names: Array = []
		for cid in cands:
			var c = sim.by_id[cid]
			names.append("%s (for %s)" % [c.full_title(), rank_name(c.rank_level + 1)])
			c.add_memory("The Prior put my name up for the rank examination.", 0.7)
		_notice("EXAMINATION", ex.full_title(), "NOTICE. Tomorrow, %s, Training Yard: rank examination of %s. Examiner: %s.\nCandidates please to sleep early. Is not allowed to bring snacks." % [sim.fmt_time(ev["start"]), ", ".join(PackedStringArray(names)), ex.full_title()], tomorrow)
		sim.log_event("%s posts tomorrow's rank examination: %s." % [sim.link(ex), ", ".join(PackedStringArray(names))], true)
	for d in sim.cast:
		if not ready_for_ordination(d) or _scheduled_for(d.id):
			continue
		if not sim.roll(ex, 0.5 + 0.3 * d.tv("piety")):
			continue
		_schedule_ordination(d, ex, tomorrow)
		break


func _schedule_ordination(d, ex, on_day: int) -> void:
	var ev := {"id": "ordination_%d_d%d" % [d.id, on_day], "kind": "ordination",
		"name": ("Jade-crown ceremony of %s" if hair_taboo else "Head-shaving of %s") % d.short_name(),
		"start": ORDINATION["start"], "end": ORDINATION["end"], "room": "buddha_hall", "candidate": d.id, "officiant": ex.id}
	upcoming.append({"day": on_day, "ev": ev})
	var text: String
	if hair_taboo:
		text = "NOTICE. Disciple %s will receive the jade crown and become true %s. (The god is not like scissors. Hair stays, vow is same.) %s, %s. All are invite to witness." % [d.short_name(), "nun" if d.sister else "monk", sim.fmt_time(ev["start"]), map.room_name("buddha_hall")]
	else:
		text = "NOTICE. Disciple %s will be shave %s head and become true %s. %s (Hour of the Monkey), %s. All are invite to witness. Please not to be late, the razor is wait for nobody." % [d.short_name(), "her" if d.sister else "his", "nun" if d.sister else "monk", sim.fmt_time(ev["start"]), map.room_name("buddha_hall")]
	_notice("ORDINATION", ex.full_title(), text, on_day)
	d.add_memory("I will be ordained. My hair is counting its days.", 0.8)
	sim.log_event("%s approves %s for ordination; the ceremony is posted for Day %d." % [sim.link(ex), sim.link(d), on_day], true)


func promote(d, by) -> void:
	d.rank_level += 1
	d.rank = rank_name(d.rank_level)
	d.rank_since = sim.day()
	d.merit = maxf(0.0, d.merit - 4.0)
	promotions += 1
	var extra := ""
	if d.rank_level == 3:
		d.honorific = "Elder"
	elif d.rank_level >= 1:
		d.honorific = "Senior Sister" if d.sister else "Senior Brother"
	if d.rank_level == 1:
		var hall := _choose_hall(d)
		d.hall = "%s (%s)" % [hall["hall"], hall["title"]]
		d.hall_job = hall["job"]
		extra = " and is sent to the %s as %s" % [hall["hall"], hall["title"]]
	elif d.rank_level == 2:
		d.hall_job = ""
		extra = ", free of chores to cultivate and teach"
	d.face += 0.2
	d.mood = minf(1.0, d.mood + 0.5)
	d.say(_pick("promoted"))
	d.add_memory("Became %s. The sash is %s." % [d.rank, ["grey", "ochre", "saffron", "deep red"][clampi(d.rank_level, 0, 3)]], 1.0)
	sim.conversations.news.happened("promotion", [d.id], d.tile)
	sim.log_event("[b]Promotion![/b] %s ties a new sash on %s, who is now [b]%s[/b]%s." % [sim.link(by), sim.link(d), d.rank, extra], true)
	_notice("PROMOTION", by.full_title(), "NOTICE. %s %s pass the examination and is now %s. From today please to call %s \"%s\"." % [d.surname, d.given_name, d.rank, "her" if d.sister else "him", d.honorific], sim.day() + 1)
	# Rivals take it badly (systems-map.md §13).
	for o in sim.cast:
		if o == d:
			continue
		var g: float = o.rel_to(d.id)["grudge"]
		if o.tv("pride") > 0.6 and g > 0.1:
			o.add_grudge(d, 0.1, "was promoted over me")
		elif float(o.rel_to(d.id)["affection"]) >= 0.3:
			o.mood = minf(1.0, o.mood + 0.1)


func _choose_hall(d) -> Dictionary:
	var best: Dictionary = HALLS[0]
	var best_s := -INF
	for h in HALLS:
		var s := rng.randf() * 0.15
		match h["job"]:
			"kitchen":
				s += d.tv("kindness") * 0.5 + float(d.skills["strength"])
			"repair":
				s += float(d.skills["strength"]) + float(d.skills["striking"]) * 0.5
			"patrol":
				s += d.tv("courage") * 0.4 + d.tv("honesty") * 0.3 + float(d.skills["footwork"])
			"copy":
				s += d.tv("curiosity") * 0.5 + float(d.skills["scripture"])
			"herbs":
				s += d.tv("kindness") * 0.3 + float(d.skills["breathing"]) * 0.5 + float(d.skills["scripture"]) * 0.5
		if s > best_s:
			best_s = s
			best = h
	return best


func ordain(d, by) -> void:
	d.ordained = true
	d.dharma_name = _dharma_name()
	ordinations += 1
	sim.conversations.news.happened("ordination", [d.id], d.tile)
	if hair_taboo:
		d.hair = "crowned"
		sim.log_event("[b]Ordination![/b] %s binds %s's hair in a jade crown, since the god forbids the razor. Their dharma name is [b]%s[/b]." % [sim.link(by), sim.link(d), d.dharma_name], true)
	else:
		d.hair = "shaved"
		sim.log_event("[b]Ordination![/b] %s's razor goes snick, snick. %s's hair falls on the floor of the %s. Six incense dots are burned. Their dharma name is [b]%s[/b]." % [sim.link(by), sim.link(d), map.room_name("buddha_hall"), d.dharma_name], true)
	d.say(_pick("shaved"))
	d.mood = minf(1.0, d.mood + 0.5)
	d.face += 0.1
	d.merit += 1.0
	d.add_memory("Was ordained. My dharma name is %s." % d.dharma_name, 1.0)
	d.queue_redraw()


# ---------------------------------------------------------------- events

func candidates(d, m: float) -> Array:
	var c: Array = []
	for ev in sim.events_today:
		if not MY_KINDS.has(ev["kind"]) or not d.attending.get(ev["id"], false):
			continue
		if d.done_events.has(ev["id"]) or ev.get("resolved", false):
			continue
		var lead: float = d.lead_minutes + d._travel_minutes(ev["room"])
		if m >= float(ev["start"]) - lead and m < float(ev["end"]) - 3.0:
			var principal := _is_principal(d, ev)
			c.append({"key": "attend:" + ev["id"], "score": 1.0 if principal else 0.93})
	return c


func _is_principal(d, ev: Dictionary) -> bool:
	match ev["kind"]:
		"lecture":
			return d.id == ev["teacher"]
		"exam":
			return d.id == ev["examiner"] or ev["candidates"].has(d.id)
		"ordination":
			return d.id == ev["candidate"] or d.id == ev["officiant"]
	return false


## disciple.gd _plan_event hands our kinds of event here.
func plan_event(d, ev: Dictionary) -> Array:
	var done := Callable(self, "_finish_attend").bind(d, ev)
	match ev["kind"]:
		"lecture":
			if d.id == ev["teacher"]:
				return [{"walk": map.PRIOR_SPOT, "text": "Walking to give a lecture"},
					{"act": "lecture", "until": ev["end"], "text": "Lecturing on \"%s\"" % ev["topic"]["title"], "bark": "lecture", "done": done}]
			return _sit_in_hall(d, "Walking to the lecture", {"act": "listen", "until": ev["end"], "text": "Listening to the lecture", "done": done})
		"exam":
			if d.id == ev["examiner"]:
				return [{"walk": EXAM_SPOT, "text": "Walking out to examine"},
					{"act": "examine", "until": ev["end"], "text": "Examining the candidates", "done": done}]
			var i: int = ev["candidates"].find(d.id)
			if i >= 0:
				return [{"walk": map.walkable_near(CANDIDATE_ROW + Vector2i(i, 0)), "text": "Walking to the examination, legs shaking"},
					{"act": "exam", "until": ev["end"], "text": "Being examined: forms, stance, a broken brick", "done": done}]
			return [{"walk": sim.duel_watch_spot(d), "text": "Going to watch the examination"},
				{"act": "watch", "until": ev["end"], "text": "Watching the examination", "done": done}]
		"ordination":
			if d.id == ev["officiant"]:
				return [{"walk": map.PRIOR_SPOT, "text": "Fetching the razor"},
					{"act": "officiate", "until": ev["end"], "text": "Officiating at the ordination", "done": done}]
			if d.id == ev["candidate"]:
				return [{"walk": KNEEL_SPOT, "text": "Walking to be ordained"},
					{"act": "kneel", "until": ev["end"], "text": "Kneeling before the altar", "done": done}]
			return _sit_in_hall(d, "Going to witness the ordination", {"act": "witness", "until": ev["end"], "text": "Witnessing the ordination", "done": done})
	return []


func _sit_in_hall(d, walk_text: String, act: Dictionary) -> Array:
	var c: Vector2i = sim.claim_cushion(d)
	var spot: Vector2i = c
	if c.x < 0:
		spot = Vector2i(17 + d.id % 10, 8)
	return [{"walk": spot, "text": walk_text}, act]


func _finish_attend(d, ev: Dictionary) -> void:
	d.done_events[ev["id"]] = true
	sim.release_cushion(d)


func _present(d, ev: Dictionary) -> bool:
	# The player attends by being in the room and standing still, not by an AI goal.
	if d.get("controlled") == true:
		return not d.is_down() and not d.is_stepping() and ev.has("room") and map.room_at(d.tile) == ev["room"]
	return d.goal_key == "attend:" + ev["id"] and d.path.is_empty() and d.activity != "" and not d.is_down()


func _attendees(ev: Dictionary) -> Array:
	return sim.cast.filter(func(o): return _present(o, ev))


func _on_start(ev: Dictionary) -> void:
	match ev["kind"]:
		"lecture":
			sim.log_event("The wooden fish knocks: [b]%s[/b] begins in the %s." % [ev["name"], map.room_name("buddha_hall")], true)
		"exam":
			sim.log_event("[b]The rank examination[/b] begins in the Training Yard.", true)
		"ordination":
			var blocker := ""
			var cand = sim.by_id[ev["candidate"]]
			if sim.combat.beast_active():
				blocker = "beast in courtyard"
			elif cand.is_down():
				blocker = "candidate is lie on the ground"
			if blocker != "":
				_postpone(ev, blocker)
				return
			sim.log_event("A bell, then silence: %s's [b]ordination[/b] begins in the %s." % [sim.link(cand), map.room_name("buddha_hall")], true)


func _postpone(ev: Dictionary, why: String) -> void:
	ev["resolved"] = true
	var n: int = int(postponed.get(ev["id"], 0)) + 1
	var cand = sim.by_id[ev["candidate"]]
	var ex = _examiner()
	if n > 2 or ex == null:
		_notice("CANCELLED", "the Prior", "NOTICE. Ordination of %s is cancel. Heaven is not agree this week." % cand.short_name(), sim.day())
		sim.log_event("The ordination of %s is cancelled." % sim.link(cand), true)
		return
	_notice("POSTPONED", "the Prior", "NOTICE. Shaving is delay. Because of %s. Sorry. Tomorrow same time." % why, sim.day() + 1)
	sim.log_event("The ordination of %s is postponed (%s)." % [sim.link(cand), why], true)
	var ev2: Dictionary = ev.duplicate(true)
	ev2["resolved"] = false
	ev2["id"] = "ordination_%d_d%d" % [cand.id, sim.day() + 1]
	postponed[ev2["id"]] = n
	upcoming.append({"day": sim.day() + 1, "ev": ev2})


func _resolve(ev: Dictionary) -> void:
	if ev.get("resolved", false):
		return
	ev["resolved"] = true
	match ev["kind"]:
		"lecture":
			_resolve_lecture(ev)
		"exam":
			_resolve_exam(ev)
		"ordination":
			_resolve_ordination(ev)


func _resolve_lecture(ev: Dictionary) -> void:
	var t = sim.by_id[ev["teacher"]]
	var here := _attendees(ev)
	if sim.elder_duties_enabled and t.get("controlled") == true and not ev.has("composed"):
		sim.log_event("%s did not give the lecture. The students disperse." % sim.link(t), true)
		return
	if not here.has(t):
		sim.log_event("%s never arrives for the lecture. The students meditate on patience." % sim.link(t), true)
		return
	lectures_given += 1
	var topic: Dictionary = ev["topic"]
	var cult = sim.cultivation
	var listeners: Array = here.filter(func(o): return o != t)
	if topic.has("effect"):
		listeners = listeners.filter(func(o): return not o.asleep and map.room_at(o.tile) == ev["room"])
	var best = null
	var best_s := -INF
	for s in listeners:
		if s.energy < 0.2 or rng.randf() < 0.12 * (1.0 - s.tv("diligence")):
			s.say(_pick("doze"))
			s.face -= 0.05
			sim.log_event("%s dozes off during the lecture. %s raps them on the head with a fan." % [sim.link(s), sim.link(t)], true)
			continue
		s.merit += 0.5
		if topic.has("skill"):
			cult.practise(s, topic["skill"], 0.03 * (0.5 + float(t.skills.get(topic["skill"], 0.5))))
		if topic.has("tech"):
			if cult.study(s, topic["tech"], 0.55, t):
				s.add_memory("Learned the %s at %s's lecture." % [cult.by_id[topic["tech"]]["name"], t.short_name()], 0.7)
		match topic.get("effect", ""):
			"morale":
				s.mood = minf(1.0, s.mood + 0.18)
				if s.mind != null:
					s.mind.feel("joy", 0.30)
			"calm":
				if s.mind != null:
					s.mind.feel("fear", -0.35)
					s.mind.feel("anger", -0.35)
		var r: Dictionary = s.rel_to(t.id)
		Why.shift(s, t, "respect", float(r["respect"]) + 0.03, "gave a lecture I sat through")
		var sc: float = s.tv("curiosity") + rng.randf() * 0.5
		if sc > best_s:
			best_s = sc
			best = s
	if best != null:
		best.merit += 1.0
		var rr: Dictionary = t.rel_to(best.id)
		Why.shift(t, best, "respect", float(rr["respect"]) + 0.1, "listened best at my lecture")
		best.add_memory("Asked a question at the lecture and %s nodded at me." % t.short_name(), 0.6)
		sim.log_event("%s asks a sharp question at the end. %s nods slowly; %s has caught an Elder's eye." % [sim.link(best), sim.link(t), best.given_name], true)
	sim.log_event("%s's lecture ends. %d listened." % [sim.link(t), listeners.size()], true)


func _resolve_exam(ev: Dictionary) -> void:
	var ex = sim.by_id[ev["examiner"]]
	var here := _attendees(ev)
	if not here.has(ex):
		sim.log_event("The examiner never comes. The candidates stand in the yard until their legs give up.", true)
		for cid in ev["candidates"]:
			exam_cooldown[cid] = sim.day() + 1
		return
	var spectators: Array = here.filter(func(o): return o != ex and not ev["candidates"].has(o.id))
	for cid in ev["candidates"]:
		var d = sim.by_id[cid]
		if not here.has(d):
			exam_cooldown[cid] = sim.day() + 1
			d.merit = maxf(0.0, d.merit - 1.0)
			sim.log_event("%s does not appear for their examination. The Prior writes something in a small book." % sim.link(d), true)
			continue
		if rng.randf() < 0.3:
			d.say(_pick("exam_nerves"))
		var avg: float = _avg(d, exam_skills(d.rank_level))
		var score: float = avg + 0.1 * d.mood + rng.randf_range(-0.1, 0.1) - (1.0 - d.tv("courage")) * 0.06 + 0.03 * spectators.size() * (d.tv("pride") - 0.5)
		var need: float = [0.27, 0.4, 0.55][clampi(d.rank_level, 0, 2)]
		if sim.roll(d, 0.5 + (score - need) * 3.0):
			promote(d, ex)
			for o in spectators:
				Why.shift(o, d, "respect", float(o.rel_to(d.id)["respect"]) + 0.08, "I watched them pass their examination")
				if float(d.rel_to(o.id)["affection"]) >= 0.3:
					d.add_affection(o, 0.08, "came to see my examination")
		else:
			exam_cooldown[cid] = sim.day() + 2
			d.merit = maxf(0.0, d.merit - 2.0)
			d.face -= 0.1 + 0.02 * spectators.size()
			d.mood = maxf(-1.0, d.mood - 0.4)
			d.say(_pick("failed"))
			d.add_memory("Failed the rank examination in front of %d people." % spectators.size(), 0.8)
			sim.conversations.news.happened("exam_failed", [d.id], d.tile)
			sim.log_event("%s fails the examination. %s shakes their head: \"Not yet.\"" % [sim.link(d), sim.link(ex)], true)
			for o in spectators:
				if o.tv("kindness") < 0.3 and float(o.rel_to(d.id)["grudge"]) > 0.1:
					d.add_grudge(o, 0.1, "smirked when I failed my examination")


func _resolve_ordination(ev: Dictionary) -> void:
	var cand = sim.by_id[ev["candidate"]]
	var off = sim.by_id[ev["officiant"]]
	var here := _attendees(ev)
	if not here.has(cand) or not here.has(off):
		var why := "candidate is not come" if not here.has(cand) else "Elder is not come"
		_postpone(ev, why)
		return
	ordain(cand, off)
	var came: Array = []
	for o in here:
		if o == cand or o == off:
			continue
		came.append(o)
		cand.add_affection(o, 0.12, "came to my ordination")
		o.add_affection(cand, 0.05, "I saw them ordained")
		if float(cand.rel_to(o.id)["affection"]) >= 0.3:
			o.add_memory("Went to %s's ordination." % cand.short_name(), 0.4)
	if not came.is_empty():
		cand.say(_pick("came"))
		var nm: Array = came.map(func(o): return o.short_name())
		cand.add_memory("These came to my shaving: %s. I will not forget." % ", ".join(PackedStringArray(nm)), 0.8)
	# Not attending is noticed too, especially by close friends (systems-map.md §25e).
	for o in sim.cast:
		if o == cand or came.has(o) or o == off or o.is_down():
			continue
		if float(cand.rel_to(o.id)["affection"]) >= 0.3:
			cand.add_grudge(o, 0.06, "did not come to my ordination")
	_notice("ORDAINED", off.full_title(), "NOTICE. %s is now ordained, dharma name %s. %d came to witness. Hair is available for anyone who need a brush." % [cand.short_name(), cand.dharma_name, came.size()], sim.day() + 1)


# ---------------------------------------------------------------- board and inspect

func _notice(title: String, by: String, text: String, expires: int) -> void:
	sim.notices.append({"kind": "progress", "title": title, "by": by, "text": text, "expires": expires})
	sim.notices_version += 1


## The duty rota the Prior pins each morning (replaces the slice's dusting-only rota).
func rota_members() -> Array:
	return sim.cast.filter(func(d): return d.role == "outer" and d.rank_level == 0 and not d.dead and not d.gone)


func can_post_rota(elder) -> bool:
	var chores: Dictionary = sim.event_by_id("chores")
	return sim.elder_duties_enabled and sim.elders.is_elder(elder) and not elder.is_down() and elder.fight == null \
		and elder.tile == map.BOARD_FRONT and not chores.is_empty() and sim.minute_of_day() < float(chores["start"])


func rota_options() -> Dictionary:
	var options := {}
	for room in DUST_ROOMS:
		if map.rooms.has(room):
			options["dust:" + room] = "Dust the " + map.room_name(room)
	for job in OUTER_JOBS:
		options[job] = JOBS[job]["name"]
	if map.rooms.has("sword_hall"):
		options["guard"] = JOBS["guard"]["name"]
	return options


func duty_key(d) -> String:
	return "dust:" + d.duty_room if d.job == "dust" else d.job


func post_rota_assignments(elder, assignments: Array) -> bool:
	if not can_post_rota(elder):
		return false
	var members := rota_members()
	if members.is_empty() or assignments.size() != members.size():
		return false
	var options := rota_options()
	var member_ids: Array = members.map(func(d): return d.id)
	var by_disciple := {}
	for row in assignments:
		if not (row is Array) or row.size() != 2 or not (row[0] is int or row[0] is float):
			return false
		var id := int(row[0])
		if id != row[0] or not member_ids.has(id) or by_disciple.has(id) or not options.has(row[1]):
			return false
		by_disciple[id] = row[1]

	for d in members:
		var duty: String = by_disciple[d.id]
		if duty == duty_key(d):
			continue
		d.job = duty.get_slice(":", 0)
		d.duty_room = duty.get_slice(":", 1)
		d.job_count = 0
		d.chores_done = false
	# The kitchen has one contact per supply duty. Everyone assigned the chore still does their own work.
	for chore in ["water", "wood"]:
		var workers: Array = members.filter(func(d): return d.job == chore)
		if not workers.is_empty() and not workers.any(func(d): return d.id == sim.kitchen.rota.get(chore, -1)):
			sim.kitchen.rota[chore] = workers[0].id
	sim.post_daily_notices(elder)
	return true


## Replay the original swap-only orders saved by earlier builds.
func post_rota(elder, ordered_ids: Array) -> bool:
	if not can_post_rota(elder):
		return false
	var members := rota_members()
	if ordered_ids.size() != members.size():
		return false
	var assignments := {}
	for d in members:
		assignments[d.id] = {"job": d.job, "room": d.duty_room}
	var seen := {}
	for id in ordered_ids:
		if not assignments.has(int(id)) or seen.has(int(id)):
			return false
		seen[int(id)] = true
	var next_owner := {}
	for i in members.size():
		var d = members[i]
		var old_id := int(ordered_ids[i])
		var duty: Dictionary = assignments[old_id]
		d.job = duty["job"]
		d.duty_room = duty["room"]
		next_owner[old_id] = d.id
	for chore in sim.kitchen.rota.keys():
		var old_id: int = sim.kitchen.rota[chore]
		sim.kitchen.rota[chore] = next_owner.get(old_id, old_id)
	for d in members:
		if d.job in ["water", "wood"]:
			sim.kitchen.rota[d.job] = d.id
	sim.post_daily_notices(elder)
	return true


func duty_label(d) -> String:
	if d.job == "dust":
		return "Dust the %s" % map.room_name(d.duty_room)
	return str(JOBS.get(d.job, {}).get("name", "Unassigned"))


func rota_text() -> String:
	var s := "DUTY ROTA. Day %d.\n" % sim.day()
	for room in DUST_ROOMS:
		var names: Array = []
		for d in sim.cast:
			if d.job == "dust" and d.duty_room == room:
				names.append(d.short_name())
		s += "  Dusting the %s: %s\n" % [map.room_name(room), ", ".join(PackedStringArray(names)) if not names.is_empty() else "(nobody)"]
	for j in OUTER_JOBS:
		var names2: Array = []
		for d in sim.cast:
			if d.job == j:
				names2.append(d.short_name())
		if not names2.is_empty():
			s += "  %s: %s\n" % [JOBS[j]["name"], ", ".join(PackedStringArray(names2))]
	if sim.elder_duties_enabled and map.rooms.has("sword_hall"):
		var guards: Array = sim.cast.filter(func(d): return d.job == "guard")
		for d in guards:
			s += "  %s: %s\n" % [JOBS["guard"]["name"], d.short_name()]
	for chore in ["water", "wood", "lamps"]:
		if sim.elder_duties_enabled and sim.kitchen.rota.has(chore):
			var d = sim.by_id.get(sim.kitchen.rota[chore])
			if d != null:
				s += "  Kitchen %s: %s\n" % [chore, d.short_name()]
	var hall_lines: Array = []
	for d in sim.cast:
		if d.role == "outer" and d.rank_level == 1 and d.job != "":
			hall_lines.append("%s (%s)" % [d.short_name(), JOBS[d.job]["name"].to_lower()])
	if not hall_lines.is_empty():
		s += "  Inner disciples, in their halls: %s\n" % ", ".join(PackedStringArray(hall_lines))
	s += "Dust is the enemy of the Way. Also of the nose."
	return s


func describe(d, all_seeing: bool) -> String:
	var cult = sim.cultivation
	var s := "\n[b]Rank:[/b] %s, since Day %d · %s\n" % [d.rank, d.rank_since,
		("ordained, dharma name %s" % d.dharma_name) if d.ordained else "lay disciple (keeps their hair: %s)" % d.hair]
	s += "[b]Duty today:[/b] %s%s\n" % [job_text(d), "  [done]" if d.chores_done and d.job != "" else ""]
	s += "[b]Cultivation:[/b] %s" % cult.realm_name(d)
	if all_seeing:
		s += "  (qi %d%%, meridians %d%%)" % [int(d.qi * 100.0), int(d.meridians * 100.0)]
	elif d.meridians < 0.7:
		s += "  (looks pale)"
	s += "\n"
	match d.deviation.get("kind", ""):
		"rampage":
			s += "[color=#ff7060][b]QI DEVIATION: RAMPAGING[/b][/color]\n"
		"wild":
			s += "[color=#ff9070][b]Qi deviation:[/b] temper wild, veins red[/color]\n"
	var skills: Array = []
	for k in cult.SKILLS:
		if all_seeing:
			skills.append("%s %d" % [cult.SKILL_NAMES[k], cult.skill_points(float(d.skills[k]))])
		else:
			skills.append("%s %s" % [cult.SKILL_NAMES[k], _word(float(d.skills[k]))])
	s += "[b]Skills:[/b] %s\n" % ", ".join(PackedStringArray(skills))
	var techs: Array = cult.tech_names(d)
	s += "[b]Techniques:[/b] %s\n" % (", ".join(PackedStringArray(techs)) if not techs.is_empty() else "none yet")
	if sim.get("mode") != null and d == sim.mode.player and not path_status(d).is_empty():
		var ps: Dictionary = path_status(d)
		s += "[b]Your path to %s:[/b]\n" % ps["next"]
		for r in ps["rows"]:
			s += "   %s %s: %s / %s\n" % ["[color=#90d090]✓[/color]" if r["done"] else "·", r["label"],
				("%.1f" % r["have"]) if r["label"] == "Merit" else str(int(r["have"])), str(int(r["need"]))]
		s += "   [i]Merit comes from morning prayer, finished chores, practice, lectures, praise and favours.[/i]\n"
	if all_seeing:
		var nxt := "ready, waiting for the Prior" if ready_for_exam(d) else "not yet"
		s += "[b]Merit:[/b] %.1f   [b]Next exam:[/b] %s   [b]Vocation:[/b] %s\n" % [d.merit, nxt, "yes" if d.vocation else "no"]
		if not d.tech_progress.is_empty():
			var prog: Array = []
			for id in d.tech_progress.keys():
				prog.append("%s %d%%" % [cult.by_id[id]["name"], int(float(d.tech_progress[id]) * 100.0)])
			s += "[b]Half-learned:[/b] %s\n" % ", ".join(PackedStringArray(prog))
	return s


static func _word(v: float) -> String:
	if v > 0.75:
		return "masterful"
	if v > 0.5:
		return "skilled"
	if v > 0.3:
		return "solid"
	if v > 0.15:
		return "green"
	return "raw"


func _pick(kind: String) -> String:
	var options: Array = BARKS.get(kind, ["..."])
	return options[rng.randi_range(0, options.size() - 1)]


# ---------------------------------------------------------------- drawing (placeholder)

## Hair (lay disciples keep theirs; ordination shaves it, with incense dots) and the rank sash.
## Drawn inside disciple._draw() after the head.
static func draw_overlays(d) -> void:
	var hc: Color = d.hair_color
	var head := Vector2(0, -8)
	var sash: Color = SASH[clampi(d.rank_level, 0, SASH.size() - 1)]
	d.draw_line(Vector2(-8, -1), Vector2(8, 9), sash, 3.0)
	match d.hair:
		"shaved":
			if d.ordained:
				var dot := Color(0.45, 0.28, 0.2)
				for p in [Vector2(-2.2, -12.5), Vector2(0, -13.2), Vector2(2.2, -12.5)]:
					d.draw_circle(p, 0.8, dot)
		"crowned":
			d.draw_arc(head, 6.5, PI, TAU, 10, hc, 3.0)
			d.draw_rect(Rect2(Vector2(-3, -17), Vector2(6, 3)), Color(0.35, 0.85, 0.55))
		"topknot":
			d.draw_arc(head, 6.5, PI, TAU, 10, hc, 3.0)
			d.draw_circle(Vector2(0, -15.5), 2.6, hc)
		"ponytail":
			d.draw_arc(head, 6.5, PI, TAU, 10, hc, 3.0)
			d.draw_line(Vector2(4, -11), Vector2(9, -1), hc, 3.0)
		"buns":
			d.draw_arc(head, 6.5, PI, TAU, 10, hc, 3.0)
			d.draw_circle(Vector2(-5, -13.5), 2.5, hc)
			d.draw_circle(Vector2(5, -13.5), 2.5, hc)
		"braid":
			d.draw_arc(head, 6.5, PI, TAU, 10, hc, 3.0)
			d.draw_line(Vector2(5, -8), Vector2(6, 5), hc, 2.5)
		"loose":
			d.draw_arc(head, 6.5, PI, TAU, 10, hc, 3.0)
			d.draw_line(Vector2(-6, -9), Vector2(-7, 0), hc, 3.0)
			d.draw_line(Vector2(6, -9), Vector2(7, 0), hc, 3.0)
