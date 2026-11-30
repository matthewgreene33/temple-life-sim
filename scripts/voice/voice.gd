extends RefCounted
## The house voice: charmingly poor translation, generated from templates kept as data.
##
## Everything the game says in its own voice (barks, notices, names, divination poems,
## UI toasts, the Chronicle) lives as JSON in res://data/voice/. This script only knows
## how to load those tables, pick from them and fill them in. Writers can add lines
## without touching code.
##
## Template syntax (works in every table):
##   {name}          a value from the subs Dictionary (from the caller)
##   {name.cap}      ...with the first letter capitalised (.upper, .lower also work)
##   {name|word}     ...or "word" when the caller did not pass that value
##   #symbol#        expand a random entry of the grammar table in core.json
##   #names.blade#   expand a random entry of any table, by dotted path
##   #symbol.cap#    modifiers work on symbols too (.cap, .upper, .lower, .s for a broken plural)
##   ~(a|b|c)        inline choice, one picked at random
## Table entries can be plain strings, or {"t": "text", "w": 3} for a weighted entry.
##
## mangle() is the other half: it takes clean English and breaks it, using the rules
## in core.json "mangle". Use it for text built from game data rather than templates
## (for example a sentence a system assembled), so it still sounds like the house voice.
##
## Usage:
##   const Voice = preload("res://scripts/voice/voice.gd")
##   Voice.say(rng, "barks.wake")
##   Voice.say(rng, "notices.lost.text", {"item": "bowl", "owner": "Brother Wen"})
##   Voice.make_name(rng, "blade")
##   Voice.mangle(rng, "The bell will ring when the incense has finished.")
##   Voice.ui("menu.new_season")

const DATA_DIR := "res://data/voice/"
const FILES := ["core", "barks", "notices", "names", "divination", "ui", "chronicle"]
const MAX_DEPTH := 12

static var _data: Dictionary = {}
static var _loaded := false
static var _rules: Array = []          # compiled mangle rules: {re: RegEx, to: Array, p: float}
static var _fallback_rng: RandomNumberGenerator


# ---------------------------------------------------------------- loading

static func ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	_data = {}
	for f in FILES:
		var path: String = DATA_DIR + f + ".json"
		if not FileAccess.file_exists(path):
			push_warning("Voice: missing %s" % path)
			continue
		var txt := FileAccess.get_file_as_string(path)
		var parsed = JSON.parse_string(txt)
		if typeof(parsed) != TYPE_DICTIONARY:
			push_error("Voice: %s is not a JSON object (check for a trailing comma)" % path)
			continue
		_data[f] = parsed
	_compile_rules()


## Drop the cache so edited JSON is picked up (handy from a debug key).
static func reload() -> void:
	_loaded = false
	ensure_loaded()


static func _compile_rules() -> void:
	_rules.clear()
	var core: Dictionary = _data.get("core", {})
	for r in core.get("mangle", []):
		var re := RegEx.new()
		if re.compile(str(r.get("re", ""))) != OK:
			push_warning("Voice: bad mangle regex %s" % r.get("re", ""))
			continue
		var to = r.get("to", [""])
		if typeof(to) != TYPE_ARRAY:
			to = [to]
		_rules.append({"re": re, "to": to, "p": float(r.get("p", 1.0)), "id": str(r.get("id", ""))})


static func _rng(rng: RandomNumberGenerator) -> RandomNumberGenerator:
	if rng != null:
		return rng
	if _fallback_rng == null:
		_fallback_rng = RandomNumberGenerator.new()
		_fallback_rng.randomize()
	return _fallback_rng


# ---------------------------------------------------------------- tables

## Look up a table by dotted path: "barks.wake", "notices.lost.text", "core.grammar.food".
## A path with no file prefix is looked up in core.grammar first.
static func table(path: String):
	ensure_loaded()
	var parts := path.split(".")
	var node = _data
	if not _data.has(parts[0]):
		node = _data.get("core", {}).get("grammar", {})
	for p in parts:
		if typeof(node) != TYPE_DICTIONARY or not node.has(p):
			return null
		node = node[p]
	return node


static func has(path: String) -> bool:
	return table(path) != null


## A random raw entry (unexpanded) from an array table, honouring weights.
static func pick_raw(rng: RandomNumberGenerator, path: String) -> String:
	return _choose(_rng(rng), table(path))


static func _choose(rng: RandomNumberGenerator, options) -> String:
	if options == null:
		return ""
	if typeof(options) == TYPE_STRING:
		return options
	if typeof(options) == TYPE_DICTIONARY:
		return str(options.get("t", ""))
	if typeof(options) != TYPE_ARRAY or options.is_empty():
		return ""
	var total := 0.0
	for o in options:
		total += _weight(o)
	var x := rng.randf() * total
	for o in options:
		x -= _weight(o)
		if x <= 0.0:
			return o if typeof(o) == TYPE_STRING else str(o.get("t", ""))
	var last = options[options.size() - 1]
	return last if typeof(last) == TYPE_STRING else str(last.get("t", ""))


static func _weight(o) -> float:
	if typeof(o) == TYPE_DICTIONARY:
		return float(o.get("w", 1.0))
	return 1.0


# ---------------------------------------------------------------- saying things

## Pick a template from a table and fill it in. Missing tables give "..." so a typo
## shows up on screen instead of crashing the simulation.
static func say(rng: RandomNumberGenerator, path: String, subs: Dictionary = {}) -> String:
	var t = table(path)
	if t == null:
		push_warning("Voice: no table '%s'" % path)
		return "..."
	return expand(rng, _choose(_rng(rng), t), subs)


## Like say(), but falls back to a second table when the first is missing or empty.
static func say_or(rng: RandomNumberGenerator, path: String, fallback: String, subs: Dictionary = {}) -> String:
	var t = table(path)
	if t == null or (typeof(t) == TYPE_ARRAY and t.is_empty()):
		return say(rng, fallback, subs)
	return say(rng, path, subs)


## Fill in a template string.
static func expand(rng: RandomNumberGenerator, tpl: String, subs: Dictionary = {}, depth: int = 0) -> String:
	rng = _rng(rng)
	var s := tpl
	if depth > MAX_DEPTH:
		return s
	s = _expand_choices(rng, s)
	s = _expand_symbols(rng, s, subs, depth)
	s = _expand_vars(s, subs)
	return s


static func _expand_choices(rng: RandomNumberGenerator, s: String) -> String:
	# ~(a|b|c), innermost first so choices can nest.
	var guard := 0
	while guard < 64:
		guard += 1
		var start := s.rfind("~(")
		if start < 0:
			break
		var end := s.find(")", start)
		if end < 0:
			break
		var opts := s.substr(start + 2, end - start - 2).split("|")
		var pick: String = opts[rng.randi_range(0, opts.size() - 1)]
		s = s.substr(0, start) + pick + s.substr(end + 1)
	return s


static func _expand_symbols(rng: RandomNumberGenerator, s: String, subs: Dictionary, depth: int) -> String:
	var out := ""
	var i := 0
	while i < s.length():
		var c := s[i]
		if c == "#":
			var j := s.find("#", i + 1)
			if j > i + 1:
				var key := s.substr(i + 1, j - i - 1)
				if _looks_like_symbol(key):
					out += _symbol(rng, key, subs, depth)
					i = j + 1
					continue
		out += c
		i += 1
	return out


static func _looks_like_symbol(key: String) -> bool:
	if key.is_empty() or key.length() > 48:
		return false
	for ch in key:
		if not (ch == "_" or ch == "." or (ch >= "a" and ch <= "z") or (ch >= "A" and ch <= "Z") or (ch >= "0" and ch <= "9")):
			return false
	return true


static func _symbol(rng: RandomNumberGenerator, key: String, subs: Dictionary, depth: int) -> String:
	var mods: Array = []
	var path := key
	# Peel modifiers off the end (#food.cap#, #names.beast_adj.upper#).
	while true:
		var dot := path.rfind(".")
		if dot < 0:
			break
		var tail := path.substr(dot + 1)
		if tail in ["cap", "upper", "lower", "s", "title"]:
			mods.push_front(tail)
			path = path.substr(0, dot)
		else:
			break
	var t = table(path)
	if t == null:
		return "#" + key + "#"
	var v := expand(rng, _choose(rng, t), subs, depth + 1)
	return _apply_mods(v, mods)


static func _expand_vars(s: String, subs: Dictionary) -> String:
	if s.find("{") < 0:
		return s
	var out := ""
	var i := 0
	while i < s.length():
		var c := s[i]
		if c == "{":
			var j := s.find("}", i + 1)
			if j > i:
				var key := s.substr(i + 1, j - i - 1)
				var fallback := ""
				var has_fallback := false
				var bar := key.find("|")
				if bar >= 0:
					fallback = key.substr(bar + 1)
					key = key.substr(0, bar)
					has_fallback = true
				var mods: Array = []
				var parts := key.split(".")
				var name: String = parts[0]
				for k in range(1, parts.size()):
					mods.append(parts[k])
				if subs.has(name):
					out += _apply_mods(str(subs[name]), mods)
					i = j + 1
					continue
				if has_fallback:
					out += _apply_mods(fallback, mods)
					i = j + 1
					continue
		out += c
		i += 1
	return out


static func _apply_mods(v: String, mods: Array) -> String:
	for m in mods:
		match m:
			"cap":
				v = cap(v)
			"upper":
				v = v.to_upper()
			"lower":
				v = v.to_lower()
			"title":
				var words := v.split(" ")
				for w in words.size():
					words[w] = cap(words[w])
				v = " ".join(words)
			"s":
				v = broken_plural(v)
	return v


static func cap(v: String) -> String:
	if v.is_empty():
		return v
	return v[0].to_upper() + v.substr(1)


## Plurals the house way: mostly right, sometimes "sheeps", sometimes "many fish".
static func broken_plural(v: String) -> String:
	if v.ends_with("s") or v.ends_with("x") or v.ends_with("ch") or v.ends_with("sh"):
		return v + "es"
	if v.ends_with("y") and v.length() > 1 and not ("aeiou".contains(v[v.length() - 2])):
		return v.substr(0, v.length() - 1) + "ies"
	return v + "s"


# ---------------------------------------------------------------- mangling clean English

## Break clean English into the house voice. strength 0..1 scales how often each rule fires.
static func mangle(rng: RandomNumberGenerator, text: String, strength: float = 1.0) -> String:
	ensure_loaded()
	rng = _rng(rng)
	var s := text
	for r in _rules:
		s = _apply_rule(rng, s, r, clampf(float(r["p"]) * strength, 0.0, 1.0))
	return s


static func _apply_rule(rng: RandomNumberGenerator, s: String, r: Dictionary, p: float) -> String:
	if p <= 0.0:
		return s
	var re: RegEx = r["re"]
	var matches := re.search_all(s)
	if matches.is_empty():
		return s
	var out := ""
	var last := 0
	for m in matches:
		out += s.substr(last, m.get_start() - last)
		var original := m.get_string()
		if rng.randf() < p:
			var rep: String = str(r["to"][rng.randi_range(0, r["to"].size() - 1)])
			# $1..$9 groups
			for g in range(m.get_group_count(), 0, -1):
				rep = rep.replace("$%d" % g, m.get_string(g))
			if not original.is_empty() and original[0] == original[0].to_upper() and original[0] != original[0].to_lower():
				rep = cap(rep)
			out += rep
		else:
			out += original
		last = m.get_end()
	out += s.substr(last)
	return out


# ---------------------------------------------------------------- convenience front doors

## A bark (a short line someone says out loud). Kinds live in barks.json.
static func bark(rng: RandomNumberGenerator, kind: String, subs: Dictionary = {}) -> String:
	return say(rng, "barks." + kind, subs)


## A generated name. Kinds: blade, beast, season, technique, dharma, sect, pill, manual,
## place, epithet, horse, cat, relic. See names.json "patterns".
static func make_name(rng: RandomNumberGenerator, kind: String, subs: Dictionary = {}) -> String:
	return say(rng, "names.patterns." + kind, subs)


## A notice for the board: {kind, title, by, text}. Kinds live in notices.json.
static func notice(rng: RandomNumberGenerator, kind: String, subs: Dictionary = {}, by: String = "") -> Dictionary:
	var title := say_or(rng, "notices.%s.title" % kind, "notices.generic.title", subs)
	var text := say_or(rng, "notices.%s.text" % kind, "notices.generic.text", subs)
	if has("notices.%s.footer" % kind):
		text += " " + say(rng, "notices.%s.footer" % kind, subs)
	if by == "":
		by = say_or(rng, "notices.%s.by" % kind, "notices.generic.by", subs)
	return {"kind": kind, "title": title, "by": by, "text": text}


## A fixed UI string (labels, buttons). Arrays pick at random (toasts, tips, empty states).
static func ui(path: String, subs: Dictionary = {}, rng: RandomNumberGenerator = null) -> String:
	var t = table("ui." + path)
	if t == null:
		return path
	if typeof(t) == TYPE_STRING:
		return expand(rng, t, subs)
	return say(rng, "ui." + path, subs)


## A one-line loading-screen style tip.
static func tip(rng: RandomNumberGenerator) -> String:
	return say(rng, "ui.tips")
