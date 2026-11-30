extends SceneTree
## Headless smoke test: godot --headless -s tests/worldgen_smoke.gd

const Pantheon = preload("res://scripts/worldgen/pantheon.gd")

func _init() -> void:
	var gods: Array = Pantheon.generate(12345)
	print("gods: ", gods.size())
	for i in 3:
		print(Pantheon.describe(gods[i]))
	print(Pantheon.temple_weights(gods[0]))
	quit()
