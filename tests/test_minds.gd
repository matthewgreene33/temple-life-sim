## NPC minds (npc-minds.md): data loads, the generator makes distinct people, and over a few
## simulated days people act from the library, feel things, gossip and pursue ambitions.
extends "res://tests/lib/test_case.gd"

const H := preload("res://tests/lib/sim_harness.gd")
const MindData := preload("res://scripts/mind/mind_data.gd")
const MindGenerator := preload("res://scripts/mind/mind_generator.gd")


func test_data_is_consistent() -> void:
	var actions: Dictionary = MindData.actions()
	assert_gte(actions.size(), 80, "action library size")
	var p: Dictionary = MindData.personality()
	for a in actions.values():
		for tag in a["tags"]:
			assert_true(p["tag_traits"].has(tag), "%s: tag '%s' has trait weights" % [a["id"], tag])
		for e in a["emo"].keys():
			assert_true(p["emotions"].has(e), "%s: emotion '%s' exists" % [a["id"], e])
		for n in a["needs"].keys():
			assert_true(p["needs"].has(n), "%s: need '%s' exists" % [a["id"], n])
	for amb in MindData.ambitions().values():
		for step in amb["steps"]:
			for id in step["do"]:
				assert_true(actions.has(id), "ambition %s uses action %s" % [amb["id"], id])
	for c in p["coping"].keys():
		assert_true(actions.has(p["coping"][c]), "coping '%s' maps to an action" % c)
	for q in MindData.quirks():
		for id in q["actions"].keys():
			assert_true(actions.has(id), "quirk '%s' boosts action %s" % [q["text"], id])


func test_cast_is_distinct() -> void:
	for seed in [1, 77, 4242]:
		var sim := H.start(tree, seed)
		assert_not_null(sim, "sim starts")
		var hooks := {}
		for d in sim.cast:
			assert_not_null(d.mind, "%s has a mind" % d.short_name())
			assert_true(d.mind.hook.begins_with("the "), "%s has a hook: %s" % [d.short_name(), d.mind.hook])
			assert_gte(d.mind.spikes.size(), 2, "%s has spikes" % d.short_name())
			assert_gte(d.quirks.size(), 2, "%s has quirks" % d.short_name())
			assert_ne(d.coping, "", "%s has a coping style" % d.short_name())
			hooks[d.mind.hook] = true
			for t in d.traits.keys():
				assert_between(d.tv(t), 0.0, 1.0, "%s %s" % [d.short_name(), t])
		assert_eq(hooks.size(), sim.cast.size(), "seed %d: every hook is unique" % seed)
		var near := 0
		for i in sim.cast.size():
			if MindGenerator._min_distance(sim.cast[i], sim.cast.slice(0, i)) < 0.08:
				near += 1
		assert_true(near <= 1, "seed %d: %d people are near-copies of someone" % [seed, near])
		H.stop(sim)


func test_minds_live_three_days() -> void:
	var sim := H.start(tree, 12)   # gossip varies by seed (the player's favours shift it too); this one is a talkative Season
	assert_not_null(sim, "sim starts")
	var bad := {}
	var check := func(s):
		for d in s.cast:
			for n in d.mind.needs.keys():
				var v: float = d.mind.needs[n]
				if is_nan(v) or v < 0.0 or v > 1.0:
					bad["%s need %s=%s" % [d.short_name(), n, v]] = true
			for e in d.mind.emo.keys():
				var v2: float = d.mind.emo[e]
				if is_nan(v2) or v2 < 0.0 or v2 > 1.0:
					bad["%s emotion %s=%s" % [d.short_name(), e, v2]] = true
	H.advance(sim, 4 * 1440, check)
	assert_true(bad.is_empty(), "mind values stay in range: %s" % str(bad.keys().slice(0, 5)))
	var kinds := {}
	var rumours_heard := 0
	var ambitions := 0
	var memories := 0
	for d in sim.cast:
		for id in d.mind.today.keys():
			kinds[id] = true
		for id in d.mind.action_op.keys():
			kinds[id] = true
		for b in d.mind.beliefs.values():
			if str(b.get("source", "")).begins_with("heard from"):
				rumours_heard += 1
		if not d.mind.ambition.is_empty() or not d.mind.done_ambitions.is_empty():
			ambitions += 1
		memories += d.mind.memories.size()
	assert_gte(kinds.size(), 15, "variety of library actions performed (%d)" % kinds.size())
	assert_gte(rumours_heard, 1, "gossip spread at least one rumour")
	assert_gte(ambitions, 6, "most people took up an ambition")
	assert_gte(memories, 20, "minds formed memories")
	# The inspect panel shows the mind without errors.
	sim.all_seeing = true
	for d in sim.cast:
		assert_true("Mind" in sim.describe(d), "describe shows the mind for %s" % d.short_name())
	H.stop(sim)



func test_lantern_story_requires_a_real_intact_adjacent_prop() -> void:
	var sim := H.start(tree,4242)
	var d = sim.cast[0]
	var action: Dictionary = MindData.action("talk_to_object")
	# Remove all targets, without relying on whether this seed generated one.
	for t in sim.map.objects.keys():
		if sim.minds._lantern(t):
			sim.map.objects.erase(t)
	assert_true(d.mind.make_plan("talk_to_object").is_empty(),"no lantern, no imaginary trip")
	var spot := Vector2i(-1,-1)
	for y in sim.map.H:
		for x in sim.map.W-1:
			var t := Vector2i(x,y)
			if sim.map.room_at(t)=="courtyard" and sim.map.walkable(t) and sim.map.walkable(t+Vector2i.RIGHT):
				spot=t
				break
		if spot.x>=0:
			break
	assert_true(spot.x>=0)
	if spot.x>=0:
		d.tile=spot
		var prop := spot+Vector2i.RIGHT
		sim.map.objects[prop]="prop:lantern"
		assert_eq(sim.minds.resolve_where(d,action,null),spot,"walks beside an actual lantern")
		var before: float=d.mind.needs.fun
		sim.map.objects.erase(prop)
		sim.minds.finish_action(d,action,null)
		assert_eq(d.mind.needs.fun,before,"a removed lantern cannot satisfy the action")
		sim.map.objects[prop]="prop:lantern"
		d.plan = [{"act":"mind"}]
		d.mind._begin("talk_to_object",-1)
		assert_eq(d.plan.front().get("face"),prop,"the actual activity faces the lantern tile")
		d.mind.needs.fun=0.8
		sim.minds.finish_action(d,action,null)
		assert_true(d.mind.needs.fun<0.8,"actual adjacent prop satisfies the action")
	H.stop(sim)


func test_cat_play_uses_existing_cat_and_requires_presence() -> void:
	var sim:=H.start(tree,4242)
	var d=sim.cast[1]
	var action: Dictionary=MindData.action("play_with_cats")
	var cats: Array=sim.animals.all.filter(func(a):return a.temple and a.kind=="cat")
	assert_false(cats.is_empty())
	if cats.is_empty():
		H.stop(sim)
		return
	var cat=cats.front()
	var count: int=sim.animals.all.size()
	d.tile=cat.tile
	assert_true(sim.animals.has_playable_cat(d))
	assert_eq(sim.minds.resolve_where(d,action,null),cat.tile)
	assert_true(sim.animals.begin_cat_play(d,float(action.mins)))
	var playing=sim.animals.all.filter(func(a):return a.playmate_id==d.id).front()
	assert_eq(playing,cat)
	assert_eq(sim.animals.all.size(),count,"no replacement or temporary cat spawned")
	d.mind.needs.fun=0.8
	var before: float=d.mind.needs.fun
	# The same living cat must still be present at completion.
	cat.tile=sim.map.GATE_INSIDE
	d.tile=d.bed_tile
	sim.minds.finish_action(d,action,null)
	assert_eq(d.mind.needs.fun,before,"no reward for an absent animal")
	d.tile=cat.tile
	assert_true(sim.animals.begin_cat_play(d,float(action.mins)))
	sim.minds.finish_action(d,action,null)
	assert_true(d.mind.needs.fun<before)
	assert_true(H.plain_feed(sim).any(func(line):return "spends time with "+cat.pet_name in line),"story names an actual cat")
	for c in cats:
		sim.animals._remove(c)
	assert_false(sim.animals.has_playable_cat(d))
	assert_true(d.mind.make_plan("play_with_cats").is_empty())
	sim.animals.visit("cat",d.tile,15.0,2)
	assert_true(sim.animals.all.filter(func(a):return a.kind=="cat").is_empty(),"cat pastime cannot conjure replacements")
	H.stop(sim)
