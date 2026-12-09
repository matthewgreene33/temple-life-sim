extends SceneTree
## Generates many temple layouts and reports success rate, timing and plan mix:
##   godot --headless --path . -s res://tools/layout_stats.gd -- --count=60 [--size=0.72]

const WorldGen := preload("res://scripts/worldgen/world_gen.gd")
const Pantheon := preload("res://scripts/worldgen/pantheon.gd")
const TempleLayout := preload("res://scripts/worldgen/temple_layout.gd")


func _init() -> void:
	var count := 40
	var size := 1.0
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--count="):
			count = int(a.substr(8))
		elif a.begins_with("--size="):
			size = float(a.substr(7))
	var gods: Array = Pantheon.generate(11)
	var ok := 0
	var plans := {}
	var attempts := 0
	var rooms := 0
	var tiles := 0
	var beds := 0
	var elder_beds := 0
	var seats := 0
	var t0 := Time.get_ticks_msec()
	for i in count:
		var rng := RandomNumberGenerator.new()
		rng.seed = 7000 + i
		var god: Dictionary = gods[i % gods.size()]
		var L: Dictionary = TempleLayout.generate(rng, {"weights": Pantheon.temple_weights(god), "wealth": float(i % 10) / 10.0, "god": god, "size_scale": size})
		print("%d: %s %d ms" % [i, "fail" if L.is_empty() else "%s %s" % [L["attempts"], L["plan"]], Time.get_ticks_msec() - t0])
		if L.is_empty():
			print("FAILED %d (%s)" % [i, god["domains"]])
			continue
		ok += 1
		attempts += int(L["attempts"])
		rooms += L["rooms"].size()
		for pc in L["pieces"]:
			tiles += pc["rects"].size() * TempleLayout.CELL * TempleLayout.CELL
		beds = maxi(beds, L["beds"].size()) if beds == 0 else mini(beds, L["beds"].size())
		elder_beds = L["elder_beds"].size() if elder_beds == 0 else mini(elder_beds, L["elder_beds"].size())
		seats = L["seats"].size() if seats == 0 else mini(seats, L["seats"].size())
		plans[L["plan"]] = plans.get(L["plan"], 0) + 1
	var ms := Time.get_ticks_msec() - t0
	print("min beds %d, min elder beds %d, min seats %d, avg tiles inside the walls %.0f" % [beds, elder_beds, seats, float(tiles) / maxf(1, ok)])
	print("ok %d/%d  avg attempts %.2f  avg rooms %.1f  %.0f ms each  plans %s" % [ok, count, float(attempts) / maxf(1, ok), float(rooms) / maxf(1, ok), float(ms) / count, plans])
	quit()
