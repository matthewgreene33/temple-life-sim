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
	var sim := H.start(tree, 4242)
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


## "X and Y swear brotherhood" must only be logged if X and Y are actually standing together.
func test_joint_events_need_both_people_present() -> void:
	var sim := H.start(tree, 9)
	var a = sim.cast[3]
	var b = sim.cast[4]
	var act: Dictionary = MindData.action("swear_brotherhood")
	assert_true(sim.minds.is_joint(act), "swearing is a joint action")
	a.mind.sworn.clear()
	b.mind.sworn.clear()
	a.tile = Vector2i(5, 5)
	b.tile = Vector2i(30, 20)
	var logs_before: int = sim.event_log.size() if "event_log" in sim else 0
	sim.minds.finish_action(a, act, b)
	assert_false(a.mind.sworn.has(b.id), "far apart: no oath")
	assert_eq(sim.minds.meetings_missed, 1, "the missed meeting is counted")
	if "event_log" in sim:
		assert_eq(sim.event_log.size(), logs_before, "far apart: nothing is logged")
	b.tile = a.tile + Vector2i(1, 0)
	b.asleep = false
	sim.minds.finish_action(a, act, b)
	assert_true(a.mind.sworn.has(b.id), "standing together: the oath is sworn")
	# Walking to the meeting: the actor heads for the partner, not a random corner.
	var dest: Vector2i = sim.minds.resolve_where(a, act, b)
	assert_true(absi(dest.x - b.tile.x) + absi(dest.y - b.tile.y) <= 2, "walks to the partner")
	H.stop(sim)
