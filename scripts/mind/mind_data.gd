extends RefCounted
## Loads the NPC-mind content from data/mind/ (npc-minds.md §13: "data-driven").
## Adding an action means adding an entry to any JSON file in data/mind/actions/.
## Everything is cached after the first load.

const DIR := "res://data/mind/"
const ACTION_DIR := "res://data/mind/actions/"

static var _personality := {}
static var _quirks: Array = []
static var _actions := {}
static var _ambitions := {}


static func personality() -> Dictionary:
	if _personality.is_empty():
		_personality = _load_json(DIR + "personality.json", {})
	return _personality


static func quirks() -> Array:
	if _quirks.is_empty():
		var q = _load_json(DIR + "quirks.json", {})
		_quirks = q.get("quirks", [])
	return _quirks


static var _quirk_index := {}


static func quirk_by_text(text: String) -> Dictionary:
	if _quirk_index.is_empty():
		for q in quirks():
			if not _quirk_index.has(q["text"]):
				_quirk_index[q["text"]] = q
	var found = _quirk_index.get(text)
	return {} if found == null else found


## id -> action Dictionary, from every .json file in data/mind/actions/.
static func actions() -> Dictionary:
	if _actions.is_empty():
		var files: Array = []
		var dir := DirAccess.open(ACTION_DIR)
		if dir != null:
			for f in dir.get_files():
				# Exported builds list "x.json.remap"-free plain files; skip anything else.
				if f.ends_with(".json"):
					files.append(f)
		files.sort()
		for f in files:
			var arr = _load_json(ACTION_DIR + f, [])
			if not (arr is Array):
				push_warning("mind: %s is not a JSON array" % f)
				continue
			for a in arr:
				if a is Dictionary and a.has("id"):
					_actions[a["id"]] = _with_defaults(a)
	return _actions


static func action(id: String) -> Dictionary:
	return actions().get(id, {})


static func ambitions() -> Dictionary:
	if _ambitions.is_empty():
		var data = _load_json(DIR + "ambitions.json", {})
		for a in data.get("ambitions", []):
			_ambitions[a["id"]] = a
	return _ambitions


static func _with_defaults(a: Dictionary) -> Dictionary:
	var d := {"name": a["id"], "cat": "misc", "tags": [], "topics": [], "where": "courtyard", "when": "free",
		"mins": 15.0, "base": 0.1, "needs": {}, "emo": {}, "partner": "", "partner_emo": {}, "rel": {},
		"self_rel": {}, "forbidden": false, "secret": false, "risk": 0.0, "text": a.get("name", a["id"]),
		"cover": "", "lines": [], "partner_lines": [], "log": "", "skill": {}, "partner_skill": {}, "fame": 0.0,
		"rumour": {}, "memory": {}, "gathering": {}, "req": {}, "outcome": "", "values": {}, "once_per_day": false}
	for k in a.keys():
		d[k] = a[k]
	if not a.has("public"):
		d["public"] = not bool(d["secret"])
	return d


static func _load_json(path: String, fallback):
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		push_warning("mind: cannot open %s" % path)
		return fallback
	var parsed = JSON.parse_string(f.get_as_text())
	if parsed == null:
		push_warning("mind: %s is not valid JSON" % path)
		return fallback
	return parsed
