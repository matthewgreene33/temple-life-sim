extends RefCounted
## The Why Scroll: the real reasons behind what people do and feel, kept when the game uses them.
##
## Nothing here makes a reason up. A decision keeps the parts of the score that won it, a feeling
## keeps the changes that built it, and where nothing was kept the page says so.
## Recording never rolls dice or writes to the feed, so a Season plays out the same with or without it.

const MindData = preload("res://scripts/mind/mind_data.gd")
const Provenance = preload("res://scripts/talk/provenance.gd")

const ENTRIES := 24        # changes remembered for each person somebody has feelings about
const CLOSE := 0.03        # a choice won by less than this was close

const NEEDS := {"fun": "wants some fun", "social": "wants company", "spirit": "wants peace of spirit",
	"comfort": "wants to be comfortable", "esteem": "wants to be thought well of", "novelty": "wants something new"}
## Kinds of task that only come up in one circumstance, said plainly. %s is who.
const DUTIES := {"elders:call_drill": "it is time for %s to lead the yard drill", "elders:meeting": "%s is due at the Elders' meeting",
	"elders:round": "%s has a round of inspection to walk", "elders:court": "%s has cases waiting to be heard",
	"elders:escort_gate": "%s is due at the gate for an escort", "kitchen:": "there is kitchen business for %s",
	"rite:": "a temple rite calls %s", "works:": "something needs repair and %s took it on", "law_": "the Hall of Discipline has business with %s",
	"word_": "%s saw or heard something that has to be acted on", "laundry": "%s's clothes need washing",
	"meditate": "%s has cultivation to work on", "breathe": "%s is working on their breathing", "teach": "%s has a student to teach",
	"treat": "somebody needs %s to treat them", "rampage": "%s's qi has gone wrong", "lineage:": "%s's path as master or student called for it",
	"season:": "what is happening this Season calls %s", "w:": "there is work for %s out on the grounds"}
const FEELINGS := {"affection": "Affection", "respect": "Respect", "grudge": "Grudge"}


# ---------------------------------------------------------------- recording

## One change in how d feels about somebody. delta is what actually changed.
static func bond(d, other_id: int, key: String, delta: float, why: String, day := -1, event := -1) -> void:
	if why == "" or delta == 0.0 or d.sim == null:
		return
	var list: Array = d.history.get_or_add(other_id, [])
	if day < 0:
		day = d.sim.day()
	for e in list:
		if e.day == day and e.key == key and e.why == why and e.event == event and signf(e.delta) == signf(delta):
			e.delta += delta
			e.times += 1
			return
	var other = d.sim.by_id.get(other_id)
	d.history_serial += 1
	# "then" is what the other one was doing at the time, with its own reasons.
	list.append({"n": d.history_serial, "day": day, "key": key, "delta": delta, "why": why, "times": 1, "event": event,
		"then": {} if other == null else other.choice})
	if list.size() > ENTRIES:
		var weakest := 0
		for i in range(1, list.size() - 1):
			if absf(list[i].delta) < absf(list[weakest].delta):
				weakest = i
		list.remove_at(weakest)


## Changes a feeling and remembers why. For the places that set respect or grudge directly.
static func shift(d, other, key: String, to: float, why: String, day := -1, event := -1) -> void:
	var r: Dictionary = d.rel_to(other.id)
	var before: float = r[key]
	r[key] = to
	bond(d, other.id, key, to - before, why, day, event)


# ---------------------------------------------------------------- decisions

## What d's choice of this goal rested on, at the moment it was made.
## cands is everything that was on the table, so a near miss can be named.
static func decided(d, key: String, cands: Array) -> Dictionary:
	var mine := -1.0
	var next := -1.0
	var next_key := ""
	for c in cands:
		if c.key == key:
			mine = maxf(mine, c.score)
		elif c.score > next:
			next = c.score
			next_key = c.key
	return {"who": d.id, "key": key, "day": d.sim.day(), "time": d.sim.minute_of_day(), "text": "",
		"parts": reasons(d, key), "runner": next_key, "margin": mine - next if mine >= 0.0 and next_key != "" else 1.0}


static func part(out: Array, amount: float, text: String, link := "") -> void:
	if amount != 0.0:
		out.append([amount, text, link])


static func trait_part(d, out: Array, amount: float, name: String, high := true) -> void:
	part(out, amount, "%s is %s" % [d.short_name(), trait_word(d, name, high)], "why:trait:%d:%s" % [d.id, name])


static func trait_word(d, name: String, high: bool) -> String:
	var ph: Dictionary = MindData.personality()["trait_phrases"].get(name + ("+" if high else "-"), {})
	return str(ph.get("adj", name if high else "lacking in " + name))


static func bond_part(d, other, out: Array, amount: float, text: String) -> void:
	part(out, amount, text % [d.short_name(), other.short_name()], "why:bond:%d:%d" % [d.id, other.id])


## [[amount, sentence, link]]. The amounts are the ones in disciple.candidates(), mind.score_action()
## and afterwards.candidates(); tests/test_why.gd checks they still add up.
static func reasons(d, key: String) -> Array:
	var sim = d.sim
	var out: Array = []
	var who: String = d.short_name()
	if key.begins_with("mind:"):
		var id := key.substr(5)
		if id.begins_with("join:"):
			part(out, 1.0, "others had started something and %s wanted to join" % who)
		elif d.mind != null and MindData.actions().has(id):
			var partner = sim.by_id.get(d.mind.partner_for.get(key, -1))
			d.mind.score_action(MindData.action(id), partner, out)
			var coping: String = MindData.personality()["coping"].get(d.coping, "")
			var stressed := 0.0
			for e in ["fear", "anger", "shame", "grief", "envy"]:
				stressed = maxf(stressed, float(d.mind.emo[e]))
			if id == coping and stressed > 0.5:
				part(out, 0.6 * stressed, "it is how %s copes when upset" % who)
		return out
	match key:
		"chat":
			part(out, 0.25, "people here stop to talk")
			trait_part(d, out, 0.4 * d.tv("sociability"), "sociability")
			part(out, d._jitter("chat"), "chance")
		"train":
			part(out, 0.3, "the afternoon is for training")
			trait_part(d, out, 0.4 * d.tv("diligence"), "diligence")
			part(out, d._jitter("train"), "chance")
		"spar":
			part(out, 0.2, "the afternoon is for training")
			trait_part(d, out, 0.25 * d.tv("diligence"), "diligence")
			trait_part(d, out, 0.2 * d.tv("temper"), "temper")
			part(out, d._jitter("spar"), "chance")
		"board":
			part(out, 0.15, "the notice board is there to be read")
			trait_part(d, out, 0.3 * d.tv("curiosity"), "curiosity")
			part(out, 0.2 if d.notices_read < sim.notices_version else -0.1,
				"there is a new notice" if d.notices_read < sim.notices_version else "there is nothing new on it")
			part(out, d._jitter("board"), "chance")
		"well":
			part(out, 0.15, "the well is a quiet place to sit")
			part(out, 0.2 if d.mood < 0.0 else 0.0, "%s is feeling low" % who)
			part(out, d._jitter("well"), "chance")
		"wander":
			part(out, 0.2, "there was nothing pressing to do")
			part(out, d._jitter("wander"), "chance")
		"chores":
			part(out, 0.45, "it is the hour for chores, and %s has one to do" % who)
			trait_part(d, out, 0.45 * d.tv("diligence"), "diligence")
		"slack":
			trait_part(d, out, (1.0 - d.tv("diligence")) * 0.75, "diligence", false)
			part(out, 0.1 if d.mood < -0.2 else 0.0, "%s is in a bad mood" % who)
			part(out, d._jitter("slack"), "chance")
		"sleep":
			part(out, 1.0, "it is night" if sim.is_night_for(d) else "%s is worn out" % who)
		"fight_beast":
			trait_part(d, out, 0.6 * d.tv("courage"), "courage")
			part(out, 0.4 * d.fighting, "%s can fight" % who)
		"hide":
			part(out, 1.0, "a beast is loose")
			trait_part(d, out, 0.6 * (1.0 - d.tv("courage")), "courage", false)
		"post_notices":
			part(out, 1.0, "posting the day's notices is the Prior's duty")
		"light_incense":
			part(out, 1.0, "lighting the incense is %s's duty" % who)
		"post_lost":
			part(out, 1.0, "%s has lost something and wants it known" % who)
		"promise":
			part(out, 1.0, "%s gave their word" % who)
		"plot":
			d.sim.conversations.ventures.reasons(d, out)
		"social_meeting":
			part(out, 1.0, "%s agreed to meet somebody" % who)
		_:
			_other_reasons(d, key, out)
	return out


static func _other_reasons(d, key: String, out: Array) -> void:
	var sim = d.sim
	var who: String = d.short_name()
	if key.begins_with("after:"):
		sim.conversations.afterwards.reasons(d, key.trim_prefix("after:"), out)
	elif key.begins_with("crime_"):
		var target = sim.by_id.get(int(d.scheme.get("target", -1)))
		if target != null and target != d:
			bond_part(d, target, out, 1.0, "%s has a scheme against %s")
			for row in [["pride", true], ["greed", true], ["honesty", false]]:
				var v: float = d.tv(row[0]) if row[1] else 1.0 - d.tv(row[0])
				if v > 0.6:
					trait_part(d, out, v * 0.4, row[0], row[1])
	elif key.begins_with("attend:"):
		var ev: Dictionary = sim.event_by_id(key.substr(7))
		if not ev.is_empty():
			part(out, 1.0, "%s is on today's schedule and %s means to be there" % [ev["name"], who])
	elif key.begins_with("cook:"):
		part(out, 1.0, "the meal is %s's to cook" % who)
	elif key == "elders:summoned" and sim.elders != null and sim.elders.summons.has(d.id):
		var s: Dictionary = sim.elders.summons[d.id]
		var elder = sim.by_id.get(int(s.elder))
		part(out, 1.0, "%s summoned %s: %s" % [elder.short_name() if elder != null else "An Elder", who, s.why])
	elif key == "law_serve":
		part(out, 1.0, "the Hall of Discipline gave %s a punishment" % who)
	elif key == "elders:join_drill" and sim.elders != null and sim.elders.drill_active():
		var teacher = sim.by_id.get(int(sim.elders.drill["teacher"]))
		part(out, 0.95, "%s is leading a drill" % (teacher.short_name() if teacher != null else "an Elder"))
		trait_part(d, out, 0.18 * d.tv("diligence"), "diligence")
	elif key.begins_with("env"):
		part(out, 1.0, "something is wrong around the temple: fire, smoke or cold")
	elif key.begins_with("w:treat:") or key.begins_with("w:rescue:") or key.begins_with("w:evacuate:"):
		var patient = sim.by_id.get(int(key.get_slice(":", 2)))
		if patient != null:
			bond_part(d, patient, out, 1.0, "%s saw that %s needs help")
	if out.is_empty():
		for prefix in DUTIES:
			if key.begins_with(prefix):
				part(out, 1.0, DUTIES[prefix] % who)
				return


# ---------------------------------------------------------------- before the Season

static func _find(sim, id: int) -> Dictionary:
	for e in sim.annals:
		if e.id == id:
			return e
	return {}


static func _line(e: Dictionary) -> String:
	return "  [color=#a89a80]%s[/color] [url=why:event:%d]%s[/url]\n" % ["Last year" if e.ago == 1 else "%d years ago" % e.ago, e.id, e.text]


## One thing that happened before the Season: what led to it, and what came of it.
static func _event(sim, id: int) -> Dictionary:
	var e := _find(sim, id)
	if e.is_empty():
		return {}
	var s := "%s\n\n" % e.text
	if e.get("played", false):
		if not e.blows.is_empty():
			s += "[b]How it went[/b]\n  %s\n\n" % "\n  ".join(PackedStringArray(e.blows))
	else:
		s += "[i]A story the temple tells. It was not played out by the game's rules.[/i]\n\n"
	if e.causes.is_empty():
		s += "[i]Nothing recorded led to this. The chain starts here.[/i]\n"
	else:
		s += "[b]Because[/b]\n"
		for c in e.causes:
			s += _line(_find(sim, c))
	var after: Array = sim.annals.filter(func(x): return id in x.causes)
	if not after.is_empty():
		s += "\n[b]What came of it[/b]\n"
		for x in after:
			s += _line(x)
	if not e.who.is_empty():
		s += "\n[b]Still here[/b]\n"
		for p in e.who:
			if sim.by_id.has(p):
				s += "  [url=why:life:%d]%s's years here[/url]\n" % [p, sim.by_id[p].short_name()]
	return {"title": "%s, %s" % ["Last year" if e.ago == 1 else "%d years ago" % e.ago, e.year], "text": s}


static func _life(sim, d) -> Dictionary:
	var mine: Array = sim.annals.filter(func(x): return d.id in x.who)
	mine.reverse()
	var s := ""
	for e in mine:
		s += _line(e)
	if s == "":
		s = "[i]Nothing from before this Season is written down about them.[/i]"
	return {"title": "%s's years here" % d.short_name(), "text": s}


# ---------------------------------------------------------------- dates

static func years_ago(ago: int) -> String:
	return "Last year" if ago == 1 else "%d years ago" % ago


## The changes to one feeling, one row for each thing that caused them, newest first. Everything
## one cause did is netted together, so a remark that both warmed and stung shows as one line.
static func dated(sim, list: Array) -> Array:
	var rows := {}
	for e in list:
		var at := "%d|%s|%d" % [e.day, e.why, e.event]
		if not rows.has(at):
			var date := "Day %d" % e.day
			var text: String = e.why
			var order: float = 1000000.0 + e.n
			if e.day < 1:
				var ev := _find(sim, e.event) if e.event >= 0 else {}
				if not ev.is_empty():
					date = years_ago(ev.ago)
					text = text.trim_suffix(", %d years ago" % ev.ago).trim_suffix(", last year")
					order = 1000.0 - ev.ago
				elif text.begins_with("between our families: "):
					date = "Family story"
					text = text.trim_prefix("between our families: ")
					order = -1.0
				else:
					date = "Before this Season"
					order = 0.0
			rows[at] = {"date": date, "why": text, "event": e.event, "net": {}, "up": {}, "down": {}, "times": 1, "then": -1, "order": order}
		var row: Dictionary = rows[at]
		row.net[e.key] = row.net.get(e.key, 0.0) + e.delta
		row["up" if e.delta > 0.0 else "down"][e.key] = true
		row.times = maxi(row.times, e.times)
		row.order = maxf(row.order, 1000000.0 + e.n) if e.day >= 1 else row.order
		if not e.then.is_empty():
			row.then = e.n
	var out: Array = rows.values()
	out.sort_custom(func(a, b): return a.order > b.order)
	return out


# ---------------------------------------------------------------- things that happened

## "What they were doing" under a happening: context that was kept, not a claim that it caused it.
static func _meanwhile(sim, id: int, c: Dictionary) -> String:
	var d = sim.by_id.get(id)
	if d == null:
		return ""
	if c.is_empty():
		return "\n[b]%s[/b]\n[i]Nothing was recorded about what they were doing.[/i]\n" % d.short_name()
	return "\n[b]%s had chosen %s[/b] (day %d %s)\n%s" % [d.short_name(), goal_name(c.key), c.day, sim.fmt_time(c.time), reason_lines(c.parts)]


static func _feed(sim, n: int) -> Dictionary:
	for e in sim.feed:
		if int(e.get("n", 0)) == n:
			var s: String = e.text + "\n\n[i]What the people in it were doing when it happened:[/i]\n"
			for id in e.get("then", {}):
				s += _meanwhile(sim, id, e.then[id])
			return {"title": "Why did this happen?", "text": s}
	return {}


static func _memory(sim, d, n: int) -> Dictionary:
	for m in d.memories:
		if int(m.get("n", -1)) != n:
			continue
		var event: int = m.get("event", -1)
		if event >= 0:
			return _event(sim, event)
		var s := "[color=#a89a80]Day %d %s[/color]\n%s\n" % [m.day, sim.fmt_time(m.time), m.text]
		if m.day <= 1 and m.get("then", {}).is_empty():
			s += "\n[i]They brought this with them. No event behind it is recorded.[/i]"
		else:
			s += _meanwhile(sim, d.id, m.get("then", {}))
		return {"title": "Why does %s remember this?" % d.short_name(), "text": s}
	return {}


## Why somebody believes something: who it came through. All-seeing also knows whether it is so.
static func _rumour(sim, d, key: String) -> Dictionary:
	var b: Dictionary = {}
	for k in d.mind.beliefs:
		if str(k) == key:
			b = d.mind.beliefs[k]
	if b.is_empty():
		return {}
	var s := "%s\n\n%s\n" % [sim.minds.rumour_text(b), Provenance.describe(sim, b, d)]
	var chain: Array = Provenance.of(sim, b, d).chain
	if not chain.is_empty():
		s += "\n[b]How it travelled[/b]\n"
		for link in chain:
			var teller = sim.by_id.get(int(link.id))
			if teller != null:
				s += "  Day %d: %s passed it on.   [url=why:bond:%d:%d][color=#d8b060]what %s feels about them[/color][/url]\n" % [
					int(link.day), teller.short_name(), d.id, teller.id, d.short_name()]
	s += "\n[i]%s[/i]" % ("It is true." if b.truth else "It is not true.")
	return {"title": "Why does %s believe this?" % d.short_name(), "text": s}


static func _hurt(sim, d, part: String) -> Dictionary:
	var h: Dictionary = d.hurts.get(part, {})
	if h.is_empty():
		return {}
	if h.has("event"):
		return _event(sim, h.event)
	var s := "[color=#a89a80]Day %d %s[/color]\n" % [h.day, sim.fmt_time(h.time)]
	s += "%s.\n" % (str(h.cause).left(1).to_upper() + str(h.cause).substr(1) if h.cause != "" else "How it happened was not recorded")
	s += _meanwhile(sim, d.id, h.then)
	return {"title": "%s's %s" % [d.short_name(), d.LIMB_NAMES[part]], "text": s}


static func _broke(sim, t: Vector2i) -> Dictionary:
	var p: Dictionary = sim.structures.parts.get(t, {})
	if not p.has("why"):
		return {}
	var w: Dictionary = p.why
	var by = sim.by_id.get(w.by)
	var s := "[color=#a89a80]Day %d %s[/color]\nThe %s was %s %s.\n" % [w.day, sim.fmt_time(w.time), p.name, "broken" if p.broken else "cracked", w.how]
	if by != null:
		s += "%s did it.\n" % by.short_name() if not by.short_name() in w.how else ""
		s += _meanwhile(sim, by.id, w.then)
	return {"title": "Why is the %s like this?" % p.name, "text": s}


# ---------------------------------------------------------------- pages

## A page of the scroll, for a link like "why:bond:3:8". {} if it no longer leads anywhere.
static func page(sim, meta: String) -> Dictionary:
	var bits := meta.split(":")
	if bits[1] == "event":
		return _event(sim, int(bits[2]))
	if bits[1] == "feed":
		return _feed(sim, int(bits[2]))
	if bits[1] == "broke":
		return _broke(sim, Vector2i(int(bits[2]), int(bits[3])))
	var d = sim.by_id.get(int(bits[2])) if bits.size() > 2 else null
	if d == null:
		return {}
	match bits[1]:
		"doing": return _doing(sim, d)
		"life": return _life(sim, d)
		"memory": return _memory(sim, d, int(bits[3]))
		"hurt": return _hurt(sim, d, bits[3])
		"rumour": return _rumour(sim, d, bits[3].uri_decode())
		"trait": return _trait(sim, d, bits[3])
		"bond":
			var o = sim.by_id.get(int(bits[3]))
			return {} if o == null else _bond(sim, d, o)
		"then":
			var o = sim.by_id.get(int(bits[3]))
			for e in d.history.get(int(bits[3]), []):
				if o != null and e.n == int(bits[4]):
					return _choice_page(sim, o, e.then, "What %s was doing then" % o.short_name())
	return {}


static func goal_name(key: String) -> String:
	if key.begins_with("mind:join:"):
		return "joining the others"
	if key.begins_with("mind:"):
		return str(MindData.action(key.substr(5)).get("name", key)).to_lower()
	const NAMES := {"elders:join_drill": "joining the yard drill", "elders:call_drill": "leading the yard drill", "elders:meeting": "the Elders' meeting",
		"elders:round": "an inspection round", "elders:court": "hearing cases", "laundry": "doing laundry","chat": "going to talk to somebody", "train": "training", "spar": "sparring", "board": "reading the notices",
		"well": "sitting by the well", "wander": "strolling", "chores": "doing chores", "slack": "skipping chores",
		"sleep": "sleeping", "fight_beast": "fighting the beast", "hide": "hiding", "meditate": "meditating"}
	if NAMES.has(key):
		return NAMES[key]
	return key.get_slice(":", 0).replace("_", " ") + " business"


static func _doing(sim, d) -> Dictionary:
	if d.choice.is_empty() or d.choice.key != d.goal_key:
		return {"title": "Why, %s?" % d.short_name(),
			"text": "[b]%s[/b]\n\n[i]No reason was recorded for this. It may have been decided in the middle of something else.[/i]" % d.goal_text}
	var p := _choice_page(sim, d, d.choice, "Why, %s?" % d.short_name())
	p.text = "[b]%s[/b]\n\n%s" % [d.goal_text, p.text]
	return p


static func _choice_page(sim, d, c: Dictionary, title: String) -> Dictionary:
	if c.is_empty():
		return {"title": title, "text": "[i]Nothing was recorded.[/i]"}
	var s := "[color=#a89a80]Day %d %s: %s chose %s.[/color]\n\n" % [c.day, sim.fmt_time(c.time), d.short_name(), goal_name(c.key)]
	s += reason_lines(c.parts)
	if c.margin < CLOSE and c.runner != "":
		s += "\n[i]It was close. %s nearly chose %s.[/i]" % [d.short_name(), goal_name(c.runner)]
	return {"title": title, "text": s}


## "Mostly ...", "Partly ...", "Despite ...": strength in words, never numbers.
static func reason_lines(parts: Array) -> String:
	var total := 0.0
	var merged := {}
	for p in parts:
		var at: String = p[1]
		if not merged.has(at):
			merged[at] = [0.0, at, p[2]]
		merged[at][0] += float(p[0])
	var rows: Array = merged.values()
	rows.sort_custom(func(a, b): return a[0] > b[0])
	for r in rows:
		total += maxf(0.0, r[0])
	if total <= 0.0:
		return "[i]The reasons for this kind of task are not recorded yet.[/i]\n"
	var s := ""
	for r in rows:
		var share: float = absf(r[0]) / total
		if share < 0.07:
			continue
		var word := "Despite:" if r[0] < 0.0 else ("Mostly:" if share >= 0.4 else ("Partly:" if share >= 0.18 else "A little:"))
		var text: String = r[1] if r[2] == "" else "[url=%s]%s[/url]" % [r[2], r[1]]
		s += "[color=#a89a80]%s[/color] %s\n" % [word, text]
	return s


static func _trait(_sim, d, name: String) -> Dictionary:
	var high: bool = d.tv(name) >= 0.5
	var s := "%s is %s.\n\n" % [d.short_name(), trait_word(d, name, high)]
	var grew: Array = d.growth.get(name, [])
	if grew.is_empty():
		s += "[i]This is who they were when the Season began. The chain ends here.[/i]"
	else:
		s += "[b]It has been changing:[/b]\n"
		for g in grew:
			s += "  Day %d: more %s, after %s\n" % [g.day, trait_word(d, name, g.up), g.after]
	return {"title": "Why is %s like this?" % d.short_name(), "text": s}


static func _bond(sim, d, o) -> Dictionary:
	var r: Dictionary = d.rel_to(o.id)
	var s := ""
	for key in ["affection", "grudge", "respect"]:
		var v: float = r[key]
		if absf(v) >= 0.05:
			var how := "a great deal" if absf(v) >= 0.6 else ("a fair amount" if absf(v) >= 0.25 else "a little")
			s += "[b]%s:[/b] %s%s\n" % [FEELINGS[key], "below none, " if v < 0.0 else "", how]
	var list: Array = d.history.get(o.id, [])
	if list.is_empty():
		s += "\n[i]Nothing that happened this Season built this up. It comes from before.[/i]\n"
	else:
		s += "\n[b]What built this[/b]  [i](newest first)[/i]\n"
		for row in dated(sim, list):
			var changes := PackedStringArray()
			for key in ["affection", "grudge", "respect"]:
				var delta: float = row.net.get(key, 0.0)
				if not is_zero_approx(delta):
					changes.append("%s %s%s" % ["more" if delta > 0.0 else "less", FEELINGS[key].to_lower(),
						" on balance (it pushed both ways)" if row.up.has(key) and row.down.has(key) else ""])
			var text: String = row.why if row.event < 0 else "[url=why:event:%d]%s[/url]" % [row.event, row.why]
			s += "  [color=#a89a80]%s[/color] %s: %s%s" % [row.date, ", ".join(changes) if not changes.is_empty() else "no change in the end",
				text, " (%d times)" % row.times if row.times > 1 else ""]
			if row.then >= 0:
				s += "  [url=why:then:%d:%d:%d]why %s?[/url]" % [d.id, o.id, row.then, o.short_name()]
			s += "\n"
		s += "\n[i]Feelings also fade, and some small or old changes are not kept.[/i]\n"
	s += "\n[url=why:bond:%d:%d]And what %s feels about %s[/url]" % [o.id, d.id, o.short_name(), d.short_name()]
	return {"title": "%s about %s" % [d.short_name(), o.short_name()], "text": s}
