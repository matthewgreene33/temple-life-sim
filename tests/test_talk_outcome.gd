extends "res://tests/lib/talk_case.gd"
## What came of a conversation, as the feed tells it when the talk is over.


func _last() -> Dictionary:
	var rows: Array = s.feed.filter(func(e): return e.has("talk"))
	return {} if rows.is_empty() else rows.back()


func test_the_feed_says_what_changed_and_why() -> void:
	talk()
	var before: float = float(n.rel_to(p.id).affection)
	c.say(p, n, one({"i": "insult", "name": c.answers.insult(n)}), c.active)
	var moved: float = float(n.rel_to(p.id).affection) - before
	c.finish()
	assert_true(moved < 0.0, "an insult hurts")
	var e := _last()
	assert_eq(e.talk, [p.id, n.id], "both are named")
	assert_true(e.text.contains("likes %s less (%+.2f)" % [p.short_name(), moved]), e.text)
	assert_true(e.text.contains("resents"), "the grudge shows too")
	assert_true(c.outcome.notes.is_empty(), "nothing is kept once it is written")


func test_the_feed_says_what_they_learned() -> void:
	talk()
	c.say(p, n, one({"i": "chat", "subject": "frogs", "think": {"k": "is", "v": "honest"}}), c.active)
	c.finish()
	assert_true(_last().text.contains("%s[/url] learned: %s said “" % [n.short_name(), p.short_name()]), _last().text)


func test_facts_read_as_plain_sentences() -> void:
	talk()
	c.say(p, n, one({"i": "inform", "claim": {"p": "likes", "who": p.id, "what": "frogs"}}), c.active)
	c.finish()
	assert_true(_last().text.contains("%s likes frogs" % p.short_name()), _last().text)


func test_a_talk_with_nothing_said_leaves_no_entry() -> void:
	talk()
	c.finish()
	assert_true(_last().is_empty(), "nothing happened, so nothing is written")


func test_whose_talks_are_shown_is_a_choice() -> void:
	var settings = preload("res://scripts/ui/title/settings.gd")
	var was: int = settings.talk_results
	var mine := {"text": "", "public": false, "talk": [p.id, n.id]}
	var theirs := {"text": "", "public": false, "talk": [friend.id, n.id]}
	var seen := []
	for i in 3:
		settings.talk_results = i
		seen.append([s.mode.entry_visible(mine), s.mode.entry_visible(theirs)])
	settings.talk_results = was
	assert_eq(seen, [[false, false], [true, false], [true, true]])


## Watching must not touch anything that a save has to reproduce.
func test_the_numbering_of_real_events_is_left_alone() -> void:
	talk()
	c.say(p, n, one({"i": "chat", "subject": "frogs", "think": {"k": "is", "v": "honest"}}), c.active)
	var count: int = s._feed_n
	c.finish()
	assert_eq(s._feed_n, count)
	assert_true(_last().n < 0, "a number of its own")
