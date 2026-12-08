# Word of wrongdoing (scripts/word.gd): witnesses walk to an Elder, the Elder comes for the
# culprit, and a witness who is stopped on the way never delivers.
extends "res://tests/lib/test_case.gd"

const H := preload("res://tests/lib/sim_harness.gd")


func _to_morning(sim) -> void:
	while sim.minute_of_day() < 540.0 or sim.minute_of_day() > 600.0:
		H.advance(sim, 10)


func _outers(sim) -> Array:
	return sim.cast.filter(func(d): return d.role == "outer" and not d.get("controlled") and not d.gone)


func _honest(d) -> void:
	for k in ["honesty", "piety", "courage"]:
		d.traits[k] = 1.0
	for k in ["greed", "temper"]:
		d.traits[k] = 0.0


func _ruthless(d) -> void:
	for k in ["honesty", "kindness"]:
		d.traits[k] = 0.0
	for k in ["temper", "pride", "courage"]:
		d.traits[k] = 1.0
	d.fighting = 0.95


func test_witness_walks_to_an_elder_who_disciplines_the_culprit() -> void:
	var sim = H.start(tree, 4242)
	sim.mode.set_watch(true)
	_to_morning(sim)
	var o: Array = _outers(sim)
	var culprit = o[0]
	var w = o[1]
	_honest(w)
	culprit.traits["honesty"] = 1.0   # a culprit who will not try to silence anyone
	culprit.traits["kindness"] = 1.0
	sim.word.witness(w, culprit, "property_damage", "smashing a screen")
	assert_true(sim.word.carrying_report(w), "the witness sets off with a report")
	assert_eq(sim.word.stats["delivered"], 0, "nothing reaches an Elder by magic")
	var before: int = sim.law.ledger[culprit.id]["history"].size()
	H.advance(sim, 240)
	assert_gte(sim.word.stats["delivered"], 1, "the report is delivered in person")
	assert_gte(sim.word.stats["judged"], 1, "the Elder came and disciplined the culprit")
	assert_gt_ledger(sim, culprit, before)
	H.stop(sim)


func assert_gt_ledger(sim, d, before: int) -> void:
	assert_true(sim.law.ledger[d.id]["history"].size() > before, "the Ledger records the fault")


func test_killing_the_witness_stops_the_report_but_a_bystander_carries_the_murder() -> void:
	var sim = H.start(tree, 99)
	sim.mode.set_watch(true)
	_to_morning(sim)
	var o: Array = _outers(sim)
	var culprit = o[0]
	var w = o[1]
	var bystander = o[2]
	_honest(w)
	_honest(bystander)
	_ruthless(culprit)
	w.tile = culprit.tile + Vector2i(1, 0) if sim.map.walkable(culprit.tile + Vector2i(1, 0)) else culprit.tile
	bystander.tile = culprit.tile
	sim.word.witness(w, culprit, "arson", "setting a fire in the woodshed")
	assert_true(sim.word.carrying_report(w), "the witness carries it")
	sim.word.kill(culprit, w)
	assert_true(w.dead, "the witness is dead")
	assert_false(sim.word.carrying_report(w), "the dead carry no report")
	# The bystander was standing right there and may or may not have seen it: make sure they did.
	sim.word.witness(bystander, culprit, "murder", "killing %s" % w.short_name(), w)
	assert_true(sim.word.carrying_report(bystander) or sim.word.cases.size() > 0, "the bystander runs too")
	# Keep this the case where the second witness got away. A second murder is a different outcome.
	var elder = sim.word.nearest_authority(bystander, [culprit.id])
	assert_not_null(elder, "the bystander has an Elder they can reach")
	if elder != null:
		bystander._abort()
		bystander.tile = elder.tile
		bystander.think_timer = 0.0
	H.advance(sim, 300)
	assert_gte(sim.word.stats["judged"], 1, "the murderer is disciplined")
	assert_true(culprit.gone or sim.law.sentences.get(culprit.id, []).any(func(p): return p["kind"] == "expel"), "murder means expulsion")
	assert_eq(sim.kin.dead.has(w.id), true, "the death is known to the kin system (ghosts, feuds)")
	H.stop(sim)


func test_a_knocked_out_witness_delivers_nothing() -> void:
	var sim = H.start(tree, 17)
	sim.mode.set_watch(true)
	_to_morning(sim)
	var o: Array = _outers(sim)
	var culprit = o[0]
	var w = o[1]
	_honest(w)
	_ruthless(culprit)
	w.fighting = 0.0
	w.tile = culprit.tile
	sim.word.witness(w, culprit, "theft", "taking a jade pendant")
	var r: String = sim.word.silence(culprit, w, "knock_out")
	assert_eq(r, "knocked_out", "the witness is knocked out")
	assert_false(sim.word.carrying_report(w), "their report is lost")
	H.stop(sim)


func test_bribes_and_threats_can_fail_and_make_new_witnesses() -> void:
	var sim = H.start(tree, 7)
	sim.mode.set_watch(true)
	_to_morning(sim)
	var o: Array = _outers(sim)
	var culprit = o[0]
	var w = o[1]
	_honest(w)
	culprit.coins = 10
	w.tile = culprit.tile
	sim.word.witness(w, culprit, "theft", "taking a hairpin")
	var r: String = sim.word.silence(culprit, w, "bribe")
	assert_eq(r, "refused", "an honest witness refuses the bribe")
	assert_true(sim.word.carrying_report(w), "and still runs")
	assert_eq(sim.word.reports_about(w, culprit).size(), 2, "now carrying the bribe too")
	H.stop(sim)


func test_player_can_be_reported_and_can_report() -> void:
	var sim = H.start(tree, 512)
	_to_morning(sim)
	var p = sim.mode.player
	var o: Array = _outers(sim)
	var w = o[0]
	_honest(w)
	sim.word.witness(w, p, "property_damage", "smashing a lantern")
	assert_true(sim.word.exposed.get(p.id, {}).has(w.id), "the player knows they were seen")
	assert_true(sim.word.carrying_report(w), "the NPC runs for an Elder")
	# The player as witness: they must tell an Elder in person.
	sim.word.witness(p, o[1], "theft", "taking a coin")
	assert_true(sim.word.carrying_report(p), "the player carries a report")
	var elder = sim.word.nearest_authority(p, [o[1].id])
	assert_not_null(elder, "there is an Elder to tell")
	p.tile = elder.tile
	var seen: Array = sim.word.player_seen_of(o[1])
	assert_eq(seen.size(), 1, "the player remembers what they saw")
	assert_eq(sim.word.player_tattle(p, elder, o[1], seen[0]), "taken", "the Elder takes it on")
	assert_false(sim.word.carrying_report(p), "the report is handed over")
	assert_gte(sim.word.stats["delivered"], 1, "delivered")
	H.stop(sim)


func test_tattling_on_something_harmless_goes_nowhere() -> void:
	var sim = H.start(tree, 222)
	_to_morning(sim)
	var p = sim.mode.player
	var o: Array = _outers(sim)
	sim.word.note_player_saw(o[0], "looks at the clouds.")
	sim.word.note_player_saw(o[1], "naps in the Hall instead of dusting.")
	assert_eq(sim.word.player_seen_of(o[1])[0]["offence"], "slack", "napping on duty is recognised")
	var elder = sim.word.nearest_authority(p, [])
	assert_eq(sim.word.player_tattle(p, elder, o[0], sim.word.player_seen_of(o[0])[0]), "not_an_offence", "clouds are no crime")
	assert_eq(sim.word.player_tattle(p, elder, o[1], sim.word.player_seen_of(o[1])[0]), "taken", "slacking is")
	assert_eq(sim.word.player_seen_of(o[1]).size(), 0, "a told thing leaves the list")
	var before: int = sim.law.ledger[o[1].id]["history"].size()
	sim.mode.set_watch(true)
	H.advance(sim, 300)
	assert_true(sim.law.ledger[o[1].id]["history"].size() > before, "the Elder came round to it")
	H.stop(sim)


func test_seasons_run_with_word_of_wrongdoing() -> void:
	var totals := {}
	for seed in [3, 99, 4242]:
		var sim = H.start(tree, seed)
		sim.mode.set_watch(true)
		H.advance(sim, 2 * 1440)
		# Daytime sightings are rare and depend on the Season's luck, so stage one in each Season
		# mid-way: a disciple pockets something with another standing right beside them.
		var thief = sim.cast.filter(func(x): return x.role == "outer" and not x.is_down())[0]
		thief.asleep = false
		var o = sim.cast.filter(func(x): return x != thief and x.role == "outer" and not x.is_down())[0]
		o.asleep = false
		o.tile = thief.tile
		sim.word.saw_deed(thief, "theft", "pocketing a bowl")
		H.advance(sim, 2 * 1440)
		for k in sim.word.stats.keys():
			totals[k] = int(totals.get(k, 0)) + int(sim.word.stats[k])
		H.stop(sim)
	print("word totals: ", totals)
	assert_gte(int(totals["seen"]), 1, "somebody sees something in three Seasons")
