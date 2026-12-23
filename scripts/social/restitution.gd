extends RefCounted
## A pause in reporting is specific to one witness and one theft. The
## deadline authorizes a check. It never gives the witness remote sight.
var sim
var cases := {}

func _init(world) -> void:
	sim = world

func carrying(a, inc: Dictionary) -> bool:
	var it = a.carrying
	if it == null or it.id != inc.extra.item_id or it.owner != inc.victim or not sim.crime.keepsake_at(it, sim.item_world.pouch_of(a.id)):
		return false
	var rec: Dictionary = sim.crime.record_for(it)
	return rec.get("id",-1) == inc.extra.get("theft_id",-2) and rec.get("thief",-1) == a.id

func start(inc: Dictionary, w, kind: String) -> void:
	var a = sim.by_id[inc.culprit]
	var until: float = sim.total_minutes + (60 if kind == "return" else 0)
	var r := {"incident":inc.id,"thief":a.id,"owner":inc.victim,"witness":w.id,
		"item":inc.extra.item_id,"kind":kind,"due":until,"state":"waiting","next":until,
		"report":sim.word.reports.get(w.id,[]).has(inc.id),"placed":false}
	cases[Vector2i(inc.id,w.id)] = r
	if kind == "return":
		a.scheme = {}
		if not sim.word._is_player(a) and a.goal_key in ["crime_stash","crime_plant","crime_steal"]:
			a._abort()
			a.goal_key = ""
		a.think_timer = 0
		a.add_memory("I promised %s I’d put the %s back." % [w.short_name(),a.carrying.name],0.8)
	else:
		w.think_timer = 0

func _live(r: Dictionary) -> bool:
	if r.state != "waiting":
		return false
	var inc: Dictionary = sim.word.incident_by_id(r.incident)
	return not inc.is_empty() and not inc.judged and not inc.reported and sim.conversations.information.agreements.get(r.witness,{}).get("incident:%d" % r.incident) == r.thief

func _close(r: Dictionary, state: String) -> void:
	r.state = state
	var w = sim.by_id[r.witness]
	var a = sim.by_id[r.thief]
	var it = sim.crime._item_by_id(r.item)
	if state == "verified":
		w.add_memory("I checked. The %s was back in the chest." % it.name,0.75)
	elif state in ["missing","contradicted","unconfirmed"]:
		sim.conversations.information.break_seal(w,"incident:%d" % r.incident,0)
		if r.report and not w.dead and not w.gone:
			var queue: Array = sim.word.reports.get_or_add(w.id,[])
			if r.incident not in queue:
				queue.append(r.incident)
			w.think_timer = 0
		if state == "contradicted":
			w.add_grudge(a,0.18,"the owner denied giving permission")
			w.add_affection(a,-0.12, "took something and claimed I allowed it")
			sim.conversations.history.remember(w,a,"deceit","the claim of permission for the %s" % it.name)
		elif state == "missing":
			# An empty chest is evidence of absence, not proof of who removed it.
			w.add_memory("I checked the chest. The %s wasn’t there." % it.name,0.75)

func step() -> void:
	for r in cases.values():
		if r.state != "waiting":
			continue
		if not _live(r):
			r.state = "ended"
		elif r.kind == "return" and not r.has("notified") and sim.total_minutes>=r.due:
			r.notified = true
			if sim.word._is_player(sim.by_id[r.witness]):
				sim.mode._toast("Time to check %s’s chest for the %s." % [sim.by_id[r.owner].short_name(),sim.crime._item_by_id(r.item).name])
		elif sim.total_minutes >= r.due + 180:
			_close(r,"unconfirmed")

func summary(p) -> Array:
	var out := []
	for r in cases.values():
		if p.id not in [r.witness,r.thief] or not _live(r) or r.kind != "return":
			continue
		var label := "Check" if p.id == r.witness else ("Returned" if r.placed else "Return")
		out.append("%s %s · %s’s chest · %s" % [label,sim.crime._item_by_id(r.item).name,sim.by_id[r.owner].short_name(),sim.conversations.threads.time_label(r.due)])
	return out

func job(d) -> Dictionary:
	for r in cases.values():
		if r.state != "waiting":
			continue
		if d.id == r.thief and r.kind == "return" and not r.placed and sim.total_minutes < r.due:
			if _live(r) and carrying(d,sim.word.incident_by_id(r.incident)):
				return r
		if d.id == r.witness and sim.total_minutes >= r.next and _live(r):
			if r.kind == "return" or sim.conversations.can_approach(d,sim.by_id.get(r.owner)):
				return r
	return {}

func plan(d) -> Array:
	var r := job(d)
	if r.is_empty():
		return []
	var owner = sim.by_id[r.owner]
	if r.kind == "permission":
		r.next = sim.total_minutes + 10
		return [d._approach_step(owner.tile,owner,"Checking a claim of permission",1),{"call":verify.bind(d,r)}]
	var action := "Returning a keepsake" if d.id == r.thief else "Checking the chest"
	return [{"walk":owner.bed_tile,"text":action},{"act":"look","mins":1.0,"text":action},{"call":at_chest.bind(d,owner,r.item)}]

func verify(w, r: Dictionary) -> Array:
	var c = sim.conversations
	var owner = sim.by_id[r.owner]
	if not _live(r) or r.witness != w.id or r.kind != "permission" or not c.available(w,true) or not c.available(owner) or not c.obligations.nearby(w,owner) or c._distance(w,owner)>2:
		return []
	var thief = sim.by_id[r.thief]
	var item = sim.crime._item_by_id(r.item)
	w.say("Did you let %s take your %s?" % [thief.short_name(),item.name])
	owner.say("No. I gave no such permission.")
	owner.add_memory("%s asked if I’d let %s take my %s." % [w.short_name(),thief.short_name(),item.name],0.8)
	sim.log_event("%s asks %s about the %s. %s denies giving permission." % [sim.link(w),sim.link(owner),item.name,sim.link(owner)],false)
	_close(r,"contradicted")
	return []

func can_check(w, owner) -> bool:
	for r in cases.values():
		if r.witness == w.id and r.owner == owner.id and r.kind == "return" and sim.total_minutes >= r.due and _live(r):
			return true
	return false

func at_chest(d, owner, item_id: int) -> Array:
	if d.dead or d.gone or d.is_down() or d.asleep or d.fight != null or d.tile.distance_to(owner.bed_tile)>1 or not sim.map.in_view(d.tile,owner.bed_tile):
		return []
	var it = d.carrying
	if it != null and it.id == item_id and it.owner == owner.id and (sim.word._is_player(d) or sim.crime.record_for(it).get("thief",-1) == d.id):
		if sim.wardrobe.used(owner) >= sim.wardrobe.CAPACITY:
			if sim.word._is_player(d):
				sim.mode._toast("The chest is full.")
			return []
		if not sim.crime.deposit_return(d, owner, it, "%s puts the %s back in %s’s chest." % [sim.link(d),it.name,sim.link(owner)]):
			return []
		for r in cases.values():
			if r.thief == d.id and r.item == item_id and r.kind == "return" and _live(r):
				r.placed = true
		d.scheme = {}
	if item_id < 0 or not sim.word._is_player(d):
		for r in cases.values():
			if r.witness != d.id or r.owner != owner.id or r.kind != "return" or sim.total_minutes < r.due or not _live(r):
				continue
			var original = sim.crime._item_by_id(r.item)
			if original == null:
				continue
			var physical = sim.item_world.get_item(original.get("item_id",""))
			if physical == null:
				continue
			var found: bool = physical.owner_id == owner.id and sim.crime.keepsake_at(original,sim.item_world.chest_of(owner.id))
			_close(r,"verified" if found else "missing")
			sim.log_event("%s checks %s’s chest. The %s %s." % [sim.link(d),sim.link(owner),original.name,"is there" if found else "is missing"],true)
	return []

# An NPC trying to stop a report may instead offer restitution. This runs
# when they catch up to the witness, never at sighting distance.
func npc_offer(a,w) -> bool:
	if sim.word._is_player(a) or sim.word._is_player(w) or not sim.conversations_enabled or not sim.conversations.obligations.nearby(a,w):
		return false
	if a.fight != null or w.fight != null or sim.word.is_authority(w) or a.carrying == null:
		return false
	var rel = w.rel_to(a.id)
	if a.tv("honesty")+a.tv("kindness") < 0.8 or rel.affection+0.5*w.tv("kindness")-rel.grudge < 0.35:
		return false
	for id in sim.word.reports_about(w,a):
		var inc: Dictionary = sim.word.incident_by_id(id)
		if inc.offence != "theft" or inc.reported or inc.judged or not inc.extra.has("item_id") or cases.has(Vector2i(id,w.id)) or not carrying(a,inc):
			continue
		var name: String = a.carrying.name
		a.say("Give me an hour to put the %s back." % name)
		w.say("An hour. Then I’ll check the chest.")
		start(inc,w,"return")
		sim.conversations.information._seal(w,a,{"key":"incident:%d" % id,"inc":id,"text":inc.detail})
		sim.log_event("%s promises %s to put the %s back within an hour." % [sim.link(a),sim.link(w),name],false)
		return true
	return false

func deadlines(p) -> Array:
	var out := []
	for r in cases.values():
		if r.kind!="return" or not _live(r) or p.id not in [r.witness,r.thief] or (r.placed and p.id==r.thief):
			continue
		var action := "Return" if p.id==r.thief else "Check for"
		out.append({"key":"return:%d:%d" % [r.incident,r.witness],"name":"%s %s" % [action,sim.crime._item_by_id(r.item).name],
			"day":int(r.due/1440.0)+1,"start":fmod(r.due,1440.0),"where":sim.by_id[r.owner].short_name()+"’s chest"})
	return out
