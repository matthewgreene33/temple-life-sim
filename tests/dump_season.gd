## Dev tool: simulate N days and print the whole feed (all-seeing) plus each mind's summary.
##   godot --headless --path . -s res://tests/dump_season.gd -- --seed=4242 --days=3
extends SceneTree

const H := preload("res://tests/lib/sim_harness.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var seed := 4242
	var days := 3
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--seed="):
			seed = int(a.substr(7))
		elif a.begins_with("--days="):
			days = int(a.substr(7))
	var sim = H.start(self, seed)
	for d in sim.cast:
		print("%s (%s): %s" % [d.short_name(), d.role, d.mind.hook])
	var all: Array = []
	var orig_size := 0
	for i in days * 1440:
		sim._sim_step(1.0)
		if sim.feed.size() != orig_size or sim.feed.size() >= 400:
			pass
	for line in H.plain_feed(sim):
		print(line)
	print("\n==== MINDS")
	for d in sim.cast:
		var re := RegEx.new()
		re.compile("\\[[^\\]]*\\]")
		print(re.sub(sim.describe_all_seeing(d) if sim.has_method("describe_all_seeing") else d.mind.describe(true), "", true))
	H.stop(sim)
	quit()
