## Headless test runner.
##   godot --headless --path . -s res://tests/run_tests.gd [-- --filter=season]
## Finds tests/test_*.gd (and tests/**/test_*.gd), runs every test_* method,
## prints a summary and exits non-zero if anything failed.
extends SceneTree

const TEST_DIR := "res://tests"


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var filters: Array[String] = []
	var shard := 0
	var shards := 1
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--filter="):
			filters.append(a.trim_prefix("--filter="))
		if a.begins_with("--shard="):   # --shard=0/4 runs the first quarter
			shard = int(a.trim_prefix("--shard=").get_slice("/", 0))
			shards = maxi(1, int(a.get_slice("/", 1)))
	var files := _find_tests(TEST_DIR)
	files.sort()
	if shards > 1:   # every shards-th file, so the slow ones are spread out
		var mine: Array = []
		for i in files.size():
			if i % shards == shard:
				mine.append(files[i])
		files = mine
	var passed := 0
	var failed: Array = []
	var t0 := Time.get_ticks_msec()
	for path in files:
		var script = load(path)
		if script == null or not script.can_instantiate():
			failed.append("%s: could not load (parse error?)" % path)
			print("FAIL  %s  (could not load)" % path)
			continue
		var names: Array = []
		for m in script.get_script_method_list():
			var n: String = m["name"]
			if n.begins_with("test_") and not names.has(n) and (filters.is_empty() or filters.any(func(f): return f in path or f in n)):
				names.append(n)
		for n in names:
			var tc = script.new()
			tc.tree = self
			tc._current = n
			var s := Time.get_ticks_msec()
			await tc.before_each()
			await tc.call(n)
			await tc.after_each()
			var ms := Time.get_ticks_msec() - s
			if tc.asserts == 0:
				tc.failures.append("no assertions ran (did the test hit a script error?)")
			if tc.failures.is_empty():
				passed += 1
				print("ok    %s :: %s  (%d ms)" % [path.get_file(), n, ms])
			else:
				for f in tc.failures:
					failed.append("%s :: %s: %s" % [path.get_file(), n, f])
				print("FAIL  %s :: %s  (%d ms)" % [path.get_file(), n, ms])
				for f in tc.failures:
					print("        - " + str(f))
	print("")
	print("%d passed, %d failed  (%.1fs)" % [passed, failed.size(), (Time.get_ticks_msec() - t0) / 1000.0])
	if passed + failed.size() == 0:
		print("No tests found.")
		quit(1)
		return
	quit(1 if failed.size() > 0 else 0)


func _find_tests(dir_path: String) -> Array:
	var out: Array = []
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return out
	for f in dir.get_files():
		if f.begins_with("test_") and f.ends_with(".gd"):
			out.append(dir_path.path_join(f))
	for sub in dir.get_directories():
		if sub != "lib":
			out.append_array(_find_tests(dir_path.path_join(sub)))
	return out
