extends RefCounted
## Saying what you think, and asking what others think, about anything at all.
## The pieces are in data/talk/small_talk.json. What people make of it is in opinions.gd.
##
## A subject:   "frogs", {who: id} a person, {own: "mother", who: id} somebody's mother, {place: room}
## A thought:   {k: kind, v: piece, thing: subject, not: true, place, when}
##     is       frogs are honest                {k: is, v: honest}
##     like     frogs remind me of the Prior    {k: like, thing: prior}
##     better   frogs are better than dogs      {k: better, thing: dogs}
##     feel     frogs make me happy             {k: feel, v: happy}
##     does     I think frogs fear the moon     {k: does, v: fear, thing: moon}
##     did      I was chased by frogs           {k: did, v: chased, place: roof, when: winter}
##     want     I want to live with frogs       {k: want, v: live}
##     tell     the roof lay down            {k: tell, v: what}, only about an event (news.gd)
##     who      Tang Wen won the duel        {k: who, thing: {who: 4}}, and witness for who saw it
##     cause    I miss my mother                {k: cause, v: miss, thing: ...}, why somebody feels as they do
## A question:  {on: idea, what: subject, ask: kind, with: piece, thing: subject}. Without a piece it is open.

const Data = preload("res://scripts/talk/talk_data.gd")
const KINDS := ["is", "like", "better", "feel", "does", "did", "want", "cause", "there", "blame", "tell", "who", "witness"]
const LISTS := {"is": "is", "does": "does", "did": "did", "want": "want", "cause": "cause", "there": "there", "tell": "tell"}   # where a kind's pieces are
const NEEDS_THING := ["like", "better", "does", "cause", "blame", "who", "witness"]
const NAMES := ["who", "witness"]   # only people can be named for these
const CAN_NOT := ["is", "like", "better", "feel", "does", "did", "want", "there", "blame", "tell", "who", "witness"]
const LIFE := {"home": "home", "work": "work", "training": "training", "health": "health", "rest": "rest",
	"last_night": "rest", "food": "food", "faith": "faith", "hall": "hall", "wants": "wants", "next": "work", "awake": "rest"}

var sim


func _init(world) -> void:
	sim = world


static func rows(list: String) -> Array:
	return Data.file("small_talk")[list]


static func piece(list: String, id) -> Dictionary:
	return Data.row(list, id, "small_talk")


# ---------------------------------------------------------------- subjects

## What is known about a subject: its name, and the pieces that come to mind first.
static func subject(s) -> Dictionary:
	if s is Dictionary:
		return piece("subjects", s.own) if s.has("own") else {}
	var row := piece("subjects", s)
	if row.is_empty():
		var t := Data.row("things", s, "play")
		if not t.is_empty():
			var name := plural(t.words)
			return {"id": s, "name": name, "group": "thing", "many": name != t.words}
	return row


## "a goat" is goats when all of them are meant. The moon stays the moon.
static func plural(words: String) -> String:
	if words == "a pair of chopsticks":
		return "chopsticks"
	var bare := words.trim_prefix("a ").trim_prefix("an ")
	if bare == words:
		return words
	return bare + ("es" if bare.right(1) in ["o", "s"] or bare.right(2) in ["sh", "ch"] else "s")


## One text for each subject, so books can be kept about it. Saves turn 3 into 3.0, hence the int.
static func key(s) -> String:
	if s is Dictionary and s.has("event"):
		return "event:%d" % int(s.event)
	if s is Dictionary:
		return "own:%s:%d" % [s.own, int(s.who)] if s.has("own") else ("place:%s" % s.place if s.has("place") else "who:%d" % int(s.who))
	return str(s)


static func is_person(s) -> bool:
	return s is Dictionary and s.has("who") and not s.has("own")


static func is_event(s) -> bool:
	return s is Dictionary and s.has("event")


## The pieces that come to mind first, for an event as well as for frogs.
func row_of(s) -> Dictionary:
	if not is_event(s):
		return subject(s)
	var e: Dictionary = sim.conversations.news.event(s)
	if e.is_empty():
		return {}
	var r: Dictionary = piece("events", e.kind).duplicate()
	r.bad = r.bad_is
	return r


static func is_taste(s) -> bool:
	return s is String and piece("subjects", s).get("group", "") == "topic"


static func is_feeling(s) -> bool:
	return s is String and piece("subjects", s).get("group", "") == "feeling"


func exists(s) -> bool:
	if is_person(s):
		return sim.by_id.has(int(s.who))
	if is_event(s):
		return not sim.conversations.news.event(s).is_empty()
	if s is Dictionary and s.has("place"):
		return sim.map.rooms.has(s.place)
	return not subject(s).is_empty()


## The subject of something said, or null when there is nothing to pick up on.
func subject_of(d: Dictionary):
	var c: Dictionary = d.get("claim", {})
	var s = null
	if d.get("i", "") == "chat":
		s = d.get("subject")
	elif d.get("i", "") == "share":
		s = str(d.get("feeling", ""))
	elif d.get("i", "") == "ask":
		s = topic_subject(d.get("topic", {}))
	elif c.get("p", "") == "likes" and c.get("what") is String:
		s = c.what
	elif c.get("p", "") == "wants":
		s = "wants"
	elif c.get("p", "") == "feels":
		s = str(c.get("what", ""))
	elif str(c.get("key", "")).begins_with("me:"):
		s = LIFE.get(str(c.key).get_slice(":", 2), "")
	return s if s != null and exists(s) else null


## What a question about an idea or a person is about, or null when it is another kind of question.
static func topic_subject(t: Dictionary):
	if t.get("on", "") == "idea":
		return t.get("what")
	if t.get("on", "") == "person" and t.get("ask", "") in KINDS:
		return {"who": int(t.who)}
	return null


## Is this a question that a thought answers?
static func is_open_talk(t: Dictionary) -> bool:
	return topic_subject(t) != null and t.get("ask", "") != "love_it"


# ---------------------------------------------------------------- thoughts

## The same thought gets the same text, whether it is said to be so or not to be so.
static func sig(th: Dictionary) -> String:
	return "%s:%s:%s" % [th.get("k", ""), th.get("v", ""), key(th.thing) if th.get("thing") != null else ""]


## 1 when a thought speaks well of its subject, -1 when it speaks badly, 0 for neither.
static func valence(th: Dictionary) -> int:
	var v := 0
	match str(th.get("k", "")):
		"is", "did", "want": v = int(piece(th.k, th.get("v")).get("good", 0))
		"better": v = 1
		"feel": v = 1 if Data.row("feelings", th.get("v")).get("good", 0) == 1 else -1
	return -v if th.get("not", false) and th.k != "did" else v


## [subject, likes it] when this says what the speaker likes, or [].
func taste_in(d: Dictionary) -> Array:
	var s = subject_of(d)
	if s == null or not is_taste(s):
		return []
	if d.i == "chat":
		var v := valence(d.get("think", {}))
		return [s, v > 0] if v != 0 and not d.has("heard") else []
	if d.get("claim", {}).get("p", "") == "likes":
		return [s, not d.claim.get("not", false)]
	return []


## Which kinds of thought make sense about a subject.
func kinds(s, sp) -> Array:
	if is_feeling(s):
		return ["cause"]
	if is_event(s):
		var e: Dictionary = sim.conversations.news.event(s)
		var by: Array = ["who"] if row_of(s).has("key") and not e.who.is_empty() else []
		return ["tell"] + by + ["witness", "there", "blame", "is", "like", "better", "feel"]
	if is_person(s) and sp != null and int(s.who) == sp.id:
		return ["is", "better", "does"]
	return ["is", "like", "better", "feel", "does", "did", "want"]


## The pieces that fit a kind of thought about a subject, as rows for a drop-down.
func pieces(kind: String, s, sp) -> Array:
	if kind == "feel":
		return Data.rows("feelings").filter(func(r): return r.id != "in_love").map(func(r): return [sim.conversations.words.cap(r.label), r.id])
	var list: Array = rows(LISTS[kind])
	if is_person(s):
		if kind in ["did", "want"]:
			list = list.filter(func(r): return r.person)
		if sp != null and int(s.who) == sp.id:
			list = list.filter(func(r): return not "{me}" in r.get("many", "") and not "{my}" in r.get("many", ""))
	if is_event(s) and kind == "is":
		list = list.filter(func(r): return r.has("adj"))
	return list.map(func(r): return [r.label, r.id])


## Everything there is to talk about. Why somebody feels a certain way only comes up once they said so.
func subjects(sp, li, target: Dictionary) -> Array:
	var w = sim.conversations.words
	var now = subject_of(target)
	var out := []
	if now != null and not (is_person(now) and int(now.who) == sp.id):
		out.append(["What they just said: " + _name(now, sp, li), now])
	out.append_array(events(sp, li).filter(func(r): return now == null or key(now) != key(r[1])))
	for r in sim.conversations.pieces.people(sp, li, true):
		out.append([r[0], {"who": r[1]}])
	for s in rows("subjects"):
		if s.group == "own":
			for who in [sp, li]:
				out.append([w.cap(_name({"own": s.id, "who": who.id}, sp, li)), {"own": s.id, "who": who.id}])
		elif s.group != "feeling":
			out.append([w.cap(s.name), s.id])
	for t in Data.file("play").things:
		if not t.id in Data.file("small_talk").doubles and piece("subjects", t.id).is_empty():
			out.append([w.cap(plural(t.words)), t.id])
	for id in sim.map.rooms:
		out.append([w.cap(w.place(id)), {"place": id}])
	return out


## What happened lately, as far as this person knows, newest first.
func events(sp, li) -> Array:
	var news = sim.conversations.news
	return news.fresh(sp).map(func(s): return ["%s (%s)" % [sim.conversations.words.cap(news.name(s, sp, li)), news.when(s)], s])


## What a subject can be compared to: anything at all.
func things(sp, li, s) -> Array:
	var w = sim.conversations.words
	var out: Array = sim.conversations.pieces.people(sp, li, true).map(func(r): return [r[0], {"who": r[1]}])
	out.append_array(events(sp, li))
	for t in Data.file("play").things:
		out.append([t.label, t.id])
	for r in rows("subjects"):
		if r.group == "own":
			for who in [sp, li]:
				out.append([w.cap(_name({"own": r.id, "who": who.id}, sp, li)), {"own": r.id, "who": who.id}])
		elif r.group != "feeling" and not out.any(func(o): return o[1] is String and o[1] == r.id):
			out.append([w.cap(r.name), r.id])
	for id in sim.map.rooms:
		out.append([w.cap(w.place(id)), {"place": id}])
	return out.filter(func(r): return key(r[1]) != key(s))


## The drop-downs for a thought, each as [path, label, rows, value, needed].
func thought_fields(d: Dictionary, sp, li) -> Array:
	var s = d.get("subject")
	if s == null:
		return []
	var th: Dictionary = d.get("think", {})
	var out := [[["k"], "What you say about it", kinds(s, sp).map(func(k): return ["Say " + row_of(s).key.label if k == "who" else piece("kinds", k).label, k]), th.get("k"), true]]
	if not th.has("k"):
		return out
	if th.k == "feel" or LISTS.has(th.k):
		out.append([["v"], {"is": "Description", "feel": "What feeling", "does": "What it does", "did": "What happened", "want": "What you want", "cause": "Because", "there": "What you did", "tell": "Which part"}[th.k], pieces(th.k, s, sp), th.get("v"), true])
	if th.k in NEEDS_THING:
		out.append([["thing"], "Similar to" if th.k == "like" else ("Better than" if th.k == "better" else ("Who" if th.k in NAMES else "Who or what")), _folk(sp, li) if th.k in NAMES else things(sp, li, s), th.get("thing"), true])
	if th.k in CAN_NOT:
		out.append([["not"], "True or not", [["This is true", null], ["This is not true" if th.k != "did" else "This never happened", true]], th.get("not"), false])
	if th.k in ["feel", "did", "want"]:
		out.append([["too"], "Does it include them", [["Only me", null], ["Both of us", true]], th.get("too"), false])
	if th.k == "did" and not th.get("not", false):
		out.append([["place"], "Where", [["Do not say", null]] + _pairs("places"), th.get("place"), false])
		out.append([["when"], "When", [["Do not say", null]] + _pairs("whens"), th.get("when"), false])
	return out


func _folk(sp, li) -> Array:
	return sim.conversations.pieces.people(sp, li, true).map(func(r): return [r[0], {"who": r[1]}])


static func _pairs(list: String) -> Array:
	return Data.file("play")[list].map(func(r): return [r.label, r.id])


## The kinds of question that can be asked about a subject.
func asks(s, li) -> Array:
	var them: bool = is_person(s) and int(s.who) == li.id
	var out := []
	for r in rows("asks"):
		if is_feeling(s):
			return [["Why they feel like that", "why_like"]]
		if r.id in ["why_like", "why_not"]:
			if not them:
				out.append([r.label, r.id])
		elif r.id in kinds(s, li):
			out.append([sim.conversations.words.cap(row_of(s).key.label) if r.id == "who" else r.label, r.id])
	return out


## The drop-downs that make a question more exact.
func ask_fields(t: Dictionary, sp, li) -> Array:
	var s = topic_subject(t)
	var out := []
	if s == null or not t.get("ask", "") in KINDS:
		return out
	var open := ["Leave it open", null]
	if t.ask == "feel" or LISTS.has(t.ask):
		out.append([["with"], "Ask about one thing", [open] + pieces(t.ask, s, li), t.get("with"), false])
	if t.ask in NAMES:
		out.append([["thing"], "Ask about one person", [open] + _folk(sp, li), t.get("thing"), false])
	elif t.ask in ["like", "better", "blame"] or (t.ask == "does" and t.has("with")):
		out.append([["thing"], "Who or what", [open] + things(sp, li, s), t.get("thing"), false])
	return out


# ---------------------------------------------------------------- the words

func _name(s, sp, li) -> String:
	var w = sim.conversations.words
	if is_person(s):
		return w.name(int(s.who), sp, li)
	if is_event(s):
		return sim.conversations.news.name(s, sp, li)
	if s is Dictionary and s.has("place"):
		return w.place(s.place)
	var n := str(subject(s).get("name", "something"))
	if s is Dictionary:
		var whose: String = w.name(int(s.who), sp, li)
		n = n.replace("{my}", {"me": "my", "you": "your"}.get(whose, whose + "’s"))
	return n


func _thing(t, sp, li, all := false) -> String:
	if t is String:
		var row := Data.row("things", t, "play")
		if not row.is_empty():
			return plural(row.words) if all else str(row.words)
	return _name(t, sp, li)


## How to talk about a subject: {subj, be, many, it, its}. again uses they or it instead of the name.
func _grammar(s, sp, li, again := false) -> Dictionary:
	if is_person(s):
		if sp != null and int(s.who) == sp.id:
			return {"subj": "I", "be": "am", "many": true, "it": "me", "its": "my"}
		if li != null and int(s.who) == li.id:
			return {"subj": "you", "be": "are", "many": true, "it": "you", "its": "your"}
		return {"subj": "they" if again else _name(s, sp, li), "be": "are" if again else "is", "many": again, "it": "them", "its": "their"}
	if is_event(s):
		return {"subj": "it" if again else _name(s, sp, li), "be": "was", "many": false, "it": "it", "its": "its"}
	var many: bool = subject(s).get("many", false)
	if s is String and s == "prior" or s is Dictionary and s.get("own", "") in ["mother", "father", "grandmother", "sibling", "teacher", "old_friend"]:
		return {"subj": "they" if again else _name(s, sp, li), "be": "are" if again else "is", "many": again, "it": "them", "its": "their"}
	return {"subj": ("they" if many else "it") if again else _name(s, sp, li), "be": "are" if many else "is", "many": many, "it": "them" if many else "it", "its": "their" if many else "its"}


## am, is or are, for whoever gets the blame.
func _is(t, sp, li) -> String:
	if t is String:
		return "is"
	var g := _grammar(t, sp, li)
	return g.be


## Who "I" is in a thought: the speaker, or the person whose words are being passed on.
const VOICES := {"me": {"i": "I", "me": "me", "my": "my", "was": "was"}, "you": {"i": "you", "me": "you", "my": "your", "was": "were"},
	"them": {"i": "they", "me": "them", "my": "their", "was": "were"}}


func _put(text: String, g: Dictionary, voice: Dictionary, thing: String) -> String:
	return text.replace("{it}", g.it).replace("{its}", g.its).replace("{x}", g.it if g.subj in ["it", "they", "you", "I"] else g.subj) \
		.replace("{me}", voice.me).replace("{i}", voice.i).replace("{my}", voice.my).replace("{thing}", thing)


## A thought as a clause: "frogs are honest".
func say(s, th: Dictionary, sp, li, heard = null, again := false) -> String:
	var text := _say(s, th, sp, li, heard, again)
	if not th.get("too", false):
		return text
	return text + (" either" if th.get("not", false) else " too") if th.k != "did" or th.get("not", false) else text


func _say(s, th: Dictionary, sp, li, heard = null, again := false) -> String:
	var g := _grammar(s, sp, li, again)
	var voice: Dictionary = VOICES.me
	if heard != null:
		voice = VOICES.you if li != null and int(heard) == li.id else (VOICES.me if sp != null and int(heard) == sp.id else VOICES.them)
	var no: bool = th.get("not", false)
	var thing: String = _thing(th.thing, sp, li, th.k in ["does", "better"]) if th.get("thing") != null else ""
	if no and thing == "nothing":
		thing = "anything"
	var dont: String = "did not" if is_event(s) else ("do not" if g.many else "does not")
	match str(th.k):
		"is":
			var q := piece("is", th.v)
			if q.has("adj"):
				return "%s %s %s%s" % [g.subj, g.be, "not " if no else "", q.adj]
			return "%s %s" % [g.subj, dont + " " + _put(q.many, g, voice, "") if no else _put(q.many if g.many else q.one, g, voice, "")]
		"like": return "%s %s %s of %s" % [g.subj, dont + " remind" if no else ("remind" if g.many else "reminds"), voice.me, thing]
		"better": return "%s %s %sbetter than %s" % [g.subj, g.be, "not " if no else "", thing]
		"there":
			var where := piece("there", th.v)
			var went: String = _put(where.no if no else where.words, g, voice, "")
			if went.begins_with("was "):
				went = voice.was + went.substr(3)
			return "%s %s" % [voice.i, went]
		"tell":
			if no:
				return "%s never happened" % g.subj
			var part: String = sim.conversations.news.telling(s, th.v, sp, li)
			return part if th.v == "what" else ("%s looked like %s" if th.v == "scene" else "after %s, %s") % [g.subj, part]
		"who":
			var deed: Dictionary = row_of(s).key
			return "%s %s %s" % ["I" if thing == "me" else thing, "did not " + deed.base if no else deed.past, _theirs(g.subj, thing)]
		"witness": return "%s %s %s" % ["I" if thing == "me" else thing, "did not see" if no else "saw", _theirs(g.subj, thing)]
		"blame": return "%s %s %sto blame for %s" % ["I" if thing == "me" else thing, _is(th.thing, sp, li), "not " if no else "", g.it if again else g.subj]
		"feel": return "%s %s %s %s" % [g.subj, dont + " make" if no else ("made" if is_event(s) else ("make" if g.many else "makes")), voice.me, Data.row("feelings", th.v).label]
		"does":
			var a := piece("does", th.v)
			var guess: String = "%s %sthink " % [voice.i, "do not " if no else ""]
			if g.subj == "I":
				return "I %s%s" % ["do not " if no else "", _put(a.many, g, voice, thing)]
			return "%s%s %s" % [guess, g.subj, _put(a.many if g.many else a.one, g, voice, thing)]
		"did":
			var e := piece("did", th.v)
			if no:
				return "%s have never %s" % [voice.i, _put(e.ever, g, voice, "")]
			var text: String = _put(e.words, g, voice, "")
			if text.begins_with("was "):
				text = voice.was + text.substr(3)
			if th.get("too", false):
				text += " too"
			for part in [["place", "places"], ["when", "whens"]]:
				if th.get(part[0]) != null:
					text += " " + str(Data.row(part[1], th[part[0]], "play").words).replace("I was", voice.i + " " + voice.was).replace("I had", voice.i + " had")
			return "%s %s" % [voice.i, text]
		"want": return "%s %swant to %s" % [voice.i, "do not " if no else "", _put(piece("want", th.v).words, g, voice, "")]
		"cause": return _put(piece("cause", th.v).words, g, voice, thing)
	return ""


## "Tang Wen won their duel with me", not "Tang Wen won Tang Wen’s duel with me".
static func _theirs(subj: String, who: String) -> String:
	return subj.replace(who + "’s", "their")


## Somebody's thought passed on: "Tang Wen says frogs are honest", "You told me frogs are honest".
func quoted(s, th: Dictionary, who, sp, li, again := false) -> String:
	var text := say(s, th, sp, li, who, again)
	if who == null:
		return text
	if sim.by_id.has(int(who)):
		text = text.replace(sim.by_id[int(who)].short_name() + "’s", "their")
	return ("you told me %s" if li != null and int(who) == li.id else "%s says %%s" % sim.conversations.words.name(int(who), sp, li)) % text


func ask_words(t: Dictionary, sp, li, again := false) -> String:
	var s = topic_subject(t)
	var g := _grammar(s, sp, li, again and is_event(s))
	var you: Dictionary = VOICES.you
	var cap: Callable = sim.conversations.words.cap
	var x: String = g.it if g.subj in ["I", "you"] else g.subj
	var do: String = "did" if is_event(s) else ("do" if g.many else "does")
	var w = t.get("with")
	var thing: String = _thing(t.thing, sp, li, t.ask in ["does", "better"]) if t.get("thing") != null else ""
	match str(t.ask):
		"why_like":
			if is_feeling(s):
				return "Why are you %s?" % Data.row("feelings", s).label
			return "What do you like about %s?" % x
		"there": return "Did you %s?" % _put(piece("there", w).ask, g, you, "") if w != null else "Where were you during %s?" % x
		"blame": return "Do you think %s %s to blame for %s?" % [thing, _is(t.thing, sp, li), x] if thing != "" else "Whose fault was %s?" % x
		"tell": return piece("tell", w if w != null else "what").ask.replace("{x}", x)
		"who":
			var deed: Dictionary = row_of(s).key
			return cap.call("did %s %s %s?" % ["I" if thing == "me" else thing, deed.base, _theirs(x, thing)]) if thing != "" else "Who %s %s?" % [deed.past, x]
		"witness": return cap.call("did %s see %s?" % ["I" if thing == "me" else thing, _theirs(x, thing)]) if thing != "" else "Who saw %s?" % x
		"why_not": return "What do you have against %s?" % x
		"is":
			if w == null:
				return "What %s %s like?" % [g.be, g.subj]
			var q := piece("is", w)
			return cap.call("%s %s %s?" % ([g.be, g.subj, q.adj] if q.has("adj") else [do, g.subj, _put(q.many, g, you, "")]))
		"like": return cap.call("%s %s remind you of %s?" % [do, g.subj, thing]) if thing != "" else "What %s %s remind you of?" % [do, g.subj]
		"better": return cap.call("%s %s better than %s?" % [g.be, g.subj, thing]) if thing != "" else "What is better than %s?" % x
		"feel": return cap.call("%s %s make you %s?" % [do, g.subj, Data.row("feelings", w).label]) if w != null else "How %s %s make you feel?" % [do, g.subj]
		"does":
			if w == null:
				return "What %s %s do when nobody is looking?" % [do, g.subj]
			var a := piece("does", w)
			if thing != "":
				return cap.call("%s %s %s?" % [do, g.subj, _put(a.many, g, you, thing)])
			return "What %s %s %s?" % [do, g.subj, _put(a.many.replace(" {thing}", ""), g, you, "")]
		"did": return "Have you ever %s?" % _put(piece("did", w).ever, g, you, "") if w != null else "What happened between you and %s?" % x
		"want": return "Do you want to %s?" % _put(piece("want", w).words, g, you, "") if w != null else "What would you do with %s?" % x
	return "What do you think of %s?" % x


# ---------------------------------------------------------------- what if

func would_fields(d: Dictionary, sp, li) -> Array:
	var out := _suppose_fields(d.get("suppose", {}), sp, li, ["suppose"])
	if d.has("suppose") and d.suppose.has("e"):
		out.append([["would"], "What you would do", rows("would").map(func(r): return [r.label, r.id]), d.get("would"), true])
	return out


func suppose_fields(t: Dictionary, sp, li) -> Array:
	return _suppose_fields(t, sp, li, [])


func _suppose_fields(e: Dictionary, sp, li, path: Array) -> Array:
	var out := [[path + ["e"], "What if", rows("suppose").map(func(r): return [r.label, r.id]), e.get("e"), true]]
	if piece("suppose", e.get("e")).get("who", false):
		out.append([path + ["who"], "Who", sim.conversations.pieces.people(sp, li, true).map(func(r): return [r[0], r[1]]), e.get("who"), true])
	return out


## The imagined thing as a clause. voice is who it would happen to, other is who they are talking to.
func suppose_words(e: Dictionary, sp, li, voice := "me") -> String:
	var v: Dictionary = VOICES[voice]
	var text: String = str(piece("suppose", e.e).words).replace("{i}", v.i).replace("{was}", v.was).replace("{me}", v.me).replace("{my}", v.my) \
		.replace("{other}", {"me": "you", "you": "I"}.get(voice, "somebody"))
	if e.has("who"):
		var n: String = sim.conversations.words.name(int(e.who), sp, li)
		var they: String = "I" if n == "me" else n
		text = text.replace("{who} was", {"I": "I was", "you": "you were"}.get(they, they + " was"))
		text = text.replace("saw {who}", "saw " + n).replace("for {who}", "for " + n).replace("{who}", they)
	return text


## What somebody said they would do: "if a beast came over the wall tonight, I would run and not look back".
func would_words(d: Dictionary, sp, li) -> String:
	var voice := "me"
	if d.has("heard"):
		voice = "you" if li != null and int(d.heard) == li.id else "them"
	var text := "if %s, %s would %s" % [suppose_words(d.suppose, sp, li, voice), VOICES[voice].i, str(piece("would", d.would).words).replace("{me}", VOICES[voice].me).replace("{i}", VOICES[voice].i).replace("{am}", "am" if voice == "me" else "are")]
	if voice == "you":
		return "you told me that " + text
	return "%s says that %s" % [sim.conversations.words.name(int(d.heard), sp, li), text] if voice == "them" else text


## Fills a thought or a question in at random, for the player's "Surprise me". The subject stays if there is one.
func surprise(d: Dictionary, sp, li, rng: RandomNumberGenerator) -> Dictionary:
	var out := d.duplicate(true)
	var pick := func(list: Array): return list[rng.randi_range(0, list.size() - 1)]
	var base := [] if d.i != "ask" else ["topic"]
	if d.i == "chat":
		if not out.has("subject"):
			out.subject = pick.call(subjects(sp, li, {}))[1]
		out.erase("think")
	elif d.i == "ask":
		for part in ["ask", "with", "thing", "e", "who"]:
			out.topic.erase(part)
		if out.topic.on == "suppose":
			out.topic.ask = "do"
	else:
		out.erase("suppose")
		out.erase("would")
	for i in 12:
		var open: Array = sim.conversations.pieces.fields(out, sp, li).filter(func(f): return f.value == null and not f.rows.is_empty() and (f.needed or f.path.back() in ["with", "place"]) and (base.is_empty() or f.path[0] == "topic") and not (f.path.back() in ["with", "place"] and i > 6))
		if open.is_empty():
			break
		var f: Dictionary = open[0]
		var v = pick.call(f.rows)[1]
		sim.conversations.pieces.put(out, f.path, v)
	return out
