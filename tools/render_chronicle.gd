## Simulates a Season and saves its Chronicle scroll as a PNG (needs a real renderer, not --headless).
##   godot --path . -s res://tools/render_chronicle.gd -- --seed=4242 --days=4 --out=/tmp/scroll.png
extends SceneTree

const H := preload("res://tests/lib/sim_harness.gd")
const Screen := preload("res://scripts/chronicle/chronicle_scroll.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var seed := 4242
	var days := 4
	var out := "user://chronicle_render.png"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--seed="):
			seed = int(a.trim_prefix("--seed="))
		elif a.begins_with("--days="):
			days = int(a.trim_prefix("--days="))
		elif a.begins_with("--out="):
			out = a.trim_prefix("--out=")
	var sim := H.start(self, seed)
	H.advance(sim, days * 1440)
	var data: Dictionary = sim.chronicle.compile({"ending": "descent", "day": sim.day()})
	var screen = Screen.new()
	root.add_child(screen)
	var img: Image = await screen.render_image(data)
	if img == null or img.is_empty():
		push_error("No image: run without --headless")
		quit(1)
		return
	img.save_png(out)
	print("Saved %dx%d scroll to %s" % [img.get_width(), img.get_height(), out])
	quit(0)
