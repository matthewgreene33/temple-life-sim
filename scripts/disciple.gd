extends Node2D
## One disciple: traits, needs, relationships, memories, and a small utility-AI mind.
##
## How the mind works (npc-minds.md §7, cut down for the first slice):
##   1. Every few game minutes, candidates() lists goals that make sense right now,
##      each with a score from needs, duty, the clock and personality.
##   2. The best goal wins (the current goal gets a small bonus, so people don't flip-flop).
##   3. make_plan() turns the goal into steps: walk somewhere, do something for a while,
##      or call a function that decides the next steps on arrival (e.g. picking a seat).

const TrainingStations = preload("res://scripts/training_stations.gd")
const TempleMap = preload("res://scripts/temple_map.gd")
const Lines = preload("res://scripts/lines.gd")
const Combat = preload("res://scripts/combat.gd")
const Cultivation = preload("res://scripts/cultivation.gd")
const Progression = preload("res://scripts/progression.gd")
const DiscipleSprite2D = preload("res://scripts/render/disciple_sprite_2d.gd")
var _art_tried := false
const EnvReactions = preload("res://scripts/env/env_reactions.gd")
const MartialArts = preload("res://scripts/martial_arts.gd")
const Why = preload("res://scripts/why/why.gd")

const WALK_TILES_PER_MIN := 3.0
const THINK_EVERY := 5.0
const STICKINESS := 0.08
const THEFT_GRUDGE := 0.5

var sim
var map
var rng: RandomNumberGenerator

# ---- who they are
var id := 0
var surname := ""
var given_name := ""
var honorific := "Brother"
var role := "outer"            # outer, prior, elder, cook, incense
var rank := "Outer disciple"
var hall := "No hall"
var age := 16
var home := ""
var traits := {}
var quirks: Array = []
var coping := ""
var catchphrase := ""
var backstory: Array = []
var sandal := ""
var foot_size := ""
var robe := Color.GRAY
var skin := Color(0.9, 0.75, 0.6)
var bed_tile := Vector2i.ZERO
var dorm := ""
var items: Array = []          # things they own (each a Dictionary shared with sim.items)
var fav_seat := Vector2i(-1, -1)

# ---- fighting (systems-map.md §6)
# Actual waypoint crossings for both player and NPC approach speed.
var last_walk_step := -1
var tiles_this_step := 0
var previous_walk_tiles := 0


func record_crossing(step: int) -> void:
	if last_walk_step != step:
		previous_walk_tiles = tiles_this_step if last_walk_step == step - 1 else 0
		tiles_this_step = 0
		last_walk_step = step
	tiles_this_step += 1


func approach_pace(step: int) -> int:
	if last_walk_step == step:
		return maxi(tiles_this_step, previous_walk_tiles)
	return tiles_this_step if last_walk_step == step - 1 else 0


var fighting := 0.2            # skill, 0..1
var style := {}                # fighting style (combat.gd STYLES)
var signature := {}            # signature move
var blade = null               # a legendary blade, or null
var wounds := {"bruise": 0.0, "cut": 0.0, "internal": 0.0, "chill": 0.0, "burn": 0.0, "poison": 0.0, "sick": 0.0}
var down := false
var rescue_patient = null
var rescuer = null
var drag_resist_at := 0.0
var drag_tiles := 0
var drag_moved_at := 0.0
var hostile_drag := false
var muffled_drag := false
var drag_wake_at := 0.0
var drag_sleep_tiles := 0
var drag_call_at := 0.0
var fight = null               # the fight they're in, if any
var stunned := 0
## Where on the body they are hurt (0..1 each), on top of the wound kinds above. A hurt arm hits
## weaker, a hurt leg dodges worse, a gouged eye aims worse, a battered head makes them dizzy.
var limbs := {"head": 0.0, "eyes": 0.0, "torso": 0.0, "arm_l": 0.0, "arm_r": 0.0, "leg_l": 0.0, "leg_r": 0.0}
var held_by = null             # who has them in a grip, mid-fight (combat.gd wrestling)
const LIMB_NAMES := {"head": "head", "eyes": "eyes", "torso": "ribs", "arm_l": "left arm", "arm_r": "right arm",
	"leg_l": "left leg", "leg_r": "right leg"}


var lost := {}                 # limbs cut off for good: part -> day it happened
var hurts := {}                # part -> {day, time, cause, then}: how it happened, for the Why Scroll


## Cut off, not just hurt: it never grows back.
func lose_limb(part: String, cause := "") -> void:
	if not limbs.has(part) or lost.has(part):
		return
	_note_hurt(part, cause)
	lost[part] = sim.day() if sim != null else 0
	limbs[part] = 1.0
	mood = maxf(-1.0, mood - 0.4)
	add_memory("Lost my %s in a fight. I still feel it." % LIMB_NAMES[part], 1.0)
	if sim != null:
		sim.log_event("%s has lost their %s. It will not grow back." % [sim.link(self), LIMB_NAMES[part]], true)


func _note_hurt(part: String, cause: String) -> void:
	if sim != null:
		hurts[part] = {"day": sim.day(), "time": sim.minute_of_day(), "cause": cause, "then": choice}


func limb(part: String) -> float:
	return float(limbs.get(part, 0.0))


func worst_arm() -> float:
	return maxf(limb("arm_l"), limb("arm_r"))


func worst_leg() -> float:
	return maxf(limb("leg_l"), limb("leg_r"))


## Hurt one part. Returns the line to tell when it crosses a threshold (limp, broken), or "".
func hurt_limb(part: String, amount: float, cause := "") -> String:
	if not limbs.has(part):
		return ""
	var before: float = limb(part)
	var after: float = minf(1.0, before + amount)
	# Kept when it first starts to limp or hang useless, not for every bruise.
	if before < 0.4 and after >= 0.4 or before < 0.8 and after >= 0.8:
		_note_hurt(part, cause)
	limbs[part] = after
	var nm: String = LIMB_NAMES[part]
	if before < 0.8 and after >= 0.8:
		match part:
			"head":
				return "%s's skull cracks: their eyes roll" % short_name()
			"eyes":
				return "%s is half-blinded, clawing at their face" % short_name()
			"torso":
				return "ribs break with a wet crack"
			_:
				return "%s's %s breaks" % [short_name(), nm]
	if before < 0.45 and after >= 0.45:
		match part:
			"head":
				return "%s is dazed, their eyes swimming" % short_name()
			"eyes":
				return "%s's eye swells shut" % short_name()
			"torso":
				return "%s is winded, wheezing" % short_name()
			_:
				return "%s's %s goes weak and clumsy" % [short_name(), nm]
	return ""
var evasion := 0.0
var fame := 0.0
var challenged := {}           # ids they've already challenged
var hit_flash := 0.0

# ---- rank, jobs and cultivation (progression.gd, cultivation.gd)
var rank_level := 0            # 0 Outer, 1 Inner, 2 Core, 3 Elder
var rank_since := 1            # day of their last promotion
var merit := 0.0
var sister := false
var job := ""                  # today's chore or hall job (progression.gd JOBS)
var job_count := 0
var hall_job := ""             # the job their hall gives them once Inner
var ordained := false
var vocation := false          # wants to be ordained one day
var dharma_name := ""
var hair := "topknot"          # lay disciples keep their own hair until ordination
var hair_color := Color(0.08, 0.07, 0.06)
var skills := {}               # skill -> 0..1, improves with practice
var realm := 0                 # cultivation realm (cultivation.gd REALMS)
var layer := 1
var qi := 0.0                  # progress through the current layer, 0..1
var meridians := 1.0           # second health bar for cultivation (systems-map.md §6)
var techniques: Array = []     # technique ids
var tech_progress := {}        # technique id -> 0..1 (half-learned)
var kungfu_seen := {}          # technique id -> times watched (scripts/kungfu/flow.gd)
var kungfu_flaws := {}         # technique id -> true once they see through it
var kungfu_stolen: Array = []  # techniques copied by watching
var kungfu_learned: Array = [] # techniques they were taught or made themselves (scripts/kungfu/learning.gd)
var kungfu_half := {}          # technique id -> {p, tech, from, day}: lessons not finished yet
var kungfu_carry: Array = []   # ids they chose to bring to a fight; empty means their best
var kungfu_heir := -1          # who they are passing a Heaven technique to
var kungfu_made_day := -1      # the last day they made one of their own
var deviation := {}            # {kind: "wild"/"rampage", left: minutes}
var teach_acc := 0.0
var treated_day := 0

# ---- inner state
var rel := {}                  # other id -> {affection, respect, grudge}
var history := {}              # other id -> the changes that built rel (scripts/why/why.gd)
var history_serial := 0
var growth := {}               # trait -> how it has changed this Season, and after what
var choice := {}               # why the current goal was chosen
var scars: Array = []          # {text, event}: old hurts from before the Season (history_sim.gd)
var memories: Array = []       # {day, time, text, salience}
var beliefs := {}              # "theft:<item id>" -> {thief, victim, item, source}
var suspects := {}             # item id -> suspected thief id
var hunger := 0.2
var energy := 0.8
var clothing := "robe"
var mood := 0.0
var face := 0.0
var fortune := 0.0             # hidden; widens the favourable range of every roll today
var prayed_minutes := 0.0
var attending := {}            # event id -> bool, decided each morning
var done_events := {}
var chores_done := false
var wake_minute := 300.0
var lead_minutes := 10.0
var duty_room := ""
var scheme := {}               # crime.gd: {type, target, owner, stage, method, ...}
var gone := false              # away from the temple (Reflection Cave, or expelled)
var carrying = null
var burden := ""               # "water": two full buckets; slows walking until strength catches up


## How fast someone walks under their load. Water halves you and worse, until strength grows.
func is_dragging() -> bool:
	return rescue_patient != null and burden == "drag"


func burden_mult() -> float:
	if burden == "":
		return 1.0
	var st: float = float(skills.get("strength", 0.0))
	return lerpf(0.3, 1.0, clampf(st / 0.7, 0.0, 1.0))
var coins := 3
var pending_notice = null
var notices_read := -1
var custom := {}               # the hand-made character this person was built from (game_setup.gd), if any
var look_override := {}        # sprite parts chosen in the character maker (disciple_sprite_2d.gd)
var mind = null                # scripts/mind/mind.gd: personality, emotions, beliefs, ambitions
var face_tile := Vector2i(-1, -1)   # what they look at while doing the current activity
var face_who = null                  # or whom (a duel opponent, a chat partner)
var dead := false              # see die(): anyone can die
var death_cause := ""
var killer = null
var died_day := 0

# ---- what they're doing
var tile := Vector2i.ZERO
var path: Array = []
var move_progress := 0.0
var plan: Array = []
var goal_key := ""
var goal_text := "Asleep"
var cover_text := ""           # what onlookers think they're doing
var activity := ""
var activity_left := 0.0
var activity_done := Callable()
var think_timer := 0.0
var asleep := false
var seat := Vector2i(-1, -1)
var cushion := Vector2i(-1, -1)
var blocked := {}
var bark_text := ""
var bark_left := 0.0
var selected := false


func tv(trait_name: String) -> float:
	return float(traits.get(trait_name, 0.5))


func short_name() -> String:
	return "%s %s" % [surname, given_name]


func full_title() -> String:
	return "%s %s" % [honorific, short_name()]


func label() -> String:
	return sim.link(self)


func wielded_blade():
	if sim != null and sim.get("gear") != null:
		return sim.gear.wielded_blade(self)
	return blade


func combat_skill() -> float:
	var sword: float = 0.06 if sim != null and sim.get("gear") != null and sim.gear.holds_sword(self) else 0.0
	var active = wielded_blade()
	var bd = active.get("data", null) if active is Dictionary else null
	return fighting + sword + (0.1 + (float(bd.skill) if bd != null else 0.0) if active != null else 0.0) - (0.15 if health() < 0.5 else 0.0) \
		- 0.3 * limb("eyes") - 0.08 * worst_arm() - 0.08 * worst_leg()


## What is in their hands (scripts/items/gear.gd): a broom gates dusting with a broom.
func has_tool(t: String) -> bool:
	return sim != null and sim.get("gear") != null and sim.gear.holding(self, t)


func pick_move(r: RandomNumberGenerator) -> Dictionary:
	var active = wielded_blade()
	var tech: Dictionary = sim.cultivation.pick_technique(self, r)
	if not tech.is_empty():
		return tech
	if r.randf() < 0.2:
		var sig: Dictionary = signature.duplicate()
		sig["signature"] = true
		if active != null:
			sig["dmg"] = active["dmg"]
			sig["blade"] = true
			if active["effect"] != "":
				sig["effect"] = active["effect"]
		return sig
	if active != null and r.randf() < 0.6:
		# A generated blade fights with its own techniques (blade.gd pick_move): its form's, its
		# extras', its material's and its aspects', minus any whose part has broken off.
		var bd = active.get("data", null)
		if bd != null and bd.has_method("pick_move"):
			var bm: Dictionary = bd.pick_move(r, id)
			if not bm.is_empty():
				if active.has("sealed_beast"):
					bm["power"] = float(bm["power"]) * 1.25
				if not bm.has("aim"):
					bm["aim"] = "any"
				return bm
		else:
			return {"name": active["name"], "verb": "cuts", "dmg": active["dmg"], "power": 1.9 if active.has("sealed_beast") else 1.5, "effect": active["effect"], "blade": true,
				"aim": "any", "element": style.get("element", "")}
	return MartialArts.pick_style_move(r, style)


func take_hit(dmg: String, amount: float) -> float:
	wounds[dmg] = float(wounds.get(dmg, 0.0)) + amount
	hit_flash = 0.3
	if health() <= 0.0 and not down:
		down = true
		if rescue_patient != null:
			sim.outdoors.drop_rescue_patient(self)
		asleep = false
		path.clear()
		plan.clear()
		activity = ""
		activity_done = Callable()
		_release_spots()
		goal_text = "Down, groaning on the ground"
	if raw_wounds() >= DEATH_AT:
		die(_cause_for(dmg))
	return amount


## Wounds past this (health hits 0 at 1.0) kill outright. Between 1.0 and this, a Down person
## bleeds: their worst wounds stop healing and they may die before anyone treats them.
const DEATH_AT := 1.5

func raw_wounds() -> float:
	return wounds["bruise"] * 0.6 + wounds["cut"] * 1.0 + wounds["internal"] * 1.2 + wounds["chill"] * 0.7 + wounds["burn"] * 0.9 + wounds["poison"] * 1.0 + float(wounds.get("sick", 0.0))


func _cause_for(dmg: String) -> String:
	match dmg:
		"burn":
			return "fire"
		"poison":
			return "poison"
		"sick":
			return "illness"
		"chill":
			return "cold"
	return "wounds"


func _worst_wound() -> String:
	var best := "cut"
	for k in wounds.keys():
		if float(wounds[k]) > float(wounds[best]):
			best = k
	return best


## Death (anyone: disciples, Elders, the Prior). The body lies where it fell until the next dawn,
## the temple grieves, a funeral is posted, families and ghosts hear of it (kin.report_death).
func die(cause: String, by = null) -> void:
	if dead:
		return
	# Before the Season nobody in it can die (they are the ones who came through), and the others
	# die without this Season's funerals.
	if sim != null and sim.before_season:
		if sim.by_id.get(id) != self:
			dead = true
			down = true
			death_cause = cause
		return
	dead = true
	death_cause = cause
	killer = by
	died_day = sim.day()
	if sim.get("conversations") != null:
		sim.conversations.news.happened("death", [id], tile)
	_abort()
	down = true   # (not "gone": the body stays on the map until dawn; sim.bury takes them out of the cast)
	asleep = false
	path.clear()
	plan.clear()
	if carrying != null and sim.get("gear") != null:
		sim.gear.drop_valuable(self,carrying.id)
	if sim.get("gear") != null:
		sim.gear.on_death(self)
	goal_text = "Dead"
	bark_left = 0.0
	if _art != null:
		_art.visible = false
	var how := {"wounds": "of their wounds", "beast": "in the jaws of the beast", "fire": "in the fire", "poison": "of poison",
		"illness": "of the sickness", "cold": "of the cold", "old age": "peacefully, of old age", "murder": "murdered",
		"qi": "when their qi turned on them", "escort": "while on escort duty"}
	var by_txt := ""
	if by != null and by.has_method("short_name"):
		by_txt = " at the hands of %s" % by.short_name()
	sim.log_event("[color=#ff8080][b]%s has died[/b][/color] %s%s." % [sim.link(self), how.get(cause, "(" + cause + ")"), by_txt], true)
	var witnesses: Array = []
	for o in sim.cast:
		if o == self or o.dead:
			continue
		var aff: float = float(o.rel_to(id)["affection"])
		var near: bool = cause != "escort" and not o.asleep and absi(o.tile.x - tile.x) + absi(o.tile.y - tile.y) <= 8
		if near:
			witnesses.append(o)
		var hit: float = 0.1 + maxf(0.0, aff) * 0.6 + (0.1 if near else 0.0)
		o.mood = maxf(-1.0, o.mood - hit)
		if aff > 0.2 or near:
			o.add_memory("%s died%s." % [short_name(), " in front of me" if near else ""], 0.7 + 0.3 * maxf(0.0, aff))
		if by != null and o != by and by.get("rel") != null and near:
			o.add_grudge(by, 0.4 + maxf(0.0, aff), "killed %s" % short_name())
	if sim.get("season") != null:
		sim.season.add_moment("%s died %s." % [short_name(), how.get(cause, "")], 0.95, "death", [id])
	if sim.get("rituals") != null:
		sim.rituals.on_death(self)
	if sim.get("kin") != null:
		sim.kin.report_death(self, cause, by, witnesses)
	if sim.get("animals") != null:
		sim.animals.on_owner_died(self)
	if sim.get("elders") != null:
		sim.elders.on_death(self)
		if by != null and by.get("rel") != null and not by.dead and not witnesses.is_empty():
			if sim.get("word") != null:   # whoever saw it has to carry the news to an Elder (word.gd)
				sim.word.saw_deed(by, "murder", "killing %s" % short_name(), self, {}, -1, [self])
			else:
				sim.elders.summon(by, "killed %s" % short_name(), 0.8)
	sim.bury(self)
	queue_redraw()


## Where to look while doing an activity: the holy focus for prayer, the table for a meal, the
## thing being worked on for chores. Returns (-1, -1) when it doesn't matter.
const FACE_FOCUS := ["pray", "incense", "meditate", "kneel", "listen", "lecture", "breathe", "ordain"]
const FACE_WORK := ["dust", "sweep", "repair", "cook", "job", "inspect", "douse", "vent", "sweep_chimney", "fetch_water",
	"copy", "smash", "chop", "garden", "brew", "tend", "study", "read"]

func _auto_face(act: String) -> Vector2i:
	if act in FACE_FOCUS:
		var best := Vector2i(-1, -1)
		var bd := 14
		for t in map.objects.keys():
			if map.objects[t] in ["statue", "altar"]:
				var dd: int = absi(t.x - tile.x) + absi(t.y - tile.y)
				if dd < bd:
					bd = dd
					best = t
		return best
	if act in ["eat", "sit", "serve_tray"]:
		if tile == map.WELL_SIDE:
			return map.WELL
		if map.objects.get(tile) == "seat":
			return sim.kitchen._table_tile(tile)
	if act in ["lift_tray", "eat_ration", "eat_pantry", "take_ration", "take_meal_tray", "pack_snack"] and tile == sim.kitchen.SHELF_SPOT:
		for shelf in sim.kitchen.SHELF:
			if tile.distance_squared_to(shelf) == 1:
				return shelf
	if act == "train":
		return TrainingStations.face_of(map, tile)
	if act == "cook":
		return _adjacent_object(["stove"], 2)
	if act == "board":
		return map.BOARD
	if act in ["well", "wash_robe", "fetch_water"] and tile == map.WELL_SIDE:
		return map.WELL
	if act in FACE_WORK:
		return _adjacent_object([], 1)
	return Vector2i(-1, -1)


func _adjacent_object(kinds: Array, r: int) -> Vector2i:
	for rr in range(1, r + 1):
		for dv in [Vector2i(0, -1), Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(1, -1), Vector2i(-1, -1), Vector2i(1, 1), Vector2i(-1, 1)]:
			var t: Vector2i = tile + dv * rr
			if not map.objects.has(t):
				continue
			if kinds.is_empty() or map.objects[t] in kinds:
				return t
	if kinds.is_empty():
		for dv in [Vector2i(0, -1), Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1)]:
			if not map.walkable(tile + dv):
				return tile + dv   # a wall will do
	return Vector2i(-1, -1)


## Both views use the same stationary target. A paused Talk To has no timed activity.
func standing_face_point():
	if fight == null and sim != null and sim.conversations != null:
		var session: Dictionary = sim.conversations.active
		if not session.is_empty() and id in [session.opener, session.other]:
			var other = sim.by_id.get(session.other if id == session.opener else session.opener)
			if is_instance_valid(other):
				return other.position
	if activity != "" or fight != null:
		return face_point()
	return null


## The point they should be facing, or null.
func face_point():
	if face_who != null and is_instance_valid(face_who) and face_who != self:
		return face_who.position
	if face_tile.x >= 0:
		return map.tile_center(face_tile)
	return null


func health() -> float:
	var w: float = wounds["bruise"] * 0.6 + wounds["cut"] * 1.0 + wounds["internal"] * 1.2 + wounds["chill"] * 0.7 + wounds["burn"] * 0.9 + wounds["poison"] * 1.0 + float(wounds.get("sick", 0.0))
	return clampf(1.0 - w, 0.0, 1.0)


func is_down() -> bool:
	return down


func heal_some(amount: float) -> void:
	for k in wounds.keys():
		var take := minf(float(wounds[k]), amount)
		wounds[k] = float(wounds[k]) - take
		amount -= take


func on_downed(by) -> void:
	add_memory("Was knocked Down by %s." % by.short_name(), 0.8)
	mood = maxf(-1.0, mood - 0.3)


func enter_fight(f: Dictionary, opponent) -> void:
	_abort()
	face_who = opponent
	fight = f
	activity = "fight"
	activity_left = 9999.0
	goal_text = "Fighting %s" % opponent.short_name()


func leave_fight() -> void:
	fight = null
	held_by = null
	face_who = null
	if activity == "fight":
		activity_left = 0.0


func _heal(m: float) -> void:
	var raw := raw_wounds()
	if raw >= DEATH_AT:
		die(_cause_for(_worst_wound()))
		return
	var bleeding: bool = down and raw > 1.0
	if bleeding and rng.randf() < 0.0012 * m:
		die(_cause_for(_worst_wound()))
		return
	var mult := 3.0 if (asleep or down) else 1.0
	if map != null and map.area_at(tile) == "hot_spring":
		mult *= 2.0   # a soak in the hot spring
	var rates := {"bruise": 0.0008, "cut": 0.0004, "internal": 0.0003, "chill": 0.003, "burn": 0.0004, "poison": 0.0004}
	for k in rates.keys():
		if bleeding and k in ["cut", "internal", "burn", "poison"]:
			continue   # bleeding out: only a healer can turn this around
		wounds[k] = maxf(0.0, float(wounds[k]) - float(rates[k]) * m * mult)
	for part in limbs.keys():
		if lost.has(part):
			continue
		limbs[part] = maxf(0.0, float(limbs[part]) - 0.00025 * m * mult)   # a broken arm takes days
	if down and health() > 0.35:
		down = false
		goal_text = "Getting up, slowly"
		sim.log_event("%s gets back on their feet." % sim.link(self), true)


func rel_to(other_id: int) -> Dictionary:
	if not rel.has(other_id):
		rel[other_id] = {"affection": 0.0, "respect": 0.0, "grudge": 0.0}
	return rel[other_id]


func add_memory(text: String, salience: float) -> void:
	var t := 0.0
	var dnum := 1
	if sim != null:
		t = sim.minute_of_day()
		dnum = sim.day()
	history_serial += 1
	memories.append({"day": dnum, "time": t, "text": text, "salience": salience, "n": history_serial, "then": choice})
	if memories.size() > 30:
		memories.remove_at(0)
	if mind != null:
		mind.on_memory(text, salience)


func add_affection(other, amount: float, why := "") -> void:
	var r := rel_to(other.id)
	var before: float = r["affection"]
	r["affection"] = clampf(before + amount, -1.0, 1.0)
	Why.bond(self, other.id, "affection", float(r["affection"]) - before, why)
	if before < 0.3 and r["affection"] >= 0.3:
		if float(other.rel_to(id)["affection"]) >= 0.3:
			sim.log_event("%s and %s become friends." % [sim.link(self), sim.link(other)], true)
		add_memory("Started thinking of %s as a friend." % other.short_name(), 0.5)


func add_grudge(other, amount: float, reason: String) -> void:
	var r := rel_to(other.id)
	Why.shift(self, other, "grudge", clampf(float(r["grudge"]) + amount, 0.0, 1.0), reason)
	add_memory("%s: %s" % [other.short_name(), reason], 0.4 + amount)
	mood = maxf(-1.0, mood - amount * 0.5)
	sim.log_event("%s holds a grudge against %s (%s). Grudge now %.2f." % [sim.link(self), sim.link(other), reason, r["grudge"]], false)
	_consider_scheme(other)


## Grudges climb a ladder (systems-map.md §13): crime.gd picks the rung.
func _consider_scheme(other) -> void:
	if sim.crime != null:
		sim.crime.consider_grudge(self, other)


func say(text: String) -> void:
	bark_text = text
	bark_left = 4.0


func bark(kind: String, subs: Dictionary = {}) -> void:
	# Pick the line first even when hushed, so a lecture does not shift everyone's random rolls.
	var line: String = catchphrase
	if rng.randf() >= 0.15:
		var all_subs := subs.duplicate()
		all_subs["focus"] = sim.focus["short"]
		line = Lines.pick(rng, kind, all_subs)
	if sim.progression != null and sim.progression.lecture_hush(self):
		return   # quiet during a lecture
	say(line)


func new_day() -> void:
	if age >= 68 and rng.randf() < float(age - 64) * 0.0015:
		die("old age")
		return
	fortune = 0.0
	prayed_minutes = 0.0
	done_events.clear()
	chores_done = false
	blocked.clear()
	var pious := role == "prior" or role == "incense" or ordained or rng.randf() < 0.25 + 0.75 * tv("piety")
	attending = {"prayer": pious, "breakfast": role != "cook", "lunch": role != "cook", "supper": role != "cook"}
	if pious or role == "cook":
		wake_minute = 285.0
	else:
		wake_minute = 300.0 + (1.0 - tv("diligence")) * 50.0
	lead_minutes = 3.0 + 15.0 * tv("diligence")
	for k in rel.keys():
		var g: float = rel[k]["grudge"]
		if g > 0.2 and tv("pride") > 0.7 and scheme.is_empty():
			# The proud chew on old wounds at night instead of letting them fade.
			add_grudge(sim.by_id[k], 0.08, "still think about it every night")
		else:
			rel[k]["grudge"] = maxf(0.0, g - 0.03)
	if mind != null:
		mind.new_day()


# ---------------------------------------------------------------- simulation tick

var pin_partner = null

func pinned() -> bool:
	return is_instance_valid(pin_partner) and pin_partner.pin_partner == self and not is_down() and not pin_partner.is_down() and activity in ["restrained", "restraining"] and pin_partner.activity in ["restrained", "restraining"] and sim.total_minutes < minf(hold_until, pin_partner.hold_until) and tile.distance_squared_to(pin_partner.tile) <= 1

func pin_opponent(other) -> void:
	for d in [self, other]:
		d.pin_partner = other if d == self else self
		d.activity = "restraining" if d == self else "restrained"
		d.goal_text = ("Restraining " if d == self else "Restrained by ") + d.pin_partner.short_name()
		d.hold_until = sim.total_minutes + 5
		d.activity_left = 5

var hold_until := 0.0   # busy with a joint action until this sim time


func tick(m: float) -> void:
	if gone or dead:
		return
	# Where this minute's walk starts, for drawing it smoothly (see _process).
	_trail = PackedVector2Array([_sim_pos()])
	if activity == "eat" and sim.kitchen.food_for(self):
		hunger = maxf(0.0, hunger - 0.045 * m)   # a bowl actually fills you, minute by minute
		goal_text = "Eating " + sim.kitchen.meal["dish"]
	else:
		hunger = minf(1.0, hunger + 0.0011 * m)
		if activity == "eat":
			goal_text = "Waiting for food"
	if asleep:
		energy = minf(1.0, energy + m / 400.0)
	else:
		energy = maxf(0.0, energy - m / 1100.0)
	mood = move_toward(mood, 0.0, m * 0.0004)
	if hunger > 0.7:
		mood = maxf(-1.0, mood - m * 0.0005)
	_heal(m)
	if mind != null:
		mind.tick(m)
	if pin_partner != null:
		if pinned():
			return
		pin_partner = null
		if activity in ["restrained", "restraining"]:
			activity = ""
			activity_left = 0
			hold_until = 0
			goal_text = ""
	if rescuer != null:
		if hostile_drag:
			sim.outdoors.update_drag_distress(self)
		if not get("controlled") and not down:
			if not sim.contested_drag_enabled or sim.total_minutes - rescuer.drag_moved_at >= 3.0:
				sim.outdoors.try_break_drag(self)
		return
	if down:
		return

	if not path.is_empty():
		_walk(m)
	elif activity != "":
		_do_activity(m)
	elif not plan.is_empty():
		_next_step()

	think_timer -= m
	if think_timer <= 0.0 or (path.is_empty() and activity == "" and plan.is_empty()):
		think_timer = THINK_EVERY
		reconsider()


var approach_target
var approach_destination := Vector2i(-1, -1)
var approach_case: Dictionary = {}
var _arrival_required := false  # the next plan step depends on this walk actually arriving


const APPROACH_PATIENCE_MIN := 60.0   # how long someone keeps following a person who walks off
var approach_give_up := 0.0
var approach_reach := 2   # how close (in tiles) an approach stops: 1 for touching, 2 for talking


## The approach target is still there to walk up to: a person not dead or gone, or a beast still
## at large. Beasts and raiders have no dead/gone flags, so those are read with get().
func _approach_live() -> bool:
	if not is_instance_valid(approach_target):
		return false
	if approach_target.get("dead") == true or approach_target.get("gone") == true:
		return false
	if approach_target.has_method("active") and not approach_target.active():   # a raider
		return false
	var st = approach_target.get("state")   # a beast
	return not (st is String and st in ["slain", "gone", "sealed", "tamed", "bargained"])


func _approach_in_range() -> bool:
	if not _approach_live():
		return false
	var delta: Vector2i = approach_target.tile - tile
	return absi(delta.x) + absi(delta.y) <= approach_reach and map.in_view(tile, approach_target.tile)


func _walk(m: float) -> void:
	var pursuing: bool = _approach_live()
	if pursuing and approach_target.tile != approach_destination:
		var sees: bool = map.in_view(tile, approach_target.tile)
		if sees:
			approach_destination = approach_target.tile
			if not approach_case.is_empty():
				approach_case["last_seen"] = approach_destination
			path = map.find_path(tile, approach_destination)
		elif approach_case.is_empty():
			# Walking up to someone (a chat, a treatment, a spar) rather than hunting them: people
			# know where a temple-mate went, so follow them to where they are now instead of
			# where they stood when the plan was made. Re-plan once they have moved a couple of
			# tiles, not on every step. A hunt (approach_case set) still goes to the last place seen.
			var moved: int = absi(approach_target.tile.x - approach_destination.x) + absi(approach_target.tile.y - approach_destination.y)
			if moved >= 2 or path.is_empty():
				approach_destination = approach_target.tile
				var fresh: Array = map.find_path(tile, approach_destination)
				if not fresh.is_empty():
					path = fresh
	if _blocked_min >= REROUTE_AFTER_MIN and not path.is_empty():
		_blocked_min = 0.0
		if rescue_patient != null and goal_key.begins_with("w:evacuate:"):
			sim.outdoors.route_evacuation(self)
			return
		var detour := route_around_people(path.back())
		if not detour.is_empty():
			path = detour
	var hurry := 1.35 if pursuing and not approach_case.is_empty() and map.in_view(tile, approach_target.tile) else 1.0
	move_progress += m * WALK_TILES_PER_MIN * (0.8 + 0.4 * tv("diligence")) * burden_mult() * hurry * (0.55 if lost.has("leg_l") or lost.has("leg_r") else 1.0)
	if burden != "" and sim.get("cultivation") != null:
		sim.cultivation.practise(self, "strength", 0.0009 * m)   # hauling is body-hardening
	# Walk in pixels along the tile path, steering round other people (see _step_toward). The
	# tile only changes as each waypoint is reached, so everything that reads .tile still works.
	sync_pos()
	var budget: float = move_progress * float(map.TILE)
	var walked_any := false
	var guard := 0
	while budget > 0.01 and not path.is_empty() and not _approach_in_range() and guard < 400:
		guard += 1
		if rescue_patient != null and goal_key.begins_with("w:evacuate:") and not sim.outdoors.evacuation_passable(path[0]):
			sim.outdoors.route_evacuation(self)
			return
		if rescue_patient != null and not map.walkable(path[0]):
			_abort()
			return
		if not map.walkable(path[0]):
			# The way shut while we walked (a gap in a wall rebuilt, say): find another or stop.
			path = map.find_path(tile, path[-1])
			if path.is_empty() or not map.walkable(path[0]):
				path.clear()
				_abort()
				return
		var goal: Vector2 = map.tile_center(path[0])
		var last: bool = path.size() == 1
		var to: Vector2 = goal - pos
		var dist: float = to.length()
		# Corners are cut a little (10 px) on the way; the last tile is walked to its middle.
		if dist <= (1.0 if last else 10.0):
			_reach_waypoint()
			continue
		var want: float = minf(minf(budget, WALK_SUBSTEP_PX), dist)
		if _step_toward(to / dist, want):
			budget -= want
			walked_any = true
			_trail.append(pos)
		elif last and dist <= LEASH_PX:
			_reach_waypoint()   # someone is standing on the spot: stand beside them instead
		else:
			break   # blocked by people for now; wait (see _blocked_min)
	_blocked_min = 0.0 if walked_any or path.is_empty() else _blocked_min + m
	_jammed_min = 0.0 if walked_any or path.is_empty() else _jammed_min + m
	move_progress = budget / float(map.TILE) if not path.is_empty() and walked_any else 0.0
	if _approach_in_range():
		path.clear()
		if not plan.is_empty():
			_next_step()
	elif path.is_empty() and pursuing and approach_case.is_empty() and sim.total_minutes < approach_give_up \
			and approach_target.tile != tile:
		# Got to where they were, but they have walked on: keep after them (for a while).
		approach_destination = approach_target.tile
		path = map.find_path(tile, approach_destination)
	if path.is_empty():
		move_progress = 0.0
		if plan.is_empty():
			_arrival_required = false


# ---------------------------------------------------------------- moving in pixels

const BODY_GAP := 14.0          # px between two people's middles: nobody stands on anybody
								# (small enough to pass between two people on tiles side by side)
const WALK_SUBSTEP_PX := 6.0    # one minute's walk is cut into steps this long to steer
const LEASH_PX := 23.0          # how far from the middle of their tile someone may stand
const REROUTE_AFTER_MIN := 3.0
const SQUEEZE_AFTER_MIN := 6.0   # a crowd that has stuck fast lets people push through

var pos := Vector2(INF, INF)    # where they stand, in map pixels; .tile is the tile they are on
var _blocked_min := 0.0
var _jammed_min := 0.0


## Keep pos with .tile: anything that moved them by tile (a drag, a load, a teleport) snaps them
## to the middle of their new tile.
func sync_pos() -> void:
	if map == null:
		return
	var c: Vector2 = map.tile_center(tile)
	if not pos.is_finite() or pos.distance_to(c) > LEASH_PX + 1.0 \
			or (map.world_to_tile(pos) != tile and not map.walkable(map.world_to_tile(pos))):
		pos = c


## Does this person take up room that others walk round?
func blocks_walkers() -> bool:
	return not dead and not gone and not down and rescuer == null and map != null


## Where others see them standing (the player overrides this with the journaled spot).
func block_pos() -> Vector2:
	sync_pos()
	return pos


## Keep the real destination. If the only route is occupied, retain it and
## let pixel collision hold the walker until the way clears. This synchronous
## query restores the shared grid before any simulation callback can run.
func route_around_people(goal: Vector2i) -> Array:
	var direct: Array = map.find_path(tile, goal)
	if direct.size() < 2:
		return direct
	var occupied := {}
	var obstructed := false
	for other in sim.cast:
		if other == self or other == rescue_patient or other == rescuer or not other.blocks_walkers():
			continue
		var at: Vector2i = map.world_to_tile(other.block_pos())
		if at == tile or at == goal or not map.walkable(at) or map.astar.is_point_solid(at):
			continue
		occupied[at] = true
		if at in direct:
			obstructed = true
	if not obstructed:
		return direct
	for at in occupied:
		map.astar.set_point_solid(at, true)
	var detour: Array = map.find_path(tile, goal)
	for at in occupied:
		map.astar.set_point_solid(at, false)
	return direct if detour.is_empty() else detour


## Someone other than us (and who we drag or are dragged by) within BODY_GAP of p, who we would
## be getting closer to by moving there from `from`.
func _crowded(from: Vector2, p: Vector2) -> bool:
	if sim == null:
		return false
	for o in sim.cast:
		if o == self or o == rescue_patient or o == rescuer or not o.blocks_walkers():
			continue
		var op: Vector2 = o.block_pos()
		var dn: float = op.distance_to(p)
		if dn < BODY_GAP and dn < op.distance_to(from) - 0.01:
			return true
	return false


func _spot_ok(p: Vector2) -> bool:
	var t: Vector2i = map.world_to_tile(p)
	if not map.walkable(t):
		return false
	# Stay near the tile path: within the leash of the tile they are on or the next one.
	var near_tile: bool = p.distance_to(map.tile_center(tile)) <= LEASH_PX
	var near_next: bool = not path.is_empty() and p.distance_to(map.tile_center(path[0])) <= LEASH_PX
	return near_tile or near_next


## One small step of `len` px in direction `dir`, or a little to either side of it to get round
## someone. False if every way is blocked.
func _step_toward(dir: Vector2, length: float) -> bool:
	var side := 1.0 if id % 2 == 0 else -1.0   # half pass on the left, half on the right
	for a in [0.0, 0.6, -0.6, 1.2, -1.2]:
		var c: Vector2 = pos + dir.rotated(a * side) * length
		if not _spot_ok(c):
			continue
		if _crowded(pos, c) and _jammed_min < SQUEEZE_AFTER_MIN:
			continue
		pos = c
		return true
	return false


func _reach_waypoint() -> void:
	tile = path.pop_front()
	if rescue_patient != null:
		rescue_patient.tile = tile
	sim.on_step(self, tile)


## Nudge people who are standing still apart, so nobody ends a minute on top of anybody.
## Called once per game minute after everyone has moved. Deterministic (cast order).
static func settle_crowd(cast: Array) -> void:
	for i in range(cast.size()):
		var a = cast[i]
		if not a.blocks_walkers():
			continue
		for j in range(i + 1, cast.size()):
			var b = cast[j]
			if not b.blocks_walkers() or a.rescue_patient == b or b.rescue_patient == a:
				continue
			var ap: Vector2 = a.block_pos()
			var bp: Vector2 = b.block_pos()
			var gap: float = ap.distance_to(bp)
			if gap >= BODY_GAP:
				continue
			var away: Vector2 = (bp - ap) / gap if gap > 0.01 else Vector2.RIGHT.rotated(float(a.id * 7 + b.id) * 0.9)
			var push: float = (BODY_GAP - gap) * 0.5 + 0.5
			var stacked: bool = gap < 6.0   # walkers who pushed through a crowd step apart too
			var a_moves: bool = a._can_be_nudged() or stacked
			var b_moves: bool = b._can_be_nudged() or stacked
			if a_moves and b_moves:
				a._nudge(-away * push)
				b._nudge(away * push)
			elif b_moves:
				b._nudge(away * push * 2.0)
			elif a_moves:
				a._nudge(-away * push * 2.0)


func _can_be_nudged() -> bool:
	return path.is_empty()


func _nudge(v: Vector2) -> void:
	var c: Vector2 = pos + v
	if map.walkable(map.world_to_tile(c)) and c.distance_to(map.tile_center(tile)) <= LEASH_PX:
		pos = c


func _do_activity(m: float) -> void:
	if activity == "eat" and not sim.kitchen.food_for(self):
		if _meal_due() and sim.kitchen.meal.get("grade", "") != "missed":
			return   # The eating timer starts when a server reaches this table.
		activity_left = 0.0
	activity_left -= m
	if activity == "pray":
		prayed_minutes += m
	elif activity == "sleep" and not sim.is_night_for(self) and energy > 0.6:
		activity_left = 0.0
	elif activity == "hide" and not sim.combat.beast_active():
		activity_left = 0.0
	elif activity == "train":
		fighting = minf(1.0, fighting + m * 0.0002 * (2.0 if sim.focus["blessing"] == "combat" else 1.0))
	if activity != "":
		sim.cultivation.on_activity(self, activity, m)
	if activity_left <= 0.0:
		if activity in ["train", "breathe", "meditate"] and sim.get("progression") != null:
			sim.progression.on_practice(self)
		var cb := activity_done
		activity = ""
		asleep = false
		activity_done = Callable()
		cover_text = ""
		if cb.is_valid():
			cb.call()


var held_stance := "horse"
var train_kind := "stances"   # which station the current training is at (training_stations.gd)


## All planned actions share one arrival gate. An empty A* path can mean
## either "already here" or "unreachable"; only the former permits completion.
func _arrival_met() -> bool:
	if approach_target != null and approach_case.is_empty():
		return _approach_in_range()
	return tile == approach_destination or _approach_in_range()


func _failed_arrival() -> void:
	var failed_goal := goal_key
	_abort()
	if failed_goal != "":
		_block(failed_goal)
	goal_text = "Could not reach the destination"


func _next_step() -> void:
	if _arrival_required and not _arrival_met():
		_failed_arrival()
		return
	var reached_person = approach_target if _arrival_required and approach_case.is_empty() else null
	_arrival_required = false
	var step: Dictionary = plan.pop_front()
	approach_target = step.get("approach")
	approach_case = step.get("case", {})
	approach_reach = int(step.get("reach", 2))
	approach_give_up = sim.total_minutes + APPROACH_PATIENCE_MIN
	if step.has("walk"):
		_arrival_required = true
		approach_destination = step["walk"]
		face_tile = Vector2i(-1, -1)
		face_who = null
		path = map.find_path(tile, step["walk"])
		if path.is_empty() and not _arrival_met():
			_failed_arrival()
			return
		if path.is_empty() and plan.is_empty():
			_arrival_required = false
		if step.has("text"):
			goal_text = step["text"]
	elif step.has("act"):
		activity = step["act"]
		if activity == "train":
			held_stance = str(step.get("stance", "horse"))
			train_kind = str(step.get("station", "stances"))
		var mins: float = step.get("mins", 0.0)
		if step.has("until"):
			mins = float(step["until"]) - sim.minute_of_day()
		activity_left = maxf(mins, 0.5)
		if step.has("text"):
			goal_text = step["text"]
		cover_text = step.get("cover", "")
		activity_done = step.get("done", Callable())
		asleep = activity == "sleep" or activity == "nap"
		face_who = step.get("face_who", null if step.has("face") else reached_person)
		face_tile = step.face if step.has("face") else _auto_face(activity)
		if step.has("bark"):
			if rng.randf() < 0.5:
				bark(step["bark"])
	elif step.has("call"):
		var c: Callable = step["call"]
		var more = c.call()
		if more is Array:
			plan = more + plan


# ---------------------------------------------------------------- choosing goals

func _jitter(key: String) -> float:
	var h := float(sim.day() * 24 + int(sim.minute_of_day() / 60.0))
	return fposmod(sin(float(id) * 12.9898 + h * 78.233 + float(key.hash() % 1000) * 0.137) * 43758.5453, 1.0) * 0.15


func candidates() -> Array:
	var c: Array = []
	var m: float = sim.minute_of_day()
	var night: bool = sim.is_night_for(self)

	if night:
		c.append({"key": "sleep", "score": 1.0})
	elif energy < 0.1:
		c.append({"key": "sleep", "score": 0.9})

	# Schemes, thefts and answering them (crime.gd); investigations, hearings, punishments (discipline.gd).
	if sim.wardrobe != null and not night:
		c.append_array(sim.wardrobe.candidates(self))
	c.append_array(sim.crime.candidates(self, night))
	c.append_array(sim.law.candidates(self, night))
	if sim.get("word") != null:
		c.append_array(sim.word.candidates(self, night))   # witnesses run to Elders, Elders come for culprits (word.gd)

	# A beast in the temple: the brave fight it, everyone else hides (npc-minds.md §4).
	if sim.combat.beast_active():
		var brave := 0.6 * tv("courage") + 0.4 * fighting + (0.2 if blade != null else 0.0) + (0.3 if role == "prior" else 0.0)
		if brave >= 0.5 and health() > 0.45:
			c.append({"key": "fight_beast", "score": 1.1})
		else:
			c.append({"key": "hide", "score": 1.1})

	# Fire, smoke, chimneys (environment_sim.gd): the brave fight fire, everyone flees smoke.
	if sim.get("env") != null:
		var es: Dictionary = sim.env.suggest_for(self)
		if not es.is_empty():
			c.append({"key": es["key"], "score": es["score"]})
		if sim.temple_resilience_enabled and sim.env.seeks_warmth(self):
			c.append({"key": "warm_up", "score": 1.09 if night else 1.0})

	# Role duties.
	if role == "prior" and not sim.daily_posted and m >= 270.0 and m < 315.0:
		c.append({"key": "post_notices", "score": 0.98})
	if role == "incense" and not sim.incense_lit and m >= 280.0 and m < 330.0:
		c.append({"key": "light_incense", "score": 0.98})
	if pending_notice != null and not night:
		c.append({"key": "post_lost", "score": 0.96})

	var in_chores := false
	for ev in sim.events_today:
		var kind: String = ev["kind"]
		var ev_id: String = ev["id"]
		if kind == "meal" and (role == "cook" or sim.kitchen.is_deputy(self, ev)) and m >= float(ev["start"]) - 45.0 and m < float(ev["end"]) and not done_events.has("cook:" + ev_id):
			var score := 1.08 if sim.kitchen.is_deputy(self, ev) else 0.97
			if sim.elder_duties_enabled and not sim.combat.beast_active():
				var route: Array = map.find_path(tile, map.COOK_SPOT)
				var lead: float = sim.kitchen.PREP_MINUTES + sim.kitchen.STOVE_MINUTES + THINK_EVERY
				lead += float(route.size()) / (WALK_TILES_PER_MIN * (0.8 + 0.4 * tv("diligence")))
				if m >= float(ev["start"]) - lead:
					score = maxf(score, 1.05)
			c.append({"key": "cook:" + ev_id, "score": score})
		if (kind == "prayer" or kind == "meal" or kind == "duel" or ev.has("spot")) and attending.get(ev_id, false) and not done_events.has(ev_id) and not ev.get("resolved", false):
			var lead := lead_minutes + _travel_minutes(ev["room"])
			if m >= float(ev["start"]) - lead and m < float(ev["end"]) - 5.0:
				var fighter: bool = kind == "duel" and (ev["a"] == id or ev["b"] == id)
				c.append({"key": "attend:" + ev_id, "score": 1.05 if fighter else 0.95})
		if kind == "chores" and m >= float(ev["start"]) and m < float(ev["end"]):
			in_chores = true
			if not chores_done and job != "":
				c.append({"key": "chores", "score": 0.45 + 0.45 * tv("diligence")})
				c.append({"key": "slack", "score": (1.0 - tv("diligence")) * 0.75 + (0.1 if mood < -0.2 else 0.0) + _jitter("slack")})

	if not night:
		var free_mult := 0.6 if in_chores else 1.0
		var afternoon := m >= 780.0 and m < 1020.0
		if afternoon:
			c.append({"key": "train", "score": (0.3 + 0.4 * tv("diligence") + _jitter("train")) * free_mult})
			if health() > 0.75:
				c.append({"key": "spar", "score": (0.2 + 0.25 * tv("diligence") + 0.2 * tv("temper") + _jitter("spar")) * free_mult})
		var chat_score := (0.25 + 0.4 * tv("sociability") + _jitter("chat")) * free_mult
		if sim.social_threads_enabled:
			var threads = sim.conversations.threads
			if not sim.conversations.obligations.current(self).is_empty():
				c.append({"key":"promise", "score":0.93})
			if not threads.next_meeting(self).is_empty():
				# A promise outranks ordinary pastimes (0.90), below scheduled events.
				c.append({"key": "social_meeting", "score": 0.94})
			if not in_chores and threads.wanted_person(self, sim.conversations) != null:
				chat_score = maxf(chat_score, 0.86)
		c.append({"key": "chat", "score": chat_score})
		var unread := 0.2 if notices_read < sim.notices_version else -0.1
		c.append({"key": "board", "score": (0.15 + 0.3 * tv("curiosity") + unread + _jitter("board")) * free_mult})
		c.append({"key": "well", "score": (0.15 + (0.2 if mood < 0.0 else 0.0) + _jitter("well")) * free_mult})
		c.append({"key": "wander", "score": (0.2 + _jitter("wander")) * free_mult})
	if sim.conversations_enabled:
		c.append_array(sim.conversations.afterwards.candidates(self, night, in_chores))
		c.append_array(sim.conversations.ventures.candidates(self, night))
	c.append_array(sim.progression.candidates(self, m))
	c.append_array(sim.cultivation.candidates(self, m, night, in_chores))
	if sim.get("lineage") != null:
		c.append_array(sim.lineage.candidates(self, m, night))   # masters, manuals, forced qi (lineage.gd)

	if mind != null:
		c.append_array(mind.candidates(night, in_chores))

	# The Season's own goals: the Great Bell, fire buckets, raids and hidden hearts (season.gd).
	c.append_array(sim.season.extra_candidates(self))

	c.append_array(sim.kitchen.candidates_for(self, night, in_chores))
	if sim.elders != null:
		c.append_array(sim.elders.candidates_for(self, m, night))
	if sim.outdoors != null:
		c.append_array(sim.outdoors.candidates(self, night, in_chores))

	c.append_array(sim.rituals.candidates_for(self, m, night))   # rites, drum, sticks, Ghost Month (rituals.gd)
	# Breakage, rubble and the Guardian Array (structures.gd).
	if sim.structures != null:
		c.append_array(sim.structures.candidates_for(self))

	var now: float = sim.total_minutes
	return c.filter(func(x): return float(blocked.get(x["key"], -1.0)) < now)


func reconsider() -> void:
	if down or fight != null or gone or rescue_patient != null or rescuer != null:
		return
	if sim.env != null and sim.env.fire_count() > 0:
		var emergency: String = sim.env.emergency_goal(self)
		if emergency != "":
			if goal_key != emergency:
				switch_goal(emergency)
			elif activity == "" and path.is_empty() and plan.is_empty():
				plan = make_plan(emergency)
			return
	if sim.live_confrontations and sim.law.serving_sentence(self):
		return
	if goal_key in ["enforce_chores", "favour:ask"] and (not path.is_empty() or not plan.is_empty()):
		return   # on their way to someone (an Elder's round, asking the player a favour)
	if hold_until > sim.total_minutes and activity != "":
		return   # someone asked for this person's time and they are giving it
	if activity == "brew" and activity_left > 0.0:
		return   # a remedy left half-brewed is wasted; even a broken roof can wait for it
	var cands := candidates()
	var due := cands.any(func(cd): return cd.key in ["social_meeting","promise"])
	var best = null
	var best_score := -1.0
	for cd in cands:
		var sticky: bool = cd["key"] == goal_key and not (due and (cd.score <= 0.90 or cd.key in ["social_meeting","promise"]))
		var s: float = cd["score"] + (STICKINESS if sticky else 0.0)
		if s > best_score:
			best_score = s
			best = cd
	if best == null:
		return
	if best["key"] != goal_key:
		switch_goal(best["key"], cands)
	elif plan.is_empty() and path.is_empty() and activity == "":
		plan = make_plan(goal_key)
		if plan.is_empty():
			_block(goal_key)


func switch_goal(key: String, cands := []) -> void:
	var was_attending := goal_key.begins_with("attend:") and activity != ""
	_abort()
	goal_key = key
	if key == "crime_steal" and was_attending:
		bark("excuse")
	var why := Why.decided(self, key, cands)
	plan = make_plan(key)
	if plan.is_empty():
		_block(key)
	else:
		choice = why


func _block(key: String) -> void:
	blocked[key] = sim.total_minutes + 20.0
	goal_key = ""
	goal_text = "Looking around"


func _abort() -> void:
	if rescuer != null:
		rescuer._abort()
	if rescue_patient != null:
		sim.outdoors.drop_rescue_patient(self)
	burden = ""   # whatever you were hauling, you put down
	approach_target = null
	approach_case = {}
	_arrival_required = false
	path.clear()
	move_progress = 0.0
	plan.clear()
	activity = ""
	activity_done = Callable()
	cover_text = ""
	asleep = false
	_release_spots()


func _release_spots() -> void:
	if seat.x >= 0:
		sim.release_seat(self)
	if cushion.x >= 0:
		sim.release_cushion(self)


func _travel_minutes(room_id: String) -> float:
	var target: Vector2i = map.BOARD_FRONT
	if map.rooms.has(room_id):
		var r: Rect2i = map.rooms[room_id]["rect"]
		target = r.get_center()
	var dist := absi(target.x - tile.x) + absi(target.y - tile.y)
	return float(dist) / WALK_TILES_PER_MIN * 1.3


# ---------------------------------------------------------------- plans

func make_plan(key: String) -> Array:
	if key == "plot":
		return sim.conversations.ventures.make_plan(self)
	if key == "promise":
		return sim.conversations.obligations.steps(self)
	if key.begins_with("season:"):
		return sim.season.plan_for(self, key)
	if key.begins_with("env"):
		return EnvReactions.plan_for(self, key)
	if key.begins_with("attend:"):
		return _plan_event(sim.event_by_id(key.substr(7)))
	if key.begins_with("lineage:"):
		return sim.lineage.make_plan(self, key)
	if key.begins_with("mind:"):
		return mind.make_plan(key.substr(5)) if mind != null else []
	if key.begins_with("elders:"):
		return sim.elders.make_plan(self, key)
	if key.begins_with("kitchen:"):
		return sim.kitchen.make_plan(self, key)
	if key.begins_with("w:"):
		return sim.outdoors.make_plan(self, key)
	if key.begins_with("rite:"):
		return sim.rituals.make_plan(self, key.substr(5))
	if key.begins_with("works:"):
		return sim.structures.make_plan(self, key)
	if key.begins_with("cook:"):
		var ev: Dictionary = sim.event_by_id(key.substr(5))
		return [{"walk": map.COOK_SPOT, "text": "Hurrying to the stove"},
			{"act": "cook", "until": ev["end"], "text": "Cooking and serving %s" % ev["name"].to_lower(), "bark": "cook",
				"done": _finish_cooking.bind(key)}]
	match key:
		"laundry":
			return sim.wardrobe.plan(self)
		"social_meeting":
			return sim.conversations.threads.meeting_steps(self)
		"warm_up":
			return sim.env.warming_plan(self)
		"sleep":
			var stow: Array = sim.gear.plan_stow(self) if sim.get("gear") != null else []
			return stow + [{"walk": bed_tile, "text": "Going to bed"}, {"call": _arrive_bed},
				{"act": "sleep", "mins": 600.0, "text": "Sleeping", "done": _on_wake}]
		"chores":
			if job == "dust":
				return _plan_dust()
			return sim.progression.plan_job(self)
		"slack":
			var spot: Vector2i = map.NAP_SPOT if rng.randf() < 0.6 else map.random_courtyard_tile(rng)
			return [{"walk": spot, "text": "Wandering away from chores"},
				{"act": "nap", "mins": 40.0, "text": "Napping instead of dusting", "bark": "slack", "done": _slacked}]
		"post_notices":
			return [{"walk": map.BOARD_FRONT, "text": "Carrying today's notices"},
				{"act": "post", "mins": 5.0, "text": "Pinning today's notices", "bark": "post",
					"done": Callable(sim, "post_daily_notices").bind(self)}]
		"light_incense":
			return [{"walk": map.INCENSE_SPOT, "text": "Fetching fresh incense"},
				{"act": "incense", "mins": 4.0, "text": "Lighting incense at the altar", "bark": "incense",
					"done": Callable(sim, "light_incense").bind(self)}]
		"post_lost":
			return [{"walk": map.BOARD_FRONT, "text": "Taking a notice to the board"},
				{"act": "post", "mins": 4.0, "text": "Pinning up a LOST notice",
					"done": Callable(sim, "post_lost_notice").bind(self)}]
		"fight_beast":
			return [{"call": _approach_beast}]
		"hide":
			return [{"walk": bed_tile, "text": "Running to hide"},
				{"act": "hide", "mins": 600.0, "text": "Hiding under the bed, shaking"}]
		"spar":
			var partner = null
			for o in sim.cast:
				if o != self and o.activity == "train" and o.fight == null and not o.is_down() and float(rel_to(o.id)["grudge"]) < 0.3:
					partner = o
					break
			if partner == null:
				return []
			var near: Vector2i = partner.tile + Vector2i(1, 0)
			if not map.walkable(near):
				near = partner.tile
			return [_approach_step(near, partner, "Going to spar with %s" % partner.short_name()),
				{"call": _try_spar.bind(partner)}]
		"train":
			if sim.elders.stations_on():
				return _plan_station_training()
			var spot: Vector2i = map.training_spots[(id * 7 + sim.day()) % map.training_spots.size()]
			return [{"walk": spot, "text": "Heading to the training yard"},
				{"act": "train", "mins": 30.0, "text": "Practising horse stance", "bark": "train", "done": _trained}]
		"chat":
			var friend = sim.pick_chat_partner(self)
			if friend == null:
				return []
			var near: Vector2i = friend.tile + Vector2i(1, 0)
			if not map.walkable(near):
				near = friend.tile
			if sim.conversations_enabled:
				var step := {"walk": near, "text": "Looking for %s to talk" % friend.short_name()}
				if sim.live_confrontations:
					step["approach"] = friend
				return [step,
					{"call": sim.conversations.approach.bind(self, friend)}]
			return [_approach_step(near, friend, "Looking for %s to chat" % friend.short_name()),
				{"act": "chat", "mins": 10.0, "text": "Chatting with %s" % friend.short_name(), "face_who": friend,
					"done": Callable(sim, "chat_finished").bind(self, friend)}]
		"board":
			var spot: Vector2i = map.BOARD_FRONT + Vector2i(rng.randi_range(-2, 2), rng.randi_range(0, 1))
			if not map.walkable(spot):
				spot = map.BOARD_FRONT
			return [{"walk": spot, "text": "Going to read the notice board"},
				{"act": "read", "mins": 5.0, "text": "Reading the notice board", "bark": "board",
					"done": Callable(sim, "read_board").bind(self)}]
		"well":
			return [{"walk": map.WELL_SIDE, "text": "Walking to the well"},
				{"act": "sit", "mins": 20.0, "text": "Sitting by the well", "bark": "well", "done": _rested}]
		"wander":
			return [{"walk": map.random_courtyard_tile(rng), "text": "Strolling the courtyard"},
				{"act": "look", "mins": 5.0, "text": "Looking at the clouds"}]
	if key.begins_with("after:"):
		return sim.conversations.afterwards.make_plan(self, key.trim_prefix("after:"))
	if key.begins_with("word_"):
		return sim.word.make_plan(self, key)
	if key.begins_with("crime_"):
		return sim.crime.make_plan(self, key)
	if key.begins_with("law_"):
		return sim.law.make_plan(self, key)
	return sim.cultivation.make_plan(self, key)


func _plan_event(ev: Dictionary) -> Array:
	if ev.is_empty():
		return []
	if Progression.MY_KINDS.has(ev["kind"]):
		return sim.progression.plan_event(self, ev)
	if ev["kind"] == "duel":
		if ev["a"] == id or ev["b"] == id:
			var spot: Vector2i = map.DUEL_SPOT_A if ev["a"] == id else map.DUEL_SPOT_B
			return [{"walk": spot, "text": "Walking out to the duel"},
				{"act": "await_duel", "until": ev["end"], "text": "Waiting for the duel, cracking knuckles"}]
		var ring: Vector2i = sim.duel_watch_spot(self)
		return [{"walk": ring, "text": "Going to watch the duel"},
			{"act": "watch", "until": ev["end"], "text": "Watching the duel", "done": _finish_watch.bind(ev)}]
	if ev["kind"] == "prayer":
		if role == "prior":
			return [{"walk": map.PRIOR_SPOT, "text": "Walking to lead prayer"},
				{"act": "lead_prayer", "until": ev["end"], "text": "Leading morning prayer", "done": _finish_prayer.bind(ev)}]
		var c: Vector2i = sim.claim_cushion(self)
		if c.x < 0:
			return []
		prayed_minutes = 0.0
		return [{"walk": c, "text": "Walking to morning prayer"},
			{"act": "pray", "until": ev["end"], "text": "Praying at dawn", "bark": "pray", "done": _finish_prayer.bind(ev)}]
	# Meals: walk to the door, then pick a seat based on who is already sitting where.
	if not sim.kitchen.serving_location_usable():
		return []
	return [{"walk": map.REFECTORY_ENTRY, "text": "Walking to %s" % ev["name"].to_lower()},
		{"call": _choose_seat.bind(ev)}]


func _choose_seat(ev: Dictionary) -> Array:
	if not sim.kitchen.serving_location_usable():
		return []
	var eat_for := minf(18.0 + 10.0 * rng.randf(), float(ev["end"]) - sim.minute_of_day())
	var s: Vector2i = sim.choose_seat(self)
	if s.x < 0:
		return [{"act": "eat", "mins": eat_for, "text": "Eating standing up (no seats left)", "done": _finish_meal.bind(ev)}]
	return [{"walk": s, "text": "Taking a seat"},
		{"act": "eat", "mins": eat_for, "text": "Eating %s" % ev["name"].to_lower(), "done": _finish_meal.bind(ev)}]


func _plan_dust() -> Array:
	if map.room_avg_dust(duty_room) < 0.08:
		chores_done = true
		bark("dust_done")
		sim.log_event("%s finishes dusting the %s." % [sim.link(self), map.room_name(duty_room)], true)
		return []
	var t: Vector2i = map.dustiest_tile(duty_room, id)
	if t.x < 0:
		return []
	var mins: float = 6.0 - 3.0 * tv("diligence")
	var how := "Dusting the %s" % map.room_name(duty_room)
	var fetch: Array = []
	if not has_tool("broom") and sim.get("gear") != null:
		fetch = sim.gear.plan_fetch(self, "broom")
		if fetch.is_empty():   # every broom is out: a rag and twice the time
			mins *= 1.8
			how = "Dusting the %s by hand (no broom left in the woodshed)" % map.room_name(duty_room)
	return fetch + [{"walk": t, "text": "Off to dust the %s" % map.room_name(duty_room)},
		{"act": "dust", "mins": mins, "text": how, "bark": "dust", "done": _dusted.bind(t)}]


## A walk step that follows a person (or beast) who moves while you walk, instead of heading
## for where they stood when the plan was made. Stops within `reach` tiles of them, in view.
## Replays recorded before live confrontations keep the old fixed walk.
func _approach_step(walk: Vector2i, who, text: String, reach := 2) -> Dictionary:
	var step := {"walk": walk, "text": text}
	if sim != null and sim.live_confrontations and who != null:
		step["approach"] = who
		step["reach"] = reach
	return step


## The nearest free tile to `t` (within `radius`, in view of it) that nobody else stands on or is
## already heading for, so a crowd at the well or a fire spreads round it instead of piling onto
## one tile. `ok` can rule tiles out (say, ones on fire). Falls back to `t` if all are taken.
func free_spot_near(t: Vector2i, radius := 2, ok := Callable()) -> Vector2i:
	var taken := {}
	for o in sim.cast:
		if o == self or o.dead or o.gone:
			continue
		taken[o.tile] = true
		if not o.path.is_empty():
			taken[o.path[-1]] = true
		if not o.plan.is_empty() and o.plan[0].has("walk"):
			taken[o.plan[0]["walk"]] = true
	for r in range(0, radius + 1):
		var ring: Array = []
		for dy in range(-r, r + 1):
			var dx: int = r - absi(dy)
			ring.append(t + Vector2i(dx, dy))
			if dx != 0:
				ring.append(t + Vector2i(-dx, dy))
		for c in ring:
			if taken.has(c) or not map.walkable(c) or not map.in_view(t, c):
				continue
			if ok.is_valid() and not ok.call(c):
				continue
			if c != tile and map.find_path(tile, c).is_empty():
				continue
			return c
	return t


# ---------------------------------------------------------------- step callbacks

func _approach_beast() -> Array:
	var b = sim.combat.beast
	if b == null:
		return []
	var target: Vector2i = b.tile
	for off in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		if map.walkable(b.tile + off):
			target = b.tile + off
			break
	if blade != null and rng.randf() < 0.3:
		say("%s, wake up!" % blade["name"])
	return [_approach_step(target, b, "Charging the %s" % b.beast_name, 1),
		{"act": "fight_beast", "mins": 2.0, "text": "Fighting the %s" % b.beast_name}]


func _try_spar(partner) -> Array:
	if absi(partner.tile.x - tile.x) + absi(partner.tile.y - tile.y) <= 2:
		sim.combat.start_spar(self, partner)
	return []


func _finish_watch(ev: Dictionary) -> void:
	done_events[ev["id"]] = true


func change_robe(padded: bool) -> bool:
	if not sim.temple_resilience_enabled or tile != bed_tile or down or dead or gone:
		return false
	return sim.wardrobe.change(self,"padded_robe" if padded else "robe")


func _arrive_bed() -> Array:
	sim.check_chest(self)
	if get("controlled") != true:
		sim.wardrobe.bedtime(self)
	if sim.temple_resilience_enabled:
		var bed_temp: float = sim.env.temp_at(bed_tile)
		if bed_temp < 6.0:
			change_robe(true)
		elif bed_temp >= 16.0:
			change_robe(false)
	return []


func _on_wake() -> void:
	if rng.randf() < 0.4:
		bark("wake")


func _finish_prayer(ev: Dictionary) -> void:
	done_events[ev["id"]] = true
	_release_spots()
	if role != "prior":
		sim.grant_fortune(self, prayed_minutes)


## A meal is on now, or its gong is close: someone who sat down early waits for the food
## instead of giving up and missing the meal.
func _meal_due() -> bool:
	var m: float = sim.minute_of_day()
	for ev in sim.events_today:
		if ev["kind"] == "meal" and m >= float(ev["start"]) - 30.0 and m < float(ev["end"]):
			return true
	return false


func _finish_meal(ev: Dictionary) -> void:
	done_events[ev["id"]] = true
	if not sim.kitchen.food_for(self):
		_release_spots()
		return
	hunger = 0.0
	mood = minf(1.0, mood + 0.05)
	sim.kitchen.on_eat(self, ev)
	sim.meal_finished(self)
	_release_spots()


func _finish_cooking(key: String) -> void:
	done_events[key] = true
	sim.kitchen.on_cook_done(self, key.substr(5))


func _dusted(t: Vector2i) -> void:
	sim.note_prints_while_dusting(self, t)
	var removed: float = map.dust_area(t, 0.85)
	sim.add_dust_credit(self, removed)
	if sim.social_threads_enabled:
		sim.conversations.ventures.dusted(self, t, removed)
	if sim.social_threads_enabled and not sim.mode.watch and self == sim.mode.player:
		sim.conversations.obligations.player_dusted(self,t,removed)


func _slacked() -> void:
	mood = minf(1.0, mood + 0.1)
	energy = minf(1.0, energy + 0.1)
	sim.log_event("%s napped instead of dusting the %s." % [sim.link(self), map.room_name(duty_room)], true)


## Free training: go to a station. The keen go where today's drill is; others follow their own
## weakest skill, or just their feet.
func _plan_station_training() -> Array:
	var kinds: Array = TrainingStations.kinds_here(map)
	if kinds.is_empty():
		return []
	var kind: String = kinds[(id * 7 + sim.day()) % kinds.size()]
	var today: String = sim.elders.today_kind()
	if not sim.elders.today_drill.is_empty() and kinds.has(today) and rng.randf() < 0.35 + 0.5 * tv("diligence"):
		kind = today
	elif rng.randf() < 0.5:
		var worst := 2.0
		for k in kinds:
			var v: float = float(skills.get(str(TrainingStations.KINDS[k]["primary"]), 0.0))
			if v < worst:
				worst = v
				kind = k
	var spot: Vector2i = TrainingStations.free_spot(sim, kind, tile, self)
	if spot.x < 0:
		kind = "stances"
		spot = TrainingStations.free_spot(sim, kind, tile, self)
	if spot.x < 0:
		return []
	var stance := ""
	if kind == "stances":
		var drilled: bool = sim.elders.drill_active() and sim.elders.drill_kind() == "stances"
		stance = str(sim.elders.drill["stance"]) if drilled else ["horse", "bow", "empty"][(id + sim.day()) % 3]
	return [{"walk": spot, "text": "Heading to %s" % TrainingStations.name_of(kind)},
		{"call": func(): return [sim.elders.station_step(self, kind, stance)] if tile == spot else []}]


func _trained() -> void:
	if mind != null and mind.pending.has("sabotaged"):
		var by_id_: int = int(mind.pending["sabotaged"])
		mind.pending.erase("sabotaged")
		take_hit("bruise", 0.12)
		sim.log_event("The head of %s's staff flies off mid-swing and hits them in the face." % sim.link(self), true)
		mind.feel("shame", 0.3)
		mind.feel("suspicion", 0.4)
		if sim.by_id.has(by_id_):
			mind.remember("My staff was loosened. I think %s did it." % sim.by_id[by_id_].short_name(), 0.6, [], [], [], -0.3)
	energy = maxf(0.0, energy - 0.05)
	# Use the same hunger bands as skill learning and the existing completion bonus.
	var change := 0.05
	if hunger >= sim.cultivation.FULL_STOMACH:
		change = -0.05 * inverse_lerp(sim.cultivation.FULL_STOMACH, 1.0, hunger)
	mood = clampf(mood + change, -1.0, 1.0)


func _rested() -> void:
	mood = minf(1.0, mood + 0.15)


# ---------------------------------------------------------------- drawing (placeholder art)

var _art = null   # the layered HD-2D sprite, when the generated art is present
var _trail := PackedVector2Array()   # where this minute's walk started, then each tile reached


func get_portrait(expression: String) -> Texture2D:
	return _art.get_portrait(expression) if is_instance_valid(_art) else null


## Where the sim has this person right now.
func _sim_pos() -> Vector2:
	sync_pos()
	return pos


## The point a fraction t of the way along a polyline (by length).
static func _along(pts: PackedVector2Array, t: float) -> Vector2:
	var total := 0.0
	for i in range(1, pts.size()):
		total += pts[i - 1].distance_to(pts[i])
	if total <= 0.001 or total > 32.0 * 12.0:   # standing still, or moved by something other than walking
		return pts[pts.size() - 1]
	var want := total * t
	for i in range(1, pts.size()):
		var seg := pts[i - 1].distance_to(pts[i])
		if want <= seg:
			return pts[i - 1].lerp(pts[i], want / maxf(seg, 0.001))
		want -= seg
	return pts[pts.size() - 1]


func _process(delta: float) -> void:
	if _art == null and sim != null and DiscipleSprite2D.available() and not _art_tried:
		_art_tried = true
		_art = DiscipleSprite2D.new()
		add_child(_art)
		_art.setup(self)
		queue_redraw()
	# The sim moves in whole game minutes (so saved Seasons replay exactly), and someone can walk
	# several tiles in one minute. Drawing them where the sim left them would make them hop a few
	# tiles at a time, so they are drawn along the tiles they walked this minute, as far through
	# it as the clock is through the next one.
	var p: Vector2 = _sim_pos()
	var carry = sim.get("_min_carry") if sim != null else null
	if carry != null and _trail.size() > 0:
		var pts := _trail.duplicate()
		pts.append(p)
		p = _along(pts, clampf(float(carry), 0.0, 1.0))
	position = p
	if rescuer != null:
		position = rescuer.position + Vector2(8, -8)
	if bark_left > 0.0:
		bark_left -= delta
	if hit_flash > 0.0:
		hit_flash -= delta
	if not FlatView.hidden:
		queue_redraw()


func _draw() -> void:
	var font := ThemeDB.fallback_font
	if selected:
		draw_arc(Vector2.ZERO, 16, 0, TAU, 24, Color(1, 0.9, 0.2), 2.5)
	if dead:
		draw_rect(Rect2(Vector2(-18, -3), Vector2(34, 12)), Color(0.92, 0.90, 0.84))   # a white cloth over the body
		draw_rect(Rect2(Vector2(-18, -3), Vector2(34, 12)), Color(0.5, 0.48, 0.44), false, 1.0)
		draw_rect(Rect2(Vector2(-3, -8), Vector2(2, 9)), Color(0.85, 0.75, 0.4))      # an incense stick by the head
		draw_circle(Vector2(-2, -9), 1.5, Color(1.0, 0.5, 0.2))
		draw_string(font, Vector2(-30, 26), given_name, HORIZONTAL_ALIGNMENT_CENTER, 60, 11, Color(0.8, 0.8, 0.8, 0.9))
		return
	if down:
		draw_rect(Rect2(Vector2(-14, -2), Vector2(26, 10)), robe)
		draw_circle(Vector2(-16, 3), 6, skin)
		draw_string(font, Vector2(-22, -6), "x_x", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(1, 0.4, 0.4))
		draw_string(font, Vector2(-30, 26), given_name, HORIZONTAL_ALIGNMENT_CENTER, 60, 11, Color(1, 1, 1, 0.9))
		return
	if _art == null:
		draw_circle(Vector2(0, 4), 10, robe)
		draw_circle(Vector2(0, -8), 6.5, skin)
	# In the cinematic fight view the sprite flashes and the plates carry names and health.
	var filmed: bool = _art != null and sim != null and sim.get("combat_view") != null and sim.combat_view.active
	if hit_flash > 0.0 and not filmed:
		draw_arc(Vector2.ZERO, 14, 0, TAU, 20, Color(1, 0.2, 0.2, 0.9), 3.0)
	if health() < 0.7 and not filmed:
		draw_rect(Rect2(Vector2(-12, -56), Vector2(24, 3)), Color(0, 0, 0, 0.6))
		draw_rect(Rect2(Vector2(-12, -56), Vector2(24 * health(), 3)), Color(0.9, 0.25, 0.2))
	if _art == null:
		Progression.draw_overlays(self)   # the old hair, sash and crown shapes; the layered art draws its own
	Cultivation.draw_overlays(self)
	if asleep:
		draw_string(font, Vector2(24, -40), "z z", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.9, 0.9, 1))
	if carrying != null and sim.all_seeing:
		draw_circle(Vector2(9, 6), 3, Color(0.3, 1, 0.5))
	if not filmed:
		draw_string(font, Vector2(-30, -38), given_name, HORIZONTAL_ALIGNMENT_CENTER, 60, 11, Color(1, 1, 1, 0.95))   # just above the head
	if mind != null:
		mind.draw_over(self, font)
	if bark_left > 0.0 and bark_text != "":
		var w := font.get_string_size(bark_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x + 10
		var r := Rect2(Vector2(-w * 0.5, -84), Vector2(w, 18))
		draw_rect(r, Color(1, 0.98, 0.92, 0.92))
		draw_string(font, r.position + Vector2(5, 13), bark_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.1, 0.08, 0.06))
