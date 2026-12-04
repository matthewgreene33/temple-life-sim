## The sword maker (scripts/ui/title/sword_maker.gd) and the parts it builds from (scripts/items/sword_smith.gd).
extends "res://tests/lib/test_case.gd"

const SwordSmith := preload("res://scripts/items/sword_smith.gd")
const SwordMaker := preload("res://scripts/ui/title/sword_maker.gd")
const GameSetup := preload("res://scripts/game_setup.gd")
const H := preload("res://tests/lib/sim_harness.gd")


func test_parts_combine_into_many_different_swords() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var seen := {}
	for i in 200:
		var s := SwordSmith.forge(rng)
		assert_true(SwordSmith.FORMS.has(s["form"]), "a known blade shape")
		assert_ne(str(s["name"]), "", "every sword has a name")
		assert_true(str(s["desc"]).contains("scabbard"), "the description mentions its scabbard")
		seen[[s["form"], s["metal"], s["guard"], s["wrap"], s["lacquer"]]] = true
	assert_gte(seen.size(), 150, "200 random swords are nearly all different")


func test_maker_edits_and_saves_a_sword() -> void:
	var m = SwordMaker.new()
	tree.root.add_child(m)
	await tree.process_frame
	var rng := RandomNumberGenerator.new()
	rng.seed = 9
	m.edit(SwordSmith.forge(rng, {"grade": "fine"}))
	m._fields["form"].select(m._fields["form"].get_item_count() - 1)
	m._picked(m._fields["form"].get_item_count() - 1, "form")
	m._name_edit.text = ""
	m.s["name"] = ""
	var out: Dictionary = m.finished()
	assert_eq(out["form"], m._fields["form"].get_item_metadata(m._fields["form"].get_item_count() - 1), "the picked blade shape is kept")
	assert_ne(str(out["name"]), "", "a blank name gets a smith's name")
	m.queue_free()


func test_made_swords_wait_on_the_weapon_rack() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var spec := SwordSmith.forge(rng, {"grade": "masterwork", "name": "Cold Moon Over Pines"})
	GameSetup.reset()
	GameSetup.active = true
	GameSetup.season_seed = 4242
	GameSetup.swords = [spec]
	var sim = H.start(tree, 4242)
	GameSetup.reset()
	if sim == null:
		fail("main scene did not start")
		return
	var found := false
	for c in sim.gear.containers.values():
		for it in c["items"]:
			if it["name"] == "Cold Moon Over Pines" and it.get("spec", {}).get("grade", "") == "masterwork":
				found = true
	assert_true(found, "the made sword is in a container")
	H.stop(sim)
