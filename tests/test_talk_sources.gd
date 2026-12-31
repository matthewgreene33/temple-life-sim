extends "res://tests/lib/talk_case.gd"
## Who saw it, who only heard it, and what the player may be shown.
const Provenance = preload("res://scripts/talk/provenance.gd")
const UnitSheet = preload("res://scripts/ui/unit_sheet.gd")


func _salted(src: String, via := "") -> Dictionary:
	var out := {"p": "did", "who": friend.id, "what": "theft", "to": n.id, "src": src}
	if via != "":
		out.via = via
	return out


func _told_player(claim: Dictionary) -> Dictionary:
	talk()
	p.rel_to(n.id).affection = 0.9
	c.say(n, p, one({"i": "inform", "claim": claim, "secret": true}), c.active)
	return c.facts.held(p, claim)


func test_hearing_a_witness_does_not_make_you_one() -> void:
	var b := _told_player(_salted("saw"))
	assert_false(b.is_empty(), "believed")
	assert_false("own eyes" in s.minds.rumour_text(b), s.minds.rumour_text(b))
	var h: Dictionary = Provenance.of(s, b, p)
	assert_eq(int(h.saw), n.id)
	assert_eq(h.chain.size(), 1)
	assert_true(h.quiet)
	var known: Dictionary = c.facts.known(p).filter(func(k): return k.who == friend.id)[0]
	assert_eq(known.src, "told:%d" % n.id)
	assert_eq(known.via, "saw")
	assert_true(c.facts.is_lie(p, _salted("saw")), "saying you saw it yourself is a lie")
	var page: String = UnitSheet.tabs(s, p, true)[3][1]
	assert_true(("%s told you" % n.short_name()) in page and "They say they saw it" in page, page)


func test_the_chain_grows_with_every_mouth() -> void:
	var b := _told_player(_salted("saw"))
	var third: Dictionary = Provenance.passed(s, p, b, 0.6)
	assert_eq(third.chain.map(func(l): return [int(l.id), l.said]), [[n.id, "saw"], [p.id, "told"]])
	assert_eq(int(third.saw), n.id)
	var second_hand := _told_player(_salted("told:%d" % p.id, "told"))
	assert_true(second_hand.has("how"))


func test_your_own_page_never_says_what_is_false() -> void:
	var b := _told_player(_salted("saw"))
	b.truth = false
	for part in UnitSheet.tabs(s, p, true) + UnitSheet.known_tabs(s.ui.inspect, friend) if s.ui != null else UnitSheet.tabs(s, p, true):
		assert_false("(false)" in part[1], part[1])
	c.finish()
	assert_false(s.feed.any(func(e): return "(not true)" in str(e.text)), "the talk log keeps quiet too")


func test_all_seeing_still_says_what_is_false() -> void:
	_told_player(_salted("saw")).truth = false
	c.finish()
	s.mode.set_watch(true)
	s.set_all_seeing(true)
	assert_true("(false)" in UnitSheet.tabs(s, p, true)[3][1])


func test_seeing_it_later_replaces_the_hearsay() -> void:
	var a := {"id": "x", "rumour": {}, "secret": false, "forbidden": false}
	s.minds.add_rumour(p, friend, a, null, "heard from " + n.short_name())
	var b: Dictionary = p.mind.beliefs.values().back()
	assert_eq(Provenance.teller(s, b, p), n.id)
	s.minds.add_rumour(p, friend, a, null, "saw it")
	assert_eq(int(Provenance.of(s, b, p).saw), p.id)


func test_the_elder_weighs_hearsay_less_than_a_witness() -> void:
	var elder = s.cast.filter(func(d): return s.word.is_authority(d) and d != p)[0]
	for pair in [[friend, elder], [elder, friend]]:
		pair[0].rel_to(pair[1].id).merge({"respect": 0.2, "affection": 0.0, "grudge": 0.0}, true)
	var inc := {"witnesses": [], "false": false}
	assert_true(s.word._believes_denial(elder, friend, inc, Provenance.told(s, n, _salted("told:%d" % p.id), 1.0, false)))
	assert_false(s.word._believes_denial(elder, friend, inc, Provenance.told(s, n, _salted("saw"), 1.0, false)))
