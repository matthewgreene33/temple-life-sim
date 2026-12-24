extends Node
## Watching a fight in the diorama: the fighters stand in the live temple as the same battle
## sprites your own fights use (battle_fighter_3d.gd), so their strikes, wounds and lost limbs
## show. It only draws; combat.gd still fights the fight. combat_view.gd owns one of these while
## the view is open and the diorama is up.

const Fighter3D = preload("res://scripts/battle/battle_fighter_3d.gd")
const Puppet = preload("res://scripts/battle/battle_puppet.gd")

const TILE := 32.0
const CLEAR_RADIUS := 4.0

var sim
var dv                       # diorama_view.gd
var actors := {}             # sim node (disciple or beast) -> Fighter3D
var spot := Vector3.ZERO     # where the fight is staged
var yaw := 0.0


func open(p_sim, p_dv, at: Vector2) -> void:
	sim = p_sim
	dv = p_dv
	spot = Vector3(at.x / TILE, 0.0, at.y / TILE)
	yaw = dv.view_yaw
	dv.battle_yaw = yaw
	dv.battle_pitch = Fighter3D.PITCH
	dv.battle_hide_radius = CLEAR_RADIUS
	if dv.get("diorama") != null and dv.diorama.has_method("set_clear_area"):
		var back := Vector2(sin(deg_to_rad(yaw)), cos(deg_to_rad(yaw)))
		dv.diorama.set_clear_area(Vector2(spot.x, spot.z), CLEAR_RADIUS, back)


func close() -> void:
	for node in actors.keys():
		_drop(node)
	if dv != null and is_instance_valid(dv):
		dv.battle_focus = null
		if dv.get("diorama") != null and dv.diorama.has_method("set_clear_area"):
			dv.diorama.set_clear_area(null, 0.0)


func actor(node):
	return actors.get(node)


## Brings the stage in line with who is fighting now. allies: disciples on the near-left side;
## enemies: the beast, or the other duellist, on the right.
func sync(allies: Array, enemies: Array) -> void:
	var want := allies + enemies
	for node in actors.keys():
		if not is_instance_valid(node) or not want.has(node):
			_drop(node)
	var big: bool = enemies.any(func(n): return is_instance_valid(n) and n.has_method("take_move_hit"))
	for side in ["ally", "enemy"]:
		var list: Array = allies if side == "ally" else enemies
		for i in list.size():
			var node = list[i]
			if not is_instance_valid(node):
				continue
			var at := spot + _offset(side, i, list.size(), big)
			var a = actors.get(node)
			if a == null:
				a = _make(node, side)
				if a == null:
					continue
				a.position = at
				dv.vp.add_child(a)
				actors[node] = a
				a.set_meta("spot", at)
			elif (a.get_meta("spot") as Vector3).distance_to(at) > 0.05:
				a.set_meta("spot", at)     # someone joined or left: close up the line
				a.move_to(at)
			_dress(node, a)
	for node in actors:
		var foes: Array = enemies if allies.has(node) else allies
		if not foes.is_empty() and actors.has(foes[0]):
			actors[node].face_toward(actors[foes[0]].position)
		if not node.has_method("take_move_hit"):
			dv.battle_actor_ids[node.id] = true   # hides their temple sprite while they are on stage
		else:
			dv.battle_beast = node
	_frame()


## Keeps the camera on everyone on the stage.
func _frame() -> void:
	if actors.is_empty():
		return
	var lo := Vector3(INF, 0, INF)
	var hi := Vector3(-INF, 0, -INF)
	var tall := 1.6
	for a in actors.values():
		var p: Vector3 = a.get_meta("spot")
		lo = lo.min(Vector3(p.x, 0, p.z))
		hi = hi.max(Vector3(p.x, 0, p.z))
		tall = maxf(tall, a.head_height)
	dv.battle_focus = (lo + hi) * 0.5 + Vector3(0, minf(tall * 0.35, 1.4), 0)
	dv.battle_distance = clampf(6.5 + (hi - lo).length() * 0.9 + tall * 1.4, 9.0, 18.0)


## Two short lines facing each other across the spot, the way your own fights are staged.
func _offset(side: String, i: int, n: int, big: bool) -> Vector3:
	var c := float(i % 3) - (mini(n, 3) - 1) * 0.5
	var back := i / 3
	var p: Vector2
	if side == "ally":
		p = Vector2(-1.5, 1.0) + Vector2(-1.1, 0.5) * c + Vector2(-0.7, -0.9) * back
		if big:
			p += Vector2(-0.6, 0.6)
	else:
		p = Vector2(1.5, -1.0) + Vector2(1.1, -0.5) * c + Vector2(0.7, -0.9) * back
		if big:
			p += Vector2(0.8, -1.2)
	return Basis(Vector3.UP, deg_to_rad(yaw)) * Vector3(p.x, 0.0, p.y)


func _make(node, side: String):
	var a := Fighter3D.new()
	if node.has_method("take_move_hit"):
		if a.setup_beast(str(node.art_dir), float(node.scale_f), side, node):
			return a
		# no battle-angle art for this beast: a copy of its flat art, as in your own fights
		var b = sim.combat._get_encounter()._build({"seed": int(node.seed_value)})
		var m = Puppet.StageMap.new()
		b.map = m
		b.tile = Vector2i.ZERO
		b.battle_pose = true
		b.battle_mirror = side == "ally"
		b.facing4 = "left" if side == "enemy" else "right"
		b.face = -1.0 if side == "enemy" else 1.0
		b.show_plate = false
		b.parts = node.parts.duplicate(true)
		a.setup_flat(b, side)
		m.spot = b.position
		return a
	var held: Dictionary = {}
	if sim.get("gear") != null and sim.gear.holds_sword(node):
		var h = sim.gear.hand_of(node)
		if h is Dictionary:
			held = h
	var pu = Puppet.new()
	pu.armed = not held.is_empty()
	pu.setup(node, int(sim.season_seed), 9000 + int(node.id), held)
	if pu.art != null:
		var body: String = str(pu.art.look.get("body", ""))
		var layers: Array = []
		for l in pu.art.layers:
			layers.append({"name": str(l["part"]["name"]), "palette": str(l["palette"])})
		if Fighter3D.has_battle_art(body) and a.setup_disciple(body, layers, side, pu.armed, held.get("spec", {})):
			pu.free()
			return a
	pu.facing = Vector2i(1, 0) if side == "ally" else Vector2i(-1, 0)
	a.setup_flat(pu, side)
	return a


## What has happened to them since they stepped on: lost limbs, and whether they are still up.
func _dress(node, a) -> void:
	if node.has_method("take_move_hit"):
		return
	var missing: Array = []
	var lost = node.get("lost")
	if lost is Dictionary:
		for k in lost:
			if Fighter3D.STUMPS.has(k):
				missing.append(k)
	a.missing = missing
	var want := "down" if node.is_down() else ""
	if a.out != want:
		a.set_out(want)


func _drop(node) -> void:
	var a = actors.get(node)
	if a != null and is_instance_valid(a):
		a.queue_free()
	actors.erase(node)
	if dv == null or not is_instance_valid(dv) or not is_instance_valid(node):
		return
	if node.has_method("take_move_hit"):
		dv.battle_beast = null
	else:
		dv.battle_actor_ids.erase(node.id)
