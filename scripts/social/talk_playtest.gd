extends Node
## Explicitly launched sandbox. Normal Seasons never load this script.
func _ready() -> void:
	var sim = preload("res://scenes/main.tscn").instantiate()
	sim.persist = false
	sim.season_seed = 4242
	add_child(sim)
	sim.mode.set_watch(false)
	var p = sim.mode.player
	var others: Array = sim.cast.filter(func(d): return d != p and d.role == "outer" and d.items.any(func(it): return it.location == "chest"))
	var n = others[0]
	var owner = others[1]
	var witness := "witness" in OS.get_cmdline_user_args() or "talk_witness" in OS.get_cmdline_user_args()
	var a = n if witness else p
	var b = p if witness else n
	for d in [a,b]:
		d._abort()
		d.goal_key = ""
		d.tile = owner.bed_tile
		d.sync_pos()
		d.position = d.pos
		d.coins = 3
	b.tile = sim.word._near_tile(a.tile)
	b.pos = sim.map.tile_center(b.tile)
	b.position = b.pos
	b.job = "dust"
	b.duty_room = sim.map.room_at(owner.bed_tile)
	b.chores_done = false
	var chore_tile: Vector2i = sim.map.dustiest_tile(b.duty_room,a.id)
	if chore_tile.x >= 0:
		sim.map.dust[sim.map.idx(chore_tile)] = 0.6
	b.rel_to(a.id).affection = 0.35
	b.rel_to(a.id).grudge = 0.0
	n.traits.greed = 0.45
	n.traits.honesty = 0.75
	sim.camera.position = p.pos
	sim.set_speed(1)
	# Guarantee notice only for this demonstration. Theft and consequences use live rules.
	var fortune = a.fortune
	a.fortune = -1.0
	a.scheme = {"type":"steal","target":owner.id,"stage":"start"}
	sim.crime.do_theft(a,owner)
	a.fortune = fortune
	sim.conversations.encounters.step()
	if not sim.conversations.active.has("encounter"):
		push_error("Failed to start the chest encounter")
	else:
		print("TALK PLAYTEST OPEN · ", "witness" if witness else "thief")
