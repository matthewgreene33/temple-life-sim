## The cinematic combat view (scripts/combat_view/), shared attack animations, beast attacks, hit fx.
extends "res://tests/lib/test_case.gd"

const H := preload("res://tests/lib/sim_harness.gd")
const CombatView := preload("res://scripts/combat_view/combat_view.gd")
const HitFX := preload("res://scripts/combat_view/hit_fx.gd")
const Commentary := preload("res://scripts/combat_view/commentary.gd")
const Sprite2DArt := preload("res://scripts/render/disciple_sprite_2d.gd")
const Beast := preload("res://scripts/beast.gd")
const D := preload("res://scripts/beast_data.gd")


func _two_fighters(sim) -> Array:
	var out: Array = []
	for d in sim.cast:
		if d.fight == null and not d.is_down() and (sim.mode == null or d != sim.mode.player):
			out.append(d)
		if out.size() == 2:
			break
	return out


func _duel(sim) -> Dictionary:
	var p := _two_fighters(sim)
	var ev := {"id": "testduel", "kind": "duel", "a": p[0].id, "b": p[1].id, "name": "Test duel", "start": 0, "end": 0, "room": "courtyard"}
	sim.combat.start_fight("duel", p[0], p[1], ev)
	return sim.combat.fights[sim.combat.fights.size() - 1]


func test_every_blow_is_reported() -> void:
	var sim := H.start(tree, 4242)
	var got: Array = []
	sim.combat.blow.connect(func(info): got.append(info))
	var f := _duel(sim)
	for i in 30:
		if not sim.combat.fights.has(f):
			break
		sim.combat._fight_round(f)
	assert_gte(got.size(), 2, "blows reported")
	for info in got:
		assert_true(info.has("att") and info.has("def") and info.has("move") and info.has("hit"), "blow has its fields")
		if info["hit"]:
			assert_true(info.has("dealt") and info.has("dmg"), "a hit says how hard")
	H.stop(sim)


## Watching must never change what happens: the view has its own rng.
func test_watching_does_not_change_the_fight() -> void:
	var results: Array = []
	for watch in [false, true]:
		var sim := H.start(tree, 5151)
		var f := _duel(sim)
		if watch:
			sim.combat_view._start(f)
			assert_true(sim.combat_view.active, "view opens")
		var a = f["a"]
		var b = f["b"]
		for i in 30:
			if not sim.combat.fights.has(f):
				break
			sim.combat._fight_round(f)
			if watch:
				for k in 20:
					sim.combat_view._process(0.1)
		results.append([a.health(), b.health(), sim.rng.state])
		H.stop(sim)
	assert_eq(results[0], results[1], "same fight, watched or not")


func test_view_tells_the_fight_and_closes() -> void:
	var sim := H.start(tree, 6262)
	var f := _duel(sim)
	var view = sim.combat_view
	view._start(f)
	assert_eq(view.speed_override(8.0), CombatView.SLOW_SPEED, "time slows while watching")
	assert_eq(view.speed_override(0.0), 0.0, "pause still pauses")
	for i in 60:   # one blow a round, so up to MAX_ROUNDS
		if not sim.combat.fights.has(f):
			break
		sim.combat._fight_round(f)
		for k in 25:
			view._process(0.1)
	for k in 40 + int(view.queue.size() * CombatView.BEAT_GAP * 10):
		view._process(0.1)
	assert_gte(view._beats_shown, 1, "beats were shown")
	var text := " ".join(PackedStringArray(view.lines))
	assert_true(text.length() > 10, "commentary was written: " + text)
	assert_false(view.active, "the view closes after the result")
	H.stop(sim)


func test_spar_is_watchable_from_the_menu_but_not_alerted() -> void:
	var sim := H.start(tree, 7373)
	var p := _two_fighters(sim)
	p[1].activity = "train"
	assert_true(sim.combat.start_spar(p[0], p[1]), "spar starts")
	assert_true(sim.combat_view.can_watch(p[0]), "a sparring disciple can be watched")
	sim.combat_view.watch(p[0])
	assert_true(sim.combat_view.active, "watch() opens the view")
	sim.combat_view._stop()
	assert_false(sim.combat_view.active, "Esc leaves")
	H.stop(sim)


func test_hit_fx_exist_for_every_kind() -> void:
	for n in ["bruise", "cut", "burn", "jade", "chill", "internal", "crit", "thunder", "poison", "drain", "parry", "slash"]:
		var d := HitFX.load_fx(n)
		assert_false(d.is_empty(), "fx %s loads" % n)
		if not d.is_empty():
			assert_gte(int(d["meta"]["frames"]), 5, "fx %s has frames" % n)
	var mv := {"name": "x", "dmg": "burn", "element": "fire"}
	assert_has(CombatView.fx_for({"hit": true, "move": mv, "dmg": "burn", "dealt": 0.02}), "burn", "fire hits burn")
	assert_has(CombatView.fx_for({"hit": true, "move": {"dmg": "cut", "blade": true, "signature": true}, "dmg": "cut", "dealt": 0.02}), "crit", "signature flashes")
	assert_has(CombatView.fx_for({"hit": true, "move": {"dmg": "cut"}, "dmg": "cut", "effect": "drain", "dealt": 0.02}), "drain", "drain")
	assert_eq(CombatView.fx_for({"hit": false, "move": mv, "near": false}), [], "a clean miss shows nothing")
	assert_eq(CombatView.fx_for({"hit": false, "move": mv, "near": true}), ["parry"], "a near miss clashes")


func test_commentary_reads() -> void:
	var sim := H.start(tree, 8484)
	var p := _two_fighters(sim)
	var r := RandomNumberGenerator.new()
	for i in 40:
		r.seed = i
		var info := {"att": p[0], "def": p[1], "move": {"name": "ox palm", "verb": "slams", "signature": i % 3 == 0},
			"hit": i % 2 == 0, "near": i % 4 == 1, "dealt": 0.05, "effect": "stun" if i % 5 == 0 else "", "stunned": i % 5 == 0, "downed": i % 7 == 0}
		var ls: Array = Commentary.lines_for(info, r, "a solid bruise")
		assert_gte(ls.size(), 1, "at least one line")
		for l in ls:
			assert_false("%s" in l, "no unfilled slot: " + l)
	H.stop(sim)


func test_attack_animation_choice() -> void:
	var sim := H.start(tree, 9595)
	var art = null
	for d in sim.cast:
		if str(d.style.get("family", "")) == "sword":
			continue   # sword stylists use sword strikes for everything: test the unarmed choice on a fist
		if d._art == null and Sprite2DArt.available():
			d._process(0.0)
		if d._art != null:
			art = d._art
			break
	if art == null:
		assert_true(true, "no generated art in this checkout")
		H.stop(sim)
		return
	var r := RandomNumberGenerator.new()
	sim.gear.hands.erase(art.disciple.id)
	assert_eq(art.attack_for({"name": "crane kick", "verb": "kicks"}, r), "kick", "kicks kick")
	assert_eq(art.attack_for({"name": "x", "verb": "y", "effect": "sweep"}, r), "sweep", "sweeps sweep")
	assert_eq(art.attack_for({"name": "iron palm", "verb": "slams"}, r), "palm", "palms palm")
	for i in 20:
		assert_has(Sprite2DArt.UNARMED, art.attack_for({"name": "x", "verb": "hits"}, r), "unarmed by default")
	assert_has(Sprite2DArt.UNARMED, art.attack_for({"name": "x", "verb": "y", "blade": true}, r), "a cosmetic or legendary marker cannot show a sword")
	sim.gear.hands[art.disciple.id] = sim.gear.make("sword")
	assert_has(Sprite2DArt.SWORD, art.attack_for({"name": "x", "verb": "y", "blade": true}, r), "a real sword uses sword strikes")
	H.stop(sim)


func test_every_beast_body_attacks() -> void:
	var sim := H.start(tree, 1212)
	for base in D.BASES.keys():
		var b = Beast.new()
		b.sim = sim
		b.map = sim.map
		b.rng = sim.rng
		b.generate_from(31, false)
		b.base_id = base
		var target := Node2D.new()
		target.position = Vector2(-100, 0)
		b.play_attack(target)
		assert_eq(b.face, -1.0, "%s turns to face a target on the left" % base)
		var lowest := 0.0
		var highest := 0.0
		var a0: Dictionary = b._body_anchors(0.0)
		var moved := false
		for i in 12:
			b.attack_left = Beast.ATTACK_TIME * (1.0 - float(i) / 12.0)
			var s: float = b.attack_amount()
			lowest = minf(lowest, s)
			highest = maxf(highest, s)
			var a: Dictionary = b._body_anchors(0.0)
			b._attack_pose(a, s)
			if a["head"] != a0["head"] or a["arms"] != a0["arms"] or a["tail"] != a0["tail"] or b._attack_offset(s) != Vector2.ZERO:
				moved = true
		assert_true(lowest < 0.0, "%s winds up" % base)
		assert_true(highest > 0.9, "%s strikes" % base)
		assert_true(moved, "%s moves when it attacks" % base)
		target.free()
		b.free()
	H.stop(sim)
