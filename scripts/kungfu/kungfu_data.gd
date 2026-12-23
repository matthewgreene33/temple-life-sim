extends RefCounted
## The data behind contextual combat (data/kungfu/*.json, docs/kungfu.md): the pieces techniques
## are built from, tricks, answers and how Great Beasts give themselves away.

const DIR := "res://data/kungfu/"
static var _files := {}
static var _index := {}


static func file(name: String) -> Dictionary:
	if not _files.has(name):
		_files[name] = JSON.parse_string(FileAccess.get_file_as_string(DIR + name + ".json"))
	return _files[name]


static func rows(list: String, source := "pieces") -> Array:
	return file(source)[list]


static func row(list: String, id: String, source := "pieces") -> Dictionary:
	var key := source + "/" + list
	if not _index.has(key):
		_index[key] = {}
		for r in file(source)[list]:
			_index[key][r.id] = r
	return _index[key].get(id, {})


static func trick(id: String) -> Dictionary:
	return row("tricks", id, "tricks")


static func answer(id: String) -> Dictionary:
	return row("answers", id, "answers")


## Do these facts allow this? ("!x" means x must not be so.)
static func allows(when: Array, facts: Dictionary) -> bool:
	for w in when:
		if str(w).begins_with("!"):
			if facts.has(str(w).substr(1)):
				return false
		elif not facts.has(w):
			return false
	return true


## Points for and against, from a {fact: points} pair of tables.
static func weigh(r: Dictionary, facts: Dictionary) -> float:
	var n := 0.0
	for k in r.get("good", {}):
		if facts.has(k):
			n += float(r.good[k])
	for k in r.get("bad", {}):
		if facts.has(k):
			n -= float(r.bad[k])
	return n
