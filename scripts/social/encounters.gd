extends RefCounted
## Only real chest thefts register a chance to interrupt. The Word incident
## remains the authority for who witnessed it and who still has a report.
var sim
var pending := {}
var settled := {}
var inspections := {} # incident/witness -> a historical, directly observed custody fact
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
	s.encounter = inc.id
	c.active = s
	e.started = true
	sim.mode._pending = {}
	sim.mode._walk_path.clear()
	if sim.ui != null and sim.ui.inventory != null:
		sim.ui.inventory.hide()
	if incoming:
		c.say(other,p,c.openers.theft(other,p,inc,w),s)
	sim.mode.show_conversation()
	return true

func finish_chore(witness, thief, task: Dictionary) -> void:
	if task.state in ["kept", "released"]:
		witness.add_memory("The work was done. I’ll keep my side of the bargain.", 0.7)
		return
	var inc: Dictionary = sim.word.incident_by_id(task.silence_incident)
	if inc.is_empty() or sim.conversations.information.agreements.get(witness.id, {}).get("incident:%d" % inc.id) != thief.id:
		return
	sim.conversations.information.break_seal(witness, "incident:%d" % inc.id, 0)
	if task.had_report and not inc.reported and not inc.judged and not witness.dead and not witness.gone:
		var queue: Array = sim.word.reports.get_or_add(witness.id, [])
		if not queue.has(inc.id):
			queue.append(inc.id)
		witness.think_timer = 0.0


## The witness looked at the stolen thing with their own eyes: evidence the Hall can use.
func inspect(inc: Dictionary, holder, witness) -> void:
	var physical = sim.item_world.get_item(holder.carrying.item_id)
	if physical == null or inspections.has(Vector2i(inc.id,witness.id)):
		return
	inspections[Vector2i(inc.id,witness.id)] = {"incident": inc.id, "theft": inc.extra.get("theft_id",-1), "observer": witness.id,
		"holder": holder.id, "item_id": physical.id, "mark": physical.mark, "minute": sim.total_minutes, "tile": holder.tile}
	witness.add_memory("I saw the %s that %s was carrying. The mark is %s." % [holder.carrying.name,holder.short_name(),physical.mark],0.65)
	sim.log_event("%s examines the marked %s in %s's possession." % [sim.link(witness),holder.carrying.name,sim.link(holder)],true)
