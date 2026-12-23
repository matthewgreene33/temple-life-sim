extends RefCounted
## The Hall of Healing's work (systems-map.md §6 and §7): sickness, remedies brewed from
## garden herbs, a pill furnace, treating patients, catching cold in the rain, and plague.
##
## Sickness lives in `illness` (disciple id -> {kind, sev, stage, ...}) and shows up on the
## body as wounds["sick"], which lowers health() like any wound.

const REMEDIES := {
	"wound_powder": {"name": "Golden Wound Powder", "needs": {"notoginseng": 1}, "treats": {"cut": 0.35}, "makes": 3},
	"liniment": {"name": "Red Flower Liniment", "needs": {"angelica": 1, "ginger": 1}, "treats": {"bruise": 0.4}, "makes": 3},
	"burn_salve": {"name": "Cooling Burn Salve", "needs": {"honeysuckle": 1, "licorice": 1}, "treats": {"burn": 0.35}, "makes": 3},
	"ginger_broth": {"name": "Ginger and Jujube Broth", "needs": {"ginger": 1}, "treats": {"chill": 0.4}, "cures": ["cold"], "makes": 3},
	"fever_tea": {"name": "Chrysanthemum Fever Tea", "needs": {"chrysanthemum": 1, "honeysuckle": 1}, "cures": ["cold", "fever"], "makes": 3},
	"plague_decoction": {"name": "Mugwort Plague Decoction", "needs": {"mugwort": 2, "honeysuckle": 1, "licorice": 1}, "cures": ["plague"], "makes": 4},
	# Pills come from the furnace and have a grade.
	"qi_pill": {"name": "Qi-Gathering Pill", "needs": {"ginseng": 1, "goji": 1}, "treats": {"internal": 0.45}, "makes": 2, "furnace": true},
	"mending_pill": {"name": "Meridian-Mending Pill", "needs": {"notoginseng": 1, "angelica": 1, "licorice": 1}, "treats": {"internal": 0.35, "cut": 0.2}, "makes": 2, "furnace": true},
	"orchid_pill": {"name": "Moon-Dew Pill", "needs": {"moon_orchid": 1, "ginseng": 1}, "treats": {"internal": 0.6, "cut": 0.4, "bruise": 0.4, "burn": 0.4}, "cures": ["cold", "fever", "plague"], "makes": 1, "furnace": true},
}
const GRADES := ["cracked", "plain", "good", "flawless"]
const GRADE_POWER := [0.4, 1.0, 1.3, 1.7]

const ILLNESS := {
	"cold": {"name": "chill fever", "hurt": 0.45, "spread": 0.003},
	"fever": {"name": "high fever", "hurt": 0.7, "spread": 0.002},
	"plague": {"name": "the Weeping Cough", "hurt": 1.05, "spread": 0.03},
}
const PLAGUE_INCUBATE := 900.0     # minutes before symptoms
const CARE_GAP := 240.0            # minutes before the same patient needs seeing again

var sim
var rng: RandomNumberGenerator
var stock := {}                 # remedy id -> count
var pill_grades := {}           # pill id -> Array of grade indexes (best used first)
var illness := {}               # disciple id -> {kind, sev, age, known, treated_until, recovering}
var immune := {}                # disciple id -> true (survived the plague)
var wet := {}                   # disciple id -> 0..1
var last_care := {}             # disciple id -> total_minutes
var skill := {}                 # disciple id -> healing skill 0..1
var ward_until := {}            # room id -> total_minutes (mugwort smoke)
var dosed_until := {}           # disciple id -> total_minutes (protective decoction)
var quarantine := false
var outbreaks := 0
var plague_cases_total := 0
var furnace_heat := 0.0         # for drawing: glows while refining
var _spread_acc := 0.0
var _hour_acc := 0.0


func setup(s, r: RandomNumberGenerator) -> void:
	sim = s
	rng = r
	# New Seasons start with raw garden supplies and an empty shelf of finished medicine.
	if not sim.required_medicine_hall:
		stock = {"wound_powder": 2, "liniment": 2, "ginger_broth": 2, "burn_salve": 1}


func ill(d) -> Dictionary:
	return illness.get(d.id, {})


func is_sick(d) -> bool:
	return illness.has(d.id)


func plague_count(known_only := false) -> int:
	var n := 0
	for k in illness.keys():
		var i: Dictionary = illness[k]
		if i["kind"] == "plague" and (not known_only or i["known"]):
			n += 1
	return n


func remedy_name(id: String) -> String:
	return REMEDIES[id]["name"]


func stock_text() -> String:
	var parts: Array = []
	for k in stock.keys():
		if int(stock[k]) > 0:
			var extra := ""
			if pill_grades.has(k) and not pill_grades[k].is_empty():
				extra = " (best: %s)" % GRADES[pill_grades[k].max()]
			parts.append("%s ×%d%s" % [remedy_name(k), int(stock[k]), extra])
	return ", ".join(PackedStringArray(parts)) if not parts.is_empty() else "nothing on the shelves"


# ---------------------------------------------------------------- the body over time

func step(m: float) -> void:
	furnace_heat = maxf(0.0, furnace_heat - m * 0.02)
	var w = sim.outdoors.weather
	var t: float = w.outdoor_temp_c()
	for d in sim.cast:
		_weather_on_body(d, m, w, t)
		if illness.has(d.id):
			_progress(d, m)
	_spread_acc += m
	if _spread_acc >= 5.0:
		_spread(_spread_acc)
		_spread_acc = 0.0
	_hour_acc += m
	if _hour_acc >= 60.0:
		_hour_acc = 0.0
		_hourly(w, t)


func _outdoors(d) -> bool:
	return sim.map.room_at(d.tile) == "courtyard" or sim.map.room_at(d.tile) == ""


## Rain soaks people who are outside; being wet and cold chills the body.
func _weather_on_body(d, m: float, w, t: float) -> void:
	var v: float = wet.get(d.id, 0.0)
	if _outdoors(d) and (w.is_raining() or w.is_snowing()):
		v = minf(1.0, v + m * w.precip() * 0.02)
	else:
		v = maxf(0.0, v - m * (0.006 if not _outdoors(d) else 0.003))
	wet[d.id] = v
	if v > 0.3 and t < 10.0 and _outdoors(d):
		d.wounds["chill"] = float(d.wounds.get("chill", 0.0)) + m * v * (10.0 - t) * 0.00004
	if v > 0.5 and int(sim.total_minutes) % 30 == 0:
		d.mood = maxf(-1.0, d.mood - 0.01)


func _hourly(w, t: float) -> void:
	for d in sim.cast:
		if illness.has(d.id):
			continue
		var v: float = wet.get(d.id, 0.0)
		var chill: float = float(d.wounds.get("chill", 0.0))
		var risk := 0.0
		if v > 0.4 and t < 12.0:
			risk += 0.05 * v
		if chill > 0.25:
			risk += 0.06
		if risk > 0.0 and not sim.roll(d, 1.0 - risk):
			catch(d, "cold", "after a soaking in the cold")


func catch(d, kind: String, why: String) -> void:
	if illness.has(d.id):
		return
	if kind == "plague" and immune.has(d.id):
		return
	illness[d.id] = {"kind": kind, "sev": 0.0 if kind == "plague" else 0.15, "age": 0.0, "known": false,
		"treated_until": 0.0, "source": why}
	if kind == "plague":
		plague_cases_total += 1
		sim.log_event("%s has caught the Weeping Cough (%s)." % [sim.link(d), why], false)
	else:
		sim.log_event("%s starts sneezing: a %s %s." % [sim.link(d), ILLNESS[kind]["name"], why], true)
		illness[d.id]["known"] = true


func _progress(d, m: float) -> void:
	var i: Dictionary = illness[d.id]
	i["age"] = float(i["age"]) + m
	var treated: bool = float(i["treated_until"]) > sim.total_minutes
	var resting: bool = d.asleep or d.down
	var sev: float = i["sev"]
	match i["kind"]:
		"plague":
			if float(i["age"]) < PLAGUE_INCUBATE:
				sev = 0.0
			else:
				if float(i["age"]) - m < PLAGUE_INCUBATE:
					sev = 0.15
					d.add_memory("Woke with a cough that will not stop and eyes that will not stop weeping.", 0.7)
					sim.log_event("%s is coughing and weeping, red-eyed. People step back." % sim.link(d), true)
				# The body fights back after about three days; treatment and rest speed it up.
				var fight: float = 0.0 if float(i["age"]) < PLAGUE_INCUBATE + 2880.0 else 0.0006
				var delta: float = 0.00035 - fight - (0.0005 if treated else 0.0) - (0.00012 if resting else 0.0)
				sev = clampf(sev + m * delta, 0.0, 1.0)
				if sev > 0.3:
					i["known"] = true
		"cold", "fever":
			var w = sim.outdoors.weather
			var worse: float = 0.0002 if float(i["age"]) < 900.0 else -0.0003
			if float(wet.get(d.id, 0.0)) > 0.4 and w.outdoor_temp_c() < 10.0:
				worse += 0.0003
			if treated:
				worse -= 0.0006
			if resting:
				worse -= 0.0001
			sev = clampf(sev + m * worse, 0.0, 1.0)
			if i["kind"] == "cold" and sev > 0.5:
				i["kind"] = "fever"
				sim.log_event("%s's chill turns into a %s." % [sim.link(d), ILLNESS["fever"]["name"]], true)
	i["sev"] = sev
	# The Weeping Cough at its worst, untreated, can kill.
	if i["kind"] == "plague" and sev >= 0.95 and not treated and rng.randf() < 0.002 * m:
		illness.erase(d.id)
		d.die("illness")
		return
	d.wounds["sick"] = sev * float(ILLNESS[i["kind"]]["hurt"])
	if sev > 0.2:
		d.energy = maxf(0.0, d.energy - m * 0.0004)
	if d.health() <= 0.0 and not d.down:
		d.take_hit("sick", 0.0)
		sim.log_event("%s collapses, burning with fever!" % sim.link(d), true)
	var settled: float = PLAGUE_INCUBATE + 600.0 if i["kind"] == "plague" else 600.0
	if float(i["age"]) > settled and sev <= 0.01:
		_recover(d, i)


func _recover(d, i: Dictionary) -> void:
	illness.erase(d.id)
	d.wounds["sick"] = 0.0
	if i["kind"] == "plague":
		immune[d.id] = true
		d.add_memory("Survived the Weeping Cough.", 0.8)
		sim.log_event("%s has beaten the Weeping Cough and is eating congee again." % sim.link(d), true)
	else:
		sim.log_event("%s's %s has passed." % [sim.link(d), ILLNESS[i["kind"]]["name"]], true)
	if plague_count() == 0 and quarantine and i["kind"] == "plague":
		end_quarantine()


func _contagious(i: Dictionary) -> bool:
	if i["kind"] == "plague":
		return float(i["age"]) > PLAGUE_INCUBATE * 0.5
	return float(i["sev"]) > 0.1


## Sickness jumps between people who share a room: meals, prayer and the dormitory at night.
func _spread(m: float) -> void:
	var map = sim.map
	for sid in illness.keys():
		var i: Dictionary = illness[sid]
		if not _contagious(i):
			continue
		var src = sim.by_id[sid]
		var room: String = map.room_at(src.tile)
		var reach := 2 if room == "courtyard" else 5
		var base: float = float(ILLNESS[i["kind"]]["spread"]) * (m / 5.0) * maxf(0.4, float(i["sev"]) + 0.3)
		if ward_until.get(room, 0.0) > sim.total_minutes:
			base *= 0.4
		if room == "medicine_hall" and src.asleep:
			base *= 0.5
		for d in sim.cast:
			if d == src or illness.has(d.id):
				continue
			if i["kind"] == "plague" and immune.has(d.id):
				continue
			if map.room_at(d.tile) != room:
				continue
			var dist: int = absi(d.tile.x - src.tile.x) + absi(d.tile.y - src.tile.y)
			if dist > reach:
				continue
			var p: float = base * (1.0 - float(dist) / float(reach + 1))
			if dosed_until.get(d.id, 0.0) > sim.total_minutes:
				p *= 0.3
			if d.id == sim.outdoors.physician_id:
				p *= 0.6
			if not sim.roll(d, 1.0 - p):
				var kind: String = "plague" if i["kind"] == "plague" else "cold"
				catch(d, kind, "from %s" % src.short_name())


## Plague arrives now and then: a pilgrim's cough, a dead rat in the well, bad water after rain.
func daily_check(day: int) -> void:
	for k in ward_until.keys():
		if ward_until[k] < sim.total_minutes:
			ward_until.erase(k)
	if day < 3 or plague_count() > 0:
		return
	var chance := 0.10 if outbreaks == 0 else 0.04
	var w = sim.outdoors.weather
	if w.season_id() == "summer":
		chance += 0.06
	if w.wetness > 0.6:
		chance += 0.04
	if rng.randf() < chance:
		start_outbreak()


func start_outbreak() -> void:
	var pool: Array = sim.cast.filter(func(d): return not illness.has(d.id) and not immune.has(d.id))
	if pool.is_empty():
		return
	var d = pool[rng.randi_range(0, pool.size() - 1)]
	var why: Array = ["after drinking from the stream below the village", "after carrying a sick pilgrim up the steps",
		"after finding a dead rat in the rice store", "after sharing a cup with a coughing peddler at the gate"]
	outbreaks += 1
	catch(d, "plague", why[rng.randi_range(0, why.size() - 1)])
	sim.log_event("A pedlar at the gate mentions that the Weeping Cough is going round the villages below.", true)


func declare_quarantine(by) -> void:
	if quarantine:
		return
	quarantine = true
	var text := "QUARANTINE. The Weeping Cough is in the temple. Who cough, who weep, please to go to the Medicine Hall and STAY. Not to share the cup. Not to share the towel. Mugwort smoke is good, panic is not good."
	sim.notices.append({"kind": "quarantine", "title": "QUARANTINE", "by": by.full_title() if by != null else "the Hall of Healing", "text": text})
	sim.notices_version += 1
	sim.log_event("[color=#ff9080][b]%s pins a QUARANTINE notice[/b][/color] on the board: the sick must stay in the Medicine Hall." % (sim.link(by) if by != null else "The Hall of Healing"), true)


func end_quarantine() -> void:
	quarantine = false
	sim.notices = sim.notices.filter(func(n): return n["kind"] != "quarantine")
	sim.notices_version += 1
	sim.log_event("[b]The quarantine notice comes down.[/b] The Weeping Cough has left the temple.", true)


# ---------------------------------------------------------------- caring for patients

func needs_care(d) -> bool:
	if float(last_care.get(d.id, -9999.0)) + CARE_GAP > sim.total_minutes:
		return false
	if d.down:
		return true
	var i := ill(d)
	if not i.is_empty() and (i["known"] or float(i["sev"]) > 0.25):
		return true
	if float(d.get("meridians")) < 0.6:
		return true   # torn meridians after a qi deviation
	return d.health() < 0.75


## Examine and treat one patient. Returns a line for the feed.
func treat(doc, d) -> String:
	last_care[d.id] = sim.total_minutes
	var sk: float = skill.get(doc.id, 0.2)
	skill[doc.id] = minf(1.0, sk + 0.02)
	var done: Array = []
	var i := ill(d)
	if not i.is_empty():
		if not i["known"] and float(i["age"]) > 200.0:
			i["known"] = true
			done.append("reads the pulse and finds %s" % ILLNESS[i["kind"]]["name"])
		if i["known"]:
			var rid := _cure_for(i["kind"])
			if rid != "":
				_use(rid)
				i["treated_until"] = sim.total_minutes + 720.0
				i["sev"] = maxf(0.0, float(i["sev"]) - 0.1 - 0.1 * sk)
				done.append("gives %s" % remedy_name(rid))
			else:
				done.append("has no medicine for %s, only cool cloths" % ILLNESS[i["kind"]]["name"])
				i["sev"] = maxf(0.0, float(i["sev"]) - 0.03)
		if i["kind"] == "plague" and i["known"] and plague_count(true) >= 2 and not quarantine:
			declare_quarantine(doc)
	# Wounds: the worst one with a remedy on the shelf.
	var order: Array = ["internal", "cut", "burn", "bruise", "chill"]
	order.sort_custom(func(a, b): return float(d.wounds.get(a, 0.0)) > float(d.wounds.get(b, 0.0)))
	var used := 0
	for wk in order:
		if float(d.wounds.get(wk, 0.0)) < 0.08 or used >= 2:
			continue
		var rid := _remedy_for(wk)
		if rid != "":
			var power: float = _use(rid)
			d.wounds[wk] = maxf(0.0, float(d.wounds[wk]) - float(REMEDIES[rid]["treats"][wk]) * power * (0.8 + 0.4 * sk))
			done.append("treats the %s with %s" % [_wound_word(wk), remedy_name(rid)])
		else:
			d.wounds[wk] = maxf(0.0, float(d.wounds[wk]) - 0.06 - 0.06 * sk)
			done.append(_basic_care(wk))
		used += 1
	# Cultivators: pills mend torn meridians, and a spare Qi-Gathering Pill feeds their qi.
	if float(d.get("meridians")) < 0.85 and int(stock.get("mending_pill", 0)) > 0:
		var pw: float = _use("mending_pill")
		d.meridians = minf(1.0, float(d.meridians) + 0.3 * pw)
		done.append("mends %s's meridians with %s" % [d.short_name(), remedy_name("mending_pill")])
	elif int(d.get("realm")) >= 1 and float(d.wounds.get("internal", 0.0)) < 0.08 and int(stock.get("qi_pill", 0)) > 1:
		var pw2: float = _use("qi_pill")
		d.qi = minf(0.99, float(d.qi) + 0.15 * pw2)
		done.append("gives %s a %s to help their cultivation" % [d.short_name(), remedy_name("qi_pill")])
	d.hunger = minf(d.hunger, 0.3)
	d.add_affection(doc, 0.06, "treated me")
	d.add_memory("Was cared for by %s in the Medicine Hall." % doc.short_name(), 0.3)
	if done.is_empty():
		done.append("checks the pulse and says rest is the best medicine")
	return "%s %s for %s." % [sim.link(doc), ", ".join(PackedStringArray(done)), sim.link(d)]


func _basic_care(wk: String) -> String:
	match wk:
		"cut":
			return "binds the cut with clean cloth"
		"bruise":
			return "rubs the bruise with rice wine"
		"burn":
			return "cools the burn with well water"
		"internal":
			return "presses acupoints to calm the internal injury"
		"chill":
			return "wraps them in a padded quilt"
	return "fusses over them"


func _wound_word(wk: String) -> String:
	return "internal injury" if wk == "internal" else wk


func _remedy_for(wk: String) -> String:
	var best := ""
	for rid in REMEDIES.keys():
		if int(stock.get(rid, 0)) <= 0:
			continue
		var t: Dictionary = REMEDIES[rid].get("treats", {})
		if t.has(wk) and (best == "" or REMEDIES[rid].get("furnace", false) == false):
			best = rid
	return best


func _cure_for(kind: String) -> String:
	for rid in REMEDIES.keys():
		if int(stock.get(rid, 0)) > 0 and kind in REMEDIES[rid].get("cures", []):
			return rid
	return ""


## Takes one dose off the shelf. Returns its potency (pills use their grade).
func _use(rid: String) -> float:
	stock[rid] = int(stock[rid]) - 1
	if pill_grades.has(rid) and not pill_grades[rid].is_empty():
		var g: int = pill_grades[rid].max()
		pill_grades[rid].erase(g)
		return GRADE_POWER[g]
	return 1.0


# ---------------------------------------------------------------- brewing and the furnace

func _can_make(rid: String) -> bool:
	var needs: Dictionary = REMEDIES[rid]["needs"]
	for h in needs.keys():
		if not sim.outdoors.garden.has(h, int(needs[h])):
			return false
	return true


## What the physician should brew next, or "" if nothing is needed or possible.
func brew_choice(furnace: bool) -> String:
	var demand := {}
	for d in sim.cast:
		var i := ill(d)
		if not i.is_empty() and i["known"]:
			var c := _cure_for_any(i["kind"])
			if c != "":
				demand[c] = int(demand.get(c, 0)) + 2
		for wk in ["cut", "bruise", "burn", "internal", "chill"]:
			if float(d.wounds.get(wk, 0.0)) > 0.15:
				for rid in REMEDIES.keys():
					if REMEDIES[rid].get("treats", {}).has(wk):
						demand[rid] = int(demand.get(rid, 0)) + 1
	if plague_count(true) > 0:
		demand["plague_decoction"] = int(demand.get("plague_decoction", 0)) + 4
	var best := ""
	var best_score := 0.0
	for rid in REMEDIES.keys():
		if bool(REMEDIES[rid].get("furnace", false)) != furnace or not _can_make(rid):
			continue
		var target := 3 if not furnace else 2
		var score := float(demand.get(rid, 0)) + maxf(0.0, float(target - int(stock.get(rid, 0)))) * 0.5
		if rid == "orchid_pill":
			score += 0.6
		if score > best_score:
			best_score = score
			best = rid
	return best


func _cure_for_any(kind: String) -> String:
	for rid in REMEDIES.keys():
		if kind in REMEDIES[rid].get("cures", []) and not REMEDIES[rid].get("furnace", false):
			return rid
	return ""


func _can_prepare_at(doc, station: Vector2i) -> bool:
	return not sim.required_medicine_hall or (doc.id == sim.outdoors.physician_id and doc.tile == station \
		and sim.outdoors.has_hall() and not doc.is_down() and doc.fight == null)


func brew(doc, rid: String) -> String:
	if not _can_prepare_at(doc, sim.outdoors.brew_spot):
		return ""
	if rid == "" or not _can_make(rid):
		return ""
	var needs: Dictionary = REMEDIES[rid]["needs"]
	for h in needs.keys():
		sim.outdoors.garden.take(h, int(needs[h]))
	var n: int = int(REMEDIES[rid]["makes"])
	stock[rid] = int(stock.get(rid, 0)) + n
	skill[doc.id] = minf(1.0, float(skill.get(doc.id, 0.2)) + 0.015)
	return "%s brews %d doses of %s." % [sim.link(doc), n, remedy_name(rid)]


## The pill furnace (§7): fire level and timing decide the grade. A cracked pill can burst.
func refine(doc, rid: String) -> String:
	if not _can_prepare_at(doc, sim.outdoors.furnace_spot):
		return ""
	if rid == "" or not _can_make(rid):
		return ""
	var needs: Dictionary = REMEDIES[rid]["needs"]
	for h in needs.keys():
		sim.outdoors.garden.take(h, int(needs[h]))
	furnace_heat = 1.0
	var sk: float = skill.get(doc.id, 0.2)
	skill[doc.id] = minf(1.0, sk + 0.03)
	# Fire level: patient people keep it steady; hot tempers turn it up too high.
	var fire_err: float = absf(rng.randfn(0.0, 0.35) + (doc.tv("temper") - 0.5) * 0.4)
	var q: float = sk * 0.6 + doc.tv("diligence") * 0.3 - fire_err * 0.5 + rng.randf_range(-0.2, 0.2) + doc.fortune * 2.0
	var grade := 0
	if q > 0.55:
		grade = 3
	elif q > 0.3:
		grade = 2
	elif q > 0.0:
		grade = 1
	var n: int = int(REMEDIES[rid]["makes"])
	stock[rid] = int(stock.get(rid, 0)) + n
	if not pill_grades.has(rid):
		pill_grades[rid] = []
	for k in n:
		pill_grades[rid].append(grade)
	var line := "%s refines %d %s %s at the pill furnace." % [sim.link(doc), n, GRADES[grade], remedy_name(rid)]
	if grade == 0 and rng.randf() < 0.35:
		doc.take_hit("burn", 0.2)
		line += " [color=#ffa060]BANG![/color] The furnace lid jumps and singes their eyebrows."
		doc.add_memory("The pill furnace burst in my face.", 0.6)
		if sim.has_method("start_fire") and rng.randf() < 0.25:
			sim.start_fire(doc.tile, "alchemy")
	elif grade == 3:
		line += " A faint fragrance fills the hall."
		doc.mood = minf(1.0, doc.mood + 0.2)
	return line


## Burns mugwort in a room to keep sickness from spreading there for half a day.
func ward_room(doc, room: String) -> String:
	if not sim.outdoors.garden.take("mugwort", 1):
		return ""
	ward_until[room] = sim.total_minutes + 720.0
	return "%s burns bundles of mugwort in the %s. The smoke smells bitter and clean." % [sim.link(doc), sim.map.room_name(room)]


## A preventive dose of decoction for the healthy during an outbreak.
func dose(d) -> bool:
	if int(stock.get("plague_decoction", 0)) <= 0:
		return false
	_use("plague_decoction")
	dosed_until[d.id] = sim.total_minutes + 1440.0
	return true
