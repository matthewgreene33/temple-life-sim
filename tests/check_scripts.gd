extends SceneTree
## Parse all tracked scripts in one Godot process without instantiating them.
## The manifest is written by tests/run.sh from git ls-files. Engine parse
## errors still fail the release gate, even if a resource happens to load.

func _initialize() -> void:
	var manifest := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--manifest="):
			manifest = arg.trim_prefix("--manifest=")
	var f := FileAccess.open(manifest,FileAccess.READ)
	if f == null:
		printerr("Unable to read tracked script manifest")
		quit(1)
		return
	var failures := 0
	var count := 0
	while not f.eof_reached():
		var path := f.get_line().strip_edges()
		if path == "":
			continue
		count += 1
		var script = ResourceLoader.load("res://" + path,"GDScript")
		if not script is GDScript or not script.can_instantiate():
			printerr("PARSE FAIL " + path)
			failures += 1
	print("Parsed %d tracked scripts; %d failures" % [count,failures])
	quit(0 if failures == 0 and count > 0 else 1)
