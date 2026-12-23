extends RefCounted
## Only real one-on-one duels negotiate. Practice, safety stops in spars and
## beast encounters keep their existing ending rules.
const R = preload("res://scripts/battle/atb_rules.gd")


static func enabled(b, f) -> bool:
	return b.mode == "duel" and b.fighters.size() == 2 and f.alive() and f.gear != null and b.foes(f).size() == 1 and b.foes(f)[0].gear != null


static func adjacent(f, other) -> bool:
	return f.who.tile.distance_squared_to(other.who.tile) <= 1 and f.who.map.in_view(f.who.tile, other.who.tile)


static func can_feign(f, other) -> bool:
	return adjacent(f, other) and (R.has_sword(f) or (R.empty_hands(f) and R.working_arms(f) > 0))


static func threshold(b, f, other) -> float:
	var d = f.who
	var fear: float = (1.0 - d.tv("courage")) * 0.24
	var injury := (2 - R.working_arms(f) + R.crippled_legs(f)) * 0.065
	var danger := 0.08 if R.has_sword(other) and not R.has_sword(f) else 0.0
	var advantage := 0.10 if other.hp / other.max_hp < f.hp / f.max_hp else 0.0
	return clampf(b.T.yieldDuel + fear + injury + danger - d.tv("pride") * 0.24 - advantage, 0.08, 0.7)


static func ai_offer(b, f, other) -> String:
	if not enabled(b, f) or f.id in b.offered or f.hp / f.max_hp > threshold(b, f, other):
		return ""
	var d = f.who
	if d.tv("honesty") < 0.25 and d.tv("temper") > 0.6 and can_feign(f, other) and d.rel_to(other.who.id).grudge > 0.4:
		return "feign"
	return "surrender"


static func offer(b, f, feign: bool) -> void:
	if not enabled(b, f) or f.id in b.offered or f.atb < b.T.attackCost or b.pending != null:
		return
	var other = b.foes(f)[0]
	if feign and not can_feign(f, other):
		return
	b.offered[f.id] = true
	f.atb -= b.T.attackCost
	var h = f.gear.hand_of(f.who)
	var request := {"kind":"mercy", "att":f, "def":other, "feign":feign, "terms":false,
		"uid":h.uid if h != null else -1, "item":h.name if h != null else ""}
	b.say("%s offers to surrender." % f.name, "move")
	ask(b, request)


static func options(b, a: Dictionary) -> Dictionary:
	var f = a.att
	var other = a.def
	if a.terms:
		return {"agree":"Hand over the " + a.item, "refuse":"Refuse and keep fighting"}
	var out := {"accept":"Accept surrender", "continue":"Keep fighting"}
	if not adjacent(f, other):
		return out
	var h = f.gear.hand_of(f.who)
	if R.empty_hands(other) and R.working_arms(other) == 2:
		out.pin = "Restrain for 5 minutes"
		if h != null and h.uid == a.uid:
			out.demand = "Demand the " + a.item
	if R.has_sword(other) and other.atb >= b.T.attackCost:
		out.execute = "Attempt execution (%d ATB)" % b.T.attackCost
	return out


static func ai_answer(b, a: Dictionary) -> String:
	if a.terms:
		return "refuse" if a.att.who.tv("pride") > 0.8 and a.att.hp > a.att.max_hp * 0.2 else "agree"
	var d = a.def.who
	var grudge: float = d.rel_to(a.att.who.id).grudge
	var choices := options(b, a)
	if choices.has("execute") and grudge > 0.8 and d.tv("kindness") < 0.15 and d.tv("temper") > 0.8:
		return "execute"
	if choices.has("pin") and grudge > 0.55:
		return "pin"
	if choices.has("demand") and d.tv("greed") > 0.75 and d.tv("kindness") < 0.5:
		return "demand"
	return "continue" if grudge > 0.5 and d.tv("temper") > 0.7 else "accept"


static func ask(b, a: Dictionary) -> void:
	b.pending = a
	var deciding = a.att if a.terms else a.def
	if deciding.control != "player":
		answer(b, a, ai_answer(b, a))


static func answer(b, a: Dictionary, choice: String) -> void:
	var f = a.att
	var other = a.def
	if not enabled(b, f) or not options(b, a).has(choice):
		return
	b.pending = null
	if choice == "demand":
		a.terms = true
		b.say("%s demands the %s." % [other.name, a.item], "move")
		ask(b, a)
		return
	if choice in ["continue", "refuse"]:
		b.say("%s refuses. The duel continues." % (other.name if choice == "continue" else f.name), "move")
		return
	if choice == "execute":
		if other.who.fight != null:
			other.who.fight["betrayal"] = true
		other.atb -= b.T.attackCost
		f.who.add_grudge(other.who, 0.7, "tried to kill me after I yielded")
		b.say("%s attempts to execute %s!" % [other.name, f.name], "move")
		b.declare(other, {"type":"sword", "target":f, "part":R.parts_of(f, "neck")[0], "execution":true})
		return
	if a.feign and can_feign(f, other):
		if f.who.fight != null:
			f.who.fight["betrayal"] = true
		other.who.add_grudge(f.who, 0.6, "betrayed my offer of mercy")
		b.say("%s feigned surrender and strikes!" % f.name, "move")
		b.declare(f, {"type":"sword" if R.has_sword(f) else "kungfu", "target":other, "part":R.parts_of(other, "body")[0]})
		return
	if choice == "agree":
		var h = f.gear.hand_of(f.who)
		if h == null or h.uid != a.uid or not adjacent(f, other) or not R.empty_hands(other) or R.working_arms(other) < 2:
			b.say("The exchange fell through. The duel continues.", "move")
			return
		f.gear.hands[other.who.id] = f.gear._take_off(f.who, "hand")
		f.gear._changed()
		R.refresh_weapon(f)
		R.refresh_weapon(other)
		f.who.add_memory("Handed my %s to %s to end our duel." % [a.item, other.name], 0.7)
		b.say("%s hands the %s to %s." % [f.name, a.item, other.name], "move")
	elif choice == "pin":
		other.who.pin_opponent(f.who)
		b.say("%s restrains %s." % [other.name, f.name], "move")
	else:
		f.who.add_memory("%s accepted my surrender." % other.name, 0.65)
		f.who.add_affection(other.who, 0.04, "accepted my surrender")
	b.out_of(f, "yields", "%s accepts %s's surrender." % [other.name, f.name])
	b.check_end()
