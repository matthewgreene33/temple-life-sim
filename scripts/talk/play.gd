extends RefCounted
## Riddles, stories and embellishments that people make up themselves (data/talk/play.json).
##
## A made riddle: {made: true, answer: thing, one: clue, two: clue, three: clue}
## A made story:  {made: true, when, who, did, thing, place, end}
## A thing is an id from the list, or {who: id} for somebody in the temple.
## Any story can carry up to three embellishments: {e: id, thing or person}.

const Data = preload("res://scripts/talk/talk_data.gd")
const EXTRA := ["embroider", "embroider2", "embroider3"]
const CLUES := ["one", "two", "three"]
const FAIR := 0.5       # share of true clues that makes a riddle a riddle and not a bag of words

var sim
var tales := {}         # person -> [{memory, extra, from, told}] made-up stories they heard and liked


func _init(world) -> void:
	sim = world


static func rows(list: String) -> Array:
	return Data.file("play")[list]


static func row(list: String, id) -> Dictionary:
	return Data.row(list, id, "play")


# ---------------------------------------------------------------- the drop-downs

func _pairs(list: String) -> Array:
	return rows(list).map(func(r): return [r.label, r.id])


func things(sp, li) -> Array:
	return _pairs("things") + sim.conversations.pieces.people(sp, li, true).map(func(r): return [r[0], {"who": r[1]}])


func fields(s: String, value, sp, li, path: Array, label: String, ready: Array, needed: bool) -> Array:
	var p = sim.conversations.pieces
	var out := []
	var made: bool = value is Dictionary and value.get("made", false)
	match s:
		"riddle":
			out.append(p._field(path, label, [["Make up my own…", {"made": true}]] + ready, {"made": true} if made else value, needed))
			if made:
				out.append(p._field(path + ["answer"], "The answer", things(sp, li), value.get("answer"), true))
				for k in CLUES.size():
					var part: String = CLUES[k]
					var list: Array = _clue_rows(value.get("answer"), value, part)
					out.append(p._field(path + [part], ["First clue", "Second clue", "Third clue"][k], list if k < 2 else [["No third clue", null]] + list, value.get(part), k < 2))
		"memory":
			out.append(p._field(path, label, [["Make up my own…", {"made": true}]] + ready, {"made": true} if made else value, needed))
			if made:
				out.append(p._field(path + ["when"], "When", _pairs("whens"), value.get("when"), true))
				out.append(p._field(path + ["who"], "Who", p.people(sp, li, true).map(func(r): return [r[0], {"who": r[1]}]) + _pairs("heroes"), value.get("who"), true))
				out.append(p._field(path + ["did"], "What they did", _pairs("dids"), value.get("did"), true))
				out.append(p._field(path + ["thing"], "Who or what they did it to", things(sp, li), value.get("thing"), true))
				out.append(p._field(path + ["place"], "Where", _pairs("places"), value.get("place"), true))
				out.append(p._field(path + ["end"], "How it ended", _pairs("ends"), value.get("end"), true))
		_:   # an embellishment
			var shown = {"e": value.e} if value is Dictionary else value
			var list: Array = rows("embellishments").map(func(r): return [r.label, {"e": r.id}])
			out.append(p._field(path, label, [["No", null]] + list, shown, false))
			if value is Dictionary:
				var words: String = row("embellishments", value.e).get("words", "")
				if "{thing}" in words:
					out.append(p._field(path + ["thing"], "What", things(sp, li), value.get("thing"), true))
				if "{who}" in words:
					out.append(p._field(path + ["who"], "Who", p.people(sp, li), value.get("who"), true))
	return out


## Clues that truly fit the answer come first. The rest are for people who like nonsense.
func _clue_rows(answer, riddle: Dictionary, part: String) -> Array:
	var used := CLUES.filter(func(k): return k != part).map(func(k): return riddle.get(k))
	var fits := []
	var odd := []
	var tags: Array = tags_of(answer) if answer is String else []   # what fits a person is theirs to show
	for r in rows("clues"):
		if r.id in used:
			continue
		if r.id in tags:
			fits.append(["✓ fits: " + r.label, r.id])
		else:
			odd.append([r.label, r.id])
	return fits + odd


# ---------------------------------------------------------------- riddles

func tags_of(thing) -> Array:
	if thing is String:
		return row("things", thing).get("tags", [])
	var d = sim.by_id.get(int(thing.who)) if thing is Dictionary and thing.has("who") else null
	if d == null:
		return []
	var out := ["legs", "mouth"]
	for t in [["temper", 0.65, "hot"], ["pride", 0.65, "proud"], ["greed", 0.65, "hungry"], ["diligence", 0.65, "works"], ["sociability", 0.65, "loud"], ["curiosity", 0.7, "follows"]]:
		if d.tv(t[0]) > t[1]:
			out.append(t[2])
	for t in [["sociability", "silent"], ["diligence", "sleeps"], ["temper", "still"], ["kindness", "cold"], ["courage", "runs"]]:
		if d.tv(t[0]) < 0.3:
			out.append(t[1])
	if d.age >= 50:
		out.append("old")
	return out


## What the answer is called when somebody says "it is ...".
func answer_word(riddle) -> String:
	if riddle is String:
		return str(Data.row("riddles", riddle).get("answer", ""))
	var a = riddle.get("answer")
	if a is Dictionary:
		var d = sim.by_id.get(int(a.who))
		return d.short_name() if d != null else "somebody"
	return str(row("things", a).get("answer", ""))


func riddle_words(riddle) -> String:
	if riddle is String:
		return str(Data.row("riddles", riddle).words)
	var said := []
	for k in CLUES:
		if riddle.get(k) != null:
			said.append(str(row("clues", riddle[k]).words) + ".")
	return " ".join(PackedStringArray(said)) + " What am I?"


## How many of the clues are true of the answer, 0 to 1.
func fit(riddle) -> float:
	if riddle is String:
		return 1.0
	var clues: Array = CLUES.filter(func(k): return riddle.get(k) != null)
	var tags := tags_of(riddle.get("answer"))
	return float(clues.filter(func(k): return riddle[k] in tags).size()) / maxf(1.0, clues.size())


## Every word that could be an answer, for the guesser's drop-down.
func guesses(sp, li) -> Array:
	var out := []
	for r in Data.rows("riddles") + rows("things"):
		if not r.answer in out:
			out.append(r.answer)
	out.sort()
	for r in sim.conversations.pieces.people(sp, li, true):
		out.append(sim.by_id[r[1]].short_name())
	return out


## What this person works out. They only have the clues, so a riddle that makes sense gets solved
## and nonsense gets an honest wrong answer.
func guess(p, sp, riddle) -> String:
	var wits: float = p.tv("imagination") * 0.6 + p.tv("curiosity") * 0.3
	if riddle is String:
		if wits > 0.45:
			return answer_word(riddle)
		var ready := Data.rows("riddles")
		return ready[posmod(hash([p.id, riddle]), ready.size())].answer
	var clues: Array = CLUES.filter(func(k): return riddle.get(k) != null).map(func(k): return riddle[k])
	var found := []    # [score, word]
	var list: Array = rows("things").map(func(r): return r.id) + sim.conversations.pieces.people(p, null, false, false).map(func(r): return {"who": r[1]})
	for t in list:
		var tags := tags_of(t)
		var n: int = clues.filter(func(c): return c in tags).size()
		if n > 0:
			found.append([n + (posmod(hash([p.id, str(t), str(clues)]), 100) / 101.0) + (0.0 if t is String else -0.6), answer_word({"answer": t})])
	found.sort_custom(func(a, b): return a[0] > b[0])
	if found.is_empty():
		return "soup"
	var top: float = floorf(found[0][0])
	if wits > 0.45:
		# Several things may fit as well as each other. A sharp head tends to land on the right one.
		var right := answer_word(riddle)
		if wits > 0.55 and found.any(func(f): return f[1] == right and f[0] >= top):
			return right
		return found[0][1]
	return found[mini(found.size() - 1, 1 + posmod(hash([p.id, sim.day()]), 5))][1]


## One more true clue for somebody who asks for a hint, or "".
func hint(riddle) -> String:
	var a = riddle.get("answer") if riddle is Dictionary else null
	if riddle is String:
		for r in rows("things"):
			if r.answer == answer_word(riddle):
				a = r.id
	for t in tags_of(a):
		if not (riddle is Dictionary and t in CLUES.map(func(k): return riddle.get(k))):
			return t
	return ""


## The last riddle this person asked in the talk.
func asked_by(s: Dictionary, who: int):
	for i in range(s.log.size() - 1, -1, -1):
		if s.log[i].speaker == who:
			for d in s.log[i].line.ideas:
				if d.i == "riddle":
					return d.riddle
	return null


# ---------------------------------------------------------------- stories

func _thing_words(t, sp, li) -> String:
	return str(row("things", t).get("words", "something")) if t is String else sim.conversations.words.name(int(t.who), sp, li)


func tale(m: Dictionary, sp, li) -> String:
	var w = sim.conversations.words
	var who: String = str(row("heroes", m.who).get("words", "somebody")) if m.who is String else w._subject(int(m.who.who), sp, li, "")
	return "%s, %s %s %s. %s" % [w.cap(row("whens", m.when).words), who, str(row("dids", m.did).words).replace("{thing}", _thing_words(m.thing, sp, li)),
		row("places", m.place).words, row("ends", m.end).words]


func extra(d: Dictionary, sp, li) -> String:
	var out := ""
	for k in EXTRA:
		var e = d.get(k)
		if e == null or e is bool and not e:
			continue
		if e is bool:
			e = {"e": "dragon"}   # how older saves kept it
		var t: String = str(row("embellishments", e.e).words)
		if e.has("thing"):
			t = t.replace("{thing}", _thing_words(e.thing, sp, li))
		if e.has("who"):
			t = t.replace("{who}", sim.conversations.words.name(int(e.who), sp, li))
		out += " " + sim.conversations.words.cap(t)
	return out


## The story itself with nothing added, the same whoever hears it.
func plain(m: Dictionary) -> String:
	return str(m.text) if m.has("text") else tale(m, null, null)


static func is_tall(d: Dictionary) -> bool:
	return d.get("memory", {}).get("made", false) or EXTRA.any(func(k): return d.has(k))


static func wild(d: Dictionary) -> int:
	return EXTRA.filter(func(k): return d.has(k)).size() + (1 if d.get("memory", {}).get("made", false) else 0)


## How a tall story lands. Some people laugh, some believe every word, some want their time back.
func hear(sp, li, d: Dictionary, ctx: Dictionary) -> void:
	if not is_tall(d):
		return
	var n := wild(d)
	var r: Dictionary = li.rel_to(sp.id)
	ctx.tall = true
	ctx.liked = li.tv("humour") * 0.6 + li.tv("imagination") * 0.4 + float(r.affection) * 0.2 - float(r.grudge) * 0.5 > 0.4
	ctx.swallowed = li.tv("imagination") * 0.5 + li.tv("piety") * 0.3 - li.tv("curiosity") * 0.25 + float(r.affection) * 0.2 - 0.07 * n > 0.24
	var hero = d.memory.get("who") if d.memory.get("made", false) else null
	if hero is Dictionary and int(hero.who) == li.id and li.tv("pride") > 0.7:
		ctx.liked = false
		li.mind.feel("anger", 0.1)
	if ctx.liked:
		li.add_affection(sp, 0.01 * mini(n, 3), "played a word game I enjoyed")
		for need in ["fun", "novelty"]:
			if li.mind.needs.has(need):
				li.mind.needs[need] = maxf(0.0, float(li.mind.needs[need]) - 0.04 * n)
	elif not ctx.swallowed:
		li.add_affection(sp, -0.01, "tried a trick on me that fell flat")
	if (ctx.liked or ctx.swallowed) and d.memory.get("made", false):
		_keep(sp, li, d)


func _keep(sp, li, d: Dictionary) -> void:
	var mine: Array = tales.get_or_add(li.id, [])
	if mine.any(func(t): return t.memory == d.memory):
		return
	mine.push_front({"memory": d.memory.duplicate(true), "extra": EXTRA.filter(func(k): return d.has(k)).map(func(k): return d[k]), "from": sp.id, "told": [sp.id]})
	if mine.size() > 4:
		mine.pop_back()


## A story they heard and want to pass on, sometimes with a little added.
func retell(a, b, rng: RandomNumberGenerator) -> Dictionary:
	for t in tales.get(a.id, []):
		if b.id in t.told or not sim.by_id.has(t.from):
			continue
		var d := {"i": "story", "memory": t.memory.duplicate(true), "heard": t.from}
		for k in t.extra.size():
			d[EXTRA[k]] = t.extra[k]
		if t.extra.size() < 3 and a.tv("imagination") > 0.5:
			d[EXTRA[t.extra.size()]] = _embellishment(a, b, rng)
		return d
	return {}


func told(a, b, d: Dictionary) -> void:
	for t in tales.get(a.id, []):
		if t.memory == d.get("memory", {}):
			t.told.append(b.id)


# ---------------------------------------------------------------- making something up

static func _any(list: Array, rng: RandomNumberGenerator):
	return list[rng.randi_range(0, list.size() - 1)]


func _some_thing(sp, li, rng: RandomNumberGenerator):
	return _any(rows("things"), rng).id if rng.randf() < 0.85 else _any(things(sp, li), rng)[1]


func _embellishment(sp, li, rng: RandomNumberGenerator) -> Dictionary:
	var r: Dictionary = _any(rows("embellishments"), rng)
	var e := {"e": r.id}
	if "{thing}" in r.words:
		e.thing = _any(rows("things"), rng).id
	if "{who}" in r.words:
		e.who = _any(sim.conversations.pieces.people(sp, li), rng)[1]
	return e


## A fair riddle, or with nonsense, one where only the first clue has to be true.
func new_riddle(sp, li, rng: RandomNumberGenerator, nonsense := false) -> Dictionary:
	var a = _some_thing(sp, li, rng) if nonsense else _any(rows("things"), rng).id
	var out := {"made": true, "answer": a}
	var good: Array = tags_of(a).duplicate()
	for k in CLUES:
		if good.is_empty() or (nonsense and k != "one" and rng.randf() < 0.5):
			var left: Array = rows("clues").map(func(r): return r.id).filter(func(id): return not id in out.values())
			out[k] = _any(left, rng)
		else:
			out[k] = _any(good, rng)
		good.erase(out[k])
	return out


func new_story(sp, li, rng: RandomNumberGenerator) -> Dictionary:
	var who = {"who": sp.id}
	var roll := rng.randf()
	if roll > 0.45:
		who = _any(rows("heroes"), rng).id
	elif roll > 0.3:
		who = {"who": _any(sim.conversations.pieces.people(sp, li), rng)[1]}
	return {"made": true, "when": _any(rows("whens"), rng).id, "who": who, "did": _any(rows("dids"), rng).id,
		"thing": _some_thing(sp, li, rng), "place": _any(rows("places"), rng).id, "end": _any(rows("ends"), rng).id}


## Fills a riddle or a story in at random, for the player's "Surprise me".
func surprise(d: Dictionary, sp, li, rng: RandomNumberGenerator) -> Dictionary:
	var out := d.duplicate(true)
	if d.i == "riddle":
		out.riddle = new_riddle(sp, li, rng, true)
	elif d.i == "story":
		out.memory = new_story(sp, li, rng)
		for k in EXTRA:
			out.erase(k)
		for k in EXTRA.slice(0, rng.randi_range(1, 2)):
			out[k] = _embellishment(sp, li, rng)
	return out
