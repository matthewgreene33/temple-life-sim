extends RefCounted
## Only real chest thefts register a chance to interrupt. The Word incident
## remains the authority for who witnessed it and who still has a report.
var sim
var pending := {}
var settled := {}
const WINDOW := 15.0

func _init(world) -> void:
	sim = world

func register(w, thief, item: Dictionary) -> void:
	if sim.mode.watch or not sim.social_threads_enabled or not sim.conversations_enabled:
		return
	if sim.mode.player not in [w,thief] or sim.word.is_authority(w):
		return
	for i in range(sim.word.incidents.size()-1,-1,-1):
		var inc: Dictionary = sim.word.incidents[i]
		if inc.culprit == thief.id and inc.offence == "theft" and inc.extra.get("item_id",-1) == item.id and w.id in inc.witnesses:
			var other = w if thief == sim.mode.player else thief
			pending[other.id] = {"id":inc.id,"witness":w.id,"player":sim.mode.player.id,"started":false}
			w.beliefs["theft:%d" % item.id]["incident"] = inc.id
			return

func _live(event: Dictionary) -> bool:
	var inc: Dictionary = sim.word.incident_by_id(event.id)
	return not inc.is_empty() and not inc.judged and not inc.reported and event.player == sim.mode.player.id \
		and not sim.mode.watch and sim.total_minutes <= inc.t + WINDOW and event.witness in inc.witnesses \
		and not sim.conversations.information.sealed(sim.by_id[event.witness],"incident:%d" % inc.id) \
		and not settled.has(Vector2i(inc.id,event.witness))

func has_event(other) -> bool:
	return other != null and pending.has(other.id) and _live(pending[other.id])

func approach(other) -> Array:
	if not has_event(other) or pending[other.id].started:
		return []
	var p = sim.mode.player
	if not sim.map.in_view(other.tile,p.tile):
		return []
	pending[other.id].started = true
	return [other._approach_step(p.tile,p,"Catching up about the theft",1),
		{"call":_arrived.bind(other)}]

func _arrived(other) -> Array:
	open(other,true)
	return []

func step() -> void:
	for id in pending.keys():
		var other = sim.by_id.get(id)
		if other == null or not _live(pending[id]):
			pending.erase(id)
		elif not pending[id].started and sim.conversations._distance(sim.mode.player,other) <= 2:
			if open(other,true):
				return

func open(other,incoming: bool) -> bool:
	var c = sim.conversations
	var p = sim.mode.player
	if not has_event(other) or not c.active.is_empty() or not sim.mode.can_open_conversation(not incoming):
		return false
	if not c.available(p) or not c.obligations.nearby(p,other) or c._distance(p,other)>2:
		return false
	if other.fight != null or other.rescuer != null or other.rescue_patient != null or other.activity not in ["","look","sit","read","wander","train","report","chat","steal","conversation"]:
		return false
	var e: Dictionary = pending[other.id]
	var inc: Dictionary = sim.word.incident_by_id(e.id)
	var thief = sim.by_id[inc.culprit]
	var w = sim.by_id[e.witness]
	var item = sim.crime._item_by_id(inc.extra.item_id)
	if item == null:
		return false
	var s: Dictionary = c._session(other,p) if incoming else c._session(p,other)
	s.encounter = {"id":inc.id,"witness":w.id,"item":item.name,"owner":sim.by_id[inc.victim].short_name(),"asked":false}
	c.active = s
	e.started = true
	sim.mode._pending = {}
	sim.mode._walk_path.clear()
	if sim.ui != null and sim.ui.inventory != null:
		sim.ui.inventory.hide()
	if incoming:
		var words := "I saw you taking %s’s %s. What are you doing?" % [s.encounter.owner,item.name]
		if w == p:
			var offer := "favor" if thief.coins < 1 or thief.tv("greed") > 0.6 else "coin"
			if offer == "favor" and c.obligations.owed(thief,w) > 0:
				offer = "coin" if thief.coins > 0 else "plead"
			s.encounter.offer = offer
			words = "You saw me take the %s. " % item.name
			words += {"favor":"Keep quiet and I’ll owe you a favor.","coin":"One coin if you keep this between us.","plead":"Please give me a second chance."}[offer]
		c._line(s,other,words)
	sim.mode.show_conversation()
	return true

func _can_return(thief,inc: Dictionary) -> bool:
	var owner = sim.by_id.get(inc.victim)
	var it = thief.carrying
	if owner == null or it == null or it.id != inc.extra.item_id or it.owner != owner.id:
		return false
	var rec: Dictionary = sim.crime.record_for(it)
	return not rec.is_empty() and rec.thief == thief.id and rec.id == inc.extra.get("theft_id",-1) \
		and thief.tile.distance_to(owner.bed_tile) <= 1 and sim.map.in_view(thief.tile,owner.bed_tile)

func _options(s: Dictionary) -> Dictionary:
	var e: Dictionary = s.encounter
	var inc: Dictionary = sim.word.incident_by_id(e.id)
	var a = sim.by_id[inc.culprit]
	var b = sim.by_id[e.witness]
	var rows := {}
	if not has_event(sim.conversations.partner()):
		return rows
	if sim.mode.player == a:
		if not e.asked:
			rows.probe = ["Ask what they saw","What exactly did you see me do?"]
		rows.admit = ["Admit the theft","I took the %s. I’m sorry." % e.item]
		rows.plead = ["Plead for discretion","Please don’t tell the Elders about the %s. Give me a chance." % e.item]
		if b.rel_to(a.id).affection >= 0.3:
			rows.friend = ["Appeal to your friendship","We’re friends. Can you keep this between us?"]
		if b.id != inc.victim:
			rows.permission = ["[LIE] Claim permission","%s told me I could take the %s." % [e.owner,e.item]]
		rows.deny = ["[LIE] Deny taking it","I didn’t take the %s." % e.item]
		rows.threat = ["Threaten the witness","Tell anyone about this and you’ll regret it."]
		for r in sim.conversations.information.evidence(a):
			if r.direct and r.about == b.id and not sim.word.incident_by_id(r.inc).get("reported",true) and not sim.conversations.information.sealed(a,r.key):
				rows["leverage:" + r.key] = ["Demand mutual silence · " + r.text,"I saw this too. %s Keep quiet about the %s and I’ll keep quiet about that." % [r.text,e.item]]
	else:
		if not e.asked:
			rows.probe = ["Ask where the item is","Where’s the %s now?" % e.item]
		rows.report = ["Refuse and keep your report","I’m taking this to an Elder."]
		rows.spare = ["Give them a second chance","I won’t report this. Don’t make me regret it."]
	if _can_return(a,inc):
		rows.restore = ["Put it back now" if a == sim.mode.player else "Insist they return it now",
			"I’m putting the %s back. Please keep this between us." % e.item if a == sim.mode.player else "Put the %s back right now and I’ll keep quiet." % e.item]
	if a.coins >= 1:
		rows.coin = ["Offer a coin" if a == sim.mode.player else ("Accept their coin" if e.get("offer") == "coin" else "Demand one coin"),
			"One coin if you keep quiet about the %s." % e.item if a == sim.mode.player else "One coin and I won’t report the theft."]
	if sim.conversations.obligations.owed(a,b) == 0:
		rows.favor = ["Promise a favor" if a == sim.mode.player else ("Accept their favor" if e.get("offer") == "favor" else "Ask for a favor instead"),
			"Keep this quiet and I’ll owe you a favor." if a == sim.mode.player else "You’ll owe me a favor for keeping quiet."]
	return rows

func choices(s: Dictionary) -> Array:
	var rows := _options(s)
	var out := []
	for key in rows:
		out.append(["case:" + key,rows[key][0]])
	return out

func words(s: Dictionary,key: String) -> String:
	return _options(s).get(key,["",""])[1]

func resolve(c,s: Dictionary,key: String) -> bool:
	var line := words(s,key)
	if line == "":
		return false
	var e: Dictionary = s.encounter
	var inc: Dictionary = sim.word.incident_by_id(e.id)
	var a = sim.by_id[inc.culprit]
	var b = sim.by_id[e.witness]
	var p = sim.mode.player
	var npc = c.partner()
	var rel: Dictionary = b.rel_to(a.id)
	var trust: float = rel.affection + 0.35 * rel.respect - rel.grudge
	var resistance: float = 0.5 * b.tv("honesty") + 0.25 * b.tv("piety") + (0.35 if b.id == inc.victim else 0.0)
	var delivery: Dictionary = s.get("_delivery",{})
	trust += [0.03,0.07,-0.08][delivery.get("tone",0)] - (0.18 if delivery.get("volume",1) == 2 else 0.0)
	c._line(s,p,line)
	if key in ["deny","permission"]:
		s.lines.back().marker = "[LIE] "
	if key == "probe":
		e.asked = true
		var answer := "I saw you take the %s from %s’s chest." % [e.item,e.owner]
		if p == b:
			answer = "I still have it." if a.carrying != null and a.carrying.id == inc.extra.item_id else "I’m not carrying it anymore."
		c._line(s,npc,answer)
		return true
	var quiet := false
	var reply := ""
	match key:
		"admit":
			reply = c.threads.repair(a,b,0.07,"I appreciate the honesty. I haven’t promised silence.")
		"plead","friend":
			quiet = trust + b.tv("kindness") * 0.35 + (0.20 if key == "friend" else 0.0) >= resistance
		"permission":
			quiet = trust > resistance + 0.15
			if not quiet:
				b.add_grudge(a,0.06,"claimed permission after a theft")
				reply = "I saw what you took. I don’t believe you."
		"deny":
			b.add_grudge(a,0.08,"denied a theft I saw")
			reply = "I watched you take it. Don’t lie to me."
		"restore":
			# Move the original object, even if the witness still refuses silence.
			var item = a.carrying
			sim.crime._return_item(item,sim.by_id[inc.victim],"%s puts back the %s." % [sim.link(a),e.item])
			a.scheme = {}
			quiet = p == b or trust + 0.55 >= resistance
			reply = "It’s back. I’ll hold you to your word." if p == b else ("It’s back where it belongs. I’ll keep quiet." if quiet else "You put it back, but I’m still telling an Elder.")
		"coin","favor":
			if p == b:
				quiet = e.get("offer") == key or a.tv("courage") < 0.6
				reply = "Agreed. Keep this between us." if quiet else "No. I won’t agree to that."
				if e.get("offer") != key:
					sim.word.witness(a,b,"blackmail","demand payment for silence",a)
			else:
				quiet = (b.tv("greed") if key == "coin" else trust + 0.25) >= resistance and rel.grudge < 0.3
				if not quiet:
					sim.word.witness(b,a,"bribery","offer payment for silence",b)
					reply = "No. Now I can tell them about the bribe too."
			if quiet:
				if key == "coin":
					a.coins -= 1
					b.coins += 1
				else:
					c.obligations.credit(a,b)
		"spare":
			quiet = true
			a.add_affection(b,0.08)
			reply = "Thank you for giving me another chance."
		"report":
			reply = "Then I’ll have to answer for it."
		_:
			var leverage := key.begins_with("leverage:")
			quiet = b.tv("courage") + b.tv("pride") * 0.3 < (0.95 if leverage else 0.35 + a.fighting * 0.4)
			b.add_grudge(a,0.3,"threatened into silence")
			b.add_affection(a,-0.15)
			if leverage and quiet:
				for r in c.information.evidence(a):
					if key == "leverage:" + r.key:
						c.information._seal(a,b,r)
			if not quiet:
				sim.word.witness(b,a,"blackmail" if leverage else "intimidation","threaten a witness",b)
	if quiet:
		c.information._seal(b,a,{"key":"incident:%d" % inc.id,"inc":inc.id,"text":inc.detail})
	if reply == "":
		reply = "All right. I won’t tell anyone." if quiet else "No. I’m not promising you anything."
	c._line(s,npc,reply)
	settled[Vector2i(inc.id,b.id)] = key
	pending.erase(npc.id)
	s.erase("encounter")
	c._end_exchange(s)
	return true
