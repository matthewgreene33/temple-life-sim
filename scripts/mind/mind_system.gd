extends RefCounted
## Everything in the NPC mind system that involves more than one person (npc-minds.md §1, §4, §6):
## choosing partners, places, gatherings, witnesses and appraisal, rumours and gossip, and the
## special outcomes of library actions. One instance lives on the simulation as sim.minds.

const Learning = preload("res://scripts/kungfu/learning.gd")
const MindData = preload("res://scripts/mind/mind_data.gd")
const TempleMap = preload("res://scripts/temple_map.gd")
const Why = preload("res://scripts/why/why.gd")
const Provenance = preload("res://scripts/talk/provenance.gd")

const SIGHT := 7
const NIGHT_SIGHT := 3

var sim
var rng: RandomNumberGenerator
var gatherings := {}           # gid -> {gid, host, action, tile, members: [], members_only}
var _next_gid := 1


func _init(simulation) -> void:
	sim = simulation
	rng = simulation.rng


# ================================================================ people and places

func _dist(a, b) -> int:
	return absi(a.tile.x - b.tile.x) + absi(a.tile.y - b.tile.y)


## While one person weighs up everything they might do, nobody else changes: each is looked at once
## instead of once for every action (this was a third of the time it took to simulate a day).
var weighing := false
var _free := {}


func weigh(on: bool) -> void:
	weighing = on
	_free.clear()


func _available(o, allow_asleep := false) -> bool:
	if not weighing or o == null:
		return _free_now(o, allow_asleep)
	var key: int = o.id * 2 + int(allow_asleep)
	if not _free.has(key):
		_free[key] = _free_now(o, allow_asleep)
	return _free[key]


func _free_now(o, allow_asleep: bool) -> bool:
	return o != null and not o.is_down() and o.fight == null and (allow_asleep or not o.asleep) \
		and o.activity not in ["pray", "lead_prayer", "cook", "steal", "hide", "fight", "await_duel"] \
		and not (sim.conversations_enabled and sim.conversations._expected(o))   # a class is waiting for them


func choose_partner(d, spec: String):
	var m = d.mind
	var best = null
	var best_s := -INF
	match spec:
		"crush":
			var c = m.crush()
			return c if _available(c) else null
		"rival":
			var r = m.rival()
			return r if _available(r) else null
		"elder":
			for o in sim.cast:
				if o.role == "prior" and o != d and _available(o):
					return o
			return null
		"rival_or_anyone":
			var r2 = m.rival()
			if _available(r2):
				return r2
		"secret_target":
			for b in m.beliefs.values():
				var about = sim.by_id.get(int(b["about"]), null)
				# A disciple knows the report they heard, not its hidden truth flag.
				if b.get("secret", false) and about != null and about != d and _available(about) \
						and not sim.conversations.information.sealed(d,b.key) and sim.conversations.information.can_demand(d,about):
					return about
			return null
	for o in sim.cast:
		if o == d:
			continue
		var asleep_ok: bool = spec == "sleeper"
		if not _available(o, asleep_ok):
			continue
		var r: Dictionary = d.rel_to(o.id)
		var s := -float(_dist(d, o)) * 0.01 + rng.randf() * 0.1
		match spec:
			"friend":
				if float(r["affection"]) < 0.1:
					continue
				s += float(r["affection"]) * 2.0
			"friend_not_member":
				if float(r["affection"]) < 0.05 or o.mind.member_of >= 0 or not o.mind.society.is_empty():
					continue
				s += float(r["affection"]) * 2.0
			"anyone", "rival_or_anyone":
				if o.role == "prior":
					continue
				s -= float(r["affection"]) * 0.5 if spec == "rival_or_anyone" else 0.0
			"anyone_not_rival":
				if o.id == m.rival_id or float(r["grudge"]) > 0.2 or o.role == "prior":
					continue
				s += float(r["affection"])
			"younger":
				if o.age >= d.age - 1 or o.role == "prior":
					continue
			"sleeper":
				if not o.asleep or o.role == "prior":
					continue
				s += float(r["grudge"]) * 2.0
			"strongest":
				s += o.fighting * 3.0
			"strongest_peer":
				if o.role != d.role:
					continue
				s += o.fighting * 3.0 + o.fame
			"bullied":
				if o.face > -0.1 and not (o.mind != null and o.mind.day_tags.has("humiliated")):
					continue
				s += -o.face
			_:
				pass
		if s > best_s:
			best_s = s
			best = o
	return best


func _room_tile(room_id: String) -> Vector2i:
	if not sim.map.rooms.has(room_id):
		return Vector2i(-1, -1)
	var r: Rect2i = sim.map.rooms[room_id]["rect"]
	for _i in 40:
		var t := Vector2i(rng.randi_range(r.position.x + 1, r.end.x - 2), rng.randi_range(r.position.y + 1, r.end.y - 2))
		if sim.map.walkable(t):
			return t
	return Vector2i(-1, -1)


func _near(t: Vector2i) -> Vector2i:
	for off in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 1)]:
		if sim.map.walkable(t + off):
			return t + off
	return t if sim.map.walkable(t) else Vector2i(-1, -1)


## An object-directed story must have a real, intact target on this map.
func _lantern(t: Vector2i) -> bool:
	return sim.map.objects.get(t,"") in ["lantern","prop:lantern","prop:lantern_post"] \
		and (sim.structures == null or not sim.structures.is_broken(t))


func adjacent_lantern(tile: Vector2i) -> Vector2i:
	for off in [Vector2i.LEFT,Vector2i.RIGHT,Vector2i.UP,Vector2i.DOWN]:
		var t: Vector2i = tile + off
		if _lantern(t):
			return t
	return Vector2i(-1,-1)


func _lantern_spot(d) -> Vector2i:
	var best := Vector2i(-1,-1)
	var distance := 999999
	for t in sim.map.objects:
		if not _lantern(t):
			continue
		for off in [Vector2i.LEFT,Vector2i.RIGHT,Vector2i.UP,Vector2i.DOWN]:
			var spot: Vector2i = t + off
			if not sim.map.walkable(spot):
				continue
			var path: Array = sim.map.find_path(d.tile,spot)
			if (spot == d.tile or not path.is_empty()) and path.size() < distance:
				best = spot
				distance = path.size()
	return best


func resolve_where(d, a: Dictionary, partner) -> Vector2i:
	var where: String = a["where"]
	if a["id"]=="play_with_cats":
		return sim.animals.cat_play_spot(d)
	if where == "obsession":
		where = MindData.personality()["obsession_places"].get(d.mind.obsession, "courtyard")
	match where:
		"here":
			return d.tile
		"courtyard":
			return sim.map.random_courtyard_tile(rng)
		"lantern":
			return _lantern_spot(d)
		"well":
			return sim.map.WELL_SIDE
		"nap":
			return sim.map.NAP_SPOT
		"board":
			return sim.map.BOARD_FRONT
		"gate":
			return Vector2i(21 + rng.randi_range(0, 1), TempleMap.H - 2)
		"woodshed":
			return _room_tile("woodshed")
		"kitchen":
			return _near(sim.map.COOK_SPOT)
		"hall":
			return _room_tile("buddha_hall")
		"refectory":
			return _room_tile("refectory")
		"bed":
			return d.bed_tile
		"dorm":
			return _room_tile(d.dorm)
		"training":
			return sim.map.training_spots[rng.randi_range(0, sim.map.training_spots.size() - 1)]
		"quiet":
			var opts := [sim.map.NAP_SPOT, sim.map.WELL_SIDE, _room_tile("woodshed")]
			return opts[rng.randi_range(0, opts.size() - 1)]
		"room:duty":
			return _room_tile(d.duty_room) if d.duty_room != "" else sim.map.random_courtyard_tile(rng)
		"partner", "near_partner":
			return _near(partner.tile) if partner != null else Vector2i(-1, -1)
		"partner_bed", "crush_bed":
			return _near(partner.bed_tile) if partner != null else Vector2i(-1, -1)
		"near_crush":
			var c = d.mind.crush()
			if c == null:
				return Vector2i(-1, -1)
			var t: Vector2i = c.tile + Vector2i(rng.randi_range(-4, 4), rng.randi_range(-3, 3))
			return t if sim.map.walkable(t) else _near(c.tile)
	if where.begins_with("room:"):
		return _room_tile(where.substr(5))
	return sim.map.random_courtyard_tile(rng)


# ================================================================ gatherings (§1 multi-person)

func open_gathering(host, a: Dictionary) -> void:
	var gid := str(_next_gid)
	_next_gid += 1
	var g: Dictionary = a["gathering"]
	gatherings[gid] = {"gid": gid, "host": host.id, "action": a["id"], "tile": host.tile, "members": [],
		"max": int(g.get("max", 5)), "members_only": bool(g.get("members_only", false)),
		"until": sim.total_minutes + float(a["mins"])}
	host.mind.pending["gathering"] = gid


func _prune() -> void:
	for gid in gatherings.keys():
		var g: Dictionary = gatherings[gid]
		var host = sim.by_id[g["host"]]
		if sim.total_minutes > float(g["until"]) or host.mind.pending.get("gathering", "") != gid or host.activity == "":
			gatherings.erase(gid)


func join_candidates(d, night: bool) -> Array:
	_prune()
	var out: Array = []
	if night:
		return out
	for gid in gatherings.keys():
		var g: Dictionary = gatherings[gid]
		if g["host"] == d.id or g["members"].has(d.id) or g["members"].size() >= int(g["max"]):
			continue
		var host = sim.by_id[g["host"]]
		if g["members_only"]:
			var soc: Dictionary = host.mind.society
			if soc.is_empty() or not soc["members"].has(d.id):
				continue
		var dist := absi(host.tile.x - d.tile.x) + absi(host.tile.y - d.tile.y)
		if dist > 18:
			continue
		var a: Dictionary = MindData.action(g["action"])
		var s := 0.25
		var tags: Array = a["tags"].duplicate()
		tags.append_array(a["gathering"].get("join_tags", []))
		for tag in tags:
			s += 0.15 * d.mind.tag_attraction(tag)
		for t in a["topics"]:
			s += 0.2 * d.mind.affinity_of(t)
		var jn: Dictionary = a["gathering"].get("join_needs", {})
		for n in jn.keys():
			s += float(d.mind.needs.get(n, 0.0)) * float(jn[n]) * 1.2
		var r: Dictionary = d.rel_to(host.id)
		s += 0.4 * float(r["affection"]) - 0.5 * float(r["grudge"])
		s += 0.15 * d.tv("curiosity") - dist * 0.01
		if g["members_only"]:
			s += 0.4
		out.append([minf(s, 0.9), "mind:join:" + gid])
	return out


func join_plan(d, gid: String) -> Array:
	_prune()
	if not gatherings.has(gid):
		return []
	var g: Dictionary = gatherings[gid]
	var host = sim.by_id[g["host"]]
	var a: Dictionary = MindData.action(g["action"])
	var spot: Vector2i = host.tile + Vector2i(rng.randi_range(-2, 2), rng.randi_range(-2, 2))
	if not sim.map.walkable(spot):
		spot = _near(host.tile)
	if spot.x < 0:
		return []
	g["members"].append(d.id)
	var left := maxf(2.0, float(g["until"]) - sim.total_minutes)
	return [{"walk": spot, "text": "Going to see what %s is doing" % host.given_name},
		{"act": "watch", "mins": left, "text": a["gathering"].get("watch_text", "Watching"),
			"done": _joined_done.bind(d, gid, a["id"], host.id)}]


## Joiners get their share when the host finishes (see _close_gathering).
func _joined_done(_d, _gid: String, _aid: String, _host_id: int) -> void:
	pass


# ================================================================ finishing an action

func finish_action(d, a: Dictionary, partner) -> void:
	if a.get("outcome") == "blackmail":
		if sim.conversations.information.npc_demand(d,partner):
			audit_event(d,a,partner)
			d.mind.on_action_done(a.id,false)
		else:
			d.mind.today[a.id] = int(d.mind.today.get(a.id,0)) + 1
		return
	var m = d.mind
	if a.is_empty():
		return
	if partner != null:
		var why := presence_problem(d, a, partner)
		if why != "":
			# The action never happened: no effects, no feed line, no memory of it (and nobody else is told).
			d.say(m.voiced("Eh? Where did %s go?" % partner.given_name if why == "gone" else "Hm. Not now."))
			m.today[a["id"]] = int(m.today.get(a["id"], 0)) + 1
			return
	if a["id"] == "talk_to_object" and adjacent_lantern(d.tile).x < 0:
		m.today[a.id] = int(m.today.get(a.id,0))+1
		return
	if a["id"]=="play_with_cats":
		var cat=sim.animals.finish_cat_play(d)
		if cat==null:
			m.today[a.id] = int(m.today.get(a.id,0))+1
			return
		# Keep the shared action data immutable; the story names the specific participant.
		a=a.duplicate()
		a.log="{who} spends time with "+(cat.pet_name if cat.pet_name!="" else "a temple cat")+", the temple's cat."
	if a["id"]=="share_food" and not sim.kitchen.share_snack(d,partner):
		m.today[a.id] = int(m.today.get(a.id,0))+1
		return
	if a.get("outcome")=="pet_train" and (sim.get("animals")==null or not sim.animals.practise(d)):
		m.today[a.id] = int(m.today.get(a.id,0))+1
		return
	for n in a["needs"].keys():
		m.needs[n] = clampf(float(m.needs.get(n, 0.0)) - float(a["needs"][n]), 0.0, 1.0)
	for e in a["emo"].keys():
		m.feel(e, float(a["emo"][e]))
	if a["skill"].has("fighting"):
		d.fighting = minf(1.0, d.fighting + float(a["skill"]["fighting"]))
	d.fame += float(a["fame"])
	if partner != null:
		_partner_effects(d, a, partner)
	var mem: Dictionary = a["memory"]
	if mem.has("text"):
		m.remember(m.fill(str(mem["text"]).replace("{place}", place_text(d)), partner), float(mem.get("salience", 0.5)), mem.get("tags", []), a["topics"], [partner.id] if partner != null else [], 0.4)
	if a["log"] != "":
		sim.log_event(m.fill(str(a["log"]).replace("{place}", place_text(d)), partner, true), bool(a["public"]))
		audit_event(d, a, partner)
	var hidden := false
	if a["outcome"] != "":
		hidden = _outcome(a["outcome"], d, a, partner)
	var caught := false
	if not hidden:
		caught = _witnesses(d, a, partner)
	_close_gathering(d, a)
	if (a["secret"] or a["forbidden"]) and not caught:
		m.day_tags["got_away"] = int(m.day_tags.get("got_away", 0)) + 1
	if partner != null and a.get("once_per_partner", false):
		m.done_with.get_or_add(a["id"], {})[partner.id] = true
	if a.get("outcome")=="find_pet" and (sim.get("animals")==null or sim.animals.pet_of(d)==null):
		m.today[a.id] = int(m.today.get(a.id,0))+1
		return
	m.on_action_done(a["id"], caught)


## Where the two people actually are, for feed lines ("kneeling together in the main courtyard").
func place_text(d) -> String:
	var id: String = sim.map.room_at(d.tile)
	if id == "":
		return "in the courtyard"
	return "in the " + sim.map.room_name(id).to_lower()


## How close the partner must be for this action to truthfully happen. Actions that only touch
## the partner's belongings or are done from afar (notes, gifts, letters) are not listed.
## Returns -1 when no co-location is required.
func presence_range(a: Dictionary) -> int:
	match a["where"]:
		"partner", "near_partner":
			return 3
		"partner_bed", "crush_bed":
			return 5      # standing at their bed; (for "sleeper" partners they must also be asleep)
		"near_crush":
			return 9      # watching from a distance
	return -1


## "" if the action can honestly claim its partner was there, else why not ("gone", "busy").
func presence_problem(d, a: Dictionary, partner) -> String:
	var need := presence_range(a)
	if need < 0:
		return ""
	if partner == null or partner.dead or partner.gone or partner.is_down() or partner.fight != null:
		return "gone"
	if _dist(d, partner) > need or (need in [3,9] and not sim.map.in_view(d.tile,partner.tile)):
		return "gone"
	if a["partner"] == "sleeper" and not partner.asleep:
		return "busy"
	if need == 3 and (partner.goal_key == "social_meeting" or (partner.activity == "train" and sim.social_threads_enabled and not sim.conversations.threads.next_meeting(partner).is_empty())):
		return "busy"
	if need == 3 and (partner.asleep or partner.activity in ["pray", "lead_prayer", "cook", "steal", "hide", "fight", "await_duel"]):
		return "busy"
	return ""


## Test hook: every partner action that put a line in the feed, with the real distance at that moment.
var audit: Array = []

func audit_event(d, a: Dictionary, partner) -> void:
	if partner == null:
		return
	audit.append({"action": a["id"], "actor": d.id, "partner": partner.id, "dist": _dist(d, partner),
		"range": presence_range(a), "day": sim.day()})
	if audit.size() > 400:
		audit.pop_front()


func _partner_effects(d, a: Dictionary, partner) -> void:
	var m = d.mind
	var pm = partner.mind
	for e in a["partner_emo"].keys():
		pm.feel(e, float(a["partner_emo"][e]))
	var rel: Dictionary = a["rel"]
	if rel.has("affection"):
		partner.add_affection(d, float(rel["affection"]), str(a["name"]).to_lower())
	if rel.has("respect"):
		var rr: Dictionary = partner.rel_to(d.id)
		Why.shift(partner, d, "respect", float(rr["respect"]) + float(rel["respect"]), str(a["name"]).to_lower())
	if rel.has("grudge") and float(rel["grudge"]) > 0.0 and not a["secret"]:
		partner.add_grudge(d, float(rel["grudge"]), a["name"].to_lower())
	var sr: Dictionary = a["self_rel"]
	if sr.has("affection"):
		d.add_affection(partner, float(sr["affection"]), str(a["name"]).to_lower())
	if a["partner_skill"].has("fighting"):
		partner.fighting = minf(1.0, partner.fighting + float(a["partner_skill"]["fighting"]))
	if not a["partner_lines"].is_empty() and not partner.asleep:
		pm.say_line(a["partner_lines"], d)
	var mem: Dictionary = a["memory"]
	if mem.has("partner_text"):
		var who: Array = [] if a["secret"] else [d.id]
		pm.remember(m.fill(str(mem["partner_text"]).replace("{place}", place_text(d)), partner), float(mem.get("salience", 0.5)), mem.get("partner_tags", []), a["topics"], who, -0.4)
		if "humiliated" in mem.get("partner_tags", []) and not a["secret"] and partner.tv("pride") > 0.5:
			pm.rival_id = d.id
			if pm.ambition.is_empty() or pm.ambition["id"] != "revenge":
				pm.pick_ambition("revenge")


func _close_gathering(d, a: Dictionary) -> void:
	var gid: String = d.mind.pending.get("gathering", "")
	if gid == "" or not gatherings.has(gid):
		return
	var g: Dictionary = gatherings[gid]
	gatherings.erase(gid)
	d.mind.pending.erase("gathering")
	var gd: Dictionary = a["gathering"]
	var names: Array = []
	for mid in g["members"]:
		var o = sim.by_id[mid]
		if o.goal_key != "mind:join:" + gid or _dist(o, d) > 5:
			continue
		names.append(o.given_name)
		for e in gd.get("join_emo", {}).keys():
			o.mind.feel(e, float(gd["join_emo"][e]))
		var jn: Dictionary = gd.get("join_needs", {})
		for n in jn.keys():
			o.mind.needs[n] = clampf(float(o.mind.needs.get(n, 0.0)) - float(jn[n]), 0.0, 1.0)
		o.add_affection(d, 0.04, "joined what I started")
		d.add_affection(o, 0.03, "I joined what they started")
		_appraise(o, d, a, null)
		if o.activity == "watch":
			o.activity_left = 0.0
	if not names.is_empty():
		d.mind.needs["social"] = maxf(0.0, float(d.mind.needs["social"]) - 0.1 * names.size())
		d.mind.needs["esteem"] = maxf(0.0, float(d.mind.needs["esteem"]) - 0.08 * names.size())
		sim.log_event("%s's %s draws a crowd: %s." % [sim.link(d), a["name"].to_lower(), ", ".join(PackedStringArray(names))], bool(a["public"]))


# ================================================================ witnesses & appraisal (§4, §6)

## Who sees it happen. Returns true if the actor was caught doing something forbidden.
func _witnesses(d, a: Dictionary, partner) -> bool:
	var secretive: bool = a["secret"] or a["forbidden"]
	var night: bool = sim.is_night_for(d)
	var sight := NIGHT_SIGHT if night else SIGHT
	var caught := false
	for o in sim.cast:
		if o == d or o.asleep or o.is_down():
			continue
		var dist := _dist(d, o)
		if dist > sight or not sim.map.in_view(o.tile, d.tile):
			continue
		if secretive:
			var chance: float = 0.55 * (1.0 - float(dist) / float(sight + 1)) + 0.25 * o.tv("curiosity") - 0.2 * (1.0 - d.tv("courage")) * 0.5
			if rng.randf() > chance:
				continue
		if o != partner:
			_appraise(o, d, a, partner)
		if not a["rumour"].is_empty():
			add_rumour(o, d, a, partner, "saw it")
		if secretive:
			d.mind.told.get_or_add(_key(d, a), {})[o.id] = true
			if rng.randf() < 0.5:
				d.mind.feel("fear", 0.2)
				d.mind.remember("%s saw me (%s)." % [o.short_name(), a["name"].to_lower()], 0.5, [], [], [o.id], -0.3)
		if a["forbidden"] and _enforcer(o, d):
			caught = true
			_scold(o, d, a)
			break
	return caught


func _enforcer(o, d) -> bool:
	if o.role == "prior":
		return true
	return o.tv("piety") > 0.8 and o.tv("honesty") > 0.6 and o.rel_to(d.id)["affection"] < 0.3


func _scold(by, d, a: Dictionary) -> void:
	var m = d.mind
	if by.role == "prior":
		sim.log_event("[b]%s catches %s[/b] (%s) and scolds them in front of everyone." % [sim.link(by), sim.link(d), a["name"].to_lower()], true)
		by.say(by.mind.voiced("%s! Kneel. Now." % d.given_name))
	else:
		sim.log_event("%s catches %s (%s)." % [sim.link(by), sim.link(d), a["name"].to_lower()], true)
		by.say(by.mind.voiced("This must be reported."))
		d.add_grudge(by, 0.15, "caught me and ran to tell")
	if sim.get("word") != null:   # the news still has to walk to an Elder (word.gd)
		sim.word.witness(by, d, sim.word.offence_for_action(str(a["id"])), a["name"].to_lower())
	d.face -= 0.15
	m.feel("shame", 0.5)
	m.feel("fear", 0.2)
	m.remember("Caught by %s: %s." % [by.short_name(), a["name"].to_lower()], 0.7, ["caught", "humiliated"], a["topics"], [by.id], -0.7)
	if m.flags.get("honest_to_prior", false):
		d.say(m.voiced("Yes. I did it. I am sorry, Elder."))


## How an NPC who notices something feels about it (§4, the appraisal questions).
func _appraise(o, actor, a: Dictionary, partner) -> void:
	var om = o.mind
	var acc := {"total": 0.0, "best": "", "best_v": 0.0}
	var bump := func(e: String, v: float) -> void:
		om.feel(e, v)
		acc["total"] = float(acc["total"]) + absf(v)
		if v > float(acc["best_v"]):
			acc["best_v"] = v
			acc["best"] = e
	# Does it touch something I love, fear, covet or am obsessed with?
	for t in a["topics"]:
		if not om.affinity.has(t):
			continue
		var w: float = om.affinity[t]["w"]
		var obsessed: bool = t == om.obsession
		match om.affinity[t]["kind"]:
			"love":
				bump.call("joy", 0.2 * w)
				bump.call("curiosity", 0.15 * w)
				if obsessed:
					bump.call("awe", 0.4)
			"covet":
				bump.call("envy", 0.25 * w)
			"fear":
				bump.call("fear", 0.35 * w)
			"disdain":
				bump.call("disgust", 0.25 * w)
	# Does it match or violate my values?
	for v in a["values"].keys():
		var w2: float = float(om.values.get(v, 0.0)) * float(a["values"][v])
		var rr: Dictionary = o.rel_to(actor.id)
		if w2 > 0.2:
			bump.call("joy", 0.1)
			Why.shift(o, actor, "respect", float(rr["respect"]) + 0.03, "I saw them do something I admire")
		elif w2 < -0.2:
			bump.call("disgust", 0.2)
			Why.shift(o, actor, "respect", float(rr["respect"]) - 0.04, "I saw them do something shameful")
	if a["forbidden"] and o.tv("piety") > 0.7:
		bump.call("disgust", 0.2)
		bump.call("suspicion", 0.2)
	if "funny" in a["tags"] and o.tv("humour") > 0.6:
		bump.call("joy", 0.2)
		om.day_tags["laughed"] = int(om.day_tags.get("laughed", 0)) + 1
	if "showy" in a["tags"]:
		var g: float = o.rel_to(actor.id)["grudge"]
		if g > 0.2 or o.tv("pride") > 0.75:
			bump.call("envy", 0.2)
		elif o.tv("kindness") > 0.5:
			bump.call("awe", 0.08)
	var total: float = acc["total"]
	var strongest: String = acc["best"]
	if total > 0.25:
		var verb: String = a["name"].to_lower()
		om.remember("Saw %s: %s." % [actor.short_name(), verb], clampf(total, 0.2, 0.9), [], a["topics"], [actor.id], 0.3 if strongest in ["joy", "awe"] else -0.3)
		om.react(strongest)
	if strongest == "awe" and om.obsession != "" and om.obsession in a["topics"] and (om.ambition.is_empty() or om.ambition["id"] != "understand_obsession"):
		om.pick_ambition("understand_obsession")


## Big world events that everyone notices (e.g. a beast at the gate).
func notice_all(topics: Array, text: String, fear := 0.0) -> void:
	for o in sim.cast:
		if o.is_down():
			continue
		var om = o.mind
		var felt: float = fear * (1.0 - o.tv("courage"))
		om.feel("fear", felt)
		for t in topics:
			if om.fears(t):
				om.feel("fear", 0.4)
				felt += 0.4
			elif om.loves(t):
				om.feel("curiosity", 0.4)
				om.feel("awe", 0.2)
		if felt > 0.3:
			om.react("fear")
			om.remember(text, minf(0.9, 0.3 + felt), ["survived_fear"], topics, [], -0.5)


# ================================================================ rumours and gossip (§5, §6)

func _key(d, a: Dictionary) -> String:
	return "act:%s:%d:%d" % [a["id"], d.id, sim.day()]


func add_rumour(listener, d, a: Dictionary, partner, source: String) -> void:
	var k := _key(d, a)
	if listener.mind.beliefs.has(k):
		if source == "saw it":   # they had only heard about it, and now they see it
			listener.mind.beliefs[k].merge({"source": source, "how": Provenance.seen(listener)}, true)
		return
	var r: Dictionary = a["rumour"]
	listener.mind.beliefs[k] = {"key": k, "kind": "rumour", "about": d.id, "partner": partner.id if partner != null else -1,
		"action": a["id"], "level": 0, "truth": true, "secret": a["secret"] or a["forbidden"],
		"juicy": float(r.get("juicy", 0.4)), "valence": float(r.get("valence", 0.0)), "source": source, "day": sim.day()}


func rumour_text(b: Dictionary) -> String:
	var who = sim.by_id.get(int(b["about"]), null)
	var partner = sim.by_id.get(int(b.get("partner", -1)), null)
	if b.has("text"):
		var t: String = b["text"]
		return t.replace("{who}", who.given_name if who != null else "someone")
	var a: Dictionary = MindData.action(b.get("action", ""))
	if a.is_empty() or who == null:
		return "something happened"
	var r: Dictionary = a["rumour"]
	var text: String = r.get("text", a["name"])
	var grander: Array = r.get("grander", [])
	var lv: int = int(b["level"])
	if lv > 0 and not grander.is_empty():
		text = grander[mini(lv - 1, grander.size() - 1)]
	text = text.replace("{who}", who.given_name)
	text = text.replace("{partner}", partner.given_name if partner != null else "someone")
	return text


## Beliefs pass along with distortion from the teller's honesty, imagination and grudges (§6).
func gossip(teller, listener) -> String:
	if sim.conversations != null and sim.social_threads_enabled:
		var leak: String = sim.conversations.obligations.gossip(teller,listener)
		if leak != "":
			return leak
	var tm = teller.mind
	var lm = listener.mind
	var options: Array = []
	for b in tm.beliefs.values():
		if sim.conversations != null and sim.conversations.information.sealed(teller,b.key):
			continue
		if lm.beliefs.has(b["key"]):
			continue
		if int(b["about"]) == listener.id:
			continue
		if int(b["about"]) == teller.id and (float(b["valence"]) < 0.0 or b.get("secret", false)):
			continue   # nobody spreads their own bad news or secrets
		if tm.told.get(b["key"], {}).has(listener.id):
			continue
		if b.get("confided", false) and teller.tv("loyalty") > 0.4:
			continue   # a kept secret (unless they're the fickle sort)
		options.append(b)
	if options.is_empty():
		return ""
	options.sort_custom(func(x, y): return float(x["juicy"]) > float(y["juicy"]))
	var b: Dictionary = options[0].duplicate()
	var chance: float = 0.25 + 0.4 * teller.tv("sociability") + 0.3 * float(b["juicy"]) - 0.2 * teller.tv("honesty")
	if rng.randf() > chance:
		return ""
	var note := ""
	if rng.randf() < (1.0 - teller.tv("honesty")) * 0.35 + teller.tv("imagination") * 0.25:
		b["level"] = int(b["level"]) + 1
		note = " (it grows in the telling)"
	# The dishonest with a grudge pin bad news on their enemy instead (false beliefs, §6).
	var r = tm.rival()
	# A verbatim account must never change subject while retaining the old name.
	var can_retarget := not b.has("text") or "{who}" in str(b.text)
	if can_retarget and float(b["valence"]) < 0.0 and r != null and r.id != int(b["about"]) and r.id != listener.id and teller.tv("honesty") < 0.35 \
			and float(teller.rel_to(r.id)["grudge"]) > 0.35:
		b["about"] = r.id
		b["truth"] = false
		b["key"] = b["key"] + ":twisted:%d" % r.id
		note = " (twisting it onto %s)" % r.given_name
	var trust: float = 0.45 + float(listener.rel_to(teller.id)["affection"]) + (teller.tv("honesty") - 0.5) * 0.4 + listener.tv("imagination") * 0.2
	tm.told.get_or_add(b["key"], {})[listener.id] = true
	sim.log_event("%s whispers to %s: \"%s\"%s" % [sim.link(teller), sim.link(listener), rumour_text(b), note], false)
	if rng.randf() > trust:
		listener.say(lm.voiced("Hm. I do not believe."))
		return rumour_text(b)
	b["how"] = Provenance.passed(sim, teller, options[0], clampf(trust, 0.0, 1.0), b.get("confided", false))
	b["source"] = "heard from " + teller.short_name()
	lm.beliefs[b["key"]] = b
	var about = sim.by_id.get(int(b["about"]), null)
	if about == null:
		return rumour_text(b)
	if float(b["valence"]) < 0.0:
		var rr: Dictionary = listener.rel_to(about.id)
		Why.shift(listener, about, "respect", float(rr["respect"]) - 0.05 * float(b["juicy"]), "I heard a rumour about them")
		lm.feel("suspicion", 0.15)
	# The Prior hears it: the subject is scolded, fairly or not.
	if listener.role == "prior" and b.get("secret", false) and float(b["valence"]) < -0.2:
		sim.log_event("%s hears that %s, and calls %s in." % [sim.link(listener), rumour_text(b), sim.link(about)], true)
		about.face -= 0.1
		if b["truth"]:
			about.mind.feel("shame", 0.4)
			about.mind.remember("The Prior found out (%s)." % rumour_text(b), 0.6, ["caught"], [], [listener.id], -0.5)
		else:
			about.mind.feel("anger", 0.5)
			about.mind.remember("Scolded by the Prior for something I did not do!", 0.8, ["humiliated"], [], [listener.id], -0.8)
			about.say(about.mind.voiced("I did not! Who say this?!"))
	return rumour_text(b)


## Strong stories get told at meals (§5, "memories become stories").
func share_story(teller, listener, preview_only := false) -> String:
	var tm = teller.mind
	var best: Dictionary = {}
	for mm in tm.memories:
		if float(mm["salience"]) >= 0.7 and float(mm["valence"]) >= 0.0 and not str(mm["text"]).begins_with("Saw ") \
				and not mm.get("told_to", {}).has(listener.id):
			best = mm
			break
	if best.is_empty():
		return ""
	if not preview_only:
		best.get_or_add("told_to", {})[listener.id] = true
	var k := "story:%d:%s" % [teller.id, str(best["text"]).md5_text().substr(0, 8)]
	if listener.mind.beliefs.has(k):
		return ""
	if preview_only:
		return str(best["text"])
	listener.mind.beliefs[k] = {"key": k, "kind": "rumour", "about": teller.id, "partner": -1, "action": "", "level": 0,
		"truth": true, "secret": false, "juicy": 0.4, "valence": 0.2, "source": "told by " + teller.short_name(), "day": sim.day(),
		"text": "{who} says: \"%s\"" % best["text"]}
	return str(best["text"])


# ================================================================ outcomes of special actions
# Each returns true if the action should skip the normal witness check.

func _outcome(kind: String, d, a: Dictionary, partner) -> bool:
	var m = d.mind
	var p: Dictionary = MindData.personality()
	match kind:
		"dust":
			if d.duty_room != "":
				var t: Vector2i = sim.map.dustiest_tile(d.duty_room, d.id)
				if t.x >= 0:
					sim.add_dust_credit(d, sim.map.dust_area(t, 0.9))
		"gossip":
			sim.share_gossip(d, partner)   # all three kinds of news (and mind rumours)
			sim.share_gossip(partner, d)
		"joke":
			if partner.tv("humour") > 0.45:
				partner.mind.feel("joy", 0.3)
				partner.add_affection(d, 0.06, "did me a kindness")
				partner.say(partner.mind.voiced("Ha! Hahaha! Again!"))
			else:
				partner.say(partner.mind.voiced("Hm. No."))
				m.feel("shame", 0.1)
		"apologise":
			var rp: Dictionary = partner.rel_to(d.id)
			if partner.tv("pride") > 0.8 and float(rp["grudge"]) > 0.5:
				partner.say(partner.mind.voiced("Sorry is cheap. Like your sandals."))
				m.feel("shame", 0.2)
			else:
				Why.shift(partner, d, "grudge", maxf(0.0, float(rp["grudge"]) - 0.3), "we made it up")
				var rd: Dictionary = d.rel_to(partner.id)
				Why.shift(d, partner, "grudge", maxf(0.0, float(rd["grudge"]) - 0.25), "we made it up")
				partner.add_affection(d, 0.1, "we made it up")
				partner.say(partner.mind.voiced("...Fine. Is forgotten."))
				sim.log_event("%s and %s make up." % [sim.link(d), sim.link(partner)], true)
				if m.rival_id == partner.id:
					m.rival_id = -1
		"gamble":
			if rng.randf() < 0.45 + d.fortune:
				m.feel("joy", 0.4)
				m.remember("Won big at dice behind the woodshed.", 0.5, [], ["gambling"], [], 0.6)
				if partner != null and partner.coins > 0:
					partner.coins -= 1
					d.coins += 1
			else:
				m.feel("anger", 0.3)
				m.remember("Lost my rice money at dice.", 0.5, [], ["gambling"], [], -0.5)
				if partner != null and d.coins > 0:
					d.coins -= 1
					partner.coins += 1
			if sim.get("standing") != null:
				sim.standing.caught_gambling([d, partner])
		"confide":
			for b in m.beliefs.values():
				if int(b["about"]) == d.id and b.get("secret", false) and not sim.conversations.information.sealed(d,b.key):
					var copy: Dictionary = b.duplicate()
					copy["confided"] = true
					copy["source"] = "confided"
					copy["how"] = Provenance.passed(sim, d, b, 1.0, true)
					partner.mind.beliefs[b["key"]] = copy
					break
			var c = m.crush()
			if c != null and c != partner:
				var k := "crush:%d" % d.id
				partner.mind.beliefs[k] = {"key": k, "kind": "rumour", "about": d.id, "partner": c.id, "action": "", "level": 0,
					"truth": true, "secret": true, "confided": true, "juicy": 0.9, "valence": 0.0, "source": "confided", "day": sim.day(),
					"text": "{who} is in love with %s" % c.given_name}
		"sworn":
			m.sworn[partner.id] = true
			partner.mind.sworn[d.id] = true
		"lose_letter":
			if rng.randf() < 0.3:
				# Only someone actually nearby can find it.
				var near_finders: Array = sim.cast.filter(func(o): return o != d and not o.asleep and not o.is_down() and _dist(o, d) <= SIGHT and sim.map.in_view(o.tile, d.tile))
				var finder = near_finders[rng.randi_range(0, near_finders.size() - 1)] if not near_finders.is_empty() else null
				var c2 = m.crush()
				if finder != null and c2 != null:
					var k2 := "letter:%d" % d.id
					finder.mind.beliefs[k2] = {"key": k2, "kind": "rumour", "about": d.id, "partner": c2.id, "action": "", "level": 0,
						"truth": true, "secret": true, "juicy": 1.0, "valence": -0.1, "source": "found the letter", "day": sim.day(),
						"text": "{who} wrote a love letter to %s. Very bad poem." % c2.given_name}
					sim.log_event("%s loses a love letter. %s finds it." % [sim.link(d), sim.link(finder)], false)
					finder.say(finder.mind.voiced("Oho. Oho ho ho."))
		"confess":
			_confess(d, partner)
		"scare_nearby":
			for o in sim.cast:
				if o != d and _dist(o, d) <= 9:
					if o.mind.fears("ghost") or o.tv("courage") < 0.35:
						o.mind.feel("fear", 0.6)
						o.mind.remember("Heard a ghost moaning behind the woodshed!", 0.7, [], ["ghost"], [], -0.6)
						o.mind.react("fear")
					var k3 := "ghost:%d" % sim.day()
					o.mind.beliefs[k3] = {"key": k3, "kind": "rumour", "about": d.id, "partner": -1, "action": a["id"], "level": 1,
						"truth": false, "secret": false, "juicy": 0.8, "valence": -0.1, "source": "heard it", "day": sim.day(),
						"text": "a ghost moans behind the woodshed at night"}
			return true
		"wake_everyone":
			for o in sim.cast:
				if _dist(o, d) > 12:
					continue   # only the people within earshot are woken
				if o.asleep:
					o.energy = maxf(0.0, o.energy - 0.1)
					o.mood = maxf(-1.0, o.mood - 0.1)
					o.mind.feel("anger", 0.15 + 0.2 * o.tv("temper"))
				if o.role == "prior" and o != d:
					o.mind.feel("anger", 0.6)
		"invent_technique":
			var made: Dictionary = Learning.dream_up(sim, d)     # a real one, that works in a fight
			if made.is_empty():
				sim.log_event("%s works on a new technique until the sweat runs. Nothing comes." % sim.link(d), false)
			else:
				d.say(m.voiced("%s! Remember this name!" % made.name))
			if rng.randf() < 0.3:
				d.take_hit("bruise", 0.1)
		"stone_head":
			if rng.randf() < 0.15 + d.fighting * 0.3:
				sim.log_event("[b]The stone cracks![/b] %s stands up, cross-eyed and triumphant." % sim.link(d), true)
				d.fame += 0.1
				m.feel("pride", 0.6)
				m.remember("Broke a stone with my head!", 0.9, ["praised"], [], [], 0.9)
			else:
				d.take_hit("bruise", 0.3)
				sim.log_event("The stone wins. %s lies on the ground seeing stars." % sim.link(d), true)
				m.feel("shame", 0.2)
		"challenge":
			if partner != null and not d.challenged.has(partner.id) and partner.role != "prior":
				sim.combat.issue_challenge(d, partner)
		"breakthrough":
			if rng.randf() < d.tv("piety") * 0.04:
				sim.log_event("[b]%s has a moment of real clarity in meditation.[/b] Their eyes are very clear." % sim.link(d), true)
				if sim.get("cultivation") != null:
					sim.cultivation._meditate(d, 120.0)   # worth two good hours on the cushion (may sense qi or break through)
				m.feel("awe", 0.8)
				d.fame += 0.1
				m.remember("Something opened, for one breath, during meditation.", 1.0, ["praised"], [], [], 1.0)
		"fast":
			d.hunger = minf(1.0, d.hunger + 0.2)
		"silence":
			m.silent_until = sim.total_minutes + 720.0
		"ghost_hunt":
			if rng.randf() < d.tv("imagination") * 0.35:
				m.feel("awe", 0.5)
				m.feel("fear", 0.3)
				m.remember("A ghost answered me in the woodshed. I am sure.", 0.9, ["survived_fear"], ["ghost"], [], 0.4)
				sim.log_event("%s claims a ghost knocked back. No source was confirmed." % sim.link(d), false)
		"weird_pill":
			if rng.randf() < 0.4:
				d.take_hit("internal", 0.15)
				sim.log_event("%s turns green and spends an hour behind the woodshed." % sim.link(d), true)
			else:
				sim.log_event("%s announces they feel 'one hundred years younger'. They are sixteen." % sim.link(d), true)
				m.feel("joy", 0.3)
		"kite_flight":
			if rng.randf() < 0.25:
				sim.log_event("[b]%s actually flies![/b] For about a hundred paces. Then a pine tree." % sim.link(d), true)
				d.fame += 0.3
				m.remember("I flew. I really flew.", 1.0, ["praised", "survived_fear"], ["kites", "heights"], [], 1.0)
			else:
				d.take_hit("bruise", 0.35)
				sim.log_event("%s's kite folds in half. %s rolls down the first slope." % [sim.link(d), d.given_name], true)
				m.remember("The kite did not fly. I did, briefly, downward.", 0.8, ["survived_fear"], ["kites"], [], -0.2)
		"machine":
			# About one machine in three goes wrong. Few of those should burn the woodshed down.
			var roll := rng.randf()
			if roll < 0.3:
				var shed: Vector2i = sim.map.spot_in(["woodshed"], d.tile, 1)
				if (roll < 0.08 or not sim.calmer_season_enabled) and sim.start_fire(shed, d, "a homemade machine"):
					sim.log_event("%s's machine catches fire in the woodshed!" % sim.link(d), true)
					notice_all(["fire"], "The woodshed machine caught fire.", 0.1)
				else:
					sim.log_event("%s's machine smokes, bangs and stops. Nothing catches." % sim.link(d), true)
		"novel":
			m.novel_chapters += 1
		"explore":
			var finds: Array = p["explore_finds"]
			var f: String = finds[rng.randi_range(0, finds.size() - 1)]
			m.remember("Found %s on the mountain." % f, 0.7, [], ["mountains"], [], 0.6)
			sim.log_event("%s comes back from the mountain talking about %s." % [sim.link(d), f], true)
		"treasure":
			if rng.randf() < 0.15:
				var found: int = rng.randi_range(3, 8)
				d.coins += found
				sim.log_event("[b]%s digs up a string of old coins![/b] (%d coins, and everyone saw)" % [sim.link(d), found], true)
				m.feel("joy", 0.8)
				m.remember("Found real treasure under the old pine.", 1.0, [], ["treasure", "gold"], [], 1.0)
				# Everyone knows they are rich now: the greedy start to wonder.
				for o in sim.cast:
					if o != d and o.tv("greed") > 0.7 and o.scheme.is_empty() and rng.randf() < 0.3:
						o.add_grudge(d, 0.15, "found treasure and did not share")
		"find_pet":
			if rng.randf() < 0.6 and sim.get("animals")!=null:
				var pet_name: String = ["General", "Little Abbot", "Dumpling", "Thunder", "Old Lung"][rng.randi_range(0, 4)]
				if sim.animals.finish_search(d,pet_name)==null:
					return false
				sim.log_event("%s befriends a %s and names it %s." % [sim.link(d), m.pet, pet_name], true)
				m.feel("love", 0.3)
				m.remember("Found a %s. It is mine now." % m.pet, 0.8, [], ["animals"], [], 0.8)
		"research":
			if rng.randf() < 0.3:
				m.remember("Found an old scroll that mentions %s." % m.topic_name(m.obsession), 0.6, [], [m.obsession], [], 0.6)
				m.feel("awe", 0.3)
				# Reading old scrolls is study: it counts toward the scripture exam.
				if d.skills.has("scripture"):
					d.skills["scripture"] = minf(0.95, float(d.skills["scripture"]) + 0.04)
				d.merit += 0.2
		"petition":
			var pr: Dictionary = partner.rel_to(d.id)
			var merit: float = d.fighting + d.face * 0.5 + float(pr["respect"]) + float(pr["affection"]) * 0.5 + d.fame
			if merit > 0.7 and d.rank == "Outer disciple" and d.rank_level == 0:
				# A real promotion, the same one an exam gives (rank, hall, sash, no more outer chores).
				sim.log_event("[b]%s grants %s's petition for the rank of inner disciple![/b]" % [sim.link(partner), sim.link(d)], true)
				if sim.get("progression") != null:
					sim.progression.promote(d, partner)
				else:
					d.rank_level = 1
					d.rank = "Inner disciple"
				m.feel("joy", 0.8)
				m.feel("pride", 0.6)
			else:
				sim.log_event("%s tells %s: \"Not yet.\"" % [sim.link(partner), sim.link(d)], true)
				m.feel("shame", 0.4)
				m.setback()
		"recruit":
			if float(partner.rel_to(d.id)["affection"]) > 0.15 and rng.randf() < 0.4 + partner.tv("curiosity") * 0.4:
				if m.society.is_empty():
					var names := ["Hidden Lotus", "Midnight Crane", "Seventh Dumpling", "Silent Broom", "Jade Toad", "Iron Peach"]
					m.society = {"name": names[rng.randi_range(0, names.size() - 1)], "members": []}
				m.society["members"].append(partner.id)
				partner.mind.member_of = d.id
				sim.log_event("%s joins %s's secret Society of the %s." % [sim.link(partner), sim.link(d), m.society["name"]], false)
			else:
				partner.say(partner.mind.voiced("Secret club? I am too busy. Sorry."))
				m.today["recruit_member"] = 3
				m.setback()
				return true
		"meeting":
			pass
		"smear":
			var r = m.rival()
			if r != null:
				var lines: Array = p["smears"]
				var k4 := "smear:%d:%d" % [r.id, sim.day()]
				var b2 := {"key": k4, "kind": "rumour", "about": r.id, "partner": -1, "action": "", "level": 0, "truth": false,
					"secret": true, "juicy": 0.7, "valence": -0.5, "source": "heard from " + d.short_name(), "day": sim.day(),
					"text": str(lines[rng.randi_range(0, lines.size() - 1)]).replace("{rival}", "{who}")}
				b2.source = "made it up"
				m.beliefs[k4] = b2.duplicate()
				gossip(d, partner)
		"sabotage":
			if partner != null:
				# The staff is only loosened now; it fails the next time its owner really trains (Disciple._trained).
				partner.mind.pending["sabotaged"] = d.id
		"frame":
			var prior = choose_partner(d, "elder")
			# The Prior only finds the jar if they are actually in the dormitory with it.
			if prior != null and _dist(prior, partner) <= 6:
				var k5 := "framed:%d:%d" % [partner.id, sim.day()]
				prior.mind.beliefs[k5] = {"key": k5, "kind": "rumour", "about": partner.id, "partner": -1, "action": "smuggle_wine", "level": 0,
					"truth": false, "secret": true, "juicy": 0.8, "valence": -0.6, "source": "found the jar", "day": sim.day()}
				sim.log_event("%s finds a wine jar under %s's bed." % [sim.link(prior), sim.link(partner)], true)
				partner.face -= 0.15
				partner.mind.feel("anger", 0.6)
				partner.mind.feel("shame", 0.3)
				partner.mind.remember("Punished for a wine jar I never saw!", 0.9, ["humiliated"], ["wine"], [], -0.9)
				partner.say(partner.mind.voiced("That is NOT my jar!"))
		"forge":
			var prior2 = choose_partner(d, "elder")
			# The letter only reaches the Prior if the forger is close enough to slip it to them.
			if prior2 != null and partner != null and _dist(prior2, d) <= 4:
				var rr2: Dictionary = prior2.rel_to(partner.id)
				Why.shift(prior2, partner, "respect", float(rr2["respect"]) - 0.2, "was reported to me")
				Why.shift(prior2, partner, "affection", float(rr2["affection"]) - 0.15, "was reported to me")
				sim.log_event("A letter in %s's handwriting, insulting the sutras, reaches %s." % [sim.link(partner), sim.link(prior2)], true)
		"manual":
			m.has_manual = true
		"declare_rival":
			m.rival_id = partner.id
			if partner.tv("pride") > 0.6 or partner.tv("temper") > 0.6:
				partner.mind.rival_id = d.id
				partner.say(partner.mind.voiced("Anytime. Anywhere."))
			else:
				partner.say(partner.mind.voiced("...Me? Why me?"))
		"run_away":
			sim.log_event("At dawn %s is found sitting by the road below the gate, and walked back up." % sim.link(d), true)
			d.mood = -0.2
			m.feel("grief", 0.4)
			m.feel("shame", 0.3)
			m.remember("Ran away. Only got as far as the road.", 0.9, ["caught"], ["mountains"], [], -0.5)
			for o in sim.cast:
				if float(o.rel_to(d.id)["affection"]) > 0.2:
					o.mind.feel("fear", 0.3)
			return true
		"defend":
			var bully = null
			for o in sim.cast:
				if o != d and o != partner and float(partner.rel_to(o.id)["grudge"]) > 0.2 and _dist(o, d) <= SIGHT and sim.map.in_view(o.tile, d.tile):
					bully = o
			if bully != null:
				if bully.tv("courage") < d.tv("courage"):
					sim.log_event("%s backs off from %s." % [sim.link(bully), sim.link(d)], true)
					bully.mind.feel("shame", 0.3)
				else:
					bully.add_grudge(d, 0.2, "stuck their nose in")
		"tall_tale":
			var k6 := "tale:%d:%d" % [d.id, sim.day()]
			var subject: String = m.topic_name(m.obsession) if m.obsession != "" else "a ghost"
			var tale := {"key": k6, "kind": "rumour", "about": d.id, "partner": -1, "action": "", "level": 1, "truth": false,
				"secret": false, "juicy": 0.7, "valence": 0.2, "source": "told by " + d.short_name(), "day": sim.day(),
				"text": "{who} says %s spoke to them in the night" % subject}
			for o in sim.cast:
				if o != d and _dist(o, d) <= 8 and not o.asleep:
					o.mind.beliefs[k6] = tale.duplicate()
			return true
	return false


func _confess(d, partner) -> void:
	var m = d.mind
	var aff: float = partner.rel_to(d.id)["affection"]
	var yes: bool = aff > 0.3 or (aff > 0.05 and partner.tv("romance") > 0.6 and rng.randf() < 0.6)
	if partner.mind.crush_id == d.id:
		yes = true
	if yes:
		sim.log_event("[b]%s confesses to %s at the moon gate. %s says yes![/b]" % [sim.link(d), sim.link(partner), partner.given_name], true)
		partner.say(partner.mind.voiced("...Yes. Idiot. Yes."))
		m.feel("love", 0.8)
		m.feel("joy", 0.8)
		partner.mind.feel("love", 0.6)
		partner.mind.crush_id = d.id
		d.add_affection(partner, 0.3, "I told them I love them")
		partner.add_affection(d, 0.3, "told me they love me")
		m.remember("%s said yes." % partner.short_name(), 1.0, [], ["love"], [partner.id], 1.0)
		partner.mind.remember("%s confessed to me at the moon gate." % d.short_name(), 0.9, [], ["love"], [d.id], 0.8)
		if m.ambition.get("id", "") == "win_crush":
			m.complete_ambition()
	else:
		sim.log_event("%s confesses to %s. %s is very kind about it, which is worse." % [sim.link(d), sim.link(partner), partner.given_name], true)
		partner.say(partner.mind.voiced("You are... a good friend. Like a brother. A small brother."))
		m.feel("grief", 0.7)
		m.feel("shame", 0.5)
		m.remember("%s said no." % partner.short_name(), 1.0, ["rejected"], ["love"], [partner.id], -1.0)
		m.crush_id = -1
		m.abandon_ambition("rejected")
		for o in sim.cast:
			if o != d and o != partner and _dist(o, d) <= SIGHT and sim.map.in_view(o.tile, d.tile):
				var k := "rejected:%d" % d.id
				o.mind.beliefs[k] = {"key": k, "kind": "rumour", "about": d.id, "partner": partner.id, "action": "", "level": 0,
					"truth": true, "secret": false, "juicy": 0.9, "valence": -0.3, "source": "saw it", "day": sim.day(),
					"text": "{who} confessed to %s and was turned down" % partner.given_name}


## A coward whose friend is fighting (or down near) a beast may run in anyway (§9.6).
func friend_in_danger(d):
	if not d.mind.flags.get("brave_for_friends", false) and d.tv("loyalty") < 0.85:
		return null
	if not sim.combat.beast_active() or d.health() < 0.4:
		return null
	for o in sim.cast:
		if o == d:
			continue
		if float(d.rel_to(o.id)["affection"]) < 0.3 and not d.mind.sworn.has(o.id):
			continue
		if o.is_down() or o.goal_key == "fight_beast":
			return o
	return null
