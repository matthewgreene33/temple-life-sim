extends RefCounted
## Both played and autonomous conversations use these topics, responses and consequences.

const TOPICS := {
	"check_in": "How are you holding up?",
	"duty": "How is your work going?",
	"training": "What have you been practicing?",
	"news": "Have you heard anything around the temple?",
	"story": "Tell me about something you remember.",
	"relationship": "How do things stand between us?",
}
const FOLLOW_UPS := {
	"check_in": ["Thank you for telling me.", "I’m here if you need to talk.", "You can tell me how it really is."],
	"duty": ["I see how the work is going.", "I appreciate the work you do.", "Would you have chosen the same duty?"],
	"training": ["Practice takes time.", "I admire the work you’ve put in.", "Where do you still struggle?"],
	"news": ["I’ll keep that in mind.", "Thank you for trusting me.", "Did you see it yourself?"],
	"story": ["I’ll remember that.", "I’m glad you shared it with me.", "Is there more to that story?"],
	"relationship": ["I hear you.", "I’d like us to get along.", "I’d rather we were honest with each other."],
}
const TONES := ["listen", "warm", "direct"]
const MAX_EXCHANGES := 4
const COOLDOWN := 45.0
const INVITATION_COOLDOWN := 75.0

var sim
var active: Dictionary = {}
var cooldowns := {}
var next_invitation_at := 0.0


func _init(temple) -> void:
	sim = temple


func _pair(a, b) -> Vector2i:
	return Vector2i(mini(a.id, b.id), maxi(a.id, b.id))


func _distance(a, b) -> int:
	var delta: Vector2i = a.tile - b.tile
	return absi(delta.x) + absi(delta.y)


func available(d, current := false) -> bool:
	return is_instance_valid(d) and not d.dead and not d.gone and not d.asleep and not d.is_down() \
		and d.fight == null and d.rescuer == null and d.rescue_patient == null \
		and (d.activity in ["", "look", "sit", "read", "wander", "train"] or (current and d.activity == "conversation"))


func can_approach(a, b) -> bool:
	return is_instance_valid(a) and a != b and not a.dead and not a.gone and available(b) \
		and (sim.mode.watch or b != sim.mode.player or sim.total_minutes >= next_invitation_at) \
		and float(cooldowns.get(_pair(a, b), -1.0)) <= sim.total_minutes


func _session(a, b) -> Dictionary:
	return {"opener": a.id, "other": b.id, "lines": [], "used": {}, "pending": "", "exchanges": 0, "met": false}


func begin(a, b) -> bool:
	if not available(a) or not can_approach(a, b) or _distance(a, b) > 2:
		return false
	var player = sim.mode.player
	var played: bool = not sim.mode.watch and (a == player or b == player)
	if played and (not active.is_empty() or not sim.mode.can_open_conversation(a == player)):
		return false
	cooldowns[_pair(a, b)] = sim.total_minutes + COOLDOWN
	var session := _session(a, b)
	if played:
		active = session
		if a != player:
			next_invitation_at = sim.total_minutes + INVITATION_COOLDOWN
			var topic := _preferred_topic(a, b)
			_question(session, a, topic)
			session["pending"] = topic
		sim.mode.show_conversation()
	else:
		_ask(session, a, b, _preferred_topic(a, b))
		_respond(session, a, b, "warm" if a.tv("kindness") > 0.55 else "listen")
		a.say(str(session["lines"][0]["text"]))
		b.say(str(session["lines"].back()["text"]))
	return true


## An NPC has arrived at the person they set out to speak to.
func approach(a, b) -> Array:
	if not begin(a, b):
		a._block("chat")
		return []
	return [{"act": "conversation", "mins": 4.0, "text": "Talking with %s" % b.short_name(), "face_who": b}]


func partner():
	if active.is_empty():
		return null
	var player_id: int = sim.mode.player.id
	var id: int = active["other"] if active["opener"] == player_id else active["opener"]
	return sim.by_id.get(id)


func is_current() -> bool:
	var other = partner()
	return available(sim.mode.player) and available(other, true) and _distance(sim.mode.player, other) <= 2


func choices() -> Array:
	var out: Array = []
	if active.is_empty() or int(active["exchanges"]) >= MAX_EXCHANGES:
		return out
	if active["pending"] != "":
		if active["opener"] != sim.mode.player.id and active["exchanges"] == 0:
			return [["warm", "Answer warmly"], ["listen", "Give a simple answer"], ["direct", "Keep it private"]]
		for i in TONES.size():
			out.append([TONES[i], FOLLOW_UPS[active["pending"]][i]])
		# On an approach, let the player answer or leave before changing the subject.
		return out
	for id in TOPICS:
		if not active["used"].has(id):
			out.append([id, TOPICS[id]])
	return out


func choose(id: String) -> bool:
	if not is_current() or not choices().any(func(option): return option[0] == id):
		return false
	var player = sim.mode.player
	var other = partner()
	if active["pending"] != "":
		if active["opener"] == other.id and active["exchanges"] == 0:
			_answer_invitation(active, player, other, id)
		else:
			_respond(active, player, other, id)
	else:
		_ask(active, player, other, id)
	return true


func finish() -> void:
	active = {}


func _preferred_topic(a, b) -> String:
	if a.mood < -0.25 or b.mood < -0.25 or a.mind.needs.get("social", 0.0) > 0.65:
		return "check_in"
	if not a.mind.beliefs.is_empty() and a.tv("sociability") > 0.55:
		return "news"
	if a.job != "" and not a.chores_done:
		return "duty"
	return "training" if a.tv("diligence") > 0.5 else "story"


func _line(session: Dictionary, speaker, text: String) -> void:
	session["lines"].append({"speaker": speaker.id, "text": text})


func _question(session: Dictionary, speaker, topic: String) -> void:
	session["used"][topic] = true
	_line(session, speaker, TOPICS[topic])


func _ask(session: Dictionary, asker, listener, topic: String) -> void:
	_question(session, asker, topic)
	_line(session, listener, _answer(listener, asker, topic))
	session["pending"] = topic
	_connect(session, asker, listener, 0.012)


func _answer_invitation(session: Dictionary, player, other, tone: String) -> void:
	var topic: String = session["pending"]
	var answer := _answer(player, other, topic) if tone != "direct" else "I’d rather not get into that."
	_line(session, player, answer)
	if tone == "direct":
		_line(session, other, "All right. We can talk about something else.")
		_connect(session, player, other, 0.0)
		_end_exchange(session)
		return
	_follow_up(session, player, other, tone)


func _respond(session: Dictionary, speaker, other, tone: String) -> void:
	_line(session, speaker, FOLLOW_UPS[session["pending"]][TONES.find(tone)])
	_follow_up(session, speaker, other, tone)


func _follow_up(session: Dictionary, speaker, other, tone: String) -> void:
	var topic: String = session["pending"]
	var reaction := _plain_follow_up(other, topic)
	var amount := 0.008
	match tone:
		"warm":
			if float(other.rel_to(speaker.id)["grudge"]) > 0.25:
				reaction = "That’s easier to say than to believe."
				amount = 0.0
			else:
				reaction = "I’m glad you said that. Thank you." if topic == "relationship" else reaction
				amount = 0.025
				other.mind.feel("joy", 0.10)
		"direct":
			if other.tv("pride") > 0.6 or other.tv("temper") > 0.65:
				reaction = "Careful how you speak to me."
				amount = -0.025
				other.mind.feel("anger", 0.10)
			else:
				if topic == "news":
					reaction = "Take it for what it is. News travels faster than certainty here."
	_line(session, other, reaction)
	_connect(session, speaker, other, amount)
	_end_exchange(session)


func _end_exchange(session: Dictionary) -> void:
	session["pending"] = ""
	session["exchanges"] += 1


func _plain_follow_up(speaker, topic: String) -> String:
	match topic:
		"duty":
			return "There’ll be another job tomorrow. Today, at least, is mine to finish."
		"training":
			return "Some days the hardest part is showing up again."
		"news":
			return "If I hear anything clearer, I’ll tell you."
		"story":
			return "Funny what stays with you, isn’t it?"
		"relationship":
			return "We’ll see how we treat each other after today."
	if speaker.mood < -0.25:
		return "It helps a little to say it aloud."
	return "Thank you for stopping to ask."


func _connect(session: Dictionary, a, b, amount: float) -> void:
	for person in [a, b]:
		person.mind.needs["social"] = maxf(0.0, float(person.mind.needs["social"]) - 0.055)
	b.add_affection(a, amount)
	if amount > 0.0:
		a.add_affection(b, amount * 0.5)
	if session["met"]:
		return
	session["met"] = true
	var player = sim.mode.player
	if not sim.mode.watch and (a == player or b == player):
		sim.mode.knowledge.on_chat(b if a == player else a)
		sim.log_event("%s and %s stop to talk." % [sim.link(a), sim.link(b)], true)


func _answer(speaker, listener, topic: String) -> String:
	var guarded: bool = float(speaker.rel_to(listener.id)["grudge"]) > 0.25
	match topic:
		"check_in":
			if guarded:
				return "I’m managing. I’ll leave it at that."
			if float(speaker.wounds.get("sick", 0.0)) > 0.04:
				return "I’ve been feeling unwell. I could use some rest."
			if speaker.mood < -0.25:
				return "It’s been a hard day. Thank you for asking."
			if speaker.energy < 0.3:
				return "Tired. I’ll be glad when I can sit down."
			if speaker.mood > 0.3:
				return "Better than I expected. Today has been kind to me."
			return "Keeping steady. One thing at a time."
		"duty":
			if speaker.job == "":
				return "I haven’t been given a chore today."
			var duty: String = sim.progression.duty_label(speaker).to_lower()
			return "I finished my duty: %s." % duty if speaker.chores_done else "I still have work to do: %s." % duty
		"training":
			var strongest := "stance"
			for skill in ["strength", "striking", "footwork", "breathing"]:
				if float(speaker.skills.get(skill, 0.0)) > float(speaker.skills.get(strongest, 0.0)):
					strongest = skill
			return "I’ve put the most work into %s. There’s always more to learn." % strongest
		"news":
			if guarded:
				return "I keep what I hear to myself."
			sim.share_gossip(speaker, listener)
			var news: String = sim.minds.gossip(speaker, listener)
			return news if news != "" else "Nothing I’m ready to pass along."
		"story":
			if guarded:
				return "That’s a story for another day."
			var story: String = sim.minds.share_story(speaker, listener)
			return story if story != "" else "Nothing comes to mind that I haven’t already told you."
		"relationship":
			if guarded:
				return "I haven’t forgotten what happened between us. I’m still keeping my distance."
			var affection: float = speaker.rel_to(listener.id)["affection"]
			if affection >= 0.3:
				return "I count you as a friend."
			if affection < -0.15:
				return "We haven’t got along well so far."
			return "I don’t know you well yet. That can change."
	return "I’m not sure what to say."
