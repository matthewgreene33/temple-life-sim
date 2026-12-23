extends RefCounted
## Things two people can return to after the conversation that started them.

const Word = preload("res://scripts/word.gd")
const FOLLOW_AFTER := 90.0
const MEET_TIME := 945.0  # 3:45 p.m., after the morning duties
const MEET_WINDOW := 40.0
const CHECK_INS := {
	"check_in": "How have you been since we last talked?",
	"duty": "Did you get that duty finished?",
	"training": "How is your practice coming along?",
	"rest": "Did you get a chance to rest?",
	"meal": "Have you had a good meal since we talked?",
	"plans": "How are your plans for the Season coming along?",
}

var sim
var recall := {}       # listener id -> speaker id -> topic -> what they were told
var returns := {}      # survivor id -> completed escort account
var plans := {}        # plan id -> appointment and attendance
var accounts := {}     # teller id -> subject id -> latest discussed observation
var serial := 0
var practice_pairs := {} # pair -> last sample and duration of this shared practice
const PRACTICE_AFFECTION := 0.20
const PRACTICE_RESPECT := 0.10


func _init(temple) -> void:
	sim = temple


func _snapshot(person, topic: String) -> String:
	match topic:
		"check_in": return "%d:%d" % [int(floor((person.mood + 1.0) * 4.0)), int(float(person.wounds.get("sick", 0.0)) > 0.04)]
		"duty": return "%s:%s:%s" % [person.job, person.duty_room, person.chores_done]
		"training": return str(person.skills.values().map(func(value): return int(float(value) * 20.0)))
		"rest": return str(int(person.energy * 4.0))
		"meal": return "%d:%s" % [int(person.hunger * 4.0), sim.kitchen.meal.get("dish", "")]
		"plans": return str(person.mind.ambition.get("name", ""))
	return ""


func note_answer(listener, speaker, topic: String) -> void:
	if not CHECK_INS.has(topic) or float(speaker.rel_to(listener.id)["grudge"]) > 0.25:
		return
	if topic == "plans" and float(speaker.rel_to(listener.id)["affection"]) < 0.3:
		return
	var topics: Dictionary = recall.get_or_add(listener.id, {}).get_or_add(speaker.id, {})
	topics[topic] = {"when": sim.total_minutes, "state": _snapshot(speaker, topic)}


func note_return(people: Array, report: Dictionary) -> void:
	for person in people:
		if not person.dead and not person.gone:
			returns[person.id] = {"id": report["id"], "road": report["road"], "state": report["state"],
				"loss": report["loss"], "text": report["text"], "when": sim.total_minutes}


func _remembered(listener, speaker) -> Dictionary:
	return recall.get(listener.id, {}).get(speaker.id, {})


func _follow_options(listener, speaker) -> Array:
	var out: Array = []
	var remembered := _remembered(listener, speaker)
	var returned: Dictionary = returns.get(speaker.id, {})
	var escort: Dictionary = remembered.get("escort", {})
	if not returned.is_empty() and sim.total_minutes - float(returned["when"]) < 4320.0:
		if escort.get("id", -1) == returned["id"] and not escort.get("asked_after", false):
			out.append(["thread:return", "How did the escort on %s go?" % returned["road"]])
		elif escort.get("asked_after", false) and escort.get("id", -1) == returned["id"] \
				and not escort.get("private", false) and _in_private(listener, speaker):
			out.append(["thread:return", "How did the escort really feel to you?"])
	for topic in CHECK_INS:
		var last: Dictionary = remembered.get(topic, {})
		if last.is_empty():
			continue
		var elapsed: float = sim.total_minutes - float(last["when"])
		if elapsed >= FOLLOW_AFTER and (elapsed >= 1440.0 or last["state"] != _snapshot(speaker, topic)):
			out.append(["thread:check:" + topic, CHECK_INS[topic]])
	return out


func choices(listener, speaker) -> Array:
	var out := _follow_options(listener, speaker)
	var escorts = sim.elders.escorts
	if escorts != null and escorts.assigned(speaker):
		var escort: Dictionary = _remembered(listener, speaker).get("escort", {})
		if escort.get("id", -1) != escorts.journey["route"]["id"]:
			out.append(["thread:escort", "How do you feel about the upcoming escort?"])
	var shared: Array = listener.mind.shared_interests_with(speaker.id)
	if not _has_plan(listener.id, speaker.id):
		for topic in shared:
			out.append(["thread:plan:" + str(topic), activity_text(listener, topic)])
	if _missed_by(listener, speaker) >= 0:
		out.append(["thread:missed", "Apologize for missing your plans"])
	var previous: Dictionary = accounts.get(listener.id, {}).get(speaker.id, {})
	if not previous.is_empty() and not previous.get("settled", false):
		out.append(["thread:account", "Talk about what you said about them"])
	return out


func _in_private(a, b) -> bool:
	return not sim.cast.any(func(d): return d != a and d != b and not d.asleep and not d.is_down() \
		and d.tile.distance_to(a.tile) <= 4.0 and sim.word.can_see(d, a))


func ask_escort(listener, speaker) -> String:
	var route: Dictionary = sim.elders.escorts.journey["route"]
	var topics: Dictionary = recall.get_or_add(listener.id, {}).get_or_add(speaker.id, {})
	topics["escort"] = {"id": route["id"]}
	speaker.add_memory("%s asked how I felt before the escort." % listener.short_name(), 0.55)
	if speaker.tv("courage") < 0.55 or speaker.mood < -0.25:
		return "I’m nervous about %s. I keep thinking about what could go wrong once we’re past the gate." % route["road"]
	return "I’m ready for %s, I think. I’ll feel better when everyone is home again." % route["road"]


func discuss_return(listener, speaker) -> String:
	var event: Dictionary = returns[speaker.id]
	var note: Dictionary = _remembered(listener, speaker)["escort"]
	note["asked_after"] = true
	if _in_private(listener, speaker) and float(speaker.rel_to(listener.id)["grudge"]) < 0.22:
		note["private"] = true
		if int(event["loss"]) >= 0:
			return "The report says who we lost. What it doesn’t say is that I still expect to hear their footsteps."
		if event["state"] in ["success", "costly"]:
			return "I’m proud we got through %s. There were moments when I wasn’t sure we would." % event["road"]
		return "I keep replaying where it went wrong on %s. It helps to tell somebody who asked before we left." % event["road"]
	return "Here’s what I can tell you about %s. %s" % [event["road"], event["text"]]


## A returnee seeks out someone who asked about the trip. Other callbacks start with the one who listened.
func wanted_topic(speaker, other) -> String:
	if _missed_by(speaker, other) >= 0 and speaker.tv("kindness") >= 0.45:
		return "thread:missed"
	if _follow_options(other, speaker).any(func(row): return row[0] == "thread:return"):
		var escort: Dictionary = _remembered(other, speaker).get("escort", {})
		if not escort.get("asked_after", false):
			return "thread:return"
	for row in _follow_options(speaker, other):
		if str(row[0]).begins_with("thread:check:"):
			return row[0]
	return ""


func wanted_person(speaker, conversations):
	var debtor = conversations.obligations.debtor(speaker,conversations)
	if debtor != null:
		return debtor
	var friend = conversations.history.wanted(speaker,conversations)
	if friend != null:
		return friend
	var ids: Array = recall.get(speaker.id, {}).keys()
	if returns.has(speaker.id):
		for id in recall:
			if recall[id].has(speaker.id) and not ids.has(id):
				ids.append(id)
	for plan in plans.values():
		if plan["missed"] == speaker.id and not plan["repaired"]:
			var id: int = plan["ids"][1] if plan["ids"][0] == speaker.id else plan["ids"][0]
			if not ids.has(id):
				ids.append(id)
	for id in ids:
		var d = sim.by_id.get(id)
		if conversations.can_approach(speaker, d) and d.tile.distance_to(speaker.tile) <= 18.0 and wanted_topic(speaker, d) != "":
			return d
	return null


func _has_plan(a: int, b: int) -> bool:
	return plans.values().any(func(p): return p["status"] == "scheduled" and a in p["ids"] and b in p["ids"])


func meeting_time(a, b, later := false) -> float:
	var date := floorf(sim.total_minutes / 1440.0) * 1440.0
	var at := date + MEET_TIME
	if later or at < sim.total_minutes + 45.0:
		at += 1440.0
	while plans.values().any(func(p): return p["status"] == "scheduled" and (a.id in p["ids"] or b.id in p["ids"]) \
			and absf(float(p["at"]) - at) < MEET_WINDOW):
		at += 1440.0
	return at


func time_label(at: float) -> String:
	var day := int(at / 1440.0) + 1
	return "Day %d at %s" % [day, sim.fmt_time(fmod(at, 1440.0))]


func can_invite(a, b) -> bool:
	return not a.mind.shared_interests_with(b.id).is_empty() and not _has_plan(a.id, b.id) \
		and float(b.rel_to(a.id)["grudge"]) < 0.22 and float(b.rel_to(a.id)["affection"]) >= -0.05


func activity_text(d, topic: String) -> String:
	match topic:
		"poetry": return "Read poetry together"
		"books": return "Read together"
		"cats": return "Look for temple cats together"
		"music": return "Share some music"
	return "Spend time talking about %s" % d.mind.topic_name(topic)


func place_name(place: String) -> String:
	return {"well":"well", "board":"notice board", "yard":"training yard"}[place]


func open_times(a, b, practice := false) -> Array:
	var slots := []
	var today := floorf(sim.total_minutes / 1440.0) * 1440.0
	for day in [today, today + 1440.0]:
		for minute in [810.0, MEET_TIME, 1110.0]:
			var at: float = day + minute
			if at < sim.total_minutes + 45.0 or at + MEET_WINDOW >= sim.season.length_days * 1440.0:
				continue
			if practice and training_pair(at).is_empty():
				continue
			if not plans.values().any(func(p): return p.status == "scheduled" and (a.id in p.ids or b.id in p.ids) and absf(p.at - at) <= MEET_WINDOW):
				slots.append(at)
	return slots


func training_pair(at: float) -> Array:
	var taken := []
	for p in plans.values():
		if p.status == "scheduled" and p.topic == "practice" and absf(p.at - at) <= MEET_WINDOW:
			taken.append_array(p.tiles)
	var spots: Array = sim.map.training_spots.filter(func(tile): return tile not in taken)
	for first in spots:
		for second in spots:
			if second != first and first.distance_to(second) <= 3.0 and sim.map.walkable(first) and sim.map.walkable(second):
				return [first, second]
	return []


func destination(plan: Dictionary, person) -> Vector2i:
	if plan.topic == "practice":
		return plan.tiles[plan.ids.find(person.id)]
	return sim.map.BOARD_FRONT if plan.place == "board" else sim.map.WELL_SIDE


func schedule(a, b, topic: String, at: float, place := "well", announce := true) -> void:
	serial += 1
	var plan := {"id": serial, "ids": [a.id, b.id], "at": at, "topic": topic, "status": "scheduled",
		"place":place, "arrived": [], "missed": -1, "repaired": false}
	if topic == "practice":
		plan.tiles = training_pair(at)
		plan.minutes = 0.0
	plans[serial] = plan
	sim.log_event("%s and %s agree to meet at the %s on %s." %
		[sim.link(a), sim.link(b), place_name(place), time_label(at)], announce)
	if sim.mode.player == a or sim.mode.player == b:
		sim.mode.note_read([journal_entry(plan, sim.mode.player)])


func journal_entry(plan: Dictionary, person) -> Dictionary:
	var other = sim.by_id[plan["ids"][1] if plan["ids"][0] == person.id else plan["ids"][0]]
	var at: float = plan["at"]
	var verb := "Practise for five minutes with " if plan.topic == "practice" else "Meet "
	return {"key": "social:%d" % plan["id"], "name": verb + other.short_name(),
		"day": int(at / 1440.0) + 1, "start": fmod(at, 1440.0), "where": "The " + place_name(plan.place)}


func upcoming(person) -> Array:
	return plans.values().filter(func(p): return p["status"] == "scheduled" and person.id in p["ids"])


func next_meeting(person) -> Dictionary:
	var future := upcoming(person)
	future.sort_custom(func(a, b): return a.at < b.at)
	for plan in future:
		if sim.total_minutes >= float(plan["at"]) - 25.0:
			return plan
	return {}


func meeting_steps(person) -> Array:
	var plan := next_meeting(person)
	if plan.is_empty():
		return []
	var target := destination(plan, person)
	var steps := [{"walk": target, "text": "Heading to the " + place_name(plan.place)}]
	if plan.topic == "practice":
		steps.append({"call": func():
			if person.tile != target or plan.status != "scheduled":
				return []
			return [sim.elders.stance_step(person, "horse")]})
	else:
		steps.append({"act":"sit", "mins":3.0, "text":"Waiting at the " + place_name(plan.place)})
	return steps


func _bond(a,b) -> void:
	for pair in [[a,b],[b,a]]:
		sim.conversations.history.remember(pair[0],pair[1],"practice","our training")
		pair[0].add_affection(pair[1],PRACTICE_AFFECTION)
		var rel = pair[0].rel_to(pair[1].id)
		rel.respect = clampf(rel.respect + PRACTICE_RESPECT,-1.0,1.0)


func _practice_partners() -> void:
	# Keep existing pairs together. Fill remaining spaces by distance and
	# stable disciple ID, so the order of the cast doesn't decide friendships.
	var reserved := {}
	for plan in plans.values():
		if plan.topic == "practice" and plan.status == "scheduled" and sim.total_minutes >= plan.at - 25.0:
			for id in plan.ids:
				reserved[id] = true
	var trainees := {}
	for d in sim.cast:
		if d.activity == "train" and not d.id in reserved and not d.asleep and not d.is_down() and d.fight == null and not d.dead and not d.gone:
			trainees[d.id] = d
	var ids := trainees.keys()
	ids.sort()
	var choices := []
	for i in ids.size():
		var a = trainees[ids[i]]
		for j in range(i + 1, ids.size()):
			var b = trainees[ids[j]]
			if not sim.cultivation.can_train_together(a,b):
				continue
			var key := Vector2i(a.id,b.id)
			var rank := -1 if practice_pairs.has(key) else int(a.tile.distance_squared_to(b.tile))
			choices.append({"pair":key,"rank":rank})
	choices.sort_custom(func(x,y): return x.rank < y.rank if x.rank != y.rank else x.pair < y.pair)
	var active := {}
	for choice in choices:
		var key: Vector2i = choice.pair
		if key.x in reserved or key.y in reserved:
			continue
		reserved[key.x] = true
		reserved[key.y] = true
		var record: Dictionary = practice_pairs.get(key,{"last":sim.total_minutes,"minutes":0.0})
		var elapsed: float = sim.total_minutes - record.last
		if elapsed > 1.0:
			record.minutes = 0.0
		elif elapsed > 0 and record.minutes < 5.0:
			record.minutes += elapsed
			if record.minutes >= 5.0:
				var a = trainees[key.x]
				var b = trainees[key.y]
				_bond(a,b)
				a.add_memory("Practised alongside %s." % b.short_name(),0.55)
				b.add_memory("Practised alongside %s." % a.short_name(),0.55)
		record.last = sim.total_minutes
		active[key] = record
	practice_pairs = active


func step() -> void:
	_practice_partners()
	for plan in plans.values():
		if plan["status"] != "scheduled" or sim.total_minutes < float(plan["at"]):
			continue
		var a = sim.by_id.get(plan["ids"][0])
		var b = sim.by_id.get(plan["ids"][1])
		if not is_instance_valid(a) or not is_instance_valid(b) or a.dead or b.dead or a.gone or b.gone:
			plan["status"] = "cancelled"
			continue
		if sim.total_minutes > float(plan["at"]) + MEET_WINDOW:
			_miss(plan, a, b)
			continue
		var present: Array = [a, b].filter(func(d): return not d.asleep and not d.is_down() and d.fight == null \
			and d.tile.distance_to(destination(plan, d)) <= 2.0 and sim.map.in_view(d.tile, destination(plan, d)))
		for d in present:
			if not d.id in plan["arrived"]:
				plan["arrived"].append(d.id)
		if present.size() != 2 or a.tile.distance_to(b.tile) > 3.0 or not sim.map.in_view(a.tile, b.tile):
			plan.erase("last_training")
			continue
		var action := "met at the " + place_name(plan.place)
		if plan.topic == "practice":
			if not present.all(func(d): return d.activity == "train" and d.tile in sim.map.training_spots):
				plan.erase("last_training")
				continue
			var elapsed: float = sim.total_minutes - plan.get("last_training", sim.total_minutes)
			plan.last_training = sim.total_minutes
			if elapsed > 0 and elapsed <= 1.0:
				plan.minutes += elapsed
			if plan.minutes < 5.0:
				continue
			action = "practised together for five minutes"
		plan.status = "kept"
		var training: bool = plan.topic == "practice"
		if training:
			_bond(a,b)
			var key := Vector2i(mini(a.id,b.id),maxi(a.id,b.id))
			practice_pairs[key] = {"last":sim.total_minutes,"minutes":5.0}
		else:
			sim.conversations.history.remember(a,b,"meeting",place_name(plan.place))
			sim.conversations.history.remember(b,a,"meeting",place_name(plan.place))
			a.add_affection(b,0.09)
			b.add_affection(a,0.09)
		for d in present:
			d.mind.needs["social"] = maxf(0.0, float(d.mind.needs["social"]) - 0.24)
			d.add_memory("%s and I %s." % [b.short_name() if d == a else a.short_name(), action], 0.65)
		sim.log_event("%s and %s %s." % [sim.link(a), sim.link(b), action], true)


func _miss(plan: Dictionary, a, b) -> void:
	plan["status"] = "missed"
	if plan["arrived"].size() != 1:
		return
	var waiting = a if a.id in plan["arrived"] else b
	var missing = b if waiting == a else a
	if missing.is_down():
		return
	plan["missed"] = missing.id
	waiting.add_grudge(missing, 0.06, "I waited, but they never came")
	sim.log_event("%s waited for %s at the %s, then left alone." % [sim.link(waiting), sim.link(missing), place_name(plan.place)], true)


func _missed_by(a, b) -> int:
	for id in plans:
		var plan: Dictionary = plans[id]
		if plan["missed"] == a.id and b.id in plan["ids"] and not plan["repaired"]:
			return id
	return -1


func apologize_for_plan(a, b, preview_only := false) -> String:
	var id := _missed_by(a, b)
	if id < 0:
		return "Let’s just make another plan sometime."
	if not preview_only:
		plans[id]["repaired"] = true
	return repair(a, b, 0.08, "I was disappointed, but I appreciate you coming to tell me.",preview_only)


func note_account(teller, listener, record: Dictionary) -> void:
	if record["who"] == teller.id:
		return
	var by_subject: Dictionary = accounts.get_or_add(teller.id, {})
	var existing: Dictionary = by_subject.get(record["who"], {})
	if not existing.is_empty() and Word.observation_key(existing) == Word.observation_key(record):
		if listener.id != record["who"]:
			existing["spread"] = true
		return
	var entry := record.duplicate()
	entry["settled"] = false
	entry["spread"] = listener.id != record["who"]
	by_subject[record["who"]] = entry


func account_about(teller, subject) -> Dictionary:
	return accounts.get(teller.id, {}).get(subject.id, {})


func settle_account(a, b, record: Dictionary, response: String) -> String:
	var previous := account_about(a, b)
	if not previous.is_empty() and Word.observation_key(previous) == Word.observation_key(record):
		if previous["settled"] or previous.get("response", "") == response:
			return "We’ve already said our piece about that."
		previous["response"] = response
		previous["settled"] = response != "stand_by"
	match response:
		"apologize":
			return repair(a, b, 0.14, "Thank you for coming to me. I’d rather we talk directly next time.")
		"qualify":
			return repair(a, b, 0.07, "That’s fair. There was more to it than what you saw.")
		_:
			b.add_grudge(a, 0.04, "we disagreed about what they saw")
			return "I hear you. I still see it differently."


func repair(a, b, amount: float, accepted: String, preview_only := false) -> String:
	var relation: Dictionary = b.rel_to(a.id)
	if float(relation["grudge"]) > 0.6 or float(relation["affection"]) < -0.35:
		if not preview_only:
			relation["grudge"] = maxf(0.0, float(relation["grudge"]) - amount * 0.25)
		return "I heard you. I need some time before we put it behind us."
	if preview_only:
		return accepted
	relation["grudge"] = maxf(0.0, float(relation["grudge"]) - amount)
	b.add_affection(a, amount * 0.25)
	return accepted
