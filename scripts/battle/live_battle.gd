extends RefCounted
## An ATB battle (atb_battle.gd, docs/battle-system-design.md) fought in the live Season: duels,
## spars and beast fights between the real disciples and the real Great Beast. combat.gd runs one
## of these for each fight, a game minute at a time (one battle minute = one minute on the temple
## clock), and after every minute sync() writes what happened back onto the real people and beast:
## wounds, crippled limbs, broken beast parts, who is Down. The same rules the battle view uses
## (battle_sim_screen.gd), so a fight comes out the same whether anyone is watching or not.
##
## Every fighter here is AI. When you fight, the battle view opens instead (play_mode.gd).

const R = preload("res://scripts/battle/atb_rules.gd")
const Battle = preload("res://scripts/battle/atb_battle.gd")
const Arena = preload("res://scripts/kungfu/arena.gd")
const Story = preload("res://scripts/kungfu/story.gd")

var combat                      # combat.gd: logging, the blow signal, the encounter
var battle                      # atb_battle.gd
var mode := "duel"              # "duel", "spar", "hunt"
var real := {}                  # fighter id -> the real disciple or beast
var _last_hp := {}              # fighter id -> hp at the last sync
var _ev_seen := 0
var _last_att := 0              # the attacker of the attack being resolved (for misses)


## keep_temple: nothing the fighters do breaks the temple (history before the Season).
func _init(c, m: String, seed_value: int, keep_temple := false) -> void:
	combat = c
	mode = m
	var opts := {"fighters": [], "mode": m, "terms": "any", "fire": false, "seed": seed_value}
	if c != null and c.sim != null and c.sim.get("map") != null:
		opts.kungfu = Arena.of_map(c.sim, Vector2.ZERO, 0.0, 200.0)
		opts.kungfu.real = not keep_temple
	opts.plain = true
	battle = Battle.new(opts)
	_ev_seen = battle.events.size()


## A disciple as a fighter: their skills as battle stats, as hurt as they are now.
static func disciple_fighter(d, side: String, T: Dictionary):
	var sk: Dictionary = d.skills if d.get("skills") is Dictionary else {}
	var spec := {"kind": "disciple", "side": side, "who": d, "control": "ai",
		"name": str(d.short_name()) if d.has_method("short_name") else "Disciple",
		"stats": {"breathing": float(sk.get("breathing", 0.3)), "body": float(sk.get("strength", 0.3)),
			"fighting": float(d.get("fighting") if d.get("fighting") != null else 0.3),
			"striking": float(sk.get("striking", 0.3)), "footwork": float(sk.get("footwork", 0.3)),
			"stance": float(sk.get("stance", 0.3))},
		"realm": clampi(int(d.get("realm") if d.get("realm") != null else 0), 0, 3),
		"weapon": "none",
		"blade": "plain", "affection": 0.5}
	var f = R.make_disciple(spec, T)
	R.bind_gear(f)
	f.hp = maxf(1.0, roundf(f.max_hp * float(d.health())))
	R.carry_limbs(f, d)
	return f


## The real beast as a fighter, as hurt as it is now (its broken parts stay broken).
static func beast_fighter(b, side: String, T: Dictionary):
	var f = R.make_beast(b, T, side)
	f.hp = maxf(1.0, roundf(f.max_hp * float(b.health())))
	R.carry_beast_parts(f,b)
	return f


func has(node) -> bool:
	return fighter_of(node) != null


func fighter_of(node):
	for f in battle.fighters:
		if real.get(f.id) == node:
			return f
	return null


## Brings someone into the fight on a side (a beast fight takes newcomers as they arrive).
func add(node, side: String):
	var f = fighter_of(node)
	if f != null:
		return f
	var is_beast: bool = node.has_method("take_move_hit")
	f = beast_fighter(node, side, battle.T) if is_beast else disciple_fighter(node, side, battle.T)
	f.cap = R.cap_of(f, battle.T)
	if mode == "hunt" and not is_beast and battle.tick > 0:
		battle.arrive(f, combat.beast)
	else:
		f.atb = minf(f.cap, f.stats.stance * battle.T.atbStartStance + battle.rng.randf() * battle.T.atbStartRandom)
		if mode == "hunt" and not is_beast:
			battle.entrants[node.id] = true
	battle.fighters.append(f)
	real[f.id] = node
	if battle.flow != null:
		battle.flow.enter(f)
		battle.flow.follow(f, node.tile)
	_last_hp[f.id] = f.hp
	battle.result = {}
	return f


## Takes someone out of the fight without a result (walked away, or the battle view took over).
func drop(node) -> void:
	var f = fighter_of(node)
	if f != null and f.alive():
		f.out = "fled"


## The fight is done, one way or another: let people talk about it.
func conclude() -> void:
	Story.tell(combat.sim, battle)


func side_alive(s: String) -> Array:
	return battle.side(s)


func over() -> bool:
	return not battle.result.is_empty()


## One game minute of fighting, then the result written back to the real fighters.
func step_minute() -> void:
	_aim_beasts()
	if battle.flow != null:
		battle.flow.watchers = Story.onlookers(combat.sim, battle)
		for f in battle.fighters:
			var n = real.get(f.id)
			if f.alive() and n != null and is_instance_valid(n):
				battle.flow.follow(f, n.tile)
	# Someone Down for another reason (fire, a stray blow) is out of the fight.
	for f in battle.fighters:
		var n = real.get(f.id)
		if f.alive() and (n == null or not is_instance_valid(n) or n.is_down()):
			battle.out_of(f, "down", "%s is down." % f.name)
		elif f.alive() and f.kind == "disciple":
			# Changes since the previous sync (fire, poison, healing) already
			# happened on the map. Only charge new ATB damage on writeback.
			f.hp = f.max_hp * n.health()
			_last_hp[f.id] = f.hp
			battle.check_fighter(f)
	battle.check_end()
	var target: int = battle.minute + 1
	var guard := 0
	while battle.result.is_empty() and battle.minute < target and guard < 400:
		# Stop at the boundary even when a batch contains several actions.
		var period := maxi(1, int(battle.T.ticksPerMinute))
		battle.step(mini(64, period - battle.tick % period))
		guard += 1
	sync()


## Writes the battle's damage, crippled limbs, broken parts and outcomes onto the real fighters.
func sync() -> void:
	if battle.flow != null:
		battle.flow.arena.settle()
	for f in battle.fighters:
		var n = real.get(f.id)
		if n == null or not is_instance_valid(n):
			continue
		var lost: float = maxf(0.0, float(_last_hp.get(f.id, f.hp)) - f.hp) / maxf(1.0, f.max_hp)
		_last_hp[f.id] = f.hp
		if f.kind == "beast":
			if lost > 0.0:
				n.wounds["cut"] = float(n.wounds.get("cut", 0.0)) + lost * float(n.toughness)
			R.write_beast_parts(f,n,true)
			continue
		if lost > 0.0 and not n.is_down():
			R.apply_wounds(f, n, lost, mode == "spar")
		R.write_limbs(f, n, _fought(f))
		if f.out in ["down", "dead"] and not n.is_down():
			n.take_hit("cut" if mode != "spar" else "bruise", float(n.health()) + 0.05)
		if f.out == "dead" and mode == "hunt" and not n.get("dead") and n.has_method("die"):
			# A beast does not stop at Down: the worse the wounds, the likelier it finishes them.
			if combat.rng.randf() < 0.15 + 0.6 * maxf(0.0, float(n.raw_wounds()) - 1.0):
				var by = null
				for g in battle.fighters:
					if g.kind == "beast":
						by = real.get(g.id)
				n.die("beast", by)
	_tell()


## The battle's new lines: blows for the combat view (combat.gd blow signal), and the memorable
## moments for the event feed.
func _tell() -> void:
	var evs: Array = battle.events
	var log_kinds: Array = {"duel": ["crit", "cripple", "sever", "disarm", "out", "death", "fallen"],
		"hunt": ["cripple", "sever", "death", "fallen", "splash", "slam"], "spar": []}.get(mode, [])
	log_kinds += {"duel": ["splash", "slam", "exploit", "insight", "blade", "secret"], "hunt": ["blade", "secret"], "spar": ["splash"]}.get(mode, [])
	while _ev_seen < evs.size():
		var e: Dictionary = evs[_ev_seen]
		_ev_seen += 1
		var k: String = str(e.get("kind", ""))
		if k == "attack" or k == "team":
			_last_att = int(e.get("att", 0))
		if k in log_kinds and combat.sim != null:
			combat.sim.log_event(str(e["text"]), true)
		if k in ["hit", "crit", "miss", "dodge"] and e.has("target"):
			var att_id: int = int(e.get("att", _last_att))
			if att_id == 0:
				att_id = _last_att
			var att = real.get(att_id)
			var def = real.get(int(e["target"]))
			if att == null or def == null or not is_instance_valid(att) or not is_instance_valid(def):
				continue
			var hit: bool = k in ["hit", "crit"]
			var df = fighter_of(def)
			var dealt: float = float(e.get("dmg", 0)) / maxf(1.0, df.max_hp if df != null else 100.0)
			var dmg := "bruise" if mode == "spar" else str(e.get("wound", "cut"))
			var kind := "beast" if mode == "hunt" else mode
			var move := {"name": str(e.get("technique", "strike")), "verb": "strikes", "dmg": dmg, "power": 1.0, "signature": k == "crit"}
			var info := {"att": att, "def": def, "kind": kind, "move": move, "hit": hit, "near": false}
			if hit:
				info.merge({"dealt": dealt, "dmg": dmg, "part": "", "note": "", "effect": "", "stunned": false,
					"downed": def.is_down(), "limb": "", "limb_line": ""})
				if mode == "hunt" and combat.encounter != null:
					if att.has_method("take_move_hit"):
						combat.encounter.on_beast_hit(att, def)
					elif def.has_method("take_move_hit"):
						def.attackers[att.id] = true
						def.wounders[att.id] = float(def.wounders.get(att.id, 0.0)) + dealt
			else:
				info["how"] = "dodge"
			combat.blow.emit(info)


## A beast with a mind (beast_mind.gd) goes after whoever it is angry with, or came for, when
## they are in the fight; otherwise the battle's own AI picks, as in the battle view.
func _aim_beasts() -> void:
	for f in battle.fighters:
		if f.kind != "beast" or not f.alive():
			continue
		f.prefer = null
		var b = real.get(f.id)
		if b == null or not is_instance_valid(b) or b.get("brain") == null:
			continue
		for want in [b.brain.angry_at, b.brain.target_id]:
			if int(want) < 0:
				continue
			for g in battle.fighters:
				var n = real.get(g.id)
				if g.side != f.side and g.alive() and n != null and is_instance_valid(n) and n.get("id") == int(want):
					f.prefer = g
					break
			if f.prefer != null:
				break


## Who this fighter was up against, for the record of an injury.
func _fought(f) -> String:
	var foes: Array = battle.fighters.filter(func(o): return o.side != f.side).map(func(o): return o.name)
	return "hurt in a fight with %s" % ", ".join(PackedStringArray(foes.slice(0, 3))) if not foes.is_empty() else "hurt in a fight"
