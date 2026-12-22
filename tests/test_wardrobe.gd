extends "res://tests/lib/test_case.gd"
const H = preload("res://tests/lib/sim_harness.gd")

func test_wardrobe_chest_and_sleeves() -> void:
	var s = H.start(tree,4242)
	var p = s.mode.player
	var g = s.gear
	var w = s.wardrobe
	p.tile = p.bed_tile
	assert_true(s.item_world.containers.has(s.item_world.chest_of(p.id)))
	assert_true(p.items.front().has("item_id"))
	var robe = g.robe_on(p)
	var charm = g.make("talisman")
	assert_eq(g.receive(p,charm),"sleeve")
	s.mode.act("wardrobe",["wear",-1])
	assert_eq(p.clothing,"undergarments")
	assert_eq(robe.pockets.front(),charm)
	assert_true(g.sleeve_of(p).is_empty())
	assert_eq(g.receive(p,g.make("talisman")),"hand")
	assert_false(g.to_sleeve(p).ok)
	var uid = g.hand_of(p).uid
	s.mode.act("wardrobe",["store",uid])
	assert_eq(g.hand_of(p),null)
	s.mode.act("wardrobe",["take",uid])
	assert_eq(g.hand_of(p).uid,uid)
	assert_true(w.wear(p,robe.uid))
	assert_eq(g.sleeve_of(p).front(),charm)
	assert_true(p.change_robe(true))
	assert_true(g.sleeve_of(p).is_empty())
	p.tile = s.map.WELL_SIDE
	assert_false(w.wear(p,robe.uid))
	assert_false(w.transfer(p,"store",uid))
	H.stop(s)

func test_wardrobe_duty_is_physical() -> void:
	var s = H.start(tree,4242)
	var g = s.gear
	var w = s.wardrobe
	w.step(1.0)
	var d = s.by_id[w.duty]
	var p = s.mode.player
	p.tile = p.bed_tile
	d._abort()
	d.tile = p.tile
	var robe = g.robe_on(p)
	robe.wear = w.WEAR_MINUTES
	robe.pockets.append(g.make("talisman"))
	assert_true(w.wear(p,-1))
	assert_true(w.collect(d,p,robe.uid).is_empty())
	assert_true(w.transfer(p,"empty",robe.uid))
	assert_false(w.collect(d,p,robe.uid).is_empty())
	assert_eq(g.hand_of(d),robe)
	w.wash(d,robe.uid)
	assert_eq(w.washed,0)
	d.tile = s.map.WELL_SIDE
	w.wash(d,robe.uid)
	assert_eq(w.washed,1)
	w.deliver(d,p,robe.uid)
	assert_eq(g.hand_of(d),robe)
	d.tile = p.bed_tile
	w.deliver(d,p,robe.uid)
	assert_eq(g.hand_of(d),null)
	assert_true(w.wear(p,robe.uid))
	assert_eq(g.robe_on(p).wear,0.0)
	H.stop(s)
