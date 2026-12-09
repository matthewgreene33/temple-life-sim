extends "res://tests/lib/test_case.gd"

const H = preload("res://tests/lib/sim_harness.gd")
const Save = preload("res://scripts/save/season_save.gd")
const Sheet = preload("res://scripts/ui/unit_sheet.gd")


func test_recovery_uses_valid_backup_and_keeps_unreadable_primary() -> void:
	var path := "user://test_saves/recovery-%d.json" % OS.get_process_id()
	var earlier := {"version": 1, "season_seed": 123, "steps": 7, "inputs": [], "label": "Earlier"}
	var later := {"version": 1, "season_seed": 123, "steps": 9, "inputs": [], "label": "Latest"}
	assert_eq(Save.write_dict(earlier, path), OK, "initial save succeeds")
	assert_eq(Save.write_dict(later, path), OK, "replacement succeeds")
	assert_eq(Save.read_exact(path).get("steps"), 9, "the primary remains the latest save")
	assert_eq(Save.read_exact(path + ".prev").get("steps"), 7, "the previous save is retained")
	var file := FileAccess.open(path, FileAccess.WRITE)
	assert_not_null(file, "the fixture can alter the primary")
	if file != null:
		file.store_string('{"version":1,"season_seed":123,"steps":9,"inputs":[{"s":2,"c":"mv","a":{}}]}')
		file.close()
		var restored := Save.read(path)
		assert_eq(restored.get("steps"), 7, "malformed journal falls back to the valid backup")
		assert_true(restored.has("recovered_from"), "recovery is reported to the player")
		assert_true(FileAccess.file_exists(path + ".bad"), "the malformed save is quarantined")
	assert_true(Save.exists(path), "Continue can see the backup without a primary")
	assert_eq(Save.read(path).get("steps"), 7, "a missing primary also falls back")
	Save.clear(path)
	assert_true(Save.read(path).is_empty(), "a deliberately ended Season isn't resumed by Continue")
	assert_eq(Save.read_exact(path + ".prev").get("steps"), 7, "the previous copy is still manually selectable")
	for suffix in ["", ".prev", ".bad", ".ended"]:
		if FileAccess.file_exists(path + suffix):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path + suffix))


func test_dawn_copy_survives_later_valid_saves() -> void:
	var sim := H.start(tree, 41)
	var path := "user://test_saves/dawn-%d.json" % OS.get_process_id()
	assert_eq(Save.write(sim, path, true), OK, "dawn creates both recovery and normal saves")
	H.advance(sim, 2)
	assert_eq(Save.write(sim, path), OK, "a later save succeeds")
	H.advance(sim, 2)
	assert_eq(Save.write(sim, path), OK, "another save rotates only the previous copy")
	assert_eq(Save.read_exact(path + ".dawn").get("steps"), 0, "the dawn recovery point survives both saves")
	assert_eq(Save.read(path).get("steps"), 4, "the primary is the latest save")
	for suffix in ["", ".prev"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path + suffix))
	assert_eq(Save.read(path).get("recovered_from"), "the dawn backup", "the dawn copy is usable by Continue")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path + ".dawn"))
	H.stop(sim)


func test_player_comfort_and_spirit_have_visible_effects() -> void:
	var sim := H.start(tree, 41)
	var p = sim.mode.player
	p.realm = 1
	p.qi = 0.0
	p.mind.needs["comfort"] = 0.9
	p.mind.needs["spirit"] = 0.1
	var tabs := Sheet.tabs(sim, p, true)
	var needs: String = tabs[Sheet.TAB_NAMES.find("Needs")][1]
	assert_true("Meditation gains are reduced by 25%" in needs, "the Needs tab explains the active penalty")
	assert_true("Fear fades faster" in needs, "the Needs tab explains the active bonus")
	sim.cultivation.on_activity(p, "meditate", 5.0)
	var uncomfortable_gain: float = p.qi
	p.qi = 0.0
	p.mind.needs["comfort"] = 0.1
	sim.cultivation.on_activity(p, "meditate", 5.0)
	assert_between(uncomfortable_gain / p.qi, 0.74, 0.76, "low Comfort reduces qi gains by a quarter")
	p.mind.emo["fear"] = 0.8
	p.mind.tick(10.0)
	var steady: float = p.mind.emo["fear"]
	p.mind.needs["spirit"] = 0.9
	p.mind.emo["fear"] = 0.8
	p.mind.tick(10.0)
	assert_true(steady < p.mind.emo["fear"], "satisfied Spirit makes fear fade faster")
	var before: Dictionary = p._gain_snapshot()
	p.mind.needs["spirit"] = 0.4
	assert_true("Spirit" in p.gain_report(before), "a meaningful change in Spirit appears in the action summary")
	sim.player_needs_effects = false
	assert_false(p.mind.comfort_limits_meditation(), "older saves keep their original needs rules")
	H.stop(sim)


func test_meal_alert_is_actionable_and_dismisses_until_resolved() -> void:
	var sim := H.start(tree, 41)
	var alerts = sim.ui.alerts
	var kitchen = sim.kitchen
	var t: Vector2i = kitchen.SHELF_SPOT
	kitchen.meal = {"key": "1:breakfast", "ready_at": sim.total_minutes - 8.0,
		"tables": {Vector2i(5, 5): []}, "plated": {}, "trays": {}}
	alerts.refresh_issues()
	var key := "meal:1:breakfast"
	assert_true(alerts._issues.has(key), "a cooked meal at risk raises one alert")
	if alerts._issues.has(key):
		assert_eq(alerts._issues[key]["where"], t, "the alert leads to the serving shelf")
		alerts.dismiss(alerts._issues[key])
		alerts.refresh_issues()
		assert_true(alerts._dismissed_issues.has(key), "rechecking does not duplicate a dismissed alert")
	kitchen.meal["plated"][Vector2i(5, 5)] = 0
	alerts.refresh_issues()
	assert_false(alerts._issues.has(key), "serving the last table resolves the issue")
	assert_false(alerts._dismissed_issues.has(key), "resolution ends the dismissal")
	H.stop(sim)


func test_cold_and_injury_alerts_point_to_where_help_is_needed() -> void:
	var sim := H.start(tree, 41)
	var alerts = sim.ui.alerts
	var sleeper = sim.cast[0]
	sleeper.asleep = true
	sleeper.tile = sleeper.bed_tile
	sim.env.rebuild_rooms()
	var bed: Dictionary = sim.env.region_at(sleeper.bed_tile)
	assert_false(bed.is_empty(), "the bed belongs to a temperature region")
	if not bed.is_empty():
		bed["temp"] = -20.0
	var patient = sim.cast[1]
	patient.down = true
	alerts.refresh_issues()
	var cold_key := "cold:" + str(sim.map.room_at(sleeper.bed_tile))
	var care_key := "care:%d" % patient.id
	assert_eq(alerts._issues.get(cold_key, {}).get("where"), sleeper.bed_tile, "the cold alert points to the sleeping room")
	assert_eq(alerts._issues.get(care_key, {}).get("who"), patient.id, "the treatment alert can select the injured disciple")
	if not bed.is_empty():
		bed["temp"] = 20.0
	patient.down = false
	alerts.refresh_issues()
	assert_false(alerts._issues.has(cold_key), "the cold alert clears once the room warms up")
	assert_false(alerts._issues.has(care_key), "the treatment alert clears once there is no need for care")
	H.stop(sim)

