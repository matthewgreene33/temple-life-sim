extends RefCounted
## What a fight played in the battle view did to the Season, as plain data. The view writes its
## result back through apply(), and the same record goes in the journal, so loading a save puts
## the same result in place without the view (a replay has nobody to play the fight).

const R = preload("res://scripts/battle/atb_rules.gd")
const Arena = preload("res://scripts/kungfu/arena.gd")
const Story = preload("res://scripts/kungfu/story.gd")


## What the fight has done to people, beasts and the temple since this was last asked. The view
## takes one every Season minute that passes during the fight, and one at the end.
static func sync(sim, battle) -> Dictionary:
	var rec := {"people": [], "beasts": [], "arena": []}
	for f in battle.fighters:
		if f.kind == "beast":
			var parts: Array = []
			for p in f.parts:
				if p.has("src"):
					parts.append({"key": p.key, "src": true, "crippled": bool(p.crippled), "severed": bool(p.severed),
						"hp": float(p.hp), "max": float(p.max), "severed_by": int(p.get("severed_by", -1))})
			rec.beasts.append({"parts": parts, "hp": clampf(f.hp / maxf(1.0, f.max_hp), 0.0, 1.0), "out": str(f.out)})
		elif f.who != null and is_instance_valid(f.who):
			var d = f.who
			var severed: Array = []
			var hurt: Array = []
			for p in f.parts:
				if not p.kind in ["arm", "leg"] or p.get("carried", false):
					continue
				if p.severed and not p.get("lost_told", false):
					p.lost_told = true
					severed.append(p.key)
				elif p.crippled and not p.severed and not p.get("hurt_told", false):
					p.hurt_told = true
					hurt.append(p.key)
			var row := {"id": int(d.id), "ally": f.side == "ally", "dealt": float(f.dealt), "out": str(f.out),
				"hp": float(f.hp) / maxf(1.0, float(f.max_hp)), "blunt": f.blunt / f.injury if f.injury > 0.0 else 0.0,
				"severed": severed, "hurt": hurt}
			# The Why Scroll's "why?" on an injury names who it was against.
			var foes: Array = battle.fighters.filter(func(o): return o.side != f.side).map(func(o): return o.name)
			row.cause = "hurt in a fight with %s" % ", ".join(PackedStringArray(foes.slice(0, 3)))
			rec.people.append(row)
			if not (d.dead or d.gone or d.is_down()) and _loss(d, row) > 0.0:
				f.blunt = 0.0
				f.injury = 0.0
	if battle.flow != null:
		rec.arena = battle.flow.arena.history.duplicate(true)
		battle.flow.arena.history.clear()
	return _as_saved(rec)


## The save file is JSON, which keeps numbers a little less exactly than memory does. The live
## fight applies the same rounded numbers that a loaded save will read, or the two come apart.
static func _as_saved(rec: Dictionary) -> Dictionary:
	return JSON.parse_string(JSON.stringify(rec))


## The finished fight: the last of its damage, who won, and the moments worth telling (taken,
## so they are told only once).
static func take(sim, battle, real: Dictionary) -> Dictionary:
	var rec := sync(sim, battle)
	rec.kind = str(real.get("mode", "hunt"))
	rec.winner = str(battle.result.get("winner", "none"))
	rec.engaged = []
	for d in real.get("engaged", []):
		if is_instance_valid(d):
			rec.engaged.append(int(d.id))
	rec.story = {} if battle.flow == null else _story_of(battle)
	return _as_saved(rec)


static func _story_of(battle) -> Dictionary:
	var flow = battle.flow
	var moments: Array = flow.moments.map(func(m): return {"weight": float(m.weight), "text": str(m.text), "actors": Array(m.actors)})
	flow.moments.clear()
	var fighters: Array = []
	for f in battle.fighters:
		if f.gear == null or not is_instance_valid(f.who):
			continue
		var t = f.last_tech
		fighters.append({"id": int(f.id), "who": int(f.who.id), "side": str(f.side), "dirty": int(f.dirty),
			"school": str(f.school), "style_name": str(f.style_name),
			"last_tech": {} if t == null else {"name": str(t.name), "copied": t.get("copied") == true, "by": int(t.get("by") if t.get("by") != null else -1),
				"school": str(t.get("school") if t.get("school") != null else "-")}})
	return {"mode": str(battle.mode), "moments": moments, "fighters": fighters,
		"watchers": flow.watchers.filter(func(w): return is_instance_valid(w)).map(func(w): return int(w.id))}


## Health still to be taken from a disciple to match how their fighter came out.
static func _loss(d, row: Dictionary) -> float:
	if str(row.out) in ["dead", "down"]:
		return d.health() + (0.3 if str(row.out) == "dead" else 0.05)
	return maxf(0.0, d.health() - float(row.hp))


## Writes a sync() record's wounds into the disciples.
static func apply_people(sim, rec: Dictionary, spar: bool) -> void:
	for p in rec.people:
		var d = sim.by_id.get(int(p.id))
		if d == null or d.dead or d.gone or d.is_down():
			continue
		for part in p.severed:
			d.lose_limb(str(part), str(p.get("cause", "hurt in a fight")))
		for part in p.hurt:
			d.hurt_limb(str(part), 0.35, str(p.get("cause", "hurt in a fight")))
		var extra: float = _loss(d, p)
		if extra > 0.0:
			var bruise: float = extra if spar else extra * float(p.blunt)
			if bruise > 0.0:
				d.take_hit("bruise", bruise / 0.6)
			if extra > bruise:
				d.take_hit("cut", extra - bruise)


## Replays a Season minute that passed during the fight: what the live view did before it.
static func apply_tick(sim, rec: Dictionary, spar: bool) -> void:
	apply_arena(sim, rec.get("arena", []))
	apply_people(sim, rec, spar)
	var c = sim.get("combat")
	var rb = c.beast if c != null else null
	if rb != null and is_instance_valid(rb) and not rec.beasts.is_empty():
		for b in rec.beasts:
			_write_parts(b, rb)
		c._get_encounter().process_severed(rb)


static func _write_parts(b: Dictionary, rb) -> void:
	var parts: Array = b.parts.duplicate(true)
	for part in parts:
		part.severed_by = int(part.severed_by)
	R.write_beast_parts({"parts": parts}, rb, true)


## Writes the result into the Season. `replay` also redoes what the live view did to the temple.
static func apply(sim, rec: Dictionary, replay := false) -> void:
	if replay:
		apply_arena(sim, rec.get("arena", []))
	apply_people(sim, rec, str(rec.kind) == "spar")
	_tell(sim, rec.get("story", {}))
	for id in rec.engaged:
		var d = sim.by_id.get(int(id))
		if d != null:
			d.leave_fight()
	var c = sim.get("combat")
	if c == null:
		return
	if str(rec.kind) == "hunt":
		_apply_hunt(sim, c, rec)
		return
	var me = sim.mode.player if sim.get("mode") != null and sim.mode != null else null
	for f in c.fights:
		if f.get("viewed", false) and f["kind"] == str(rec.kind) and (f["a"] == me or f["b"] == me):
			c.end_viewed_fight(f, me, str(rec.winner))
			return


static func _apply_hunt(sim, c, rec: Dictionary) -> void:
	var rb = c.beast
	if rb == null or not is_instance_valid(rb):
		return
	c.reset_beast_battle()
	var heroes: Array = []
	var names: Array = []
	for p in rec.people:
		var d = sim.by_id.get(int(p.id))
		if d == null:
			continue
		names.append(d.short_name())
		if p.ally:
			rb.attackers[d.id] = true
			if float(p.dealt) > 0.0:
				rb.wounders[d.id] = float(rb.wounders.get(d.id, 0.0)) + float(p.dealt)
			heroes.append(d)
	for b in rec.beasts:
		var lost: float = maxf(0.0, float(rb.health()) - float(b.hp))
		rb.wounds["cut"] = float(rb.wounds.get("cut", 0.0)) + lost * float(rb.toughness)
		_write_parts(b, rb)
		c._get_encounter().process_severed(rb)
		if str(b.out) == "dead" and c.beast == rb:
			for d in heroes:
				rb.attackers[d.id] = true
			c._slay_beast()
		elif str(b.out) == "fled" and (rb.state == "hunting" or rb.state == "fleeing"):
			rb.break_away()
			sim.log_event("The %s breaks away from the fight and runs for the way out!" % rb.beast_name, true)
	if str(rec.winner) == "enemy":
		sim.log_event("The %s beats back %s." % [rb.beast_name, ", ".join(PackedStringArray(names))], true)


static func apply_arena(sim, ops: Array) -> void:
	if ops.is_empty():
		return
	var a = Arena.new()
	a.sim = sim
	a.map = sim.map
	a.real = true
	for c in ops:
		var op := {"op": str(c.op), "tile": Vector2i(int(c.tile[0]), int(c.tile[1])), "name": str(c.get("name", "")),
			"mat": str(c.get("mat", "")), "force": float(c.get("force", 0.0)), "by": sim.by_id.get(int(c.get("by", -1)))}
		if c.has("at"):
			op.at = Vector2i(int(c.at[0]), int(c.at[1]))
		a.changes.append(op)
	a.settle()


## The fight's stories, told from the plain record (story.gd reads only these fields).
static func _tell(sim, story: Dictionary) -> void:
	if story.is_empty():
		return
	var people: Array = []
	for f in story.fighters:
		var who = sim.by_id.get(int(f.who))
		if who == null:
			continue
		var tech = f.last_tech
		if tech.is_empty():
			tech = null
		else:
			tech = tech.duplicate()
			tech.by = int(tech.by)
		people.append({"id": int(f.id), "who": who, "gear": true, "side": str(f.side), "dirty": int(f.dirty),
			"school": str(f.school), "style_name": str(f.style_name), "last_tech": tech})
	var moments: Array = story.moments.map(func(m): return {"weight": float(m.weight), "text": str(m.text), "actors": m.actors.map(func(i): return int(i))})
	var watchers: Array = story.watchers.map(func(i): return sim.by_id.get(int(i))).filter(func(w): return w != null)
	Story.tell(sim, {"flow": {"moments": moments, "watchers": watchers}, "fighters": people, "mode": str(story.mode)})
