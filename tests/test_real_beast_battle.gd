extends "res://tests/lib/test_case.gd"
## The real Great Beast in the battle view (battle_sim_screen.gd open_real_beast_fight), and the
## ready-made new-art serpents a Season's first beasts wear (season_beasts.gd starters).

const H := preload("res://tests/lib/sim_harness.gd")
const SeasonBeasts := preload("res://scripts/season_beasts.gd")
const CustomMonsters := preload("res://scripts/custom_monsters.gd")
const D := preload("res://scripts/beast_data.gd")


func test_starter_serpents_ship_with_art() -> void:
	var st: Array = SeasonBeasts.starters(4242)
	assert_true(st.size() >= 2, "the game ships ready-made new-art serpents")
	var seeds := {}
	for g in st:
		assert_eq(str(g["base"]), "serpent", "%s is a serpent" % g["id"])
		assert_true(CustomMonsters.has_sheet(str(g["art"])), "%s has its rendered sheet" % g["id"])
		seeds[int(g["seed"])] = true
	assert_eq(seeds.size(), st.size(), "each has its own seed")
	assert_ne(int(SeasonBeasts.starters(4243)[0]["seed"]), int(st[0]["seed"]), "a different Season makes a different beast of the same art")


func test_first_beast_is_a_small_new_art_serpent_even_after_loading() -> void:
	var sim = H.start(tree, 4242)
	if sim == null:
		fail("main scene did not start")
		return
	var enc = sim.combat._get_encounter()
	var spec: Dictionary = enc._choose_next()
	var b = enc._build(spec)
	assert_true(b.custom, "the first beast is a rendered one, not the old drawing")
	assert_eq(b.base_id, "serpent", "and a serpent, so players learn the shape")
	assert_true(CustomMonsters.has_sheet(b.art_dir), "drawn from its sheet")
	assert_eq(b.size_id, D.SIZES.keys()[0], "small")
	var seed_value: int = b.seed_value
	var title: String = b.title
	b.free()
	# A loaded save rebuilds it from its seed alone.
	enc.customs.clear()
	var again = enc._build({"seed": seed_value})
	assert_true(again.custom and again.title == title, "the same beast after loading")
	again.free()
	H.stop(sim)


func test_a_later_serpent_wears_new_art_while_the_season_renders() -> void:
	var sim = H.start(tree, 4244)
	if sim == null:
		fail("main scene did not start")
		return
	sim.beasts_seen = 1
	var enc = sim.combat._get_encounter()
	var old_serpents := 0
	for i in 30:
		var spec: Dictionary = enc._choose_next()
		var b = enc._build(spec)
		if b.base_id == "serpent" and not b.custom:
			old_serpents += 1
		b.free()
	# Once every starter has come, later serpents fall back to the old drawing.
	assert_true(old_serpents <= 30 - SeasonBeasts.starters(4244).size(), "starters are used before the old serpent drawing")
	H.stop(sim)


func _real_fight(sim):
	sim.combat.summon_beast()
	var beast = sim.combat.beast
	var me = sim.cast[0]
	me.tile = beast.tile
	var bs = sim.battle_sim
	bs.open_real_beast_fight(beast, [me])
	return [bs, beast, me]


func test_fighting_the_real_beast_opens_the_battle_view_and_a_kill_counts() -> void:
	var sim = H.start(tree, 4250)
	if sim == null:
		fail("main scene did not start")
		return
	var r = _real_fight(sim)
	var bs = r[0]
	var beast = r[1]
	var me = r[2]
	assert_true(bs.visible and bs.is_real(), "the battle view is open on the real beast")
	assert_eq(sim.speed_index, 0, "the battle takes over from the frame clock")
	var bf = null
	for f in bs.battle.fighters:
		if f.kind == "beast":
			bf = f
	assert_not_null(bf, "the beast is in the fight")
	assert_eq(bf.name, beast.beast_name, "the same beast, by name")
	assert_false(bf.src == beast, "the temple's beast is not taken onto the stage")
	assert_eq(str(bs.battle.mode), "hunt", "a real beast fight is to the death")
	bf.dealt = 0.0
	for f in bs.battle.fighters:
		if f.kind == "disciple":
			f.dealt = 50.0
	bf.hp = 0.0
	bs.battle.kill(bf, "")
	bs.battle.check_end()
	bs._unhandled_input(_esc())
	assert_false(bs.visible, "Esc goes back once it is over")
	assert_eq(beast.state, "slain", "the beast is slain in the Season too")
	assert_true(beast.attackers.has(me.id), "and you are one of its heroes")
	H.stop(sim)


func test_a_beaten_side_carries_its_wounds_back() -> void:
	var sim = H.start(tree, 4251)
	if sim == null:
		fail("main scene did not start")
		return
	var r = _real_fight(sim)
	var bs = r[0]
	var beast = r[1]
	var me = r[2]
	for f in bs.battle.fighters:
		if f.kind == "disciple":
			f.hp = 0.0
			bs.battle.out_of(f, "down", "")
	bs.battle.check_end()
	bs.close()
	assert_true(me.is_down(), "a disciple down in the fight is Down in the temple")
	assert_eq(beast.state, "hunting", "the beast is still loose")
	H.stop(sim)


func test_others_who_attack_the_beast_join_mid_fight() -> void:
	var sim = H.start(tree, 4252)
	if sim == null:
		fail("main scene did not start")
		return
	sim.combat.summon_beast()
	var beast = sim.combat.beast
	var me = sim.cast[0]
	var friend = sim.cast[1]
	me.tile = beast.tile
	friend.tile = beast.tile + Vector2i(8, 0)
	friend.goal_key = "fight_beast"
	var bs = sim.battle_sim
	bs.open_real_beast_fight(beast, [me])
	var before: int = bs.battle.side("ally").size()
	assert_false(bs.battle.fighters.any(func(f): return f.who == friend), "not there at the start")
	bs.need = {}
	bs._beat = {}
	bs.battle.minute = 5
	bs._join_arrivals()
	assert_eq(bs.battle.side("ally").size(), before, "elapsed time cannot move a reinforcement")
	friend._abort()
	friend.tile = beast.tile
	friend.activity = "fight_beast"
	friend.activity_left = 2.0
	bs._join_arrivals()
	assert_true(bs.battle.fighters.any(func(f): return f.who == friend and f.side == "ally"), "runs in and joins your side")
	assert_gte(bs.battle.side("ally").size(), before + 1, "one more on your side")
	var n: int = bs.setup["allies"].size() + bs.setup["enemies"].size()
	assert_eq(bs.battle.fighters.size(), n, "setup and fighters stay in step")
	bs.close()
	H.stop(sim)


func test_npc_duels_and_spars_are_atb_battles() -> void:
	var sim = H.start(tree, 4260)
	if sim == null:
		fail("main scene did not start")
		return
	var a = sim.cast[2]
	var b = sim.cast[3]
	var ev := {"id": "duel_t", "a": a.id, "b": b.id, "kind": "duel"}
	sim.combat.start_fight("duel", a, b, ev)
	var f: Dictionary = sim.combat.fights[0]
	assert_true(f.has("atb"), "the duel is an ATB battle")
	var lb = f["atb"]
	assert_eq(lb.battle.fighters.size(), 2, "the two duellists")
	var h0: float = a.health() + b.health()
	for i in 80:
		if not sim.combat.fights.has(f):
			break
		sim.combat._fight_round(f)
	assert_false(sim.combat.fights.has(f), "the duel ends")
	assert_true(ev.get("resolved", false), "and is resolved")
	assert_true(a.health() + b.health() < h0, "blows landed on the real duellists")
	assert_true(a.fight == null and b.fight == null, "both leave the fight")
	H.stop(sim)


func test_npc_beast_fights_are_one_atb_battle_people_join() -> void:
	var sim = H.start(tree, 4261)
	if sim == null:
		fail("main scene did not start")
		return
	var c = sim.combat
	c.summon_beast()
	var beast = c.beast
	var fighters: Array = [sim.cast[1], sim.cast[2]]
	c._beast_battle_minute([fighters[0]])
	assert_not_null(c.beast_battle, "fighting the beast starts a battle")
	assert_true(c.beast_battle.has(beast) and c.beast_battle.has(fighters[0]), "with the beast and the first fighter")
	c._beast_battle_minute(fighters)
	assert_true(c.beast_battle.has(fighters[1]), "a second disciple joins the same battle")
	var hb: float = beast.health()
	var hd: float = fighters[0].health() + fighters[1].health()
	for i in 40:
		if c.beast_battle == null or c.beast_battle.over():
			break
		c._beast_battle_minute(fighters.filter(func(d): return not d.is_down()))
	assert_true(beast.health() < hb or fighters[0].health() + fighters[1].health() < hd, "blows reach the real beast or people")
	H.stop(sim)


func _esc() -> InputEventKey:
	var k := InputEventKey.new()
	k.keycode = KEY_ESCAPE
	k.pressed = true
	return k


func test_a_beast_in_a_battle_goes_after_the_one_it_is_angry_with() -> void:
	var sim = H.start(tree, 4271)
	if sim == null:
		fail("main scene did not start")
		return
	var c = sim.combat
	c.summon_beast()
	var beast = c.beast
	if beast.brain == null:
		fail("the beast has no mind")
		H.stop(sim)
		return
	var fighters: Array = [sim.cast[1], sim.cast[2], sim.cast[3]]
	c._beast_battle_minute(fighters)
	beast.brain.angry_at = fighters[2].id
	c.beast_battle._aim_beasts()
	var bf = c.beast_battle.fighter_of(beast)
	assert_eq(bf.prefer, c.beast_battle.fighter_of(fighters[2]), "the beast's grudge carries into the battle")
	var picked := 0
	for i in 20:
		var choice: Dictionary = c.beast_battle.battle.ai_choice(bf)
		if choice.get("target") == bf.prefer:
			picked += 1
	assert_eq(picked, 20, "it goes after that person every time")
	H.stop(sim)

func test_severed_eye_stays_severed_across_new_battle() -> void:
	var sim = H.start(tree, 4250)
	var r = _real_fight(sim)
	var bs = r[0]
	var beast = r[1]
	var bf = bs.battle.fighters.filter(func(f): return f.kind == "beast").front()
	var part: Dictionary = bf.parts.filter(func(p): return p.kind == "eye").front()
	var key: String = part.key
	part.crippled = true
	part.severed = true
	part.hp = 0.0
	bs.battle.out_of(bf,"fled","")
	bs.battle.check_end()
	bs.close()
	assert_true(beast.parts.any(func(p): return p.kind == "eye" and p.get("severed",false)))
	bs.open_real_beast_fight(beast,[r[2]])
	bf = bs.battle.fighters.filter(func(f): return f.kind == "beast").front()
	part = bf.parts.filter(func(p): return p.key == key).front()
	assert_true(part.severed,"the same eye is not just crippled again")
	assert_eq(part.hp,0.0)
	assert_false(bs.battle.severable(bf).has(part))
	H.stop(sim)


func test_live_severed_trophy_drops_once_before_fight_ends() -> void:
	var sim = H.start(tree,4250)
	var r = _real_fight(sim)
	var bs = r[0]
	var beast = r[1]
	var me = r[2]
	var bf = bs.battle.fighters.filter(func(f):return f.kind=="beast").front()
	var att = bs.battle.fighters.filter(func(f):return f.kind=="disciple").front()
	var tails: Array=bf.parts.filter(func(p):return p.kind=="tail")
	assert_false(tails.is_empty(),"the serpent has a tail")
	if tails.is_empty():
		H.stop(sim)
		return
	var p: Dictionary=tails.front()
	p.crippled=true
	p.hp=0.0
	var before: int=sim.items.size()
	bs.battle.sever(att,bf,p)
	bs._sync_beast_parts()
	assert_eq(sim.items.size(),before+1,"the actual part becomes a real trophy")
	bs._sync_beast_parts()
	assert_eq(sim.items.size(),before+1,"repeated sync cannot duplicate the same sever")
	assert_true(bs.visible,"fight remains open")
	var it: Dictionary=sim.items.back()
	assert_eq(it.owner,me.id)
	assert_eq(it.location,"on the ground")
	var tile: Vector2i=beast.tile
	var entries: Array=sim.gear.ground_at(tile).filter(func(e):return e.get("valuable",{})==it)
	assert_eq(entries.size(),1)
	if not entries.is_empty():
		var bystander=sim.cast[1]
		bystander.tile=tile
		assert_true(sim.gear.pick_up(bystander,tile,entries[0].uid).ok,"noncombatant can pick it up")
		assert_eq(bystander.carrying,it)
		assert_eq(sim.item_world.get_item(it.item_id).holder,sim.item_world.pouch_of(bystander.id))
		assert_eq(beast.brain._trophy_site(it).carrier,bystander.id,"beast scents the actual carrier, not the awarded owner")
	H.stop(sim)


func test_npc_only_sever_persists_and_drops_physical_trophy() -> void:
	var sim=H.start(tree,4250)
	var c=sim.combat
	c.summon_beast()
	var beast=c.beast
	var npc=sim.cast[1]
	c._beast_battle_minute([npc])
	var live=c.beast_battle
	var bf=live.fighter_of(beast)
	var att=live.fighter_of(npc)
	var tails: Array=bf.parts.filter(func(p):return p.kind=="tail" and not p.severed)
	assert_false(tails.is_empty())
	if tails.is_empty():
		H.stop(sim)
		return
	var p: Dictionary=tails.front()
	p.crippled=true
	p.hp=0.0
	var before: int=sim.items.size()
	live.battle.sever(att,bf,p)
	live.sync()
	c.encounter.process_severed(beast)
	assert_eq(sim.items.size(),before+1)
	assert_eq(sim.items.back().owner,npc.id)
	assert_eq(sim.items.back().location,"on the ground")
	assert_true(beast.parts.any(func(part):return part.kind=="tail" and part.get("severed",false)))
	live.sync()
	c.encounter.process_severed(beast)
	assert_eq(sim.items.size(),before+1,"NPC-only sync does not recreate a detached part")
	H.stop(sim)
