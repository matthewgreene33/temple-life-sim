extends RefCounted
## A line built from pieces (data/talk/pieces.json): intent, who, deed, to whom, where, when, how
## the speaker knows. The record is the meaning; words are written from it. Nothing reads the words.
## Any disciple can speak a claim and any disciple can hear one.

const Word = preload("res://scripts/word.gd")
const MindData = preload("res://scripts/mind/mind_data.gd")
const ORDER := ["who", "deed", "to", "where", "when", "source", "from"]
const PROMPTS := {"who":"Who?", "deed":"Did what?", "to":"To whom?", "where":"Where?", "when":"When?",
	"source":"How do you know?", "from":"Who told you?"}

static var _data := {}

var sim


func _init(world) -> void:
	sim = world


static func data() -> Dictionary:
	if _data.is_empty():
		_data = JSON.parse_string(FileAccess.get_file_as_string("res://data/talk/pieces.json"))
	return _data


static func _row(list: String, id: String) -> Dictionary:
	for row in data()[list]:
		if row.id == id:
			return row
	return {}


static func intent(id: String) -> Dictionary:
	return _row("intents", id)


static func intent_rows() -> Array:
	return data().intents.map(func(i): return ["speak:" + i.id, i.label])


func deed(claim: Dictionary) -> Dictionary:
	var kind: String = intent(claim.intent).deeds
	if kind != "gossip":
		return _row(kind, claim.deed)
	var action: Dictionary = MindData.action(claim.deed)
	return {"id":claim.deed, "action":claim.deed, "label":action.get("name", claim.deed), "weight":float(action.get("rumour", {}).get("juicy", 0.4))}


# ---------------------------------------------------------------- building a line

func start(intent_id: String, speaker) -> Dictionary:
	var claim := {"intent":intent_id, "not":bool(intent(intent_id).get("not", false))}
	if intent(intent_id).who == "me":
		claim.who = speaker.id
	return claim


## The next empty slot, or "" when the line is complete.
func next_slot(claim: Dictionary) -> String:
	var spec := intent(claim.intent)
	for slot in ORDER:
		if claim.has(slot):
			continue
		if slot == "to" and (not claim.has("deed") or not deed(claim).get("victim", false)):
			continue
		if slot in ["where", "when"] and (claim.not or spec.deeds == "gossip"):
			continue
		if slot == "source" and spec.sources.is_empty():
			continue
		if slot == "from" and claim.get("source", "") != "told":
			continue
		return slot
	return ""


func _name(id: int, speaker, listener) -> String:
	if id == speaker.id:
		return "me"
	if listener != null and id == listener.id:
		return "you"
	return sim.by_id[id].short_name()


func _people(exclude: Array) -> Array:
	return sim.cast.filter(func(d): return not d.id in exclude and not d.dead and not d.gone)


func _capital(text: String) -> String:
	return text.left(1).to_upper() + text.substr(1)


func options(claim: Dictionary, slot: String, speaker, listener) -> Array:
	var spec := intent(claim.intent)
	var out := []
	match slot:
		"who":
			var skip := []
			if spec.who in ["others", "third"]:
				skip.append(speaker.id)
			if spec.who == "third":
				skip.append(listener.id)
			for d in _people(skip):
				out.append([str(d.id), _capital(_name(d.id, speaker, listener))])
		"deed":
			if spec.deeds == "gossip":
				for action in MindData.actions().values():
					if not action.rumour.is_empty():
						out.append([action.id, action.name])
			else:
				for row in data()[spec.deeds]:
					out.append([row.id, row.get("mine", row.label) if claim.who == speaker.id else row.label])
		"to":
			for d in _people([claim.who]):
				out.append([str(d.id), _capital(_name(d.id, speaker, listener))])
			out.append(["-1", "Not saying"])
		"where":
			out.append(["any", "Not saying where"])
			for id in sim.map.rooms:
				out.append([id, sim.map.room_name(id)])
			out.append(["courtyard", sim.map.room_name("courtyard")])
		"when":
			for row in data().when:
				out.append([row.id, row.label])
		"source":
			var labels := {"saw":"I saw it", "told":"Someone told me", "think":"I think so", "with":"I was with them"}
			for id in spec.sources:
				if id == "with" and claim.who == speaker.id:
					continue
				out.append([id, labels[id]])
		"from":
			for d in _people([speaker.id, listener.id, claim.who]):
				out.append([str(d.id), d.short_name()])
	return out


func put(claim: Dictionary, slot: String, value: String) -> void:
	claim[slot] = int(value) if slot in ["who", "to", "from"] else value


# ---------------------------------------------------------------- words

func _predicate(claim: Dictionary, speaker, listener) -> String:
	var row := deed(claim)
	if claim.not:
		return "did not " + row.negated
	var text: String = row.said
	var to: int = claim.get("to", -1)
	if to >= 0:
		var name := _name(to, speaker, listener)
		match claim.deed:
			"theft": text = "stole from " + name
			"assault": text = "beat " + name
			"intimidation": text = "threatened " + name
	return text


## The rumour sentence with "{who}" left in, as other people will repeat it.
func _third_person(claim: Dictionary) -> String:
	if intent(claim.intent).deeds == "gossip":
		var rumour: Dictionary = MindData.action(claim.deed).get("rumour", {})
		return str(rumour.get("text", "{who} did something")).replace("{partner}", "someone")
	return "{who} " + _predicate(claim, sim.by_id[claim.who], null)


func words(claim: Dictionary, speaker, listener) -> String:
	var subject: String = "I" if claim.who == speaker.id else ("you" if listener != null and claim.who == listener.id else sim.by_id[claim.who].short_name())
	var sentence: String
	if intent(claim.intent).deeds == "gossip":
		sentence = _third_person(claim).replace("{who}", sim.by_id[claim.who].short_name())
	else:
		sentence = subject + " " + _predicate(claim, speaker, listener)
	var room: String = claim.get("where", "any")
	if room != "any":
		sentence += " at the " + sim.map.room_name(room).trim_prefix("the ").trim_prefix("The ")
	var when: String = _row("when", claim.get("when", "any")).words
	if when != "":
		sentence += " " + when
	match claim.get("source", ""):
		"saw": sentence = "I saw it: " + sentence
		"told": sentence = "%s told me that %s" % [sim.by_id[claim.from].short_name(), sentence]
		"think": sentence = "I think " + sentence
		"with": sentence += ". I was with them"
	return _capital(sentence) + "."


# ---------------------------------------------------------------- is it a lie?

func _days_ago(t: float) -> int:
	return sim.day() - (int(t / 1440.0) + 1)


func _matches(record: Dictionary, row: Dictionary) -> bool:
	if row.has("offence"):
		return record.get("offence", "") == row.offence
	return row.get("seen", []).any(func(part): return str(record.get("what", "")).contains(part))


func _did(person, row: Dictionary) -> bool:
	if row.has("offence"):
		return sim.word.incidents.any(func(i): return i.culprit == person.id and i.offence == row.offence)
	if row.id == "kept_word":
		return sim.conversations.obligations.jobs.values().any(func(j): return j.helper == person.id and j.state == "done")
	return person.chores_done if row.id == "chores" else sim.word.public_deeds_seen.values().any(func(list): return list.any(func(r): return r.who == person.id and _matches(r, row)))


## Records of the speaker's own eyes that back this claim up, matching the place and day claimed.
func _witnessed(speaker, claim: Dictionary) -> bool:
	var row := deed(claim)
	if row.has("action"):
		return speaker.mind.beliefs.values().any(func(b): return b.about == claim.who and b.get("action", "") == row.action and str(b.get("source", "")) == "saw it")
	var days: int = _row("when", claim.get("when", "any")).get("days", -1)
	var room: String = claim.get("where", "any")
	for record in sim.word.recent_observations(speaker):
		if record.who != claim.who or not _matches(record, row):
			continue
		if days >= 0 and _days_ago(record.t) != days:
			continue
		if room != "any" and record.has("room") and record.room != sim.map.room_name(room):
			continue
		return true
	return false


func _heard(speaker, claim: Dictionary) -> bool:
	var teller = sim.by_id[claim.from]
	var row := deed(claim)
	return speaker.mind.beliefs.values().any(func(b): return b.about == claim.who \
		and str(b.get("source", "")) == "heard from " + teller.short_name() \
		and (b.get("action", "") == row.get("action", "?") or b.get("deed", "") == row.id))


## True when the speaker knows the line, or how they claim to know it, is false.
func is_lie(claim: Dictionary, speaker) -> bool:
	var row := deed(claim)
	if claim.who == speaker.id:
		return _did(speaker, row) == bool(claim.not)
	match claim.get("source", ""):
		"saw":
			return not _witnessed(speaker, claim)
		"told":
			return not _heard(speaker, claim)
		"with":
			return _witnessed(speaker, claim) or not sim.word.recent_observations(speaker).any(func(r): return r.who == claim.who)
	return bool(claim.not) and _witnessed(speaker, claim)


# ---------------------------------------------------------------- hearing it

func key(claim: Dictionary) -> String:
	return "claim:%d:%s:%d" % [claim.who, claim.deed, sim.day()]


## Does the listener know for themselves that this is wrong?
func _knows_false(listener, claim: Dictionary) -> bool:
	var row := deed(claim)
	if claim.who == listener.id:
		return _did(listener, row) == bool(claim.not)
	if claim.not:
		return _witnessed(listener, claim)
	var room: String = claim.get("where", "any")
	var days: int = _row("when", claim.get("when", "any")).get("days", -1)
	if room == "any" or days < 0:
		return false
	# They saw the same deed on that day, somewhere else.
	return sim.word.recent_observations(listener).any(func(r): return r.who == claim.who and _matches(r, row) \
		and _days_ago(r.t) == days and r.has("room") and r.room != sim.map.room_name(room))


func trust(listener, speaker, claim: Dictionary, tone := 0) -> float:
	var mine: Dictionary = listener.rel_to(speaker.id)
	var score := 0.5 + float(mine.affection) * 0.5 - float(mine.grudge) * 0.8
	score += float({"saw":0.2, "told":0.0, "think":-0.2, "with":0.15}.get(claim.get("source", ""), 0.25))
	if tone == 1:
		score += 0.03
	if claim.who != speaker.id and claim.who != listener.id:
		var theirs: Dictionary = listener.rel_to(claim.who)
		var hurts: bool = intent(claim.intent).deeds != "good" and not claim.not
		if hurts:
			score += float(theirs.grudge) * 0.4 - maxf(0.0, float(theirs.affection)) * 0.5 - float(deed(claim).weight) * 0.15
	if not claim.not and _witnessed(listener, claim):
		score += 1.0
	return score


func _store(listener, speaker, claim: Dictionary, lie: bool) -> void:
	var row := deed(claim)
	var good: bool = intent(claim.intent).deeds == "good"
	listener.mind.beliefs[key(claim)] = {"key":key(claim), "kind":"rumour", "about":claim.who, "partner":claim.get("to", -1),
		"action":row.get("action", ""), "deed":row.id, "text":_third_person(claim), "level":0, "truth":not lie,
		"secret":not good, "juicy":float(row.weight), "valence":0.4 if good else -0.6,
		"source":"heard from " + speaker.short_name(), "day":sim.day()}


## One person takes in one line. Changes what they believe and how they feel, and returns their answer.
## overheard: they were not the one spoken to, so they say nothing back and no Elder opens a case.
func hear(listener, speaker, claim: Dictionary, lie: bool, tone := 0, overheard := false) -> Dictionary:
	var row := deed(claim)
	var subject = sim.by_id[claim.who]
	var good: bool = intent(claim.intent).deeds == "good"
	var about_me: bool = listener == subject
	if _knows_false(listener, claim):
		if good and about_me and listener.tv("vanity") > 0.6:
			listener.add_affection(speaker, 0.02)
			return {"result":"flattered", "words":"That is not quite what happened. But please, continue."}
		var harm: float = 0.02 if good else (0.15 if about_me else 0.08)
		listener.add_grudge(speaker, harm, "told me something I know is false")
		listener.add_affection(speaker, -0.04)
		return {"result":"caught", "words":"That is a lie, and I know it."}
	var score := trust(listener, speaker, claim, tone)
	var needed: float = 0.65 if sim.word.is_authority(listener) else 0.45
	if about_me and not claim.not:
		if good:
			listener.add_affection(speaker, 0.05)
			return {"result":"believed", "words":"You noticed. Thank you."}
		if speaker != subject:
			listener.add_grudge(speaker, 0.06 if tone < 2 else 0.1, "accused me to my face")
			listener.mind.feel("shame", 0.3)
			return {"result":"confronted", "words":"Who else have you told?"}
	if score < needed:
		if not overheard and not claim.not and not good and float(listener.rel_to(claim.who).affection) > 0.4:
			listener.add_grudge(speaker, 0.04, "spoke against my friend")
		return {"result":"doubted", "words":"I find that hard to believe."}
	if claim.not:
		var forgot := []
		for k in listener.mind.beliefs:
			var b: Dictionary = listener.mind.beliefs[k]
			if b.about == claim.who and b.get("deed", "") == row.id:
				forgot.append(k)
		for k in forgot:
			listener.mind.beliefs.erase(k)
		if not about_me:
			listener.rel_to(claim.who).respect = clampf(float(listener.rel_to(claim.who).respect) + 0.05, -1.0, 1.0)
		return {"result":"believed", "words":"All right. I will not hold that against them."}
	if not about_me:
		if speaker != subject or not good:
			_store(listener, speaker, claim, lie)
		var change: float = float(row.weight) * (0.1 if good else -0.15)
		listener.add_affection(subject, change)
		listener.rel_to(claim.who).respect = clampf(float(listener.rel_to(claim.who).respect) + change, -1.0, 1.0)
		if not good and claim.get("to", -1) == listener.id:
			listener.add_grudge(subject, 0.2, "I was told they wronged me")
	if not overheard and not good and row.has("offence") and sim.word.is_authority(listener) and not about_me:
		sim.word.hear_claim(speaker, listener, subject, row.offence, words(claim, speaker, listener))
		return {"result":"reported", "words":"This is serious. I will see to it."}
	if speaker == subject:
		if not good:
			listener.add_affection(speaker, 0.02)
		return {"result":"believed", "words":"Is that so? Well done." if good else "It took something to tell me that."}
	return {"result":"believed", "words":"Is that so? I will remember this." if not good else "Good. I am glad to hear it."}


## Say the line out loud: the partner hears it, and so does anyone close enough for the volume.
func speak(speaker, listener, claim: Dictionary, lie: bool, tone := 0, volume := 1) -> Dictionary:
	var answer := hear(listener, speaker, claim, lie, tone)
	var radius: int = [0, 2, 5][volume]
	if radius == 0:
		return answer
	for other in sim.cast:
		if other == speaker or other == listener or other.gone or other.dead or other.asleep or other.is_down():
			continue
		if other.tile.distance_to(speaker.tile) <= radius and sim.map.in_view(other.tile, speaker.tile):
			hear(other, speaker, claim, lie, tone, true)
	return answer
