extends RefCounted
## Authority: anyone can try anything, but who you are decides how it lands.
##
## Anyone may scold anyone, or order a punishment. Whether it works depends on standing: rank
## (Prior > Elder > Core > Inner > Outer; the cook and incense keeper count as Inner), plus face.
##   * Scolding someone below you: they bow and take it (and may resent it).
##   * Scolding a peer: an argument, or a shrug.
##   * Scolding someone above you: ignored, scolded back, and an Elder may summon you for it.
##   * Ordering a punishment works for Elders and the Prior. Anyone else is refused, laughed at,
##     and reported for overstepping.
## Seniors also scold slackers they come across on their own (npc_step).
## main.gd makes one (sim.authority); play_mode.gd offers Scold / Order to kneel on people.

var sim
var rng := RandomNumberGenerator.new()
var _acc := 0.0
var scolded_today := {}   # actor id -> times, so nobody nags all day


func setup(s, seed_value: int) -> void:
	sim = s
	rng.seed = seed_value


static func rank_of(d) -> int:
	if d.role == "prior":
		return 4
	if d.role == "elder" or int(d.rank_level) >= 3:
		return 3
	if d.role in ["cook", "incense"]:
		return maxi(1, int(d.rank_level))
	return int(d.rank_level)


static func standing(d) -> float:
	return float(rank_of(d)) + clampf(float(d.face), -1.0, 1.0) * 0.5 + minf(float(d.fame), 2.0) * 0.15


static func title_of(d) -> String:
	return ["Outer Disciple", "Inner Disciple", "Core Disciple", "Elder", "Prior"][clampi(rank_of(d), 0, 4)]


func new_day() -> void:
	scolded_today.clear()


## Returns "accepted", "argued", "shrugged", "ignored" or "scolded_back".
func scold(actor, target, why: String = "") -> String:
	if actor == target or target.get("dead") or actor.get("dead"):
		return ""
	scolded_today[actor.id] = int(scolded_today.get(actor.id, 0)) + 1
	var diff: float = standing(actor) - standing(target)
	var about: String = (" for " + why) if why != "" else ""
	var out := ""
	if diff >= 0.75:
		out = "accepted"
		target.mood = maxf(-1.0, target.mood - 0.12)
		target.face -= 0.08
		target.add_memory("%s scolded me%s." % [actor.short_name(), about], 0.4)
		target.say(["Yes, %s. Sorry." % title_of(actor), "(bows low)", "It won't happen again."][rng.randi_range(0, 2)])
		sim.log_event("%s scolds %s%s. %s bows and takes it." % [sim.link(actor), sim.link(target), about, sim.link(target)], true)
		if target.tv("pride") > 0.65 and rng.randf() < 0.5:
			target.add_grudge(actor, 0.08, "scolded me in front of everyone")
		# A slacker who is told off goes back to work.
		if target.activity in ["nap", "slack", "hide"] and target.get("controlled") != true:
			target._abort()
			target.think_timer = 0.0
	elif diff > -0.75:
		if target.tv("pride") + target.tv("temper") > 1.0:
			out = "argued"
			actor.add_grudge(target, 0.06, "argued back")
			target.add_grudge(actor, 0.08, "scolded me like they outrank me")
			target.say(["Who are you to tell me?", "Look at yourself first!", "Mind your own chores."][rng.randi_range(0, 2)])
			sim.log_event("%s scolds %s%s, and %s snaps right back. A shouting match in the courtyard." % [sim.link(actor), sim.link(target), about, sim.link(target)], true)
			actor.face -= 0.03
			target.face -= 0.03
		else:
			out = "shrugged"
			target.say("Mm. Okay.")
			sim.log_event("%s scolds %s%s. %s shrugs it off." % [sim.link(actor), sim.link(target), about, sim.link(target)], true)
	else:
		actor.face -= 0.15
		actor.add_memory("I told off %s, and it went badly." % target.short_name(), 0.5)
		target.add_grudge(actor, 0.12, "a junior tried to scold me")
		if target.tv("pride") + (0.4 if rank_of(target) >= 3 else 0.0) > 0.8:
			out = "scolded_back"
			target.say(["Know your place.", "You will speak to me with respect.", "Kneel, and think about who you are talking to."][rng.randi_range(0, 2)])
			sim.log_event("%s tries to scold %s%s. %s turns on them: [b]\"Know your place.\"[/b]" % [sim.link(actor), sim.link(target), about, sim.link(target)], true)
			if rank_of(target) >= 3 and sim.get("elders") != null:
				sim.elders.summon(actor, "spoke out of turn to %s" % target.short_name(), 0.0)
		else:
			out = "ignored"
			target.say("...")
			sim.log_event("%s tries to scold %s%s. %s does not even look up." % [sim.link(actor), sim.link(target), about, sim.link(target)], true)
	_onlookers(actor, target, out)
	return out


## Order a punishment: "kneel" (half an hour), "scrub" (an hour of flagstones) or "no_supper".
## Only Elders and the Prior are obeyed. Returns "obeyed", "defied" or "refused".
func punish(actor, target, kind: String, why: String = "") -> String:
	if actor == target or target.get("dead"):
		return ""
	var about: String = (" for " + why) if why != "" else ""
	var words := {"kneel": "kneel in the courtyard for half an hour", "scrub": "scrub the flagstones for an hour", "no_supper": "go without supper"}
	if rank_of(actor) < 3 or standing(actor) <= standing(target):
		target.say(["You? Punish me? Ha!", "Go and tell an Elder, then.", "No."][rng.randi_range(0, 2)])
		sim.log_event("%s orders %s to %s%s. %s laughs: only the Elders hand out punishments." % [sim.link(actor), sim.link(target), words.get(kind, kind), about, sim.link(target)], true)
		actor.face -= 0.2
		target.add_grudge(actor, 0.15, "tried to punish me")
		if sim.get("elders") != null and rng.randf() < 0.5 + 0.4 * target.tv("honesty"):
			sim.elders.summon(actor, "tried to punish %s without the authority" % target.short_name(), 0.1)
		return "refused"
	var defy: float = 0.08 + 0.3 * target.tv("pride") + 0.2 * target.tv("temper") - 0.1 * float(rank_of(actor) - rank_of(target))
	if rng.randf() < defy:
		target.say("I will not.")
		sim.log_event("%s orders %s to %s%s. %s refuses to their face." % [sim.link(actor), sim.link(target), words.get(kind, kind), about, sim.link(target)], true)
		target.face -= 0.1
		if sim.get("elders") != null:
			sim.elders.summon(target, "defied %s's order" % actor.short_name(), 0.3)
		return "defied"
	target.merit = maxf(0.0, target.merit - 1.0)
	target.mood = maxf(-1.0, target.mood - 0.15)
	target.face -= 0.1
	target.add_memory("%s made me %s%s." % [actor.short_name(), words.get(kind, kind), about], 0.5)
	sim.log_event("%s orders %s to %s%s. %s obeys." % [sim.link(actor), sim.link(target), words.get(kind, kind), about, sim.link(target)], true)
	var steps: Array = []
	match kind:
		"kneel":
			steps = [{"walk": sim.map.BOARD_FRONT, "text": "Going to kneel (ordered by %s)" % actor.short_name()},
				{"act": "kneel", "mins": 30.0, "text": "Kneeling in the courtyard (ordered by %s)" % actor.short_name()}]
		"scrub":
			steps = [{"act": "job", "mins": 60.0, "text": "Scrubbing the flagstones (ordered by %s)" % actor.short_name()}]
		"no_supper":
			target.attending["supper"] = false
	if target.get("controlled") == true:
		if not steps.is_empty() and target.has_method("_start"):
			var st: Dictionary = steps[steps.size() - 1]
			target._start(st["act"], float(st["mins"]), st["text"], Callable())
	elif not steps.is_empty():
		target._abort()
		target.plan = steps
	return "obeyed"


func _onlookers(actor, target, out: String) -> void:
	for o in sim.cast:
		if o == actor or o == target or o.asleep or absi(o.tile.x - actor.tile.x) + absi(o.tile.y - actor.tile.y) > 6:
			continue
		if out in ["scolded_back", "ignored"]:
			o.add_memory("Watched %s get put in their place by %s." % [actor.short_name(), target.short_name()], 0.3)
		elif out == "argued":
			o.add_memory("Saw %s and %s shouting at each other." % [actor.short_name(), target.short_name()], 0.3)


func judge_drag_resistance(elder, disciple) -> void:
	if not sim.elders.is_elder(elder) or rank_of(elder) <= rank_of(disciple):
		return
	if rng.randf() >= clampf(sim.elders.strictness(elder), 0.0, 0.95):
		return
	disciple.face -= 0.08
	elder.add_grudge(disciple, 0.1, "broke free of my grip")
	disciple.add_memory("%s called me disrespectful for breaking free." % elder.short_name(), 0.5)
	sim.log_event("%s calls %s disrespectful for breaking away." % [sim.link(elder), sim.link(disciple)], true)


func _can_enforce_chores(elder, target) -> bool:
	if not sim.elders.is_elder(elder) or rank_of(elder) <= rank_of(target) or sim.elders.excused(target) \
		or target.chores_done or target.job == "" or target.fight != null or target.rescuer != null \
		or target.rescue_patient != null or target.goal_key == "w:care":
		return false
	var chores: Dictionary = sim.event_by_id("chores")
	var minute: float = sim.minute_of_day()
	if chores.is_empty() or minute < float(chores["start"]) or minute >= float(chores["end"]):
		return false
	return target.goal_key == "slack" or target.activity in ["nap", "slack"] \
		or (target.get("controlled") == true and target.activity == "" and not target.is_stepping() \
			and minute >= float(chores["start"]) + 15.0)


func _send_back_to_chores(elder, target) -> void:
	elder.say("Back to your chores. Now.")
	sim.log_event("%s orders %s back to their chores." % [sim.link(elder), sim.link(target)], true)
	if target.get("controlled") == true:
		return
	target.blocked["slack"] = sim.total_minutes + 30.0
	target.switch_goal("chores")


func enforce_chores(elder, target) -> bool:
	if not _can_enforce_chores(elder, target) or elder.rescue_patient != null or elder.rescuer != null \
		or not sim.elders.available(elder):
		return false
	scolded_today[elder.id] = int(scolded_today.get(elder.id, 0)) + 1
	var strictness: float = sim.elders.strictness(elder)
	if strictness < 0.72 or elder.tv("kindness") >= 0.6 or rng.randf() >= strictness * 0.75:
		_send_back_to_chores(elder, target)
		return true
	var pickup: Vector2i = sim.outdoors.pickup_tile(elder, target)
	if pickup.x < 0:
		_send_back_to_chores(elder, target)
		return true
	elder._abort()
	elder.goal_key = "enforce_chores"
	elder.plan = [{"walk": pickup, "text": "Going to fetch %s for chores" % target.short_name()},
		{"call": _grab_for_chores.bind(elder, target)}]
	elder._next_step()
	return true


func _grab_for_chores(elder, target) -> void:
	if not _can_enforce_chores(elder, target):
		return
	var steps: Array = target.make_plan("chores")
	for step in steps:
		if not step.has("walk"):
			continue
		var tile: Vector2i = step["walk"]
		if elder.tile == tile or not sim.map.find_path(elder.tile, tile).is_empty():
			if sim.outdoors.start_drag(elder, target, false):
				elder.plan = [{"walk": tile, "text": "Dragging %s back to chores" % target.short_name()},
					{"call": _finish_chore_drag.bind(elder, target, tile)}]
				elder._next_step()
				return
		break
	_send_back_to_chores(elder, target)


func _finish_chore_drag(elder, target, tile: Vector2i) -> void:
	if elder.rescue_patient != target:
		return
	elder._abort()
	if elder.tile == tile and _can_enforce_chores(elder, target):
		_send_back_to_chores(elder, target)


## Seniors who come across someone slacking tell them off. Called by main every sim minute.
func npc_step(m: float) -> void:
	_acc += m
	if _acc < 15.0:
		return
	_acc = 0.0
	for d in sim.cast:
		if d.get("controlled") == true or d.asleep or d.is_down() or d.dead or rank_of(d) < 1:
			continue
		if int(scolded_today.get(d.id, 0)) >= 2:
			continue
		var keen: float = 0.15 + 0.3 * d.tv("diligence") + 0.2 * d.tv("pride") + (0.2 if rank_of(d) >= 3 else 0.0)
		if rng.randf() > keen * 0.25:
			continue
		if sim.contested_drag_enabled and sim.elders.is_elder(d):
			if d.goal_key == "enforce_chores" or d.fight != null or d.rescue_patient != null or d.rescuer != null:
				continue
			for o in sim.cast:
				if absi(o.tile.x - d.tile.x) + absi(o.tile.y - d.tile.y) <= 5 and enforce_chores(d, o):
					break
			continue
		for o in sim.cast:
			if o == d or o.asleep or o.dead or absi(o.tile.x - d.tile.x) + absi(o.tile.y - d.tile.y) > 5:
				continue
			if o.activity in ["nap", "slack"] and not sim.is_night_for(o) and rank_of(o) < rank_of(d) + 1:
				scold(d, o, "slacking")
				break
