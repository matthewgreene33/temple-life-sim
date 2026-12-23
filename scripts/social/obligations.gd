extends RefCounted
## One entry per accepted promise. Coins and called debts are reserved until
## the physical action finishes. Social consequences require direct knowledge.
const TASKS := {"message":"Deliver a message", "invite":"Arrange a meeting for me",
	"distract":"Distract someone for three minutes", "lie":"[LIE] Say our meeting was canceled",
	"guard":"Stay close and protect me for ten minutes", "dust":"Help dust my assigned room",
	"secret":"Keep our meeting private", "fetch":"Fetch a tool"}
const TARGETED := ["message", "invite", "distract", "lie"]
const MESSAGES := ["I’d like to speak with you.", "Please come find me.", "I’m sorry."]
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
		if j.helper == b.id and j.state == "active" and j.kind != "secret":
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

func candidates(a, b) -> Array:
	var rows := []
	var plan := shared(a, b)
	if not plan.is_empty() and lock_for(b, plan.id).is_empty():
		rows.append(["ask:job:secret", TASKS.secret])
	if not current(b).is_empty():
		return rows
	for kind in ["guard","message","invite","distract"]:
		rows.append(["ask:job:" + kind, TASKS[kind]])
	if not plan.is_empty():
		rows.append(["ask:job:lie", TASKS.lie])
	if a.job == "dust" and not a.chores_done and sim.map.room_avg_dust(a.duty_room) >= 0.08:
		rows.append(["ask:job:dust", TASKS.dust])
	if sim.gear.hand_of(b) == null and sim.gear.offhand_of(b) == null:
		for tile in sim.gear.ground:
			if a.tile.distance_to(tile) > 6 or not sim.map.in_view(a.tile, tile):
				continue
			for it in sim.gear.ground_at(tile):
				if it.kind in ["bucket","rake","hatchet","broom"] and not it.has("valuable"):
					rows.append(["ask:fetch:%d" % it.uid, "Fetch the %s at %s" % [it.name, tile]])
	return rows

func choices(a, b, d: Dictionary) -> Array:
	var out := []
	var t = sim.conversations.threads
	match d.stage:
		"target":
			for person in sim.cast:
				if person == a or person == b or person.dead or person.gone:
					continue
				if d.kind == "invite" and (t._has_plan(a.id, person.id) or t.open_times(a, person).is_empty()):
					continue
				out.append(["ask:target:%d" % person.id, person.full_title()])
		"message":
			for i in MESSAGES.size():
				out.append(["ask:message:%d" % i, MESSAGES[i]])
		"appointment":
			for at in t.open_times(a, sim.by_id[d.target]):
				out.append(["ask:appointment:%d" % int(at), "At the well · " + t.time_label(at)])
		"deadline":
			for m in [30,90,180]:
				out.append(["ask:deadline:%d" % m, "Within %d minutes" % m])
		"terms":
			out.append(["ask:terms:free","Ask without offering payment"])
			if a.coins > 0:
				out.append(["ask:terms:coin","Offer one coin on completion"])
			out.append(["ask:terms:owe","Promise a favor in return"])
			if owed(b, a) > 0:
				out.append(["ask:terms:call","Call in a favor they owe you"])
	return out

func draft(a, b, d: Dictionary, key: String) -> void:
	var value := key.get_slice(":", 1)
	var t = sim.conversations.threads
	match key.get_slice(":", 0):
		"job", "fetch":
			d.kind = "fetch" if key.begins_with("fetch:") else value
			d.task = true
			d.terms = "free"
			d.target = -1
			d.stage = "target" if d.kind in TARGETED else "deadline"
			if d.kind == "fetch":
				for tile in sim.gear.ground:
					for it in sim.gear.ground_at(tile):
						if it.uid == int(value):
							d.uid = it.uid
							d.tile = tile
							d.item = it.name
			if d.kind == "dust":
				d.room = a.duty_room
				d.tile = sim.map.dustiest_tile(d.room, b.id)
			if d.kind in ["secret","lie"]:
				var plan := shared(a, b)
				d.meeting = plan.id
				d.subject = "our meeting at the %s on %s" % [t.place_name(plan.place), t.time_label(plan.at)]
				d.until = plan.at
				if d.kind == "secret":
					d.stage = "preview"
					d.volume = 0 if sim.conversations._distance(a,b) <= 1 else 1
		"target":
			d.target = int(value)
			d.person = sim.by_id[d.target].short_name()
			d.stage = {"invite":"appointment","message":"message","lie":"terms"}.get(d.kind, "deadline")
		"message":
			d.message = MESSAGES[int(value)]
			d.stage = "deadline"
		"appointment":
			d.at = float(value)
			d.until = d.at - 15
			d.stage = "terms"
		"deadline":
			d.until = sim.total_minutes + int(value)
			d.stage = "terms"
		"terms":
			d.terms = value
			d.stage = "preview"

func verb(d: Dictionary) -> String:
	var action := ""
	match d.kind:
		"message": action = "tell %s from me, “%s”" % [d.person,d.message]
		"invite": action = "arrange for %s to meet me at the well on %s" % [d.person,sim.conversations.threads.time_label(d.at)]
		"lie": action = "tell %s that %s was canceled, even though it’s still on" % [d.person,d.subject]
		"secret": return "keep %s between us until we’re due to meet" % d.subject
		"guard": action = "stay close and guard me for ten minutes"
		"distract": action = "keep %s talking for three minutes" % d.person
		"dust": action = "dust a patch of the %s for me" % sim.map.room_name(d.room)
		"fetch": action = "bring me the %s at %s" % [d.item,d.tile]
	var payment: String = {"free":"", "coin":" for one coin", "owe":" in exchange for a favor", "call":" to repay the favor you owe me"}[d.terms]
	return "%s by %s%s" % [action, sim.conversations.threads.time_label(d.until), payment]

func valid(a, b, d: Dictionary) -> bool:
	if sim.total_minutes >= d.until or (d.kind != "secret" and not current(b).is_empty()):
		return false
	if d.terms == "coin" and a.coins < 1 or d.terms == "call" and owed(b,a) < 1:
		return false
	if d.kind in ["secret","lie"] and shared(a,b).get("id",-1) != d.meeting:
		return false
	if d.kind == "secret" and not lock_for(b,d.meeting).is_empty():
		return false
	if d.kind == "dust" and (a.job != "dust" or a.duty_room != d.room or d.tile.x < 0):
		return false
	if d.kind == "fetch":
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
		a.coins -= 1
	elif j.terms == "call":
		credit(b,a,-1)
	b.add_memory("I promised %s I would %s." % [a.short_name(),verb(j)], 0.65)
	return true

func negotiate(c, session: Dictionary, a, b, d: Dictionary) -> void:
	var reply := ""
	var rel = b.rel_to(a.id)
	if not valid(a,b,d):
		reply = "That’s no longer possible."
	elif rel.grudge > 0.45 or (d.tone == 2 and b.tv("pride") > 0.6) or (d.kind == "lie" and b.tv("honesty") > 0.6) or (d.kind == "guard" and b.health() < 0.45):
		reply = "I won’t do that."
		if d.terms == "call":
			a.add_grudge(b,0.06,"refused to repay a favor")
	elif d.kind != "secret" and d.terms == "free" and b.tv("greed") > 0.7 and rel.affection < 0.4:
		reply = "I’ll do it for one coin." if a.coins > 0 else "You’ll owe me a favor. Deal?"
		session.counter = d.duplicate(true)
		session.counter.terms = "coin" if a.coins > 0 else "owe"
	elif agree(a,b,d):
		reply = "You have my word."
	c._line(session,b,reply)
	if not session.has("counter"):
		c._end_exchange(session)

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
			payee.coins += 1
	if a == null or b == null:
		return
	if j.terms == "owe" and kept:
		credit(a,b)
	if j.terms == "call" and not kept:
		credit(b,a)
	if j.kind != "secret" and b.goal_key == "promise" and b.fight == null:
		b._abort()
		b.goal_key = ""
	if j.has("silence_incident"):
		sim.conversations.encounters.finish_chore(a,b,j)
	if not known:
		j.hidden = true
		return
	if state in ["kept","broken","betrayed"]:
		sim.conversations.history.remember(a,b,state,TASKS[j.kind].trim_prefix("[LIE] ").to_lower() if j.kind != "dust" else "dusting the " + sim.map.room_name(j.room))
	if kept:
		a.add_affection(b,0.04)
	elif state in ["broken","betrayed"]:
		a.add_grudge(b,0.12 if state == "broken" else 0.3,"broke a promise")
		a.add_affection(b,-0.06)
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

func _report(j: Dictionary, a, b, person) -> void:
	match j.kind:
		"message":
			_tell(b,person,"%s says, “%s”" % [a.short_name(),j.message])
		"invite":
			var t = sim.conversations.threads
			_tell(b,person,"%s asks to meet at the well on %s." % [a.short_name(),t.time_label(j.at)])
			if person.rel_to(a.id).grudge >= 0.22 or person.rel_to(a.id).affection < -0.05 or t._has_plan(a.id,person.id) or not t.open_times(a,person).has(j.at):
				person.say("I can’t make that meeting.")
				settle(j,"declined")
				return
			person.say("I’ll be there.")
			t.schedule(a,person,"meet",j.at,"well",false)
		"lie":
			var plan := shared(a,b)
			if plan.get("id",-1) != j.meeting:
				settle(j,"canceled")
				return
			var text := "%s and I canceled our meeting at the %s." % [a.short_name(),sim.conversations.threads.place_name(plan.place)]
			_tell(b,person,text)
			var key := "canceled:%d" % j.meeting
			if person.rel_to(b.id).grudge < 0.3:
				person.mind.beliefs[key] = {"key":key,"about":a.id,"partner":b.id,"truth":false,"level":0,
					"kind":"rumour","secret":false,"action":"","day":sim.day(),
					"text":"%s and %s canceled their meeting on %s." % [a.short_name(),b.short_name(),sim.conversations.threads.time_label(plan.at)],
					"source":"heard from " + b.short_name(),"juicy":0.5,"valence":0.0}
	settle(j,"kept")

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
					settle(j,"canceled")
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
		_:
			if nearby(b,person) and sim.conversations.available(person):
				_report(j,a,b,person)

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
			else:
				settle(j,"interrupted" if b.is_down() or b.fight != null else "broken")
		elif j.kind != "secret" and b in sim.cast and (sim.mode.watch or b != sim.mode.player) and (person == null or sim.mode.watch or person != sim.mode.player):
			_work(j,a,b,person,m)

func leak(b, listener, deliberate := false, preview_only := false, volume := 1) -> String:
	for j in jobs.values():
		if j.state != "active" or j.kind != "secret" or j.helper != b.id or j.asker == listener.id:
			continue
		var a = sim.by_id.get(j.asker)
		if a == null or not nearby(b,listener) or shared(a,b).get("id",-1) != j.meeting:
			continue
		if not deliberate and (b.tv("loyalty") >= 0.25 or b.tv("honesty") >= 0.35 or (not sim.mode.watch and b == sim.mode.player)):
			continue
		var words := "I promised to keep this quiet, but %s and I arranged %s." % [a.short_name(),j.subject]
		if preview_only:
			return words
		_tell(b,listener,words)
		listener.mind.beliefs.erase("canceled:%d" % j.meeting)
		var seen := volume > 0 and nearby(a,b,5 if volume == 2 else 2)
		if seen:
			a.add_memory("I heard %s disclose our meeting to %s." % [b.short_name(),listener.short_name()],0.9)
		settle(j,"betrayed",seen)
		return words
	return ""

func summary(p) -> String:
	var lines: Array = sim.outdoors.social_care_summary(p) + sim.conversations.restitution.summary(p)
	for j in jobs.values():
		if j.helper == p.id and j.state == "active" and j.kind == "dust":
			lines.append("Dust the %s for %s by %s" % [sim.map.room_name(j.room),sim.by_id[j.asker].short_name(),sim.conversations.threads.time_label(j.until)])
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

func initiate(c, session: Dictionary, a, b, interactive: bool) -> bool:
	var d := {"tone":0,"volume":0 if c._distance(a,b) <= 1 else 1}
	if _can_call(a,b):
		draft(a,b,d,"job:dust")
		draft(a,b,d,"deadline:90")
		draft(a,b,d,"terms:call")
		called_today[Vector2i(a.id,b.id)] = sim.day()
	elif not shared(a,b).is_empty() and a.tv("sociability") < 0.55 and lock_for(b,shared(a,b).id).is_empty():
		draft(a,b,d,"job:secret")
	elif not interactive and a.job == "dust" and a.duty_room != "" and not a.chores_done and a.energy < 0.35 and current(b).is_empty() and sim.map.room_avg_dust(a.duty_room) >= 0.08:
		draft(a,b,d,"job:dust")
		draft(a,b,d,"deadline:90")
		draft(a,b,d,"terms:call" if owed(b,a) > 0 else "terms:owe")
	else:
		return false
	c.Requests.speak(c,session,a,b,d)
	if interactive:
		session.private_offer = d
	else:
		negotiate(c,session,a,b,d)
		b.say(session.lines.back().text)
	return true
