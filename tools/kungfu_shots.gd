extends SceneTree
## Screenshots of contextual kung fu (docs/kungfu.md) in the live temple: the technique menu, an
## answer being chosen, and moments from the fight.
##   xvfb-run -a -s "-screen 0 1600x900x24" godot --rendering-driver opengl3 --path . --resolution 1600x900 -s res://tools/kungfu_shots.gd -- /tmp/shots duel,hunt5 12

const H := preload("res://tests/lib/sim_harness.gd")

var out := "/tmp"
var which: Array = ["duel", "hunt5"]
var clips := 10


func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	if a.size() > 0:
		out = a[0]
	if a.size() > 1:
		which = Array(a[1].split(","))
	if a.size() > 2:
		clips = int(a[2])
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png(out.path_join(name + ".png"))
	print("shot ", name)


func _run() -> void:
	var sim = H.start(self, 4242)
	H.advance(sim, 420)
	await _frames(30)
	var bs = sim.battle_sim
	await bs.open()
	if "things" in which:
		await _things(bs)
		quit()
		return
	if "build" in which:
		await _builder(bs)
		quit()
		return
	for w in which:
		bs._preset(w)
		for s in bs.setup.allies + bs.setup.enemies:
			if s.kind == "disciple":
				s.realm = 2
				s.stats = {"breathing": 0.6, "body": 0.6, "fighting": 0.5, "striking": 0.55, "footwork": 0.7, "stance": 0.5}
		bs.start_fight()
		await _frames(70)
		await _shot("%s_0_start" % w)
		var seen := {}
		var n := 0
		var last := 0
		for i in 2600:
			await process_frame
			if bs.battle == null:
				break
			if not bs.need.is_empty():
				var k: String = bs.need.need
				if k == "done":
					break
				if not seen.has(k):
					seen[k] = true
					await _frames(25)
					await _shot("%s_1_%s" % [w, k])
					bs._decide.get_parent().scroll_vertical = 9999
					await _frames(4)
					await _shot("%s_1_%s_more" % [w, k])
				bs._auto_answer()
			while last < bs._ev_seen and last < bs.battle.events.size():
				var e: Dictionary = bs.battle.events[last]
				last += 1
				if n < clips and e.kind in ["trick", "answer", "splash", "slam", "topple", "exploit", "attack"] and int(seen.get(e.kind, 0)) < 3:
					seen[e.kind] = int(seen.get(e.kind, 0)) + 1
					await _frames(7)
					await _shot("%s_2_%02d_%s" % [w, n, e.kind])
					n += 1
			if n >= clips and seen.has("turn") and seen.has("react"):
				break
		bs._show_setup()
		await _frames(10)
	bs.close()
	quit()


## Build a response with every row showing, and a feint that is seen through.
func _builder(bs) -> void:
	bs._preset("duel")
	bs.start_fight()
	await _frames(70)
	for i in 2600:
		await process_frame
		if bs.battle == null or bs.need.get("need", "") == "done":
			break
		if bs.need.is_empty():
			continue
		var a = bs.battle.pending
		if bs.need.need == "react" and a != null and a.get("tech") != null and a.options.any(func(o): return o.type == "kf"):
			a.def.atb = 100.0
			a.options = bs.battle.reactions(a.def, a)
			bs.battle.flow.disguise(a, true)
			a.cue = true
			bs._draw_react(a)
			await _frames(25)
			await _shot("build_0_answers")
			bs._decide.get_parent().scroll_vertical = 9999
			await _frames(4)
			await _shot("build_1_rows")
			a.def.root = 400.0       # a sure answer, for the picture
			bs.battle.choose_reaction({"type": "build", "feet": "aside", "hands": "turn", "voice": "laugh", "read": "feint"})
			bs._resume()
			for n in 5:
				await _frames(8)
				await _shot("build_2_%d" % n)
			break
		bs._auto_answer()


## The scene itself taking part: a thing kicked across the yard frame by frame, the pieces left
## behind, somebody in the pond, and a fighter who has lost a leg.
func _things(bs) -> void:
	bs._preset("duel")
	bs.start_fight()
	await _frames(70)
	bs.set_process(true)
	var b = bs.battle
	var arena = b.flow.arena
	var me = b.fighters[0]
	var foe = b.fighters[1]
	var t = arena.loose_near(me.pos, 7.0)
	print("nearest loose thing: ", t, " ", arena.object_at(t) if t != null else "none", " fighters at ", me.pos, foe.pos)
	if t != null:
		me.pos = arena.beside(me.pos, t)
		var mid := Vector2(t) + Vector2(0.5, 0.5)
		foe.pos = arena.land(mid + (mid - me.pos).normalized() * 2.4)
		me.moved = true
		foe.moved = true
		bs._walk(b.flow.take_moves())
		await _frames(60)
		await _shot("things_0_before")
		b.flow._send(t, me, foe)
		bs._show_flow(b.events[-1])
		print(b.events[-1])
		for i in 5:
			await _frames(1)
			await _shot("things_1_%d" % i)
		await _frames(50)
		await _shot("things_2_after")
	var pond = arena.nearest(foe.pos, "water", 9.0)
	if pond != null:
		foe.pos = arena.land(arena.beside(foe.pos, pond))
		b.flow.knock(foe, Vector2(pond) + Vector2(0.5, 0.5) - foe.pos, 3.0, me)
		foe.moved = true
		bs._walk(b.flow.take_moves())
		await _frames(60)
		await _shot("things_3_pond")
	for p in foe.parts:
		if p.key in ["leg_l", "arm_r"]:
			p.severed = true
			p.crippled = true
	foe.pos = arena.land(me.pos + Vector2(1.6, 0))
	foe.moved = true
	bs._walk(b.flow.take_moves())
	await _frames(60)
	await _shot("things_4_limbs")
