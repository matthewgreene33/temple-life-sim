extends "res://tests/lib/test_case.gd"

const Art = preload("res://scripts/custom_monsters.gd")
const Fighter3D = preload("res://scripts/battle/battle_fighter_3d.gd")
const BeastScript = preload("res://scripts/beast.gd")
const DioramaSprite = preload("res://scripts/render/custom_beast_sprite_3d.gd")
const ART := "res://assets/generated/monsters/shell_of_many_blades"


func test_crippled_is_not_visually_severed() -> void:
	var parts := [{"kind":"leg","broken":true}, {"kind":"leg","severed":true},
		{"kind":"eye","severed":false}, {"kind":"eye","severed":true}]
	assert_eq(Art.severed_keys(parts), ["eye2","leg2"])


func test_severed_sprite_changes_and_combines() -> void:
	var original: Texture2D = Art.injury_texture(ART, [])
	assert_not_null(original, "approved art remains")
	var leg: Texture2D = Art.injury_texture(ART, ["leg3"])
	var eyes: Texture2D = Art.injury_texture(ART, ["eye1","eye2"])
	var both: Texture2D = Art.injury_texture(ART, ["eye1","eye2","leg3"])
	assert_not_null(leg)
	assert_not_null(eyes)
	assert_not_null(both)
	var orig := original.get_image()
	var l := leg.get_image()
	var e := eyes.get_image()
	var b := both.get_image()
	assert_eq(l.get_size(), orig.get_size())
	assert_eq(e.get_size(), orig.get_size())
	assert_eq(b.get_size(), orig.get_size())
	# This is the actual battle-angle idle cell, not a mock.
	var cell: Rect2 = Art.cell(Art.sheet(ART), "idle", "battle", 0).rect
	assert_ne(l.get_region(Rect2i(cell)).get_data(), orig.get_region(Rect2i(cell)).get_data(), "the removed leg changes the battle pose")
	assert_ne(e.get_region(Rect2i(cell)).get_data(), orig.get_region(Rect2i(cell)).get_data(), "removing eyes changes the battle pose")
	assert_ne(b.get_region(Rect2i(cell)).get_data(), l.get_region(Rect2i(cell)).get_data(), "the injuries combine")
	assert_eq(Art.injury_texture(ART, []), original, "the damage never mutates shared intact art")


func test_diorama_uses_same_injury_atlas() -> void:
	var sprite = DioramaSprite.new()
	tree.root.add_child(sprite)
	sprite.setup(ART, 1.0)
	var intact: Texture2D = sprite.sprite.texture
	var damaged := [{"kind":"eye","severed":true},{"kind":"eye","severed":true}]
	sprite.set_injuries(damaged)
	assert_ne(sprite.sprite.texture, intact)
	var tex: Texture2D = sprite.sprite.texture
	sprite.set_injuries(damaged)
	assert_eq(sprite.sprite.texture,tex,"same injury does not rebuild every minute")
	sprite.set_injuries([])
	assert_eq(sprite.sprite.texture,intact)
	preload("res://tests/lib/sim_harness.gd").drop_meshes(sprite)
	sprite.free()


func test_serpent_uses_its_real_attack_clips() -> void:
	var have := ["idle","move","bite","crush"]
	assert_eq(Fighter3D.beast_attack_animation({"name":"fangs","anim":"bite","needs":"head"},have),"bite")
	assert_eq(Fighter3D.beast_attack_animation({"name":"crushing coils","anim":"crush","needs":"body"},have),"crush")
	assert_eq(Fighter3D.beast_attack_animation({"needs":"head"},["idle","move"]),"","never mistake a walk animation for an attack")
	var b := BeastScript.new()
	b.generate_custom({"base":"serpent","seed":44})
	b.play_attack(null, {"anim":"crush","needs":"body"})
	b.hold_attack()
	assert_eq(b.anim_frame()[0],"crush")
	assert_true(b.attack_held)
	b.release_attack()
	assert_false(b.attack_held)
	b.free()


func test_sdf_aim_regions_are_tied_to_real_pose() -> void:
	var left: Dictionary = Art.anatomical_region(ART,"idle","battle",0,"eye1")
	var right: Dictionary = Art.anatomical_region(ART,"idle","battle",0,"eye2")
	var leg: Dictionary = Art.anatomical_region(ART,"idle","battle",0,"leg3")
	assert_true(left.supported and right.supported and leg.supported)
	assert_true(left.rect.has_area() and right.rect.has_area() and leg.rect.has_area())
	assert_ne(left.rect,right.rect,"distinct eyes have distinct regions")
	assert_true(leg.rect.position.y > left.rect.position.y,"leg actually lies below the eye")


func test_bundled_beasts_lose_severed_limbs_in_both_views() -> void:
	var art := "res://assets/generated/monsters/golden_temple_lion"
	var whole: Image = preload("res://scripts/custom_monsters.gd").injury_texture(art, []).get_image()
	var cut: Image = preload("res://scripts/custom_monsters.gd").injury_texture(art, ["leg1"]).get_image()
	assert_ne(cut.get_data(), whole.get_data(), "the temple sprite changes")
	var battle: Dictionary = preload("res://scripts/custom_monsters.gd").injury_battle(art, ["leg1"])
	assert_true(battle.has("albedo") and battle.has("depth"), "and the battle view has its own frames")
