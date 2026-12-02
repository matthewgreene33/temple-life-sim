## Every feed line that claims two people did something together must be backed by the sim:
## they were really next to each other, and a state change is only made when it happened.
extends "res://tests/lib/test_case.gd"

const H := preload("res://tests/lib/sim_harness.gd")
const MindData := preload("res://scripts/mind/mind_data.gd")


func _two_far_apart(sim) -> Array:
	var a = sim.cast[0]
	var b = sim.cast[1]
	a.tile = Vector2i(2, 2)
	b.tile = Vector2i(40, 40)
	return [a, b]


func test_far_partner_means_no_brotherhood() -> void:
	var sim := H.start(tree, 7)
	var pair: Array = _two_far_apart(sim)
	var a = pair[0]
	var b = pair[1]
	var before: int = sim.feed.size()
	sim.minds.finish_action(a, MindData.action("swear_brotherhood"), b)
	assert_false(a.mind.sworn.has(b.id), "no brotherhood when the friend is across the temple")
	assert_false(b.mind.sworn.has(a.id), "...for either side")
	assert_eq(sim.feed.size(), before, "no feed line for something that did not happen")
	# Standing together, it does happen, and the line names the real place.
	b.tile = a.tile + Vector2i(1, 0)
	b.asleep = false
	sim.minds.finish_action(a, MindData.action("swear_brotherhood"), b)
	assert_true(a.mind.sworn.has(b.id), "brotherhood is sworn when they are together")
	assert_gte(sim.feed.size(), before + 1, "and it reaches the feed")
	H.stop(sim)


func test_sabotage_waits_for_the_staff_to_be_used() -> void:
	var sim := H.start(tree, 8)
	var a = sim.cast[0]
	var b = sim.cast[1]
	var hp: float = b.health()
	sim.minds.finish_action(a, MindData.action("sabotage_rival"), b)
	assert_eq(b.health(), hp, "nobody is hurt just because a staff was loosened")
	assert_true(b.mind.pending.has("sabotaged"), "the staff is loosened")
	H.stop(sim)


func test_multi_person_events_are_colocated_over_days() -> void:
	for seed in [3, 4242]:
		var sim := H.start(tree, seed)
		H.advance(sim, 6 * 1440)
		var audit: Array = sim.minds.audit
		for ev in audit:
			if int(ev["range"]) < 0:
				continue   # remote actions (notes, gifts) never claim the two were together
			assert_true(int(ev["dist"]) <= int(ev["range"]), "seed %d day %d: %s was %d tiles from their partner" % [seed, ev["day"], ev["action"], ev["dist"]])
		assert_gte(audit.size(), 1, "seed %d: some two-person events happened" % seed)
		H.stop(sim)
