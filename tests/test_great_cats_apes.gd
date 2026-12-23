## The Great Cats and Great Apes that ship with the game (tools/monster_builder/creatures.py):
## listed, made into beasts, and drawn from their own sheets in the world and in battle.
extends "res://tests/lib/test_case.gd"

const Beast := preload("res://scripts/beast.gd")
const CustomMonsters := preload("res://scripts/custom_monsters.gd")

const SHIPPED := {"old_striped_master": "cat", "golden_temple_lion": "cat", "night_leopard": "cat",
	"red_sash_ape": "ape", "thunder_fist_ape": "ape"}


func test_shipped_cats_and_apes_have_art_for_every_move() -> void:
	for id in SHIPPED:
		var spec := CustomMonsters.by_id(id)
		assert_false(spec.is_empty(), "%s is listed" % id)
		if spec.is_empty():
			continue
		var b = Beast.new()
		b.generate_custom(spec)
		assert_eq(b.base_id, SHIPPED[id], "%s has its own body" % id)
		var sheet := CustomMonsters.sheet(b.art_dir)
		assert_false(sheet.is_empty(), "%s has a sheet" % id)
		var wanted: Array = ["idle", "move"]
		for m in b.base_moves:
			if m.has("anim"):
				wanted.append(m["anim"])
		for anim in wanted:
			assert_eq(CustomMonsters.cell(sheet, anim, "battle", 3)["anim"], anim, "%s can %s" % [id, anim])
		assert_true(FileAccess.file_exists(b.art_dir + "/battle3d.json"), "%s stands up in battle" % id)
		b.free()
