extends RefCounted
## What came of a conversation, written into the feed when it ends: how each person's feelings moved
## and which sentence did it, what they learned, and what they think of each other now.
##
## It only watches. It compares people before and after each line, changes nothing, and is not part of
## a save, so it can be switched off or taken out without touching how anybody behaves.

const Provenance = preload("res://scripts/talk/provenance.gd")
const TOLD := ["chat", "would", "share", "story", "nickname"]   # told as themselves, kept as a quote
const FEELINGS := ["affection", "respect", "grudge"]
const SMALLEST := 0.002
const QUOTE := 90
## Temple talk drops its verb endings ("Li Kai like the stars"). The log is not a person, so it does not.
const VERBS := {"do": "does", "have": "has", "like": "likes", "come": "comes", "want": "wants"}
## What the listener made of the line, strongest first.
const TOOK_IT := [
	["caught", "saw through the lie"], ["not_there", "knows they were not there"], ["seen_through", "saw what they were after"],
	["fake_seen", "could tell it was put on"], ["overstep", "found it out of line"], ["insulted", "was insulted"],
	["flattery", "heard flattery"], ["misquoted", "never said that"], ["changed_mind", "noticed the change of story"],
	["innocent", "did not do it"], ["guilty", "knows it is true"], ["disbelieved", "did not believe it"],
	["convinced", "was talked round"], ["injoke", "remembered the joke"], ["crush", "is sweet on them"],
	["liked", "enjoyed it"], ["agrees", "agrees"], ["differs", "disagrees"],
]

var sim
var notes := {}      # conversation id -> {moves: {from: {to: {affection, respect, grudge, why}}}, learned: {id: [text]}}


func _init(world) -> void:
	sim = world


# ---------------------------------------------------------------- watching a line

func _look(people: Array) -> Dictionary:
	var out := {}
	for d in people:
		var rel := {}
		for id in d.rel:
			rel[id] = d.rel[id].duplicate()
		out[d.id] = {"rel": rel, "beliefs": d.mind.beliefs.duplicate()}
	return out


## Call before a line lands, and hand the result to after().
func before(s: Dictionary, sp, li, near: Array) -> Dictionary:
	var people := [sp, li]
	for id in [s.opener, s.other] + s.get("joined", []):
		if sim.by_id.has(id) and not sim.by_id[id] in people:
			people.append(sim.by_id[id])
	for d in near:
		if not d in people:
			people.append(d)
	return _look(people)


func after(s: Dictionary, rec: Dictionary, was: Dictionary) -> void:
	var note := _note(s)
	for id in was:
		_compare(note, int(id), was[id], rec)
	for k in rec.line.ideas.size():
		if rec.line.ideas[k].i in TOLD and rec.has("parts") and k < rec.parts.size():
			for id in rec.heard:
				if k < rec.heard[id].size() and not rec.heard[id][k].get("misquoted", false):
					_learn(note, int(id), "%s said %s" % [_name(rec.speaker), _quote(rec.parts[k])])


func _note(s: Dictionary) -> Dictionary:
	if not notes.has(s.id):
		notes[s.id] = {"moves": {}, "learned": {}}
	return notes[s.id]


func _compare(note: Dictionary, id: int, was: Dictionary, rec: Dictionary) -> void:
	var d = sim.by_id[id]
	for to in d.rel:
		var old: Dictionary = was.rel.get(to, {})
		var size := 0.0
		var by := {}
		for f in FEELINGS:
			by[f] = float(d.rel[to][f]) - float(old.get(f, 0.0))
			size = maxf(size, absf(by[f]))
		if size < SMALLEST:
			continue
		var row: Dictionary = note.moves.get_or_add(id, {}).get_or_add(to, {"affection": 0.0, "respect": 0.0, "grudge": 0.0, "why": {}, "most": 0.0})
		for f in FEELINGS:
			row[f] += by[f]
		if size > row.most:
			row.most = size
			row.why = rec
	for key in d.mind.beliefs:
		var b: Dictionary = d.mind.beliefs[key]
		if b.has("text") and not is_same(b, was.beliefs.get(key)) and not str(key).begins_with("story:"):
			var text: String = str(b.text).replace("{who}", _name(int(b.get("about", -1)))).replace("{partner}", _name(int(b.get("partner", -1))))
			if b.has("claim"):
				text = sim.conversations.words.clause(b.claim, null, null)
			_learn(note, id, _plain(text, _name(int(b.get("about", -1)))) + _told_by(b, id))


## Who it came from. Only All-seeing says whether it is true: the listener has no way to know.
func _told_by(b: Dictionary, id: int) -> String:
	var from: int = Provenance.teller(sim, b, sim.by_id[id])
	var out := " (%s's word)" % _name(from) if from >= 0 and from != int(b.get("about", -1)) else ""
	if not b.get("truth", true) and sim.all_seeing and sim.mode != null and sim.mode.watch:
		out += " (not true)"
	return out


func _plain(text: String, who: String) -> String:
	text += " "
	for verb in VERBS:
		text = text.replace("%s %s " % [who, verb], "%s %s " % [who, VERBS[verb]])
	return text.strip_edges()


func _learn(note: Dictionary, id: int, text: String) -> void:
	var list: Array = note.learned.get_or_add(id, [])
	if not text in list:
		list.append(text)


# ---------------------------------------------------------------- writing it down

## The conversation is over. was is a last look from before anything that ending it did, and why says what.
func close(s: Dictionary, was := {}, why := "") -> void:
	if not notes.has(s.get("id", -1)):
		return
	var note: Dictionary = notes[s.id]
	notes.erase(s.id)
	for id in was:
		_compare(note, int(id), was[id], {"why": why if why != "" else "being left without an answer"})
	var talkers: Array = ([s.opener, s.other] + s.get("joined", [])).filter(func(id): return sim.by_id.has(id))
	var lines := []
	for id in talkers:
		var mine := _lines_for(note, id, talkers)
		lines.append_array(mine)
	for id in note.moves:
		if not id in talkers:
			for to in note.moves[id]:
				lines.append("%s overheard, and %s" % [_link(id), _move(id, to, note.moves[id][to], false)])
	for id in note.learned:
		if not id in talkers:
			lines.append("%s overheard: %s" % [_link(id), "; ".join(PackedStringArray(note.learned[id]))])
	sim.log_talk("What came of the talk between %s:\n%s" % [" and ".join(PackedStringArray(talkers.map(func(id): return _link(id)))),
		"\n".join(PackedStringArray(lines.map(func(t): return "    • " + t)))], talkers)


func _lines_for(note: Dictionary, id: int, talkers: Array) -> Array:
	var out := []
	var moves: Dictionary = note.moves.get(id, {})
	for to in talkers:
		if to != id:
			out.append("%s %s.\n       [color=#d8b060]Now %s %s[/color]" % [_link(id), _move(id, to, moves[to], true) if moves.has(to) else "feels the same as before about " + _name(to), _name(id), _stands(id, to)])
	for to in moves:
		if not to in talkers:
			out.append("%s %s" % [_link(id), _move(id, to, moves[to], true)])
	if note.learned.has(id):
		out.append("%s learned: %s" % [_link(id), "; ".join(PackedStringArray(note.learned[id]))])
	return out


func _move(id: int, to: int, row: Dictionary, quote: bool) -> String:
	var parts := []
	for f in [["affection", "likes %s more", "likes %s less"], ["respect", "respects %s more", "respects %s less"], ["grudge", "resents %s more", "resents %s less"]]:
		var v: float = row[f[0]]
		if absf(v) >= SMALLEST:
			parts.append("%s (%s)" % [f[1 if v > 0.0 else 2] % _name(to), _signed(v)])
	var text: String = " and ".join(PackedStringArray(parts)) if not parts.is_empty() else "ends up feeling the same about %s" % _name(to)
	if row.why.is_empty():
		return text
	if row.why.has("why"):
		return text + ", for " + row.why.why
	if not quote:
		return text
	text += ", mostly because %s said %s" % [_name(row.why.speaker), _quote(str(row.why.text).trim_suffix("."))]
	var ctxs: Array = row.why.heard.get(id, [])
	for t in TOOK_IT:
		if ctxs.any(func(c): return c.get(t[0], false)):
			return text + " (%s %s)" % [_name(id), t[1]]
	return text


func _stands(a: int, b: int) -> String:
	var r: Dictionary = sim.by_id[a].rel.get(b, {"affection": 0.0, "respect": 0.0, "grudge": 0.0})
	return "%s (liking %.2f, respect %.2f, grudge %.2f)" % [word(r) % _name(b), r.affection, r.respect, r.grudge]


## One plain phrase for how somebody feels about somebody, %s being the other.
static func word(r: Dictionary) -> String:
	if float(r.grudge) > 0.5:
		return "hates %s"
	if float(r.grudge) > 0.25:
		return "resents %s"
	if float(r.affection) >= 0.6:
		return "is a close friend to %s"
	if float(r.affection) >= 0.3:
		return "thinks of %s as a friend"
	if float(r.affection) > 0.08:
		return "is warm to %s"
	if float(r.affection) < -0.3:
		return "dislikes %s"
	if float(r.affection) < -0.08:
		return "is cool to %s"
	return "has no strong feelings about %s"


## Small changes keep a third figure, so that they never read as nothing.
static func _signed(v: float) -> String:
	return ("%+.2f" if absf(v) >= 0.0095 else "%+.3f") % v


static func _quote(text: String) -> String:
	text = text.strip_edges()
	return "“%s”" % (text if text.length() <= QUOTE else text.left(QUOTE - 1).strip_edges() + "…")


func _name(id: int) -> String:
	return sim.by_id[id].short_name() if sim.by_id.has(id) else "somebody"


func _link(id: int) -> String:
	return sim.link(sim.by_id[id])
