extends RefCounted
## The Chronicle archive (systems-map.md §1, §18): every Season's scroll, kept as JSON in
## user://chronicles/ so it can be unrolled again later, plus PNG exports beside them.

const DIR := "user://chronicles/"


static func _ensure_dir() -> void:
	DirAccess.make_dir_recursive_absolute(DIR)


static func _slug(data: Dictionary) -> String:
	var stamp := str(data.get("written_at", Time.get_datetime_string_from_system(false, true)))
	stamp = stamp.replace(":", "").replace("-", "").replace(" ", "_").replace("T", "_")
	return "season_%s_%s" % [str(data.get("seed", 0)), stamp]


## Saves the scroll data. Re-saving the same Season (same seed and moment) overwrites it.
static func save(data: Dictionary) -> String:
	_ensure_dir()
	var path: String = DIR + _slug(data) + ".json"
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		push_warning("Chronicle: could not write %s" % path)
		return ""
	f.store_string(JSON.stringify(data, "\t"))
	f.close()
	return path


static func load_scroll(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(path))
	return parsed if typeof(parsed) == TYPE_DICTIONARY else {}


## Newest first: [{path, title, season, days, ending, when}]
static func list() -> Array:
	_ensure_dir()
	var out: Array = []
	var d := DirAccess.open(DIR)
	if d == null:
		return out
	for f in d.get_files():
		if not f.ends_with(".json"):
			continue
		var data := load_scroll(DIR + f)
		if data.is_empty():
			continue
		out.append({"path": DIR + f, "title": str(data.get("title", f)), "season": str(data.get("season", "")),
			"days": int(data.get("days", 0)), "ending": str(data.get("ending", "")), "when": str(data.get("written_at", ""))})
	out.sort_custom(func(a, b): return a["when"] > b["when"])
	return out


static func delete(path: String) -> void:
	if path.begins_with(DIR) and FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)


static func png_path_for(data: Dictionary) -> String:
	_ensure_dir()
	return DIR + _slug(data) + ".png"


## Absolute OS path, for telling the player where the picture went.
static func os_path(path: String) -> String:
	return ProjectSettings.globalize_path(path)
