extends RefCounted
## Options from the title screen and the Esc menu, kept in user://settings.cfg.

const PATH := "user://settings.cfg"
const SPEED_NAMES := ["Paused", "1x", "2x", "4x", "8x", "16x", "32x"]

static var loaded := false
static var fullscreen := false
static var vsync := true
static var ui_scale := 1.0
static var master_volume := 0.8
static var start_speed := 1
static var talk_results := 2   # what came of talks, in the feed: 0 nobody's, 1 your own, 2 everybody's


static func load_settings() -> void:
	var cf := ConfigFile.new()
	if cf.load(PATH) == OK:
		fullscreen = bool(cf.get_value("display", "fullscreen", fullscreen))
		vsync = bool(cf.get_value("display", "vsync", vsync))
		ui_scale = clampf(float(cf.get_value("display", "ui_scale", ui_scale)), 0.75, 1.75)
		master_volume = clampf(float(cf.get_value("audio", "master_volume", master_volume)), 0.0, 1.0)
		talk_results = clampi(int(cf.get_value("game", "talk_results", talk_results)), 0, 2)
		start_speed = clampi(int(cf.get_value("game", "start_speed", start_speed)), 0, 6)
	loaded = true


static func save_settings() -> void:
	var cf := ConfigFile.new()
	cf.set_value("display", "fullscreen", fullscreen)
	cf.set_value("display", "vsync", vsync)
	cf.set_value("display", "ui_scale", ui_scale)
	cf.set_value("audio", "master_volume", master_volume)
	cf.set_value("game", "start_speed", start_speed)
	cf.set_value("game", "talk_results", talk_results)
	if cf.save(PATH) != OK:
		push_warning("could not write %s" % PATH)


## Puts the settings into effect. Safe to call headless.
static func apply(tree: SceneTree) -> void:
	if DisplayServer.get_name() != "headless":
		var want := DisplayServer.WINDOW_MODE_FULLSCREEN if fullscreen else DisplayServer.WINDOW_MODE_WINDOWED
		if DisplayServer.window_get_mode() != want:
			DisplayServer.window_set_mode(want)
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if vsync else DisplayServer.VSYNC_DISABLED)
	if tree != null and tree.root != null:
		tree.root.content_scale_factor = ui_scale
	var bus := AudioServer.get_bus_index("Master")
	AudioServer.set_bus_volume_db(bus, linear_to_db(maxf(master_volume, 0.0001)))
	AudioServer.set_bus_mute(bus, master_volume <= 0.001)
