extends RefCounted
## One NPC's mind (npc-minds.md §2-§8): personality, needs, emotions, memories, beliefs,
## ambitions, and the utility scoring that picks actions from the data-driven library.
##
## The disciple's own mind (disciple.gd) still owns the daily schedule, meals, prayer, chores,
## combat and the theft plot. This mind adds candidate goals ("mind:<action id>") to the same
## utility contest, so routine still wins at routine times and personality fills everything else.

const Why = preload("res://scripts/why/why.gd")
const MindData = preload("res://scripts/mind/mind_data.gd")

const MAX_MEMORIES := 60
const DAY_CAP := 0.9          # free-time actions stay below scheduled events (0.95)
const NIGHT_BONUS := 0.15     # night actions compete with sleep (1.0)
const NIGHT_CAP := 1.2
const AMBITION_BONUS := 0.5
const TOP_CANDIDATES := 6

var d                          # the disciple this mind belongs to
var sim
var rng: RandomNumberGenerator

# ---- personality (§3)
var spikes: Array = []         # e.g. ["dragon obsession", "honesty-", "loyalty+"]
var values := {}               # value -> weight (top three positive, maybe one scorned)
var affinity := {}             # topic -> {kind: love|fear|covet|disdain, w}
var obsession := ""
var contradiction := {}
var flags := {}
var hook := ""
var archetype := ""
var voice := {}                # {tics: [...], terse: bool}

# ---- inner state
var needs := {}
var emo := {}
var memories: Array = []       # {day, t, text, tags, topics, who, valence, salience}
var topic_op := {}             # topic -> opinion grown from memories
var action_op := {}            # action id -> how it went last times
var beliefs := {}              # key -> belief (see mind_system.gd)
var learned_interests := {}    # disciple id -> interests they have told me about
var told := {}                 # key -> {id: true}: who I think knows (theory of mind, §6)
var today := {}                # action id -> times done today
var day_tags := {}             # growth tags collected today

# ---- people and projects
var crush_id := -1
var rival_id := -1
var sworn := {}                # sworn siblings: id -> true
var pet := ""
var society := {}              # {name, members: [ids]} if they founded one
var member_of := -1            # founder id of a society they joined
var has_manual := false
var techniques: Array = []
var novel_chapters := 0
var silent_until := -1.0
var ambition := {}             # {id, name, step, count, method, target, stuck}
var done_ambitions: Array = []
var done_with := {}            # action id -> {partner id: true}, for once-per-partner actions

# ---- debug / expression
var partner_for := {}          # goal key -> who it would be done with
var last_scores: Array = []    # [[score, key]] from the last think, for the inspect panel
var quirk_timer := 60.0
var pending := {}              # action id -> partner id chosen at plan time


func setup(disciple) -> void:
	d = disciple
	sim = disciple.sim
	rng = disciple.rng
	var p: Dictionary = MindData.personality()
	for n in p["needs"].keys():
		needs[n] = rng.randf_range(0.1, 0.4)
	for e in p["emotions"].keys():
		emo[e] = 0.0
	quirk_timer = rng.randf_range(30.0, 120.0)


func tv(t: String) -> float:
	if t == "energy":
		return d.energy
	return float(d.traits.get(t, 0.5))


func now() -> float:
	return sim.total_minutes


# ================================================================ ticking

func comfort_limits_meditation() -> bool:
	return sim.get("player_needs_effects") == true and d.get("controlled") == true and float(needs.get("comfort", 0.0)) >= 0.75


func spirit_steadies_fear() -> bool:
	return sim.get("player_needs_effects") == true and d.get("controlled") == true and float(needs.get("spirit", 1.0)) <= 0.25


func tick(m: float) -> void:
	var p: Dictionary = MindData.personality()
	for n in needs.keys():
		var def: Dictionary = p["needs"][n]
		var rate: float = def["rate"]
		if def["trait"] != "":
			rate *= 0.5 + tv(def["trait"])
		needs[n] = clampf(needs[n] + rate * m, 0.0, 1.0)
	var act_needs: Dictionary = p["activity_needs"].get(d.activity, {})
	for n in act_needs.keys():
		needs[n] = clampf(needs[n] + float(act_needs[n]) * m, 0.0, 1.0)
	var val := 0.0
	for e in emo.keys():
		var lv: float = emo[e]
		if lv <= 0.0:
			continue
		var ed: Dictionary = p["emotions"][e]
		var recovery := 1.35 if e == "fear" and spirit_steadies_fear() else 1.0
		emo[e] = maxf(0.0, lv - float(ed["decay"]) * m * (0.5 + lv) * recovery)
		val += float(ed["valence"]) * lv
	d.mood = clampf(d.mood + val * 0.0015 * m, -1.0, 1.0)
	# Quirks are seen early and often (§10).
	quirk_timer -= m
	if quirk_timer <= 0.0:
		quirk_timer = rng.randf_range(80.0, 200.0)
		if not d.asleep and not d.down and d.bark_left <= 0.0 and d.activity not in ["pray", "lead_prayer", "fight"]:
			var q: Dictionary = MindData.quirk_by_text(d.quirks[rng.randi_range(0, d.quirks.size() - 1)]) if not d.quirks.is_empty() else {}
			if not q.is_empty() and not q["lines"].is_empty():
				d.say(q["lines"][rng.randi_range(0, q["lines"].size() - 1)])


func new_day() -> void:
	today.clear()
	# Memories fade; strong ones stick (§5).
	for mm in memories:
		mm["salience"] = float(mm["salience"]) * (0.97 if float(mm["salience"]) > 0.6 else 0.88)
	memories = memories.filter(func(mm): return float(mm["salience"]) > 0.08)
	_grow()
	if ambition.is_empty() and sim.day() > 1:
		pick_ambition()
	elif not ambition.is_empty():
		ambition["stuck"] = int(ambition.get("stuck", 0)) + 1
		if int(ambition["stuck"]) >= 3:
			ambition["method"] = ""   # try another way to the same goal
			ambition["stuck"] = 0


## Repeated experiences shift traits a little (§5: NPCs grow during a Season).
const GREW_AFTER := {"won_fight": "winning a fight", "lost_fight": "losing a fight", "praised": "being praised",
	"humiliated": "being humiliated", "survived_fear": "facing something frightening"}


func _grow() -> void:
	var p: Dictionary = MindData.personality()
	for rule in p["growth"]:
		var n: int = int(day_tags.get(rule["tag"], 0))
		if n <= 0:
			continue
		var t: String = rule["trait"]
		var before: float = d.tv(t)
		d.traits[t] = clampf(before + float(rule["amount"]) * float(n), 0.02, 0.98)
		if d.traits[t] != before:
			d.growth.get_or_add(t, []).append({"day": sim.day(), "up": d.traits[t] > before, "after": GREW_AFTER.get(rule["tag"], "what happened that day")})
		if absf(d.traits[t] - before) > 0.04:
			var ph: Dictionary = p["trait_phrases"].get(t + ("+" if d.traits[t] > before else "-"), {})
			sim.log_event("%s is growing more %s." % [sim.link(d), ph.get("adj", t)], false)
	day_tags.clear()


# ================================================================ emotions & memory

func feel(e: String, amount: float) -> void:
	if not emo.has(e):
		return
	emo[e] = clampf(float(emo[e]) + amount, 0.0, 1.0)


func dominant_emotion(min_level := 0.25) -> String:
	var best := ""
	var best_v := min_level
	for e in emo.keys():
		if float(emo[e]) > best_v:
			best_v = emo[e]
			best = e
	return best


func remember(text: String, salience: float, tags: Array = [], topics: Array = [], who: Array = [], valence := 0.0) -> void:
	memories.append({"day": sim.day(), "t": sim.minute_of_day(), "text": text, "tags": tags, "topics": topics,
		"who": who, "valence": valence, "salience": salience})
	if memories.size() > MAX_MEMORIES:
		memories.sort_custom(func(a, b): return float(a["salience"]) > float(b["salience"]))
		memories.resize(MAX_MEMORIES)
	for t in tags:
		day_tags[t] = int(day_tags.get(t, 0)) + 1
	# Opinions about topics grow from memories ("fire is terrible", §5).
	for tp in topics:
		topic_op[tp] = clampf(float(topic_op.get(tp, 0.0)) + valence * salience * 0.3, -1.0, 1.0)
		if absf(topic_op[tp]) > 0.6 and not affinity.has(tp):
			affinity[tp] = {"kind": "love" if topic_op[tp] > 0 else "fear", "w": 0.5}
			sim.log_event("%s has come to %s %s." % [sim.link(d), "love" if topic_op[tp] > 0 else "fear", topic_name(tp)], false)
	if salience >= 0.4:
		d.memories.append({"day": sim.day(), "time": sim.minute_of_day(), "text": text, "salience": salience})
		if d.memories.size() > 30:
			d.memories.remove_at(0)


## Called by disciple.add_memory, so memories from the rest of the sim (duels, praise, spills)
## also feed growth and grudges here.
func on_memory(text: String, salience: float) -> void:
	# Hearing a story about a fight or praise is not experiencing it.
	if text.begins_with("I heard "):
		return
	var low := text.to_lower()
	var tags: Array = []
	if low.contains("won a duel"):
		tags.append("won_fight")
	if low.contains("lost a duel") or low.contains("knocked down"):
		tags.append("lost_fight")
	if low.contains("praised"):
		tags.append("praised")
	if low.contains("laughed") or low.contains("mocked"):
		tags.append("humiliated")
	if tags.is_empty():
		return
	for t in tags:
		day_tags[t] = int(day_tags.get(t, 0)) + 1
	if "humiliated" in tags or "lost_fight" in tags:
		feel("shame", 0.3 * (0.5 + tv("pride")))
		feel("anger", 0.2 * (0.5 + tv("temper")))
	if "praised" in tags or "won_fight" in tags:
		feel("pride", 0.4)
		feel("joy", 0.3)


# ================================================================ personality helpers

func topic_name(t: String) -> String:
	return MindData.personality()["topics"].get(t, t)


## -2..+2: how drawn to (or repelled by) a topic this person is.
func affinity_of(topic: String) -> float:
	if not affinity.has(topic):
		return float(topic_op.get(topic, 0.0)) * 0.5
	var a: Dictionary = affinity[topic]
	var w: float = a["w"]
	var v := 0.0
	match a["kind"]:
		"love": v = w
		"covet": v = w * 0.8
		"fear": v = -w * 1.2
		"disdain": v = -w * 0.5
	if topic == obsession:
		v *= 2.0
	return v


func loves(topic: String) -> bool:
	return affinity.has(topic) and affinity[topic]["kind"] in ["love", "covet"]


func favorite_topics() -> Array:
	var topics: Array = affinity.keys().filter(loves)
	topics.sort_custom(func(a, b): return affinity_of(a) > affinity_of(b) if affinity_of(a) != affinity_of(b) else a < b)
	return topics


func learn_interest(person_id: int, topic: String) -> void:
	var topics: Array = learned_interests.get_or_add(person_id, [])
	if not topics.has(topic):
		topics.append(topic)


func interests_known_about(person_id: int) -> Array:
	return learned_interests.get(person_id, [])


func shared_interests_with(person_id: int) -> Array:
	return interests_known_about(person_id).filter(loves)


func fears(topic: String) -> bool:
	return affinity.has(topic) and affinity[topic]["kind"] == "fear"


var _weighing := false
var _tag_pull := {}


func tag_attraction(tag: String) -> float:
	if _weighing and _tag_pull.has(tag):
		return _tag_pull[tag]
	var weights: Dictionary = MindData.personality()["tag_traits"].get(tag, {})
	var s := 0.0
	for t in weights:
		s += float(weights[t]) * (tv(t) - 0.5) * 2.0
	s = clampf(s, -1.5, 1.5)
	if _weighing:
		_tag_pull[tag] = s
	return s


func rival():
	if rival_id >= 0 and sim.by_id.has(rival_id):
		return sim.by_id[rival_id]
	var best = null
	var best_g := 0.2
	for k in d.rel.keys():
		var g: float = d.rel[k]["grudge"]
		if g > best_g:
			best_g = g
			best = sim.by_id[k]
	return best


func crush():
	if crush_id >= 0 and sim.by_id.has(crush_id):
		return sim.by_id[crush_id]
	return null


func fill(text: String, partner = null, as_links := false) -> String:
	var who: String = sim.link(d) if as_links else d.given_name
	var out := text.replace("{who}", who)
	if partner != null:
		out = out.replace("{partner}", sim.link(partner) if as_links else partner.given_name)
		out = out.replace("{partner_name}", partner.given_name)
	out = out.replace("{topic}", topic_name(obsession) if obsession != "" else "the Buddha")
	out = out.replace("{pet}", pet if pet != "" else _wanted_pet())
	out = out.replace("{society}", society.get("name", "Hidden Lotus"))
	out = out.replace("{focus}", sim.focus["short"])
	out = out.replace("{room}", sim.map.room_name(d.duty_room) if d.duty_room != "" else "courtyard")
	var r = rival()
	out = out.replace("{rival}", r.given_name if r != null else "nobody")
	var c = crush()
	out = out.replace("{crush}", c.given_name if c != null else "nobody")
	return out


func _wanted_pet() -> String:
	var pets: Dictionary = MindData.personality()["pets"]
	for t in pets.keys():
		if loves(t):
			return pets[t]
	return pets["_default"]


## Lines go through the person's voice (§3g): a tic now and then, and the terse say less.
func voiced(line: String) -> String:
	if voice.get("terse", false) and rng.randf() < 0.3:
		return "Hm."
	var tics: Array = voice.get("tics", [])
	if not tics.is_empty() and rng.randf() < 0.25:
		return line + " " + tics[rng.randi_range(0, tics.size() - 1)]
	return line


func say_line(lines: Array, partner = null) -> void:
	if lines.is_empty():
		return
	if silent_until > now():
		d.say("(mimes it, silently)")
		return
	d.say(voiced(fill(lines[rng.randi_range(0, lines.size() - 1)], partner)))


func react(e: String) -> void:
	var lines: Array = MindData.personality().get("reactions", {}).get(e, [])
	if not lines.is_empty() and d.bark_left <= 0.0 and not d.asleep:
		d.say(voiced(lines[rng.randi_range(0, lines.size() - 1)]))


# ================================================================ choosing actions (§7)

func _period_ok(when: String, night: bool, chores: bool) -> bool:
	var m: float = sim.minute_of_day()
	match when:
		"free":
			return not night and not chores
		"day":
			return not night
		"evening":
			return not night and m >= 1095.0
		"night":
			return night and (m >= 1260.0 or m < 240.0) and d.energy > 0.3
		"chores":
			return chores
		"any":
			return true
	return false


func _req_ok(a: Dictionary) -> bool:
	var req: Dictionary = a["req"]
	if a["id"]=="share_food" and sim.kitchen.snack_slot(d).is_empty():
		return false
	if a["id"]=="play_with_cats" and not sim.animals.has_playable_cat(d):
		return false
	for t in req.get("min", {}).keys():
		if tv(t) < float(req["min"][t]):
			return false
	for t in req.get("max", {}).keys():
		if tv(t) > float(req["max"][t]):
			return false
	if req.has("roles") and not (d.role in req["roles"]):
		return false
	if req.get("crush", false) and crush() == null:
		return false
	if req.get("obsession", false) and obsession == "":
		return false
	if req.get("obsession_object", false) and obsession == "":
		return false
	if req.has("rival_grudge"):
		var r = rival()
		if r == null or float(d.rel_to(r.id)["grudge"]) < float(req["rival_grudge"]) and rival_id != r.id:
			return false
	if req.get("no_rival", false) and rival() != null:
		return false
	if req.get("has_pet", false) and pet == "":
		return false
	if req.get("no_pet", false) and pet != "":
		return false
	if req.get("has_manual", false) and not has_manual:
		return false
	if req.has("society_members") and society.get("members", []).size() < int(req["society_members"]):
		return false
	if req.has("mood_below") and d.mood >= float(req["mood_below"]):
		return false
	if a["once_per_day"] and today.has(a["id"]):
		return false
	# The temple's own officers do not break its rules (yet).
	if a["forbidden"] and d.role == "prior":
		return false
	return true


func candidates(night: bool, in_chores: bool) -> Array:
	var out: Array = []
	if d.down or d.fight != null:
		return out
	var chores: bool = in_chores and (d.role == "outer" or d.role == "incense") and not d.chores_done
	var scored: Array = []
	var coping_id: String = MindData.personality()["coping"].get(d.coping, "")
	var stressed := 0.0
	for e in ["fear", "anger", "shame", "grief", "envy"]:
		stressed = maxf(stressed, float(emo[e]))
	sim.minds.weigh(true)
	_tag_pull.clear()
	_weighing = true
	for a in MindData.actions().values():
		var id: String = a["id"]
		var coping: bool = id == coping_id and stressed > 0.5
		if not _period_ok(a["when"], night, chores) and not (coping and not night):
			continue
		if not _req_ok(a):
			continue
		var partner = null
		if a["partner"] != "":
			partner = sim.minds.choose_partner(d, a["partner"])
			if partner == null:
				continue
			if a.get("once_per_partner", false) and done_with.get(id, {}).has(partner.id):
				continue
		var s := score_action(a, partner)
		if coping:
			s += 0.6 * stressed   # the pressure valve (§3f)
		if night:
			s = minf(s + NIGHT_BONUS, NIGHT_CAP)
		else:
			s = minf(s, DAY_CAP if not coping else 1.0)
		if s > 0.05:
			scored.append([s, "mind:" + id])
			partner_for["mind:" + id] = partner.id if partner != null else -1
	sim.minds.weigh(false)
	_weighing = false
	scored.append_array(sim.minds.join_candidates(d, night))
	scored.sort_custom(func(x, y): return x[0] > y[0])
	last_scores = scored.slice(0, TOP_CANDIDATES)
	for row in last_scores:
		out.append({"key": row[1], "score": row[0]})
	# Out-of-character moments need a reason (§9.6): the coward who runs in for a friend.
	var brave = sim.minds.friend_in_danger(d)
	if brave != null:
		out.append({"key": "fight_beast", "score": 1.15})
		if not today.has("brave_moment"):
			today["brave_moment"] = 1
			d.say("(remembers %s laughing at breakfast)" % brave.given_name)
			var who_text := "who is afraid of everything" if d.tv("courage") < 0.35 else "with no thought for themselves"
			sim.log_event("%s, %s, sees %s in danger and resolves to help." % [sim.link(d), who_text, sim.link(brave)], true)
			remember("Wanted to help %s in danger. Legs still shaking." % brave.short_name(), 0.9, ["survived_fear"], ["beast"], [brave.id], 0.5)
	return out


## parts, when given, collects what the score is made of (scripts/why/why.gd).
func score_action(a: Dictionary, partner, parts = null) -> float:
	var p: Dictionary = MindData.personality()
	var who: String = d.short_name() if parts != null else ""   # only the reasons name anyone
	var s: float = a["base"]
	if parts != null:
		Why.part(parts, s, "it is an everyday thing to do")
	for tag in a["tags"]:
		s += 0.2 * tag_attraction(tag)
		if parts != null:
			var weights: Dictionary = p["tag_traits"].get(tag, {})
			for t in weights.keys():
				var lean: float = float(weights[t]) * (tv(t) - 0.5)
				if lean != 0.0 and t != "energy":
					Why.trait_part(d, parts, 0.4 * lean, t, tv(t) >= 0.5)
	for n in a["needs"]:
		var pull: float = float(needs.get(n, 0.0)) * float(a["needs"][n]) * 1.4
		s += pull
		if parts != null:
			Why.part(parts, pull, "%s %s" % [who, Why.NEEDS.get(n, "needs " + n)])
	for t in a["topics"]:
		var liking: float = 0.25 * affinity_of(t)
		s += liking
		if parts != null:
			Why.part(parts, liking, "%s %s %s" % [who, "loves" if liking > 0.0 else "cannot stand", topic_name(t)])
	for e in emo:
		var lv: float = emo[e]
		if lv < 0.05:
			continue
		var pulls: Dictionary = p["emotions"][e]["tags"]
		for tag in a["tags"]:
			var moved: float = lv * float(pulls.get(tag, 0.0)) * 0.5
			s += moved
			if parts != null:
				Why.part(parts, moved, "%s is feeling %s" % [who, e])
	for v in a["values"]:
		var worth: float = 0.15 * float(values.get(v, 0.0)) * float(a["values"][v])
		s += worth
		if parts != null:
			Why.part(parts, worth, "%s cares about %s" % [who, p["values"].get(v, v)] if worth > 0.0 else "it goes against what %s holds dear" % who)
	if a["forbidden"]:
		var rule: float = tv("piety") * 0.5 + (1.0 - tv("courage")) * 0.3
		s -= rule
		if parts != null:
			Why.part(parts, -rule, "it is forbidden")
	var danger: float = float(a["risk"]) * (1.0 - tv("courage")) * 0.6
	s -= danger
	if parts != null:
		Why.part(parts, -danger, "it is risky")
	for qt in d.quirks:
		var q: Dictionary = MindData.quirk_by_text(qt)
		if not q.is_empty():
			var habit: float = float(q["actions"].get(a["id"], 0.0))
			s += habit
			if parts != null:
				Why.part(parts, habit, "a habit of %s: %s" % [who, qt])
	if not ambition.is_empty() and ambition.get("method", "") == a["id"]:
		s += AMBITION_BONUS
		if parts != null:
			Why.part(parts, AMBITION_BONUS, "%s wants this Season: %s" % [who, ambition["name"]])
	var learned: float = 0.25 * float(action_op.get(a["id"], 0.0))
	s += learned
	if parts != null:
		Why.part(parts, learned, "it has gone well for %s before" % who if learned > 0.0 else "%s was caught at it before" % who)
	var tired: float = 0.18 * float(today.get(a["id"], 0))
	s -= tired
	if parts != null:
		Why.part(parts, -tired, "%s has already done it today" % who)
	if partner != null:
		var r: Dictionary = d.rel_to(partner.id)
		if "kind" in a["tags"] or "generous" in a["tags"] or "social" in a["tags"]:
			var warm: float = 0.2 * float(r["affection"])
			s += warm
			if parts != null:
				Why.bond_part(d, partner, parts, warm, "%s likes %s" if warm > 0.0 else "%s does not like %s")
		if "cruel" in a["tags"] or "violent" in a["tags"]:
			var spite: float = 0.4 * float(r["grudge"]) - 0.2 * float(r["affection"])
			s += spite
			if parts != null:
				Why.bond_part(d, partner, parts, spite, "%s holds a grudge against %s" if spite > 0.0 else "%s is fond of %s")
	if silent_until > now() and ("social" in a["tags"] or "gossip" in a["tags"]):
		s -= 0.4
		if parts != null:
			Why.part(parts, -0.4, "%s has been keeping quiet" % who)
	# Spiky people are consistent; only a little noise (§9.5).
	var noise: float = d._jitter("mind:" + a["id"]) * 0.6
	s += noise
	if parts != null:
		Why.part(parts, noise, "chance")
	return s


# ================================================================ plans

func make_plan(key: String) -> Array:
	if key.begins_with("join:"):
		return sim.minds.join_plan(d, key.substr(5))
	var a: Dictionary = MindData.action(key)
	if a.is_empty():
		return []
	var partner = null
	if a["partner"] != "":
		partner = sim.minds.choose_partner(d, a["partner"])
		if partner == null:
			return []
	var tile: Vector2i = sim.minds.resolve_where(d, a, partner)
	if tile.x < 0:
		return []
	var pid: int = partner.id if partner != null else -1
	var text: String = fill(a["text"], partner)
	var adverb := ""
	var dom := dominant_emotion(0.35)
	if dom != "":
		adverb = ", " + str(MindData.personality()["emotions"][dom]["adverb"])
	var act: String = a.get("activity", "mind")
	var go := {"walk": tile, "text": "Off to: " + fill(a["name"], partner).to_lower()}
	if partner != null and str(a["where"]) in ["partner", "near_partner"]:
		go = d._approach_step(tile, partner, go["text"])
	return [go,
		{"call": _begin.bind(key, pid)},
		{"act": act, "mins": float(a["mins"]), "text": text + adverb, "cover": fill(a["cover"], partner),
			"face_who": partner, "done": _finish.bind(key, pid)}]


func _begin(id: String, pid: int) -> Array:
	var a: Dictionary = MindData.action(id)
	var partner = sim.by_id.get(pid, null) if pid >= 0 else null
	if id == "blackmail":
		return [] # The actual demand and response happen together on arrival.
	if id == "talk_to_object":
		var lantern: Vector2i = sim.minds.adjacent_lantern(d.tile)
		if lantern.x < 0:
			return []
		# The next activity sets the actual map tile to face.
		if not d.plan.is_empty() and d.plan.front().has("act"):
			d.plan.front()["face"] = lantern
	if id=="play_with_cats" and (sim.get("animals")==null or not sim.animals.begin_cat_play(d,float(a["mins"]))):
		# The cat walked away before the disciple arrived. Don't start a pretend activity.
		d.plan.clear()
		d._block("mind:"+id)
		return []
	say_line(a["lines"], partner)
	# Animals in the action are on the map while it happens.
	var zoo = sim.get("animals")
	if zoo != null:
		match id:
			"catch_insects":
				zoo.visit("cricket", d.tile, float(a["mins"]), 1)
			"search_for_animal":
				zoo.begin_search(d,float(a["mins"]))
	# Joint actions take the partner's time too: they stay put with us until it is over (or the sim
	# finds they were not really there, see MindSystem.presence_problem).
	if partner != null and sim.minds.presence_range(a) == 3 and sim.minds.presence_problem(d, a, partner) == "":
		partner._abort()
		partner.goal_key = "mind:hold"
		partner.hold_until = sim.total_minutes + float(a["mins"])
		partner.plan = [{"act": "chat", "mins": float(a["mins"]), "text": "Spending time with %s" % d.given_name, "face_who": d}]
	if not a["gathering"].is_empty():
		sim.minds.open_gathering(d, a)
	# Music pastimes play real music (scripts/music): may first walk to fetch an instrument.
	if sim.get("music") != null:
		return sim.music.npc_begin(d, id, float(a["mins"]))
	return []


func _finish(id: String, pid: int) -> void:
	sim.minds.finish_action(d, MindData.action(id), sim.by_id.get(pid, null) if pid >= 0 else null)


## Called by mind_system when an action completes: progress on the current ambition.
func on_action_done(id: String, caught: bool) -> void:
	today[id] = int(today.get(id, 0)) + 1
	action_op[id] = clampf(float(action_op.get(id, 0.0)) + (-0.5 if caught else 0.05), -1.0, 1.0)
	if ambition.is_empty() or ambition.get("method", "") != id:
		return
	ambition["count"] = int(ambition["count"]) + 1
	ambition["stuck"] = 0
	var def: Dictionary = MindData.ambitions().get(ambition["id"], {})
	var steps: Array = def.get("steps", [])
	var step: Dictionary = steps[int(ambition["step"])]
	if int(ambition["count"]) < int(step.get("times", 1)):
		return
	ambition["step"] = int(ambition["step"]) + 1
	ambition["count"] = 0
	ambition["method"] = ""
	if int(ambition["step"]) >= steps.size():
		complete_ambition()
	else:
		_choose_method()


# ================================================================ ambitions (§7)

func _test(cond: Dictionary) -> bool:
	for k in cond.keys():
		var v = cond[k]
		if k == "obsession":
			if obsession == "":
				return false
		elif k == "crush":
			if crush() == null:
				return false
		elif k == "rival":
			if rival() == null:
				return false
		elif k.begins_with("loves:"):
			if not loves(k.substr(6)):
				return false
		elif k == "any_loves":
			var ok := false
			for t in v:
				if loves(t):
					ok = true
			if not ok:
				return false
		elif v is Array:
			var x := tv(k)
			if (v[0] == ">" and x <= float(v[1])) or (v[0] == "<" and x >= float(v[1])):
				return false
	return true


func pick_ambition(forced := "") -> void:
	var best := ""
	var best_s := -1.0
	for a in MindData.ambitions().values():
		if a["id"] in done_ambitions:
			continue
		if forced != "" and a["id"] != forced:
			continue
		if not _test(a.get("when", {})):
			continue
		var s: float = float(a.get("weight", 1.0)) * (0.6 + rng.randf() * 0.8)
		if s > best_s:
			best_s = s
			best = a["id"]
	if best == "":
		return
	var def: Dictionary = MindData.ambitions()[best]
	ambition = {"id": best, "name": fill(def["name"]), "step": 0, "count": 0, "method": "", "stuck": 0}
	var r = rival()
	if best == "revenge" and r != null:
		ambition["target"] = r.id
	sim.log_event("%s's ambition this Season: [i]%s[/i]." % [sim.link(d), ambition["name"]], false)
	_choose_method()


## Personality in planning (§7): the same step is reached by whichever method fits them best.
func _choose_method() -> void:
	var def: Dictionary = MindData.ambitions().get(ambition["id"], {})
	var steps: Array = def.get("steps", [])
	if int(ambition["step"]) >= steps.size():
		return
	var step: Dictionary = steps[int(ambition["step"])]
	var best := ""
	var best_s := -INF
	for id in step["do"]:
		var a: Dictionary = MindData.action(id)
		if a.is_empty() or not _req_ok(a):
			continue
		if id == ambition.get("last_failed", ""):
			continue
		var partner = null
		if a["partner"] != "":
			partner = sim.minds.choose_partner(d, a["partner"])
		var s := score_action(a, partner) + rng.randf() * 0.05
		if s > best_s:
			best_s = s
			best = id
	ambition["method"] = best
	if best != "":
		var st: String = step.get("text", "get on")
		sim.log_event("%s plans to %s by: %s." % [sim.link(d), fill(st.substr(0, 1).to_lower() + st.substr(1)), MindData.action(best)["name"].to_lower()], false)


## A failed attempt does not count toward the current step.
func setback() -> void:
	if not ambition.is_empty():
		ambition["count"] = int(ambition["count"]) - 1


func complete_ambition() -> void:
	var def: Dictionary = MindData.ambitions().get(ambition["id"], {})
	done_ambitions.append(ambition["id"])
	var text: String = def.get("done_text", "{who} has achieved their ambition: " + ambition["name"] + ".")
	sim.log_event("[b]%s[/b]" % fill(text, null, true), true)
	remember("Achieved it: %s." % ambition["name"], 1.0, ["praised"], [], [], 1.0)
	feel("joy", 0.6)
	feel("pride", 0.6)
	d.fame += 0.2
	d.say(voiced("I did it! I really did it!"))
	ambition = {}


func abandon_ambition(reason: String) -> void:
	if ambition.is_empty():
		return
	sim.log_event("%s gives up on [i]%s[/i] (%s)." % [sim.link(d), ambition["name"], reason], false)
	done_ambitions.append(ambition["id"])
	ambition = {}


# ================================================================ inspect panel (§13 debug view)

func describe(all_seeing: bool) -> String:
	var s := ""
	var dom := dominant_emotion(0.2)
	if dom != "":
		s += "[b]Seems:[/b] %s\n" % _emotion_word(dom)
	if pet != "":
		s += "[b]Pet:[/b] a %s\n" % pet
	if not techniques.is_empty():
		s += "[b]Invented:[/b] %s\n" % ", ".join(PackedStringArray(techniques))
	if not all_seeing:
		return s
	s += "\n[b]Mind[/b]  [i]%s[/i]\n" % hook
	var vs: Array = values.keys().filter(func(k): return float(values[k]) > 0)
	vs.sort_custom(func(a, b): return float(values[a]) > float(values[b]))
	var vnames: Array = vs.map(func(k): return MindData.personality()["values"].get(k, k))
	s += "[b]Values:[/b] %s\n" % ", ".join(PackedStringArray(vnames))
	var aff: Array = []
	for t in affinity.keys():
		aff.append("%s %s%s" % [affinity[t]["kind"], topic_name(t), " (OBSESSION)" if t == obsession else ""])
	s += "[b]Feels about:[/b] %s\n" % ", ".join(PackedStringArray(aff))
	if not contradiction.is_empty():
		s += "[b]Contradiction:[/b] %s\n" % contradiction["text"]
	s += "[b]Coping:[/b] %s   [b]Voice tics:[/b] %s\n" % [d.coping, ", ".join(PackedStringArray(voice.get("tics", [])))]
	var people: Array = []
	if crush() != null:
		people.append("crush on " + crush().short_name())
	if rival() != null:
		people.append("rival: " + rival().short_name())
	for k in sworn.keys():
		people.append("sworn sibling of " + sim.by_id[k].short_name())
	if not society.is_empty():
		people.append("founded the Society of the %s (%d members)" % [society["name"], society["members"].size()])
	if member_of >= 0:
		people.append("secret society member")
	if not people.is_empty():
		s += "[b]People:[/b] %s\n" % "; ".join(PackedStringArray(people))
	if not ambition.is_empty():
		var def: Dictionary = MindData.ambitions().get(ambition["id"], {})
		s += "[color=#ffd080][b]Ambition:[/b] %s (step %d/%d, method: %s)[/color]\n" % [ambition["name"], int(ambition["step"]) + 1,
			def.get("steps", []).size(), MindData.action(ambition["method"]).get("name", "?") if ambition["method"] != "" else "deciding"]
	var ns: Array = []
	for n in needs.keys():
		ns.append("%s %d%%" % [n, int(float(needs[n]) * 100.0)])
	s += "[b]Needs:[/b] %s\n" % ", ".join(PackedStringArray(ns))
	var es: Array = []
	for e in emo.keys():
		if float(emo[e]) > 0.05:
			es.append("%s %.2f" % [e, emo[e]])
	s += "[b]Emotions:[/b] %s\n" % (", ".join(PackedStringArray(es)) if not es.is_empty() else "calm")
	if not last_scores.is_empty():
		s += "[b]Considering:[/b]\n"
		for row in last_scores:
			var k: String = row[1]
			var nm: String = k
			if k.begins_with("mind:join:"):
				nm = "join a gathering"
			elif k.begins_with("mind:"):
				nm = MindData.action(k.substr(5)).get("name", k)
			s += "  %.2f  %s\n" % [row[0], nm]
	var rum: Array = beliefs.values().filter(func(b): return b.get("kind", "") == "rumour")
	if not rum.is_empty():
		s += "[b]Believes (%d rumours):[/b]\n" % rum.size()
		for b in rum.slice(maxi(0, rum.size() - 3)):
			s += "  \"%s\"%s\n" % [sim.minds.rumour_text(b), "" if b["truth"] else " [color=#ff8080](false)[/color]"]
	return s


func _emotion_word(e: String) -> String:
	match e:
		"joy": return "happy"
		"fear": return "frightened"
		"anger": return "angry"
		"shame": return "ashamed"
		"pride": return "pleased with themselves"
		"envy": return "jealous"
		"awe": return "awestruck"
		"disgust": return "disgusted"
		"love": return "in love"
		"grief": return "sad"
		"curiosity": return "curious"
		"suspicion": return "suspicious"
	return e


## Drawn by disciple._draw: an emote bubble over the head (§8), when nobody is talking.
func draw_over(node: Node2D, font: Font) -> void:
	if d.bark_left > 0.0 or d.asleep:
		return
	var e := dominant_emotion(0.4)
	if e == "":
		return
	var mark: String = MindData.personality()["emotions"][e]["emote"]
	node.draw_string(font, Vector2(30, -42), mark, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(1, 0.95, 0.6))
