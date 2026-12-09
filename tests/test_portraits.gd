extends "res://tests/lib/test_case.gd"

const H := preload("res://tests/lib/sim_harness.gd")
const PreviewPerson = preload("res://scripts/ui/title/preview_person.gd")
const Disciple = preload("res://scripts/disciple.gd")
const Portrait = preload("res://scripts/render/disciple_portrait.gd")


func _outfit() -> Dictionary:
	return {"body": "average_m", "robe": "formal", "cloth": "elder_red", "hair": "topknot",
		"hair_col": "black", "skin": "tan", "beard": "goatee", "face": "stern"}


func test_portrait_draws_the_same_outfit_with_live_expressions() -> void:
	var person := PreviewPerson.new()
	person.look_override = _outfit()
	var built: bool = person.build()
	assert_true(built, "the generated map art is available")
	if not built:
		person.free()
		return
	var neutral: Texture2D = person.art.get_portrait("calm")
	var happy: Texture2D = person.art.get_portrait("happy")
	assert_not_null(neutral, "the inspected disciple has a portrait")
	assert_not_null(happy, "the portrait responds to mood")
	if neutral == null or happy == null:
		person.free()
		return
	assert_eq(neutral.get_size(), Vector2(96, 96), "the detailed portrait atlas is in use")
	assert_eq(neutral, person.art.get_portrait("calm"), "the portrait is cached across redraws")
	assert_ne(neutral.get_image().get_data(), happy.get_image().get_data(), "expressions have distinct facial decals")
	assert_eq(neutral.get_image().get_used_rect(), happy.get_image().get_used_rect(), "the body and clothing silhouette are unchanged")

	var original: PackedByteArray = neutral.get_image().get_data()
	person.look_override["cloth"] = "abbot_gold"
	person.look_override["hair"] = "shaved"
	person.build()
	var changed: Texture2D = person.art.get_portrait("calm")
	assert_not_null(changed, "a new sprite appearance also gets a portrait")
	if changed != null:
		assert_ne(original, changed.get_image().get_data(), "different visible clothes and hair change the close-up")
	person.free()


func test_portrait_falls_back_to_the_forward_sprite_when_an_atlas_is_absent() -> void:
	var person := PreviewPerson.new()
	person.look_override = _outfit()
	if not person.build():
		fail("the generated map art is available")
		person.free()
		return
	var look: Dictionary = person.art.look.duplicate()
	look["body"] = "missing_portrait_fixture"
	var closeup := Portrait.build(look, person.art.layers, "calm")
	assert_not_null(closeup, "the sprite's front frame stands in for a missing atlas")
	if closeup != null:
		assert_true(closeup.get_width() < 96, "the close-up is cropped from the small sprite")
	person.free()

	var disciple := Disciple.new()
	assert_eq(disciple.get_portrait("calm"), null, "the inspect panel can fall back before sprite art exists")
	disciple.free()


func test_inspect_points_to_the_played_disciples_live_portrait() -> void:
	var sim = H.start(tree, 33)
	var player = sim.mode.player
	player.look_override = _outfit()
	player._process(0.0)
	sim.select(player)
	assert_eq(sim.ui.inspect.portrait.subject, player, "inspecting your disciple uses their own appearance")
	assert_not_null(player.get_portrait("calm"), "the live disciple can supply the generated close-up")
	if player._art != null:
		assert_eq(player.get_portrait("calm"), player._art.get_portrait("calm"), "the inspect portrait comes from the active map sprite")
	H.stop(sim)
