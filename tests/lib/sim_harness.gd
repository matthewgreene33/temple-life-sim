## Spins up the real main scene headlessly and drives the clock by hand.
extends RefCounted

const MainScene := preload("res://scenes/main.tscn")
const TempleMap := preload("res://scripts/temple_map.gd")
const PlayMode := preload("res://scripts/watch/play_mode.gd")
const GameSetup := preload("res://scripts/game_setup.gd")
const SeasonDirector := preload("res://scripts/season_director.gd")


## Adds a fresh temple to the tree with a fixed seed, paused so only advance() moves time.
static func start(tree: SceneTree, seed: int) -> Node:
	if MainScene == null:
		return null
	var sim = MainScene.instantiate()
	if sim == null or sim.get_script() == null:
		return null
	sim.season_seed = seed
	sim.persist = false        # never read or write the player's saves and world memory
	sim.set("_next_seed", 0)
	# Watch mode is remembered across Seasons in a static; a test that switched to it must not
	# change how the next test's Season plays out (the player idles instead of running on autopilot).
	PlayMode.start_watch = false
	# The director remembers past Seasons in a static; earlier tests' endings must not reshape this Season.
	SeasonDirector.history.clear()
	tree.root.add_child(sim)   # runs _ready: map, cast, ui, day 1
	sim.speed_index = 0        # freeze the real-time clock; tests step it themselves
	return sim


## Advances the sim by whole game minutes, exactly as _process would.
## on_minute (optional) is called after each minute with the sim.
static func advance(sim: Node, minutes: int, on_minute := Callable()) -> void:
	for i in minutes:
		sim._sim_step(1.0)
		if on_minute.is_valid():
			on_minute.call(sim)


## People off the map on an Elders' escort: not in sim.cast, but still alive and in the Season.
static func on_escort(sim: Node) -> Array:
	var escorts = sim.elders.escorts if sim.elders != null else null
	return [] if escorts == null else escorts.away_members()


## Chronicle lives that come from escorts: those still away, and those who settled in a village.
static func escort_lives(sim: Node) -> int:
	var escorts = sim.elders.escorts if sim.elders != null else null
	return 0 if escorts == null else escorts.away_members().size() + escorts.settlements.size()


static func stop(sim: Node) -> void:
	GameSetup.reset()   # a test that set up a New Game must not change the next test's Season
	if is_instance_valid(sim):
		# A fight still running holds combat.gd and combat.gd holds the fight, so neither is freed
		# and the engine reports leaked resources at exit (another error run.sh fails on).
		if sim.combat != null:
			sim.combat.fights.clear()
			sim.combat.beast_battle = null   # everyone fighting the beast: the same kind of loop
		# Hold the 3D meshes until their instances are gone. Freed in the other order, the headless
		# renderer prints 'Parameter "m" is null' for each one, which run.sh counts as a failure.
		var meshes: Array = sim.find_children("*", "MeshInstance3D", true, false).map(func(n): return n.mesh)
		sim.get_parent().remove_child(sim)
		sim.free()
		meshes.clear()


static func in_bounds(t: Vector2i) -> bool:
	return t.x >= 0 and t.y >= 0 and t.x < TempleMap.W and t.y < TempleMap.H


static func plain_feed(sim: Node) -> Array:
	var out: Array = []
	var re := RegEx.new()
	re.compile("\\[[^\\]]*\\]")
	for f in sim.feed:
		out.append(re.sub(f["text"], "", true))
	return out


## Lets go of every mesh under a node before it is freed. Without a screen, Godot 4.3 prints
## 'Parameter "m" is null' when a node that still holds its mesh is freed.
static func drop_meshes(node: Node) -> void:
	if node is GeometryInstance3D:
		RenderingServer.instance_set_base(node.get_instance(), RID())
	for child in node.get_children():
		drop_meshes(child)
