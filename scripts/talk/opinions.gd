extends RefCounted
## What each person thinks about everything, and how talk changes it.
##
## An opinion is not written down anywhere. It comes from who they are (tastes, traits, how they feel
## about a person), and from what others have talked them into. So everybody has one about anything,
## it stays the same from day to day, and it can be argued with.
##
## heard     what each person was told, by whom. This is how they quote you and notice when you change your story
## swayed    how far talk has moved somebody on one thought
## jokes     odd thoughts two people laughed at together

const Why = preload("res://scripts/why/why.gd")
const Data = preload("res://scripts/talk/talk_data.gd")
const Small = preload("res://scripts/talk/small_talk.gd")
const News = preload("res://scripts/talk/news.gd")
const PLAIN_THERE := ["saw", "close", "middle", "slept", "missed", "heard", "went"]   # fits any event
const PLEASED := ["liked", "agrees", "injoke", "convinced", "crush"]
const UPSET := ["caught", "not_there", "insulted", "overstep", "misquoted", "innocent", "seen_through", "differs"]
const SWAY := 0.12       # how far one remark moves somebody's taste when they had none

var sim
var heard := {}          # listener -> speaker -> subject key -> {s, day, said: {sig: {think, day, via}}, asks: [], likes}
var swayed := {}         # person -> "subject|thought" -> how far, -1 to 1
var spread := {}         # person -> [{s, think, from, told: []}] things worth passing on
var jokes := {}          # "3:8" -> [{s, think, by, times, day}]
var nicks := {}          # person -> {somebody: {nick, from}} what they call people
var good_talks := {}     # "3:8" -> [day, how many whole talks left a mark that day]
var vows := {}           # listener -> speaker -> event -> {suppose, would, day, raised}


func _init(world) -> void:
	sim = world


func _small():
	return sim.conversations.small


## The player decides their own tastes, as they decide their own feelings.
func decides(p) -> bool:
	return p == sim.mode.player and not sim.mode.watch


## The same number from -1 to 1 for the same things, so people do not change with the weather.
static func _grain(parts: Array) -> float:
	return posmod(hash("|".join(PackedStringArray(parts.map(func(x): return str(x))))), 2001) / 1000.0 - 1.0


# ---------------------------------------------------------------- what they think

## How they feel about a subject, -1 to 1.
func fondness(p, s) -> float:
	var grain := _grain([p.id, Small.key(s), "fond"])
	if Small.is_person(s):
		if int(s.who) == p.id:
			return 0.2 + 0.6 * p.tv("pride")
		var r: Dictionary = p.rel_to(int(s.who))
		return clampf(float(r.affection) * 1.4 - float(r.grudge) * 1.5 + float(r.respect) * 0.3 + grain * 0.1, -1.0, 1.0)
	if Small.is_taste(s):
		if p.mind.loves(s):
			return 0.8
		return clampf(p.mind.affinity_of(s) * 1.2 + grain * 0.35, -1.0, 1.0)
	if Small.is_event(s):
		return clampf((-0.35 if row_bad(s) else 0.3) + 0.4 * grain, -1.0, 1.0)
	if s is Dictionary and s.has("own"):
		return 0.25 + 0.6 * grain if int(s.who) == p.id else 0.1
	return clampf(0.15 + 0.5 * grain, -1.0, 1.0)


func row_bad(s) -> bool:
	return _news().row(_news().event(s).get("kind", "")).get("bad", false)


func _news():
	return sim.conversations.news


## How they would have behaved, given that they were there.
func _would_have(p, v: String) -> float:
	match v:
		"hid": return 0.5 - p.tv("courage")
		"ran": return 0.45 - p.tv("courage")
		"shook": return 0.4 - p.tv("courage") * 0.7
		"laughed": return p.tv("humour") - 0.5
		"prayed": return p.tv("piety") - 0.5
		"cheered": return p.tv("sociability") - 0.4
		"close": return p.tv("courage") - 0.5
		"ate": return p.tv("humour") * 0.4 - 0.1
	return 0.3


## How far they agree with a thought, -1 to 1. The "not" in it counts.
func lean(p, s, th: Dictionary) -> float:
	var row: Dictionary = _small().row_of(s)
	var grain := _grain([p.id, Small.key(s), Small.sig(th)])
	var fond := fondness(p, s)
	var v := grain * 0.35
	match str(th.k):
		"tell", "who", "witness": return 0.9 * _news().fact(p, s, th)
		"is":
			var q := Small.piece("is", th.v)
			if Small.is_person(s) and q.has("trait"):
				var who = sim.by_id.get(int(s.who))
				v = (who.tv(q.trait[0]) - 0.5) * 2.0 * q.trait[1] + 0.35 * fond * q.good + grain * 0.15
			else:
				v += 0.45 * float(q.good) * fond
				if th.v in row.get("good", []) or th.v in row.get("bad", []):
					v += 0.45
		"like": v = grain * 0.5 + 0.2 * p.tv("imagination") + (0.45 if th.thing is String and th.thing in row.get("like", []) else 0.0) - 0.1
		"better": v = fond - fondness(p, th.thing) + grain * 0.2
		"feel":
			v += (0.7 if Data.row("feelings", th.v).good == 1 else -0.7) * fond
			if th.v == "afraid" and Small.is_taste(s) and p.mind.fears(s):
				v = 0.9
		"does":
			v = grain * 0.6 + 0.5 * (p.tv("imagination") - 0.5)
			if row.get("does", []).any(func(a): return a[0] == th.v and th.thing is String and a[1] == th.thing):
				v += 0.45
		"did":
			v = grain + (0.7 if th.v in row.get("did", []) else -0.3)
			return clampf(-v if th.get("not", false) else v, -1.0, 1.0)   # nobody can be talked into their own past
		"want":
			v += float(Small.piece("want", th.v).good) * fond * 0.8
			if th.v in row.get("want", []):
				v += 0.35
		"cause": return 0.5
		"there":
			if not Small.is_event(s) or not _news().was(p, s, th.v):
				v = -0.9
			else:
				v = maxf(0.06, _would_have(p, th.v) + grain * 0.15)
				if th.v == "middle":
					v = 0.9
				elif p.id in _news().event(s).who:
					v = 0.05   # they were busy, not watching
				elif th.v == "went":
					v = 0.7
				elif th.v == "missed":
					v = 0.35
			return clampf(-v if th.get("not", false) else v, -1.0, 1.0)   # where they were is no opinion
		"blame":
			v = grain * 0.3 - 0.15
			if Small.is_person(th.thing):
				var who := int(th.thing.who)
				v += -0.7 * fondness(p, th.thing) + (0.45 if who in _news().event(s).get("who", []) and row_bad(s) else 0.0) - (0.5 if who == p.id else 0.0)
			else:
				v += 0.35 * p.tv("imagination") + (0.35 if th.thing is String and th.thing in row.get("blame", []) else 0.0)
	v = clampf(v, -1.0, 1.0) + float(swayed.get(p.id, {}).get(Small.key(s) + "|" + Small.sig(th), 0.0))
	return clampf(-v if th.get("not", false) else v, -1.0, 1.0)


# ---------------------------------------------------------------- finding something to say

func _log_has(s: Dictionary, test: Callable) -> bool:
	return s.get("log", []).any(func(r): return r.line.ideas.any(test))


func _said_before(p, sp, subj, th: Dictionary, s: Dictionary) -> bool:
	var k := Small.key(subj)
	var g := Small.sig(th)
	return _log_has(s, func(d): return d.i == "chat" and Small.key(d.subject) == k and (Small.sig(d.think) == g or th.k in ["is", "does"] and d.think.k == th.k and d.think.get("v", "") == th.v)) \
		or heard.get(sp.id, {}).get(p.id, {}).get(k, {}).get("said", {}).has(g)


func _any(list: Array, parts: Array):
	return list[posmod(hash("|".join(PackedStringArray(parts.map(func(x): return str(x))))), list.size())]


## Thoughts that could cross this person's mind about a subject.
func _ideas(p, sp, subj, kind := "") -> Array:
	var row: Dictionary = _small().row_of(subj)
	var k := Small.key(subj)
	var out := []
	var fits: Array = _small().kinds(subj, p)
	if kind != "":
		fits = fits.filter(func(f): return f == kind)
	elif Small.is_event(subj) and not row_bad(subj):
		fits.erase("blame")   # nobody looks for a culprit when it went well
	for f in fits:
		var known: Array = row.get("good", []) + row.get("bad", []) if f == "is" else row.get(f, [])
		if f in ["is", "did", "want", "feel", "cause", "there"]:
			var list: Array = known.duplicate() if f != "feel" or not known.is_empty() else ["happy", "curious", "proud", "afraid", "sad", "suspicious", "tired", "shy"]
			var all: Array = _small().pieces(f, subj, p)
			for i in (3 if known.is_empty() else 1):
				list.append(_any(all, [p.id, k, f, i])[1])
			if f == "there":
				list = known + PLAIN_THERE   # nobody runs away from a compliment
			elif Small.is_person(subj):
				list = all.map(func(r): return r[1])
			for v in list:
				out.append({"k": f, "v": v})
		elif f == "tell":
			for r in Small.rows("tell"):
				out.append({"k": f, "v": r.id})
		elif f in Small.NAMES:
			for t in _news().names_for(p, subj, f):
				if f == "who" or int(t.who) != sp.id:
					out.append({"k": f, "thing": t})
		elif f == "blame":
			for t in _news().suspects(p, subj):
				out.append({"k": f, "thing": t})
		elif f == "does":
			for a in known:
				out.append({"k": f, "v": a[0], "thing": a[1]})
			for i in 2:
				out.append({"k": f, "v": _any(Small.rows("does"), [p.id, k, i]).id, "thing": _thing(p, sp, subj, i)})
		else:
			for a in known:
				out.append({"k": f, "thing": a})
			for i in 2:
				out.append({"k": f, "thing": _thing(p, sp, subj, i + 5)})
	return out


## Something that comes to this person's mind: a thing they like, or anything lying about in there.
func _thing(p, _sp, subj, i: int):
	var mine: Array = p.mind.favorite_topics().filter(Small.is_taste)
	var list: Array = mine if not mine.is_empty() and i % 5 == 0 else Data.file("play").things.map(func(t): return t.id)
	var t = _any(list, [p.id, Small.key(subj), "thing", i])
	return t if Small.key(t) != Small.key(subj) else "soup"


## One thought they really have and have not told this person yet. {} when they are out of thoughts.
## good asks for something kind (1) or unkind (-1), kind for one sort of thought.
func thought(p, sp, subj, s: Dictionary, kind := "", good := 0) -> Dictionary:
	if subj == null or not _small().exists(subj):
		return {}
	if Small.is_feeling(subj):
		return _cause(p, sp, subj, s)
	var best := {}
	var top := -9.0
	var turn: int = s.get("log", []).size()
	for th in _ideas(p, sp, subj, kind):
		var l := lean(p, subj, th)
		if th.k in News.FACTS and l <= 0.0:
			continue
		if l < 0.0 and (kind == "" or not th.k in ["did", "does", "like"] or th.k == "there"):   # asked outright, they take the nearest thing
			if th.k in ["did", "does", "like", "there", "blame"]:
				continue   # nobody starts about what did not happen
			th["not"] = true
		var v := Small.valence(th)
		if good != 0 and v != good:
			continue
		if Small.is_person(subj) and int(subj.who) == sp.id and v < 0 and p.tv("honesty") + p.tv("temper") * 0.5 < 0.9:
			continue
		if _said_before(p, sp, subj, th, s):
			continue
		var score := (absf(l) if kind == "" else l if not th.has("not") else -l) * 0.6 + _grain([p.id, Small.key(subj), Small.sig(th), sim.day(), turn]) * 0.5 - (0.45 if th.has("not") else 0.0)
		score += {"there": 0.3, "blame": 0.2, "does": 0.25, "did": 0.2, "like": 0.12, "want": 0.1}.get(th.k, 0.0) * (0.5 + p.tv("imagination"))
		if th.k in News.FACTS:
			# The news comes first, but not to somebody who stood next to it.
			score += -0.5 if _news().saw(sp, subj) and kind == "" else {"tell": (0.55 if kind == "" else 1.5) if th.get("v", "") == "what" else 0.3, "who": 0.4, "witness": 0.0}[th.k]
		if score > top:
			top = score
			best = th
	if best.get("k", "") == "did":
		best = best.duplicate()
		if _grain([p.id, best.v, "where"]) > 0.0:
			best.place = _any(Data.file("play").places, [p.id, Small.key(subj), best.v]).id
		if _grain([p.id, best.v, "when"]) > 0.3:
			best.when = _any(Data.file("play").whens.filter(func(w): return w.id != "tomorrow"), [p.id, best.v, Small.key(subj)]).id
	return best


## "I was chased by frogs too, on the roof."
func also_did(p, subj, v: String) -> Dictionary:
	var th := {"k": "did", "v": v, "too": true}
	if _grain([p.id, v, "where"]) > -0.5:
		th.place = _any(Data.file("play").places, [p.id, Small.key(subj), v]).id
	return th


## Why they feel the way they do, from who is really on their mind.
func _cause(p, sp, feeling: String, s: Dictionary) -> Dictionary:
	var row := Small.subject(feeling)
	var good: bool = Data.row("feelings", feeling).get("good", 0) == 1
	var who = null
	for d in sim.cast:
		if d == p or d.dead:
			continue
		var v := fondness(p, {"who": d.id})
		if (v > 0.25 if good or feeling in ["sad", "lonely", "shy"] else v < -0.2) and (who == null or absf(v) > absf(fondness(p, {"who": who.id}))):
			who = d
	for i in row.cause.size():
		var v: String = row.cause[posmod(i + p.id + sim.day(), row.cause.size())]
		var thing = {"who": who.id} if who != null and v in ["miss", "laughed", "smiled", "lost_to", "thinking", "left", "forgave", "knows", "dreamed", "won"] else _any([{"own": "mother", "who": p.id}, {"own": "village", "who": p.id}, "soup", "work", "training", _thing(p, sp, feeling, i)], [p.id, v, sim.day()])
		var th := {"k": "cause", "v": v, "thing": thing}
		if not _said_before(p, sp, feeling, th, s):
			return th
	return {}


## Their true answer to a question about a subject, as an idea. {} when they have nothing to say.
func answer(p, sp, t: Dictionary, s: Dictionary) -> Dictionary:
	var subj = Small.topic_subject(t)
	if Small.is_person(subj) and int(subj.who) == p.id and not t.ask in _small().kinds(subj, p):
		return {}
	var th := {}
	if Small.is_event(subj) and not _news().knows(p, subj):
		return {"i": "chat", "subject": subj, "think": {"k": "there", "v": "missed"}}
	if t.ask in News.FACTS:
		return _fact_answer(p, sp, t, subj, s)
	if t.ask == "better" and t.get("thing") == null:
		# What is better than frogs? Something they love, or nothing at all.
		var love: Array = p.mind.favorite_topics().filter(func(x): return Small.is_taste(x) and x != Small.key(subj))
		var than: bool = not love.is_empty() and fondness(p, subj) < fondness(p, love[0])
		return {"i": "chat", "subject": love[0] if than else "nothing", "think": {"k": "better", "thing": subj}}
	match str(t.ask):
		"why_like": th = thought(p, sp, subj, s, "", 1)
		"why_not": th = thought(p, sp, subj, s, "", -1)
		_:
			th = {"k": t.ask}
			if t.get("with") != null:
				th.v = t.with
			if t.get("thing") != null:
				th.thing = t.thing
			if t.ask == "does" and th.has("v") and not th.has("thing"):
				th.thing = _wild(p, sp, subj, str(t.with))
			var whole: bool = (th.has("v") or t.ask in ["like", "better", "blame"]) and (th.has("thing") or not t.ask in Small.NEEDS_THING)
			if not whole:
				th = thought(p, sp, subj, s, t.ask)
			else:
				if lean(p, subj, th) < 0.0 and not (t.ask == "does" and t.get("thing") == null):
					th["not"] = true
				elif t.ask == "did" and _grain([p.id, th.v, "where"]) > -0.4:
					th.place = _any(Data.file("play").places, [p.id, Small.key(subj), th.v]).id
	return {"i": "chat", "subject": subj, "think": th} if not th.is_empty() else {}


## What they know about what happened, or who to ask instead, or that they were not there.
func _fact_answer(p, sp, t: Dictionary, subj, s: Dictionary) -> Dictionary:
	var th := {"k": t.ask}
	if t.get("with") != null:
		th.v = t.with
	if t.get("thing") != null:
		th.thing = t.thing
	if th.size() > 1:
		var so: int = _news().fact(p, subj, th)
		if so < 0:
			th["not"] = true
		elif so == 0:
			th = {}
	else:
		th = thought(p, sp, subj, s, t.ask)
	if th.is_empty() and t.ask != "witness":
		th = thought(p, sp, subj, s, "witness")
	if th.is_empty() and not _news().saw(p, subj):
		th = {"k": "there", "v": "heard"}
	return {"i": "chat", "subject": subj, "think": th} if not th.is_empty() else {}


func _wild(p, sp, subj, v: String):
	var best = "soup"
	var top := -9.0
	var list: Array = _small().row_of(subj).get("does", []).filter(func(a): return a[0] == v).map(func(a): return a[1])
	for i in 6:
		list.append(_thing(p, sp, subj, posmod(hash(v), 7) + i))
	for t in list:
		var l := lean(p, subj, {"k": "does", "v": v, "thing": t})
		if l > top:
			top = l
			best = t
	return best


## Why they think so: who told them, or another thing they hold against it or for it.
func because(p, sp, d: Dictionary, s: Dictionary) -> Dictionary:
	var k := Small.key(d.subject)
	for from in heard.get(p.id, {}):
		var h: Dictionary = heard[p.id][from].get(k, {}).get("said", {}).get(Small.sig(d.think), {})
		if from != sp.id and not h.is_empty() and h.think.get("not", false) == d.think.get("not", false) and sim.by_id.has(from) and not d.has("heard"):
			return {"i": "chat", "subject": d.subject, "think": h.think.duplicate(true), "heard": from}
	var th := thought(p, sp, d.subject, s, ("there" if Small.is_event(d.subject) else "did") if not d.think.k in ["did", "there"] else "", 0)
	if th.is_empty() or th.get("v", "") == "cried":
		th = thought(p, sp, d.subject, s, "", Small.valence(d.think))
	return {"i": "chat", "subject": d.subject, "think": th} if not th.is_empty() else {}


## The nth question worth asking about a subject that nobody has asked in this talk.
func question(subj, sp, li, s: Dictionary, nth := 0) -> Dictionary:
	if subj == null or not _small().exists(subj) or (Small.is_person(subj) and int(subj.who) == sp.id):
		return {}
	var base := {"on": "person", "who": int(subj.who)} if Small.is_person(subj) else {"on": "idea", "what": subj}
	if Small.is_feeling(subj):
		base.ask = "why_like"
		return base if nth == 0 and not _asked(base, s) else {}
	var k := Small.key(subj)
	var turn: int = s.get("log", []).size()
	var list := []
	for kind in _small().kinds(subj, li):
		if kind == "there" and li.id in _news().event(subj).get("who", []):
			continue   # they were in the middle of it
		if kind == "blame" and not row_bad(subj):
			continue
		if kind in News.FACTS and (_news().saw(sp, subj) or kind == "who" and not _news().credit(sp, subj).is_empty()):
			continue   # they know that already
		var open: Dictionary = base.duplicate()
		open.ask = kind
		list.append(open)
		if kind in ["is", "does", "did", "want", "there"]:
			var known: Array = _small().row_of(subj).get("good" if kind == "is" else kind, [])
			var ready: Array = known.map(func(v): return v[0] if v is Array else v)
			if ready.is_empty():
				ready = _small().pieces(kind, subj, li).map(func(r): return r[1])
			var exact := open.duplicate()
			exact.with = _any(ready, [k, kind, turn, sim.day()])
			list.append(exact)
			if kind in ["does", "did"]:
				list.append(exact)   # the fun ones come up more
	list = list.filter(func(q): return not _asked(q, s))
	list.sort_custom(func(a, b): return _grain([str(a), turn, sim.day()]) > _grain([str(b), turn, sim.day()]))
	var out := []
	for q in list:
		if not out.any(func(o): return o.ask == q.ask):
			out.append(q)
	return out[nth] if nth < out.size() else {}


func _asked(q: Dictionary, s: Dictionary) -> bool:
	return _log_has(s, func(d): return d.i == "ask" and _question_key(d.topic) == _question_key(q))


static func _question_key(q: Dictionary) -> String:
	var s = Small.topic_subject(q)
	return "%s|%s|%s|%s" % [Small.key(s) if s != null else "", q.get("ask", ""), q.get("with", ""), Small.key(q.thing) if q.get("thing") != null else ""]


## "What do you like about it?" for something they just said they like.
func why(t: Dictionary, s: Dictionary) -> Dictionary:
	var subj = _small().subject_of(t)
	if subj == null or not subj is String or t.i == "chat":
		return {}
	var taste: Array = _small().taste_in(t)
	var q := {"on": "idea", "what": subj, "ask": "why_like" if taste.is_empty() or taste[1] else "why_not"}
	return {} if _asked(q, s) else q


## What p would say of their own taste after hearing somebody else's: the same, or the opposite.
func own_taste(p, t: Dictionary, same: bool, s: Dictionary):
	var taste: Array = _small().taste_in(t)
	if t.get("i", "") == "ask" and t.topic.get("on", "") == "idea" and t.topic.ask == "love_it" and Small.is_taste(t.topic.what):
		taste = [t.topic.what, true]
	if taste.is_empty() or s.get("said", {}).get(p.id, []).any(func(c): return c.p == "likes" and c.what is String and c.what == taste[0]):
		return null
	var likes: bool = taste[1] == same
	if not decides(p) and p.mind.loves(taste[0]) != likes:
		return null
	var c := {"p": "likes", "who": p.id, "what": taste[0]}
	if not likes:
		c["not"] = true
	return c


## "I like it" and "I do not", when that is what the talk is about.
func tastes(p, target: Dictionary) -> Array:
	var s = _small().subject_of(target)
	if s == null or not Small.is_taste(s):
		return []
	return [{"p": "likes", "who": p.id, "what": s}, {"p": "likes", "who": p.id, "what": s, "not": true}]


## Did sp ever say this to p? Nobody can be quoted on what they never said.
func told_me(p, who: int, subj, th: Dictionary) -> bool:
	var h: Dictionary = heard.get(p.id, {}).get(who, {}).get(Small.key(subj), {}).get("said", {}).get(Small.sig(th), {})
	return not h.is_empty() and h.think.get("not", false) == th.get("not", false)


func vowed(p, who: int, d: Dictionary) -> bool:
	return heard_vow(p.id, who, d.suppose).get("would", "") == d.would


func heard_vow(p: int, who: int, e: Dictionary) -> Dictionary:
	return vows.get(p, {}).get(who, {}).get(_event_key(e), {})


static func _event_key(e: Dictionary) -> String:
	return "%s:%d" % [e.get("e", ""), int(e.get("who", -1))]


# ---------------------------------------------------------------- how it lands

## 1 when both enjoyed the whole of it, -1 when neither did, 0 for everything between.
## It takes at least two lines from each: a nod in passing is not a conversation.
func how_it_went(s: Dictionary) -> int:
	var felt := {s.opener: 0, s.other: 0}
	var lines := {s.opener: 0, s.other: 0}
	for rec in s.log:
		if not felt.has(rec.to) or not lines.has(rec.speaker):
			continue
		lines[rec.speaker] += 1
		for ctx in rec.get("heard", {}).get(rec.to, []):
			if PLEASED.any(func(k): return ctx.get(k, false)):
				felt[rec.to] += 1
			elif UPSET.any(func(k): return ctx.get(k, false)):
				felt[rec.to] -= 1
		for d in rec.line.ideas:
			if d.i in ["thank", "accept", "praise", "comfort", "encourage", "share"] or d.get("too", false):
				felt[rec.to] += 1
			elif d.i in ["insult", "mock", "walk_away", "accuse", "blame"]:
				felt[rec.to] -= 1
	if mini(lines[s.opener], lines[s.other]) < 2:
		return 0
	if mini(felt[s.opener], felt[s.other]) >= 1 and felt[s.opener] + felt[s.other] >= 3:
		return 1
	return -1 if maxi(felt[s.opener], felt[s.other]) <= -1 else 0


## What a whole talk leaves behind. The third good one in a day adds little.
func talk_over(a, b, s: Dictionary, how: int) -> void:
	if how == 0 or a == null or b == null:
		return
	var k := _pair(a.id, b.id)
	var row: Array = good_talks.get(k, [0, 0])
	var today: int = row[1] if row[0] == sim.day() else 0
	good_talks[k] = [sim.day(), today + 1]
	for two in [[a, b], [b, a]]:
		var d = two[0]
		var o = two[1]
		d.add_affection(o, (0.05 if how > 0 else -0.03) / (1.0 + today), "we had a good talk" if how > 0 else "we had a bad talk")
		if how > 0:
			d.mind.needs.social = maxf(0.0, float(d.mind.needs.social) - 0.1)
			if today == 0:
				var about = _most_about(s)
				d.mind.remember("%s and I had a good talk%s." % [o.short_name(), "" if about == null else " about " + str(_small()._name(about, d, o))], 0.35, [], [about] if about is String and Small.is_taste(about) else [], [o.id], 0.3)


## The subject that came up the most, or null.
func _most_about(s: Dictionary):
	var seen := {}
	var best = null
	var most := 0
	for rec in s.log:
		for d in rec.line.ideas:
			var subj = _small().subject_of(d)
			if subj == null or Small.is_person(subj):
				continue
			var k := Small.key(subj)
			seen[k] = int(seen.get(k, 0)) + 1
			if seen[k] > most:
				most = seen[k]
				best = subj
	return best


func _notes(li, who: int, s) -> Dictionary:
	return heard.get_or_add(li.id, {}).get_or_add(who, {}).get_or_add(Small.key(s), {"s": s, "day": 0, "said": {}})


func hear(sp, li, d: Dictionary, ctx: Dictionary, rec: Dictionary) -> void:
	if d.i == "would":
		_hear_would(sp, li, d, ctx)
		return
	var s = _small().subject_of(d)
	if s == null or d.i == "share":
		return
	var notes := _notes(li, sp.id, s)
	var first: bool = notes.day != sim.day()
	notes.day = sim.day()
	var loves: bool = Small.is_taste(s) and li.mind.loves(s)
	if Small.is_event(s) and d.i == "chat":   # a question about it tells them nothing yet
		var th: Dictionary = d.get("think", {})
		if th.get("k", "") in News.FACTS:
			ctx.fact = _news().fact(li, s, th)
		if not (th.get("k", "") == "tell" and th.get("not", false)):
			ctx.news = _news().learn(li, s, sp)
	if d.i == "ask":
		# Somebody who asks about the thing you love is good company, and asking twice is not only manners.
		_notes(sp, li.id, s).get_or_add("asks", []).append(_question_key(d.topic))
		if loves or s is Dictionary and s.has("own") and int(s.who) == li.id:
			li.add_affection(sp, 0.03 if first else 0.01, "asked about something dear to me")
			notes.questions = int(notes.get("questions", 0)) + 1
			if notes.questions == 2:
				sim.conversations.history.remember(li, sp, "interest", _small()._name(s, li, sp))
		return
	if d.get("claim", {}).get("p", "") == "likes":
		var taste: Array = _small().taste_in(d)
		if int(d.claim.get("who", sp.id)) != sp.id or taste.is_empty():
			return
		ctx.changed_mind = notes.has("likes") and notes.likes != taste[1]
		notes.likes = taste[1]
		if not taste[1]:
			li.mind.learned_interests.get(sp.id, []).erase(s)
		_adopt(sp, s, taste[1])
		return
	if d.i == "chat" and d.has("think"):
		_hear_thought(sp, li, d, s, notes, ctx, rec)


func _hear_thought(sp, li, d: Dictionary, s, notes: Dictionary, ctx: Dictionary, rec: Dictionary) -> void:
	var th: Dictionary = d.think
	var g := Small.sig(th)
	var before: float = 0.9 * ctx.fact if ctx.has("fact") else lean(li, s, th)
	var r: Dictionary = li.rel_to(sp.id)
	ctx.same_did = th.k == "did" and not th.get("not", false) and not d.has("heard") and before > 0.0
	if d.has("heard"):
		if int(d.heard) == li.id:
			_reminded(sp, li, s, th, ctx)
			return
		var quote := _notes(li, int(d.heard), s)
		if not quote.said.has(g):
			quote.said[g] = {"think": th.duplicate(true), "day": sim.day(), "via": sp.id}
	else:
		var old: Dictionary = notes.said.get(g, {})
		if not old.is_empty() and int(old.via) != sp.id:
			_check_messenger(sp, li, s, old, th, ctx)
			old = {}
		ctx.changed_mind = not old.is_empty() and old.think.get("not", false) != th.get("not", false)
		if ctx.changed_mind:
			li.add_affection(sp, -0.01, "changed their story")
		elif not old.is_empty():
			_old_joke(sp, li, s, th, ctx)
			return
		notes.said[g] = {"think": th.duplicate(true), "day": sim.day(), "via": sp.id}
	for need in ["fun", "social", "novelty"]:
		if li.mind.needs.has(need):
			li.mind.needs[need] = maxf(0.0, float(li.mind.needs[need]) - 0.05)
	ctx.agrees = before > 0.15
	ctx.differs = before < -0.15
	# Odd thoughts are funny to people who find things funny.
	var odd: bool = th.k in ["does", "like", "did", "want"]
	ctx.liked = li.tv("humour") * 0.6 + li.tv("imagination") * 0.3 + float(r.affection) * 0.2 - float(r.grudge) * 0.6 > (0.42 if odd else 0.65)
	_personal(sp, li, d, s, th, ctx)
	if Small.is_event(s) and (not d.has("heard") or th.k == "blame" and sim.by_id.has(int(d.heard))):
		_testimony(sp if not d.has("heard") else sim.by_id[int(d.heard)], li, s, th, before, ctx)
	if ctx.liked and odd and not d.has("heard"):
		_joke(sp, li, s, th)
	if not d.has("heard") and ctx.agrees and (Small.is_taste(s) or Small.is_person(s)):
		li.add_affection(sp, 0.01, "agreed with me")   # it is pleasant to be agreed with
	if not th.k in ["did", "want", "cause", "there"] + News.FACTS and not decides(li):
		_persuade(sp, li, d, s, th, before, ctx, rec)
	_taste(sp, li, d, s, ctx)
	sim.conversations.afterwards.heard(sp, li, d, s, th, ctx)
	if (ctx.liked or ctx.get("convinced", false) or ctx.agrees and th.k == "does") and not th.k in ["did", "want", "cause", "feel", "there"] + News.FACTS:
		_keep(li, s, th, int(d.get("heard", sp.id)), sp.id)


## Where somebody says they were, heard by one who was there, and what blame does to people.
func _testimony(sp, li, s, th: Dictionary, before: float, ctx: Dictionary) -> void:
	if th.k in News.FACTS:
		if _news().believe(li, s, th, sp):
			ctx.news = true
			ctx.differs = false
		elif ctx.differs and _news().saw(li, s):
			li.add_affection(sp, -0.03, "told me something I know is not so")
			li.mind.remember("%s told it wrong about %s." % [sp.short_name(), _news().name(s, null, null)], 0.45, [], [], [sp.id], -0.3)
	elif th.k == "there":
		ctx.agrees = before > 0.0 and not th.get("not", false)
		ctx.differs = false
		if _news().saw(li, s) and _news().was(sp, s, th.v) == th.get("not", false):
			ctx.not_there = not th.get("not", false)
			li.add_affection(sp, -0.03, "claimed something I know is not so")
			Why.shift(li, sp, "respect", clampf(float(li.rel_to(sp.id).respect) - 0.04, -1.0, 1.0), "claimed something I know is not so")
			li.mind.remember("%s was not honest about %s." % [sp.short_name(), _news().name(s, null, null)], 0.45, [], [], [sp.id], -0.3)
	elif th.k == "blame" and Small.is_person(th.thing) and not th.get("not", false) and not decides(li):
		var who := int(th.thing.who)
		if who == li.id:
			li.add_affection(sp, -0.05, "blamed me for something")
			li.mind.feel("anger", 0.15)
			ctx.differs = true
			ctx.liked = false
		elif who != sp.id and sim.by_id.has(who) and row_bad(s) and before + float(li.rel_to(sp.id).affection) * 0.4 > 0.1:
			li.add_grudge(sim.by_id[who], 0.04, "said to be to blame for " + _news().name(s, null, null))


## They had this from somebody else, and now hear it from the person themselves.
func _check_messenger(sp, li, s, old: Dictionary, th: Dictionary, ctx: Dictionary) -> void:
	var m = sim.by_id.get(int(old.via))
	if m == null or m == li:
		return
	if old.think.get("not", false) == th.get("not", false):
		li.add_affection(m, 0.02, "what they told me turned out true")   # so it was true
		return
	ctx.not_what_i_heard = true
	li.add_affection(m, -0.06, "what they told me was not so")
	li.mind.remember("%s told me something about %s that %s never said." % [m.short_name(), _small()._name(s, null, null), sp.short_name()], 0.5, [], [], [m.id], -0.3)


## Being told what others said you said.
func _reminded(sp, li, s, th: Dictionary, ctx: Dictionary) -> void:
	ctx.misquoted = not _ever_said(li, s, th)
	if ctx.misquoted:
		li.add_affection(sp, -0.01, "got my words wrong")
		return
	# Somebody who remembers what you said was listening.
	li.add_affection(sp, 0.02, "remembered what I said")
	ctx.agrees = true
	_old_joke(sp, li, s, th, ctx)


func _ever_said(p, s, th: Dictionary) -> bool:
	for o in heard:
		var h: Dictionary = heard[o].get(p.id, {}).get(Small.key(s), {}).get("said", {}).get(Small.sig(th), {})
		if not h.is_empty() and int(h.via) == p.id and h.think.get("not", false) == th.get("not", false):
			return true
	return false


## What is said about the listener, or about somebody they care for.
func _personal(sp, li, d: Dictionary, s, th: Dictionary, ctx: Dictionary) -> void:
	var v := Small.valence(th)
	if d.has("heard") and sim.by_id.has(int(d.heard)) and int(d.heard) != li.id:
		# The one who said it is to blame for it, not the one who passes it on.
		if Small.is_person(s) and int(s.who) == li.id or th.k == "blame" and Small.is_person(th.thing) and int(th.thing.who) == li.id:
			li.add_affection(sp, 0.01, "spoke of something that concerns me")
			sp = sim.by_id[int(d.heard)]
	if Small.is_person(s):
		var who: int = int(s.who)
		if who == li.id:
			li.add_affection(sp, 0.02 * v if v >= 0 or not ctx.liked else 0.0, "told me what they think of me")
			li.mind.feel("pride" if v > 0 else "shame", 0.05 * absf(v))
			ctx.about_me = v < 0
		elif who != sp.id:
			var fond := fondness(li, s)
			if absf(fond) > 0.25 and v != 0:
				li.add_affection(sp, 0.015 * v * signf(fond), "spoke of somebody I have feelings about")
			if v != 0 and not decides(li) and float(li.rel_to(sp.id).affection) > 0.0:
				li.add_affection(sim.by_id[who], 0.008 * v, "I heard about them from a friend")   # what friends say about people sticks a little
	var t = th.get("thing")
	if t != null and Small.is_person(t) and int(t.who) == li.id:
		var kind: float = fondness(li, s)
		if th.k == "better":
			kind = -0.4 if not th.get("not", false) else 0.4
		elif th.k == "cause":
			kind = 0.6 if th.v in ["miss", "smiled", "forgave", "thinking"] else 0.0
		elif th.k == "does":
			kind = 0.1
		if kind < 0.0 and li.tv("humour") > 0.55:
			ctx.liked = true
		else:
			li.add_affection(sp, 0.03 * kind, "we shared a thought")
			if kind < -0.2 and li.tv("pride") > 0.5:
				li.mind.feel("anger", 0.1)
				ctx.liked = false
				ctx.differs = true


## Moving somebody's opinion. A friend, a good reason and being the second one to say it all help.
func _persuade(sp, li, d: Dictionary, s, th: Dictionary, before: float, ctx: Dictionary, rec: Dictionary) -> void:
	var r: Dictionary = li.rel_to(sp.id)
	var push: float = 0.12 + 0.35 * float(r.affection) + 0.2 * float(r.respect) - 0.5 * float(r.grudge) - 0.15 * (li.tv("pride") - 0.4)
	var ideas: Array = rec.line.ideas
	var at: int = ideas.find(d)
	if at >= 0 and at + 1 < ideas.size() and ideas[at + 1].get("join", "") == "because":
		push += _reason(li, sp, ideas[at + 1])
	var g := Small.sig(th)
	for o in heard.get(li.id, {}):
		var h: Dictionary = heard[li.id][o].get(Small.key(s), {}).get("said", {}).get(g, {}) if o != sp.id else {}
		if not h.is_empty() and h.think.get("not", false) == th.get("not", false):
			push += 0.08   # everybody says so
	if push <= 0.0 or before >= 0.7:
		return
	var book: Dictionary = swayed.get_or_add(li.id, {})
	var k := Small.key(s) + "|" + g
	book[k] = clampf(float(book.get(k, 0.0)) + push * (-1.0 if th.get("not", false) else 1.0), -1.2, 1.2)
	if before < -0.1 and lean(li, s, th) > 0.05:
		ctx.convinced = true
		ctx.differs = false
		var words: String = _small().say(s, th, li, sp)
		li.mind.remember("%s talked me into it: %s." % [sp.short_name(), words], 0.45, [], [s] if Small.is_taste(s) else [], [sp.id], 0.2)
		sim.log_event("%s talks %s into something: %s." % [sim.link(sp), sim.link(li), _small().say(s, th, null, null)], false)


## How much a "because" helps.
func _reason(li, sp, why_idea: Dictionary) -> float:
	if why_idea.i == "chat" and why_idea.has("think"):
		return 0.25 if lean(li, why_idea.subject, why_idea.think) > 0.15 or why_idea.think.k == "did" else 0.04
	if why_idea.has("claim") and why_idea.claim.has("p"):
		return 0.3 if sim.conversations.facts.knows(li, why_idea.claim) >= 0.6 else 0.08
	return 0.05 if sp != null else 0.0


## Enough good words about frogs can make somebody start to love frogs.
func _taste(sp, li, d: Dictionary, s, ctx: Dictionary) -> void:
	var taste: Array = _small().taste_in(d)
	if taste.is_empty():
		return
	if li.mind.loves(s):
		if taste[1]:
			li.add_affection(sp, 0.02, "got me liking something")
		elif li.tv("humour") < 0.4:
			li.add_affection(sp, -0.01, "went on about something odd")   # not everybody can hear that about frogs
			ctx.liked = false
	elif not decides(li) and not li.mind.affinity.has(s):
		var pull: float = SWAY * (0.6 + float(li.rel_to(sp.id).affection)) * (1.0 if taste[1] else -1.0)
		li.mind.topic_op[s] = clampf(float(li.mind.topic_op.get(s, 0.0)) + pull, -0.5, 1.0)
		if li.mind.topic_op[s] > 0.6:
			li.mind.affinity[s] = {"kind": "love", "w": 0.5}
			var n: String = _small()._name(s, null, null)
			li.mind.remember("%s talked about %s until I liked %s too." % [sp.short_name(), n, n], 0.6, [], [s], [sp.id], 0.4)
			li.add_affection(sp, 0.05, "talked me into liking something")
			sim.log_event("%s has come to love %s, thanks to %s." % [sim.link(li), n, sim.link(sp)], false)


## What the player says they like becomes what their disciple likes.
func _adopt(p, id: String, likes: bool) -> void:
	if not decides(p) or p.mind.loves(id) == likes:
		return
	if likes:
		p.mind.affinity[id] = {"kind": "love", "w": 0.6}
	else:
		p.mind.affinity.erase(id)


func _keep(li, s, th: Dictionary, from: int, teller: int) -> void:
	if from == li.id or decides(li):
		return
	var mine: Array = spread.get_or_add(li.id, [])
	if mine.any(func(m): return Small.key(m.s) == Small.key(s) and Small.sig(m.think) == Small.sig(th)):
		return
	mine.push_front({"s": s, "think": th.duplicate(true), "from": from, "told": [from, teller]})
	if mine.size() > 6:
		mine.pop_back()


# ---------------------------------------------------------------- jokes only two people know

static func _pair(a: int, b: int) -> String:
	return "%d:%d" % [mini(a, b), maxi(a, b)]


func _joke(sp, li, s, th: Dictionary) -> void:
	var list: Array = jokes.get_or_add(_pair(sp.id, li.id), [])
	list.push_front({"s": s, "think": th.duplicate(true), "by": sp.id, "times": 1, "day": sim.day()})
	if list.size() > 4:
		list.sort_custom(func(a, b): return a.times > b.times or a.times == b.times and a.day > b.day)
		list.pop_back()


func _old_joke(sp, li, s, th: Dictionary, ctx: Dictionary) -> void:
	for j in jokes.get(_pair(sp.id, li.id), []):
		if Small.key(j.s) != Small.key(s) or Small.sig(j.think) != Small.sig(th):
			continue
		if j.day == sim.day():
			ctx.agrees = true
			return   # not twice on one day
		j.day = sim.day()
		j.times += 1
		ctx.injoke = true
		ctx.liked = true
		for d in [sp, li]:
			var o = li if d == sp else sp
			d.add_affection(o, 0.02, "we have an old joke")
			if d.mind.needs.has("fun"):
				d.mind.needs.fun = maxf(0.0, float(d.mind.needs.fun) - 0.1)
			if j.times == 3:
				d.mind.remember("%s and I have a joke of our own: %s." % [o.short_name(), _small().say(s, th, d, o, j.by)], 0.6, [], [], [o.id], 0.5)
		if j.times == 3:
			sim.log_event("%s and %s now have a joke nobody else understands." % [sim.link(sp), sim.link(li)], false)
		return


# ---------------------------------------------------------------- nicknames

func nick_of(p, id: int) -> String:
	return nicks.get(p.id, {}).get(id, {}).get("nick", "")


## A name sticks when it makes people laugh, and it spreads from mouth to mouth.
func named(sp, li, d: Dictionary, ctx: Dictionary) -> void:
	var who: int = int(d.person)
	nicks.get_or_add(sp.id, {})[who] = {"nick": d.nick, "from": sp.id}
	var r: Dictionary = li.rel_to(sp.id)
	if who == li.id:
		ctx.liked = li.tv("humour") * 0.7 + float(r.affection) * 0.6 - li.tv("pride") * 0.4 - float(r.grudge) > 0.12
		li.add_affection(sp, 0.03 if ctx.liked else -0.03, "gave me a nickname I like" if ctx.liked else "gave me a nickname I hate")
		li.mind.feel("joy" if ctx.liked else "anger", 0.12)
		li.mind.remember("%s calls me %s now." % [sp.short_name(), d.nick], 0.45, [], [], [sp.id], 0.3 if ctx.liked else -0.3)
		return
	ctx.liked = li.tv("humour") * 0.6 + float(r.affection) * 0.3 - maxf(0.0, fondness(li, {"who": who})) * 0.3 > 0.25
	if ctx.liked:
		_call(li, who, d.nick, sp.id)


## Anybody who hears a nickname used may start to use it.
func overheard(sp, li, text: String) -> void:
	for who in nicks.get(sp.id, {}):
		var n: Dictionary = nicks[sp.id][who]
		if who != li.id and nick_of(li, who) != n.nick and text.contains(n.nick) and li.tv("humour") + 0.3 * float(li.rel_to(sp.id).affection) > 0.45:
			_call(li, who, n.nick, sp.id)


func _call(p, who: int, nick: String, from: int) -> void:
	if decides(p) and nicks.get(p.id, {}).has(who):
		return
	nicks.get_or_add(p.id, {})[who] = {"nick": nick, "from": from}
	var users: int = nicks.keys().filter(func(o): return nicks[o].get(who, {}).get("nick", "") == nick).size()
	if users == 5 and sim.by_id.has(who):
		var them = sim.by_id[who]
		them.mind.remember("Everybody calls me %s." % nick, 0.6, [], [], [], 0.2 if them.tv("humour") > 0.45 else -0.4)
		sim.log_event("Half the temple now calls %s “%s”." % [sim.link(them), nick], true)


# ---------------------------------------------------------------- what they would do

## How likely this person is to do that, from the same traits that decide what they really do.
func would_score(p, e: Dictionary, id: String) -> float:
	var row := Small.piece("would", id)
	var v: float = _grain([p.id, e.e, id]) * 0.12
	for t in row.traits:
		v += float(row.traits[t]) * (p.tv(t) - 0.5)
	if e.has("who") and int(e.who) != p.id:
		var fond := fondness(p, {"who": int(e.who)})
		v += fond * float({"help": 0.5, "forgive": 0.5, "nobody": 0.4, "lie": 0.3, "ask_first": 0.3, "report": -0.4, "fight": -0.4, "revenge": -0.6, "everybody": -0.3, "laugh": -0.4, "nothing": -0.2, "cry": 0.3}.get(id, 0.0))
	return v


## What they would really do, and with polite true, what they would rather say.
func would(p, e: Dictionary, polite := false) -> String:
	var best := ""
	var top := -9.0
	for id in Small.piece("suppose", e.e).would:
		var v := would_score(p, e, id) + (0.6 * int(Small.piece("would", id).nice) if polite else 0.0)
		if v > top:
			top = v
			best = id
	return best


func would_answer(p, sp, e: Dictionary) -> Dictionary:
	var event: Dictionary = e.duplicate()
	for part in ["on", "ask"]:
		event.erase(part)
	var truth := would(p, event)
	var careful: bool = p.tv("honesty") < 0.45 and (sim.word.is_authority(sp) or float(p.rel_to(sp.id).affection) < 0.2)
	var said := would(p, event, true) if careful else truth
	var out := {"i": "would", "suppose": event, "would": said}
	if said != truth:
		out.mean = false
	return out


func _hear_would(sp, li, d: Dictionary, ctx: Dictionary) -> void:
	if d.has("heard"):
		ctx.misquoted = int(d.heard) == li.id and not _vowed_any(li.id, d)
		if int(d.heard) == li.id and not ctx.misquoted:
			li.mind.feel("shame", 0.15 if vowed_wrong(sp, li, d) else 0.0)
		return
	var mine := would(li, d.suppose)
	ctx.agrees = mine == d.would
	ctx.liked = d.would in ["laugh", "nothing", "cry"] and li.tv("humour") > 0.4
	li.add_affection(sp, 0.02 if ctx.agrees else 0.0, "imagined the same as I did")
	var row := Small.piece("would", d.would)
	var old := heard_vow(li.id, sp.id, d.suppose)
	ctx.changed_mind = not old.is_empty() and old.would != d.would
	vows.get_or_add(li.id, {}).get_or_add(sp.id, {})[_event_key(d.suppose)] = {"suppose": d.suppose.duplicate(true), "would": d.would, "day": sim.day(), "raised": false}
	var c := {"p": "is", "who": sp.id, "what": row.shows}
	if d.suppose.has("who") and int(d.suppose.who) == li.id:
		# It is about them. Now they know where they stand.
		li.add_affection(sp, 0.05 * int(row.nice), "told me what they would do about me")
		if int(row.nice) < 0:
			li.mind.feel("suspicion", 0.15)
	if row.shows != "" and not ctx.changed_mind and sim.conversations.facts.knows(li, c) == 0.0 and sim.conversations.hearing.credence(li, sp, c, d) >= 0.6:
		var b: Dictionary = sim.conversations.facts.believe(li, sp, c, not d.get("mean", true))
		b.merge({"source": "worked it out", "source_id": -1, "juicy": 0.1}, true)


func _vowed_any(who: int, d: Dictionary) -> bool:
	return vows.keys().any(func(o): return vows[o].get(who, {}).get(_event_key(d.suppose), {}).get("would", "") == d.would)


## Somebody who promised to be honest about a purse, and then stole.
func vowed_wrong(a, b, d: Dictionary) -> bool:
	var row := Small.piece("suppose", d.suppose.e)
	return row.about == "theft" and Small.piece("would", d.would).shows in ["honest", "calm"] and not _theft_by(a, b).is_empty()


func _theft_by(a, b) -> Dictionary:
	for c in sim.conversations.facts.known(a):
		if c.who == b.id and c.p == "did" and c.get("what", "") == "theft" and not c.get("not", false):
			return c
	return {}


# ---------------------------------------------------------------- bringing it up again

func _here(id: int) -> bool:
	var d = sim.by_id.get(id)
	return d != null and not d.dead and not d.gone


## Something a would like to talk about with b, and why it comes to mind.
func _topic_for(a, b, rng: RandomNumberGenerator):
	var news: Array = _news().fresh(a)
	if not news.is_empty() and rng.randf() < 0.4:
		return news[mini(rng.randi_range(0, news.size() - 1), rng.randi_range(0, news.size() - 1))]
	var roll := rng.randf()
	var known: Array = a.mind.interests_known_about(b.id).filter(Small.is_taste)
	var mine: Array = a.mind.favorite_topics().filter(Small.is_taste)
	if roll < 0.2 and not known.is_empty():
		return known[rng.randi_range(0, known.size() - 1)]
	if roll < 0.42 and not mine.is_empty():
		return mine[rng.randi_range(0, mini(mine.size(), 4) - 1)]
	if roll < 0.55:
		var people: Array = sim.cast.filter(func(d): return d != a and d != b and _here(d.id) and absf(fondness(a, {"who": d.id})) > 0.2)
		if not people.is_empty():
			return {"who": people[rng.randi_range(0, people.size() - 1)].id}
	if roll < 0.7:
		var own: Array = Small.rows("subjects").filter(func(r): return r.group == "own")
		return {"own": own[rng.randi_range(0, own.size() - 1)].id, "who": a.id}
	if roll < 0.82:
		return ["weather", "work", "training", "rest", "home", "food", "hall", "health"][rng.randi_range(0, 7)]
	if roll < 0.9:
		var rooms: Array = sim.map.rooms.keys()
		return {"place": rooms[rng.randi_range(0, rooms.size() - 1)]}
	var things: Array = Data.file("play").things.filter(func(t): return not t.id in Data.file("small_talk").doubles)
	return things[rng.randi_range(0, things.size() - 1)].id


## Lines a might start with, as [weight, [ideas]].
func openers(a, b, rng: RandomNumberGenerator) -> Array:
	var out := []
	var none := {"log": []}
	for i in 2:
		var s = _topic_for(a, b, rng)
		var th := thought(a, b, s, none)
		if not th.is_empty():
			var ideas := [{"i": "chat", "subject": s, "think": th}]
			if a.tv("sociability") > 0.55 and th.k in ["is", "better", "like"]:
				var more := because(a, b, ideas[0], none)
				if not more.is_empty() and not more.has("heard") and Small.sig(more.think) != Small.sig(th):
					more.join = "because"
					ideas.append(more)
			out.append([0.3 + 0.4 * a.tv("sociability"), ideas])
	# Heard about it, was not there, and here is somebody who was.
	for e in _news().fresh(a):
		if not _news().saw(a, e) and _news().saw(b, e):
			var q := question(e, a, b, none)
			if not q.is_empty() and not _question_key(q) in _notes(a, b.id, e).get("asks", []):
				out.append([0.35 + 0.5 * a.tv("curiosity"), [{"i": "ask", "topic": q}]])
				break
	var known: Array = a.mind.interests_known_about(b.id).filter(Small.is_taste)
	if not known.is_empty():
		var id: String = known[rng.randi_range(0, known.size() - 1)]
		var q := question(id, a, b, none, rng.randi_range(0, 2))
		if not q.is_empty() and not _question_key(q) in _notes(a, b.id, id).get("asks", []):
			out.append([0.25 + 0.4 * a.tv("curiosity"), [{"i": "ask", "topic": q}]])
		# Somebody else who likes the same.
		for d in sim.cast:
			if d != a and d != b and _here(d.id) and id in a.mind.interests_known_about(d.id) and not id in b.mind.interests_known_about(d.id):
				out.append([0.2 * a.tv("sociability"), [{"i": "inform", "claim": {"p": "likes", "who": d.id, "what": id}}]])
				break
	var mine: Array = a.mind.favorite_topics().filter(Small.is_taste)
	if not mine.is_empty():
		var id: String = mine[rng.randi_range(0, mini(mine.size(), 3) - 1)]
		if not id in b.mind.interests_known_about(a.id):
			out.append([0.3 * a.tv("sociability"), [{"i": "inform", "claim": {"p": "likes", "who": a.id, "what": id}}]])
	# Somebody they cannot stand, or cannot stop praising.
	var sore = null
	var dear = null
	for d in sim.cast:
		if d == a or d == b or not _here(d.id):
			continue
		var f := fondness(a, {"who": d.id})
		if f < -0.15 and (sore == null or f < fondness(a, {"who": sore.id})):
			sore = d
		if f > 0.35 and (dear == null or f > fondness(a, {"who": dear.id})):
			dear = d
	if sore != null:
		var th := thought(a, b, {"who": sore.id}, none, "is", -1)
		if not th.is_empty():
			out.append([0.9 * (1.1 - a.tv("kindness")) * (0.4 + a.tv("sociability")), [{"i": "chat", "subject": {"who": sore.id}, "think": th}]])
	if dear != null:
		var th := thought(a, b, {"who": dear.id}, none, "is", 1)
		if not th.is_empty():
			out.append([0.35 * a.tv("loyalty"), [{"i": "chat", "subject": {"who": dear.id}, "think": th}]])
	out.append_array(_again(a, b, rng))
	var events := Small.rows("suppose")
	var e: Dictionary = events[rng.randi_range(0, events.size() - 1)]
	var t := {"on": "suppose", "ask": "do", "e": e.id}
	if e.who:
		var people: Array = sim.cast.filter(func(d): return d != b and _here(d.id))
		# A question that names somebody comes from something the asker knows about them, when there is anything.
		var noted: Array = sim.conversations.facts.known(a).filter(func(k): return k.who != b.id and _here(k.who) and absf(sim.conversations.facts.valence(k)) > 0.1)
		var pick: int = rng.randi_range(0, people.size() - 1)
		t.who = int(noted[pick % noted.size()].who) if not noted.is_empty() else people[pick].id
		if e.id in ["elder_asks", "saw_steal"] and noted.is_empty():
			t.e = "duel"   # nobody asks that about an ordinary night
	if heard_vow(a.id, b.id, t).is_empty():
		out.append([0.15 + 0.3 * a.tv("curiosity") * a.tv("imagination"), [{"i": "ask", "topic": t}]])
	if a.tv("humour") > 0.5 and float(a.rel_to(b.id).affection) > 0.1 and not nicks.get(a.id, {}).has(b.id):
		var list := Small.rows("nicks")
		out.append([0.3 * a.tv("humour") * a.tv("imagination"), [{"i": "nickname", "person": b.id, "nick": list[rng.randi_range(0, list.size() - 1)].id}]])
	return out


## What a remembers from other talks: what b said, what others said, and the joke they share.
func _again(a, b, rng: RandomNumberGenerator) -> Array:
	var out := []
	for j in jokes.get(_pair(a.id, b.id), []):
		if j.day < sim.day() and told_me(a, b.id, j.s, j.think) and j.by == b.id:
			out.append([0.5 * a.tv("humour") + 0.3 * float(a.rel_to(b.id).affection), [{"i": "chat", "subject": j.s, "think": j.think.duplicate(true), "heard": b.id}]])
			break
	for m in spread.get(a.id, []):
		if b.id in m.told or not _here(m.from) or Small.is_person(m.s) and int(m.s.who) in [a.id, b.id]:
			continue
		var th: Dictionary = m.think.duplicate(true)
		if float(a.rel_to(m.from).grudge) > 0.3 and a.tv("honesty") < 0.4 and th.k != "does" and not th.get("not", false):
			th["not"] = true   # a story changes in an enemy's mouth
		out.append([0.55 * a.tv("sociability"), [{"i": "chat", "subject": m.s, "think": th, "heard": m.from}]])
		break
	# Something they said days ago that has not let go.
	var book: Dictionary = heard.get(a.id, {}).get(b.id, {})
	var keys: Array = book.keys()
	if not keys.is_empty():
		var n: Dictionary = book[keys[rng.randi_range(0, keys.size() - 1)]]
		if n.day < sim.day() and _small().exists(n.s) and not (Small.is_person(n.s) and int(n.s.who) == a.id):
			var q := question(n.s, a, b, {"log": []}, rng.randi_range(0, 2))
			if not q.is_empty() and not _question_key(q) in n.get("asks", []):
				out.append([0.2 + 0.4 * a.tv("curiosity"), [{"i": "ask", "topic": q}]])
	for v in vows.get(a.id, {}).get(b.id, {}).values():
		var line := {"i": "would", "suppose": v.suppose.duplicate(true), "would": v.would, "heard": b.id}
		if not v.raised and vowed_wrong(a, b, line):
			out.append([1.2 * a.tv("courage"), [line, {"i": "accuse", "claim": sim.conversations.pieces._bare(_theft_by(a, b)), "join": "but"}]])
			break
	return out


## Called when a line has really been said, so nobody passes the same thing on twice.
func passed_on(sp, li, d: Dictionary) -> void:
	if d.i == "would" and d.has("heard"):
		var v := heard_vow(sp.id, int(d.heard), d.suppose)
		if not v.is_empty():
			v.raised = true
	sim.conversations.afterwards.said(sp, li, d)
	if d.i != "chat" or not d.has("heard"):
		return
	for m in spread.get(sp.id, []):
		if Small.key(m.s) == Small.key(d.subject) and Small.sig(m.think) == Small.sig(d.think) and not li.id in m.told:
			m.told.append(li.id)


## Ways for the player to start, from what the two of them have talked about before.
func starters(p, li) -> Array:
	var out := []
	for j in jokes.get(_pair(p.id, li.id), []):
		if j.day < sim.day() and told_me(p, li.id, j.s, j.think):
			out.append({"i": "chat", "subject": j.s, "think": j.think.duplicate(true), "heard": li.id})
			break
	var subjects := []
	for n in heard.get(p.id, {}).get(li.id, {}).values():
		if _small().exists(n.s) and not Small.is_feeling(n.s) and not (Small.is_person(n.s) and int(n.s.who) == p.id):
			subjects.append([n.day, Small.key(n.s), n.s])
	subjects.sort_custom(func(a, b): return a[0] > b[0] or a[0] == b[0] and a[1] < b[1])
	var talked: Array = subjects.map(func(x): return x[2])
	for s in _news().fresh(p).slice(0, 2):
		if not talked.any(func(t): return Small.key(t) == Small.key(s)):
			talked.push_front(s)
	for id in p.mind.interests_known_about(li.id).filter(Small.is_taste):
		if not talked.any(func(t): return Small.key(t) == id):
			talked.append(id)
	for s in talked.slice(0, 3):
		var q := question(s, p, li, {"log": []})
		if not q.is_empty():
			out.append({"i": "ask", "topic": q})
	return out
