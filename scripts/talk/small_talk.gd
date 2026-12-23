extends RefCounted
## Small talk: frogs, home, bad knees, why somebody is sad (data/talk/small_talk.json).
##
## {i: chat, subject: frogs, remark: good0}   something said about a subject
## {i: ask, topic: {on: idea, what: frogs, ask: q1}}   a question about it
## A remark is good0-2, bad0-1, or an answer: 1a2 is the third answer to question 1.
##
## It matters: people remember who asked about the things they love and bring it up again later,
## and enough good words about frogs can make somebody start to love frogs.

const Data = preload("res://scripts/talk/talk_data.gd")
const LIFE := {"home": "home", "work": "work", "training": "training", "health": "health", "rest": "rest",
	"last_night": "rest", "food": "food", "faith": "faith", "hall": "hall", "wants": "wants", "next": "work"}
const SWAY := 0.12       # how far one remark moves somebody who has no opinion yet

var sim
var talked := {}         # listener -> {speaker -> {subject: {day, said: [remarks], likes: bool}}}


func _init(world) -> void:
	sim = world


static func subject(id) -> Dictionary:
	return Data.row("subjects", id, "small_talk")


static func is_taste(id) -> bool:
	return subject(id).get("group", "") == "topic"


## The player decides their own tastes, as they decide their own feelings.
func decides(p) -> bool:
	return p == sim.mode.player and not sim.mode.watch


# ---------------------------------------------------------------- what an idea is about

## The subject of something said, or "" when there is nothing to pick up on.
func subject_of(d: Dictionary) -> String:
	var c: Dictionary = d.get("claim", {})
	var id := ""
	if d.get("i", "") == "chat":
		id = str(d.get("subject", ""))
	elif d.get("i", "") == "share":
		id = str(d.get("feeling", ""))
	elif d.get("i", "") == "ask" and d.get("topic", {}).get("on", "") == "idea":
		id = str(d.topic.what)
	elif c.get("p", "") == "likes" and c.get("what") is String:
		id = c.what
	elif c.get("p", "") == "wants":
		id = "wants"
	elif c.get("p", "") == "feels":
		id = str(c.get("what", ""))
	elif str(c.get("key", "")).begins_with("me:"):
		id = LIFE.get(str(c.key).get_slice(":", 2), "")
	return id if not subject(id).is_empty() else ""


## [subject, likes it] when this says what the speaker likes, or [].
func taste_in(d: Dictionary) -> Array:
	var id := subject_of(d)
	if not is_taste(id):
		return []
	if d.i == "chat":
		return [id, not str(d.get("remark", "")).begins_with("bad")]
	if d.get("claim", {}).get("p", "") == "likes":
		return [id, not d.claim.get("not", false)]
	return []


# ---------------------------------------------------------------- the drop-downs

## Everything there is to talk about. Why somebody feels a certain way only comes up once they said so.
func subjects(target: Dictionary) -> Array:
	var now := subject_of(target)
	var out := []
	for s in Data.file("small_talk").subjects:
		if s.group != "feeling" or s.id == now:
			out.append([sim.conversations.words.cap(s.name), s.id])
	return out


func remarks(id) -> Array:
	var s := subject(id)
	if s.is_empty():
		return []
	var out := []
	for i in s.good.size():
		out.append([s.good[i], "good%d" % i])
	for i in s.bad.size():
		out.append([s.bad[i], "bad%d" % i])
	for q in s.asks.size():
		for i in s.asks[q].a.size():
			out.append([s.asks[q].a[i], "%da%d" % [q, i]])
	return out


func questions(id) -> Array:
	var s := subject(id)
	if s.is_empty():
		return []
	var out := [["What is good about it", "why_like"]] if s.group != "feeling" else [["Why they feel like that", "why_like"]]
	if not s.bad.is_empty():
		out.append(["What is bad about it", "why_not"])
	for q in s.asks.size():
		out.append([s.asks[q].q, "q%d" % q])
	return out


## "I like it" and "I do not", when that is what the talk is about.
func tastes(p, target: Dictionary) -> Array:
	var id := subject_of(target)
	if not is_taste(id):
		return []
	return [{"p": "likes", "who": p.id, "what": id}, {"p": "likes", "who": p.id, "what": id, "not": true}]


## Did this person just say the opposite of what they told p before?
func changed(p, sp, id: String) -> bool:
	return talked.get(p.id, {}).get(sp.id, {}).get(id, {}).get("changed", false)


# ---------------------------------------------------------------- the words

func remark_words(id, remark: String) -> String:
	var s := subject(id)
	if remark.begins_with("good"):
		return s.good[int(remark.trim_prefix("good"))]
	if remark.begins_with("bad"):
		return s.bad[int(remark.trim_prefix("bad"))]
	return s.asks[int(remark.get_slice("a", 0))].a[int(remark.get_slice("a", 1))]


func ask_words(id, ask: String) -> String:
	var s := subject(id)
	if ask.begins_with("q"):
		return s.asks[int(ask.trim_prefix("q"))].q
	if s.group == "feeling":
		return "Why are you %s?" % str(s.name).trim_prefix("feeling ")
	return ("What do you like about *?" if ask == "why_like" else "What do you have against *?").replace("*", s.name)


# ---------------------------------------------------------------- choosing what to say

func _log_has(s: Dictionary, test: Callable) -> bool:
	return s.get("log", []).any(func(r): return r.line.ideas.any(test))


func _said_before(p, sp, id: String, remark: String, s: Dictionary) -> bool:
	return _log_has(s, func(d): return d.i == "chat" and d.get("subject", "") == id and d.get("remark", "") == remark) \
		or remark in talked.get(sp.id, {}).get(p.id, {}).get(id, {}).get("said", [])


## Does this person speak well of it?
func fond(p, id: String) -> bool:
	if is_taste(id):
		return p.mind.loves(id) or (p.mind.affinity_of(id) >= 0.0 and posmod(hash([p.id, id]), 3) == 0)
	return p.tv("kindness") + p.tv("diligence") + 0.01 * posmod(hash([p.id, id]), 60) > 1.1


## One remark they have not made to this person yet, "" when they have nothing left to say.
func remark(p, sp, id: String, s: Dictionary, good = null) -> String:
	var row := subject(id)
	if row.is_empty():
		return ""
	var kind: String = "good" if (fond(p, id) if good == null else good) or row.bad.is_empty() else "bad"
	var n: int = row[kind].size()
	for i in n:
		var r := "%s%d" % [kind, posmod(hash([p.id, id]) + i, n)]
		if not _said_before(p, sp, id, r, s):
			return r
	return ""


## Their answer to a question about a subject. Each person has their own, and it stays the same.
func answer(p, sp, q: Dictionary, s: Dictionary) -> Dictionary:
	var id := str(q.what)
	var r := ""
	if str(q.ask).begins_with("q"):
		var k := int(str(q.ask).trim_prefix("q"))
		r = "%da%d" % [k, posmod(hash([p.id, id, k]), subject(id).asks[k].a.size())]
	else:
		r = remark(p, sp, id, s, q.ask == "why_like")
	return {"i": "chat", "subject": id, "remark": r} if r != "" else {}


## The nth question about this subject that nobody has asked in this talk.
func question(id: String, s: Dictionary, nth := 0) -> Dictionary:
	for k in subject(id).get("asks", []).size():
		var ask := "q%d" % k
		if _log_has(s, func(d): return d.i == "ask" and d.topic.get("what", "") is String and d.topic.get("what", "") == id and d.topic.ask == ask):
			continue
		if nth == 0:
			return {"on": "idea", "what": id, "ask": ask}
		nth -= 1
	return {}


func why(t: Dictionary, s: Dictionary) -> Dictionary:
	var id := subject_of(t)
	if id == "":
		return {}
	var taste := taste_in(t)
	var ask: String = "why_like" if taste.is_empty() or taste[1] else "why_not"
	if t.i == "chat" or _log_has(s, func(d): return d.i == "ask" and d.topic.get("on", "") == "idea" and d.topic.what == id and d.topic.ask == ask):
		return {}
	return {"on": "idea", "what": id, "ask": ask}


## What p would say of their own taste after hearing somebody else's: the same, or the opposite.
func own_taste(p, sp, t: Dictionary, same: bool, s: Dictionary):
	var taste := taste_in(t)
	if t.get("i", "") == "ask" and t.topic.get("on", "") == "idea" and t.topic.ask == "love_it" and is_taste(t.topic.what):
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


# ---------------------------------------------------------------- how it lands

func _notes(li, sp, id: String) -> Dictionary:
	return talked.get_or_add(li.id, {}).get_or_add(sp.id, {}).get_or_add(id, {"day": 0, "said": []})


func hear(sp, li, d: Dictionary, ctx: Dictionary) -> void:
	var id := subject_of(d)
	if id == "" or d.i == "share":
		return
	var notes := _notes(li, sp, id)
	var first: bool = notes.day != sim.day()
	notes.day = sim.day()
	var loves: bool = is_taste(id) and li.mind.loves(id)
	if d.i == "ask":
		# Somebody who asks about the thing you love is good company, and asking twice is not only manners.
		if loves:
			li.add_affection(sp, 0.03 if first else 0.01)
			notes.questions = int(notes.get("questions", 0)) + 1
			if notes.questions == 2:
				sim.conversations.history.remember(li, sp, "interest", subject(id).name)
		return
	var taste := taste_in(d)
	if d.get("claim", {}).get("p", "") == "likes":
		notes.changed = notes.has("likes") and notes.likes != taste[1]
		ctx.changed_mind = notes.changed
		notes.likes = taste[1]
		if not taste[1]:
			li.mind.learned_interests.get(sp.id, []).erase(id)
		_adopt(sp, id, taste[1])
		return
	if d.i != "chat" or d.remark in notes.said:
		return
	notes.said.append(d.remark)
	ctx.liked = li.tv("humour") > 0.4 or loves
	for need in ["fun", "social"]:
		if li.mind.needs.has(need):
			li.mind.needs[need] = maxf(0.0, float(li.mind.needs[need]) - 0.05)
	if taste.is_empty():
		return
	if loves:
		if taste[1]:
			li.add_affection(sp, 0.02)
		elif li.tv("humour") < 0.4:
			li.add_affection(sp, -0.01)   # not everybody can hear that about frogs
			ctx.liked = false
	elif not decides(li) and not li.mind.affinity.has(id):
		var pull: float = SWAY * (0.6 + float(li.rel_to(sp.id).affection)) * (1.0 if taste[1] else -1.0)
		li.mind.topic_op[id] = clampf(float(li.mind.topic_op.get(id, 0.0)) + pull, -0.5, 1.0)
		if li.mind.topic_op[id] > 0.6:
			li.mind.affinity[id] = {"kind": "love", "w": 0.5}
			li.mind.remember("%s talked about %s until I liked %s too." % [sp.short_name(), subject(id).name, subject(id).name], 0.6, [], [id], [sp.id], 0.4)
			li.add_affection(sp, 0.05)
			sim.log_event("%s has come to love %s, thanks to %s." % [sim.link(li), subject(id).name, sim.link(sp)], false)


## What the player says they like becomes what their disciple likes.
func _adopt(p, id: String, likes: bool) -> void:
	if not decides(p) or p.mind.loves(id) == likes:
		return
	if likes:
		p.mind.affinity[id] = {"kind": "love", "w": 0.6}
	else:
		p.mind.affinity.erase(id)


# ---------------------------------------------------------------- bringing it up again

## Lines a might start with, as [weight, idea].
func openers(a, b, rng: RandomNumberGenerator) -> Array:
	var out := []
	var none := {"log": []}
	var known: Array = a.mind.interests_known_about(b.id).filter(func(t): return is_taste(t))
	if not known.is_empty():
		var id: String = known[rng.randi_range(0, known.size() - 1)]
		var asked: Array = _notes(a, b, id).get_or_add("asks", [])
		for q in subject(id).asks.size():
			if not q in asked:
				out.append([0.25 + 0.4 * a.tv("curiosity"), {"i": "ask", "topic": {"on": "idea", "what": id, "ask": "q%d" % q}}])
				break
		if a.mind.loves(id):
			var r := remark(a, b, id, none, true)
			if r != "":
				out.append([0.3 + 0.4 * a.tv("sociability"), {"i": "chat", "subject": id, "remark": r}])
		# Somebody else who likes the same.
		for d in sim.cast:
			if d != a and d != b and not d.dead and not d.gone and id in a.mind.interests_known_about(d.id) and not id in b.mind.interests_known_about(d.id):
				out.append([0.3 * a.tv("sociability"), {"i": "inform", "claim": {"p": "likes", "who": d.id, "what": id}}])
				break
	var mine: Array = a.mind.favorite_topics().filter(func(t): return is_taste(t))
	if not mine.is_empty():
		var id: String = mine[rng.randi_range(0, mini(mine.size(), 3) - 1)]
		if not id in b.mind.interests_known_about(a.id):
			out.append([0.3 * a.tv("sociability"), {"i": "inform", "claim": {"p": "likes", "who": a.id, "what": id}}])
		var r := remark(a, b, id, none, true)
		if r != "":
			out.append([0.45 * a.tv("sociability"), {"i": "chat", "subject": id, "remark": r}])
	var life: Array = ["weather", "work", "training", "rest", "home"]
	var about: String = life[rng.randi_range(0, life.size() - 1)]
	var r := remark(a, b, about, none)
	if r != "":
		out.append([0.2 * a.tv("sociability"), {"i": "chat", "subject": about, "remark": r}])
	return out


func asked(sp, li, d: Dictionary) -> void:
	if d.i == "ask" and d.topic.get("on", "") == "idea" and str(d.topic.ask).begins_with("q"):
		var list: Array = _notes(sp, li, d.topic.what).get_or_add("asks", [])
		if not int(str(d.topic.ask).trim_prefix("q")) in list:
			list.append(int(str(d.topic.ask).trim_prefix("q")))
