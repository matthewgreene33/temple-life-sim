extends "res://tests/lib/test_case.gd"
## The house voice (data/voice/*.json) and the Chronicle scroll.

const H := preload("res://tests/lib/sim_harness.gd")
const Voice := preload("res://scripts/voice/voice.gd")
const Divination := preload("res://scripts/voice/divination.gd")
const Archive := preload("res://scripts/chronicle/chronicle_archive.gd")
const Paper := preload("res://scripts/chronicle/scroll_paper.gd")


func _rng(s: int) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = s
	return r


func test_every_voice_file_loads() -> void:
	Voice.reload()
	for f in Voice.FILES:
		assert_true(Voice.has(f), "data/voice/%s.json loaded" % f)


## Expand every template in every table many times: no leftover #symbols#, no "..." from missing tables.
func test_all_templates_expand_cleanly() -> void:
	var r := _rng(7)
	var subs := {"focus": "the Great Buddha", "item": "bowl", "mark": "a crane", "owner": "Brother Wen", "reward": 10,
		"beast": "Weeping Snake", "heroes": "Wen, Lan", "challenger": "Wen", "target": "Lan", "when": "today",
		"thief": "Pang", "victim": "Lan", "friend": "Lan", "number": 7, "name": "Wen", "place": "woodshed",
		"time": "Hour of the Monkey", "teacher": "Elder Mo", "topic": "Sweeping", "visitor": "monk", "weather": "rain",
		"deed": "the congee", "drawer": "Wen", "rating": "Great Fortune", "poem": "x", "reading": "y", "season": "Season of Ash",
		"winner": "Wen", "loser": "Lan", "a": "Wen", "b": "Lan", "text": "Something.", "day": 3, "cause": "fire",
		"blame": "Pang", "thefts": 1, "duels": 2, "beasts": 1, "who": "Pang", "title": "a yaoguai", "line": "z", "path": "p",
		"reason": "r", "finder": "Lan", "wound": "cut", "period": "Rat", "days": 3, "when_": ""}
	var checked := 0
	for path in _all_string_tables(Voice.table("barks"), "barks") + _all_string_tables(Voice.table("notices"), "notices") \
			+ _all_string_tables(Voice.table("chronicle"), "chronicle") + _all_string_tables(Voice.table("divination"), "divination") \
			+ _all_string_tables(Voice.table("names.patterns"), "names.patterns") + _all_string_tables(Voice.table("ui"), "ui"):
		for i in 6:
			var line := Voice.say(r, path, subs)
			checked += 1
			if line == "..." and not path.ends_with("default"):
				fail("table %s gave '...'" % path)
			var leftover := RegEx.create_from_string("#[A-Za-z_.]+#").search(line)
			if leftover != null:
				fail("unexpanded symbol in %s: %s" % [path, line])
			if line.find("~(") >= 0:
				fail("unexpanded choice in %s: %s" % [path, line])
	assert_gte(checked, 600, "templates exercised")


func _all_string_tables(node, prefix: String) -> Array:
	var out: Array = []
	if typeof(node) == TYPE_ARRAY:
		if not node.is_empty() and (typeof(node[0]) == TYPE_STRING or (typeof(node[0]) == TYPE_DICTIONARY and node[0].has("t"))):
			out.append(prefix)
	elif typeof(node) == TYPE_DICTIONARY:
		for k in node.keys():
			if str(k).begins_with("_") or str(k) == "ratings":
				continue
			out.append_array(_all_string_tables(node[k], prefix + "." + str(k)))
	return out


func test_template_syntax() -> void:
	var r := _rng(1)
	assert_eq(Voice.expand(r, "{x.cap} and {y|fallback}", {"x": "hello"}), "Hello and fallback", "vars, mods, fallbacks")
	assert_eq(Voice.expand(r, "~(same|same)"), "same", "inline choice")
	assert_eq(Voice.broken_plural("monk"), "monks", "plural")
	var food := Voice.expand(r, "#food#")
	assert_true(Voice.table("food").has(food), "grammar symbol expands from core.grammar")


func test_mangle_breaks_clean_english() -> void:
	var r := _rng(3)
	var out := Voice.mangle(r, "Please do not run in the hall. Thank you.", 1.0)
	assert_ne(out, "Please do not run in the hall. Thank you.", "mangled")
	assert_true(out.begins_with("Please to") or out.find("not to") >= 0, "house voice: " + out)
	assert_eq(Voice.mangle(r, "Hm.", 1.0), "Hm.", "nothing to break stays the same")


func test_names_are_generated_and_varied() -> void:
	var r := _rng(11)
	for kind in ["blade", "beast", "season", "technique", "dharma", "sect", "pill", "manual", "place", "epithet", "relic"]:
		var seen := {}
		for i in 20:
			var n := Voice.make_name(r, kind)
			assert_true(n.length() > 2 and n.find("#") < 0, "%s name '%s'" % [kind, n])
			seen[n] = true
		assert_gte(seen.size(), 4, "%s names vary" % kind)


func test_divination_poem_follows_hint() -> void:
	var r := _rng(5)
	var beast_lines: Array = []
	for raw in Voice.table("divination.hint.beast"):
		beast_lines.append(Voice.expand(r, raw))
	var hits := 0
	for i in 40:
		var res := Divination.draw(r, ["beast"])
		assert_eq(res["lines"].size(), 4, "four-line poem")
		assert_between(res["number"], 1, Divination.STICKS, "stick number")
		if res["hint"] == "beast":
			hits += 1
			assert_has(beast_lines, res["lines"][1], "hint line comes from the beast table")
	assert_gte(hits, 25, "the stick usually tells the truth")


func test_season_records_moments_and_compiles_scroll() -> void:
	var sim := H.start(tree, 4242)
	assert_not_null(sim.chronicle, "sim has a chronicle")
	H.advance(sim, 3 * 1440)
	var kinds := {}
	for m in sim.chronicle.moments:
		kinds[m["kind"]] = true
	assert_has(kinds, "season_start", "season start recorded")
	assert_has(kinds, "divination", "a fortune stick is drawn each morning")
	assert_has(kinds, "beast_arrives", "the day-2 beast is recorded")
	var has_div_notice: bool = sim.notices.any(func(n): return n.get("kind", "") == "divination")
	assert_true(has_div_notice, "today's stick is pinned on the board")

	# The Season-ending system's shape (hidden villains thread) merges in.
	var data: Dictionary = sim.chronicle.compile({"ending": "ruin", "cause": "the dragon pearl is steal", "blame": "Brother Pang", "day": 4,
		"lives": [{"id": sim.cast[0].id, "fate": "banished"}],
		"hearts": [{"type": "yaoguai", "title": "a fox spirit", "who_name": "Pang", "goals": [{"text": "eat", "done": true}], "exposed": true}],
		"moments": [{"day": 4, "time": "Hour of the Rat", "text": "The Black Banner come over the wall.", "weight": 2.0, "who": [sim.cast[1].id], "kind": "raid"}]})
	assert_between(data["panels"].size(), 3, sim.chronicle.MAX_PANELS, "panel count")
	assert_eq(data["panels"][0]["kind"], "season_start", "scroll opens on the arrival")
	assert_true(data["panels"].any(func(p): return p["kind"] == "raid"), "external moment painted")
	var people: int = sim.cast.size() + H.escort_lives(sim)   # escorts away still get a life
	for id in sim.kin.dead.keys():
		if not sim.cast.any(func(c): return c.id == id):
			people += 1   # the dead get a life on the scroll too
	for a in sim.kin.away:
		if not sim.cast.has(a["d"]) and not sim.kin.dead.has(a["d"].id):
			people += 1   # so do those gone home on leave
	assert_eq(data["lives"].size(), people, "one life per person, the dead included")
	assert_eq(data["lives"].filter(func(l): return l["id"] == sim.cast[0].id)[0]["fate"], "banished", "given fate used")
	assert_eq(data["hearts"][0]["result"], "exposed", "heart result")
	for p in data["panels"]:
		assert_true(str(p["caption"]).length() > 5 and str(p["caption"]).find("{") < 0, "caption filled: " + str(p["caption"]))

	# Archive round trip, and the scroll paper lays out from archived (JSON) data.
	var path := Archive.save(data)
	assert_true(path != "" and FileAccess.file_exists(path), "archived")
	var back := Archive.load_scroll(path)
	assert_eq(back["title"], data["title"], "archive round trip")
	assert_true(Archive.list().any(func(row): return row["path"] == path), "listed in archive")
	var paper = Paper.new()
	tree.root.add_child(paper)
	paper.set_data(back)
	assert_gte(paper.total_width(), 2000.0, "scroll is long")
	await tree.process_frame
	paper.queue_free()
	Archive.delete(path)
	H.stop(sim)


func test_show_opens_and_closes_scroll() -> void:
	var sim := H.start(tree, 77)
	H.advance(sim, 600)
	sim.chronicle.show({"ending": "descent", "day": 1})
	assert_true(sim.chronicle.is_open(), "scroll screen open")
	await tree.process_frame
	await tree.process_frame
	var p: String = sim.chronicle.archived_path
	assert_true(FileAccess.file_exists(p), "show() archives the scroll")
	sim.chronicle.close()
	assert_false(sim.chronicle.is_open(), "closed")
	Archive.delete(p)
	H.stop(sim)
