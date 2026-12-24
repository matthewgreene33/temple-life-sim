## A fight played in the battle view is journaled as its result, so a loaded save (which has
## nobody to play it) comes out the same. In watch mode your own fights run by themselves.
extends "res://tests/lib/test_case.gd"

const H := preload("res://tests/lib/sim_harness.gd")
const SeasonSave := preload("res://scripts/save/season_save.gd")
const SEED := 12


func _frames(n: int) -> void:
	for i in n:
		await tree.process_frame


## Gives the player's fighter a cut and a lost arm, and the other side a beating.
func _rough_up(bs) -> void:
	for f in bs.battle.fighters:
		if f.kind != "disciple":
			continue
		f.injury = f.max_hp * 0.3
		f.blunt = f.max_hp * 0.1
		f.hp = f.max_hp * 0.7
		if f.side == "ally":
			for p in f.parts:
				if p.kind == "arm":
					p.severed = true
					p.crippled = true
					break


func _as_saved(inputs: Array) -> Array:
	return JSON.parse_string(JSON.stringify(inputs))


func test_a_viewed_spar_replays_from_the_journal() -> void:
	var a = H.start(tree, SEED)
	var me = a.mode.player
	var other = a.cast[0] if a.cast[0] != me else a.cast[1]
	a.combat.start_fight("spar", me, other, {})
	await _frames(20)
	var bs = a.battle_sim
	assert_true(bs.is_real(), "your own spar opens the battle view")
	_rough_up(bs)
	bs.battle.result = {"winner": "ally", "minutes": 1, "fled": false}
	bs.close()
	await _frames(2)
	assert_true(me.lost.size() == 1 and me.health() < 1.0, "the live fight left its marks")
	var journal := _as_saved(a.mode.inputs)
	var want := SeasonSave.fingerprint(a)
	var feed := H.plain_feed(a)
	var lost: Array = me.lost.keys()
	var other_id: int = other.id
	H.stop(a)

	var b = H.start(tree, SEED)
	b.replaying = true
	b.mode.begin_replay(journal)
	var me_b = b.mode.player
	b.combat.start_fight("spar", me_b, b.by_id[other_id], {})
	b.mode.end_replay()
	b.replaying = false
	assert_false(b.battle_sim.is_real(), "nothing to play while loading")
	assert_true(me_b.fight == null, "the spar is over")
	assert_eq(me_b.lost.keys(), lost, "the same limb is gone")
	assert_eq(SeasonSave.fingerprint(b), want, "the same Season")
	assert_eq(H.plain_feed(b), feed, "the same news")
	H.stop(b)


func test_your_spar_runs_by_itself_while_watching() -> void:
	var sim = H.start(tree, SEED)
	var me = sim.mode.player
	var other = sim.cast[0] if sim.cast[0] != me else sim.cast[1]
	sim.mode.set_watch(true)
	sim.combat.start_fight("spar", me, other, {})
	await _frames(5)
	assert_false(sim.battle_sim.is_open(), "no battle view in watch mode")
	H.advance(sim, 60)
	assert_true(me.fight == null, "and the spar finishes")
	H.stop(sim)


func test_a_viewed_hunt_replays_from_the_journal() -> void:
	var a = H.start(tree, SEED)
	a.combat.summon_beast()
	var me = a.mode.player
	me.tile = a.combat.beast.tile
	a.battle_sim.open_real_beast_fight(a.combat.beast, [me])
	await _frames(20)
	var bs = a.battle_sim
	_rough_up(bs)
	bs._advance_temple()        # a Season minute passes during the fight
	bs.battle.result = {"winner": "enemy", "minutes": 2, "fled": false}
	bs.close()
	await _frames(2)
	var journal := _as_saved(a.mode.inputs)
	var want := SeasonSave.fingerprint(a)
	var wounds: float = a.combat.beast.health() if a.combat.beast != null else -1.0
	H.stop(a)

	var b = H.start(tree, SEED)
	b.combat.summon_beast()
	b.mode.player.tile = b.combat.beast.tile
	b.replaying = true
	b.mode.begin_replay(journal)
	b._sim_step(1.0)
	b.mode.end_replay()
	b.replaying = false
	assert_true(b.mode.player.fight == null, "the hunt is over")
	assert_eq(b.combat.beast.health() if b.combat.beast != null else -1.0, wounds, "the beast is as hurt")
	assert_eq(SeasonSave.fingerprint(b), want, "the same Season")
	H.stop(b)
