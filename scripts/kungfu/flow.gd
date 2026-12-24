extends RefCounted
## The wuxia layer over one ATB battle (docs/kungfu.md): where everyone stands, footing (Root),
## nerve (Heart), techniques, openings, tricks, answers, and how Great Beasts give themselves away.
## atb_battle.gd still owns the bar, aiming, wounds and endings; it asks this file what the
## situation adds. Players and AI go through the same doors.
##
## An opening has a grade: 1 a hint, 2 a gap, 3 wide open. It is real whether or not anyone has
## noticed it, and lasts until that fighter's next turn.

## The rows of the builder, in the order they read.
const PARTS := ["feet", "hands", "scene", "voice"]
## Plain fights (what the game plays): techniques, openings and injuries, without tricks, footwork
## choices, built responses or feints. A technique thrown again is one the foe has now seen.
const STALE_DMG := 0.2        # damage lost for each earlier use on the same foe in this fight
const STALE_DODGE := 15.0     # and how much easier it gets to slip
const STALE_MEMORY := 2      # only your last two techniques on a foe count, so rotating three costs nothing
const HABIT := 6.0            # lost from the odds each time somebody leans on the same feet or hands again
const FEINT_COST := 12.0      # qi, on top of the technique
const FEINT_DMG := 0.75       # what is left of a blow after half of it went into lying
const FOOLED := 32.0          # answering the lie, or waiting for a lie that never comes
const READ_RIGHT := 15.0
const LEG_STRIKES := ["sweep", "spin_kick", "fly_kick", "leap_cut"]
const LEG_STEPS := ["leap", "skim", "spin", "lunge"]
const TWO_ARMS := ["flurry", "claw"]
const Data = preload("res://scripts/kungfu/kungfu_data.gd")
const Stats = preload("res://scripts/kungfu/tech_stats.gd")
const Tech = preload("res://scripts/kungfu/technique.gd")
const Arena = preload("res://scripts/kungfu/arena.gd")
const R = preload("res://scripts/battle/atb_rules.gd")

const GRADES := {"hint": 1, "gap": 2, "wide": 3}
const GRADE_WORD := ["", "a hint of an opening", "a gap", "wide open"]
const OPEN_AIM := [0.0, 10.0, 20.0, 35.0]
const OPEN_DMG := [1.0, 1.12, 1.35, 1.7]
## Against people an opening counts for itself: this share of their full health, whoever strikes.
## A throat left open is the same throat on a master.
const OPEN_BITE := [0.0, 0.02, 0.065, 0.14]
const TILE_COST := 8.0
const DEBT := -80.0          # how far below empty a costly move can push the bar
const MAX_DRAIN := 40.0      # the most qi others can knock out of you between your turns
const CLOSE := 1.9
const NEAR := 3.6

var _battle: WeakRef         # the battle owns this file, not the other way round
var b:                       # atb_battle.gd
	get:
		return _battle.get_ref()
var arena
var moments: Array = []      # {weight, text, actors, minute}: what people will retell
var watchers: Array = []     # disciples looking on (live fights): they learn too
var season_seed := 0
var plain := false
var shown := {}              # "attacker|defender" -> ids of the last techniques thrown


func _init(battle, ground) -> void:
	_battle = weakref(battle)
	arena = ground
	if arena.sim != null:
		season_seed = int(arena.sim.season_seed)


# ================================================================ taking the field

func enter(f) -> void:
	if f.kf_ready:
		return
	f.kf_ready = true
	f.root = 100.0
	f.heart = 100.0
	if f.kind == "beast":
		f.radius = 0.8 + 0.5 * (float(f.src.scale_f) if f.src != null and is_instance_valid(f.src) else 1.35)
	else:
		var sk: Dictionary = f.who.skills if f.who != null and f.who.get("skills") is Dictionary else {}
		f.wits = float(sk.get("scripture", 0.3))
		if f.gear != null and f.who.get("kungfu_seen") != null:
			f.seen = f.who.kungfu_seen          # what they learn here, they keep
			f.flaws = f.who.kungfu_flaws
			f.stolen = f.who.kungfu_stolen
		var style: Dictionary = f.who.style if f.who != null and f.who.get("style") is Dictionary else {}
		if style.is_empty():
			style = {"name": "Temple Boxing", "family": "fist"}
		f.school = Tech.pool(season_seed, style).school
		f.style_name = str(style.get("name", ""))
		var ident: int = int(f.who.id) if f.who != null and f.who.get("id") != null else hash(f.name)
		var real: bool = f.gear != null and f.who.get("kungfu_learned") != null
		f.techs = Tech.known_by(season_seed, style, ident, f.realm, f.wits, f.stolen + (f.who.kungfu_learned if real else []),
			f.who.kungfu_carry if real else [])
	place(f)


## Everybody lines up facing the other side. A live fight starts from their real tiles.
func place(f) -> void:
	var mates: Array = b.fighters.filter(func(g): return g.side == f.side and g.kf_ready and g != f)
	var n: int = mates.size()
	var sx := -1.0 if f.side == "ally" else 1.0
	var back := 1.7 if f.kind == "disciple" else 2.2
	var p: Vector2 = arena.centre + Vector2(sx * (back + 0.8 * (n / 3)), [0.0, 1.5, -1.5][n % 3])
	f.pos = arena.land(p)


## Live fights: people walk about the temple between minutes. Follow them.
func follow(f, tile: Vector2i) -> void:
	if f.real_tile != tile:
		f.real_tile = tile
		f.pos = arena.land(Vector2(tile) + Vector2(0.5, 0.5))
		if f.high != "ride":
			f.high = ""
		# On the map a fight can start across a yard. Nobody duels from there: close to talking distance.
		for g in b.fighters:
			if g != f and g.alive() and g.kf_ready and g.real_tile.x > -9999 and f.pos.distance_to(g.pos) > 5.0:
				f.pos = arena.land(g.pos + (f.pos - g.pos).normalized() * 3.0)
				break


## Who has moved since anyone last asked: [{id, pos, high, perch, mount}] for the battle view.
func take_moves() -> Array:
	var out: Array = []
	for f in b.fighters:
		if f.moved:
			f.moved = false
			_in_view(f)
			_make_room(f)
			out.append({"id": f.id, "pos": f.pos, "high": f.high, "perch": f.perch, "mount": f.mount.id if f.mount != null else 0})
	return out


## Nobody fights where the camera can't see them: behind a near wall, or behind a beast the size
## of a hall. They come round to the nearest side of it instead.
func _in_view(f) -> void:
	if arena.toward == Vector2.ZERO or f.kind == "beast" or f.high == "ride":
		return
	if arena.hidden(f.pos):
		f.pos = arena.land(f.pos)
	for g in b.fighters:
		if g.kind != "beast" or not g.alive():
			continue
		var d: Vector2 = f.pos - g.pos
		var side: Vector2 = arena.toward.orthogonal()
		if d.dot(arena.toward) < 0.3 and absf(d.dot(side)) < g.radius + 2.0:
			var flank := 1.0 if d.dot(side) >= 0.0 else -1.0
			f.pos = arena.land(g.pos + side * flank * (g.radius + 0.3) + arena.toward * (0.9 + 0.35 * (f.id % 3)))


## Two people never stand on the same spot: the newcomer shuffles along.
func _make_room(f) -> void:
	if f.kind == "beast" or f.high == "ride":
		return
	for tries in 4:
		var crowd: Array = b.fighters.filter(func(g): return g != f and g.kind != "beast" and g.alive() and g.high != "ride" and g.pos.distance_to(f.pos) < 0.85)
		if crowd.is_empty():
			return
		var g = crowd[0]
		var foe = closest(f, b.foes(f))
		var line: Vector2 = (f.pos - foe.pos).orthogonal().normalized() if foe != null and foe.pos != f.pos else Vector2.RIGHT
		var turn := 1.0 if (f.pos - g.pos).dot(line) > 0.0 or ((f.pos - g.pos).dot(line) == 0.0 and f.id > g.id) else -1.0
		var to: Vector2 = arena.land(g.pos + line * turn * (0.95 + 0.4 * tries))
		if to.distance_to(f.pos) > 0.05:
			f.pos = to


func gap(f, g) -> float:
	if f.mount == g or g.mount == f:
		return 0.0
	return maxf(0.0, f.pos.distance_to(g.pos) - f.radius - g.radius + 1.0)


# ================================================================ the situation, as facts

func about(f, foe = null) -> Dictionary:
	var o := {}
	if f.kind == "beast":
		o["beast"] = true
		o["huge"] = true
		for p in f.parts:
			if not p.crippled and not p.severed:
				if p.kind in ["tail", "eye", "whiskers"]:
					o["has_" + str(p.kind)] = true
				elif p.group == "wing":
					o["has_wing"] = true
		if R.leg_count(f) == 0:
			o["legless"] = true
		if f.temperament == "hungry":
			o["hungry_beast"] = true
		if f.src != null and str(f.src.get("base_id")) in ["carp", "toad", "dragon", "tortoise"]:
			o["water_beast"] = true
		var m := manner(f, f.next_move)
		if m != "" and f.told:
			o["tell_" + m] = true
	else:
		o["disciple"] = true
		if f.stats.footwork >= 0.45 or f.realm >= 1:
			o["light"] = true
		if R.has_sword(f):
			o["sword"] = true
			o["blade_long"] = true
		if R.empty_hands(f):
			o["bare"] = true
		if R.working_arms(f) > 0:
			o["hands"] = true
			o["hands_any"] = true
		if R.working_arms(f) > 1:
			o["both_arms"] = true
		if f.gear != null and f.gear.hand_of(f.who) != null:
			var held = f.gear.hand_of(f.who)
			o[str(held.kind)] = true
			if held.kind == "bucket" and int(held.get("garden_water", 0)) > 0:
				o["bucket_full"] = true
		if f.gear == null:
			o["scabbard"] = f.weapon == "sword"
			if not o.scabbard:
				o.erase("scabbard")
		else:
			var sc = f.gear.scabbard_of(f.who)
			if sc != null and sc.sword == null:
				o["scabbard"] = true
		if f.realm >= 1:
			o["qi"] = true
		_person(f, o)
	var hurt := {"leg": "hurt_leg", "arm": "hurt_arm"}
	for p in f.parts:
		if hurt.has(p.group) and (p.crippled or p.severed or p.hp < p.max * 0.5):
			o[hurt[p.group]] = true
			if p.severed and p.group == "leg":
				o["one_leg"] = true
	if f.hp < f.max_hp * 0.5:
		o["wounded"] = true
	if f.hp > f.max_hp * 0.8:
		o["unhurt"] = true
	if f.root < 40.0:
		o["low_root"] = true
	if f.heart < 40.0:
		o["low_heart"] = true
	if f.root < 60.0 or f.heart < 60.0:
		o["unsettled"] = true
	if f.high != "":
		o["high"] = true
	if f.high == "ride":
		o["riding"] = true
	if not f.openings.is_empty():
		o["open"] = true
	for s in f.status:
		o[s] = true
	if f.stance == "horse":
		o["horse"] = true
	_ground(f, o, foe)
	return o


func _person(f, o: Dictionary) -> void:
	var d = f.who
	if d == null or not d.has_method("tv"):
		return
	if d.tv("pride") > 0.65:
		o["proud"] = true
	if d.tv("kindness") > 0.65:
		o["kind"] = true
	if d.tv("piety") > 0.6:
		o["pious"] = true
	if d.get("hunger") != null and float(d.hunger) > 0.7:
		o["hungry"] = true
	else:
		o["unhungry"] = true
	if d.get("energy") != null and float(d.energy) < 0.3:
		o["tired"] = true


func _ground(f, o: Dictionary, foe) -> void:
	var sky: Dictionary = arena.sky(f.pos)
	var floor_name: String = arena.ground(f.pos)
	if floor_name in ["dirt", "sand", "grass", "earth"]:
		o["on_dirt"] = true
	if sky.has("wet"):
		o["wet_ground"] = true
	if sky.has("snow"):
		o["snow"] = true
	var by_water = arena.nearest(f.pos, Arena.WATER, 1.8)
	if f.status.has("wet") or sky.has("wet") or by_water != null:
		o["slick"] = true
	if by_water != null:
		o["near_water"] = true
	if arena.nearest(f.pos, Arena.WALL, 1.6) != null:
		o["near_wall"] = true
	if arena.nearest(f.pos, Arena.TREE, 1.7) != null:
		o["near_tree"] = true
	if arena.loose_near(f.pos, 1.7) != null:
		o["near_table"] = true
	if o.has("on_dirt") or arena.rubble_near(f.pos):
		o["stones"] = true       # something small and hard to pick up
	if foe != null:
		var push: Dictionary = arena.slide(f.pos, f.pos - foe.pos, 2.6)
		if push.hit == Arena.WATER:
			o["water_behind"] = true
		elif push.hit == Arena.WALL:
			o["wall_behind"] = true
	# Somebody on both sides of you.
	var near_foes: Array = b.foes(f).filter(func(g): return gap(f, g) <= NEAR)
	for i in near_foes.size():
		for j in i:
			if (near_foes[i].pos - f.pos).normalized().dot((near_foes[j].pos - f.pos).normalized()) < -0.2:
				o["flanked"] = true


## Everything true for `me` against `foe`, ready for the `when` lists: "me:near_water",
## "foe:slick", "ally", "rain". `a`: the blow being answered, which adds "in:..." facts.
func facts(me, foe, a = null) -> Dictionary:
	var o: Dictionary = arena.sky(me.pos)
	var mine := about(me, foe)
	for k in mine:
		o["me:" + str(k)] = true
	if b.mode == "spar":
		o["spar"] = true
	var mates: Array = b.friends(me)
	if not mates.is_empty():
		o["ally"] = true
	if b.foes(me).size() > mates.size() + 1 or b.foes(me).any(func(g): return g.kind == "beast"):
		o["outnumbered"] = true
	var mate = closest(me, mates)
	if mate != null:
		if gap(me, mate) <= 3.0:
			o["ally_close"] = true
		if mate.control == "player":
			o["ally:player"] = true
		if mates.any(func(g): return g.hp < g.max_hp * 0.5):
			o["ally_hurt"] = true
	if fallen(me) != null:
		o["ally_down"] = true
	if b.fighters.size() > 0 and watchers.size() >= 3:
		o["crowd"] = true
	if master(me) != null:
		o["master_watching"] = true
	if foe == null:
		return o
	var theirs := about(foe, me)
	for k in theirs:
		o["foe:" + str(k)] = true
	if theirs.has("high"):
		o["me:foe_high"] = true
	var d := gap(me, foe)
	if d <= CLOSE:
		o["foe:close"] = true
		o["me:close"] = true
	if d <= NEAR:
		o["foe:near"] = true
	if d <= 6.5:
		o["foe:in_leap"] = true
	o["foe:in_sight"] = true
	if not foe.openings.is_empty() and known_opening(me, foe) != null:
		o["foe:open_seen"] = true
	if foe.last_tech != null and me.flaws.has(foe.last_tech.id):
		o["knows_foe_move"] = true
	if me.who != null and foe.who != null and me.who.has_method("rel_to") and foe.who.get("id") != null:
		var r: Dictionary = me.who.rel.get(foe.who.id, {})
		if float(r.get("grudge", 0)) > 0.25:
			o["grudge"] = true
		if float(r.get("affection", 0)) > 0.4:
			o["foe:beloved"] = true
	if a != null:
		for t in a.tags:
			o["in:" + str(t)] = true
		if a.area:
			o["in:area"] = true
		if a.att.kind == "beast":
			o["in:beast"] = true
		elif d <= NEAR:
			o["in:close_blow"] = true
		if a.tech != null:
			if me.flaws.has(a.tech.id):
				o["in:known"] = true
			if str(a.tech.get("school", "-")) == me.style_name:
				o["in:own_school"] = true
	return o


func closest(me, list: Array):
	var best = null
	for g in list:
		if best == null or gap(me, g) < gap(me, best):
			best = g
	return best


func fallen(me):
	for g in b.fighters:
		if g != me and g.side == me.side and g.out in ["down", "dead"]:
			return g
	return null


## Their master, if watching this fight or in it.
func master(f):
	if f.gear == null or f.who.sim.get("lineage") == null:
		return null
	var id: int = int(f.who.sim.lineage.master_of.get(f.who.id, -1))
	for w in watchers:
		if w.id == id:
			return w
	for g in b.friends(f):
		if g.who != null and g.who.get("id") == id:
			return g.who
	return null


# ================================================================ words

func words(line: String, me, foe, extra := {}) -> String:
	var out := line.replace("{me}", me.name)
	if foe != null:
		if foe.kind == "beast" and not "the {foe}" in line.to_lower():
			out = out.replace("{foe}", "the " + foe.name)
		out = out.replace("{foe}", foe.name)
	for k in extra:
		out = out.replace("{%s}" % k, str(extra[k]))
	return out.left(1).to_upper() + out.substr(1)


func _fill(me, foe) -> Dictionary:
	var e := {}
	var mate = closest(me, b.friends(me))
	e.ally = mate.name if mate != null else "nobody"
	var f = fallen(me)
	e.fallen = f.name if f != null else "the fallen"
	var m = master(me)
	e.master = m.short_name() if m != null else "the master"
	var t = arena.loose_near(me.pos, 1.8)
	e.thing = arena.thing(t) if t != null else "table"
	var ins := Data.rows("insults", "tricks")
	e.insult = ins[b.rng.randi_range(0, ins.size() - 1)]
	if foe != null:
		if foe.last_tech != null:
			e.move = foe.last_tech.name
			e.flawline = "You always end it %s." % Data.row("flaws", foe.last_tech.flaw).story
		var o = known_opening(me, foe)
		e.openline = "The %s! Now" % o.group if o != null else "Now"
	return e


## Something worth retelling.
func moment(weight: float, text: String, actors: Array) -> void:
	if weight > 0.0:
		moments.append({"weight": weight, "text": text, "minute": b.minute,
			"actors": actors.filter(func(f): return f != null).map(func(f): return f.id)})


# ================================================================ turns

## Once each time a fighter's turn comes round.
func turn_starts(f) -> void:
	if f.turn_tick == b.tick:
		return
	f.turn_tick = b.tick
	f.drained = 0.0
	if in_water(f):
		f.pos = arena.land(f.pos)      # up the bank, dripping
		f.moved = true
	f.openings.clear()
	if plain:
		var bled := Stats.turn_starts(f)
		if float(bled.dmg) > 0.0:
			b.say(bled.text, "effect", {"target": f.id})
			b.damage(null, f, part_in(f, "body"), float(bled.dmg), {"bleeding": true})
			if not f.alive():
				b.check_end()
				return
	for s in ["bait", "ward", "matador", "feigned", "blind"]:
		if f.status.has(s):
			f.status[s] -= 1
			if f.status[s] <= 0:
				f.status.erase(s)
	f.root = minf(100.0, f.root + 12.0 + f.stats.stance * 14.0)
	f.heart = minf(100.0, f.heart + 8.0)
	if f.kind == "beast":
		_shake_riders(f)


## While the bar fills. A beast shows what it is about to do before it does it.
func tick(f) -> void:
	if f.kind != "beast" or f.atb < f.cap * 0.5:
		return
	if f.next_move == null:
		var usable: Array = f.moves.filter(func(m): return R.available_move(f, m))
		if usable.is_empty():
			return
		f.next_move = b.pick(usable)
		f.told = true
		var m := manner(f, f.next_move)
		if m != "":
			var row: Dictionary = Data.file("beasts").manners[m]
			b.say(str(row.tell).replace("{foe}", f.name), "tell", {"target": f.id, "manner": m})


func manner(f, move) -> String:
	if f.kind != "beast" or move == null:
		return ""
	var all: Dictionary = Data.file("beasts").manners
	var line := (str(move.get("name", "")) + " " + str(move.get("verb", ""))).to_lower()
	for w in all.rush.words:
		if w in line:
			return "rush"
	for id in all:
		if str(move.get("needs", "")) in all[id].needs:
			return id
	return "claw"


func _shake_riders(beast) -> void:
	for f in b.fighters:
		if f.mount != beast or not f.alive():
			continue
		if b.rng.randf() * 100.0 < 45.0 - f.stats.body * 20.0 - f.stats.stance * 15.0:
			f.mount = null
			f.high = ""
			b.say("The %s shakes %s off its back." % [beast.name, f.name], "kf", {"target": f.id})
			f.pos = arena.slide(beast.pos, Vector2.from_angle(b.rng.randf() * TAU), 3.0).pos
			_shift_root(f, -40.0)
		else:
			b.say("The %s bucks and twists. %s is still up there." % [beast.name, f.name], "kf", {"target": f.id})


# ================================================================ what a fighter could do

func tech_cost(f, t: Dictionary, foe) -> float:
	return float(t.cost) + reach_cost(f, foe, float(t.dash))


## Crossing more ground than a strike carries you costs qi, tile by tile.
func reach_cost(f, foe, dash: float) -> float:
	if foe == null:
		return 0.0
	return roundf(maxf(0.0, gap(f, foe) - 1.0 - dash) * TILE_COST)


## Why this body can't throw that technique any more, or "". A kick needs two good legs, and
## nobody rains blows with one arm.
func unable(f, t: Dictionary) -> String:
	if R.crippled_legs(f) > 0 and (t.strike in LEG_STRIKES or t.step in LEG_STEPS):
		return "Your leg won't carry it"
	if R.working_arms(f) < 2 and t.strike in TWO_ARMS:
		return "It needs both arms"
	if R.working_arms(f) < 1 and not t.strike in LEG_STRIKES:
		return "You have no arm to throw it with"
	return ""


func usable_techs(f) -> Array:
	return armed_techs(f).filter(func(t): return unable(f, t) == "")


## What they know that suits what is in their hands.
func armed_techs(f) -> Array:
	if f.kind == "beast":
		return []
	var out: Array = []
	if R.has_sword(f):
		out.append_array(Tech.of_blade(blade_of(f), f.who.id if f.who != null else -1))
	var bare: bool = R.empty_hands(f)
	for t in f.techs:
		if (t.blade and R.has_sword(f)) or (not t.blade and bare):
			out.append(t)
	return out


## How many of the attacker's last two techniques on this defender were this one.
func stale(att, def, t) -> int:
	if not plain or t == null or def == null:
		return 0
	return shown.get("%d|%d" % [att.id, def.id], []).count(str(t.id))


func saw(att, def, t) -> void:
	if plain and t != null and def != null:
		var last: Array = shown.get_or_add("%d|%d" % [att.id, def.id], [])
		last.append(str(t.id))
		while last.size() > STALE_MEMORY:
			last.pop_front()


## Extra choices for the turn menu, beside the plain ones.
func offers(f) -> Array:
	var out: Array = []
	if f.kind == "beast":
		return out
	var need := minf(f.cap, 100.0)
	for t in armed_techs(f):
		var no := unable(f, t)
		var terms: bool = b.terms_block("sword" if t.blade else "kungfu")
		out.append({"type": "tech", "id": t.id, "tech": t, "label": t.name, "hz": t.hz, "cost": t.cost,
			"ok": f.atb >= need and no == "", "why": no if no != "" else "Fill your bar first", "hint": Tech.describe(t), "dishonour": terms})
	for foe in (b.foes(f) if not plain else []):
		var fx := facts(f, foe)
		var fill := _fill(f, foe)
		for t in Data.rows("tricks", "tricks"):
			if not can_trick(f, t, fx):
				continue
			var known := false
			for o in out:
				if o.type == "trick" and o.id == t.id:
					o.targets.append(foe)
					known = true
			if known:
				continue
			out.append({"type": "trick", "id": t.id, "label": words(t.name, f, foe, fill), "hz": t.hz, "cost": float(t.cost),
				"ok": f.atb >= float(t.cost), "why": "Not enough qi", "targets": [foe], "chance": trick_odds(f, foe, t), "dirty": t.has("dirty")})
	for p in (places(f) if not plain else []):
		out.append({"type": "move", "id": p.id, "label": p.label, "cost": p.cost, "ok": f.atb >= p.cost, "why": "Too far for now", "to": p.to})
	return out


func can_trick(f, t: Dictionary, fx: Dictionary) -> bool:
	if f.used.has(t.id) and ("!used" in t.when or t.has("once")):
		return false
	return Data.allows(t.when.filter(func(w): return w != "!used"), fx)


func stat(f, s: String) -> float:
	match s:
		"wits":
			return f.wits
		"calm":
			return f.heart / 100.0
		"strength":
			return f.stats.body
		"":
			return 0.4
	return float(f.stats.get(s, 0.4))


func trick_odds(f, foe, t: Dictionary) -> float:
	if not t.has("odds"):
		return 100.0
	var c: float = float(t.odds) + (stat(f, t.get("stat", "")) - stat(foe, t.get("against", "wits"))) * 35.0
	c += (70.0 - foe.root) * 0.15 if t.get("against", "") == "stance" else 0.0
	c -= 15.0 * int(f.used.get(t.id, 0))      # they have seen it now
	if f.status.has("blind"):
		c -= 25.0
	if not foe.openings.is_empty():
		c += 10.0
	return clampf(c, 5.0, 97.0)


## Somewhere worth walking to: [{id, label, to, cost}]
func places(f) -> Array:
	var out: Array = []
	if f.high == "ride":
		return [{"id": "down", "label": "Climb down", "to": f.pos, "cost": 5.0}]
	var foe = closest(f, b.foes(f))
	var spots := [["water", Arena.WATER, "Go to the water's edge"], ["wall", Arena.WALL, "Put a wall beside you"],
		["tree", Arena.TREE, "Go to the tree"], ["table", Arena.TABLE, "Go to the %s"]]
	for s in spots:
		var t = arena.nearest(f.pos, s[1], 7.0)
		if t == null or f.pos.distance_to(Vector2(t) + Vector2(0.5, 0.5)) <= 1.7:
			continue
		var to = arena.beside(f.pos, t)
		if to != null:
			_place(out, f, s[0], s[2] % arena.thing(t) if "%s" in s[2] else s[2], to)
	if foe != null:
		var away: Vector2 = arena.slide(f.pos, f.pos - foe.pos, 3.0).pos
		if away.distance_to(f.pos) > 0.9:
			_place(out, f, "back", "Fall back", away)
		if gap(f, foe) > CLOSE:
			_place(out, f, "close", "Close in on %s" % foe.name, arena.land(foe.pos + (f.pos - foe.pos).normalized() * (foe.radius + 0.6)))
		else:
			_place(out, f, "behind", "Slip round behind %s" % foe.name, arena.land(foe.pos - (f.pos - foe.pos).normalized() * (foe.radius + 0.7)), 10.0)
	return out


func _place(out: Array, f, id: String, label: String, to: Vector2, extra := 0.0) -> void:
	var d: float = f.pos.distance_to(to)
	if d > 0.6:
		out.append({"id": id, "label": label, "to": to, "cost": roundf(maxf(8.0, d * TILE_COST * (1.3 - f.stats.footwork * 0.6)) + extra)})


# ================================================================ doing it

func do_move(f, c: Dictionary) -> void:
	for p in places(f):
		if p.id == c.id and f.atb >= p.cost:
			f.atb -= p.cost
			f.used["@walk"] = int(f.used.get("@walk", 0)) + 1
			go(f, p.to)
			f.openings.clear()
			var foe_name: String = closest(f, b.foes(f)).name if not b.foes(f).is_empty() else ""
			b.say({"water": "%s backs to the water's edge.", "wall": "%s puts a wall at one shoulder.", "tree": "%s drifts to the foot of the tree.",
				"back": "%s gives ground.", "down": "%s climbs down.", "table": "%s moves to where the furniture is.",
				"close": "%s closes in on " + foe_name + ".", "behind": "%s slips round behind " + foe_name + "."}[p.id] % f.name, "move", {"walk": f.id})
			if p.id == "behind":
				var foe = closest(f, b.foes(f))
				if foe != null:
					add_open(foe, 1, "body", "turned the wrong way", f)
			return


func go(f, to: Vector2) -> void:
	f.pos = arena.land(to)
	f.high = ""
	f.mount = null
	f.moved = true


## A technique: it carries you there, and the blow is declared like any other.
func do_tech(f, c: Dictionary) -> void:
	var t: Dictionary = c.tech
	if not usable_techs(f).any(func(x): return x.id == t.id):
		return
	var cost := tech_cost(f, t, c.target)
	f.atb = maxf(DEBT, f.atb - cost)
	c.fresh = f.stance != t.stance       # the stance is worth a line the first time they take it
	f.stance = t.stance
	f.last_tech = t
	f.tried[t.id] = int(f.tried.get(t.id, 0)) + 1
	var sp := Data.row("steps", t.step)
	f.high = "" if f.high != "ride" else f.high
	approach(f, c.target, sp.get("do", {}).has("flank"))
	if sp.get("do", {}).has("veil"):
		f.status["veil"] = 1
	var d: Dictionary = Data.row("qi", t.qi).get("do", {})
	_shift_root(f, float(sp.get("do", {}).get("root", 0)) + float(d.get("me_root", 0)))
	if t.get("price", "") != "":
		apply(Data.row("prices", t.price)["do"], f, c.target)
	b.declare(f, {"type": "sword" if t.blade else "kungfu", "target": c.target, "part": c.part, "tech": t, "fresh": c.fresh, "feint": c.get("feint"),
		"move": {"name": t.name, "anim": t.anim, "stance": t.stance_anim, "tech": true, "qi": t.qi, "effect": ""}})


func approach(f, foe, flank := false) -> void:
	if f.mount == foe or f.high == "ride":
		return
	var dir: Vector2 = (f.pos - foe.pos).normalized()
	if dir == Vector2.ZERO:
		dir = Vector2.LEFT
	if flank:
		dir = -dir
	elif f.kind == "disciple" and b.rng.randf() < f.wits:
		dir = _herd(foe, dir)
	var want: float = foe.radius + f.radius + 0.35
	if flank or f.pos.distance_to(foe.pos + dir * want) > 0.3:
		f.pos = arena.land(foe.pos + dir * want)
		f.moved = true
		if f.kind == "beast":
			_trample(f)


## A clever fighter comes in from the side that leaves the pond, the wall or the table behind you.
func _herd(foe, dir: Vector2) -> Vector2:
	var best := Vector2.ZERO
	var bd := 5.0
	for what in [Arena.WATER, Arena.WALL, Arena.TABLE, Arena.TREE]:
		var t = arena.nearest(foe.pos, what, bd)
		if t != null:
			best = foe.pos - (Vector2(t) + Vector2(0.5, 0.5))
			bd = best.length()
	if best.length() < 0.1:
		return dir
	return dir.rotated(clampf(dir.angle_to(best), -1.2, 1.2))


## Which places are worth walking to: where a secret comes true, or behind somebody's back.
func _walks(f, foe, fx: Dictionary) -> Array:
	var out: Array = []
	var techs := usable_techs(f)
	var here := {}
	for t in techs:
		here[t.id] = awake(t, fx).size()
	for p in places(f):
		if p.id == "close" or f.atb < p.cost:
			continue
		var was: Vector2 = f.pos
		f.pos = p.to
		var there := facts(f, foe)
		f.pos = was
		var w := 0.0
		for t in techs:
			w += 0.6 * maxi(0, awake(t, there).size() - int(here[t.id]))
		match p.id:
			"behind": w += 0.3 * f.wits
			"back": w += 0.4 if f.root < 40.0 or f.heart < 40.0 else 0.0
			_: w += 0.15 * f.wits
		out.append([w / (1.0 + float(f.used.get("@walk", 0))), {"type": "move", "id": p.id, "target": foe}])
	return out


## 讓招: in a duel or a spar, a senior two realms up lets a junior have the first moves, so nobody is
## beaten before they have done anything. The proud give three. Hatred gives none.
func gives_way(f) -> bool:
	if b.mode == "hunt" or f.kind == "beast" or f.hp < f.max_hp * 0.5:
		return false
	var foes: Array = b.foes(f)
	if foes.size() != 1 or foes[0].kind == "beast" or f.realm < foes[0].realm + 2:
		return false
	var foe = foes[0]
	var fx := facts(f, foe)
	var give := 3 if fx.has("me:proud") else 1
	var waited := int(f.used.get("@waited", 0))
	if fx.has("grudge") or foe.turns >= give or waited >= 10:
		return false
	if waited == 0:
		b.say("%s puts one hand behind their back. \"%s. I will not strike before that.\"" % [f.name,
			"Three moves" if give == 3 else "You first"], "trick", {"target": f.id})
	f.used["@waited"] = waited + 1
	f.atb = minf(f.atb, 40.0)
	return true


func do_trick(f, c: Dictionary) -> void:
	var t := Data.trick(c.id)
	var foe = c.get("target")
	if t.is_empty() or f.atb < float(t.cost) or not can_trick(f, t, facts(f, foe)):
		return
	f.atb -= float(t.cost)
	var chance := trick_odds(f, foe, t)
	var won: bool = b.rng.randf() * 100.0 < chance
	f.used[t.id] = int(f.used.get(t.id, 0)) + 1
	var fill := _fill(f, foe)
	var line := words(str(t.win if won else t.get("lose", t.win)), f, foe, fill)
	var anim: String = t.anim if R.has_sword(f) or not t.has("bare_anim") else t.bare_anim
	b.say(line, "trick", {"att": f.id, "def": foe.id if foe != null else 0, "anim": anim, "won": won, "trick": t.id, "speak": t.has("speak"),
		"heave": not won and t["do"].has("send_thing")})      # the furniture is struck and stays put
	moment(float(t.get("story", 0)) * (1.0 if won else 0.5), line, [f, foe])
	if t.has("dirty"):
		f.dirty += 1
	if not won:
		apply(t.get("fail", {}), f, foe)
		b.check_end()
		return
	var do: Dictionary = t["do"]
	if float(do.get("dmg", 0)) >= 1.0 and foe != null:
		# A real blow: they get to answer it like any other.
		var rest := do.duplicate()
		for k in ["dmg", "group", "foe_root", "push", "soft"]:
			rest.erase(k)
		apply(rest, f, foe)
		var tags: Array = ["heavy", "high", "leap"] if do.get("go", "") == "foe" else ["heavy"]
		strike(f, foe, {"name": t.name, "dmg": do.dmg, "root": -float(do.get("foe_root", 0)), "push": do.get("push", 0),
			"soft": do.has("soft"), "tags": tags, "anim": anim}, str(do.get("group", "body")))
		return
	apply(do, f, foe)
	b.check_end()


## A blow that is not one of the five-piece techniques (a drop from a tree, a friend's throw).
func strike(f, foe, blow: Dictionary, group: String) -> void:
	if not foe.alive() or not f.alive():
		return
	var t := {"id": "blow." + str(blow.name), "flaw": "", "stance": "", "step": "", "strike": "", "qi": "none", "grade": 0,
		"aim": 10.0, "element": "", "root": 10.0, "push": 0.0, "blade": R.has_sword(f)}
	t.merge(blow, true)
	b.declare(f, {"type": "sword" if R.has_sword(f) else "kungfu", "target": foe, "part": part_in(foe, group), "tech": t,
		"move": {"name": t.name, "anim": t.anim, "tech": true, "effect": ""}})


func part_in(f, group: String) -> Dictionary:
	var ps := R.parts_of(f, group)
	if ps.is_empty() and group == "leg":
		ps = R.parts_of(f, "tail")
	if ps.is_empty():
		ps = R.parts_of(f, "body")
	return b.pick(ps) if not ps.is_empty() else f.parts[0]


# ================================================================ effects

func _shift_root(f, n: float) -> void:
	if n == 0.0 or not f.alive():
		return
	if n < 0.0 and f.kind == "beast":
		n *= 0.22      # it weighs as much as a hall
	f.root = clampf(f.root + n, 0.0, 120.0)
	if f.root <= 0.0:
		f.root = 55.0
		f.high = ""
		_bar(f, -25.0)
		b.say("%s goes down hard." % f.name if f.kind == "disciple" else "The %s crashes onto its side!" % f.name, "topple", {"target": f.id})
		add_open(f, 3, "body", "flat on the ground")


func _shift_heart(f, n: float) -> void:
	if n == 0.0 or not f.alive():
		return
	if n < 0.0 and f.kind == "beast":
		n *= 0.5
	f.heart = clampf(f.heart + n, 0.0, 120.0)
	if f.heart > 0.0:
		return
	f.heart = 50.0
	if f.kind == "disciple" and b.mode != "hunt" and f.control != "player" and f.hp < f.max_hp * 0.6:
		moment(0.7, "%s lost heart and lowered both hands." % f.name, [f])
		b.out_of(f, "yields", "%s lowers both hands. \"I have lost.\"" % f.name)
		return
	_bar(f, -30.0)
	b.say("%s's nerve breaks!" % f.name, "shaken", {"target": f.id})
	add_open(f, 2, "body", "frozen to the spot")


func _bar(f, n: float) -> void:
	if f != null and f.alive():
		if f.kind == "beast" and n < 0.0:
			n *= 0.6
		if n < 0.0:       # nobody is kept from ever having a turn
			n = -minf(-n, maxf(0.0, MAX_DRAIN - f.drained))
			f.drained -= n
		f.atb = clampf(f.atb + n, DEBT, f.cap)


## Carry out a table of effects (tricks.json, answers.json). me did it, foe suffers it.
func apply(do: Dictionary, me, foe) -> void:
	for k in do:
		var v = do[k]
		match k:
			"foe_heart":
				if foe != null: _shift_heart(foe, v)
			"foe_root":
				if foe != null: _shift_root(foe, v)
			"foe_atb":
				_bar(foe, v)
			"me_heart":
				_shift_heart(me, v)
			"me_root":
				_shift_root(me, v)
			"me_atb":
				_bar(me, v)
			"allies_atb":
				for g in b.friends(me): _bar(g, v)
			"ally_root", "ally_heart":
				var mate = closest(me, b.friends(me))
				if mate != null:
					if k == "ally_root": _shift_root(mate, v)
					else: _shift_heart(mate, v)
			"blind":
				if foe != null: foe.status["blind"] = 1
			"veil", "trap":
				me.status[k] = 1
				if k == "trap": me.status["feigned"] = 2
			"bait":
				me.status["bait"] = 1
				for g in b.foes(me): g.lured_by = me
			"matador", "ward":
				me.status[k] = 1
			"shame":
				me.dirty += 1
			"open":
				if foe != null: add_open(foe, GRADES[v[0]], v[1], v[2], me)
			"open_me":
				add_open(me, GRADES[v[0]], v[1], v[2], foe)
			"dmg":
				if foe != null and foe.alive(): hurt(me, foe, float(v), str(do.get("group", "body")), do.has("soft"))
			"dmg_me":
				if foe != null and me.alive(): hurt(foe, me, float(v), "body", false)
			"disarm":
				if foe != null and R.has_sword(foe) and b.rng.randf() < float(v):
					b.disarm(foe, "%s's sword is no longer in %s's hand." % [foe.name, foe.name])
					moment(0.7, "%s took the sword out of %s's hand." % [me.name, foe.name], [me, foe])
			"shove", "push":
				if foe != null: knock(foe, foe.pos - me.pos, float(v), me)
			"push_past":
				if foe != null: knock(foe, me.pos - foe.pos, float(v), me)
			"shoved":
				if foe != null: knock(me, me.pos - foe.pos, float(v), foe)
			"pull":
				if foe != null:
					foe.pos = arena.slide(foe.pos, me.pos - foe.pos, float(v)).pos
					foe.moved = true
			"splash":
				_soak(foe if v == "foe" else me)
			"crash":
				_crash(me, foe)
			"share_open":
				if foe != null:
					for o in foe.openings: o.seen = true
			"launch_ally":
				_launch(me, foe)
			"send_thing":
				var t = arena.loose_near(me.pos, 1.8)
				if t != null and foe != null: _send(t, me, foe)
			"shield_thing":
				var t = arena.loose_near(me.pos, 1.8)
				if t != null: _smash(t, me.pos)
			"scabbard":
				if me.gear != null: me.gear.drop(me.who, "scabbard")
			"empty_bucket":
				if me.gear != null and me.gear.hand_of(me.who) != null: me.gear.hand_of(me.who)["garden_water"] = 0
			"go":
				_go(str(v), me, foe)
			"again":
				if foe != null and foe.alive(): hurt(me, foe, float(v), str(do.get("group", "body")), false)
			"sweep_all":
				for g in b.foes(me):
					if g != foe and g.alive() and gap(me, g) <= NEAR: hurt(me, g, float(v), "body", false)


## Which of a technique's secrets are true at this moment.
func awake(t: Dictionary, fx: Dictionary) -> Array:
	return t.get("secrets", []).filter(func(s): return s.when == "" or Data.allows(Data.row("moments", s.when).when, fx))


func _secrets(a: Dictionary, target, part, live: Array) -> void:
	for s in live:
		if not target.alive():
			return
		var tw := Data.row("twists", s.twist)
		var line := words(tw.story, a.att, target)
		b.say(line, "secret", {"att": a.att.id, "target": target.id})
		var do: Dictionary = tw["do"].duplicate()
		if do.has("no_flaw"):
			a.no_flaw = true
		do.group = part.group
		apply(do, a.att, target)
		if s.when != "":
			var when := Data.row("moments", s.when)
			moment(0.8, "%s showed %s the secret of %s, %s." % [a.att.name, target.name, a.tech.name, when.get("told", when.text)], [a.att, target])


func _go(how: String, me, foe) -> void:
	match how:
		"foe":
			me.high = ""
			if foe != null: approach(me, foe)
		"high":
			me.high = "up"
			var t = arena.nearest(me.pos, Arena.TREE, 1.8)
			if t == null: t = arena.loose_near(me.pos, 1.8)
			if t == null: t = arena.nearest(me.pos, Arena.WALL, 1.8)
			me.perch = Vector2(t) + Vector2(0.5, 0.5) if t != null else me.pos
			me.moved = true
		"down":
			me.high = ""
			me.mount = null
			me.moved = true
		"behind", "far_side":
			if foe != null:
				var from: Vector2 = me.pos
				var mate = closest(me, b.friends(me))
				if how == "far_side" and mate != null:
					from = mate.pos
				go(me, foe.pos - (from - foe.pos).normalized() * (foe.radius + 0.8))
		"away":
			if foe != null:
				me.pos = arena.slide(me.pos, me.pos - foe.pos, 1.6).pos
				me.moved = true
		"over_water":
			if foe != null:
				me.pos = arena.slide(me.pos, me.pos - foe.pos, 5.0, true).pos
				me.moved = true
		"ally":
			var worst = null
			for g in b.friends(me):
				if worst == null or g.hp / g.max_hp < worst.hp / worst.max_hp: worst = g
			if worst != null:
				var toward: Vector2 = (foe.pos - worst.pos).normalized() if foe != null else Vector2.LEFT
				go(me, worst.pos + toward * 0.9)
				me.warding = worst
		"ride":
			if foe != null:
				me.high = "ride"
				me.mount = foe
				me.pos = foe.pos
				me.moved = true
				moment(0.9, "%s rode the %s." % [me.name, foe.name], [me, foe])


## Direct harm from a trick, the ground or a wall: no aiming, no answer.
func hurt(by, f, x: float, group: String, soft: bool) -> void:
	var part := part_in(f, group)
	var bare: bool = by.kind != "beast" and not R.has_sword(by)
	var dmg: float = b.raw_damage(by, f, part, "beast" if by.kind == "beast" else ("kungfu" if bare else "sword"), null, null) * x
	if soft and f.kind == "beast":
		dmg /= maxf(0.1, hide(by, f, part))
	b.damage(by, f, part, maxf(1.0, roundf(dmg)), {"wound": "bruise" if bare else "cut", "technique": "trick"})


## The share of a blow a beast's hide lets through to a weaker realm.
func hide(att, def, part) -> float:
	if def.kind != "beast" or att.kind == "beast" or att.realm >= b.T.beastRealmGap or part.group == "eye":
		return 1.0
	return maxf(b.T.hideFloor, pow(b.T.hideMult, b.T.beastRealmGap - att.realm))


## Throw somebody backward into whatever is there.
func knock(f, dir: Vector2, dist: float, by) -> void:
	if not f.alive() or f.high == "ride":
		return
	if f.kind == "beast":
		dist *= 0.3
	f.high = ""
	var s: Dictionary = arena.slide(f.pos, dir, dist)
	f.pos = s.pos
	f.moved = true
	for g in b.fighters:
		if g != f and g != by and g.alive() and g.mount == null and g.pos.distance_to(f.pos) < 0.7:
			b.say("%s goes into %s, and both stagger." % [f.name, g.name], "kf", {"target": g.id})
			_shift_root(g, -20.0)
	var hard := 6.0 + 4.0 * float(s.left)
	match str(s.hit):
		"water":
			var line := "%s goes backward into the pond!" % f.name
			b.say(line, "splash", {"target": f.id, "at": s.tile})
			f.pos = Vector2(s.tile) + Vector2(0.5, 0.5)      # in it, until their next turn
			moment(0.75, "%s put %s in the pond." % [by.name, f.name] if by != null else line, [by, f])
			_soak(f)
			_bar(f, -25.0)
			_shift_heart(f, -12.0)
			add_open(f, 2, "body", "climbing out of a pond", by)
		"heavy":
			b.say("%s hits the %s. It does not move." % [f.name, arena.thing(s.tile)], "slam", {"target": f.id})
			b.damage(by, f, part_in(f, "body"), roundf(hard), {"wound": "bruise", "technique": "the furniture"})
			_shift_root(f, -18.0)
			add_open(f, 2, "body", "with nowhere to go back to", by)
		"wall":
			if arena.strike_wall(s.tile, hard, by.who if by != null else null):
				b.say("%s goes straight through the paper screen!" % f.name, "slam", {"target": f.id, "wall": s.tile})
				moment(0.8, "%s went through a paper screen backward." % f.name, [by, f])
				f.pos = arena.slide(Vector2(s.tile) + Vector2(0.5, 0.5), dir, 1.2).pos
				b.damage(by, f, part_in(f, "body"), roundf(hard * 0.4), {"wound": "cut", "technique": "the screen"})
				_shift_root(f, -25.0)
				add_open(f, 3, "body", "wearing a paper screen", by)
				return
			b.say("%s hits the wall. Dust comes down." % f.name, "slam", {"target": f.id, "wall": s.tile})
			b.damage(by, f, part_in(f, "body"), roundf(hard), {"wound": "bruise", "technique": "the wall"})
			_shift_root(f, -18.0)
			add_open(f, 2, "body", "with a wall at their back", by)
		"tree":
			b.say("%s hits the tree. Every leaf comes down at once." % f.name, "slam", {"target": f.id, "leaves": true})
			b.damage(by, f, part_in(f, "body"), roundf(hard * 0.7), {"wound": "bruise", "technique": "the tree"})
			_shift_root(f, -14.0)
			add_open(f, 1, "body", "leaning on a tree", by)
		"table":
			var thing: String = arena.thing(s.tile)
			b.say("%s goes through the %s." % [f.name, thing], "slam", {"target": f.id})
			b.damage(by, f, part_in(f, "body"), roundf(hard * 0.8), {"wound": "bruise", "technique": "the furniture"})
			_smash(s.tile, Vector2(s.tile) + Vector2(0.5, 0.5))
			moment(0.5, "%s was thrown through the %s." % [f.name, thing], [by, f])
			_shift_root(f, -14.0)


## It breaks, and the pieces come down at `to`.
func _smash(t: Vector2i, to: Vector2) -> void:
	var gone: Dictionary = arena.send(t, to, true)
	b.say("The %s is now several pieces of %s." % [gone.name, {"tile": "clay"}.get(gone.mat, gone.mat)], "smash", gone)


## Kicked across the yard into somebody. A light thing breaks on them; a good solid one may not.
func _send(t: Vector2i, me, foe) -> void:
	var dir: Vector2 = (foe.pos - me.pos).normalized()
	var gone: Dictionary = arena.send(t, foe.pos + dir * 0.7, b.rng.randf() < 0.55)
	gone["target"] = foe.id
	b.say("The %s breaks over %s." % [gone.name, foe.name] if gone.broke else "The %s bounces off %s and comes to rest behind them." % [gone.name, foe.name], "smash", gone)


## Something the size of a hall does not walk round the benches.
func _trample(f) -> void:
	for tries in 3:
		var t = arena.loose_near(f.pos, f.radius)
		if t == null:
			return
		_smash(t, Vector2(t) + Vector2(0.5, 0.5))


func in_water(f) -> bool:
	return f.high == "" and arena.at(Arena.tile_of(f.pos)) == Arena.WATER


func _soak(f) -> void:
	f.status["wet"] = 1
	if arena.real and f.gear != null and f.who.sim.get("outdoors") != null:
		f.who.sim.outdoors.medicine.wet[f.who.id] = 1.0       # their robe is wet after the fight, too
	_shift_root(f, -14.0)


## It charged, you were not there, and something else was.
func _crash(me, beast) -> void:
	var water = arena.nearest(me.pos, Arena.WATER, 1.8)
	var wall = arena.nearest(me.pos, Arena.WALL, 2.2)
	beast.pos = arena.land(me.pos)
	beast.moved = true
	go(me, arena.slide(me.pos, (me.pos - beast.pos).orthogonal() + Vector2(0.01, 0), 1.8).pos)
	beast.status.erase("bait")
	if water != null and arena.nearest(me.pos, Arena.WALL, 1.6) == null:
		b.say("The %s goes into the pond, and most of the pond comes out." % beast.name, "splash", {"target": beast.id, "at": water})
		_bar(beast, -60.0)
		add_open(beast, 3, "body", "wallowing in a pond", me)
	else:
		if wall != null:
			arena.strike_wall(wall, 45.0, beast.src)
		b.say("The %s runs into the wall. The wall shakes from end to end." % beast.name, "slam", {"target": beast.id, "wall": wall})
		var part := part_in(beast, "head")
		b.damage(me, beast, part, roundf(beast.max_hp * 0.07), {"wound": "bruise", "technique": "the wall"})
		_bar(beast, -45.0)
		add_open(beast, 3, "neck", "with its head in a wall", me)
	moment(1.0, "%s stood still until the %s could not stop." % [me.name, beast.name], [me, beast])


## One friend throws another into the fight.
func _launch(me, foe) -> void:
	var g = closest(me, b.friends(me).filter(func(x): return x.control != "player" and (R.has_sword(x) or R.empty_hands(x))))
	if g == null or foe == null:
		return
	approach(g, foe)
	strike(g, foe, {"name": "flying strike", "dmg": 1.4, "root": 30.0, "push": 2.0, "tags": ["heavy", "high", "leap"],
		"anim": "leap_cut" if R.has_sword(g) else "fly_kick"}, "head")


# ================================================================ openings

func add_open(f, grade: int, group: String, text: String, by = null) -> void:
	if not f.alive() or grade <= 0:
		return
	if group == "tech":
		group = str(Data.row("flaws", f.last_tech.flaw).get("group", "body")) if f.last_tech != null and f.last_tech.flaw != "" else "body"
	if R.parts_of(f, group).is_empty():
		group = "body"
	grade = mini(grade, 3)
	for o in f.openings:
		if o.group == group:
			if grade > o.grade:
				o.grade = grade
				o.text = text
			return
	f.openings.append({"grade": grade, "group": group, "text": text, "seen": true, "by": by.id if by != null else 0})
	if grade > 1:       # a hint is shown on their plate, not shouted
		b.say("%s %s %s: %s (%s)." % [f.name, "has" if text.begins_with("its ") else "is", text, GRADE_WORD[grade], group], "opening", {"target": f.id, "grade": grade, "group": group})


func opening_at(f, part) -> Dictionary:
	if part != null:
		for o in f.openings:
			if o.group == part.group:
				return o
	return {}


## The best opening on foe that `me` knows about, or null.
func known_opening(me, foe):
	var best = null
	for o in foe.openings:
		if (o.seen or me.flaws.has(o.get("tech", ""))) and (best == null or o.grade > best.grade):
			best = o
	return best


## A technique leaves its flaw behind it. How bad depends on the moment.
func leave_flaw(att, t, landed: bool) -> void:
	if t == null or not att.alive():
		return
	if t.flaw == "":
		return
	var fl := Data.row("flaws", t.flaw)
	var fx := facts(att, closest(att, b.foes(att)))
	var grade := int(t.grade)
	for w in fl.worse:
		if fx.has(w):
			grade += 1
			break
	if not landed:
		grade += 1
	if grade > 1 and att.stats.fighting > 0.7:
		grade -= 1           # a master hides it
	grade = clampi(grade, 1, 3)
	var known: bool = b.fighters.any(func(g): return g.side != att.side and g.alive() and g.flaws.has(t.id))
	att.openings.append({"grade": grade, "group": fl.group, "text": fl.story, "seen": false, "tech": t.id, "by": 0})
	if known and grade > 1:
		b.say("%s ends %s %s: %s (%s)." % [att.name, t.name, fl.story, GRADE_WORD[grade], fl.group], "opening",
			{"target": att.id, "grade": grade, "group": fl.group})


## Everyone who sees a technique may see through it. The more often, the better the odds.
func witness(att, t) -> void:
	if t == null or t.flaw == "":
		return
	att.flaws[t.id] = true       # you always know your own
	for g in b.fighters:
		if g == att or not g.alive() or g.kind == "beast" or g.flaws.has(t.id):
			continue
		if str(t.get("school", "-")) == g.style_name:
			g.flaws[t.id] = true
			continue
		if _spots(g.seen, g.flaws, t, g.wits):
			b.say("%s sees through %s: it always ends %s." % [g.name, t.name, Data.row("flaws", t.flaw).story], "insight", {"target": g.id})
		_steal(g.who if g.gear != null else null, g.seen, g.stolen, t, g.wits, g.style_name)
	for w in watchers:
		if w.get("kungfu_seen") == null or w.kungfu_flaws.has(t.id):
			continue
		var wits: float = float(w.skills.get("scripture", 0.3))
		_spots(w.kungfu_seen, w.kungfu_flaws, t, wits)
		_steal(w, w.kungfu_seen, w.kungfu_stolen, t, wits, str(w.style.get("name", "")))


func _spots(seen: Dictionary, flaws: Dictionary, t: Dictionary, wits: float) -> bool:
	seen[t.id] = int(seen.get(t.id, 0)) + 1
	if b.rng.randf() < (0.06 + 0.10 * int(seen[t.id]) + 0.35 * wits) * float(Tech.tier_of(t).spot):
		flaws[t.id] = true
		return true
	return false


## Watch a move often enough and you may walk away with it.
func _steal(d, seen: Dictionary, stolen: Array, t: Dictionary, wits: float, own: String) -> void:
	if d == null or int(seen.get(t.id, 0)) < 4 or not t.has("school") or t.school == own:
		return
	if stolen.any(func(x): return x.id == t.id) or d.kungfu_learned.any(func(x): return x.id == t.id) or b.rng.randf() > 0.05 + wits * 0.12:
		return
	stolen.append(Tech.copied(t))
	b.say("%s has watched %s often enough to try it." % [d.short_name(), t.name], "insight")
	d.add_memory("Taught myself %s by watching it. My version leans a little." % t.name, 0.6)
	moments.append({"weight": 0.6, "text": "%s stole %s with nothing but both eyes." % [d.short_name(), t.name], "minute": b.minute, "actors": []})


# ================================================================ what the situation adds to a blow

func tags_of(att, kind: String, move, t) -> Array:
	if att.kind == "beast":
		var m := manner(att, move)
		var out: Array = Data.file("beasts").manners[m].tags.duplicate() if m != "" else ["heavy"]
		return out
	var tags: Array = t.tags.duplicate() if t != null else ([["swing"], ["straight"]][0 if kind in ["sword", "sever", "tool", "disarm"] else 1]).duplicate()
	if kind in ["sword", "sever", "disarm"]:
		tags.append("sword")
	return tags


func aim_bonus(att, def, part, t = null, tags: Array = []) -> float:
	var n := 0.0
	var o := opening_at(def, part)
	if not o.is_empty():
		n += OPEN_AIM[o.grade]
	if plain:
		n += Stats.aim(att, def, t)
	elif t != null:
		n += float(t.get("aim", 0)) - 8.0 * mini(3, maxi(0, int(att.tried.get(t.id, 0)) - 1))    # never the same trick twice
	if att.status.has("blind"):
		n -= 30.0
	if def.status.has("veil"):
		n -= 22.0
	if att.high != "":
		n += 10.0
	elif def.high == "up" and not "leap" in tags and not "high" in tags:
		n -= 18.0
	if def.root < 35.0:
		n += 8.0
	if att.heart < 35.0:
		n -= 8.0
	n -= float(Data.row("stances", def.stance).get("holds", {}).get("dodge", 0)) * 0.4 if def.stance != "" else 0.0
	return n


func open_bite(def, part) -> float:
	var o := opening_at(def, part)
	return 0.0 if o.is_empty() or def.kind == "beast" else def.max_hp * OPEN_BITE[o.grade]


func dmg_mult(att, def, part, a: Dictionary) -> float:
	var x := 1.0
	var o := opening_at(def, part)
	if not o.is_empty():
		x *= OPEN_DMG[o.grade]
	var t = a.get("tech")
	if a.get("feint", false):
		x *= FEINT_DMG
	if t != null:
		x *= Stats.damage(att, def, t) if plain else float(t.dmg)
		x *= 1.0 - STALE_DMG * stale(att, def, t)
		if t.get("soft", false):
			x /= maxf(0.1, hide(att, def, part))
		if not plain and float(Data.row("qi", t.qi).get("do", {}).get("pierce", 0)) > 0.0 and def.kind == "beast":
			x *= 1.35
		x *= _phases(str(t.element), def)
	if def.stance != "" and def.kind == "disciple":
		x *= 1.0 - 0.5 * float(Data.row("stances", def.stance).get("holds", {}).get("guard", 0))
	# Friends who fight a beast from different sides fight better.
	if def.kind == "beast" and att.kind == "disciple":
		x *= 1.0 + 0.06 * mini(3, b.friends(att).filter(func(g): return gap(g, def) <= NEAR and g.affection >= 0.5).size())
	if a.kind in ["sword", "sever"] and att.gear != null:
		x *= _blade(att, def)
	return x


func _phases(element: String, def) -> float:
	if element == "":
		return 1.0
	var theirs := ""
	if def.kind == "beast" and def.src != null:
		theirs = str(def.src.phase)
	elif def.who != null and def.who.get("style") is Dictionary:
		theirs = str(def.who.style.get("element", ""))
	return preload("res://scripts/martial_arts.gd").phase_mult(element, theirs)


# ---------------------------------------------------------------- legendary blades

func blade_of(f):
	if f.gear == null or not f.who.has_method("wielded_blade"):
		return null
	var w = f.who.wielded_blade()
	return w.get("data") if w is Dictionary else null


## A legendary blade's rank and steel, and the bane that may be awake.
func _blade(att, def) -> float:
	var bd = blade_of(att)
	if bd == null or bd.is_broken():
		return 1.0
	var x: float = clampf(bd.strike_mult(att.who.id), 0.5, 2.0)
	var res: Dictionary = bd.bane_check(bane_facts(att, def))
	return x * float(res.mult)


func bane_facts(att, def) -> Dictionary:
	var sky: Dictionary = arena.sky(att.pos)
	var ctx := {"day": not sky.has("night"), "rain": sky.has("rain"), "honesty": att.who.tv("honesty"), "kindness": att.who.tv("kindness")}
	if arena.sim != null:
		ctx.today = arena.sim.day()
	if def.kind == "beast" and def.src != null:
		ctx.target_phase = str(def.src.phase)
		ctx.target_kind = str(preload("res://scripts/beast_data.gd").BASES[def.src.base_id]["name"])
	elif def.who != null and def.who.get("style") is Dictionary:
		ctx.target_phase = str(def.who.style.get("element", ""))
	return ctx


## Steel on steel, or steel on hide: legendary blades wear part by part again.
func _wear(f, amount: float, by: String) -> void:
	if b.mode == "spar":
		return
	var bd = blade_of(f)
	if bd == null:
		return
	var w: Dictionary = bd.wear(b.rng, amount, "", by)
	if w.get("broke", false) and str(w.text) != "":
		b.say(w.text, "blade", {"target": f.id})
		moment(0.8, str(w.text), [f])


func _bane_shows(att, def) -> void:
	var bd = blade_of(att)
	if bd == null:
		return
	var woke := str(bd.bane_check(bane_facts(att, def)).bane)
	if woke != "" and bd.learn_bane(woke):
		b.say("%s %s." % [bd.blade_name, bd.BANES[woke].flinch], "blade", {"target": att.id})
		moment(0.7, "%s's blade %s." % [att.name, bd.BANES[woke].flinch], [att])


# ================================================================ after a blow

## It landed for dmg on part. blocked: they had a guard up.
func landed(a: Dictionary, target, part, dmg: float, blocked: bool) -> void:
	var att = a.att
	var t = a.get("tech")
	if a.kind in ["sword", "sever"] and att.gear != null:
		_bane_shows(att, target)
		if blocked or target.kind == "beast":
			_wear(att, 0.12 if blocked else 0.08, "hide" if target.kind == "beast" else target.name)
	if blocked and R.has_sword(target) and target.gear != null:
		_wear(target, 0.12, att.name)
	if not target.alive():
		return
	var soft := 0.45 if blocked else 1.0
	if plain:
		var done := Stats.landed(att, target, t, str(a.get("reaction", "")))
		if done != "":
			b.say(done, "effect", {"target": target.id})
	var live: Array = awake(t, facts(att, target)) if not plain and t != null and not blocked and not t.get("secrets", []).is_empty() else []
	var o := opening_at(target, part)
	if not o.is_empty() and not blocked:
		target.openings.erase(o)
		var line := "%s takes the opening: %s %s %s." % [att.name, target.name, "had" if o.text.begins_with("its ") else "was", o.text]
		b.say(line, "exploit", {"att": att.id, "target": target.id, "grade": o.grade})
		moment(0.25 * o.grade, "%s caught %s %s." % [att.name, target.name, o.text], [att, target])
		_shift_root(target, [0.0, -8.0, -20.0, -34.0][o.grade])
		_bar(target, [0.0, -5.0, -15.0, -28.0][o.grade])
	var root := 9.0
	var push := 0.0
	if t != null:
		var sk := Data.row("strikes", t.strike)
		var q: Dictionary = Data.row("qi", t.qi).get("do", {})
		root = float(t.get("root", sk.get("root", 10))) + float(q.get("root", 0)) - float(q.get("foe_root", 0))
		push = float(t.get("push", sk.get("push", 0))) + float(q.get("push", 0))
		_bar(target, (float(sk.get("atb", 0)) + float(q.get("foe_atb", 0))) * soft)
		_shift_heart(target, float(q.get("foe_heart", 0)) * soft)
		if q.has("steal_atb"):
			_bar(target, -float(q.steal_atb) * soft)
			_bar(att, float(q.steal_atb) * soft)
		if q.has("stick") and not blocked:
			add_open(target, 1, "arm", "stuck to %s's sleeve" % att.name, att)
		if sk.has("disarm") and R.has_sword(target) and not blocked and part.group == "arm" and b.rng.randf() < float(sk.disarm):
			b.disarm(target, "%s takes the sword out of %s's hand with %s!" % [att.name, target.name, t.name])
			moment(0.7, "%s took %s's sword with %s." % [att.name, target.name, t.name], [att, target])
		if sk.has("leaves") and not blocked:
			add_open(target, GRADES[sk.leaves[0]], sk.leaves[1], sk.leaves[2], att)
	elif att.kind == "beast":
		root = 26.0
		push = 2.4 if "rush" in a.tags else (1.6 if "heavy" in a.tags else 0.6)
	if not blocked and dmg > target.max_hp * 0.04 and target.kind == "disciple":
		push = maxf(push, 0.7)          # a clean blow always moves you
	# Drunk on wet stones, one leg in the air: footing is what the ground says it is.
	if about(target).has("slick"):
		root *= 1.3
	_shift_heart(target, -4.0 - 40.0 * dmg / target.max_hp)
	_shift_root(target, -root * soft)
	if push * soft >= 0.5 and target.alive():
		knock(target, target.pos - att.pos if target.pos != att.pos else Vector2.RIGHT, push * soft, att)
	if not live.is_empty():
		_secrets(a, target, part, live)


## A blow is over, hit or miss: the attacker is left standing in what they did.
func finished(a: Dictionary, hit: bool) -> void:
	var att = a.att
	a.def.status.erase("veil")
	if att.kind == "beast":
		var m := manner(att, a.move)
		if m != "" and not att.openings.any(func(o): return o.grade == 3):
			var row: Dictionary = Data.file("beasts").manners[m]
			add_open(att, GRADES[row.after[0]] + (0 if hit else int(row.miss)), row.after[1], row.after[2])
		return
	if a.tech != null and not a.get("done", false):
		a.done = true
		witness(att, a.tech)
		if not a.get("no_flaw", false):
			leave_flaw(att, a.tech, hit)


# ================================================================ answers

func dodge_bonus(def, a: Dictionary) -> float:
	var n := Stats.dodge(def, a.get("tech")) if plain else 0.0
	if def.stance != "":
		n += float(Data.row("stances", def.stance).get("holds", {}).get("dodge", 0))
	if def.root < 35.0:
		n -= 12.0
	if a.att.status.has("blind"):
		n += 15.0
	if a.tech != null and Data.row("steps", a.tech.step).get("do", {}).has("hidden"):
		n -= 12.0
	if about(def).has("slick"):
		n -= 6.0
	return n


func answers(def, a: Dictionary) -> Array:
	var out: Array = []
	if plain or def.kind == "beast":
		return out
	var fx := facts(def, a.att, a)
	var fill := _fill(def, a.att)
	fill.move = a.tech.name if a.tech != null else str(a.move.get("name", "that")) if a.move is Dictionary else "that"
	a.fill = fill
	a.facts = fx
	for r in Data.rows("answers", "answers"):
		if Data.allows(r.when, fx):
			var x := built(def, a, {"feet": r.pieces[0], "hands": r.pieces[1], "scene": r.pieces[2]})
			if x.named == r.id:
				out.append({"type": "kf", "id": r.id, "label": words(r.name, def, a.att, fill), "hz": r.hz, "cost": x.cost,
					"ok": x.ok, "chance": x.chance, "take": x.take, "pieces": r.pieces})
	out.append({"type": "build", "label": "Build a response", "cost": 0.0, "ok": true})
	return out


## How much better or worse the defender is than whoever is striking. Knowing exactly how a move is
## thrown makes up for being weaker: the gap in it is there for anybody.
func edge(def, a: Dictionary, skill: float) -> float:
	var n: float = (skill - R.precision(a.att)) * 35.0 + (def.realm - R.realm_of(a.att, b.T)) * 4.0
	return maxf(0.0, n) if a.facts.has("in:known") else n


func answer_odds(def, a: Dictionary, r: Dictionary) -> float:
	var c: float = float(r.odds) + edge(def, a, stat(def, r.get("stat", "")))
	c += (def.root - 70.0) * 0.12
	c += float(Data.row("stances", def.stance).get("holds", {}).get("answer", 0)) if def.stance != "" else 0.0
	if def.status.has("blind"):
		c -= 25.0
	return c


## The builder's rows, filtered to what makes sense now.
func builder(def, a: Dictionary) -> Dictionary:
	var out := {}
	for part in PARTS:
		out[part] = Data.rows(part, "answers").filter(func(r): return Data.allows(r.get("when", []), a.facts))
	return out


## What somebody has leaned on in this fight, the other side has learned to expect.
func habit(def, feet: String, hands: String) -> float:
	return HABIT * (mini(4, int(def.used.get("feet:" + feet, 0))) + 0.7 * mini(4, int(def.used.get("hands:" + hands, 0))))


## A response, joined from one row each: {cost, chance, take, label, hz, rows, named}. When the
## pieces are the ones a known answer is made of, it is that answer. The chance is for a blow that
## is what it looks like (see feints).
func built(def, a: Dictionary, c: Dictionary) -> Dictionary:
	var ids := {"feet": c.get("feet", "hold"), "hands": c.get("hands", "cover"), "scene": c.get("scene", "none"), "voice": c.get("voice", "silent")}
	var rows: Array = PARTS.map(func(p): return Data.row(p, ids[p], "answers"))
	var voice: Dictionary = rows[3]
	var row := {}
	for r in Data.rows("answers", "answers"):
		if r.pieces == [ids.feet, ids.hands, ids.scene] and Data.allows(r.when, a.facts):
			row = r
	var cost := 0.0
	var odds := 0.0
	var take := 0.0
	var allowed: bool = rows.all(func(r): return not r.is_empty() and Data.allows(r.get("when", []), a.facts))
	if not row.is_empty():
		cost = float(row.cost) + float(voice.get("cost", 0))
		odds = answer_odds(def, a, row) + float(voice.get("odds", 0)) + Data.weigh(voice, a.facts)
		take = float(row.take)
		allowed = Data.allows(voice.get("when", []), a.facts)
	else:
		cost = 8.0
		odds = 36.0
		for r in rows:
			cost += float(r.get("cost", 0))
			odds += float(r.get("odds", 0)) + Data.weigh(r, a.facts)
		var skill: float = (def.stats.footwork + def.stats.fighting) * 0.5
		odds += edge(def, a, skill) + (def.root - 70.0) * 0.12 - (25.0 if def.status.has("blind") else 0.0)
		take = float(rows[1].get("take", 1.0)) * float(rows[2].get("take_mult", 1.0))
		if rows[0].has("evade"):
			take *= 0.4
	odds = minf(odds, 92.0) - habit(def, ids.feet, ids.hands)       # a sure thing wears out too
	var label: String = words(str(row.name), def, a.att, a.fill) if not row.is_empty() else "%s, %s" % [rows[0].get("name", ""), str(rows[1].get("name", "")).to_lower()]
	return {"cost": cost, "chance": maxf(odds, 4.0), "take": take, "rows": rows, "ids": ids, "ok": allowed and def.atb >= cost,
		"named": row.get("id", ""), "row": row, "label": label,
		"hz": str(row.hz) if not row.is_empty() else "".join(rows.map(func(r): return r.get("hz", "")))}


# ---------------------------------------------------------------- feints (虛實)

## How likely this fighter is to throw an empty blow (虛招) before the real one. The more often the
## other side has read them right, the more they lie.
func feint_chance(att, def) -> float:
	if att.kind == "beast" or def.kind == "beast":
		return 0.0
	return clampf(0.06 + 0.26 * att.wits + 0.07 * int(def.used.get("~read", 0)), 0.0, 0.45)


## Chance that the defender notices something wrong with the blow: when it is a feint, and when it isn't.
func cue_chance(att, def, t, feint: bool) -> float:
	if t != null and def.flaws.has(t.id):
		return 1.0 if feint else 0.0       # they know how this one is really thrown
	return clampf(0.35 + 0.5 * def.wits - 0.3 * att.wits + 0.1 * (int(att.used.get("~feint", 0)) - 1), 0.1, 0.9) if feint else 0.1


## Settle whether this blow is what it looks like, and what the defender sees of that.
func disguise(a: Dictionary, wanted = null) -> void:
	var att = a.att
	a.feint = false
	a.cue = false
	if plain or a.get("tech") == null or a.area or att.kind == "beast" or a.def.kind == "beast" or a.tech.get("strike", "") == "":
		return
	a.feint = bool(wanted) if wanted != null else b.rng.randf() < feint_chance(att, a.def)
	if a.feint and att.atb - FEINT_COST < DEBT:
		a.feint = false          # nobody lies on an empty stomach
	if a.feint:
		att.atb -= FEINT_COST
		att.used["~feint"] = int(att.used.get("~feint", 0)) + 1       # a liar gets known for it
	a.cue = b.rng.randf() < cue_chance(att, a.def, a.tech, a.feint)


## Try an answer. Returns the share of the blow that still gets through (0: none of it).
func answer(def, a: Dictionary, r: Dictionary) -> float:
	var att = a.att
	if not a.has("facts"):
		answers(def, a)
	var pick := r
	if r.type == "kf":
		var known := Data.answer(r.id)
		if known.is_empty():
			return 1.0
		pick = {"feet": known.pieces[0], "hands": known.pieces[1], "scene": known.pieces[2], "voice": r.get("voice", "silent"), "read": r.get("read", "real")}
	var x := built(def, a, pick)
	if not x.ok:
		return 1.0
	def.atb -= x.cost
	var feint: bool = a.get("feint", false)
	var called: bool = pick.get("read", "real") == "feint"
	var chance: float = x.chance + (0.0 if feint == called else -FOOLED) + (READ_RIGHT if feint and called else 0.0)
	var won: bool = b.rng.randf() * 100.0 < chance
	for key in ["feet:" + str(x.ids.feet), "hands:" + str(x.ids.hands)]:
		def.used[key] = int(def.used.get(key, 0)) + 1
	def.used["~read"] = maxi(0, int(def.used.get("~read", 0)) + (1 if won else -1))
	var row: Dictionary = x.row
	var voice: Dictionary = x.rows[3]
	var line := ""
	var anim: String
	var story := 0.35 if won else 0.1
	if not row.is_empty():
		line = words(str(row.win if won else row.lose), def, att, a.fill)
		anim = row.anim
		story = float(row.get("story", 0)) * (1.0 if won else 0.4)
	else:
		var scene: String = str(x.rows[2].get("text", ""))
		line = words("%s and %s%s." % [x.rows[0].text, x.rows[1].text, "" if scene == "" else ", " + scene], def, att, a.fill).replace(" and and ", " and ")
		line += "" if won else " It is not enough."
		anim = x.rows[1].get("anim", "parry")
		if x.rows[1].has("blade_anim") and R.has_sword(def):
			anim = x.rows[1].blade_anim
		elif x.rows[0].has("anim") and x.rows[1].id in ["empty", "cover"]:
			anim = x.rows[0].anim
	if voice.has("line"):
		line = words(str(voice.line), def, att, a.fill) + " " + line
	if feint and called:
		line = words("%s does not look at the blow. It was never the real one. " % def.name, def, att, a.fill) + line
	elif feint and not won:
		line = "The blow was a lie. The real one comes from the other side. " + line
	elif called and not feint:
		line = "%s waits for the real blow. That was the real blow. " % def.name + line
	b.say(line, "answer", {"att": def.id, "def": att.id, "target": def.id, "anim": anim, "won": won, "miss": won and x.take <= 0.0,
		"speak": row.has("speak") or voice.has("line"), "feint": feint, "called": called,
		"heave": not won and row.get("do", {}).has("shield_thing"),
		"foe_anim": str(a.tech.get("anim", "")) if a.get("tech") != null else ""})
	moment(story, line, [def, att])
	if row.get("id", "") == "spring_trap":
		def.status.erase("trap")
	if won:
		if not row.is_empty():
			apply(row["do"], def, att)
			apply(voice.get("do", {}), def, att)
		else:
			for piece in x.rows:
				apply(piece["do"], def, att)
		if feint and called and att.alive():
			add_open(att, 3, "body", "caught in the middle of a lie", def)
			moment(0.8, "%s saw through %s's feint." % [def.name, att.name], [def, att])
		return x.take
	apply(row.get("fail", {}), def, att)
	return float(row.get("fail_mult", 1.05))


# ================================================================ the AI's judgement

## What a disciple does with a full bar: a technique, a trick, a walk, or null for a plain blow.
func ai_choice(f, foe) -> Dictionary:
	for g in b.foes(f):
		var seen = known_opening(f, g)
		if seen != null and (known_opening(f, foe) == null or seen.grade > known_opening(f, foe).grade):
			foe = g
	var fx := facts(f, foe)
	var known = known_opening(f, foe)
	var choices: Array = []
	for t in usable_techs(f):
		if b.terms_block("sword" if t.blade else "kungfu"):
			continue
		var cost := tech_cost(f, t, foe)
		if f.atb < minf(f.cap, 100.0):
			continue
		var w := 1.2 * float(t.dmg) * 100.0 / cost + float(t.get("root", Data.row("strikes", t.strike).get("root", 0))) * 0.01
		w /= 1.0 + 1.0 * int(f.tried.get(t.id, 0))
		w *= 1.0 - STALE_DMG * stale(f, foe, t)
		w *= 1.0 + 0.15 * (int(t.get("tier", 1)) - 1)
		w *= 1.0 + 0.5 * awake(t, fx).size()       # they wait for the rain, too
		if foe.flaws.has(t.id):
			w *= 0.6
		var aim: String = Data.row("strikes", t.strike).aim
		if known != null and known.group == aim:
			w *= 1.0 + 0.5 * known.grade
		choices.append([w * 1.4, {"type": "tech", "tech": t, "id": t.id, "target": foe, "part": ai_part(f, foe, aim, known)}])
	if plain:
		return _best_tech(f, foe, choices, known)
	var dirty_ok: bool = f.who == null or not f.who.has_method("tv") or f.who.tv("honesty") < 0.55
	for t in Data.rows("tricks", "tricks"):
		if f.atb < float(t.cost) or not can_trick(f, t, fx) or (t.has("dirty") and not dirty_ok):
			continue
		if known != null and known.grade >= 2 and float(t["do"].get("dmg", 0)) <= 0.0:
			continue        # do not talk while the door is open
		var w: float = float(t.ai) * trick_odds(f, foe, t) / 100.0 * (0.32 if b.mode == "hunt" else 0.5)
		w /= 1.0 + 1.5 * int(f.used.get(t.id, 0))
		choices.append([w, {"type": "trick", "id": t.id, "target": foe}])
	choices.append_array(_walks(f, foe, fx))
	if choices.is_empty():
		return {}
	var total := 0.6
	for c in choices:
		total += c[0]
	var roll: float = b.rng.randf() * total
	for c in choices:
		roll -= c[0]
		if roll < 0.0:
			return c[1]
	return {}


## In a plain fight people think one move ahead (tech_stats.gd choose): mostly the best one, not always.
func _best_tech(f, foe, choices: Array, known) -> Dictionary:
	if choices.is_empty():
		return {}
	var worth := Stats.choose(f, foe, choices.map(func(c): return c[1].tech))
	var total := 0.0
	for i in choices.size():
		var t: Dictionary = choices[i][1].tech
		var w: float = worth[i] * maxf(0.1, 1.0 - 0.35 * stale(f, foe, t))
		if known != null and known.group == Data.row("strikes", t.strike).aim:
			w *= 1.0 + 0.2 * known.grade
		choices[i][0] = pow(maxf(0.01, w), 3.0)
		total += choices[i][0]
	var roll: float = b.rng.randf() * total
	for c in choices:
		roll -= c[0]
		if roll <= 0.0:
			return c[1]
	return choices.back()[1]


func ai_part(f, foe, group: String, known) -> Dictionary:
	if known != null and b.rng.randf() < 0.85:
		return part_in(foe, known.group)
	if foe.kind == "beast":
		return b.ai_aim(f, foe)
	return part_in(foe, group)


## What the effect that still gets past a guard is worth avoiding.
func _dread(def, a: Dictionary, reaction: String) -> float:
	var t = a.get("tech")
	return 0.12 if t != null and Stats.effect_of(t) != "" and not Stats.has(def, Stats.effect_of(t)) and Stats.gets_past(t, reaction) else 0.0


## The best-looking answer, weighed against the plain ones. {} to leave it to the old rules.
func ai_answer(a: Dictionary) -> Dictionary:
	var def = a.def
	var best := {}
	var score := 0.0
	# Something about the blow is wrong: most people trust that feeling, the slow ones less.
	var read := "feint" if a.get("cue", false) and b.rng.randf() < 0.45 + 0.5 * def.wits else "real"
	for o in a.options:
		if not o.ok:
			continue
		var s := 0.0
		match str(o.type):
			"dodge":
				s = float(o.chance) / 100.0 * 1.0
			"block":
				s = 1.0 - minf(1.0, 0.5 * Stats.guard(def, a.get("tech"), "block")) - _dread(def, a, "block") if plain else 0.55
			"deflect":
				s = 1.0 - minf(1.0, 0.25 * Stats.guard(def, a.get("tech"), "deflect")) - _dread(def, a, "deflect") if plain else 0.72
			"kf":
				o = o.merged({"read": read})
				s = float(o.chance) / 100.0 * (1.15 - float(o.take)) + 0.04 * float(Data.answer(o.id).get("ai", 1))
			"build":
				var pick := _ai_build(def, a)
				if pick.is_empty():
					continue
				s = float(pick.chance) / 100.0 * (1.1 - float(pick.take))
				o = pick.merged({"read": read})
			_:
				continue
		s -= float(o.cost) / 260.0
		s *= 0.8 + b.rng.randf() * 0.4
		if s > score:
			score = s
			best = o
	return best


func _ai_build(def, a: Dictionary) -> Dictionary:
	if def.wits < 0.35 or b.rng.randf() > 0.4:
		return {}
	var rows := builder(def, a)
	var best := {}
	for _i in 4:
		var p := {"feet": b.pick(rows.feet).id, "hands": b.pick(rows.hands).id, "scene": b.pick(rows.scene).id, "voice": b.pick(rows.voice).id}
		var x := built(def, a, p)
		if x.ok and (best.is_empty() or x.chance * (1.1 - x.take) > best.chance * (1.1 - best.take)):
			best = {"type": "build", "chance": x.chance, "take": x.take, "cost": x.cost}
			best.merge(p)
	return best


## Someone standing in front of a friend takes what was meant for them.
func warded(def):
	for g in b.friends(def):
		if g.status.has("ward") and g.warding == def and gap(g, def) <= NEAR:
			return g
	return null
