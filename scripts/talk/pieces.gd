extends RefCounted
## What can go in each slot of a line, for whoever is speaking. The player's drop-downs, the reply
## shortcuts and every disciple's own lines are all checked against this one list, so nobody can
## say something the player could not have built by hand.
##
## A line:  {ideas: [idea, ...up to 3], tone: 0-2, volume: 0-2, all: true when said to everybody}
## An idea: {i: intent, join: "and|but|because|if|else", re: {n, k} what it answers, <slot>: value,
##           mean: false when it is not sincere, secret: true, behalf: id of who it speaks for}

const Learning = preload("res://scripts/kungfu/learning.gd")
const Data = preload("res://scripts/talk/talk_data.gd")
const MindData = preload("res://scripts/mind/mind_data.gd")
const Play = preload("res://scripts/talk/play.gd")
const JOINS := [["and", "and"], ["but", "but"], ["because", "because"], ["if", "if"], ["or else", "else"]]
const MEANT := ["promise", "swear", "accept", "offer", "bargain", "praise", "thank", "apologize", "forgive", "comfort",
	"encourage", "flirt", "declare", "invite", "share", "greet", "threaten", "plead", "boast", "would"]
const CARRIED := ["request", "invite", "inform", "ask", "apologize", "thank", "praise", "warn", "declare", "threaten", "goodbye"]
const DARK := ["mockery", "broken", "betrayed", "deceit", "missed", "insulted"]
const TOOLS := ["bucket", "broom", "rake", "hatchet", "hoe", "trowel", "pruners"]

var sim
var facts
var words


func _init(world, f, w) -> void:
	sim = world
	facts = f
	words = w


func _small():
	return sim.conversations.small


func _opinions():
	return sim.conversations.opinions


func _play():
	return sim.conversations.play


## Somebody answered a riddle or gave up, so the solution can be told.
static func _riddle_told(target: Dictionary) -> bool:
	return target.get("i", "") == "inform" and (target.claim.get("p", "") == "answer" or target.claim.get("what", "") in ["dunno", "right"])


func grown(a, b) -> bool:
	return a != null and b != null and a.age >= 18 and b.age >= 18


# ---------------------------------------------------------------- intents

func intents(sp, li, target: Dictionary) -> Array:
	return Data.intents().filter(func(i): return allowed(i.id, sp, li, target)).map(func(i): return [i.label, i.id])


func allowed(id: String, sp, li, target: Dictionary) -> bool:
	var it := Data.intent(id)
	if it.is_empty() or (it.get("adult", false) and not grown(sp, li)):
		return false
	if id == "reject":
		return target.get("i", "") in ["flirt", "declare", "invite"]
	return not it.get("reply", false) or not target.is_empty()


# ---------------------------------------------------------------- people, things

func known_people(sp) -> Array:
	return sim.cast.filter(func(d): return d != sp and not d.dead and not d.gone)


static func _here(li) -> String:
	return li.short_name() + " (talking to you)"


## The listener is always at the top, by name: in a menu, "you" is the player.
func people(sp, li, me := false, you := true) -> Array:
	var out := []
	if you and li != null and li != sp:
		out.append([_here(li), li.id])
	if me:
		out.append(["Yourself", sp.id])
	for d in known_people(sp):
		if d != li:
			out.append([d.short_name(), d.id])
	return out


func items(sp) -> Array:
	var names := {}
	for it in sp.items:
		names[it.name] = true
	if sp.carrying != null:
		names[sp.carrying.name] = true
	for item_id in sp.suspects:
		var it = sim.crime._item_by_id(int(item_id))
		if it != null:
			names[it.name] = true
	for c in facts.known(sp):
		var inc: Dictionary = sim.word.incident_by_id(int(str(c.key).get_slice(":", 1))) if str(c.key).begins_with("incident:") else {}
		if inc.get("extra", {}).has("item_id"):
			names[sim.crime._item_by_id(int(inc.extra.item_id)).name] = true
	return names.keys()


# ---------------------------------------------------------------- the fields of an idea

func _field(path: Array, label: String, rows: Array, value, needed := true) -> Dictionary:
	return {"path": path, "label": label, "rows": rows, "value": value, "needed": needed}


static func at(d, path: Array):
	for p in path:
		if not (d is Dictionary) or not d.has(p):
			return null
		d = d[p]
	return d


static func put(d: Dictionary, path: Array, value) -> void:
	var node := d
	for p in path.slice(0, -1):
		node = node.get_or_add(p, {})
	if value == null:
		node.erase(path.back())
	else:
		node[path.back()] = value.duplicate(true) if value is Dictionary else value


## Saves turn 0.0 into 0, so numbers are compared as numbers.
static func _equal(a, b) -> bool:
	if (a is int or a is float) and (b is int or b is float):
		return is_equal_approx(a, b)
	if a is Dictionary and b is Dictionary:
		return a.size() == b.size() and a.keys().all(func(k): return b.has(k) and _equal(a[k], b[k]))
	return typeof(a) == typeof(b) and a == b


## Same thing chosen, whatever was changed about how it is known.
func _same(a, b) -> bool:
	if not (a is Dictionary and b is Dictionary):
		return _equal(a, b)
	for k in b:
		if k in ["src", "via", "not", "where", "when"]:
			continue
		if not a.has(k) or not _equal(a[k], b[k]):
			return false
	return true


func fields(d: Dictionary, sp, li, target := {}, prefix: Array = []) -> Array:
	var out := []
	var it := Data.intent(d.get("i", ""))
	if it.is_empty():
		return out
	for s in it.needs:
		_slot(out, d, s, sp, li, target, prefix, true)
	for s in it.opt:
		if d.has(s) or s in Play.EXTRA and (s == Play.EXTRA[0] or d.has(Play.EXTRA[Play.EXTRA.find(s) - 1])):
			_slot(out, d, s, sp, li, target, prefix, false)
	if d.has("behalf"):
		out.append(_field(prefix + ["behalf"], "Speak for somebody else", people(sp, li, false, false), d.behalf, false))
	if can_pretend(d, sp):
		out.append(_field(prefix + ["mean"], "Do you mean it?", [["Yes", true], ["No, I am only saying it", false]], d.get("mean", true), false))
	return out


func can_pretend(d: Dictionary, sp) -> bool:
	if d.i in MEANT:
		return true
	for s in ["claim", "mydeed", "mine"]:
		if d.has(s) and d[s].get("who", -1) == sp.id and d[s].get("p", "") in facts.INNER:
			return true
	return false


## Optional pieces that are not on the line yet.
func extras(d: Dictionary, sp, li, prefix: Array = []) -> Array:
	var out := []
	for s in Data.intent(d.get("i", "")).get("opt", []):
		if not d.has(s) and not s in Play.EXTRA:   # embellishments are always on show
			var row = first(d, s, sp, li)
			if row != null:
				out.append([Data.file("pieces").slots[s], s])
	if d.get("i", "") in CARRIED and not d.has("behalf") and prefix.is_empty():
		out.append(["Speak for somebody else", "behalf"])
	return out


## A sensible first value, so adding an optional piece never leaves a hole.
func first(d: Dictionary, s: String, sp, li):
	if s == "behalf":
		return people(sp, li, false, false).front()[1] if not people(sp, li, false, false).is_empty() else null
	var tmp := []
	var copy := d.duplicate(true)
	copy.erase(s)
	_slot(tmp, copy, s, sp, li, {}, [], false)
	if tmp.is_empty() or tmp.front().rows.is_empty():
		return null
	put(copy, [s], null)
	for i in 6:   # fill nested fields (who, when...) the same way
		var row = []
		_slot(row, copy, s, sp, li, {}, [], false)
		var open := row.filter(func(f): return f.needed and f.value == null or f.path == [s] and f.value == null)
		if open.is_empty():
			break
		if open.front().rows.is_empty():
			return null
		put(copy, open.front().path, open.front().rows.front()[1])
	return copy.get(s)


func _slot(out: Array, d: Dictionary, s: String, sp, li, target: Dictionary, prefix: Array, needed: bool) -> void:
	var label: String = Data.file("pieces").slots[s]
	var path := prefix + [s]
	var value = d.get(s)
	match s:
		"claim", "mydeed", "mine":
			_claim(out, d, s, sp, li, target, prefix, needed)
		"act", "do", "choice", "tried", "get", "condition":
			_act(out, d, s, li, sp, sp, li, prefix, needed, s in ["do", "choice", "tried"])
		"give":
			_act(out, d, s, sp, li, sp, li, prefix, needed, false)
		"outing":
			_act(out, d, s, li, sp, sp, li, prefix, needed, false)
		"topic":
			var rows := _topics(sp, li, target)
			var shown = value
			if value is Dictionary:
				shown = value.duplicate()
				for part in ["ask", "with", "thing"]:
					shown.erase(part)
				if value.on == "suppose":
					shown = {"on": "suppose", "ask": "do"}
			out.append(_field(path, label, rows, shown, needed))
			if value is Dictionary and value.on == "suppose":
				_more(out, path, _small().suppose_fields(value, sp, li))
			elif value is Dictionary:
				var about = _small().topic_subject({"on": value.on, "what": value.get("what"), "who": value.get("who", -1), "ask": "is"})
				out.append(_field(path + ["ask"], "What you want to know", _facets(value, sp, li) + (_small().asks(about, li) if about != null else []), value.get("ask"), needed))
				_more(out, path, _small().ask_fields(value, sp, li))
		"subject":
			out.append(_field(path, label, _small().subjects(sp, li, target), value, needed))
		"think":
			_more(out, path, _small().thought_fields(d, sp, li))
		"nick":
			out.append(_field(path, label, _small().rows("nicks").map(func(r): return [words.cap(r.label), r.id]), value, needed))
		"suppose":
			_more(out, prefix, _small().would_fields(d, sp, li))
		"would":
			pass   # comes with the imagined thing it answers
		"danger":
			var rows: Array = Data.rows("dangers").map(func(r): return [r.label, {"d": r.id}])
			for c in facts.known(sp):
				if facts.valence(c) < 0.0:
					rows.append([words.menu_claim(c, sp), _bare(c)])
			_with_who(out, path, label, rows, value, needed, sp, li, "d", ["person"])
		"harm":
			var rows: Array = Data.rows("harms").map(func(r): return [r.label, {"h": r.id}])
			for c in facts.known(sp):
				if c.who == li.id:
					rows.append(["I will tell everybody: " + words.plain_clause(words._flat(c), sp, null), {"h": "claim", "claim": _bare(c)}])
			out.append(_field(path, label, rows, value, needed))
		"for":
			out.append(_field(path, label, _merits(d, sp, li), value, needed))
		"wrong":
			out.append(_field(path, label, _wrongs(d.i, sp, li), value, needed))
		"trouble", "problem":
			out.append(_field(path, label, _troubles(s == "problem", sp, li), value, needed))
		"about":
			var rows := [["The work", {"k": "other", "what": "work"}], ["The food", {"k": "other", "what": "food"}], ["Not sleeping enough", {"k": "other", "what": "rest"}]]
			rows += people(sp, li).map(func(r): return [r[0], {"k": "person", "who": r[1]}])
			rows += facts.known(sp).map(func(c): return [words.menu_claim(c, sp), {"k": "claim", "claim": _bare(c)}])
			if d.i == "share":
				rows += _topic_rows().map(func(r): return [words.cap(r[0]), {"k": "topic", "what": r[1]}])
				var road: Dictionary = sim.conversations.threads.returns.get(sp.id, {})
				if not road.is_empty():
					rows.push_front(["The escort journey", {"k": "escort", "text": sim.conversations.threads.road_words(sp, li)}])
			out.append(_field(path, label, rows, value, needed))
		"person":
			out.append(_field(path, label, people(sp, li, true, d.i == "nickname"), value, needed))
		"witness":
			out.append(_field(path, label, people(sp, li, false, false), value, needed))
		"proof":
			var rows := [["I saw it myself", {"k": "saw"}]]
			rows += people(sp, li, false, false).map(func(r): return ["%s told me" % r[0].get_slice(" (", 0), {"k": "told", "who": r[1]}])
			rows += _held(sp).map(func(n): return ["Show the %s" % n, {"k": "item", "name": n}])
			out.append(_field(path, label, rows, value, needed))
		"target":
			var rows := people(sp, li, true).map(func(r): return [r[0], {"k": "person", "who": r[1]}])
			rows.append(["The temple food", {"k": "food"}])
			rows += _topic_rows().map(func(r): return [words.cap(r[0]), {"k": "topic", "what": r[1]}])
			out.append(_field(path, label, rows, value, needed))
		"memory":
			out.append_array(_play().fields(s, value, sp, li, path, label, _memories(sp), needed))
		"embroider", "embroider2", "embroider3":
			out.append_array(_play().fields(s, value, sp, li, path, label, [], needed))
		"riddle":
			out.append_array(_play().fields(s, value, sp, li, path, label, Data.rows("riddles").map(func(r): return [r.label, r.id]), needed))
		"heard":
			out.append(_field(path, label, people(sp, li, false, d.i != "story"), value, needed))
		"cause", "plan", "motion":
			var list: String = {"cause": "causes", "plan": "plans", "motion": "motions"}[s]
			var rows: Array = Data.rows(list).map(func(r): return [r.label, {"id": r.id}])
			var need_who: Array = Data.rows(list).filter(func(r): return "{who}" in r.words).map(func(r): return r.id)
			_with_who(out, path, label, rows, value, needed, sp, li, "id", need_who)
		"item":
			out.append(_field(path, label, _held(sp).map(func(n): return [n, {"name": n}]), value, needed))
		"flaw":
			out.append(_field(path, label, Data.rows("flaws").map(func(r): return [r.label, r.id]), value, needed))
		"skill", "swear_on", "name", "stop", "contest", "stakes", "admire", "how", "how_gently", "feeling", "wager", "verdict", "gesture", "warmth", "penalty", "reason", "when":
			var list: String = {"skill": "skills", "swear_on": "swears", "name": "names", "stop": "stops", "contest": "contests", "admire": "looks",
				"how": "plainly", "how_gently": "gently", "feeling": "feelings", "wager": "wagers", "verdict": "verdicts",
				"gesture": "gestures", "penalty": "penalties", "reason": "reasons", "when": "deadlines"}.get(s, s)
			var rows: Array = Data.rows(list)
			if not (sp.age >= 18 and li.age >= 18):
				rows = rows.filter(func(r): return not r.id in ["in_love", "love", "blush", "flirt"])
			out.append(_field(path, label, rows.map(func(r): return [words.cap(r.label), r.id]), value, needed))
		"meet_again":
			out.append(_field(path, label, [["At the evening meal", "meal"], ["Tomorrow", "tomorrow"]], value, needed))
		"who_does":
			if Data.row("plans", str(d.get("plan", {}).get("id", ""))).has("you"):
				out.append(_field(path, label, [[_here(li), "you"], ["Yourself", "me"]], value, needed))
		"meet_at":
			if d.get("plan", {}).has("id"):
				out.append(_field(path, label, sim.conversations.ventures.times(d.plan.id, sp, li).map(func(m): return [sim.conversations.threads.time_label(m), int(m)]), value, needed))
		"too":
			if not _opinions().tastes(sp, target).is_empty():
				out.append(_field(path, label, [["Yes", true]], value, needed))
		"show":
			out.append(_field(path, label, [["Yes, so they learn half as much again", true]], value, needed))
		"secret", "cost":
			out.append(_field(path, label, [["Yes", true]], value, needed))


func _more(out: Array, path: Array, list: Array) -> void:
	for f in list:
		out.append(_field(path + f[0], f[1], f[2], f[3], f[4]))


func _with_who(out: Array, path: Array, label: String, rows: Array, value, needed: bool, sp, li, key: String, kinds: Array) -> void:
	var shown = value
	if value is Dictionary and value.get(key, "") in kinds:
		shown = {key: value[key]}
	out.append(_field(path, label, rows, shown, needed))
	if value is Dictionary and value.get(key, "") in kinds:
		out.append(_field(path + ["who"], "Who", people(sp, li, false, key != "d"), value.get("who"), needed))


func _bare(c: Dictionary) -> Dictionary:
	var out := c.duplicate()
	for part in ["src", "via"]:
		out.erase(part)
	return out


func _held(p) -> Array:
	var out := []
	var hand = sim.gear.hand_of(p)
	if hand != null:
		out.append(hand.name)
	if p.carrying != null:
		out.append(p.carrying.name)
	for it in p.items:
		if it.location == "worn" and not it.name in out:
			out.append(it.name)
	return out


func _topic_rows() -> Array:
	var names: Dictionary = MindData.personality()["topics"]
	return names.keys().map(func(k): return [names[k], k])


func _topics(sp, li, target: Dictionary) -> Array:
	var rows := []
	if not target.is_empty():
		rows.append(["What they just said", {"on": "line"}])
	rows.append([_here(li), {"on": "person", "who": li.id}])
	rows.append(["The temple", {"on": "temple"}])
	rows.append(["Yourself", {"on": "person", "who": sp.id}])
	for r in people(sp, li, false, false):
		rows.append([r[0], {"on": "person", "who": r[1]}])
	for n in items(sp):
		rows.append(["The " + n, {"on": "item", "what": n}])
	for id in sim.map.rooms:
		rows.append([words.cap(words.place(id)), {"on": "place", "what": id}])
	rows.append(["What if…", {"on": "suppose", "ask": "do"}])
	for r in _small().subjects(sp, li, target):
		if not _small().is_person(r[1]):
			rows.append([r[0], {"on": "idea", "what": r[1]}])
	return rows


func _facets(t: Dictionary, sp, li) -> Array:
	var out := []
	for f in Data.rows("facets"):
		if t.on == "idea" and not _small().is_taste(t.what):
			break   # whether somebody likes it only makes sense for a taste
		var fits: bool = f.on == t.on or (f.on == "other" and t.on == "person" and int(t.who) != li.id and int(t.who) != sp.id)
		if t.on == "person":
			var who = sim.by_id.get(int(t.who))
			if int(t.who) == sp.id and not f.id in ["seen"]:
				fits = false
			if f.id == "loves" and not (grown(sp, li) and who != null and who.age >= 18):
				fits = false
			if f.id == "think_me" and int(t.who) == sp.id:
				fits = false
		if fits:
			out.append([words.cap(f.label), f.id])
	return out


# ---------------------------------------------------------------- claims

func _claim(out: Array, d: Dictionary, s: String, sp, li, target: Dictionary, prefix: Array, needed: bool) -> void:
	var path := prefix + [s]
	var c = d.get(s)
	var made: bool = c is Dictionary and c.get("made", false)
	var rows := _claims(d.i, s, sp, li, target)
	var shown = c
	var custom := {"made": true} if s == "claim" or s == "danger" else {"made": true, "p": "did", "who": sp.id}
	if made:
		shown = custom
	elif c is Dictionary:
		for r in rows:
			if _same(c, r[1]):
				shown = r[1]
	rows.append(["Build my own statement…", custom])
	out.append(_field(path, Data.file("pieces").slots[s], rows, shown, needed))
	if not (c is Dictionary) or c.get("p", "") == "stock":
		return
	if made:
		if s in ["mydeed", "mine"]:
			pass
		else:
			out.append(_field(path + ["who"], "Who it is about", people(sp, li, d.i != "accuse"), c.get("who"), needed))
			var kinds: Array = Data.rows("preds").filter(func(r): return d.i in ["inform", "check", "interrogate", "deny"] or r.id in ["did", "is"]).map(func(r): return [r.label, r.id])
			if not grown(sp, li):
				kinds = kinds.filter(func(r): return r[1] != "loves")
			out.append(_field(path + ["p"], "Kind of statement", kinds, c.get("p"), needed))
		if c.has("p") and (c.has("who") or s != "claim"):
			var what := _what(c, d.i, s, sp)
			if c.p != "loves":
				out.append(_field(path + ["what"], "What", what, c.get("what"), needed))
			if c.p == "loves" or (c.p == "did" and Data.row("bad", str(c.get("what", ""))).get("victim", false)):
				var whom := people(sp, li, true)
				if c.p == "loves":
					whom = whom.filter(func(r): return sim.by_id[r[1]].age >= 18)
				whom = whom.filter(func(r): return r[1] != c.get("who", sp.id))
				out.append(_field(path + ["to"], "Who it was done to" if c.p != "loves" else "Who they love", whom, c.get("to"), c.p == "loves"))
	if c.has("p") and not c.p in ["fact", "answer", "clue"] and not d.i in ["accuse", "confess", "boast"]:
		out.append(_field(path + ["not"], "True or not", [["This is true", false], ["This is not true", true]], c.get("not", false), false))
	if c.get("p", "") == "did" and made:
		out.append(_field(path + ["where"], "Where", [["Do not say", ""]] + sim.map.rooms.keys().map(func(id): return [words.cap(words.place(id)), id]), c.get("where", ""), false))
	if c.get("p", "") in ["did", "at"] and made:
		out.append(_field(path + ["when"], "When", [["Do not say", ""]] + Data.rows("when").map(func(r): return [r.label, r.id]), c.get("when", ""), false))
	if c.has("p") and int(c.get("who", sp.id)) != sp.id and s == "claim" and not d.i in ["check", "deny"]:
		out.append(_field(path + ["src"], "How you know", _sources(sp, li, c), c.get("src", ""), false))
		if str(c.get("src", "")).begins_with("told:"):
			out.append(_field(path + ["via"], "How they knew", [["They did not say", ""], ["They saw it", "saw"], ["Somebody told them", "told"]], c.get("via", ""), false))


func _sources(sp, li, c: Dictionary) -> Array:
	var out := [["Do not say how", ""], ["I saw it", "saw"], ["It is only my guess", "think"], ["Pretend it is only a guess", "think_lie"]]
	for r in people(sp, li):
		out.append(["%s told me" % r[0].get_slice(" (", 0), "told:%d" % r[1]])
	return out


func _claims(intent: String, s: String, sp, li, target: Dictionary) -> Array:
	var list := []
	if s == "mydeed":
		list = facts.own_deeds(sp, false)
	elif s == "mine":
		list = facts.own_deeds(sp, true)
	else:
		if not target.is_empty():
			for part in ["claim", "mydeed", "mine"]:
				if target.has(part) and target[part].get("p", "") != "stock":
					var same: Dictionary = _bare(target[part])
					list.append(same)
					var src := str(target[part].get("src", ""))
					if src.begins_with("told:") and intent in ["deny", "accuse"]:
						list.append({"p": "did", "who": int(src.get_slice(":", 1)), "what": "lied", "to": li.id})
			if target.has("wrong") and target.wrong.f == "claim":
				list.append(_bare(target.wrong.claim))
		if intent == "accuse":
			list += facts.known(sp).filter(func(c): return facts.valence(c) < 0.0)
			list.sort_custom(func(a, b): return a.who == li.id and b.who != li.id)
		elif intent == "defend":
			for c in facts.known(sp):
				if facts.valence(c) < 0.0:
					var flip: Dictionary = _bare(c)
					flip["not"] = true
					list.append(flip)
		elif intent == "judge":
			list += facts.known(sp).filter(func(c): return facts.valence(c) < 0.0)
		elif intent != "deny":
			list += facts.known(sp)
			if intent == "inform":
				list = _opinions().tastes(sp, target) + list + _about_me(sp, li)
		if intent in ["check", "interrogate", "accuse"]:
			for r in list.duplicate():
				if intent == "accuse" and r.who == sp.id:
					list.erase(r)
	var rows := []
	if intent == "inform" and target.get("i", "") == "riddle":
		list = _play().guesses(sp, li).map(func(w): return {"p": "answer", "who": sp.id, "what": w})
	elif intent == "inform" and _riddle_told(target):
		list = _play().guesses(sp, li).map(func(w): return {"p": "answer", "who": sp.id, "what": w}) + list
	elif intent == "inform" and target.get("topic", {}).get("ask", "") == "hint":
		list = Play.rows("clues").map(func(r): return {"p": "clue", "who": sp.id, "what": r.id}) + list
	for c in list.slice(0, 160):
		var v: Dictionary = c.duplicate()
		var shown: Dictionary = words._flat(v)
		rows.append([words.cap(words.plain_clause(shown, sp, null)), v])
	if intent == "inform" and target.get("i", "") in ["ask", "check", "interrogate"]:
		for what in ["no_idea", "wont_say"]:
			var v: Dictionary = sim.conversations.answers.about_that(what, sp, li, target)
			if v.has("on"):
				rows.append([words.cap(words.plain_clause(v, sp, null)), v])
				if v.has("lead"):
					var plain: Dictionary = v.duplicate()
					plain.erase("lead")
					rows.append([words.cap(words.plain_clause(plain, sp, null)), plain])
	if intent == "inform" or (intent == "deny" and s == "claim"):
		for r in Data.rows("stock"):
			if not target.is_empty():
				rows.append([r.label, {"p": "stock", "what": r.id}])
	return rows


## Things someone can say about themselves without the statement builder.
func _about_me(sp, li) -> Array:
	var out := []
	if sp.age >= 18:
		for r in known_people(sp):
			if r.age >= 18 and (r.id == sp.mind.crush_id or float(sp.rel_to(r.id).affection) > 0.1) and grown(sp, li):
				out.append({"p": "loves", "who": sp.id, "to": r.id})
	for t in sp.mind.favorite_topics().slice(0, 3):
		out.append({"p": "likes", "who": sp.id, "what": t})
	out.append({"p": "wants", "who": sp.id, "what": "ambition"})
	out.append({"p": "likes", "who": sp.id, "what": li.id})
	out.append({"p": "likes", "who": sp.id, "what": li.id, "not": true})
	out.append({"p": "will", "who": sp.id, "what": "report somebody"})
	for f in facts.self_facts(sp):
		out.append(f.c)
	var leak: Dictionary = facts.leak(sp, li)
	if not leak.is_empty():
		out.push_front(leak)
	var story: Dictionary = facts.leave(sp, li)
	if not story.is_empty():
		out.push_front(story)
	return facts.sick_people(sp, li) + sim.conversations.errands.reports(sp, li) + out


func _what(c: Dictionary, intent: String, s: String, sp) -> Array:
	match c.p:
		"did":
			var out := []
			if s != "mine":
				out += Data.rows("bad").map(func(r): return [r.label, r.id])
			if s != "mydeed" and intent != "accuse":
				out += Data.rows("good").map(func(r): return [r.label, r.id])
			if s == "claim" and intent in ["inform", "check", "accuse"]:
				for a in MindData.actions().values():
					if not a.rumour.is_empty() and not "romantic" in a.tags and (intent != "accuse" or a.forbidden or a.secret):
						out.append([a.name, "act:" + a.id])
			return out
		"at": return sim.map.rooms.keys().map(func(id): return [words.cap(words.place(id)), id])
		"has": return items(sp).map(func(n): return ["The " + n, n])
		"likes": return _topic_rows().map(func(r): return [words.cap(r[0]), r[1]])
		"feels": return Data.rows("feelings").filter(func(r): return r.id != "in_love").map(func(r): return [words.cap(r.label), r.id])
		"is": return Data.rows("qualities").map(func(r): return [words.cap(r.label), r.id])
		"wants": return [["Their dream for this Season", "ambition"]]
		"will": return [["Report somebody", "report somebody"], ["Leave the temple", "leave the temple"], ["Fight somebody", "fight somebody"], ["Break in at night", "creep about at night"], ["Help", "help"]]
	return []


# ---------------------------------------------------------------- what to thank, blame or be sorry for

func _memory_words(m: Dictionary, sorry: bool) -> String:
	var t := {"mockery": ["You laugh when I spill the %s.", "I laughed when you spill the %s."], "kindness": ["You were kind when I spill the %s.", ""],
		"practice": ["You trained beside me.", ""], "kept": ["You kept your word about %s.", ""], "meeting": ["You came to meet me at the %s.", ""],
		"deceit": ["You lied to me about %s.", "I lied to you about %s."], "missed": ["I waited and you never come.", "I made you wait and I never come."],
		"broken": ["You broke your word about %s.", "I broke my word about %s."], "betrayed": ["You sold my secret about %s.", "I sold your secret about %s."],
		"interest": ["You asked me about %s, and you listened.", ""], "insulted": ["You insulted me before everybody.", "I insulted you."], "gift": ["You gave me %s.", ""], "comfort": ["You sat with me when it was dark.", ""]}
	var text: String = t.get(m.kind, ["You remember what happened.", "You remember what happened."])[1 if sorry else 0]
	return text % m.detail if "%s" in text else text


## What the menu calls it, in ordinary English.
func _memory_label(m: Dictionary, other: String, sorry: bool) -> String:
	var t := {"mockery": ["{who} laughed when I spilled the %s", "I laughed when {who} spilled the %s"], "kindness": ["{who} was kind when I spilled the %s", ""],
		"practice": ["{who} trained with me", ""], "kept": ["{who} kept a promise to me: %s", ""], "meeting": ["{who} came to meet me at the %s", ""],
		"deceit": ["{who} lied to me: %s", "I lied to {who}: %s"], "missed": ["{who} did not come to our meeting", "I did not come to our meeting"],
		"broken": ["{who} broke a promise to me: %s", "I broke a promise to {who}: %s"], "betrayed": ["{who} told somebody my secret: %s", "I told somebody {who}’s secret: %s"],
		"interest": ["{who} asked me about %s and listened", ""], "insulted": ["{who} insulted me in front of people", "I insulted {who}"], "gift": ["{who} gave me %s", ""], "comfort": ["{who} comforted me when I was sad", ""]}
	var text: String = t.get(m.kind, ["What happened between us", "What happened between us"])[1 if sorry else 0]
	text = text.replace("{who}", other)
	return text % m.detail if "%s" in text else text


func _memory_rows(owner, other, kinds: Callable, sorry: bool) -> Array:
	var out := []
	for m in sim.conversations.history.entries.get(owner.id, []):
		if m.other == other.id and kinds.call(m.kind):
			var w := _memory_words(m, sorry)
			if w != "" and not out.any(func(r): return r[1].words == w):
				out.append([_memory_label(m, sim.by_id[(owner if sorry else other).id].short_name(), sorry), {"f": "memory", "id": m.id, "kind": m.kind, "words": w}])
	return out


func _merits(d: Dictionary, sp, li) -> Array:
	var whom = li if d.i != "introduce" else sim.by_id.get(int(d.get("person", li.id)))
	var out := []
	if d.i != "introduce":
		out = _memory_rows(sp, li, func(k): return not k in DARK, false)
	for c in facts.known(sp):
		if c.who == whom.id and facts.valence(c) > 0.0:
			out.append([words.menu_claim(c, sp), {"f": "claim", "claim": _bare(c)}])
	if d.i != "thank":
		for q in Data.rows("qualities"):
			if q.good == 1:
				out.append(["Being " + str(q.label), {"f": "quality", "what": q.id}])
	for g in Data.rows("good"):
		out.append([g.label, {"f": "claim", "claim": {"p": "did", "who": whom.id, "what": g.id}}])
	if d.i != "introduce":
		if d.i == "thank":
			out.append(["Telling me", {"f": "telling"}])
			out.append(["Kind words", {"f": "kind_words"}])
		out.append(["Nothing in particular", {"f": "nothing"}])
	return out


## Wrongs that really happened, as far as the one who was hurt knows.
func grievances(intent: String, sp, li) -> Array:
	var sorry: bool = intent == "apologize"
	var doer = sp if sorry else li
	var hurt = li if sorry else sp
	var out := _memory_rows(hurt, doer, func(k): return k in DARK, sorry)
	var list: Array = facts.own_deeds(sp, false) if sorry else facts.known(sp).filter(func(c): return c.who == li.id and facts.valence(c) < 0.0)
	for c in list:
		out.append([words.menu_claim(c, sp), {"f": "claim", "claim": _bare(c)}])
	return out


## The same, and everything a person could say without it being so.
func _wrongs(intent: String, sp, li) -> Array:
	var sorry: bool = intent == "apologize"
	var doer = sp if sorry else li
	var hurt = li if sorry else sp
	var out := grievances(intent, sp, li)
	for b in Data.rows("bad"):
		if b.id in ["lied", "broke_word", "theft", "assault", "intimidation", "slack"]:
			var c := {"p": "did", "who": doer.id, "what": b.id}
			if b.get("victim", false):
				c.to = hurt.id
			var row = [words.cap(words.plain_clause(c, sp, null)), {"f": "claim", "claim": c}]
			if not out.any(func(r): return r[0] == row[0]):
				out.append(row)
	out.append(["Everything I did" if sorry else "Everything they did", {"f": "nothing"}])
	return out


func _troubles(mine: bool, sp, li) -> Array:
	var who = sp if mine else li
	var out := []
	for f in Data.rows("feelings"):
		if f.good == 0:
			out.append([("I am " if mine else li.short_name() + " is ") + f.label, {"k": "feeling", "what": f.id}])
	for r in [["work", "Too much work"], ["exam", "The examination"], ["road", "The escort journey"], ["health", "Poor health"], ["debt", "A debt"]]:
		out.append([r[1], {"k": "other", "what": r[0]}])
	if mine:
		out.append(["Something I did", {"k": "other", "what": "crime"}])
		if sp.age >= 18 and li.age >= 18:
			out.append(["Love", {"k": "other", "what": "love"}])
	for r in people(sp, li, false, false):
		out.append(["Trouble with " + r[0], {"k": "person", "who": r[1]}])
	for c in facts.known(sp):
		if int(c.get("to", -1)) == who.id or (not mine and c.who == who.id and facts.valence(c) < 0.0):
			out.append([words.menu_claim(c, sp), {"k": "claim", "claim": _bare(c)}])
	return out


static func _short(t: String) -> String:
	return t if t.length() <= 90 else t.left(88).rstrip(" ,.") + "…"


## The memory as its owner would note it down. The tale they make of it is for the sentence.
static func _plain_memory(text: String) -> String:
	return text.trim_prefix("Family lore: ")


func _memories(sp) -> Array:
	var out := []
	var list: Array = sp.mind.memories.filter(func(m): return float(m.salience) >= 0.4)
	list.sort_custom(func(a, b): return float(a.salience) > float(b.salience))
	for m in list.slice(0, 10):
		out.append([_short(_plain_memory(str(m.text))), {"text": str(m.text)}])
	for t in sp.backstory:
		out.append([_short(_plain_memory(str(t))), {"text": str(t)}])
	if out.is_empty():
		out.append(["A story where nothing happens", {"text": "One time, nothing happened. It was a good day."}])
	return out


# ---------------------------------------------------------------- deeds asked for or offered

func _act(out: Array, d: Dictionary, s: String, doer, asker, sp, li, prefix: Array, needed: bool, advice: bool) -> void:
	var path := prefix + [s]
	var a = d.get(s)
	var rows: Array = act_kinds(doer, asker, sp, li, s, advice, prefix)
	var shown = a
	if a is Dictionary:
		shown = {"a": a.a}
		for part in ["uid", "name", "tile", "room", "f", "topic"]:
			if a.has(part):
				shown[part] = a[part]
	if a is Dictionary and a.a == "favour":
		rows.append([words.cap(a.f.short), shown])
	out.append(_field(path, Data.file("pieces").slots[s], rows, shown, needed))
	if not advice and s in ["act", "give", "get"] and a == null and not rows.any(func(r): return r[1].a == "form"):
		var no := Learning.not_offered(sim, doer, asker) if doer == sp else ""
		out.back().note = "You have no technique to teach %s now. %s" % [li.short_name(), no] if doer == sp else "%s has no technique they could teach you today." % li.short_name()
	if not (a is Dictionary):
		return
	var t = sim.conversations.threads
	match a.a:
		"coin":
			out.append(_field(path + ["n"], "How many coins", [1, 2, 3, 5].filter(func(n): return doer != sp or n <= sp.coins).map(func(n): return [str(n), n]), a.get("n"), needed))
		"quiet":
			var keys := [["What we just talked about", ""]]
			for c in facts.known(doer if doer != sp else sp):
				if (doer == sp or c.who == asker.id) and str(c.key) != "" and facts.valence(c) < 0.0:
					keys.append([words.menu_claim(c, sp), str(c.key)])
			for c in facts.own_deeds(asker, false):
				if not keys.any(func(r): return r[1] == c.key) and asker == sp:
					keys.append([words.menu_claim(c, sp), str(c.key)])
			out.append(_field(path + ["key"], "About", keys, a.get("key"), needed))
		"meet":
			out.append(_field(path + ["place"], "Where", [["The well", "well"], ["The notice board", "board"]], a.get("place"), needed))
			out.append(_field(path + ["at"], "When", t.open_times(sp, li).map(func(m): return [t.time_label(m), int(m)]), a.get("at"), needed))
		"train", "together":
			out.append(_field(path + ["at"], "When", t.open_times(sp, li, a.a == "train").map(func(m): return [t.time_label(m), int(m)]), a.get("at"), needed))
		"tell", "distract", "report", "avoid", "peace", "sorry", "physician", "carry", "bring":
			var whom := people(sp, li, a.a in ["tell", "physician"], false)
			if a.a == "physician" and doer == sp:
				whom.push_front([_here(li), li.id])
			out.append(_field(path + ["who"], "Who", whom, a.get("who"), needed))
			if a.a == "carry" and a.has("who") and prefix.is_empty():
				var target = sim.by_id.get(int(a.who))
				var kinds := Data.intents().filter(func(i): return i.id in CARRIED and (not i.get("adult", false) or grown(sp, target) and li.age >= 18))
				var msg = a.get("msg")
				out.append(_field(path + ["msg", "i"], "Message", kinds.map(func(i): return [i.label, i.id]), msg.get("i") if msg is Dictionary else null, needed))
				if msg is Dictionary and msg.has("i"):
					out.append_array(fields(msg, asker, target, {}, path + ["msg"]))
		"form":
			var forms: Array = Learning.teachable(sim, doer, asker) if doer == sp else Learning.heard_of(sim, doer, asker)
			var rows_f: Array = forms.map(func(f): return ["%s (%s)" % [f.name, Learning.Tech.tier_of(f).name], f.id])
			if doer == li:
				rows_f.push_front(["Let them choose", ""])
			out.append(_field(path + ["id"], "Which", rows_f, a.get("id"), needed))
			if doer == sp:
				out.back().note = Learning.not_offered(sim, doer, asker)
			elif forms.size() < Learning.teachable(sim, doer, asker).size():
				out.back().note = "These are the ones you have reason to know about: Yellow ones, your own school's and any you have watched. %s would show a closer friend more." % li.short_name()
		"stop":
			out.append(_field(path + ["what"], "What", Data.rows("stops").map(func(r): return [r.label, r.id]), a.get("what"), needed))


func act_kinds(doer, asker, sp, li, s: String, advice: bool, prefix: Array) -> Array:
	var t = sim.conversations.threads
	var out := []
	if advice:
		for r in [["Tell an Elder", "report"], ["Stay away from somebody", "avoid"], ["Be careful", "careful"], ["Hide", "hide"], ["Say sorry", "sorry"],
				["Make peace", "peace"], ["Rest", "rest"], ["Go to the physician", "physician"]]:
			out.append([r[0], {"a": r[1]}])
		return out
	var free: bool = not t._has_plan(sp.id, li.id)
	if s == "outing":
		out.append(["Eat the evening meal together", {"a": "dinner"}])
		if free and not t.open_times(sp, li).is_empty():
			out.append(["Meet somewhere", {"a": "meet"}])
			for topic in asker.mind.interests_known_about(doer.id):
				out.append([words.cap(t.activity_text(asker, topic)), {"a": "together", "topic": topic}])
		if free and not t.open_times(sp, li, true).is_empty():
			out.append(["Train together", {"a": "train"}])
		out.append(["Have a practice fight", {"a": "spar"}])
		return out
	if doer != sp or sp.coins > 0:   # nobody can hand over what is not in their purse
		out.append(["Give coins", {"a": "coin"}])
	out.append(["Owe a favour for later", {"a": "favor"}])
	out.append(["Tell what they know about somebody" if doer == li else "Tell what you know about somebody", {"a": "tell"}])
	out.append(["Keep something secret", {"a": "quiet"}])
	if prefix.is_empty() and doer == li:
		out.append(["Carry a message to somebody", {"a": "carry"}])
	if not Learning.teachable(sim, doer, asker).is_empty():
		out.append(["Teach a technique", {"a": "form"}])
	out.append(["Eat the evening meal together", {"a": "dinner"}])
	if free and not t.open_times(sp, li).is_empty():
		out.append(["Meet somewhere", {"a": "meet"}])
	if free and not t.open_times(sp, li, true).is_empty():
		out.append(["Train together", {"a": "train"}])
	var hand = sim.gear.hand_of(doer)
	if hand != null and hand.kind in TOOLS:
		out.append(["Hand over the " + hand.name, {"a": "hand", "uid": int(hand.uid), "name": hand.name}])
	if doer.carrying != null and doer.carrying.owner != doer.id and (doer == sp or facts.known(asker).any(func(c): return c.who == doer.id and c.get("what", "") == "theft")):
		out.append(["Put the %s back" % doer.carrying.name, {"a": "putback", "name": doer.carrying.name}])
	if asker.job == "dust" and not asker.chores_done and asker.duty_room != "":
		out.append(["Dust " + words.place(asker.duty_room), {"a": "dust", "room": asker.duty_room}])
	out.append(["Guard for ten minutes", {"a": "guard"}])
	out.append(["Keep somebody busy", {"a": "distract"}])
	if doer == li:
		for f in sim.conversations.deeds.ground_tools(asker):
			out.append(["Fetch the " + f.name, f])
	if not sim.conversations.obligations.shared(asker, doer).is_empty():
		out.append(["Tell nobody about our meeting", {"a": "secret"}])
	out.append(["Tell an Elder about somebody", {"a": "report"}])
	out.append(["Stay away from somebody", {"a": "avoid"}])
	out.append(["Say sorry to somebody", {"a": "sorry"}])
	out.append(["Make peace with somebody", {"a": "peace"}])
	out.append(["Take my side" if doer == li else "Take their side", {"a": "back"}])
	out.append(["Tell the physician about somebody", {"a": "physician"}])
	out.append(["Stop doing something", {"a": "stop"}])
	out.append(["Have a practice fight", {"a": "spar"}])
	if s == "condition":
		out.append(["Let somebody come too", {"a": "bring"}])
	elif doer == li:
		out.append(["Swear an oath on it", {"a": "swear"}])
		out.append(["Stay a little longer", {"a": "stay"}])
		out.append(["Think about it again", {"a": "think"}])
		out.append(["Go and rest", {"a": "rest"}])
		out.append(["Be careful", {"a": "careful"}])
	return out


# ---------------------------------------------------------------- is this a whole, sayable line?

func problem(line: Dictionary, sp, li, target_of: Callable) -> String:
	if not (line.get("ideas") is Array) or line.ideas.is_empty() or line.ideas.size() > 3:
		return "A line holds one to three ideas."
	if int(line.get("volume", 1)) == 0 and sim.conversations._distance(sp, li) > 1:
		return "They are too far away for a whisper."
	for n in line.ideas.size():
		var d: Dictionary = line.ideas[n]
		var target: Dictionary = target_of.call(d.get("re", {}))
		if n > 0 and not d.get("join", "") in ["and", "but", "because", "if", "else"]:
			return "Choose a word to join the two parts."
		var wrong := idea_problem(d, sp, li, target)
		if wrong != "":
			return wrong
	return ""


func idea_problem(d: Dictionary, sp, li, target: Dictionary) -> String:
	if not allowed(str(d.get("i", "")), sp, li, target):
		return "Choose what you want to say."
	for f in fields(d, sp, li, target):
		if f.value == null:
			if f.needed:
				return "Still to choose: %s." % f.label.to_lower().trim_suffix("?")
			continue
		if not f.rows.any(func(r): return _same(f.value, r[1])):
			return "This does not fit any more, choose again: %s." % f.label.to_lower().trim_suffix("?")
	return ""
