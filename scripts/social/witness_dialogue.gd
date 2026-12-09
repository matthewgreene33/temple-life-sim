extends RefCounted
## Word owns the eyewitness records. This code gives them a voice inside a conversation.

const Word = preload("res://scripts/word.gd")
const REPLIES := {
	"teller": {
		"details": ["I can tell you where and when it happened.", "Here’s when and where I saw it."],
		"care": ["%s is why I brought it up. I’d like to know what you make of it.", "I wanted your take on what %s did."],
		"reserve": ["That’s what I saw. I can’t say why it happened.", "I’ll stick to what I actually saw."],
	},
	"listener": {
		"details": ["Where did you see %s do that?", "When did it happen?"],
		"care": ["Thank you for telling me about %s.", "I’ll remember what you saw %s do."],
		"reserve": ["I’ll wait to hear more about %s before I make up my mind.", "I wasn’t there. I’ll keep an open mind."],
	},
}


static func _variant(record: Dictionary, id: int, purpose: String, lines: Array) -> String:
	return lines[posmod(hash([Word.observation_key(record), id, purpose]), lines.size())]


static func statement(record: Dictionary, teller, listener) -> String:
	var deed := str(record["line"]).strip_edges().trim_suffix(".")
	if record["who"] == listener.id:
		return "I saw this myself: %s. I wanted to ask you about it." % deed
	return _variant(record, teller.id, "statement",
		["I saw this myself: %s.", "I was there when this happened: %s.", "Here’s what I saw: %s."]) % deed


static func replies(record: Dictionary, speaker, teller_id: int, subject: String) -> Array:
	var out: Array = []
	var phrasing: Dictionary = REPLIES["teller" if speaker.id == teller_id else "listener"]
	for id in phrasing:
		var variants: Array = phrasing[id]
		if id == "care" and speaker.id != teller_id and not str(record.get("offence", "")).is_empty():
			variants = ["That’s troubling. Thank you for telling me about %s.", "I’m glad you told me what you saw %s do."]
		var line := _variant(record, speaker.id, id, variants)
		out.append(["witness_reply:" + id, line.replace("%s", subject)])
	return out


static func details(record: Dictionary, sim) -> String:
	var time: float = float(record["t"])
	var day := int(time / 1440.0) + 1
	var when: String = "today" if day == sim.day() else "on Day %d" % day
	var where := str(record.get("room", ""))
	var clock: String = sim.fmt_time(fmod(time, 1440.0))
	return "I saw it at about %s %s." % [clock, when] if where.is_empty() \
		else "I saw it in %s at about %s %s." % [where, clock, when]


static func reaction(record: Dictionary, listener, teller, corroborated: bool) -> String:
	if record["who"] == listener.id:
		if listener.tv("honesty") >= 0.60:
			return _variant(record, listener.id, "admit", ["Yes, I did it. You saw for yourself.", "I remember. That was me."])
		return _variant(record, listener.id, "deflect",
			["You saw part of it. That doesn’t tell you why.", "I’d rather not have people talking about me."])
	if corroborated:
		return "I saw that myself too."
	if float(listener.rel_to(teller.id)["grudge"]) > 0.25:
		return "I’d want to hear it from someone else as well."
	if not str(record.get("offence", "")).is_empty():
		if Word.tier_of(record["offence"]) == "grave" or listener.tv("piety") >= 0.65:
			return "That sounds serious. If you’re sure of what you saw, an Elder should hear it from you."
		return "I’ll keep that in mind. One account only tells me so much."
	return _variant(record, listener.id, "ordinary",
		["I hadn’t heard about that. What stood out to you?", "I see. I wonder what they made of it themselves."])
