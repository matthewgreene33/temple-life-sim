extends SceneTree
## Screenshots of each Sacred Focus on its altar in the diorama view (needs a display):
##   xvfb-run godot --path . --resolution 1000x750 -s res://tools/focus_shots.gd -- --out=/some/dir --kinds=buddha,bell
## --looks=N shoots N centrepieces of each kind in the same surroundings, as <kind>_<n>.png.
## --story=0..2 forces the origin story.
## --seeds=1,2,3 shoots whole temples instead, each with its own Focus, and prints its marks.
## --hour=22 shoots at night, --zoom and --pitch move the camera.

const Harness := preload("res://tests/lib/sim_harness.gd")
const WorldGen := preload("res://scripts/worldgen/world_gen.gd")
const FocusKit = preload("res://scripts/worldgen/focus_kit.gd")
const FocusDesign := preload("res://scripts/worldgen/focus_design.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var out := "user://focus_shots"
	var kinds: Array = WorldGen.FOCUS_KINDS.keys()
	var hour := 10.0
	var zoom := 2.3
	var pitch := 34.0
	var seed_n := 4242
	var seeds: Array = []
	var looks := 0
	var story := -1
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
		elif a.begins_with("--kinds="):
			kinds = Array(a.substr(8).split(","))
		elif a.begins_with("--hour="):
			hour = float(a.substr(7))
		elif a.begins_with("--zoom="):
			zoom = float(a.substr(7))
		elif a.begins_with("--pitch="):
			pitch = float(a.substr(8))
		elif a.begins_with("--story="):
			story = int(a.substr(8))
		elif a.begins_with("--looks="):
			looks = int(a.substr(8))
		elif a.begins_with("--seeds="):
			seeds = Array(a.substr(8).split(",")).map(func(x): return int(x))
		elif a.begins_with("--seed="):
			seed_n = int(a.substr(7))
	DirAccess.make_dir_recursive_absolute(out)
	var items: Array = seeds if not seeds.is_empty() else kinds
	if looks > 0 and seeds.is_empty():
		items = []
		for k in kinds:
			for n in looks:
				items.append("%s:%d" % [k, n])
	for item in items:
		var sim = Harness.start(self, int(item) if not seeds.is_empty() else seed_n)
		var kind: String = sim.map.focus_id if not seeds.is_empty() else str(item).get_slice(":", 0)
		sim.total_minutes = hour * 60.0
		sim.map.focus_id = kind
		if seeds.is_empty():   # the same temple, imagined with another Focus
			var other: Dictionary = sim.focus.duplicate()
			other["id"] = kind
			sim.map.focus_design = FocusDesign.make(sim.temple, other, sim.annals)
		if story >= 0 and seeds.is_empty():
			sim.map.focus_design["variant"] = story
		if looks > 0 and seeds.is_empty():
			var other_seed := 1000 + 7919 * int(str(item).get_slice(":", 1))
			var own: Dictionary = FocusDesign.shape_for(kind, other_seed, sim.map.focus_design["variant"])
			sim.map.focus_design["seed"] = other_seed
			sim.map.focus_design["kit"] = FocusKit.make(kind, other_seed)
			sim.map.focus_design["shape"] = own["shape"]
			print("%s  %s" % [item, "; ".join(own["words"])])
		if sim.diorama_view == null or not sim.diorama_view.visible:
			sim.toggle_diorama()
		var statue := Vector2i(-1, -1)
		for t in sim.map.objects:
			if sim.map.objects[t] == "statue" and sim.map.objects.get(t - Vector2i(1, 0), "") != "statue":
				statue = t
		# The view is up (and built) from the start, so swap the model for the kind wanted.
		var dio = sim.diorama_view.diorama
		if dio.focus_node != null:
			dio.focus_node.free()
			dio.focus_node = null
		dio._place_focus(statue)
		sim.follow = false
		if sim.mode != null:
			sim.mode.set("detached", true)
		sim.diorama_view.view_pitch = pitch
		# The flat map's camera steers the 3D one; aim just in front of the focus.
		for _f in 40:
			for c in root.find_children("*", "CanvasLayer", true, false):
				if c != sim.diorama_view:
					c.layer = -100   # behind the diorama (some HUD layers re-show themselves)
			sim.camera.zoom = Vector2(zoom, zoom * sim.map.OBLIQUE_Y)
			sim.camera.position = Vector2(statue.x + 1.0, statue.y + 1.2) * sim.map.TILE
			sim.diorama_view.halls.set_alpha(sim.diorama_view.halls.roof_id("buddha_hall"), 0.0)
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("%s/%s.png" % [out, str(item).replace(":", "_")])
		print("saved ", item)
		if not seeds.is_empty():
			print("seed %s: %s (%s), story %d\n  %s" % [item, sim.focus["name"], kind, sim.map.focus_design["variant"], "\n  ".join(sim.map.focus_design["marks"])])
		sim.queue_free()
		await process_frame
	quit()
