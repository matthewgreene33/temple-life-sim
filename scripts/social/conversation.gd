extends RefCounted
## Both played and autonomous conversations use these topics, responses and consequences.

const Composer = preload("res://scripts/social/composer.gd")
const Requests = preload("res://scripts/social/requests.gd")
const Word = preload("res://scripts/word.gd")
const WitnessDialogue = preload("res://scripts/social/witness_dialogue.gd")
const ConversationThreads = preload("res://scripts/social/conversation_threads.gd")
const Claims = preload("res://scripts/social/claims.gd")
const OBSERVATION_LIMIT := 8
const INTEREST_QUESTION := "What do you like?"

const TOPICS := {
	"check_in": "How are you holding up?",
	"duty": "How is your work going?",
	"training": "What have you been practicing?",
	"news": "Have you heard anything around the temple?",
	"story": "Tell me about something you remember.",
	"relationship": "How do things stand between us?",
}
const EXTRA_TOPICS := {
	"home": "Where did you grow up?",
	"hall": "What is your place in the temple?",
	"faith": "What do you make of the temple’s practices?",
	"meal": "What do you think of the food here?",
	"plans": "What are you hoping to do this Season?",
	"rest": "When did you last get some rest?",
}
const FOLLOW_UPS := {
	"check_in": ["Thank you for telling me.", "I’m here if you need to talk.", "You can tell me how it really is."],
	"duty": ["I see how the work is going.", "I appreciate the work you do.", "Would you have chosen the same duty?"],
	"training": ["Practice takes time.", "I admire the work you’ve put in.", "Where do you still struggle?"],
	"news": ["I’ll keep that in mind.", "Thank you for trusting me.", "Did you see it yourself?"],
	"story": ["I’ll remember that.", "I’m glad you shared it with me.", "Is there more to that story?"],
	"relationship": ["I hear you.", "I’d like us to get along.", "I’d rather we were honest with each other."],
	"home": ["That sounds far from here.", "I’m glad you told me about home.", "Would you go back if you could?"],
	"hall": ["I was wondering how it worked.", "The temple needs people who take that seriously.", "Are you happy where you are?"],
	"faith": ["I’ve wondered about that too.", "I respect what it means to you.", "What happens when doubt creeps in?"],
	"meal": ["We’ll see what the kitchen has next.", "I appreciate what goes into feeding us.", "What would you cook if it were up to you?"],
	"plans": ["I’ll be interested to see how it goes.", "I hope things go well for you.", "What’s standing in your way?"],
	"rest": ["I hope you get the chance to sit down.", "Look after yourself today.", "Can the work wait a little?"],
	"interests": ["I’ll remember that.", "I’m glad you told me.", "Have you always felt that way?"],
	"escort_return": ["Thank you for telling me what happened.", "I’m glad you came back. I’m here if you need to talk.", "Is there anything you want the Elders to hear?"],
	"escort_before": ["I’ll ask how it went when you get back.", "Take care out there. I’ll be thinking of you.", "Do you think the party is ready?"],
}
const TONES := ["listen", "warm", "direct"]
const MAX_EXCHANGES := 4
const COOLDOWN := 45.0
const INVITATION_COOLDOWN := 75.0

var sim
var history
var restitution
var encounters
var information
var obligations
var threads: ConversationThreads
var claims: Claims
var active: Dictionary = {}
var cooldowns := {}
var next_invitation_at := 0.0


func _init(temple) -> void:
	sim = temple
	history = preload("res://scripts/social/shared_history.gd").new(sim)
	restitution = preload("res://scripts/social/restitution.gd").new(sim)
	encounters = preload("res://scripts/social/encounters.gd").new(sim)
	information = preload("res://scripts/social/information.gd").new(sim)
	obligations = preload("res://scripts/social/obligations.gd").new(sim)
	threads = ConversationThreads.new(sim)
	claims = Claims.new(sim)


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
	if sim.social_threads_enabled and is_instance_valid(b) and b.activity == "train" and not threads.next_meeting(b).is_empty() and (sim.mode.watch or a != sim.mode.player):
		return false
	return is_instance_valid(a) and a != b and not a.dead and not a.gone and available(b) \
		and (sim.mode.watch or b != sim.mode.player or sim.total_minutes >= next_invitation_at) \
		and float(cooldowns.get(_pair(a, b), -1.0)) <= sim.total_minutes


func _session(a, b) -> Dictionary:
	return {"opener": a.id, "other": b.id, "lines": [], "used": {}, "pending": "", "exchanges": 0, "met": false}


func begin(a, b) -> bool:
	if active.is_empty() and not sim.mode.watch and a == sim.mode.player and encounters.open(b,false):
		return true
	if not available(a) or not can_approach(a, b) or _distance(a, b) > 2:
		return false
	if sim.live_confrontations and not sim.map.in_view(a.tile, b.tile):
		return false
	var player = sim.mode.player
	var played: bool = not sim.mode.watch and (a == player or b == player)
	if played and (not active.is_empty() or not sim.mode.can_open_conversation(a == player)):
		return false
	if not played or a != player:
		cooldowns[_pair(a, b)] = sim.total_minutes + COOLDOWN
	var session := _session(a, b)
	var observation := _offered_observation(a, b)
	if played:
		active = session
		if a != player:
			next_invitation_at = sim.total_minutes + INVITATION_COOLDOWN
			if sim.social_threads_enabled and _thread_opening(session, a, b, true):
				pass
			elif observation.is_empty():
				var topic := _preferred_topic(a, b)
				_question(session, a, topic)
				session["pending"] = topic
			else:
				_share_observation(session, a, b, observation)
		sim.mode.show_conversation()
	elif sim.social_threads_enabled and _thread_opening(session, a, b, false):
		a.say(str(session["lines"][0]["text"]))
	elif not observation.is_empty():
		_share_observation(session, a, b, observation)
		_respond_to_observation(session, b, a, "care" if b.tv("kindness") > 0.55 else "reserve")
		a.say(str(session["lines"][0]["text"]))
		var theirs: Array = session["lines"].filter(func(line): return line["speaker"] == b.id)
		b.say(str(theirs.back()["text"]))
	else:
		var shared: Array = a.mind.shared_interests_with(b.id) if sim.interest_conversations_enabled else []
		if not shared.is_empty() and a.tv("sociability") >= 0.55:
			_discuss_interest(session, a, b, shared.front())
		else:
			var topic := _preferred_topic(a, b)
			_ask(session, a, b, topic)
			shared = a.mind.shared_interests_with(b.id) if topic == "interests" else []
			if shared.is_empty():
				_respond(session, a, b, "warm" if a.tv("kindness") > 0.55 else "listen")
			else:
				_discuss_interest(session, a, b, shared.front())
		a.say(str(session["lines"][0]["text"]))
		b.say(str(session["lines"].back()["text"]))
	return true


## Someone walked up to the player to ask a favour (scripts/player/favours.gd). Opens the
## conversation window with their request and Agree / Decline. Returns false if it can't open yet.
func begin_favour(a, player, f: Dictionary) -> bool:
	if not active.is_empty() or sim.mode.watch or not available(a) or _distance(a, player) > 2:
		return false
	if player.asleep or player.is_down() or player.fight != null or player.rescuer != null \
			or player.activity in ["pray", "eat", "listen", "exam", "hearing", "sleep", "witness", "kneel"]:
		return false   # wait until they are free
	if sim.live_confrontations and not sim.map.in_view(a.tile, player.tile):
		return false
	if player.activity != "":
		player._abort()
	sim.mode._walk_path.clear()
	sim.mode._pending = {}
	var session := _session(a, player)
	session["favour"] = f
	cooldowns[_pair(a, player)] = sim.total_minutes + COOLDOWN
	active = session
	_line(session, a, str(f["ask"]) + " Please finish by " + sim.fmt_time(fmod(float(f["until"]),1440.0)) + ".")
	sim.mode.show_conversation()
	return true


func _answer_favour(session: Dictionary, player, other, agree: bool) -> void:
	var f: Dictionary = session["favour"]
	session.erase("favour")
	if agree:
		_line(session, player, Composer.REPLIES["favour:accept"])
		_line(session, other, "Thank you! I won't forget it.")
		sim.mode.favours._accept(f)
	else:
		_line(session, player, Composer.REPLIES["favour:decline"])
		_line(session, other, "Ah. Another time, then.")
		sim.mode.favours._decline(f)
	session["exchanges"] = int(session["exchanges"]) + 1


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


func discipline_session(a, accused, case_id: int, offence: String) -> Dictionary:
	var session := _session(a, accused)
	session["discipline_case"] = case_id
	_line(session, a, "%s, stand a moment. I have a charge to put to you: %s." % [accused.given_name, offence])
	return session


func discipline_ruling(session: Dictionary, a, accused, answer: String, verdict: String) -> void:
	_line(session, accused, Composer.REPLIES["discipline:acknowledge"] if answer == "acknowledge" else Composer.REPLIES["discipline:listen"])
	_line(session, a, "The sentence is %s. The Hall will enter it in the Ledger." % verdict)
	session["discipline_answered"] = true


func is_discipline() -> bool:
	return active.has("discipline_case")


func is_current() -> bool:
	if is_discipline():
		return active.get("discipline_answered", false) or sim.word.confrontations.has(active["discipline_case"])
	var other = partner()
	return available(sim.mode.player) and available(other, true) and _distance(sim.mode.player, other) <= 2


func choices() -> Array:
	var out: Array = []
	if active.is_empty() or int(active["exchanges"]) >= MAX_EXCHANGES:
		return out
	if active.has("memory"):
		return history.rows(active.memory)
	if active.has("encounter"):
		return encounters.choices(active)
	if active.has("news_offer"):
		return information.offer_choices(active)
	if active.has("catalog") or active.has("incoming_demand"):
		return information.choices(active)
	if active.has("private_offer"):
		if active.private_offer.kind=="dust":
			return [["private:yes","Repay the favor by dusting"],["private:no","Keep the debt for later"]]
		return [["private:yes","Promise to keep it private"],["private:no","Decline to promise"]]
	if active.has("counter"):
		return [["deal:yes",("[LIE] " if active.counter.kind == "lie" else "") + "Agree to their price"],["deal:no","Decline the counteroffer"]]
	if active.has("practice_offer"):
		return [["practice:yes", "Agree to practise together"], ["practice:no", "Decline"]]
	if active.has("speech"):
		return _speech_choices()
	if active.has("draft"):
		return Requests.choices(self, sim.mode.player, partner())
	if active.has("favour"):
		return [["favour:accept", "Agree"], ["favour:decline", "Politely decline"]]
	if is_discipline():
		return [] if active.get("discipline_answered", false) else [
			["discipline:acknowledge", "Acknowledge the charge"], ["discipline:listen", "Hear the ruling in silence"]]
	if active.has("plan_offer"):
		out.append(["thread:accept_plan", "Agree to meet by the well"])
		if not active["plan_offer"]["later"]:
			out.append(["thread:later_plan", "Suggest tomorrow at the same time"])
		out.append(["thread:decline_plan", "Decline the invitation"])
		return out
	if active.has("apology_offer"):
		return [["thread:accept_apology", "Accept their apology"], ["thread:hold_apology", "Tell them you need time"]]
	if active.has("witness_turn"):
		var turn: Dictionary = active["witness_turn"]
		if sim.social_threads_enabled and turn["teller"] == sim.mode.player.id and turn["record"]["who"] == partner().id:
			return _dispute_choices(active)
		if sim.social_threads_enabled and turn["record"]["who"] == sim.mode.player.id:
			return [["thread:own_it", "Acknowledge what happened"], ["thread:context", "Explain they only saw part of it"],
				["thread:deny", "[LIE] Deny the witnessed deed"]]
		return WitnessDialogue.replies(turn["record"], sim.mode.player, turn["teller"], _subject(turn["record"]))
	if active.get("witness_menu", false):
		for record in _shareable(active, sim.mode.player):
			out.append(["witness_show:" + Word.observation_key(record), record["line"]])
		out.append(["witness_back", "Back to topics"])
		return out
	if active["pending"] != "":
		if active["opener"] != sim.mode.player.id and active["exchanges"] == 0:
			if active.pending == "news":
				return information.news_choices(sim.mode.player,partner())
			return [["warm", "Answer warmly"], ["listen", "Give a simple answer"], ["direct", "Keep it private"]]
		for i in TONES.size():
			out.append([TONES[i], FOLLOW_UPS[active["pending"]][i]])
		if active.pending == "check_in" and active.get("care_disclosed",false) and sim.outdoors.can_promise_care(sim.mode.player,partner()):
			out.append(["support:promise", "Offer to notify the physician"])
		if sim.interest_conversations_enabled and active["pending"] == "interests":
			out.append_array(_interest_choices(active, sim.mode.player, partner()))
		# On an approach, let the player answer or leave before changing the subject.
		return out
	for id in sim.outdoors.care_to_report(sim.mode.player,partner()):
		out.append(["support:notify:%d" % id,"Tell the physician about " + sim.by_id[id].short_name()])
	for id in TOPICS:
		if not active["used"].has(id):
			out.append([id, TOPICS[id]])
	if sim.interest_conversations_enabled:
		if not active["used"].has("interests"):
			out.append(["interests", INTEREST_QUESTION])
		out.append_array(_interest_choices(active, sim.mode.player, partner()))
	if sim.witness_conversations_enabled:
		for id in EXTRA_TOPICS:
			if not active["used"].has(id):
				out.append([id, EXTRA_TOPICS[id]])
		if not _shareable(active, sim.mode.player).is_empty():
			out.push_front(["witness_menu", "Talk about something you saw"])
		if not active["used"].has("ask_witness"):
			out.push_front(["ask_witness", "What have you seen with your own eyes?"])
	if sim.social_threads_enabled:
		var p = sim.mode.player
		out = threads.choices(p, partner()) + out
		var free := not threads._has_plan(p.id, partner().id) and not threads.open_times(p, partner()).is_empty()
		if free:
			out.push_front(["ask:place", "Arrange a meeting…"])
		var debt: int = obligations.owed(partner(),p)
		var owing: int = obligations.owed(p,partner())
		var label := "Ask a favor…" if debt == 0 else "Ask a favor… (%d owed to you)" % debt
		if owing > 0:
			label += " · You owe %d" % owing
		out.push_front(["info:menu","Information, silence and threats…"])
		out.push_front(["ask:favor", label])
		var intents := Claims.intent_rows()
		intents.reverse()
		for row in intents:
			out.push_front(row)
		for job in obligations.jobs.values():
			if job.state == "active" and job.helper == p.id and job.kind == "secret" and job.asker != partner().id and obligations.leak(p,partner(),true,true) != "":
				out.push_front(["betray","Disclose " + job.subject + " despite your promise"])
				break
	return out


func _speech_choices() -> Array:
	var claim: Dictionary = active.speech
	var me = sim.mode.player
	var slot := claims.next_slot(claim)
	if slot == "":
		return [["speech:say", ("[LIE] " if claims.is_lie(claim, me) else "") + "Say it"]]
	var out := []
	for row in claims.options(claim, slot, me, partner()):
		out.append(["piece:%s:%s" % [slot, row[0]], row[1]])
	out.append(["speech:drop", "Back to intents"])
	return out


func _say_speech(player, other) -> void:
	var claim: Dictionary = active.speech
	var delivery: Dictionary = active.get("_delivery", {})
	var lie := claims.is_lie(claim, player)
	var text := claims.words(claim, player, other)
	active.erase("speech")
	_line(active, player, text)
	if lie:
		active.lines.back().marker = "[LIE] "
	var answer := claims.speak(player, other, claim, lie, int(delivery.get("tone", 0)), int(delivery.get("volume", 1)))
	_line(active, other, answer.words)
	_end_exchange(active)


func preview() -> String:
	if active.has("offer"):
		var d: Dictionary = active.offer
		var text: String = d.words
		if d.kind in ["coin","favor","swap"]:
			text += " If accepted, you will share “%s”" % d.claim.text
		return information.marker(d) + text
	var d: Dictionary = active.get("draft", {})
	if d.get("stage") == "preview":
		return ("[LIE] " if d.kind == "lie" else "") + Requests.TONES[d.tone] + " · " + Requests.VOLUMES[d.volume] + " · “" + Requests.sentence(threads, d) + "”"
	return ""


func panel_choices() -> Array:
	return Composer.choices(self)


func choose(id: String) -> bool:
	if id.begins_with("compose:"):
		return is_current() and Composer.choose(self,id)
	if not is_current() or not choices().any(func(option): return option[0] == id):
		return false
	var player = sim.mode.player
	var other = partner()
	if id.begins_with("speak:"):
		active.speech = claims.start(id.trim_prefix("speak:"), player)
		return true
	if id.begins_with("piece:"):
		claims.put(active.speech, id.get_slice(":", 1), id.get_slice(":", 2))
		return true
	if id == "speech:drop":
		active.erase("speech")
		return true
	if id == "speech:say":
		_say_speech(player, other)
		return true
	if id.begins_with("memory:"):
		return history.answer(self,active,other,player,id.trim_prefix("memory:"))
	if id.begins_with("support:"):
		return resolve_support(player,other,id)
	if id.begins_with("case:"):
		return encounters.resolve(self,active,id.trim_prefix("case:"))
	if id.begins_with("trade:"):
		return information.answer_offer(self,active,id.trim_prefix("trade:"))
	if id.begins_with("news:"):
		return information.share_news(self,active,player,other,id.trim_prefix("news:"))
	if id.begins_with("info:"):
		information.choose(self,active,player,other,id.trim_prefix("info:"))
		return true
	if id.begins_with("private:"):
		var offer: Dictionary = active.private_offer
		var answer := Composer._words(self,{"action":id})
		active.erase("private_offer")
		var accepted: bool = id == "private:yes" and obligations.agree(other,player,offer)
		_line(active,player,answer if accepted or id=="private:no" else Composer.REPLIES["private:no"])
		_end_exchange(active)
		return true
	if id == "betray":
		var words: String = obligations.leak(player,other,true,false,active.get("_delivery",{}).get("volume",1))
		if words.is_empty():
			return false
		_line(active,player,words)
		_end_exchange(active)
		return true
	if id.begins_with("deal:"):
		var counter: Dictionary = active.counter
		active.erase("counter")
		var yes: bool = id == "deal:yes" and obligations.agree(player,other,counter)
		_line(active,player,Composer.REPLIES["deal:yes"] if yes else Composer.REPLIES["deal:no"])
		if yes and counter.kind == "lie":
			active.lines.back().marker = "[LIE] "
		_end_exchange(active)
		return true
	if id.begins_with("practice:"):
		var offer: Dictionary = active.practice_offer
		active.erase("practice_offer")
		if id == "practice:yes" and threads.open_times(player, other, true).has(offer.at) and not threads._has_plan(player.id, other.id):
			_line(active, player, Composer.REPLIES["practice:yes"])
			threads.schedule(other, player, "practice", offer.at, "yard", false)
		else:
			_line(active, player, Composer.REPLIES["practice:no"])
		_end_exchange(active)
		return true
	if id.begins_with("ask:"):
		Requests.choose(self, player, other, id.trim_prefix("ask:"))
		return true
	if id.begins_with("favour:"):
		_answer_favour(active, player, other, id == "favour:accept")
		return true
	if id.begins_with("discipline:"):
		return sim.word.resolve_confrontation(active["discipline_case"], id.trim_prefix("discipline:"))
	if id.begins_with("thread:"):
		_thread_choice(active, player, other, id)
	elif id.begins_with("witness_reply:"):
		_respond_to_observation(active, player, other, id.trim_prefix("witness_reply:"))
	elif id.begins_with("witness_show:"):
		var record := _find_observation(active, player, id.trim_prefix("witness_show:"))
		active.erase("witness_menu")
		_share_observation(active, player, other, record)
	elif id == "witness_menu":
		active["witness_menu"] = true
	elif id == "witness_back":
		active.erase("witness_menu")
	elif id == "ask_witness":
		_ask_for_observation(active, player, other)
	elif id.begins_with("interest:"):
		_discuss_interest(active, player, other, id.trim_prefix("interest:"))
	elif active["pending"] != "":
		if active["opener"] == other.id and active["exchanges"] == 0:
			_answer_invitation(active, player, other, id)
		else:
			_respond(active, player, other, id)
	else:
		_ask(active, player, other, id)
	return true


func support_words(id: String) -> String:
	var patient = sim.by_id.get(int(id.get_slice(":",2)))
	return "Please examine %s. I promised to tell you they need help." % patient.short_name() if patient != null else ""


func resolve_support(player, other, id: String) -> bool:
	if id == "support:promise":
		_line(active,player,Composer.REPLIES[id])
		var agrees: bool = other.rel_to(player.id).grudge < 0.3 and sim.outdoors.promise_care(player,other)
		_line(active,other,"Thank you. Please tell them." if agrees else "No, I’d rather not ask.")
		_connect(active,player,other,0.025 if agrees else 0.0)
	else:
		var patient_id := int(id.get_slice(":",2))
		_line(active,player,support_words(id))
		var notified: bool = sim.outdoors.notify_care(player,other,patient_id)
		_line(active,other,"I’ll examine them when I can. I can’t promise a cure." if notified else "I can’t arrange that examination now.")
		_connect(active,player,other,0.01 if notified else 0.0)
	_end_exchange(active)
	return true


func finish() -> void:
	if active.has("encounter"):
		encounters.pending.erase(partner().id)
	if active.has("incoming_demand"):
		active.incoming_demand.result = "walked away"
	active = {}


func _thread_opening(session: Dictionary, speaker, other, interactive: bool) -> bool:
	var callback := threads.wanted_topic(speaker, other)
	if callback == "thread:missed":
		_line(session, speaker, Composer.REPLIES["thread:missed"])
		session["apology_offer"] = speaker.id
		if not interactive:
			var response := "thread:accept_apology" if float(other.rel_to(speaker.id)["grudge"]) < 0.4 else "thread:hold_apology"
			_thread_choice(session, other, speaker, response)
		return true
	if callback == "thread:return":
		_line(session, speaker, "You asked how I was feeling before the escort. I wanted to tell you how it went.")
		_return_account(session, other, speaker)
		return true
	if callback.begins_with("thread:check:"):
		var topic := callback.trim_prefix("thread:check:")
		if interactive:
			_line(session, speaker, ConversationThreads.CHECK_INS[topic])
			session["pending"] = topic
		else:
			_resume_check_in(session, speaker, other, topic)
			_respond(session, speaker, other, "warm")
		return true
	if history.open(self,session,speaker,other,interactive):
		return true
	if obligations.initiate(self, session, speaker, other, interactive):
		return true
	if interactive and information.propose(self,session,speaker,other):
		return true
	if not interactive and information.npc_trade(self,session,speaker,other):
		return true
	if Requests.initiate(self, session, speaker, other, interactive):
		return true
	if threads.can_invite(speaker, other) and speaker.tv("sociability") >= 0.55 \
			and float(other.rel_to(speaker.id)["affection"]) >= 0.12 \
			and posmod(hash([speaker.id, other.id, sim.day()]), 4) == 0:
		var topics: Array = speaker.mind.shared_interests_with(other.id)
		_offer_plan(session, speaker, other, topics.front(), interactive and other == sim.mode.player, not interactive)
		return true
	return false


func _resume_check_in(session: Dictionary, asker, other, topic: String) -> void:
	_line(session, asker, ConversationThreads.CHECK_INS[topic])
	_line(session, other, _answer(other, asker, topic))
	session["pending"] = topic
	threads.note_answer(asker, other, topic)
	_connect(session, asker, other, 0.025)


func _return_account(session: Dictionary, listener, survivor) -> void:
	_line(session, survivor, threads.discuss_return(listener, survivor))
	_connect(session, listener, survivor, 0.034)
	_end_exchange(session)
	if session["opener"] == sim.mode.player.id or listener == sim.mode.player and not sim.mode.watch:
		session["pending"] = "escort_return"


func _offer_plan(session: Dictionary, speaker, other, topic: String, incoming: bool, autonomous := false) -> void:
	var activity: String = threads.activity_text(speaker, topic).to_lower()
	_line(session, speaker, "Would you like to %s by the well?" % activity)
	if not threads.can_invite(speaker, other):
		_line(session, other, "I’d rather leave that for another time.")
		_end_exchange(session)
		return
	var at: float = threads.meeting_time(speaker, other)
	var later: bool = int(at / 1440.0) > int(sim.total_minutes / 1440.0)
	if not incoming and not later and other.job != "" and not other.chores_done and other.tv("diligence") > 0.75:
		at = threads.meeting_time(speaker, other, true)
		later = true
		_line(session, other, "I want to finish my work today. Could we do %s instead?" % threads.time_label(at))
	else:
		_line(session, speaker if incoming else other, "How about %s?" % threads.time_label(at))
	session["plan_offer"] = {"topic": topic, "at": at, "later": later, "proposer": speaker.id}
	if autonomous:
		_resolve_plan(session, other, speaker, "thread:accept_plan")


func _resolve_plan(session: Dictionary, speaker, other, response: String) -> void:
	var offer: Dictionary = session["plan_offer"]
	match response:
		"thread:later_plan":
			_line(session, speaker, Composer.REPLIES["thread:later_plan"])
			offer["at"] = threads.meeting_time(speaker, other, true)
			offer["later"] = true
			_line(session, other, "All right. How about %s?" % threads.time_label(offer["at"]))
			return
		"thread:accept_plan":
			_line(session, speaker, "I’ll meet you by the well on %s." % threads.time_label(offer["at"]))
			threads.schedule(speaker, other, offer["topic"], offer["at"])
			_line(session, other, "It’s a plan. I’ll see you there.")
			_connect(session, speaker, other, 0.018)
		_:
			_line(session, speaker, Composer.REPLIES["thread:decline_plan"])
			_line(session, other, "All right. Maybe another day.")
	session.erase("plan_offer")
	_end_exchange(session)


func _dispute_choices(session: Dictionary) -> Array:
	var out := [
		["thread:stand_by", "Stand by what you saw"],
		["thread:qualify", "Acknowledge you only saw part of it"],
		["thread:apologize", "Apologize for spreading the story"],
	]
	if not session.get("heard_side", false):
		out.push_front(["thread:side", "Ask for their side of the story"])
	return out


func _thread_choice(session: Dictionary, speaker, other, id: String) -> void:
	if session.has("plan_offer"):
		_resolve_plan(session, speaker, other, id)
	elif session.has("apology_offer"):
		if id == "thread:accept_apology":
			_line(session, speaker, threads.apologize_for_plan(other, speaker))
		else:
			_line(session, speaker, Composer.REPLIES["thread:hold_apology"])
		session.erase("apology_offer")
		_end_exchange(session)
	elif id.begins_with("thread:plan:"):
		_offer_plan(session, speaker, other, id.trim_prefix("thread:plan:"), false)
	elif id.begins_with("thread:check:"):
		_resume_check_in(session, speaker, other, id.trim_prefix("thread:check:"))
	elif id == "thread:escort":
		_line(session, speaker, Composer.REPLIES["thread:escort"])
		_line(session, other, threads.ask_escort(speaker, other))
		_connect(session, speaker, other, 0.028)
		session["pending"] = "escort_before"
	elif id == "thread:return":
		_line(session, speaker, Composer.REPLIES["thread:return"])
		_return_account(session, speaker, other)
	elif id == "thread:missed":
		_line(session, speaker, Composer.REPLIES["thread:missed"])
		_line(session, other, threads.apologize_for_plan(speaker, other))
		_end_exchange(session)
	elif id == "thread:account":
		var record: Dictionary = threads.account_about(speaker, other)
		_line(session, speaker, Composer.REPLIES["thread:account"])
		_share_observation(session, speaker, other, record)
	elif id in ["thread:own_it", "thread:context", "thread:deny"]:
		_answer_dispute(session, speaker, other, id)
	else:
		_address_dispute(session, speaker, other, id.trim_prefix("thread:"))


func _answer_dispute(session: Dictionary, speaker, witness, response: String) -> void:
	match response:
		"thread:own_it":
			_line(session, speaker, Composer.REPLIES["thread:own_it"])
			_line(session, witness, threads.repair(speaker, witness, 0.07, "I appreciate you saying so directly."))
		"thread:context":
			_line(session, speaker, Composer.REPLIES["thread:context"])
			_line(session, witness, "I can listen. I’ll be clear about what I actually saw.")
		_:
			_line(session, speaker, Composer.REPLIES["thread:deny"])
			session.lines.back().marker = "[LIE] "
			_line(session, witness, "Then we disagree. I’ll stick to what I saw.")
			witness.add_grudge(speaker, 0.03, "we disagreed about what I witnessed")
	session.erase("witness_turn")
	_end_exchange(session)


func _address_dispute(session: Dictionary, speaker, other, response: String) -> void:
	var record: Dictionary = session["witness_turn"]["record"]
	if response == "side":
		_line(session, speaker, Composer.REPLIES["thread:side"])
		var deed: String = str(record["line"]).trim_suffix(".")
		if other.tv("honesty") >= 0.6:
			_line(session, other, "You saw me, and I won’t deny it. I’d like you to hear me before you decide what it means: %s." % deed)
		else:
			_line(session, other, "I remember that differently. You can tell people what you saw, but please don’t speak for me.")
		session["heard_side"] = true
		return
	var reply: Dictionary = {"stand_by": Composer.REPLIES["thread:stand_by"], "qualify": Composer.REPLIES["thread:qualify"],
		"apologize": "I’m sorry I spread the story before speaking to you."}
	if not threads.account_about(speaker, other).get("spread", false):
		reply["apologize"] = "I’m sorry for the way I brought it up."
	_line(session, speaker, reply[response])
	_line(session, other, threads.settle_account(speaker, other, record, response))
	session.erase("witness_turn")
	session.erase("heard_side")
	_end_exchange(session)


func _interest_choices(session: Dictionary, asker, other) -> Array:
	var out: Array = []
	for topic in asker.mind.interests_known_about(other.id):
		var id := "interest:" + str(topic)
		if not session["used"].has(id):
			var label: String = asker.mind.topic_name(topic)
			out.append([id, "Talk about %s%s" % [label, " together" if asker.mind.loves(topic) else ""]])
	return out


func _reveal_interests(speaker, listener, preview_only := false) -> String:
	if not _willing_to_share(speaker, listener):
		return "I’d rather keep that to myself."
	var liked: Array = speaker.mind.favorite_topics()
	if liked.is_empty():
		return "Nothing in particular comes to mind right now."
	var known: Array = listener.mind.interests_known_about(speaker.id)
	var new_topics := liked.filter(func(topic): return not known.has(topic)).slice(0, 2)
	var disclosed := new_topics if not new_topics.is_empty() else liked.slice(0, 2)
	var names: Array = []
	for topic in disclosed:
		if not preview_only:
			listener.mind.learn_interest(speaker.id, topic)
		names.append(speaker.mind.topic_name(topic))
	var interests := " and ".join(PackedStringArray(names))
	return _day_line(speaker, "interests", ["I’ve always liked %s.", "I’m rather fond of %s.", "I’ll gladly talk about %s."]) % interests


func _discuss_interest(session: Dictionary, speaker, other, topic: String) -> void:
	session["used"]["interest:" + topic] = true
	var name: String = speaker.mind.topic_name(topic)
	var shared: bool = _willing_to_share(other, speaker) and speaker.mind.loves(topic) and other.mind.loves(topic)
	if shared:
		_line(session, speaker, "I enjoy %s too." % name)
		_line(session, other, _day_line(other, topic, ["Then we have something in common. Let’s talk about it again.",
			"I’m glad to have someone to talk about it with. Not everyone here understands the appeal."]))
		other.mind.learn_interest(speaker.id, topic)
		speaker.mind.feel("joy", 0.1)
		other.mind.feel("joy", 0.1)
		_connect(session, speaker, other, 0.045, 0.12)
	else:
		_line(session, speaker, "What do you like about %s?" % name)
		if other.mind.loves(topic) and _willing_to_share(other, speaker):
			_line(session, other, "I can happily lose track of time thinking about it." if topic == other.mind.obsession \
				else "It’s something I always enjoy coming back to.")
			_connect(session, speaker, other, 0.015)
		else:
			_line(session, other, "I’d rather talk about something else right now.")
	_end_exchange(session)


func _shareable(session: Dictionary, teller) -> Array:
	var observations: Array = sim.word.recent_observations(teller)
	return observations.filter(func(r): return not session["used"].has(Word.observation_key(r)) and not information.sealed(teller,Word.observation_key(r))).slice(0, OBSERVATION_LIMIT)


func _find_observation(session: Dictionary, teller, key: String) -> Dictionary:
	for record in _shareable(session, teller):
		if Word.observation_key(record) == key:
			return record
	return {}


func _subject(record: Dictionary) -> String:
	var who = sim.by_id.get(record["who"])
	return who.short_name() if is_instance_valid(who) else "that disciple"


func _willing_to_share(teller, listener) -> bool:
	var relation: Dictionary = teller.rel_to(listener.id)
	return float(relation["grudge"]) <= 0.25 and float(relation["affection"]) >= -0.15


func _offered_observation(teller, listener) -> Dictionary:
	if not sim.witness_conversations_enabled or teller == sim.mode.player and not sim.mode.watch:
		return {}
	if teller.tv("sociability") < 0.55 or not _willing_to_share(teller, listener):
		return {}
	var records := _shareable({"used": {}}, teller)
	return records[0] if not records.is_empty() else {}


func _ask_for_observation(session: Dictionary, asker, witness) -> void:
	session["used"]["ask_witness"] = true
	_line(session, asker, "What have you seen with your own eyes?")
	var records := _shareable(session, witness)
	if not records.is_empty() and _willing_to_share(witness, asker):
		_share_observation(session, witness, asker, records[0])
	else:
		_line(session, witness, "Nothing firsthand that I’m ready to talk about.")
		_connect(session, asker, witness, 0.005)
		_end_exchange(session)


func _share_observation(session: Dictionary, teller, listener, record: Dictionary) -> void:
	var key := Word.observation_key(record)
	if information.sealed(teller,key):
		_line(session,teller,"I gave my word to keep that private.")
		_end_exchange(session)
		return
	if record.get("offence","") != "":
		information._record(teller,listener,{"key":key,"text":record.line})
	session["used"][key] = true
	session["witness_turn"] = {"record": record.duplicate(), "teller": teller.id}
	if sim.social_threads_enabled:
		threads.note_account(teller, listener, record)
	_line(session, teller, WitnessDialogue.statement(record, teller, listener))
	if sim.mode.watch or listener != sim.mode.player:
		var corroborated: bool = sim.word.recent_observations(listener).any(
			func(r): return Word.observation_key(r) == key)
		_line(session, listener, WitnessDialogue.reaction(record, listener, teller, corroborated))
		_connect(session, teller, listener, 0.007)
		_remember_account(listener, teller, record)


func _remember_account(listener, teller, record: Dictionary) -> void:
	if listener.id == record["who"]:
		return
	var text := "Heard %s say they saw this: %s" % [teller.short_name(), record["line"]]
	if not listener.mind.memories.any(func(memory): return memory["text"] == text):
		listener.mind.remember(text, 0.55, ["hearsay"], [], [teller.id, record["who"]], 0.0)


func _respond_to_observation(session: Dictionary, speaker, other, reply: String) -> void:
	var turn: Dictionary = session["witness_turn"]
	var record: Dictionary = turn["record"]
	var teller = speaker if speaker.id == turn["teller"] else other
	var label: Array = WitnessDialogue.replies(record, speaker, teller.id, _subject(record)).filter(
		func(choice): return choice[0] == "witness_reply:" + reply)
	_line(session, speaker, label[0][1])
	if reply == "details":
		_line(session, teller, WitnessDialogue.details(record, sim))
		if speaker == teller:
			_line(session, other, "That helps place it. Thank you.")
	elif reply == "care":
		_line(session, other, "I’m glad you heard me out." if other == teller else "I’ll give it some thought.")
	else:
		_line(session, other, "Fair. We each know only what we saw ourselves.")
	if speaker != teller and reply != "reserve":
		_remember_account(speaker, teller, record)
	_connect(session, speaker, other, 0.02 if reply == "care" else 0.005)
	session.erase("witness_turn")
	_end_exchange(session)


func _preferred_topic(a, b) -> String:
	if a.mood < -0.25 or b.mood < -0.25 or a.mind.needs.get("social", 0.0) > 0.65:
		return "check_in"
	if sim.witness_conversations_enabled:
		if b.hunger > 0.65:
			return "meal"
		if b.energy < 0.35:
			return "rest"
	if sim.interest_conversations_enabled and a.tv("sociability") >= 0.70 \
			and a.mind.interests_known_about(b.id).is_empty():
		return "interests"
	if not a.mind.beliefs.is_empty() and a.tv("sociability") > 0.55:
		return "news"
	if a.job != "" and not a.chores_done:
		return "duty"
	if sim.witness_conversations_enabled:
		var topics := ["training", "story", "home", "hall", "faith", "plans"]
		return topics[posmod(hash([a.id, b.id, sim.day()]), topics.size())]
	return "training" if a.tv("diligence") > 0.5 else "story"


func _line(session: Dictionary, speaker, text: String) -> void:
	var line := {"speaker": speaker.id, "text": text}
	if speaker == sim.mode.player and not sim.mode.watch:
		if session.lines.is_empty():
			cooldowns[_pair(speaker,sim.by_id[session.other])] = sim.total_minutes + COOLDOWN
		if session.has("_delivery"):
			Composer.deliver(self,session,speaker,line)
	session.lines.append(line)


func _question(session: Dictionary, speaker, topic: String) -> void:
	session["used"][topic] = true
	_line(session, speaker, INTEREST_QUESTION if topic == "interests" else TOPICS.get(topic, EXTRA_TOPICS.get(topic, "")))


func _ask(session: Dictionary, asker, listener, topic: String) -> void:
	_question(session, asker, topic)
	_line(session, listener, _answer(listener, asker, topic))
	if topic == "check_in":
		session.care_disclosed = listener.rel_to(asker.id).grudge <= 0.25 and sim.outdoors.medicine.needs_care(listener)
	session["pending"] = topic
	var amount := 0.012
	if session.has("_delivery"):
		var tone: int = session._delivery.tone
		if tone == 1 and listener.rel_to(asker.id).grudge <= 0.25:
			amount = 0.018
		elif tone == 2 and listener.tv("pride") > 0.6:
			amount = -0.006
	_connect(session, asker, listener, amount)
	if sim.social_threads_enabled:
		threads.note_answer(asker, listener, topic)


func _answer_invitation(session: Dictionary, player, other, tone: String) -> void:
	var topic: String = session["pending"]
	var answer := _answer(player, other, topic) if tone != "direct" else "I’d rather not get into that."
	_line(session, player, answer)
	if sim.social_threads_enabled and tone != "direct":
		threads.note_answer(other, player, topic)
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
				if sim.witness_conversations_enabled and EXTRA_TOPICS.has(topic):
					reaction = _direct_follow_up(other, topic, reaction)
				elif topic == "news":
					reaction = "Take it for what it is. News travels faster than certainty here."
	_line(session, other, reaction)
	_connect(session, speaker, other, amount)
	_end_exchange(session)


func _end_exchange(session: Dictionary) -> void:
	session["pending"] = ""
	session.erase("care_disclosed")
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
		"home":
			return "I think of it differently the longer I’m here."
		"hall":
			return "A title matters less when there’s work in front of you."
		"faith":
			return "Most days I learn more by showing up than by having an answer."
		"meal":
			return "Whatever’s served, it tastes better when there’s time to sit with someone."
		"plans":
			return "We’ll see what the Season gives us to work with."
		"rest":
			return "I’ll try to find a little time for myself after this."
		"interests":
			return "It’s good to have something to look forward to after work."
		"escort_before":
			return "Thank you. I’ll look for you when I’m back."
		"escort_return":
			return "I’m glad you asked. It’s easier to talk about it now that I’m home."
	if speaker.mood < -0.25:
		return "It helps a little to say it aloud."
	return "Thank you for stopping to ask."


func _direct_follow_up(speaker, topic: String, fallback: String) -> String:
	match topic:
		"home":
			return "I’d return for a visit, if time and the road allowed." if not str(speaker.home).is_empty() \
				else "I don’t have a place in mind to return to."
		"hall":
			return "I’m still finding my place." if speaker.hall == "No hall" else "There’s more I want to learn where I am."
		"faith":
			return "I keep practicing. Sometimes that’s enough for the day." if speaker.tv("piety") >= 0.55 \
				else "I ask someone who’s been here longer and see what they say."
		"meal":
			return "Something warm we could all share. A good pot of rice would do."
		"plans":
			return "Time, mostly. The day fills up quickly here."
		"rest":
			return "My duty still needs doing. I’ll rest after." if speaker.job != "" and not speaker.chores_done \
				else "It probably can. I’ll try to take a moment."
	return fallback


func _connect(session: Dictionary, a, b, amount: float, social_relief := 0.055) -> void:
	for person in [a, b]:
		person.mind.needs["social"] = maxf(0.0, float(person.mind.needs["social"]) - social_relief)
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


func _answer(speaker, listener, topic: String, preview_only := false) -> String:
	var guarded: bool = float(speaker.rel_to(listener.id)["grudge"]) > 0.25
	match topic:
		"interests":
			return _reveal_interests(speaker, listener, preview_only)
		"check_in":
			if guarded:
				return "I’m managing. I’ll leave it at that."
			if float(speaker.wounds.get("sick", 0.0)) > 0.04 or sim.outdoors.medicine.is_sick(speaker):
				return "I’ve been feeling unwell. I could use some rest."
			if sim.outdoors.medicine.needs_care(speaker):
				return "I’m not doing well. I could use the physician’s help."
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
			return "My strongest skill is %s. There’s always more to learn." % strongest
		"news":
			if guarded:
				return "I keep what I hear to myself."
			var news: String = sim.minds.gossip(speaker, listener)
			return news if news != "" else "Nothing I’m ready to pass along."
		"story":
			if guarded:
				return "That’s a story for another day."
			var story: String = sim.minds.share_story(speaker, listener, preview_only)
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
		"home":
			if guarded or str(speaker.home).is_empty():
				return "I don’t talk much about where I came from."
			return _day_line(speaker, topic, ["I grew up in %s. I still think of it when things get quiet.",
				"I’m from %s. Coming to the mountain took some getting used to."]) % speaker.home
		"hall":
			if speaker.hall == "No hall":
				return "I’m a %s. I haven’t joined a hall." % str(speaker.rank).to_lower()
			return _day_line(speaker, topic, ["I serve in %s. Most days there’s plenty to learn.",
				"%s is where I spend most of my time here."]) % speaker.hall
		"faith":
			if speaker.tv("piety") < 0.35:
				return "I follow the practices. I’m still deciding what I believe."
			var place: String = sim.map.room_name("buddha_hall")
			return "I’d like some quiet time in %s." % place
		"meal":
			if speaker.hunger > 0.65:
				return "I’m hungry enough that I’m looking forward to whatever comes next."
			if sim.kitchen.food_for(speaker):
				return "There’s %s at the table. I’m glad we have a hot meal." % sim.kitchen.meal["dish"]
			return "I’ll see what the cook serves at the next gong."
		"plans":
			if not guarded and float(speaker.rel_to(listener.id)["affection"]) >= 0.3:
				var ambition: String = speaker.mind.ambition.get("name", "")
				if not ambition.is_empty():
					return "This Season, what I’m working toward is this: %s." % ambition.trim_suffix(".")
			return "For now I’m keeping my plans close. There’s enough to do today."
		"rest":
			if speaker.energy < 0.35:
				return "I haven’t had enough. I could use a proper rest."
			if speaker.energy > 0.75:
				return "I feel well rested."
			return "I could use a quiet moment."
	return "I’m not sure what to say."


func _day_line(speaker, topic: String, lines: Array) -> String:
	return lines[posmod(hash([speaker.id, sim.day(), topic]), lines.size())]
