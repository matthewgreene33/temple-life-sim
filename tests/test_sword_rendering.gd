extends "res://tests/lib/test_case.gd"

const H := preload("res://tests/lib/sim_harness.gd")
const SpriteArt := preload("res://scripts/render/disciple_sprite_2d.gd")


func test_empty_scabbard_keeps_its_design_when_moved_or_refilled() -> void:
	var s = H.start(tree, 33)
	var player = s.mode.player
	var gear = s.gear
	var spec := {"style": "dao", "length": 1.1, "lacquer": "cinnabar", "fittings": "silver"}
	gear.arm(player, spec)
	var scabbard: Dictionary = gear.scabbard_of(player)["item"]
	assert_true(gear.draw_sword(player)["ok"], "draw the blade from its original scabbard")
	assert_eq(scabbard.get("spec"), spec, "the empty scabbard retains its shape, lacquer, and fittings")
	assert_true(gear.drop(player, "scabbard")["ok"], "set the empty scabbard on the ground")
	assert_true(gear.ground_at(player.tile).has(scabbard), "the same scabbard is on the ground")
	assert_true(gear.pick_up(player, player.tile, scabbard["uid"])["ok"], "pick the empty scabbard back up")
	assert_eq(gear.scabbard_of(player)["item"].get("spec"), spec, "the picked-up scabbard retains its design")
	assert_true(gear.drop(player, "hand")["ok"], "put the original sword down")
	var other := {"style": "jian", "lacquer": "green", "fittings": "brass"}
	assert_eq(gear.receive(player, gear.display_item(other)), "sheath", "another sword fits")
	assert_eq(scabbard.get("spec"), spec, "another sword does not change the scabbard's design")
	H.stop(s)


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
