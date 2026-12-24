extends RefCounted
## The new ATB battle rules (docs/battle-system-design.md), used by the in-game battle simulator
## (battle_sim_screen.gd). A GDScript port of tools/battle_sim/engine.js: keep the two in step.
##
## The battle itself is atb_battle.gd.
##
## Every number the design doc leaves open is a TUNING value; the simulator edits them and saves
## them to user://battle_tuning.json.

const TUNING_PATH := "user://battle_tuning.json"

## key: [default, label, group]
const TUNING_DEFS := {
	"atbFillBase": [1.0, "ATB fill per tick (base)", "ATB"],
	"atbBreathing": [2.0, "Fill speed at max Breathing (x)", "ATB"],
	"atbStartStance": [60.0, "Starting ATB from Stance (at max)", "ATB"],
	"atbStartRandom": [15.0, "Random extra starting ATB", "ATB"],
	"drawCost": [25.0, "Draw sword", "ATB"],
	"dropCost": [5.0, "Drop per item", "ATB"],
	"attackCost": [100.0, "Attack cost", "ATB"],
	"capRealm0": [100.0, "Bar max: Body Tempering", "ATB"],
	"capRealm1": [150.0, "Bar max: Qi Condensation", "ATB"],
	"capRealm2": [300.0, "Bar max: Foundation Establishment", "ATB"],
	"capRealm3": [500.0, "Bar max: Core Formation", "ATB"],
	"realmSpeed": [0.15, "Fill speed bonus per realm", "ATB"],
	"aiReserve": [60.0, "AI keeps this much ATB banked", "ATB"],
	"ticksPerMinute": [100.0, "Ticks per game minute", "ATB"],
	"reactCost": [30.0, "Block / deflect / dodge cost (novice)", "Reactions"],
	"reactCostMin": [15.0, "Reaction cost at max stat", "Reactions"],
	"guardCost": [45.0, "Guard an ally cost", "Reactions"],
	"dodgeBase": [50.0, "Dodge % (even footwork vs striking)", "Reactions"],
	"dodgeStatScale": [40.0, "Dodge % per point of footwork over striking", "Reactions"],
	"dodgeLegPenalty": [20.0, "Dodge % lost per crippled leg", "Reactions"],
	"dodgeFailCritX": [3.0, "Crit chance x when hit mid-dodge", "Reactions"],
	"blockMult": [0.5, "Damage taken when blocking", "Reactions"],
	"blockVsSwordMult": [0.4, "Damage taken blocking a sword", "Reactions"],
	"deflectMult": [0.25, "Damage taken deflecting", "Reactions"],
	"stanceBlockBonus": [0.3, "Stance: extra cut on block (at max)", "Reactions"],
	"aimBody": [85.0, "Aim % body", "Aiming"],
	"aimHead": [75.0, "Aim % head", "Aiming"],
	"aimArm": [70.0, "Aim % arm / wing / tail", "Aiming"],
	"aimLeg": [70.0, "Aim % leg", "Aiming"],
	"aimEye": [35.0, "Aim % eye", "Aiming"],
	"aimSmall": [55.0, "Aim % horn / tusk / small parts", "Aiming"],
	"aimNeck": [25.0, "Aim % neck (no legs crippled)", "Aiming"],
	"aimSword": [60.0, "Aim % at the opponent's sword", "Aiming"],
	"precisionScale": [40.0, "Aim % per point of striking over footwork", "Aiming"],
	"realmAimScale": [8.0, "Aim % per realm of difference", "Aiming"],
	"strayNear": [50.0, "Stray % nearest part", "Aiming"],
	"strayMid": [30.0, "Stray % next part", "Aiming"],
	"strayFar": [20.0, "Stray % far part", "Aiming"],
	"strayNeck": [2.0, "Stray % neck (always)", "Aiming"],
	"swordDamage": [24.0, "Sword base damage", "Damage"],
	"kungfuDamage": [16.0, "Kung fu base damage", "Damage"],
	"kungfuLimbBonus": [0.3, "Kung fu extra damage to the limb", "Damage"],
	"fightingScale": [1.4, "Fighting: damage x at max", "Damage"],
	"strikingDmg": [0.2, "Striking: damage bonus at max", "Damage"],
	"realmDamage": [0.6, "Damage bonus per realm", "Damage"],
	"neckMult": [2.5, "Neck damage x", "Damage"],
	"headMult": [1.3, "Head damage x", "Damage"],
	"critBase": [5.0, "Crit % base", "Damage"],
	"critStriking": [10.0, "Crit % from striking at max", "Damage"],
	"critMult": [1.6, "Crit damage x", "Damage"],
	"crippledArmMult": [0.7, "Damage with a crippled arm", "Damage"],
	"teamMult": [2.2, "Team attack damage x", "Damage"],
	"severBonusAim": [15.0, "Aim % bonus when severing", "Damage"],
	"severDamageMult": [0.65, "Sever attempt damage multiplier", "Damage"],
	"discipleHp": [120.0, "Disciple HP (no body hardening)", "Health"],
	"bodyHardHp": [1.5, "Body hardening: extra HP at max (x)", "Health"],
	"realmHp": [0.5, "HP bonus per realm", "Health"],
	"disarmOnHit": [8.0, "Disarm % when hit", "Disarm"],
	"disarmOnCrit": [30.0, "Disarm % on a crit", "Disarm"],
	"disarmTarget": [40.0, "Disarm % striking the sword", "Disarm"],
	"kickCost": [35.0, "Kick weapon away", "Disarm"],
	"contestCost": [30.0, "Deny weapon recovery", "Disarm"],
	"recoverCost": [100.0, "Recover a dropped sword (ATB)", "Disarm"],
	"beastHpPerPart": [200.0, "Beast HP per point of part size", "Beasts"],
	"beastDamage": [75.0, "Beast base damage", "Beasts"],
	"beastAtbMult": [1.0, "Beast ATB speed vs disciples", "Beasts"],
	"beastPack": [0.25, "Beast ATB speed gained per extra opponent", "Beasts"],
	"beastRealmGap": [3.0, "Realm needed to pierce a beast's hide", "Beasts"],
	"hideFloor": [0.3, "Least damage a hide lets through", "Beasts"],
	"hideMult": [0.45, "Damage through hide, per realm below", "Beasts"],
	"beastNeck": [0.2, "Beast neck size (share of body)", "Beasts"],
	"areaChance": [25.0, "Chance % a body/tail/wing move hits everyone", "Beasts"],
	"areaMult": [0.6, "Area attack damage per target", "Beasts"],
	"stunAtb": [30.0, "ATB lost to a stunning hit", "Beasts"],
	"fleeChance": [70.0, "Beast flee success %", "Beasts"],
	"yieldSpar": [0.7, "Spar: yield below this HP", "Ending"],
	"yieldDuel": [0.35, "Duel: yield below this HP", "Ending"],
	"teamAffection": [0.6, "Team attack: affection needed", "Ending"],
	"fireDamage": [4.0, "Fire damage per minute", "Ending"],
}

const REALMS := ["Body Tempering", "Qi Condensation", "Foundation Establishment", "Core Formation"]
const STATS := ["breathing", "body", "fighting", "striking", "footwork", "stance"]

## Beast retreat by temperament: flee below this HP share; eye loss sends the "eye" ones at once.
const RETREAT := {
	"territorial": {"at": 0.25, "eye": false}, "hungry": {"at": 0.2, "eye": false},
	"cunning": {"at": 0.4, "eye": false}, "curious": {"at": 0.45, "eye": true},
	"vengeful": {"at": 0.15, "eye": false}, "sorrowful": {"at": 0.45, "eye": false},
}
const TO_THE_DEATH := ["territorial", "hungry", "vengeful"]

## Where a stray blow lands first, nearest to farthest, by the aimed part's group.
const NEAR := {
	"head": ["body", "arm", "leg"], "eye": ["head", "body", "arm"], "neck": ["head", "body", "arm"],
	"body": ["arm", "leg", "head"], "arm": ["body", "head", "leg"], "leg": ["body", "arm", "tail"],
	"tail": ["body", "leg", "arm"], "wing": ["body", "arm", "head"], "small": ["head", "body", "arm"],
}
const LIMBS := ["arm", "leg", "tail", "wing", "horn", "tusk", "fin", "whiskers", "mane", "spines", "mouth", "face", "eye"]


static func default_tuning() -> Dictionary:
	var t := {}
	for k in TUNING_DEFS:
		t[k] = float(TUNING_DEFS[k][0])
	return t


static func load_tuning() -> Dictionary:
	var t := default_tuning()
	if FileAccess.file_exists(TUNING_PATH):
		var d = JSON.parse_string(FileAccess.get_file_as_string(TUNING_PATH))
		if d is Dictionary:
			for k in d:
				if t.has(k):
					t[k] = float(d[k])
	return t


static func save_tuning(t: Dictionary) -> void:
	var changed := {}
	for k in t:
		if TUNING_DEFS.has(k) and not is_equal_approx(float(t[k]), float(TUNING_DEFS[k][0])):
			changed[k] = t[k]
	var f := FileAccess.open(TUNING_PATH, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(changed))


static func group_of(kind: String) -> String:
	if kind in ["head", "body", "neck", "eye", "leg", "arm", "tail"]:
		return kind
	if kind in ["wing", "fin"]:
		return "wing"
	return "small"


# ================================================================ fighters

class Fighter:
	extends RefCounted
	var id := 0
	var name := ""
	var kind := "disciple"     # or "beast"
	var side := "ally"         # or "enemy"
	var control := "ai"        # or "player"
	var stats := {}
	var realm := 0
	var gear = null
	var blunt := 0.0
	var injury := 0.0
	var weapon := "sword"      # "sword", "none", "beast"
	var blade := "plain"       # "plain", "flying"
	var affection := 0.5
	var parts: Array = []      # {key, kind, group, name, max, hp, crippled, severed}
	var max_hp := 100.0
	var hp := 100.0
	var atb := 0.0
	var entry := {}    # breakdown for a late arrival
	var cap := 100.0
	var disarmed := false
	var blade_return := false
	var out := ""              # "", "down", "yields", "dead", "fled"
	var team = null            # {partner, target, part, waiting, kind}
	var dishonour := 0
	var dealt := 0.0
	var taken := 0.0
	var severed_count := 0
	var lost_eye := false
	# beasts
	var src = null             # the generated Beast node (for its name, moves, art)
	var armor := 0.0
	var evasion := 0.0
	var speed := 2
	var healthy_speed := 2
	var might := 1.0
	var skill := 0.5
	var temperament := ""
	var intelligence := ""
	var moves: Array = []
	var flies := false
	var who = null             # the temple disciple this fighter stands for, if any
	var prefer = null          # a foe it goes after first (a live beast's grudge, beast_mind.gd)

	# contextual kung fu (scripts/kungfu/flow.gd, docs/kungfu.md)
	var kf_ready := false
	var pos := Vector2.ZERO    # where they stand, in tiles
	var real_tile := Vector2i(-9999, -9999)
	var moved := false         # the battle view walks them there
	var radius := 0.5
	var root := 100.0          # footing: at 0 they go down
	var heart := 100.0         # nerve: at 0 they freeze or give up
	var wits := 0.3
	var stance := ""
	var high := ""             # "up" on a perch, "ride" on a beast's back
	var perch := Vector2.ZERO
	var mount = null
	var warding = null
	var lured_by = null
	var openings: Array = []   # {grade, group, text, seen, tech}
	var conditions := {}       # what techniques have done to them (tech_stats.gd): {name: {turns, power}}
	var status := {}           # blind, veil, wet, trap, bait, ward, matador...
	var school := ""
	var style_name := ""
	var techs: Array = []
	var last_tech = null
	var tried := {}            # technique id -> times used in this fight
	var used := {}             # trick or answer id -> times used in this fight
	var seen := {}             # technique id -> times seen
	var flaws := {}            # technique id -> true once they see through it
	var stolen: Array = []     # techniques copied by watching
	var dirty := 0             # tricks no gentleman would use
	var turns := 0            # blows thrown in this fight
	var turn_tick := -1
	var drained := 0.0         # qi knocked out of them since their last turn
	var next_move = null       # a beast's next move, shown before it comes
	var told := false

	func alive() -> bool:
		return out == ""


static var _next_id := 1


## spec: {name, stats, realm, weapon, blade, affection, control, side}
static func make_disciple(spec: Dictionary, T: Dictionary) -> Fighter:
	var f := Fighter.new()
	f.id = _next_id
	_next_id += 1
	f.name = str(spec.get("name", "Disciple"))
	f.side = str(spec.get("side", "ally"))
	f.control = str(spec.get("control", "ai"))
	for s in STATS:
		f.stats[s] = 0.3
	for s in spec.get("stats", {}):
		f.stats[s] = float(spec["stats"][s])
	f.realm = int(spec.get("realm", 0))
	f.weapon = str(spec.get("weapon", "sword"))
	f.blade = str(spec.get("blade", "plain"))
	f.affection = float(spec.get("affection", 0.5))
	f.who = spec.get("who", null)
	f.max_hp = roundf(T.discipleHp * (1.0 + f.stats.body * T.bodyHardHp) * (1.0 + f.realm * T.realmHp))
	f.hp = f.max_hp
	var frac := {"head": 0.3, "neck": 0.12, "body": 0.5, "arm": 0.22, "leg": 0.25}
	for p in [["head", "head", "head"], ["neck", "neck", "neck"], ["body", "body", "body"], ["arm_l", "arm", "left arm"],
			["arm_r", "arm", "right arm"], ["leg_l", "leg", "left leg"], ["leg_r", "leg", "right leg"]]:
		var mx := roundf(f.max_hp * frac[p[1]])
		f.parts.append({"key": p[0], "kind": p[1], "group": group_of(p[1]), "name": p[2], "max": mx, "hp": mx, "crippled": false, "severed": false})
	return f


## A Great Beast from a generated Beast node (scripts/beast.gd).
static func make_beast(b, T: Dictionary, side := "enemy") -> Fighter:
	var f := Fighter.new()
	f.id = _next_id
	_next_id += 1
	f.kind = "beast"
	f.side = side
	f.src = b
	f.name = str(b.beast_name)
	f.weapon = "beast"
	f.blade = ""
	f.affection = 0.0
	f.armor = float(b.armor)
	f.evasion = float(b.evasion)
	f.speed = int(b.speed)
	f.healthy_speed = b.healthy_speed() if b.has_method("healthy_speed") else f.speed
	f.might = float(b.might)
	f.skill = float(b.skill)
	f.temperament = str(b.temperament)
	f.intelligence = str(b.intelligence)
	f.flies = bool(b.flies)
	f.moves = b.base_moves.duplicate(true)
	f.stats = {"breathing": 0.5, "body": 0.5, "fighting": f.skill, "striking": f.skill,
		"footwork": minf(1.0, f.evasion * 2.0 + f.speed * 0.1), "stance": 0.4}
	var total := {}
	for p in b.parts:
		total[p["kind"]] = int(total.get(p["kind"], 0)) + 1
	var count := {}
	var size_sum := 0.0
	for p in b.parts:
		var k: String = p["kind"]
		count[k] = int(count.get(k, 0)) + 1
		var nm: String = str(p["name"]) + (" %d" % count[k] if int(total[k]) > 1 else "")
		f.parts.append({"key": "%s%d" % [k, count[k]], "kind": k, "group": group_of(k), "name": nm, "size": float(p["max"]),
			"crippled": false, "severed": false, "src": p})
		size_sum += float(p["max"])
	f.parts.append({"key": "neck1", "kind": "neck", "group": "neck", "name": "neck", "size": size_sum * T.beastNeck,
		"crippled": false, "severed": false})
	size_sum += size_sum * T.beastNeck
	f.max_hp = roundf(size_sum * T.beastHpPerPart)
	f.hp = f.max_hp
	for p in f.parts:
		p["max"] = maxf(8.0, roundf(p["size"] * T.beastHpPerPart))
		p["hp"] = p["max"]
	return f


## Shared by watched and player-controlled battles. The synthetic neck has no
## world part; real parts retain their source identity and irreversible sever flag.
static func _world_part_keys(beast) -> Dictionary:
	var by_key := {}
	var counts := {}
	for source in beast.parts:
		var kind: String = source.kind
		counts[kind] = counts.get(kind,0) + 1
		by_key["%s%d" % [kind,counts[kind]]] = source
	return by_key


static func carry_beast_parts(f, beast) -> void:
	var sources := _world_part_keys(beast)
	for part in f.parts:
		if not part.has("src") or not sources.has(part.key):
			continue
		var source: Dictionary = sources[part.key]
		if source.get("broken",false) or source.get("severed",false):
			part.hp = 0.0
			part.crippled = true
			part.severed = source.get("severed",false)
		elif float(source.get("max",0.0)) > 0.0:
			part.hp = clampf(roundf(float(part.max) * float(source.hp) / float(source.max)),1.0,float(part.max))


	refresh_mobility(f)


static func working_parts(f, kind: String) -> int:
	var n := 0
	for p in f.parts:
		if p.kind == kind and not p.crippled and not p.severed:
			n += 1
	return n


static func available_move(f, move: Dictionary) -> bool:
	var required: String = move.get("needs","")
	return required.is_empty() or working_parts(f,required)>0


static func refresh_mobility(f) -> void:
	if f.kind != "beast":
		return
	var legs := leg_count(f)
	if working_parts(f,"wing")==0 and f.parts.any(func(p): return p.kind=="wing"):
		f.flies = false
	if legs > 0 and not f.flies:
		f.speed = maxi(0,roundi(float(f.healthy_speed)*working_parts(f,"leg")/legs))
	else:
		f.speed = f.healthy_speed
	if working_parts(f,"eye")==0 and f.parts.any(func(p): return p.kind=="eye"):
		f.evasion = 0.0
	f.stats.footwork = minf(1.0, f.evasion * 2.0 + f.speed * 0.1)


static func injury_hint(f, p: Dictionary) -> String:
	if f.kind != "beast" or p.crippled or p.severed:
		return ""
	var effects := PackedStringArray()
	var remaining := working_parts(f,p.kind)-1
	if p.kind=="leg":
		effects.append("harder to dodge")
		if not f.flies:
			effects.append("slower movement" if remaining > 0 else "reduced to crawling")
	if remaining == 0:
		if p.kind=="eye":
			effects.append("blind")
		if p.kind=="wing" and f.flies:
			effects.append("grounded")
		for move in f.moves:
			if move.get("needs","")==p.kind:
				effects.append("loses " + str(move.name))
	if effects.is_empty():
		return ""
	return " If disabled: " + ", ".join(effects) + "."


static func write_beast_parts(f, beast, record_actual := false) -> void:
	var sources := _world_part_keys(beast)
	for part in f.parts:
		if not part.has("src") or not sources.has(part.key):
			continue
		var source: Dictionary = sources[part.key]
		var was_broken: bool = source.get("broken",false)
		var was_severed: bool = source.get("severed",false)
		if part.crippled or part.severed or was_severed:
			source.broken = true
			source.severed = was_severed or bool(part.severed)
			source.hp = 0.0
			if not was_broken and beast.has_method("_on_part_broken"):
				beast._on_part_broken(source)
			if record_actual and part.severed and not was_severed:
				var by = beast.sim.by_id.get(part.get("severed_by",-1))
				beast.severed.append({"part":source,"by":by})
		elif not was_broken and float(part.max) > 0.0:
			source.hp = minf(float(source.hp),float(source.max) * clampf(float(part.hp)/float(part.max),0.0,1.0))


static func cap_of(f: Fighter, T: Dictionary) -> float:
	if f.kind == "beast":
		return 100.0
	return float([T.capRealm0, T.capRealm1, T.capRealm2, T.capRealm3][clampi(f.realm, 0, 3)])


static func fill_rate(f: Fighter, T: Dictionary) -> float:
	if f.kind == "beast":
		return T.atbFillBase * (0.6 + 0.2 * f.speed) * T.beastAtbMult
	var legs_gone := f.parts.filter(func(p): return p["group"] == "leg" and p["severed"]).size()
	return T.atbFillBase * (1.0 + f.stats.breathing * (T.atbBreathing - 1.0)) * (1.0 + f.realm * T.realmSpeed) * [1.0, 0.7, 0.45][mini(2, legs_gone)]


static func parts_of(f: Fighter, group: String) -> Array:
	return f.parts.filter(func(p): return p["group"] == group and not p["severed"])


static func crippled_legs(f: Fighter) -> int:
	return f.parts.filter(func(p): return p["group"] == "leg" and (p["crippled"] or p["severed"])).size()


static func leg_count(f: Fighter) -> int:
	return f.parts.filter(func(p): return p["group"] == "leg").size()


static func working_arms(f: Fighter) -> int:
	return f.parts.filter(func(p): return p["group"] == "arm" and not p["crippled"] and not p["severed"]).size()


static func has_sword(f: Fighter) -> bool:
	refresh_weapon(f)
	return f.kind == "disciple" and f.weapon == "sword" and not f.disarmed and grip_ok(f)


static func realm_of(f: Fighter, T: Dictionary) -> float:
	return T.beastRealmGap if f.kind == "beast" else float(f.realm)


static func precision(f: Fighter) -> float:
	return f.stats.striking + (f.skill * 0.2 if f.kind == "beast" else 0.0)


static func evasiveness(f: Fighter) -> float:
	return f.stats.footwork + (f.evasion if f.kind == "beast" else 0.0)


static func react_cost(f: Fighter, stat: String, T: Dictionary) -> float:
	return roundf(T.reactCost - (T.reactCost - T.reactCostMin) * minf(1.0, f.stats[stat]))


static func base_aim(part: Dictionary, T: Dictionary) -> float:
	match str(part.get("group", "")):
		"body":
			return T.aimBody
		"head":
			return T.aimHead
		"arm", "wing", "tail":
			return T.aimArm
		"leg":
			return T.aimLeg
		"eye":
			return T.aimEye
		"neck":
			return T.aimNeck
	return T.aimSmall


## The chance (0..100) that att hits the part of def it aims at.
static func aim_chance(att: Fighter, def: Fighter, part: Dictionary, T: Dictionary, extra := 0.0) -> float:
	var c := base_aim(part, T)
	if part.get("group", "") == "neck":
		var legs := leg_count(def)
		var need := maxi(1, mini(2, legs))
		var frac := minf(1.0, float(crippled_legs(def)) / need) if legs > 0 else 0.0
		c = T.aimNeck + (T.aimHead - T.aimNeck) * frac
	c += (precision(att) - evasiveness(def)) * T.precisionScale
	var mixed := att.kind == "beast" or def.kind == "beast"
	c += (realm_of(att, T) - realm_of(def, T)) * T.realmAimScale * (0.5 if mixed else 1.0)
	if att.kind == "beast" and att.parts.any(func(p): return p["group"] == "eye") and parts_of(att, "eye").filter(func(p): return not p["crippled"]).is_empty():
		c -= 25.0
	c += extra
	return clampf(c, 5.0, 95.0)


## The stray-blow chain (design doc §4) flattened into one table of final odds.
## Returns {rows: [{part, pct}], miss}.
static func odds_table(att: Fighter, def: Fighter, part: Dictionary, T: Dictionary, extra := 0.0) -> Dictionary:
	var aimed := aim_chance(att, def, part, T, extra) / 100.0
	var rows: Array = [{"part": part, "pct": aimed}]
	var rest := 1.0 - aimed
	var used := {part["key"]: true}
	var necks := def.parts.filter(func(p): return p["group"] == "neck" and not p["severed"])
	if part["group"] != "neck" and not necks.is_empty():
		var h: float = rest * T.strayNeck / 100.0
		rows.append({"part": necks[0], "pct": h})
		rest -= h
		used[necks[0]["key"]] = true
	var chances := [T.strayNear, T.strayMid, T.strayFar]
	var ci := 0
	for g in NEAR.get(part["group"], NEAR["body"]):
		var cands := def.parts.filter(func(p): return p["group"] == g and not p["severed"] and not used.has(p["key"]))
		if cands.is_empty():
			continue
		var h: float = rest * chances[ci] / 100.0
		ci += 1
		for p in cands:
			rows.append({"part": p, "pct": h / cands.size()})
			used[p["key"]] = true
		rest -= h
		if ci >= chances.size():
			break
	return {"rows": rows, "miss": rest}


# Only real Season fighters bind Gear. Preview fights can reference a real portrait
# without ever being allowed to change that disciple's inventory.
static func bind_gear(f: Fighter) -> void:
	if f.who == null or f.who.get("sim") == null or f.who.sim.get("gear") == null:
		return
	f.gear = f.who.sim.gear
	refresh_weapon(f)


## A real disciple brings the arms and legs they have: what an old fight took is gone, and what is
## still broken is no use yet.
static func carry_limbs(f: Fighter, d) -> void:
	if d.get("limbs") == null or d.get("lost") == null:
		return
	for p in f.parts:
		if d.lost.has(p.key):
			p.severed = true
			p.crippled = true
			p.hp = 0.0
			p.carried = true
		elif d.limbs.has(p.key) and p.kind in ["arm", "leg"] and d.limb(p.key) >= 0.8:
			p.crippled = true
			p.hp = 0.0
			p.carried = true


## What the fight did to somebody's arms and legs, once each.
static func write_limbs(f: Fighter, d, cause := "hurt in a fight") -> void:
	if not d.has_method("hurt_limb"):
		return
	for p in f.parts:
		if not p.kind in ["arm", "leg"] or p.get("carried", false):
			continue
		if p.severed and not p.get("lost_told", false):
			p.lost_told = true
			d.lose_limb(p.key, cause)
		elif p.crippled and not p.severed and not p.get("hurt_told", false):
			p.hurt_told = true
			d.hurt_limb(p.key, 0.35, cause)


static func refresh_weapon(f: Fighter) -> void:
	if f.gear == null:
		return
	var h = f.gear.hand_of(f.who)
	f.weapon = "none" if h == null else str(h.kind)


static func empty_hands(f: Fighter) -> bool:
	return f.gear == null or (f.gear.hand_of(f.who) == null and f.gear.offhand_of(f.who) == null)


static func grip_ok(f: Fighter) -> bool:
	if f.gear == null:
		return working_arms(f) > 0
	var h = f.gear.hand_of(f.who)
	return working_arms(f) >= (2 if f.gear.two_handed(h) or f.gear.offhand_of(f.who) != null else 1)


const TOOLS := {
	"broom": ["Broom sweep", "bruise", 0.85],
	"bucket": ["Bucket bash", "bruise", 1.05],
	"hatchet": ["Hatchet chop", "cut", 1.30],
	"knife": ["Knife strike", "cut", 1.05],
	"hoe": ["Hoe strike", "cut", 1.10],
	"rake": ["Rake sweep", "bruise", 1.10],
	"trowel": ["Trowel jab", "cut", 0.95],
	"pruners": ["Shears jab", "cut", 0.90],
	"scabbard": ["Scabbard strike", "bruise", 0.95],
}


static func tool_move(f: Fighter) -> Dictionary:
	if f.gear == null or not grip_ok(f):
		return {}
	var h = f.gear.hand_of(f.who)
	if h == null or not TOOLS.has(h.kind):
		return {}
	var row: Array = TOOLS[h.kind]
	return {"kind": "tool", "name": row[0], "dmg": row[1], "power": row[2], "uid": h.uid, "item": h.name}


static func apply_wounds(f: Fighter, d, loss: float, spar: bool) -> void:
	var ratio := f.blunt / f.injury if f.injury > 0.0 else 0.0
	f.blunt = 0.0
	f.injury = 0.0
	var bruise := loss if spar else loss * ratio
	if bruise > 0.0:
		d.take_hit("bruise", bruise / 0.6)
	if loss > bruise:
		d.take_hit("cut", loss - bruise)
