extends RefCounted
## The panel journals only compose:* commands. Keep the older action IDs as
## the resolution API for autonomous turns, existing saves and replay.
const Requests = preload("res://scripts/social/requests.gd")
const SUBJECTS := {"check_in":"How they’re feeling", "duty":"Their work", "training":"Training",
	"news":"Temple news", "story":"A memory", "relationship":"Our relationship", "home":"Their home",
	"hall":"Their role", "faith":"Their faith", "meal":"Food", "plans":"Season plans",
	"rest":"Rest", "interests":"Their interests", "ask_witness":"What they witnessed"}
const GROUPS := {"questions":"Ask a question", "interests":"Discuss an interest",
	"follow":"Follow up", "accuse":"Accuse them", "witness":"Share an observation"}
const INFO := {"buy":"Buy information", "owe":"Buy information", "coin":"Trade information",
	"favor":"Trade information", "swap":"Trade information", "demand":"Threaten exposure",
	"silence":"Buy silence", "deny":"[LIE] Deny an incident", "break":"Break paid silence"}
const PROMPTS := {"favor":"What favor?", "place":"Where?", "time":"When?", "target":"Who?",
	"message":"Which message?", "appointment":"When should they meet?", "deadline":"How soon?",
	"terms":"What will you offer?", "tone":"Choose a tone", "volume":"Choose a volume",
	"preview":"Review your reply", "speech":"Build your line", "info":"What will you do with the information?",
	"claim":"Choose an account", "price":"Choose the terms", "group":"Choose a subject"}
const FIELDS := ["compose", "speech", "draft", "catalog", "offer", "witness_menu"]

static func prompt(c) -> String:
	var s: Dictionary = c.active
	var d: Dictionary = s.get("compose", {})
	if d.is_empty():
		var rows: Array = c.choices()
		if rows.is_empty():
			return "Conversation complete"
		return "Choose your intent" if _opening(rows) else "Choose your response"
	var stage: String = d.stage
	if stage == "speech":
		return d.title + "  ›  " + c.claims.PROMPTS.get(c.claims.next_slot(s.speech), PROMPTS.speech)
	if stage == "request":
		stage = s.draft.stage
	var tag: String = d.get("mark","")
	if s.get("draft",{}).get("kind","") == "lie":
		tag = "[LIE] "
	if stage == "info" and s.catalog.is_empty():
		return "No information deals are available with this person."
	return tag + d.title.trim_prefix(tag) + "  ›  " + PROMPTS[stage]

static func _opening(rows: Array) -> bool:
	return rows.any(func(row): return row[0] in SUBJECTS or row[0] == "ask:favor" or row[0] == "witness_menu")

static func _group(id: String) -> String:
	if id in SUBJECTS:
		return "questions"
	if id.begins_with("interest:"):
		return "interests"
	if id.begins_with("thread:") or id == "betray":
		return "follow"
	return ""

static func _accused(c, r: Dictionary) -> bool:
	return r.who == c.partner().id and r.get("offence","") != ""

static func _menu(c, rows: Array) -> Array:
	# A replay from the previous panel can end halfway through a request.
	# Never route its raw confirm/cancel buttons through the draft builder.
	if c.active.has("speech") or c.active.has("draft") or c.active.has("catalog") or c.active.has("witness_menu"):
		return [["resume","Continue drafting"],["discard","Discard draft"]]
	if not _opening(rows):
		var reply := []
		for row in rows:
			var label: String = row[1]
			if c.active.pending != "" and (c.active.opener == c.sim.mode.player.id or c.active.exchanges > 0):
				label = {"warm":"Offer support","listen":"Acknowledge their answer","direct":"Press further"}.get(row[0],label)
			if row[0].begins_with("witness_reply:"):
				label = {"details":"Discuss the details","care":"Show concern","reserve":"Reserve judgment"}.get(row[0].get_slice(":",1),label)
			reply.append([row[0],label])
		return reply
	var out := []
	var groups := {}
	for row in rows:
		var key := _group(row[0])
		if row[0] == "witness_menu":
			for r in c._shareable(c.active,c.sim.mode.player):
				groups["accuse" if _accused(c,r) else "witness"] = true
		elif key != "":
			groups[key] = true
		else:
			out.append(row)
	var first := []
	for key in GROUPS:
		if groups.has(key):
			first.append(["group:" + key, GROUPS[key]])
	return first + out

static func _info(c, d: Dictionary) -> Array:
	var out := []
	var seen := {}
	var catalog: Array = c.active.catalog
	for i in catalog.size():
		var offer: Dictionary = catalog[i]
		var intent: String = INFO[offer.kind]
		var mark: String = c.information.marker(offer)
		if d.stage == "info":
			if not seen.has(intent):
				out.append(["intent:" + offer.kind,intent])
				seen[intent] = true
		elif intent == d.intent:
			var claim: Dictionary = offer.get("claim",offer.get("other",{}))
			var key: String = claim.get("key","")
			if d.stage == "claim" and not seen.has(key):
				var label := "Claim to know a secret without evidence"
				if offer.kind in ["buy","owe"]:
					label = "News about " + c.sim.by_id[claim.about].short_name()
				elif not claim.is_empty():
					label = claim.text
				out.append(["claim:" + str(i),mark + label])
				seen[key] = true
			elif d.stage == "price" and key == d.key:
				out.append(["info:pick:" + str(i),mark + offer.label])
	return out

static func _rows(c, d: Dictionary) -> Array:
	var s: Dictionary = c.active
	match d.get("stage",""):
		"":
			return _menu(c,c.choices())
		"group":
			var rows := []
			for row in c.choices():
				if row[0].begins_with("witness_show:"):
					var r = c._find_observation(s,c.sim.mode.player,row[0].trim_prefix("witness_show:"))
					if _accused(c,r) == (d.group == "accuse"):
						rows.append(row)
				elif _group(row[0]) == d.group:
					rows.append([row[0], SUBJECTS.get(row[0],row[1])])
			return rows
		"speech":
			return c.choices().filter(func(row): return row[0] != "speech:drop")
		"request":
			return c.choices().filter(func(row): return row[0] not in ["ask:cancel","witness_back"])
		"info","claim","price":
			return _info(c,d)
		"tone","volume":
			var rows := []
			var tone: bool = d.stage == "tone"
			for i in 3:
				if not tone and i == 0 and c._distance(c.sim.mode.player,c.partner()) > 1:
					continue
				rows.append([d.stage + ":" + str(i),Requests.TONES[i] if tone else Requests.VOLUMES[i]])
			return rows
		"preview":
			return [["say",d.mark + ("Continue in silence" if d.action == "discipline:listen" else "Say it")]]
	return []

static func choices(c) -> Array:
	var out := []
	for row in _rows(c,c.active.get("compose",{})):
		out.append(["compose:" + row[0],row[1]])
	if c.active.has("compose"):
		out.append(["compose:back","Back"])
		out.append(["compose:cancel","Start over"])
	return out

## UI fields are derived from the same journaled choices the state machine accepts.
## Earlier rows remain editable without inventing a second resolution path.
static func form_fields(c) -> Array:
	var result := []
	for frame in c.active.get("compose_history", []):
		if frame.has("_field"):
			result.append(frame._field)
	var rows := choices(c).filter(func(row): return row[0] not in ["compose:back","compose:cancel","compose:say"])
	if not rows.is_empty():
		result.append({"prompt":prompt(c),"rows":rows,"selected":""})
	return result

static func _save(s: Dictionary, ui_field: Dictionary) -> void:
	var frame := {}
	for field in FIELDS:
		if s.has(field):
			frame[field] = s[field].duplicate(true) if field in ["draft","compose","speech"] else s[field]
	frame["_field"] = ui_field
	s.get_or_add("compose_history",[]).append(frame)

static func _restore(s: Dictionary, reset: bool) -> void:
	var frame: Dictionary = s.compose_history.front() if reset else s.compose_history.pop_back()
	for field in FIELDS:
		s.erase(field)
	var restored := frame.duplicate()
	restored.erase("_field")
	s.merge(restored)
	if reset or s.compose_history.is_empty():
		s.erase("compose_history")

static func _prepare(d: Dictionary, action: String, label: String) -> void:
	if action in SUBJECTS:
		d.title = SUBJECTS[action]
	d.action = action
	d.label = label
	d.mark = ""
	for tag in ["[LIE] ","[BLUFF] ","[HEARSAY] "]:
		if label.begins_with(tag):
			d.mark = tag
	d.tone = 0
	d.volume = 1
	d.stage = "preview" if action == "discipline:listen" else "tone"

static func choose(c, id: String) -> bool:
	var s: Dictionary = c.active
	var selected := choices(c).filter(func(row): return row[0] == id)
	if selected.is_empty():
		return false
	var key := id.trim_prefix("compose:")
	var label: String = selected.front()[1]
	if key in ["back","cancel"]:
		_restore(s,key == "cancel")
		return true
	if key == "discard":
		for field in FIELDS:
			s.erase(field)
		return true
	if key == "say":
		return _commit(c,s.compose)
	_save(s, {"prompt":prompt(c),"rows":choices(c).filter(func(row): return row[0] not in ["compose:back","compose:cancel","compose:say"]),"selected":id})
	var d: Dictionary = s.get_or_add("compose",{"title":label.trim_suffix("…")})
	var value := key.get_slice(":",1)
	match key.get_slice(":",0):
		"resume":
			if s.has("speech"):
				d.stage = "speech"
			elif s.has("draft"):
				d.stage = "request"
				if s.draft.stage in ["preview","volume"]:
					s.draft.stage = "preview"
					_prepare(d,"ask:confirm",c.choices().front()[1])
			elif s.has("offer"):
				_prepare(d,"info:confirm",c.choices().front()[1])
			elif s.has("catalog"):
				d.stage = "info"
			else:
				d.stage = "request"
		"group":
			d.group = value
			d.stage = "group"
			if value in ["witness","accuse"]:
				c.choose("witness_menu")
		"ask":
			c.choose(key)
			d.stage = "request"
			if s.draft.stage == "preview":
				_prepare(d,"ask:confirm",c.choices().front()[1])
		"speak":
			c.choose(key)
			d.stage = "speech"
		"piece":
			c.choose(key)
			d.stage = "speech"
			if c.claims.next_slot(s.speech) == "":
				_prepare(d,"speech:say",c.choices().front()[1])
		"intent":
			d.intent = INFO[value]
			d.title = d.intent
			d.stage = "claim"
		"claim":
			var deal: Dictionary = s.catalog[int(value)]
			d.key = deal.get("claim",deal.get("other",{})).get("key","")
			d.stage = "price"
			if _info(c,d).size() == 1:
				c.choose("info:pick:" + value)
				_prepare(d,"info:confirm",label)
		"info":
			if value in ["menu","pick"]:
				c.choose(key)
				d.stage = "info"
				if value == "pick":
					_prepare(d,"info:confirm",label)
			else:
				_prepare(d,key,label)
		"tone","volume":
			var field := key.get_slice(":",0)
			d[field] = int(value)
			if s.has("draft"):
				s.draft[field] = int(value)
			d.stage = "volume" if field == "tone" else "preview"
		_:
			_prepare(d,key,label)
	return true

static func _commit(c,d: Dictionary) -> bool:
	var s: Dictionary = c.active
	var p = c.sim.mode.player
	var b = c.partner()
	if d.action == "private:yes" and not c.obligations.valid(b,p,s.private_offer):
		return false
	if d.action == "deal:yes" and not c.obligations.valid(p,b,s.counter):
		return false
	if d.action == "practice:yes" and (c.threads._has_plan(p.id,b.id) or not c.threads.open_times(p,b,true).has(s.practice_offer.at)):
		return false
	if not c.choices().any(func(row): return row[0] == d.action):
		return false
	if d.volume == 0 and c._distance(c.sim.mode.player,c.partner()) > 1:
		return false
	s.erase("compose")
	s.erase("compose_history")
	s["_delivery"] = d
	var result: bool = c.choose(d.action)
	s.erase("_delivery")
	return result

const REPLIES := {
	"private:yes":"I’ll keep it between us.", "private:no":"I can’t promise that.",
	"deal:yes":"Agreed.", "deal:no":"I’ll pass.", "practice:yes":"I’ll be there.",
	"practice:no":"I can’t make it.", "favour:accept":"Of course. Leave it to me.",
	"favour:decline":"I'm sorry, I can't today.", "discipline:acknowledge":"I hear you, Elder.",
	"discipline:listen":"(Listens in silence.)", "info:refuse":"No. I won’t pay you.",
	"info:expose":"No. I won’t pay you.", "thread:later_plan":"Could we meet tomorrow instead?",
	"thread:decline_plan":"I’ll pass this time.", "thread:hold_apology":"I heard you. I need a little time before we make another plan.",
	"thread:escort":"How do you feel about the upcoming escort?", "thread:return":"How did things go on the road?",
	"thread:missed":"I’m sorry I left you waiting.", "thread:account":"I told someone about what I saw. I wanted to talk to you about it directly.",
	"thread:own_it":"Yes, that happened. I should have talked to you about it.",
	"thread:context":"You saw part of it. I’d like you to hear my side before you spread it.",
	"thread:deny":"I didn’t do that.", "thread:side":"What happened from where you were standing?",
	"support:promise":"I can tell the physician you need help.",
	"thread:stand_by":"I still stand by what I saw.", "thread:qualify":"I saw part of it. I can’t speak for the rest."
}

static func _words(c,d: Dictionary) -> String:
	var id: String = d.action
	var s: Dictionary = c.active
	var p = c.sim.mode.player
	var b = c.partner()
	if id.begins_with("support:notify:"):
		return c.support_words(id)
	if id.begins_with("memory:"):
		return c.history.words(s.memory,id.trim_prefix("memory:"))
	if id.begins_with("case:"):
		return c.encounters.words(s,id.trim_prefix("case:"))
	if id.begins_with("trade:"):
		return c.information.OFFER_REPLIES[id.trim_prefix("trade:")][1]
	if id.begins_with("private:") and s.has("private_offer") and s.private_offer.kind=="dust":
		return "I’ll dust the %s by %s. Then we’re even." % [c.sim.map.room_name(s.private_offer.room),c.threads.time_label(s.private_offer.until)] if id=="private:yes" else "I can’t today. I’ll still owe you."
	if REPLIES.has(id):
		return REPLIES[id]
	if id in SUBJECTS:
		if id == "ask_witness":
			return "What have you seen with your own eyes?"
		return c.INTEREST_QUESTION if id == "interests" else c.TOPICS.get(id,c.EXTRA_TOPICS.get(id,""))
	if id.begins_with("witness_reply:"):
		return c.choices().filter(func(row): return row[0] == id).front()[1]
	if id.begins_with("news:"):
		return d.label.trim_prefix(d.mark)
	if id.begins_with("interest:"):
		var topic := id.trim_prefix("interest:")
		var shared: bool = c._willing_to_share(b,p) and p.mind.loves(topic) and b.mind.loves(topic)
		return ("I enjoy %s too." if shared else "What do you like about %s?") % p.mind.topic_name(topic)
	if id.begins_with("witness_show:"):
		return c.WitnessDialogue.statement(c._find_observation(s,p,id.trim_prefix("witness_show:")),p,b)
	if id.begins_with("thread:check:"):
		return c.ConversationThreads.CHECK_INS[id.trim_prefix("thread:check:")]
	if id.begins_with("thread:plan:"):
		return "Would you like to %s by the well?" % c.threads.activity_text(p,id.trim_prefix("thread:plan:")).to_lower()
	match id:
		"speech:say": return c.claims.words(s.speech,p,b)
		"ask:confirm": return Requests.sentence(c.threads,s.draft)
		"info:confirm": return s.offer.words
		"info:pay": return "Take the coin. Keep quiet." if s.incoming_demand.price == "coin" else "I’ll owe you a favor. Keep quiet."
		"betray": return c.obligations.leak(p,b,true,true)
		"thread:accept_plan": return "I’ll meet you by the well on %s." % c.threads.time_label(s.plan_offer.at)
		"thread:accept_apology": return c.threads.apologize_for_plan(b,p,true)
		"thread:apologize":
			return "I’m sorry I spread the story before speaking to you." if c.threads.account_about(p,b).get("spread",false) else "I’m sorry for the way I brought it up."
		"listen","warm","direct":
			if s.opener == b.id and s.exchanges == 0:
				return "I’d rather not get into that." if id == "direct" else c._answer(p,b,s.pending,true)
			return c.FOLLOW_UPS[s.pending][c.TONES.find(id)]
	return ""

# Select wording from the same subject for both preview and delivery.
const QUESTIONS := {
	"check_in":["How have you been feeling lately?", "How are you really doing?"],
	"duty":["How’s the work treating you?", "How’s your work going?"],
	"training":["What have you been working on in practice lately?", "What are you training in?"],
	"news":["Heard anything interesting around the temple lately?", "What have you heard?"],
	"story":["Would you tell me a story from your life?", "Tell me something you remember."],
	"relationship":["How do you feel about the two of us?", "Where do we stand?"],
	"home":["What was home like for you growing up?", "Where are you from?"],
	"hall":["What do you do here at the temple?", "What’s your role here?"],
	"faith":["How do you feel about our practices here?", "What do you think of our practices?"],
	"meal":["How are you liking the food here?", "How’s the food?"],
	"plans":["What would you love to accomplish this Season?", "What’s your goal this Season?"],
	"rest":["Have you had a chance to rest lately?", "When did you last rest?"],
	"interests":["What do you enjoy doing in your free time?", "What interests you?"],
	"ask_witness":["Would you tell me what you saw yourself?", "What did you see firsthand?"]
}

static func _style(c,d: Dictionary,words: String) -> String:
	if d.action in ["ask:confirm","discipline:listen"] or d.tone == 0:
		return words
	if QUESTIONS.has(d.action):
		return QUESTIONS[d.action][d.tone - 1]
	if d.tone == 1:
		return c.partner().given_name + ", " + (words if words.begins_with("I") else words.left(1).to_lower() + words.substr(1))
	return ("Tell me straight. " if words.ends_with("?") else "Let me be clear. ") + words

static func preview(c) -> String:
	var s: Dictionary = c.active
	var d: Dictionary = s.get("compose",{})
	if d.is_empty():
		return c.preview()
	if d.stage not in ["tone","volume","preview"]:
		return ""
	if d.action == "discipline:listen":
		return REPLIES[d.action]
	if d.stage == "tone":
		return d.mark + "“" + _words(c,d) + "”"
	var text: String = d.mark + Requests.TONES[d.tone]
	if d.stage == "preview":
		text += " · " + Requests.VOLUMES[d.volume]
	text += " · “" + _style(c,d,_words(c,d)) + "”"
	if d.action == "favour:accept" and s.has("favour"):
		text += "\nFinish by " + c.sim.fmt_time(fmod(float(s.favour.until),1440.0)) + "."
	elif d.action == "info:confirm" and s.offer.kind in ["coin","favor","swap"]:
		text += "\nIf accepted, you’ll add “%s”" % c.information._say(s.offer.claim)
	elif d.action == "info:expose":
		text += "\nTo the Elder · “Elder, I was just threatened for payment.”"
	elif d.action == "witness_reply:details" and s.witness_turn.teller == c.sim.mode.player.id:
		text += "\n“%s”" % c.WitnessDialogue.details(s.witness_turn.record,c.sim)
	elif d.action == "thread:account":
		var r: Dictionary = c.threads.account_about(c.sim.mode.player,c.partner())
		var sealed: bool = c.information.sealed(c.sim.mode.player,c.Word.observation_key(r))
		text += "\n“%s”" % ("I gave my word to keep that private." if sealed else c.WitnessDialogue.statement(r,c.sim.mode.player,c.partner()))
	return text

static func deliver(c,s: Dictionary,speaker,line: Dictionary) -> void:
	var d: Dictionary = s._delivery
	if d.action in ["ask:confirm","discipline:listen"]:
		return
	if not d.has("spoken"):
		line.text = _style(c,d,line.text)
		line.marker = d.mark
		d.spoken = true
	line.volume = Requests.VOLUMES[d.volume]
	Requests.overhear(c,speaker,c.partner(),line.text,d.volume)
