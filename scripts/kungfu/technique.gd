extends RefCounted
## A kung fu or sword technique, built from five pieces: stance, step, strike, qi and a flaw
## (docs/kungfu.md). The pieces decide its name, how it looks, what it does and how it is beaten.
## "Drunken Crane Steals the Moon": drunken step, Crane stance, a flick at the sword hand, water qi.
##
## Every fighting style in the temple belongs to a school with its own pool of techniques. The
## pool comes only from the Season's seed and the style, so it needs no saving.

const Data = preload("res://scripts/kungfu/kungfu_data.gd")
const Stats = preload("res://scripts/kungfu/tech_stats.gd")
const POOL := 12
## The tier of each technique in a school's pool: 黃 Yellow, 玄 Mystic, 地 Earth, 天 Heaven. The last
## two are one Mystic and one Heaven, in either order, so a school's best may be a fist or a blade.
const SPREAD := [1, 1, 2, 2, 3, 3, 1, 1, 2, 2]

## Which pieces each family of style leans on.
const FAMILY := {
	"fist": ["tiger", "drunk", "monkey", "horse", "mantis"],
	"palm": ["horse", "tortoise", "arhat", "dragon"],
	"leg": ["crane", "phoenix", "monkey", "drunk"],
	"sword": ["immortal", "crane", "snake", "phoenix", "dragon"],
	"staff": ["crane", "horse", "tiger", "tortoise"],
	"hidden": ["snake", "mantis", "arhat", "immortal"],
}
static var _pools := {}


static func _pick(rng: RandomNumberGenerator, a: Array):
	return a[rng.randi_range(0, a.size() - 1)]


## Put five pieces together. grade: how bad the flaw is before the situation makes it worse.
static func build(stance: String, step: String, strike: String, qi: String, flaw: String, grade := 1, qi_word := 0) -> Dictionary:
	var st := Data.row("stances", stance)
	var sp := Data.row("steps", step)
	var sk := Data.row("strikes", strike)
	var q := Data.row("qi", qi)
	var holds: Dictionary = st.get("holds", {})
	var sd: Dictionary = sp.get("do", {})
	var w: int = qi_word % q.name.size()
	var tags: Array = sk.tags.duplicate()
	if sp.get("air", 0) and not tags.has("leap"):
		tags.append("leap")
	for t in ["low", "high"]:
		if sd.has(t) and not tags.has("low") and not tags.has("high"):
			tags.append(t)
	return {
		"id": "%s.%s.%s.%s.%s" % [stance, step, strike, qi, flaw],
		"stance": stance, "step": step, "strike": strike, "qi": qi, "flaw": flaw, "grade": grade,
		"name": "%s %s %s %s" % ["Stumbling" if str(sp.name) in str(st.name) else sp.name, st.name, sk.name, q.name[w]],
		"hz": str(sp.hz) + str(st.hz) + str(sk.hz) + str(q.hz[w]),
		"blade": sk.hands == "blade", "tags": tags, "anim": sk.anim, "stance_anim": st.anim,
		"cost": roundf(100.0 + float(sd.get("cost", 0)) + float(q.cost)),
		"dmg": float(sk.dmg) * float(sk.get("hits", 1)) * (1.0 + float(holds.get("dmg", 0)) + float(sd.get("dmg", 0)) + float(q.get("do", {}).get("dmg", 0))),
		"aim": float(holds.get("aim", 0)) + float(sd.get("aim", 0)) + float(sk.get("point", 0)) + float(q.get("do", {}).get("aim", 0)),
		"dash": float(sp.dash), "element": str(q.get("element", "")),
	}


static func random(rng: RandomNumberGenerator, blade: bool, family: String, with_qi: bool) -> Dictionary:
	var likes: Array = FAMILY.get(family, FAMILY["fist"])
	var st: String = _pick(rng, likes) if rng.randf() < 0.75 else _pick(rng, Data.rows("stances")).id
	var sp: Dictionary = _pick(rng, Data.rows("steps"))
	var strikes := Data.rows("strikes").filter(func(s): return (s.hands == "blade") == blade)
	var sk: Dictionary = _pick(rng, strikes)
	var qi := "none"
	if with_qi:
		qi = _pick(rng, Data.rows("qi").filter(func(q): return q.id != "none")).id
	var leans: Array = Data.row("stances", st).leans + sp.leans + sk.leans
	var flaw: String = _pick(rng, leans)
	# The harder it hits, the more it gives away.
	var grade := int(Data.row("flaws", flaw).grade)
	if float(sk.dmg) >= 1.25 and grade < 2:
		grade += 1
	return build(st, sp.id, sk.id, qi, flaw, grade, rng.randi_range(0, 9))


static func tier_of(t: Dictionary) -> Dictionary:
	return Data.row("tiers", ["yellow", "mystic", "earth", "heaven"][clampi(int(t.get("tier", 1)), 1, 4) - 1])


## Give a technique its quality. Earth and Heaven ones carry secrets: a twist that only comes true at
## one kind of moment. A Heaven technique has a second twist that is always true, and a price.
static func refine(rng: RandomNumberGenerator, t: Dictionary, tier: int) -> Dictionary:
	t.secrets = []
	t.price = ""
	_set_tier(t, tier)
	var row := tier_of(t)
	var twists := Data.rows("twists").duplicate()
	var moments: Array = []
	for m in Data.rows("moments"):      # some moments come up in most fights, some once a Season
		for k in int(m.get("often", 1)):
			moments.append(str(m.id))
	for i in int(row.secrets):
		var tw: Dictionary = twists.pop_at(rng.randi_range(0, twists.size() - 1))
		t.secrets.append({"when": "" if i > 0 else _pick(rng, moments), "twist": tw.id})
	if int(row.price) > 0:
		t.price = _pick(rng, Data.rows("prices")).id
	return t


static func _set_tier(t: Dictionary, tier: int) -> void:
	for k in ["dmg", "aim", "cost"]:
		if not t.has("base_" + k):
			t["base_" + k] = t[k]
	t.tier = tier
	var row := tier_of(t)
	t.dmg = float(t.base_dmg) * (1.0 + float(row.dmg))
	t.aim = float(t.base_aim) + float(row.aim)
	t.cost = float(t.base_cost) + float(row.cost)


## The secrets in words: "in the rain, it lands twice".
static func secrets_text(t: Dictionary) -> String:
	var out: Array = []
	for s in t.get("secrets", []):
		var tw: String = Data.row("twists", s.twist).text
		out.append(tw if s.when == "" else "%s, %s" % [Data.row("moments", s.when).text, tw])
	if t.get("price", "") != "":
		out.append(str(Data.row("prices", t.price).text))
	return "; ".join(out)


## The techniques a style's school teaches this Season. Half are for bare hands, half for a blade.
static func pool(season_seed: int, style: Dictionary) -> Dictionary:
	var sname := str(style.get("name", "Temple Boxing"))
	var key := "%d/%s" % [season_seed, sname]
	if _pools.has(key):
		return _pools[key]
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(key)
	var techs: Array = []
	var used := {}
	var guard := 0
	var spread := SPREAD + ([2, 4] if rng.randf() < 0.5 else [4, 2])
	while techs.size() < POOL and guard < 300:
		guard += 1
		var i := techs.size()
		var t := random(rng, i % 2 == 1, str(style.get("family", "fist")), i % 6 >= 2)
		var look := "%s.%s" % [t.stance, t.strike]
		if used.has(look) or used.has(t.name):
			continue
		used[look] = true
		used[t.name] = true
		t.school = sname
		refine(rng, t, spread[i])
		techs.append(t)
	var school := "%s %s" % [_pick(rng, Data.rows("schools")), _pick(rng, Data.rows("school_ends"))]
	var out := {"school": school, "techs": techs}
	_pools[key] = out
	return out


## How many techniques someone can carry into a fight: 2, rising to 6 with Scripture.
static func room(scripture: float) -> int:
	return clampi(2 + int(floorf(clampf(scripture, 0.0, 1.0) * 4.0 + 0.25)), 2, 6)


## The realm it takes to use this at all.
static func need_realm(t: Dictionary) -> int:
	return maxi(int(Data.row("qi", t.qi).realm), int(tier_of(t).realm))


## Every technique one person knows and has the realm for: what their school has shown them so far,
## and `learned`, whatever they made, were taught or copied. Nothing is forgotten as they grow.
static func all_known(season_seed: int, style: Dictionary, who: int, realm: int, learned: Array = []) -> Array:
	var out: Array = learned.filter(func(t): return need_realm(t) <= realm)
	var have := {}
	for t in out:
		have[t.id] = true
	for t in pool(season_seed, style).techs:
		if need_realm(t) <= realm and not have.has(t.id) \
				and _luck([season_seed, who, t.id, "taught"]) < float(tier_of(t).taught) + 0.33 * (realm - int(tier_of(t).realm)):
			out.append(t)
	return out


static func _luck(of: Array) -> float:
	return float(absi(hash(of)) % 10007) / 10007.0


## What they bring to a fight: so many for the hands and so many for the blade, so whichever they
## fight with, they have a full set. `carry`: ids they chose to bring. After those come the best
## ones, with a soft spot for what they made, asked for or stole themselves. When `carry` holds
## PICKED for a set, that set is exactly what was chosen, empty places and all.
const PICKED := ["picked:bare", "picked:blade"]
static func known_by(season_seed: int, style: Dictionary, who: int, realm: int, scripture: float, learned: Array = [], carry: Array = []) -> Array:
	var piles := [[], []]
	for t in all_known(season_seed, style, who, realm, learned):
		var score: float = float(t.tier) + 1.6 * _luck([season_seed, who, t.id, "liked"])
		if t.has("by") and int(t.by) == who:
			score += 0.8
		elif t.has("from"):
			score += 0.6
		elif t.get("copied", false):
			score += 1.0
		if carry.has(t.id):
			score += 100.0
		piles[1 if t.blade else 0].append([score, t])
	var out: Array = []
	for i in 2:
		var pile: Array = piles[i]
		if carry.has(PICKED[i]):
			pile = pile.filter(func(e): return carry.has(e[1].id))
		out.append_array(_a_set(pile, room(scripture)))
	return out


## The best ones that also belong together: different types, and one that sets up another.
static func _a_set(pile: Array, places: int) -> Array:
	var out: Array = []
	while out.size() < places and not pile.is_empty():
		var top := -1.0
		var pick = null
		for e in pile:
			var t: Dictionary = e[1]
			var score: float = e[0]
			if not out.any(func(o): return Stats.type_of(o) == Stats.type_of(t)):
				score += 0.7
			if out.any(func(o): return Stats.pairs(o, t) or Stats.pairs(t, o)):
				score += 1.2
			if score > top:
				top = score
				pick = e
		pile.erase(pick)
		out.append(pick[1])
	return out


## Somebody else's technique, copied by eye: it works, but it is a tier lower, its flaw is wider,
## and eyes alone keep at most one of its secrets.
static func copied(t: Dictionary) -> Dictionary:
	var c := t.duplicate(true)
	c.grade = mini(3, int(t.grade) + 1)
	c.copied = true
	_set_tier(c, maxi(1, int(t.get("tier", 1)) - 1))
	c.secrets = c.get("secrets", []).slice(0, int(tier_of(c).secrets))
	c.price = ""
	return c


const BLADE_EFFECT := {"stun": "pommel", "sweep": "mow", "combo": "petals", "sever": "cleave", "shatter": "leap_cut",
	"disrupt": "thrust", "drain": "raise", "guard": "flick"}
const NEEDS := {"tip": "thrust", "edge": "cleave", "hook": "raise", "fork": "thrust"}
const BLADE_QI := {"drain": "blood", "shatter": "metal", "stun": "thunder", "disrupt": "silk"}


## A legendary blade's own techniques (blade.gd usable_moves): lose the tip and the thrust is gone.
static func of_blade(bd, who: int) -> Array:
	var out: Array = []
	if bd == null or bd.is_broken():
		return out
	for m in bd.usable_moves():
		if m.name == "plain cut":
			continue
		var effect := str(m.get("effect", ""))
		var strike: String = BLADE_EFFECT.get(effect, NEEDS.get(str(m.get("needs", "")), "cleave"))
		var t := build("immortal", "slip" if effect == "guard" else "lunge", strike, "none", Data.row("strikes", strike).leans[0], 1)
		var q: Dictionary = Data.row("qi", BLADE_QI.get(effect, "none"))
		t.merge({"id": "blade." + str(m.name), "qi": q.id, "name": str(m.name).capitalize(), "hz": "神兵",
			"dmg": t.dmg * float(m.get("power", 1.0)), "legend": str(bd.blade_name), "cost": 110.0,
			"tier": {"lesser": 2, "great": 3}.get(bd.rank, 4),
			"element": str(bd.MATERIALS[bd.material]["phase"]), "verb": str(m.get("verb", ""))}, true)
		out.append(t)
	return out


## What it does in a fight, then how it looks.
static func describe(t: Dictionary) -> String:
	return Stats.card(t).text + "\n" + look(t)


static func look(t: Dictionary) -> String:
	var line := "%s stance, %s, %s." % [Data.row("stances", t.stance).name, Data.row("stances", t.stance).text, Data.row("steps", t.step).text]
	return line if t.qi == "none" else line + " " + str(Data.row("qi", t.qi).text).left(1).to_upper() + str(Data.row("qi", t.qi).text).substr(1) + "."
