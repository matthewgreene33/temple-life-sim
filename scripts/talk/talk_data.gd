extends RefCounted
## The data behind Talk To (data/talk/*.json): intents, pieces, reply shortcuts and wording.

const DIR := "res://data/talk/"
static var _files := {}
static var _index := {}


static func file(name: String) -> Dictionary:
	if not _files.has(name):
		_files[name] = _ints(JSON.parse_string(FileAccess.get_file_as_string(DIR + name + ".json")))
	return _files[name]


static func intents() -> Array:
	return file("intents").intents


static func intent(id: String) -> Dictionary:
	return row("intents", id, "intents")


static func rows(list: String) -> Array:
	return file("pieces")[list]


static func row(list: String, id, source := "pieces") -> Dictionary:
	var key := source + "/" + list
	if not _index.has(key):
		_index[key] = {}
		for r in file(source)[list]:
			_index[key][r.id] = r
	return _index[key].get(id, {})


static func reply(id: String) -> Dictionary:
	return file("replies").replies.get(id, {})


## Saves keep lines as JSON, which turns every whole number into a float. Ids must come back as ints.
static func _ints(v):
	if v is float and v == floor(v) and absf(v) < 1e12:
		return int(v)
	if v is Array:
		return v.map(_ints)
	if v is Dictionary:
		var out := {}
		var keys: Array = v.keys()
		keys.sort()   # the save file sorts them, and a replay must match to the letter
		for k in keys:
			out[k] = _ints(v[k])
		return out
	return v


static func from_save(line: Dictionary) -> Dictionary:
	return _ints(line)
