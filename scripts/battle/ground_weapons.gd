extends RefCounted
## A claim records a tile and UID, never a second inventory or a reservation.
const R = preload("res://scripts/battle/atb_rules.gd")
const DIRS = [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]
const REACH = [Vector2i.ZERO, Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]


static func kick_direction(b, f, tile: Vector2i) -> Vector2i:
	if f.who.tile != tile:
		return tile - f.who.tile
	# When standing on the weapon, send it away from the closest rival.
	var rival := tile
	var distance := INF
	for e in b.foes(f):
		if e.gear == null:
			continue
		var dd: float = tile.distance_squared_to(e.who.tile)
		if dd < distance:
			distance = dd
			rival = e.who.tile
	var best := Vector2i.ZERO
	var score := -1.0
	for direction in DIRS:
		var dest: Vector2i = f.gear.kick_landing(tile, direction)
		if dest != tile and dest.distance_squared_to(rival) > score:
			best = direction
			score = dest.distance_squared_to(rival)
	return best


static func offers(b, f, target := {}, defending := false) -> Array:
	var out := []
	if f.gear == null or not f.alive() or f.team != null:
		return out
	var g = f.gear
	var d = f.who
	for step in REACH:
		var tile: Vector2i = d.tile + step
		if not target.is_empty() and target.tile != tile:
			continue
		for item in g.ground_at(tile):
			if not target.is_empty() and item.uid != target.uid:
				continue
			if item.kind != "sword" and not R.TOOLS.has(item.kind):
				continue
			if g.reachable_item(d, tile, item.uid) == null:
				continue
			var hands := R.working_arms(f) - int(g.offhand_of(d) != null)
			var title := "%s #%d %s" % [item.name, item.uid, tile]
			var ref := {"uid": item.uid, "tile": tile, "item": item.name, "weapon": item.kind}
			if g.hand_of(d) == null and hands >= (2 if g.two_handed(item) else 1):
				out.append(option(ref, f, "grab", "Grab " + title, b.T.recoverCost))
			if R.crippled_legs(f) < R.leg_count(f):
				var dir := kick_direction(b, f, tile)
				var dest: Vector2i = g.kick_landing(tile, dir)
				if dest != tile:
					var kick := option(ref, f, "kick", "Kick %s to %s" % [title, dest], b.T.kickCost)
					kick.direction = dir
					kick.dest = dest
					out.append(kick)
			if defending and R.working_arms(f) > 0:
				out.append(option(ref, f, "deny", "Block their reach", b.T.contestCost))
	return out


static func option(ref: Dictionary, f, action: String, label: String, cost: float) -> Dictionary:
	var price := maxf(1.0, cost)
	return ref.merged({"type": action, "label": label, "cost": price, "ok": f.atb >= price})


static func valid(b, f, claim: Dictionary, defending := false) -> bool:
	if not claim.has("tile") or not claim.has("uid"):
		return false
	for o in offers(b, f, claim, defending):
		if o.type == claim.type and o.cost == claim.get("cost") and o.get("dest") == claim.get("dest") and o.get("direction") == claim.get("direction"):
			return true
	return false


static func begin(b, f, c: Dictionary) -> void:
	if not valid(b, f, c) or f.atb < c.cost or b.pending != null:
		return
	f.atb -= c.cost
	var a := {"kind": "claim", "att": f, "claim": c.duplicate(), "def": null}
	# One response window. Prefer the player, then the quickest eligible rival.
	var rivals: Array = b.foes(f)
	rivals.sort_custom(func(x, y): return x.control == "player" if x.control != y.control else x.atb > y.atb)
	for e in rivals:
		var opts := offers(b, e, c, true)
		if not opts.any(func(o): return o.ok):
			continue
		a.def = e
		a.options = opts
		opts.append({"type": "pass", "label": "Let it happen", "cost": 0, "ok": true})
		if e.control == "player":
			b.pending = a
		else:
			resolve(b, a, ai_response(a))
		return
	resolve(b, a, {"type": "pass"})


static func ai_response(a: Dictionary) -> Dictionary:
	for kind in ["grab", "kick", "deny"]:
		for o in a.options:
			if o.type == kind and o.ok and (kind != "kick" or a.claim.type == "grab"):
				return o
	return {"type": "pass"}


static func resolve(b, a: Dictionary, answer: Dictionary) -> void:
	var f = a.att
	var c: Dictionary = a.claim
	if not valid(b, f, c):
		b.say("%s can no longer reach that weapon." % f.name, "move")
		return
	if answer.type != "pass" and a.def != null:
		var rival = a.def
		for o in a.options:
			if o.type != answer.type or not o.ok or rival.atb < o.cost or not valid(b, rival, o, true):
				continue
			rival.atb -= o.cost
			var chance := clampf(0.5 + 0.35 * (rival.stats.footwork - f.stats.footwork), 0.15, 0.85)
			if b.rng.randf() < chance:
				if o.type == "deny":
					b.say("%s blocks %s's reach. The %s stays at %s." % [rival.name, f.name, c.item, c.tile], "move")
					return
				f = rival
				c = o
			else:
				b.say("%s is too slow to stop %s." % [rival.name, f.name], "move")
			break
	if c.type == "grab" and f.gear.grab_weapon(f.who, c.tile, c.uid):
		R.refresh_weapon(f)
		b.say("%s grabs the %s from %s." % [f.name, c.item, c.tile], "move", {"uid": c.uid})
	elif c.type == "kick" and f.gear.kick_weapon(f.who, c.tile, c.uid, c.direction):
		b.say("%s kicks the %s from %s to %s." % [f.name, c.item, c.tile, c.dest], "move", {"uid": c.uid})


static func ai_turn(b, f) -> Dictionary:
	if f.gear == null or b.mode == "spar" or b.terms_block("sword"):
		return {}
	var choices := offers(b, f)
	for o in choices:
		if o.ok and o.type == "grab" and o.weapon == "sword":
			return o
	for o in choices:
		if o.ok and o.type == "kick" and R.has_sword(f) and b.foes(f).any(func(e): return e.gear != null and not R.has_sword(e) and e.gear.reachable_item(e.who, o.tile, o.uid) != null):
			return o
	return {}


## The viewed battle pauses world time. Only people already beside a dropped
## weapon can intervene. In background battles, walkers can arrive each minute.
static func bystanders(b) -> void:
	var participants := []
	var g = null
	for f in b.fighters:
		if f.gear != null:
			g = f.gear
			participants.append(f.who)
	if g == null or g.ground.is_empty():
		return
	for d in g.sim.cast:
		if d in participants or d.fight != null or d.activity == "fight_beast" or d.gone or d.dead or d.is_down() or d.asleep or d.is_dragging():
			continue
		if d == g.sim.mode.player and not g.sim.mode.watch:
			continue
		if g.hand_of(d) != null or g.offhand_of(d) != null or not participants.any(func(p): return p.tile.distance_squared_to(d.tile) <= 16):
			continue
		for step in REACH:
			var tile: Vector2i = d.tile + step
			for it in g.ground_at(tile):
				if it.kind != "sword" or not it.get("battle_drop", false):
					continue
				if g.grab_weapon(d, tile, it.uid):
					var line := "%s picks up the %s at %s." % [d.short_name(), it.name, tile]
					b.say(line, "move", {"uid": it.uid})
					g.sim.log_event(line, true)
					break
			if g.hand_of(d) != null:
				break
