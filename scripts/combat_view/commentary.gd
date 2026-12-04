extends RefCounted
## The combat view's running commentary, in the house broken-translation voice.
## Pure text: picks with the view's own RNG, never the sim's.

const SIGNATURE := [
	"%s unleash %s!!",
	"%s shout \"%s!\" and mean it.",
	"Here it come: %s's famous %s!",
]
const SIG_REACT := [
	"%s did not see this coming.",
	"The crowd say \"ooh\".",
	"Even the temple cat look up.",
	"%s will think about this one tonight.",
]
const NEAR := [
	"Near miss! The %s pass one hair from %s's nose.",
	"%s lean back like willow. The %s cut only air, and some pride.",
	"So close! %s's %s brush the robe of %s.",
]
const MISS := [
	"%s's %s miss. %s is not impressed.",
	"Whiff. %s pretend this was a feint.",
	"%s throw %s at where %s was one moment ago.",
]
const HIT_TAIL := ["", "", "", " Ouch.", " That one echo.", " Somebody wince in the crowd."]
const STUN := ["%s see small stars and one bird.", "%s forget which way is up.", "%s stand very still, thinking about nothing."]
const DRAIN := ["The blade drink. %s look healthier, %s look less.", "Something red pass from %s into the sword."]
const DOWN := ["%s is Down! Somebody fetch the medicine uncle.", "%s lie in the dust and consider their choices.", "And %s is Down! The dust is very interested."]
const STANCE := [
	"%s shift stance: %s.",
	"%s settle into %s.",
	"%s change footing (%s). Very serious.",
]
const BEAST_HIT := ["The %s %s %s!", "%s did not dodge the %s.", "The %s remember %s is food."]
const BEAST_HURT := ["%s %s the %s on the %s!", "%s find the %s's %s with a %s."]


static func name_of(x) -> String:
	if x == null or not is_instance_valid(x):
		return "someone"
	if x.has_method("short_name"):
		return x.short_name()
	return str(x.name)


static func _pick(r: RandomNumberGenerator, xs: Array) -> String:
	return xs[r.randi() % xs.size()]


## One or two lines for a blow (see combat.gd `blow`).
static func lines_for(info: Dictionary, r: RandomNumberGenerator, wound: String) -> Array:
	var a := name_of(info["att"])
	var b := name_of(info["def"])
	var move: Dictionary = info["move"]
	var mv: String = str(move.get("name", "a blow"))
	var out: Array = []
	if info.has("skip") or str(info.get("effect", "")).begins_with("wrestle:") or (not info["hit"] and info.has("line")):
		if str(info.get("line", "")) != "":
			out.append(_cap(str(info["line"])) + ".")
		if str(info.get("limb_line", "")) != "":
			out.append("[color=#ff9080]%s![/color]" % _cap(str(info["limb_line"])))
		if info.get("downed", false):
			out.append("[b]" + (_pick(r, DOWN) % [b]) + "[/b]")
		return out
	var att_beast: bool = info["att"].get("beast_name") != null
	var def_beast: bool = info["def"].get("beast_name") != null
	if move.get("signature", false):
		out.append(_pick(r, SIGNATURE) % [a, mv.to_upper()])
	if not info["hit"]:
		if info.get("near", false):
			var t := _pick(r, NEAR)
			if t.begins_with("Near"):
				out.append(t % [mv, b])
			elif t.begins_with("So"):
				out.append(t % [a, mv, b])
			else:
				out.append(t % [b, mv])
		else:
			var t2 := _pick(r, MISS)
			if t2.begins_with("Whiff"):
				out.append(t2 % [a])
			elif t2.count("%s") == 3 and t2.find("throw") >= 0:
				out.append(t2 % [a, mv, b])
			else:
				out.append(t2 % [a, mv, b])
		return out
	var verb: String = str(move.get("verb", "hits"))
	if att_beast:
		var t3 := _pick(r, BEAST_HIT)
		if t3.begins_with("The %s %s"):
			out.append(t3 % [name_of(info["att"]), verb, b])
		elif t3.begins_with("%s did"):
			out.append(t3 % [b, mv])
		else:
			out.append(t3 % [name_of(info["att"]), b])
	elif def_beast and str(info.get("part", "")) != "":
		var t4 := _pick(r, BEAST_HURT)
		if t4.begins_with("%s %s"):
			out.append(t4 % [a, verb, b, info["part"]])
		else:
			out.append(t4 % [a, b, info["part"], mv])
	else:
		out.append("%s %s %s: %s.%s" % [a, verb, b, wound, _pick(r, HIT_TAIL)])
	if move.get("signature", false):
		var t5 := _pick(r, SIG_REACT)
		out.append(t5 % [b] if "%s" in t5 else t5)
	if info.get("effect", "") == "drain":
		var t6 := _pick(r, DRAIN)
		out.append(t6 % [a, b] if t6.count("%s") == 2 else t6 % [b])
	elif info.get("stunned", false):
		out.append(_pick(r, STUN) % [b])
	if str(info.get("limb_line", "")) != "":
		out.append("[color=#ff9080]%s![/color]" % _cap(str(info["limb_line"])))
	if info.get("downed", false):
		out.append("[b]" + (_pick(r, DOWN) % [b]) + "[/b]")
	return out


static func _cap(t: String) -> String:
	return t if t == "" else t[0].to_upper() + t.substr(1)


static func stance_line(d, r: RandomNumberGenerator) -> String:
	var st := ""
	if "style" in d and d.style is Dictionary:
		st = str(d.style.get("stance", ""))
	if st == "":
		return ""
	return _pick(r, STANCE) % [name_of(d), st]
