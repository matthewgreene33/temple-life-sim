extends "res://tests/lib/test_case.gd"

const Beast = preload("res://scripts/beast.gd")
const Data = preload("res://scripts/beast_data.gd")
const Look = preload("res://scripts/render/beast_look.gd")
const Sheet = preload("res://scripts/render/sprite_sheet.gd")


func test_mantis_motion() -> void:
	var original = Look.preview_mantis
	Look.preview_mantis = true
	var b = Beast.new()
	b.base_id = "mantis"
	for k in Data.BASES.mantis.parts:
		b._add_part(k)
	assert_true(Look.has_art(b.base_id))
	var look := Look.look_of(b)
	var sprite = Look.make_sprite(look)
	assert_eq(sprite.layers.size(), 4)
	for entry in Look.layers_of(look):
		var part := Look.part(look.body, entry[0])
		assert_eq(part.normal.get_size(), part.index.get_size())
		var seen := {}
		for anim in ["idle", "move", "scythe", "praying"]:
			for facing in Sheet.FACINGS:
				sprite.facing = facing
				for f in 6:
					sprite.show_frame(anim, f)
					var cell := Sheet.cell_for(part, anim, facing, f)
					assert_false(cell.flip)
					seen[cell.rect] = true
		assert_eq(seen.size(), 96, "all poses have their own sheet cell")
	var moves: Array = Data.BASES.mantis.moves
	for move in moves:
		b.play_attack(null, move)
		for i in 6:
			b.attack_left = b.ATTACK_TIME * (1.0 - [0.0, 0.2, 0.4, 0.55, 0.7, 0.9][i])
			assert_eq(b.anim_frame(), [move.anim, i])
	var arms = b.parts.filter(func(p): return p.kind == "arm")
	arms[0].broken = true
	assert_eq(Look.look_of(b).parts, ["arm_right"])
	b.play_attack(null, moves[0])
	assert_eq(b.attack_anim, "praying")
	arms[0].broken = false
	arms[1].broken = true
	assert_eq(Look.look_of(b).parts, ["arm_left", "arm_left_front"])
	arms[0].broken = true
	assert_eq(Look.look_of(b).parts, [])
	sprite.free()
	b.free()
	Look.preview_mantis = original
