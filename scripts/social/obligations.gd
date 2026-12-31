extends RefCounted
## One entry per accepted promise. Coins and called debts are reserved until
## the physical action finishes. Social consequences require direct knowledge.
const TASKS := {"distract":"Keep somebody talking for three minutes", "guard":"Stay close and guard for ten minutes",
	"dust":"Dust a room for somebody", "secret":"Keep a meeting private", "fetch":"Fetch a tool"}
var sim
var jobs := {}
var debts := {} # debtor -> creditor -> count
var serial := 0
var called_today := {}

func _init(world) -> void:
	sim = world

func owed(a, b) -> int:
	return debts.get(a.id, {}).get(b.id, 0)

func credit(a, b, count := 1) -> void:
	var row: Dictionary = debts.get_or_add(a.id, {})
	row[b.id] = owed(a, b) + count

func current(b) -> Dictionary:
	for j in jobs.values():
		if j.helper == b.id and j.state == "active" and j.kind != "secret" and not j.get("shirk",false):
			return j
	return {}

func shared(a, b) -> Dictionary:
	for p in sim.conversations.threads.upcoming(a):
		if b.id in p.ids and p.at > sim.total_minutes:
			return p
	return {}

func lock_for(b, plan_id: int) -> Dictionary:
	for j in jobs.values():
		if j.kind == "secret" and j.meeting == plan_id and j.helper == b.id and j.state == "active":
			return j
	return {}

func nearby(a, b, radius := 2) -> bool:
	return a in sim.cast and b in sim.cast and not a.is_down() and not b.is_down() and not a.asleep and not b.asleep and a.tile.distance_to(b.tile) <= radius and sim.map.in_view(a.tile, b.tile)

## A task built from what was said (scripts/talk/deeds.gd). Empty when there is nothing to do.
func make(a, b, act: Dictionary, minutes := 180.0) -> Dictionary:
	var d := {"kind":act.a, "terms":"free", "n":0, "target":-1, "until":sim.total_minutes + minutes}
	match act.a:
		"distract":
			d.target = int(act.get("who", -1))
			if not sim.by_id.has(d.target):
				return {}
			d.person = sim.by_id[d.target].short_name()
		"dust":
			d.room = act.get("room", a.duty_room)
			if a.job != "dust" or a.chores_done or a.duty_room != d.room or d.room == "":
				return {}
			d.tile = sim.map.dustiest_tile(d.room, b.id)
			if d.tile.x < 0 or sim.map.dust[sim.map.idx(d.tile)] <= 0.0:
				return {}
		"fetch":
			d.uid = int(act.uid)
			d.item = act.name
			d.tile = Vector2i(int(act.tile[0]), int(act.tile[1]))
		"secret":
			var plan := shared(a, b)
			if plan.is_empty():
				return {}
			d.meeting = plan.id
			d.subject = "our meeting at the %s on %s" % [sim.conversations.threads.place_name(plan.place), sim.conversations.threads.time_label(plan.at)]
			d.until = plan.at
	return d

func verb(d: Dictionary) -> String:
	var action := ""
	match d.kind:
		"secret": return "keep %s between us until we’re due to meet" % d.subject
		"guard": action = "stay close and guard them for ten minutes"
		"distract": action = "keep %s talking for three minutes" % d.person
		"dust": action = "dust a patch of the %s" % sim.map.room_name(d.room)
		"fetch": action = "bring the %s" % d.item
	return "%s by %s" % [action, sim.conversations.threads.time_label(d.until)]

func valid(a, b, d: Dictionary) -> bool:
	if sim.total_minutes >= d.until or (d.kind != "secret" and not current(b).is_empty()):
		return false
	if d.terms == "coin" and a.coins < d.n:
		return false
	if d.kind == "secret" and shared(a,b).get("id",-1) != d.meeting:
		return false
	if d.kind == "secret" and not lock_for(b,d.meeting).is_empty():
		return false
	if d.kind == "dust" and (a.job != "dust" or a.duty_room != d.room or d.tile.x < 0):
		return false
	if d.kind == "fetch":
		if sim.gear.hand_of(b) != null or sim.gear.offhand_of(b) != null:
			return false
		return sim.gear.ground_at(d.tile).any(func(it): return it.uid == d.uid)
	return d.target < 0 or sim.by_id.get(d.target) in sim.cast

func agree(a, b, d: Dictionary) -> bool:
	if not valid(a,b,d):
		return false
	serial += 1
	var j := d.duplicate(true)
	j.merge({"id":serial,"asker":a.id,"helper":b.id,"state":"active","progress":0.0,"phase":"start"})
	jobs[serial] = j
	if j.terms == "coin":
		a.coins -= j.n
	b.add_memory("I promised %s I would %s." % [a.short_name(),verb(j)], 0.65)
	return true

func settle(j: Dictionary, state: String, known := true) -> void:
	if j.state != "active":
		return
	j.state = state
	var a = sim.by_id.get(j.asker)
	var b = sim.by_id.get(j.helper)
	var kept := state == "kept"
	if j.terms == "coin":
		var payee = b if kept else a
		if payee != null:
			payee.coins += j.n
	if a == null or b == null:
		return
	if j.terms == "owe" and kept:
		credit(a,b)
	if j.kind != "secret" and b.goal_key == "promise" and b.fight == null:
		b._abort()
		b.goal_key = ""
	if j.has("silence_incident"):
		sim.conversations.encounters.finish_chore(a,b,j)
	if not known:
		j.hidden = true
		return
	if state in ["kept","broken","betrayed"]:
		sim.conversations.history.remember(a,b,state,"dusting the " + sim.map.room_name(j.room) if j.kind == "dust" else ("our secret meeting" if j.kind == "secret" else "helping me"))
	if kept:
		a.add_affection(b,0.04, "kept a promise to me")
	elif state in ["broken","betrayed"]:
		a.add_grudge(b,0.12 if state == "broken" else 0.3,"broke a promise")
		a.add_affection(b,-0.06, "broke a promise to me")
	if j.kind != "secret":
		sim.log_event("%s · %s · %s" % [b.short_name(),TASKS[j.kind],state],false)

func player_dusted(b, tile: Vector2i, removed: float) -> void:
	var j := current(b)
	if j.get("kind","") != "dust" or (not j.has("silence_incident") and not sim.word._is_player(b)) or sim.total_minutes >= j.until:
		return
	if sim.map.room_at(tile) == j.room and removed > 0.0:
		settle(j,"kept")

func destination(j: Dictionary, a, b) -> Vector2i:
	if j.kind == "dust" or (j.kind == "fetch" and j.phase == "start"):
		return j.tile
	var person = a if j.target < 0 else sim.by_id.get(j.target)
	if person == null or person not in sim.cast:
		return b.tile
	return b.free_spot_near(person.tile, 1 if j.kind == "fetch" else 2)

func steps(b) -> Array:
	var j := current(b)
	if j.is_empty():
		return []
	var a = sim.by_id.get(j.asker)
	if a == null:
		return []
	var tile := destination(j,a,b)
	# Recheck a moving person's position instead of walking to yesterday's destination.
	if tile != b.tile:
		return [{"walk":tile,"text":TASKS[j.kind]}]
	return [{"act":"promise","mins":2.0,"text":TASKS[j.kind]}]

func guarding(b, a) -> bool:
	var j := current(b)
	return j.get("kind") == "guard" and j.asker == a.id and nearby(a,b) and sim.total_minutes < j.until

func _tell(b, recipient, text: String) -> void:
	b.say(text)
	recipient.add_memory("%s told me, “%s”" % [b.short_name(),text],0.7)

func _work(j: Dictionary, a, b, person, m: float) -> void:
	if j.kind == "guard":
		if guarding(b,a) and (b.goal_key == "promise" or b.activity == "fight_beast" or b.fight != null):
			j.progress += m
			if j.progress >= 10:
				settle(j,"kept")
		return
	if b.goal_key != "promise" or b.fight != null or b.asleep or b.is_down() or not b.path.is_empty():
		return
	match j.kind:
		"dust":
			if b.tile != j.tile or b.activity != "promise":
				return
			j.progress += m
			if j.progress >= (4 if b.has_tool("broom") else 9):
				if sim.map.dust[sim.map.idx(j.tile)] <= 0:
					_next_patch(j,b)
					return
				b._dusted(j.tile)
				settle(j,"kept")
		"fetch":
			var g = sim.gear
			if j.phase == "start":
				if b.tile != j.tile:
					return
				if g.hand_of(b) != null or g.offhand_of(b) != null or not g.pick_up(b,j.tile,j.uid).ok:
					settle(j,"unavailable")
					return
				j.phase = "return"
				b._abort()
			elif g.hand_of(b) == null or g.hand_of(b).uid != j.uid:
				settle(j,"unavailable")
			elif nearby(a,b,1) and g.hand_of(a) == null and g.offhand_of(a) == null and a.carrying == null and a.fight == null:
				g.hands[a.id] = g._take_off(b,"hand")
				g._changed()
				settle(j,"kept")
		"distract":
			if not nearby(b,person) or person.fight != null:
				return
			if j.phase == "start" and sim.conversations.available(person):
				_tell(b,person,"Could I have a moment of your time?")
				if person.rel_to(b.id).grudge > 0.35:
					settle(j,"declined")
					return
				person._abort()
				person.activity = "chat"
				person.activity_left = 4.0
				person.hold_until = sim.total_minutes + 4.0
				person.face_who = b
				person.goal_text = "Talking with " + b.short_name()
				person.say("All right. What is it?")
				j.phase = "talk"
			elif j.phase == "talk":
				if person.activity != "chat" or person.face_who != b:
					settle(j,"interrupted")
					return
				j.progress += m
				if j.progress >= 3:
					settle(j,"kept")

## Somebody else cleaned this spot first. The work is still owed while the room is dirty. Once the
## room is clean there is nothing left to do, and that is nobody's broken promise.
func _next_patch(j: Dictionary, b) -> void:
	var tile: Vector2i = sim.map.dustiest_tile(j.room,b.id)
	if tile.x >= 0 and sim.map.dust[sim.map.idx(tile)] > 0:
		j.tile = tile
		j.progress = 0.0
		if b.goal_key == "promise":
			b._abort()
	else:
		settle(j,"released")

func step(m: float) -> void:
	for j in jobs.values():
		if j.state != "active":
			continue
		var a = sim.by_id.get(j.asker)
		var b = sim.by_id.get(j.helper)
		var person = sim.by_id.get(j.target)
		if a == null or b == null or a.dead or b.dead or a.gone or b.gone or (j.target >= 0 and (person == null or person.dead or person.gone)):
			settle(j,"canceled")
		elif sim.total_minutes >= j.until:
			if j.kind == "secret":
				settle(j,"kept",false)
			elif j.kind == "dust" and sim.map.room_avg_dust(j.room) <= 0.01:
				settle(j,"released")
			else:
				settle(j,"interrupted" if b.is_down() or b.fight != null else "broken")
		elif j.kind != "secret" and b in sim.cast and (sim.mode.watch or b != sim.mode.player) and (person == null or sim.mode.watch or person != sim.mode.player):
			_work(j,a,b,person,m)
		elif j.kind != "secret" and b in sim.cast and b == sim.mode.player:
			_player_work(j,a,b,m)

## The player keeps a promise by doing it, not by picking a menu entry.
func _player_work(j: Dictionary, a, b, m: float) -> void:
	match j.kind:
		"guard":
			if nearby(a,b,3):
				j.progress += m
				if j.progress >= 10:
					settle(j,"kept")
		"distract":
			var s: Dictionary = sim.conversations.active
			if not s.is_empty() and j.target in [s.opener,s.other]:
				j.progress += m
				if j.progress >= 3:
					settle(j,"kept")
		"fetch":
			var it = sim.gear.hand_of(b)
			if it != null and it.uid == j.uid and nearby(a,b,1) and sim.gear.hand_of(a) == null and sim.gear.offhand_of(a) == null and a.fight == null:
				sim.gear.hands[a.id] = sim.gear._take_off(b,"hand")
				sim.gear._changed()
				settle(j,"kept")

## What a promised-secret meeting would sound like if this person let it slip to the listener.
func leaky(b, listener) -> Dictionary:
	for j in jobs.values():
		if j.state == "active" and j.kind == "secret" and j.helper == b.id and j.asker != listener.id and sim.by_id.has(j.asker):
			return j
	return {}

## Idle gossip can carry a secret meeting further, if the keeper is the disloyal sort.
func gossip(b, listener) -> String:
	var j := leaky(b, listener)
	if j.is_empty() or b.tv("loyalty") >= 0.25 or b.tv("honesty") >= 0.35 or (not sim.mode.watch and b == sim.mode.player):
		return ""
	var words := "I promised to keep this quiet, but %s and I arranged %s." % [sim.by_id[j.asker].short_name(), j.subject]
	listener.add_memory("%s told me: “%s”" % [b.short_name(), words], 0.7)
	leaked(j, b, listener)
	return words

func leaked(j: Dictionary, b, listener, volume := 1) -> void:
	var a = sim.by_id.get(j.asker)
	var seen := volume > 0 and nearby(a,b,5 if volume == 2 else 2)
	if seen:
		a.add_memory("I heard %s tell %s about our meeting." % [b.short_name(),listener.short_name()],0.9)
	settle(j,"betrayed",seen)

func summary(p) -> String:
	var lines: Array = sim.outdoors.social_care_summary(p) + sim.conversations.restitution.summary(p) + sim.conversations.deeds.summary(p) + sim.conversations.errands.summary(p) + sim.conversations.ventures.summary(p)
	for j in jobs.values():
		if j.helper == p.id and j.state == "active":
			lines.append("You promised %s to %s" % [sim.by_id[j.asker].short_name(),verb(j)])
		if j.asker == p.id and (j.state == "active" or (j.get("hidden",false) and sim.total_minutes < j.until)) and sim.by_id.has(j.helper):
			lines.append("%s · %s · %s" % [sim.by_id[j.helper].short_name(),TASKS[j.kind],sim.conversations.threads.time_label(j.until)])
	return " · ".join(lines)

## A partner may ask for discretion about a real appointment. NPCs can
## also recruit help with a real assignment, including calling in a debt.
func _can_call(a,b) -> bool:
	if owed(b,a)<=0 or a.job != "dust" or a.chores_done or a.duty_room=="" or not current(b).is_empty():
		return false
	if called_today.get(Vector2i(a.id,b.id),-1)==sim.day() or sim.map.room_avg_dust(a.duty_room)<0.08:
		return false
	var tile: Vector2i = sim.map.dustiest_tile(a.duty_room,b.id)
	return tile.x>=0 and sim.map.dust[sim.map.idx(tile)]>0.12

func debtor(a,c):
	if a.job != "dust" or a.chores_done:
		return null
	for id in debts:
		if debts[id].get(a.id,0)<=0:
			continue
		var b = sim.by_id.get(id)
		if c.can_approach(a,b) and a.tile.distance_to(b.tile)<=18 and _can_call(a,b):
			return b
	return null

