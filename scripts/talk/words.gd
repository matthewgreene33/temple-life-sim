extends RefCounted
## Turns the meaning of a line into words. The phrase that has gone unsaid the longest is picked,
## so the temple works through all of them before one comes back. Only spoken() moves that on, so
## the preview a player reads is exactly what gets said.

const Learning = preload("res://scripts/kungfu/learning.gd")
const Data = preload("res://scripts/talk/talk_data.gd")
const MindData = preload("res://scripts/mind/mind_data.gd")
const PAST := ["Saw", "Was", "Got", "Lost", "Beat", "Took", "Set", "Put", "Swear", "Went", "Woke", "Found", "Told", "Heard", "Had", "Stood", "Dreamt", "Became", "Fell", "Kept", "Won", "Gave", "Made", "Ate", "Fought", "Cannot", "Caught", "Spent", "Wrote", "Read", "Began", "Ran", "Hid", "Sat", "Slept", "Built", "Left", "Met", "Rubbed", "Tended"]
const VERBS := {"do": "does", "have": "has", "like": "likes", "come": "comes", "want": "wants", "think": "thinks", "believe": "believes", "belong": "belongs",
	"serve": "serves", "need": "needs", "go": "goes", "know": "knows", "hide": "hides", "sleep": "sleeps", "work": "works", "feel": "feels", "love": "loves"}
const TONES := ["polite", "warm", "blunt"]

var sim
var parts: Array = []        # the words of each idea in the line written last
var segs: Array = []         # the same with the joining words, so they add up to the whole line
var _said := {}              # phrase -> when it was last said, counted in lines
var _count := 0
var _before := ""             # what the idea before this one was about, so it can become "they"
var _picked: Array = []      # phrases the line written last would use
var _plain := false          # writing for a menu or the log, not for a mouth
var _speaking := 0           # above 0 while a line is being written, not a drop-down label or a record
var _patterns: Array = []    # [text before *, text after *, phrases]


func _init(world) -> void:
	sim = world


func _pick(rows: Array, seed_parts: Array) -> String:
	var from := posmod(hash(seed_parts + [sim.day()]), rows.size())
	var best := str(rows[from])
	for i in rows.size():
		var row := str(rows[(from + i) % rows.size()])
		if int(_said.get(row, 0)) < int(_said.get(best, 0)):
			best = row
	_picked.append(best)
	return best


## The line written last was really said.
func spoken() -> void:
	_count += 1
	for row in _picked:
		_said[row] = _count
	_picked.clear()


## Another way to say one of the small fixed phrases (words.json "also"). * stands for a changing part.
func vary(text: String) -> String:
	if _speaking == 0 or text == "":
		return text
	var also: Dictionary = Data.file("words").also
	if also.has(text):
		return _pick([text] + also[text], [text])
	if _patterns.is_empty():
		for k in also:
			if "*" in k:
				_patterns.append([k.get_slice("*", 0), k.get_slice("*", 1), [k] + also[k]])
	for p in _patterns:
		if text.length() > p[0].length() + p[1].length() and text.begins_with(p[0]) and text.ends_with(p[1]):
			var middle := text.substr(p[0].length(), text.length() - p[0].length() - p[1].length())
			return _pick(p[2], [text]).replace("*", middle)
	return text


static func cap(t: String) -> String:
	return t.left(1).to_upper() + t.substr(1)


## A person's name as this speaker would say it to this listener.
func name(id: int, sp, li) -> String:
	if sp != null and id == sp.id:
		return "me"
	if li != null and id == li.id:
		return "you"
	var who = sim.by_id.get(id)
	if who == null:
		return "somebody"
	var nick: String = sim.conversations.opinions.nick_of(sp, id) if _speaking > 0 and sp != null else ""
	return who.short_name() + (" " + nick if nick != "" and _count % 3 != 0 else "")


func _subject(id: int, sp, li, stand_in: String) -> String:
	if stand_in != "":
		return stand_in
	return "I" if sp != null and id == sp.id else name(id, sp, li)


func _is(subject: String) -> String:
	return {"I": "I am", "you": "you are"}.get(subject, subject + " is")


func topic_name(what) -> String:
	return str(MindData.personality()["topics"].get(what, what))


func place(id: String) -> String:
	var n: String = sim.map.room_name(id)
	return n if n.begins_with("the ") else "the " + n.trim_prefix("The ")


## "I do not know where Lin Tao was last night. Ask Li Kai, they sleep in the same room."
func _about_on(c: Dictionary, row: Dictionary, sp, li) -> String:
	var on: Dictionary = c.on
	var id: int = int(on.get("who", -1))
	var who := name(id, sp, li) if id >= 0 else "that"
	if li != null and id == li.id:
		who = "you"
	var rows: Array = row.about.get(on.get("ask", ""), row.about[""])
	var text: String = str(rows[0]) if _speaking == 0 else _pick(rows, [sp.id if sp != null else 0, id, on.get("ask", "")])
	text = cap(text.replace("{who}", who).replace("{is}", "are" if who == "you" else "is"))
	if c.has("lead"):
		text += ". Ask %s, they %s" % [name(int(c.lead.who), sp, li), {"room": "sleep in the same room", "job": "work together"}[c.lead.by]]
	return text


## One statement as a clause with no full stop: "Pang stole from you last night".
func clause(c: Dictionary, sp, li, stand_in := "") -> String:
	if c.p == "stock":
		var row := Data.row("stock", c.what)
		if c.has("on"):
			return _about_on(c, row, sp, li)
		if _speaking == 0:
			return str(row.words).trim_suffix(".")
		return _pick([row.words] + row.get("also", []), [sp.id if sp != null else 0, li.id if li != null else 0, c.what]).trim_suffix(".")
	if c.p == "answer":
		return "it is " + str(c.what)
	if c.p == "clue":
		return "one more clue: " + str(sim.conversations.play.row("clues", c.what).words)
	var who := _subject(int(c.who), sp, li, stand_in)
	var neg: bool = c.get("not", false)
	var s := ""
	match c.p:
		"fact":
			s = (str(Data.file("words").plain.get(str(c.text), c.text)) if _plain else vary(str(c.text))).replace("{whom}", "me" if who == "I" else who).replace("{who}", who).replace("{is}", {"I": "am", "you": "are"}.get(who, "is")).trim_suffix(".")
			if neg:
				s = "it is not so that " + s
		"did":
			s = "%s %s" % [who, _deed_words(c, sp, li, neg)]
			if str(c.what).begins_with("act:"):
				s = _act_words_for(c, sp, li, who, neg)
		"at":
			s = _is(who) + (" not" if neg else "") + " at " + place(str(c.what))
		"has":
			s = "%s %s the %s" % [who, "do not have" if neg else "have", c.what]
		"likes":
			s = "%s %s %s" % [who, "do not like" if neg else "like", topic_name(c.what) if c.what is String else name(int(c.what), sp, li)]
		"feels":
			s = _is(who) + (" not " if neg else " ") + str(Data.row("feelings", c.what).label)
		"is":
			s = _is(who) + (" not " if neg else " ") + _quality(c.what)
		"wants":
			var person = sim.by_id.get(int(c.who))
			var dream: String = person.mind.ambition.get("name", "something big") if person != null else "something big"
			s = "%s %s: %s" % [who, "do not want this" if neg else "want one thing this Season", (dream.left(1).to_lower() + dream.substr(1)).trim_suffix(".")]
		"loves":
			s = ("%s have no feelings for %s" if neg else "%s have a crush on %s") % [who, name(int(c.get("to", -1)), sp, li)]
		"will":
			s = "%s %s %s" % [who, "will not" if neg else "will", c.what]
	if c.has("where") and c.p != "at":
		s += " at " + place(c.where)
	if c.has("when") and c.when not in ["", "now"]:
		s += " " + str(Data.row("when", c.when).words)
	var src: String = c.get("src", "")
	if src == "saw" and c.p != "stock":
		s = "I saw it with my own eyes: " + s
	elif src.begins_with("think"):
		s = "I think " + s
	elif src.begins_with("told:"):
		var from := cap(name(int(src.get_slice(":", 1)), sp, li))
		var seen: String = {"saw": " that they saw it:", "told": " what somebody told them:"}.get(c.get("via", ""), " that")
		s = "%s told me%s %s" % [from, seen, _about_teller(s, from)]
	return s


## "Song Hua told me that they want one thing", not "that Song Hua wants one thing".
static func _about_teller(s: String, from: String) -> String:
	if from in ["", "you", "You", "me", "I"]:
		return s
	s = s.replace(from + "’s", "their").replace(from + "'s", "their")
	if not s.begins_with(from + " "):
		return s
	var rest := s.trim_prefix(from + " ")
	var verb := rest.get_slice(" ", 0)
	var plain: String = {"is": "are", "was": "were", "has": "have", "does": "do", "likes": "like", "loves": "love", "feels": "feel", "wants": "want", "will": "will"}.get(verb, verb)
	return "they " + plain + rest.substr(verb.length())


## The same statement for a menu or the log: ordinary English, no jokes. What people say keeps its own voice.
func plain_clause(c: Dictionary, sp, li) -> String:
	_plain = true
	var s := clause(c, sp, li)
	_plain = false
	var id: int = int(c.on.get("who", -1)) if c.has("on") else int(c.get("who", -1))
	return plain(s, cap(_subject(id, sp, li, ""))) if id >= 0 else s


func menu_claim(c: Dictionary, sp) -> String:
	return cap(plain_clause(_flat(c), sp, null))   # with nobody as "you", everybody goes by name


## Temple talk drops its verb endings ("Li Kai like the stars"). Menus and the log do not.
static func plain(text: String, who: String) -> String:
	if who in ["I", "You", "", "Me"]:
		return text
	text += " "
	for verb in VERBS:
		for between in ["", "still ", "always "]:
			text = text.replace("%s %s%s " % [who, between, verb], "%s %s%s " % [who, between, VERBS[verb]])
	return text.strip_edges()


func _quality(id: String) -> String:
	var q := Data.row("qualities", id)
	return q.label if _plain else q.get("said", q.label)


func _deed_words(c: Dictionary, sp, li, neg: bool) -> String:
	var d := Data.row("bad", c.what)
	if d.is_empty():
		d = Data.row("good", c.what)
		if not neg and d.has("mine") and sp != null and c.who == sp.id:
			return d.mine
	if d.is_empty():
		return "did something"
	if neg:
		return "did not " + d.negated + ("" if int(c.get("to", -1)) < 0 or not d.has("to") else ", not from %s, not from anybody" % name(c.to, sp, li) if c.what == "theft" else "")
	if int(c.get("to", -1)) >= 0 and d.has("to"):
		return str(d.to).replace("{to}", name(int(c.to), sp, li))
	return d.said


func _act_words_for(c: Dictionary, sp, li, who: String, neg: bool) -> String:
	var a: Dictionary = MindData.action(str(c.what).trim_prefix("act:"))
	var t: String = a.get("rumour", {}).get("text", "{who} did something strange")
	t = t.replace("{who}", who).replace("{partner}", name(int(c.get("to", -1)), sp, li))
	return ("it is not true that " + t if neg else t).trim_suffix(".")


## What somebody would do, as a bare verb phrase: "give me one coin".
func action(a: Dictionary, doer, asker, sp, li) -> String:
	var me: String = name(asker.id, sp, li) if asker != null else "me"
	var who: String = name(int(a.get("who", -1)), sp, li) if int(a.get("who", -1)) >= 0 else "somebody"
	match a.a:
		"quiet":
			if str(a.get("key", "")) == "":
				return "keep this between us"
			var c := _known_by_key(a.key, doer)
			return "keep quiet: " + clause(_flat(c), sp, li) if not c.is_empty() else "keep quiet about what you know"
		"coin": return "give %s %s" % [me, "one coin" if int(a.get("n", 1)) == 1 else "%d coins" % int(a.n)]
		"favor": return "owe %s one favour" % me
		"hand": return "hand %s the %s" % [me, a.name]
		"dust": return "dust %s for %s" % [place(a.room), me]
		"guard": return "stay close and guard %s for ten minutes" % me
		"distract": return "keep %s talking for a while" % who
		"fetch": return "bring %s the %s that is lying there" % [me, a.name]
		"secret": return "tell nobody that we are meeting"
		"meet": return "meet %s at %s %s" % [me, "the " + sim.conversations.threads.place_name(a.place), when(a.at)]
		"train": return "train with %s in the yard %s" % [me, when(a.at)]
		"together": return "%s by the well %s" % [cap_low(sim.conversations.threads.activity_text(asker if asker != null else doer, a.topic)), when(a.at)]
		"dinner": return "eat with %s at the evening meal" % me
		"carry": return "tell %s this: “%s”" % [who, idea(a.msg, asker, sim.by_id.get(int(a.who)), 0, asker) if a.has("msg") else "…"]
		"putback": return "put the %s back where it belong" % a.get("name", "thing")
		"report": return "tell an Elder about %s" % who
		"tell": return "tell %s what is known about %s" % [me, who]
		"stop": return "stop " + str(Data.row("stops", a.what).words)
		"avoid": return "stay away from %s" % who
		"careful": return "be careful"
		"hide": return "hide until it is quiet"
		"peace": return "make peace with %s" % who
		"sorry": return "say sorry to %s" % who
		"back": return "stand on %s side" % ("my" if me == "me" else ("your" if me == "you" else me + "’s"))
		"rest": return "go and rest"
		"physician": return "tell the physician about %s" % who
		"form":
			var form: Dictionary = Learning.find(sim, doer, str(a.get("id", ""))) if doer != null and str(a.get("id", "")) != "" else {}
			return "teach %s %s" % [me, form.name if not form.is_empty() else "one of the techniques"]
		"spar": return "spar with %s" % me
		"swear": return "swear it before Heaven"
		"stay": return "stay a little longer"
		"think": return "think about it one more time"
		"bring": return "let %s come too" % who
		"favour": return a.f.short.trim_suffix(".")
	return "do something"


static func cap_low(t: String) -> String:
	if t.begins_with("I ") or t.begins_with("I’"):
		return t
	return t.left(1).to_lower() + t.substr(1)


func when(at) -> String:
	var days: int = int(float(at) / 1440.0) + 1 - sim.day()
	if days in [0, 1]:
		return "%s at %s" % ["today" if days == 0 else "tomorrow", sim.fmt_time(fmod(float(at), 1440.0))]
	return "on " + sim.conversations.threads.time_label(float(at))


func _flat(c: Dictionary) -> Dictionary:
	var out := c.duplicate()
	out.erase("src")
	return out


func _known_by_key(key: String, p) -> Dictionary:
	if p == null:
		return {}
	for c in sim.conversations.facts.known(p):
		if str(c.get("key", "")) == key:
			return c
	if key.begins_with("incident:"):
		var inc: Dictionary = sim.word.incident_by_id(int(key.get_slice(":", 1)))
		if not inc.is_empty():
			var c := {"p": "did", "who": inc.culprit, "what": inc.offence, "key": key}
			if inc.victim >= 0:
				c.to = inc.victim
			return c
	return {}


## The thing praise, thanks, apologies and blame are about, as a full sentence.
func reason_for(f: Dictionary, sp, li, intent: String) -> String:
	match f.f:
		"claim":
			return cap(clause(_flat(f.claim), sp, li)) + "." + (" " + vary("It was well done.") if intent == "praise" else "")
		"quality":
			var q := Data.row("qualities", f.what)
			return "They are %s." % _quality(q.id) if intent == "introduce" else vary("You are %s." % _quality(q.id))
		"memory":
			return vary(str(f.words))
		"telling": return vary("It is good that you told me.")
		"kind_words": return vary("Your words are warm like fresh bun.")
		"nothing":
			return vary({"thank": "You did not have to.", "apologize": "For everything. Also for the weather.", "praise": "You are most excellent.", "forgive": "What happened, happened."}.get(intent, "You know what I mean."))
	return ""


func topic(t: Dictionary, sp, li) -> String:
	if t.on == "suppose":
		return "What would you do if %s?" % sim.conversations.small.suppose_words(t, sp, li, "you")
	if sim.conversations.small.is_open_talk(t):
		return sim.conversations.small.ask_words(t, sp, li, _before == sim.conversations.small.key(sim.conversations.small.topic_subject(t)))
	var f := Data.row("facets", t.ask)
	var id: int = int(t.get("who", -1))
	if t.on == "person":
		if li != null and id == li.id:
			return vary(f.you)
		if sp != null and id == sp.id:
			return "What do people say about me?" if t.ask == "seen" else str(f.words).replace("{who}’s", "my").replace("{who}'s", "my").replace("{who}", "I")
		return str(f.words).replace("{who}", name(id, sp, li))
	var what := str(t.get("what", ""))
	match t.on:
		"idea": what = topic_name(what)
		"place": what = place(what).trim_prefix("the ")
	return vary(str(f.words)).replace("{what}", what)


## One idea as finished words. n varies the choice of phrase; on_behalf writes it as its owner would.
func idea(d: Dictionary, sp, li, tone := 0, owner = null) -> String:
	_speaking += 1
	var text := _idea(d, sp, li, tone, owner)
	_speaking -= 1
	return text


func _idea(d: Dictionary, sp, li, tone: int, owner) -> String:
	var it: Dictionary = Data.file("words").lines[d.i]
	var rows: Array = it.get(TONES[tone], [])
	if d.i == "story":
		# Nobody passes off an invention, or somebody else's story, as something that happened to them.
		rows = it.made if d.memory.get("made", false) and not d.has("heard") else (it.heard if d.has("heard") or not d.memory.has("text") else it[""])
	elif d.i in ["greet"]:
		rows = it[d.get("warmth", "plain")]
	elif d.i == "reject":
		rows = it[d.get("how_gently", "plain")]
	elif d.i == "plot":
		rows = it["" if Data.row("plans", d.plan.id).get("bad", false) else "kind"]
	elif d.i == "refuse" and d.get("reason", "") == "private":
		rows = it["private"]
	elif d.i == "goodbye" and d.has("meet_again"):
		rows = it.meet
	elif d.i in ["chat", "would"]:
		# Nobody makes a speech before an answer, or before the second half of a line.
		rows = it[""] if d.has("re") or d.has("join") or d.has("heard") or _count % 2 == 0 else it.open
	elif d.i == "inform":
		var bare: bool = d.claim.p in ["stock", "answer", "clue"]
		if d.get("secret", false):
			rows = it.secret
		elif not bare and int(d.claim.get("who", -1)) != (sp.id if sp != null else -1):
			rows = it.news
		else:   # an answer about oneself mostly needs no run-up
			rows = it.own if not bare and _count % 4 == 0 else it[""]
	elif d.i == "ask" and (d.topic.on == "line" or d.has("join") or _count % 2 == 0):
		rows = ["{topic}"]
	elif rows.is_empty():
		rows = it.get("", it.values().front())
	elif it.has("") and posmod(hash([sp.id if sp != null else 0, d.i, sim.day()]), 3) == 0:
		rows = it[""]
	var text := _pick(rows, [sp.id if sp != null else 0, li.id if li != null else 0, d.i, JSON.stringify(d.get("claim", d.get("act", d.get("for", ""))))])   # as text, 3 and 3.0 are one person
	text = _fill(text, d, sp, li)
	if d.i == "request" and d.act.a == "favour" and str(d.act.f.get("ask", "")) != "":
		text = str(d.act.f.ask)   # somebody asking the player a favour says it in their own way
	if d.i in ["accept", "refuse"]:
		if d.has("warmth") and tone == 0:
			text = {"warm": "With my whole heart, " + cap_low(text), "cold": "Hmph. " + text}.get(d.warmth, text)
		if d.has("condition"):
			text += " But only if you %s." % action(d.condition, li, sp, sp, li)
		if d.has("reason") and not (d.i == "refuse" and d.reason == "private"):   # that one is the whole answer
			text += " " + cap(vary(Data.row("reasons", d.reason).words)) + "."
	elif d.has("reason") and d.i != "justify":
		text += " " + cap(vary(Data.row("reasons", d.reason).words)) + "."
	if d.has("when") and d.i != "invite":
		text = text.trim_suffix(".") + ", " + str(Data.row("deadlines", str(d.when)).words) + "."
	if d.has("harm") and d.i in ["interrogate", "boundary"]:
		text += " If not, %s." % _harm(d.harm, sp, li)
	if d.has("penalty") and d.i == "order":
		text += " If not, %s." % Data.row("penalties", d.penalty).words
	if d.has("give") and d.i == "request":
		text += " " + vary("I will %s." % action(d.give, sp, li, sp, li))
	if d.has("get") and d.i == "teach":
		text += " In return, %s." % action(d["get"], li, sp, sp, li)
	if d.has("show"):
		text += " Watch me one time."
	if d.has("cost"):
		text += " Even asking make me smaller."
	if d.has("do"):
		text += " %s." % cap(action(d.do, li, sp, sp, li))
	if d.has("choice"):
		text += " Maybe I should %s." % action(d.choice, sp, li, sp, li)
	if d.has("tried"):
		text += " I already tried to %s." % action(d.tried, sp, li, sp, li)
	if d.has("proof"):
		text += " " + _proof(d.proof, sp, li)
	if d.has("witness"):
		text += " %s is my witness." % cap(name(int(d.witness), sp, li))
	if d.has("for") and d.i == "introduce":
		text += " " + reason_for(d.for, sp, sim.by_id.get(int(d.person)), "introduce")
	if d.has("heard") and d.i == "story":
		text = vary("* told me this one.".replace("*", cap(name(int(d.heard), sp, li)))) + " " + text
	if d.get("secret", false):
		text += " " + vary("Keep this between us.")
	if d.has("behalf") and int(d.behalf) != (owner.id if owner != null else -1):
		text = "%s ask me to say this. %s" % [cap(name(int(d.behalf), sp, li)), text]
	return text


func _proof(p: Dictionary, sp, li) -> String:
	match p.k:
		"saw": return "My own eyes are the proof."
		"told": return "Ask %s, they told me." % name(int(p.who), sp, li)
		"item": return "Look, here is the %s." % p.name
	return ""


func _harm(h: Dictionary, sp, li) -> String:
	if h.h == "claim":
		return "everybody will know that " + clause(_flat(h.claim), sp, li)
	return Data.row("harms", h.h).words


func _fill(text: String, d: Dictionary, sp, li) -> String:
	var subs := {}
	for token in _tokens(text):
		var key: String = token.get_slice(".", 0)
		var v := _piece(key, d, sp, li)
		subs["{" + token + "}"] = cap(v) if token.ends_with(".cap") else v
	for k in subs:
		text = text.replace(k, subs[k])
	for end in [".", "?", "!", "…", ".”", "?”", "!”"]:
		text = text.replace(end + ".", end)
	text = text.replace("?”?", "?”").replace(".”?", ".”")
	for own in [["me's ", "my "], ["you's ", "your "], ["me’s ", "my "], ["you’s ", "your "]]:
		text = text.replace(own[0], own[1])
	return cap(text)


func _tokens(text: String) -> Array:
	var out := []
	for part in text.split("{").slice(1):
		out.append(part.get_slice("}", 0))
	return out


func _piece(key: String, d: Dictionary, sp, li) -> String:
	match key:
		"you":
			return li.short_name() if li != null else "friend"
		"claim", "mine", "mydeed":
			if key == "claim" and d.get("too", false):
				return clause(d.claim, sp, li) + (" either" if d.claim.get("not", false) else " too")
			return clause(d[key], sp, li) if d.has(key) else "…"
		"danger":
			if d.danger.has("p"):
				return clause(d.danger, sp, li)
			var row := Data.row("dangers", d.danger.d)
			return "%s mean to hurt you" % name(int(d.danger.who), sp, li) if d.danger.d == "person" else str(row.words)
		"deny":
			return denial(d.claim, sp, li)
		"topic":
			return topic(d.topic, sp, li)
		"problem", "trouble":
			return trouble(d[key], sp, li, key == "problem")
		"act":
			return action(d.act, li, sp, sp, li)
		"give":
			return action(d.give, sp, li, sp, li)
		"get":
			return action(d["get"], li, sp, sp, li)
		"outing":
			return action(d.outing, li, sp, sp, li)
		"harm":
			return _harm(d.harm, sp, li)
		"for", "wrong":
			return reason_for(d[key], sp, li, d.i)
		"flaw":
			return vary(Data.file("words").flaws.get(d.flaw, "You are you."))
		"person":
			return name(int(d.person), sp, li)
		"skill": return Data.row("skills", d.skill).words
		"swear_on": return Data.row("swears", d.swear_on).words
		"name": return str(Data.row("names", d.name).label).to_lower()
		"stop": return Data.row("stops", d.stop).words
		"contest": return Data.row("contests", d.contest).words
		"stakes": return Data.row("stakes", d.get("stakes", "none")).words
		"admire": return Data.row("looks", d.admire).words
		"how": return Data.row("plainly", d.how).words
		"feeling": return Data.row("feelings", d.feeling).label
		"about":
			return _about(d.about, sp, li) if d.has("about") else ""
		"about_say":
			var a: Dictionary = d.about
			match a.k:
				"person": return vary("%s is too much for one mountain." % cap(name(int(a.who), sp, li)))
				"claim": return cap(clause(_flat(a.claim), sp, li)) + ", and nobody say anything."
			return vary({"work": "The chores have children, and the children also need sweeping.", "food": "The soup is warm water with a memory.", "rest": "I sleep three hours, and one of them is standing."}.get(a.get("what", ""), "All of it."))
		"meet_again":
			return "I see you at the evening meal." if d.meet_again == "meal" else "I see you tomorrow."
		"reason": return vary(Data.row("reasons", d.reason).words)
		"joke":
			var jokes: Dictionary = Data.file("words").jokes
			var t: Dictionary = d.target
			var kind: String = t.k
			if t.k == "person":
				kind = "you" if int(t.who) == li.id else ("me" if int(t.who) == sp.id else "who")
			return _pick(jokes[kind], [sp.id, kind]).replace("{name}", sim.by_id[int(t.who)].short_name() if t.has("who") else "").replace("{what}", topic_name(t.get("what", "")))
		"memory":
			var play = sim.conversations.play
			return (told(str(d.memory.text)) if d.memory.has("text") else play.tale(d.memory, sp, li)) + play.extra(d, sp, li)
		"nick", "nick_low":
			var called: String = "%s %s" % [{"me": "I am", "you": "you are"}.get(name(int(d.person), sp, li), sim.by_id[int(d.person)].short_name() + " is"), d.nick]
			return cap(called) if key == "nick" else called
		"think": return cap(sim.conversations.small.quoted(d.subject, d.think, d.get("heard"), sp, li, _before == sim.conversations.small.key(d.subject)))
		"would": return cap(sim.conversations.small.would_words(d, sp, li))
		"riddle": return sim.conversations.play.riddle_words(d.riddle)
		"wager": return Data.row("wagers", d.wager).words
		"cause", "plan", "motion":
			var list: String = {"cause": "causes", "plan": "plans", "motion": "motions"}[key]
			return str(Data.row(list, d[key].id).words).replace("{who}", name(int(d[key].get("who", -1)), sp, li))
		"who_does":
			return " " + str(Data.row("plans", d.plan.id).get(d.who_does, "")) if d.has("who_does") else ""
		"meet_at": return " Meet me at the well, %s." % sim.conversations.threads.time_label(float(d.meet_at)) if d.has("meet_at") else ""
		"verdict": return Data.row("verdicts", d.verdict).words
		"penalty": return " %s." % cap(Data.row("penalties", d.penalty).words) if d.has("penalty") else ""
		"gesture":
			return vary(str(Data.row("gestures", d.gesture).words)) + (", the %s" % d.item.name if d.has("item") else "")
	return ""


func denial(c: Dictionary, sp, li) -> String:
	if c.p == "stock":
		return cap(clause(c, sp, li)) + "."
	var turned := _flat(c)
	turned["not"] = not c.get("not", false)
	for part in ["where", "when"]:
		turned.erase(part)
	return cap(clause(turned, sp, li)) + "."


func trouble(t: Dictionary, sp, li, mine: bool) -> String:
	match t.k:
		"feeling":
			return ("I am " if mine else "You are ") + str(Data.row("feelings", t.what).label)
		"claim":
			return clause(_flat(t.claim), sp, li)
		"person":
			return "%s and %s are like cat and wet bath" % [name(int(t.who), sp, li), "I" if mine else "you"]
	return vary({"work": "There is too much work", "exam": "The examination is coming", "road": "The escort leave soon and the road is long", "health": "The body is not well", "love": "The heart is making trouble", "debt": "There is a debt", "crime": "I did something, and I cannot carry it"}.get(t.get("what", ""), "Life is heavy"))


func _about(a: Dictionary, sp, li) -> String:
	match a.k:
		"person":
			return ", because of %s" % name(int(a.who), sp, li)
		"claim":
			return ", because " + clause(_flat(a.claim), sp, li)
		"topic":
			return ", because of %s" % topic_name(a.what)
		"escort":
			return " about the road. " + str(a.text)
	return {"work": " from all this work", "food": " when I think of the food", "rest": " and I did not sleep"}.get(a.get("what", ""), "")


## A memory or an old story the way its owner would tell it, not the way a diary keeps it.
func told(text: String) -> String:
	var tale := str(Data.file("words").tales.get(text, ""))
	if tale != "":
		return tale
	text = text.trim_prefix("Family lore: ")
	if text.begins_with("Carries "):
		return "I carry %s. It is a famous blade, and nobody agree how I got it." % text.trim_prefix("Carries ").get_slice(", a legendary", 0)
	var first := text.get_slice(" ", 0)
	if first.ends_with("ed") or first in PAST:
		return "I " + cap_low(text)
	return text


## The whole line: up to three ideas and the words that join them.
## going is what the talk was about a moment ago, so "the fire in the Kitchen" can be "it" the second time.
func line(l: Dictionary, sp, li, going := "") -> String:
	var joins: Dictionary = Data.file("words").join
	segs = []
	var before := ""
	_picked.clear()
	parts = []
	_before = going
	var last := {}
	for d in l.ideas:
		var words := idea(d, sp, li, int(l.get("tone", 0)))
		if d.i == "ask" and last.get("i", "") == "chat" and _same_question(d.topic, last):
			words = "You?"
		last = d
		var subj = sim.conversations.small.subject_of(d) if d.i in ["chat", "ask", "inform"] else null
		_before = sim.conversations.small.key(subj) if subj != null else ""
		parts.append(words)
		var join: String = d.get("join", "")
		if before in ["greet", "gesture"]:
			join = "greet"
		before = d.i
		if segs.is_empty():
			segs.append(words)
		elif join == "greet":
			segs.append(" " + words)
		elif join == "if":
			segs[-1] = segs[-1].trim_suffix(".")
			segs.append(joins["if"] + cap_low(words))
		else:
			segs.append(joins.get(join, " ") + (words if words.begins_with("I ") or words.begins_with("I’") or join == "else" else cap_low(words) if not _starts_with_name(words) else words))
	_before = ""
	return "".join(PackedStringArray(segs))


## "Frogs are wet. And you?" is enough when the question is the one just answered.
func _same_question(t: Dictionary, said: Dictionary) -> bool:
	var small = sim.conversations.small
	return small.is_open_talk(t) and small.key(small.topic_subject(t)) == small.key(said.subject) and t.ask == said.think.k and t.get("with", said.think.get("v")) == said.think.get("v")


func _starts_with_name(t: String) -> bool:
	return t.begins_with("I'") or sim.cast.any(func(d): return t.begins_with(d.short_name())) or t.begins_with("(")


## Their tic, now and then, so everyone sounds like themselves (npc-minds.md, voice).
func voiced(sp, text: String, n: int) -> String:
	if text.begins_with("(") or text == "...":
		return text
	var tics: Array = sp.mind.voice.get("tics", [])
	if not tics.is_empty() and posmod(hash([sp.id, n, text]), 8) == 0:
		return text + " " + str(tics[posmod(hash([n, sp.id]), tics.size())])
	return text
