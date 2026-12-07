extends "res://tests/lib/test_case.gd"

const H := preload("res://tests/lib/sim_harness.gd")
const SpriteArt := preload("res://scripts/render/disciple_sprite_2d.gd")


func _sprite(s):
	var player = s.mode.player
	player.look_override = {"body": "average_m", "robe": "standard", "hair": "topknot",
		"hair_col": "black", "beard": "", "face": "plain", "legwear": "trousers", "shoes": "cloth"}
	player._abort()
	player._process(0.0)
	return player._art


func test_only_inventory_swords_render_and_use_sword_animations() -> void:
	var s = H.start(tree, 33)
	var art = _sprite(s)
	assert_not_null(art, "the player uses generated map art")
	if art == null:
		H.stop(s)
		return
	var player = s.mode.player
	for layer in art.layers:
		var name: String = layer["part"]["name"]
		assert_false(name.begins_with("blade_") or name.begins_with("hilt_") or name.begins_with("tassel_"),
			"the map sprite has no cosmetic sword layers")
	s.gear.hands.erase(player.id)
	s.gear.scabbards[player.id] = {"item": s.gear.make("scabbard"), "sword": s.gear.make("sword")}
	var move := {"blade": true}
	var random := RandomNumberGenerator.new()
	assert_has(SpriteArt.UNARMED, art.attack_for(move, random), "a sheathed weapon is not drawn")
	assert_true(s.gear.draw_sword(player)["ok"], "a real sword can leave its scabbard")
	assert_has(SpriteArt.SWORD, art.attack_for(move, random), "the sword in the hand animates")
	assert_true(s.gear.sheathe(player)["ok"], "the sword can go back into the same scabbard")
	assert_has(SpriteArt.UNARMED, art.attack_for(move, random), "sheathe ends sword animation selection")
	H.stop(s)


func test_missing_attack_row_keeps_the_player_visible_in_combat_and_actions() -> void:
	var s = H.start(tree, 33)
	var player = s.mode.player
	var art = _sprite(s)
	assert_not_null(art, "the player uses generated map art")
	if art == null:
		H.stop(s)
		return
	var body: Dictionary = art.layers[0]
	var sprite: Sprite2D = body["sprite"]
	assert_true(art._pose_attack("punch", 0, "right", false), "the real attack sheet is loaded")
	assert_ne(sprite.texture, body["part"]["index"], "the body changes to the attack texture")
	var saved: Dictionary = art._attack_parts["body"]
	art._attack_parts["body"] = {}
	player.fight = {}
	art.attack = "punch"
	art._process(0.0)
	assert_true(sprite.visible, "a missing body frame does not hide the fighter")
	assert_eq(sprite.texture, body["part"]["index"], "the fighter falls back to their normal texture")
	art._attack_parts["body"] = saved
	player.fight = null
	player.activity = "meditate"
	art._process(0.30)
	assert_eq(art.pose, "sit", "the normal activity pose resumes")
	assert_true(sprite.visible, "the body remains visible in the activity")
	H.stop(s)
