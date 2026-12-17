extends SceneTree
## Pictures of the beast-style blade generator (docs/legendary-blades.md):
##   gallery.png  generated legendary blades, big, with their kind name, rank, techniques and flaws
##   wear.png     one blade whole, chipped, tip snapped, rings lost, and broken in two
##   beasts.png   Great Beasts, and the blades forged from them
##   blades.md    the same blades written out
##   xvfb-run godot --path . --resolution 1600x1000 -s res://tools/blade_gallery.gd -- --out=/some/dir --seed=7

const BladeForge := preload("res://scripts/items/blade_forge.gd")
const Blade := preload("res://scripts/items/blade.gd")
const SwordSmith := preload("res://scripts/items/sword_smith.gd")
const SwordArt := preload("res://scripts/items/sword_art.gd")
const Beast := preload("res://scripts/beast.gd")
const BD := preload("res://scripts/beast_data.gd")

const PAPER := Color(0.93, 0.89, 0.8)
const INK := Color(0.22, 0.13, 0.07)


class FakeMap extends RefCounted:
	var at := Vector2.ZERO
	func tile_center(_t) -> Vector2:
		return at


class Sheet extends Control:
	## [{spec, title, lines: [String], beast}] laid out in `cols` columns.
	var cards: Array = []
	var cols := 2
	var card_h := 200.0
	var t := 1.3
	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), PAPER)
		var font := ThemeDB.fallback_font
		var cw: float = size.x / cols
		for i in cards.size():
			var c: Dictionary = cards[i]
			var o := Vector2((i % cols) * cw, (i / cols) * card_h)
			draw_rect(Rect2(o + Vector2(6, 6), Vector2(cw - 12, card_h - 12)), Color(0.88, 0.83, 0.72))
			var x0 := 120.0
			if c.has("beast"):
				x0 = 250.0
			var sp: Dictionary = c["spec"]
			var px: float = minf(15.0, (cw * 0.56 - x0) / (SwordArt.blade_len(sp) + 1.5))
			SwordArt.draw_sword(self, sp, o + Vector2(x0, 70), 0.0, px, t)
			var L: float = (SwordArt.blade_len(sp) + 0.8) * px * 0.75
			SwordArt.draw_sheathed(self, sp, o + Vector2(x0, card_h - 45), o + Vector2(x0 + L, card_h - 45), t)
			var tx := o.x + cw * 0.58
			draw_string(font, Vector2(tx, o.y + 30), str(c["title"]), HORIZONTAL_ALIGNMENT_LEFT, cw * 0.4, 16, Color(0.45, 0.12, 0.05))
			var y := o.y + 50
			var tw: float = cw * 0.4 - 10
			for ln in c["lines"]:
				draw_multiline_string(font, Vector2(tx, y), str(ln), HORIZONTAL_ALIGNMENT_LEFT, tw, 12, -1, INK)
				y += font.get_multiline_string_size(str(ln), HORIZONTAL_ALIGNMENT_LEFT, tw, 12).y + 3


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var out := "user://blade_gallery"
	var seed := 7
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
		elif a.begins_with("--seed="):
			seed = int(a.substr(7))
	DirAccess.make_dir_recursive_absolute(out)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var md := "# Generated legendary blades (seed %d)\n\n" % seed

	# 1. A gallery: two of each rank's worth, with the heaven-shaking ones forced in.
	var cards: Array = []
	var tiers := ["heaven", "great", "great", "lesser", "great", "heaven", "lesser", "great", "great", "lesser"]
	for tr in tiers:
		var it = BladeForge.generate(rng, 1, {"tier": tr})
		var b = it.blade
		var sp := SwordSmith.for_blade(b, rng)
		cards.append({"spec": sp, "title": b.blade_name, "lines": _lines(b)})
		md += _write(b, sp)
	await _shoot(cards, 2, 210.0, Vector2(1600, 1050), "%s/gallery.png" % out)

	# 2. Wear: the same blade, worn down part by part.
	var wb = BladeForge.generate(rng, 1, {"tier": "great", "form": "dao", "extras": ["nine_rings", "eye_guard"], "aspects": ["burning", "thunder"], "material": "cinnabar_steel"}).blade
	var wcards: Array = []
	var steps := [["Whole", ""], ["Chipped edge", "chip"], ["Tip snapped", "tip"], ["Rings lost, eye shut", "rings,eye"], ["Broken in two", "edge"]]
	var wspec := SwordSmith.for_blade(wb, rng)
	for st in steps:
		for k in str(st[1]).split(",", false):
			if k == "chip":
				for p in wb.parts:
					if p["kind"] == "edge":
						wb.wear(rng, float(p["hp"]) * 0.6, "edge")
			else:
				wb.wear(rng, 99.0, k)
		var sp2 := wspec.duplicate(true)
		sp2["broken"] = wb.broken_parts()
		sp2["chipped"] = wb.chipped_parts()
		sp2["snapped"] = wb.is_broken()
		wcards.append({"spec": sp2, "title": "%s: %s" % [st[0], wb.blade_name], "lines": ["Damage: " + wb.part_report(),
			"Techniques: " + ", ".join(PackedStringArray(wb.move_names())).replace("[s]", "-").replace("[/s]", "-"),
			"Strikes at x%.2f%s" % [wb.strike_mult(), " (broken: it fights no more until a smith reforges it)" if wb.is_broken() else ""]]})
	await _shoot(wcards, 1, 196.0, Vector2(1600, 990), "%s/wear.png" % out)

	# 3. Beasts, and the blades forged from their bones.
	var bcards: Array = []
	var sheet_beasts: Array = []
	md += "\n# Forged from Great Beasts\n\n"
	for s in [11, 4242, 77, 9031, 1234, 555]:
		var beast = Beast.new()
		beast.generate_from(s, false)
		var it2 = BladeForge.forge_from_beast(rng, beast, [], 1, "the smith Gao", 0.7)
		var b2 = it2.blade
		var sp3 := SwordSmith.for_blade(b2, rng)
		var ls := _lines(b2)
		ls.insert(0, "From the %s" % beast.beast_name)
		bcards.append({"spec": sp3, "title": b2.blade_name, "lines": ls, "beast": beast})
		sheet_beasts.append(beast)
		md += "From the **%s**:\n\n" % beast.beast_name + _write(b2, sp3)
	await _shoot(bcards, 2, 320.0, Vector2(1600, 960), "%s/beasts.png" % out, sheet_beasts)
	var f := FileAccess.open("%s/blades.md" % out, FileAccess.WRITE)
	f.store_string(md)
	quit()


func _lines(b) -> Array:
	var bn: Array = b.banes.map(func(x): return str(Blade.BANES[x]["name"]))
	var out: Array = [b.kind_name + " (%s)" % Blade.RANKS[b.rank]["name"],
		"Techniques: " + ", ".join(PackedStringArray(b.move_names())).replace("[s]", "-").replace("[/s]", "-")]
	if not bn.is_empty():
		out.append("Hidden flaws: " + ", ".join(PackedStringArray(bn)))
	if not b.counters.is_empty():
		out.append("Beasts fear it: " + ", ".join(PackedStringArray(b.counters.map(func(c): return str(c).replace("_", " ")))))
	return out


func _write(b, sp: Dictionary) -> String:
	var s := "## %s\n*%s* (%s)\n\n" % [b.blade_name, b.kind_name, Blade.RANKS[b.rank]["name"]]
	s += "- Looks: %s.\n" % sp["desc"]
	s += "- %s\n" % b.description()
	s += "- Techniques: %s\n" % ", ".join(PackedStringArray(b.move_names()))
	s += "- Hidden flaws: %s\n" % (", ".join(PackedStringArray(b.banes.map(func(x): return str(Blade.BANES[x]["name"])))) if not b.banes.is_empty() else "none")
	s += "- Beasts fear it: %s\n" % (", ".join(PackedStringArray(b.counters)) if not b.counters.is_empty() else "nothing in particular")
	s += "- Where it came from: it %s.\n" % b.origin
	s += "- Omens: %s\n" % " ".join(PackedStringArray(b.omens()))
	s += "- %s\n\n" % b.legend_told
	return s


func _shoot(cards: Array, cols: int, card_h: float, sz: Vector2, path: String, beasts: Array = []) -> void:
	root.size = Vector2i(sz)
	var sh := Sheet.new()
	sh.cards = cards
	sh.cols = cols
	sh.card_h = card_h
	sh.size = sz
	root.add_child(sh)
	var cw: float = sz.x / cols
	for i in beasts.size():
		var b = beasts[i]
		var fm := FakeMap.new()
		fm.at = Vector2((i % cols) * cw + 110.0, (i / cols) * card_h + card_h * 0.55)
		b.map = fm
		b.position = fm.at
		b.scale = Vector2(1.0, 1.0)
		sh.add_child(b)
	for _i in 4:
		await process_frame
	sh.queue_redraw()
	for b in beasts:
		b.queue_redraw()
	for _i in 3:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(path)
	sh.queue_free()
	await process_frame
