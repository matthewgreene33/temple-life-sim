extends RefCounted
## The tabbed character sheet (systems-map.md §24c), modelled on Dwarf Fortress's unit sheet:
## one person, split into tabs so you can go straight to what you want instead of reading
## one long list.
##
##   UnitSheet.tabs(sim, d, all_seeing)  -> [[title, bbcode], ...] for watch mode / yourself
##   UnitSheet.known_tabs(panel, d)      -> the same tabs, but only what your character knows
##
## Every other system still writes its own inspect lines (progression.describe, law.describe,
## kin.describe ...). route() files each of their lines under the right tab by its bold label,
## so a new system's lines land somewhere sensible without touching this file.

const CastGenerator = preload("res://scripts/cast_generator.gd")
const MindData = preload("res://scripts/mind/mind_data.gd")
const Knowledge = preload("res://scripts/watch/knowledge.gd")
const Provenance = preload("res://scripts/talk/provenance.gd")
const SwordSpirit = preload("res://scripts/items/sword_spirit.gd")

const TAB_NAMES := ["Overview", "Needs", "Health", "Thoughts", "People", "Skills", "Items", "Nature"]

## Bold-label keywords -> tab. First match wins; anything unmatched goes to Overview.
const ROUTES := [
	["Health", ["wound", "down", "sick", "survived", "soaked", "air", "qi deviation", "followed by", "health", "poison"]],
	["Skills", ["skill", "technique", "cultivation", "merit", "half-learned", "fights", "signature", "invented", "lesson"]],
	["Items", ["belonging", "carries", "cooking", "extra portions", "pet"]],
	["People", ["family", "people", "between", "friend", "rival", "sworn", "feud", "letter", "ghost", "clan", "kin"]],
	["Thoughts", ["memor", "believ", "ambition", "considering", "scheme", "fate", "fortune stick", "hidden heart",
		"exposed", "seems", "too scared", "must still", "ruthless"]],
	["Nature", ["trait", "mind", "values", "feels about", "contradiction", "coping", "backstory", "habit", "says", "voice"]],
]


# ---------------------------------------------------------------- watch mode / your own sheet

## One thing somebody was told, with where it came from under it.
static func heard_line(sim, b: Dictionary, holder) -> String:
	return "  %s\n    [i][color=#a89a80]%s[/color][/i]" % [sim.minds.rumour_text(b).trim_suffix("."), Provenance.describe(sim, b, holder)]


static func tabs(sim, d, all_seeing: bool) -> Array:
	var t := {}
	for n in TAB_NAMES:
		t[n] = ""
	var m = d.mind
	# The Why Scroll is part of All-seeing, which is watch mode only.
	var asking: bool = all_seeing and sim.mode != null and sim.mode.watch

	# --- Overview: who they are and what they're doing.
	var doing: String = d.goal_text
	if not all_seeing and d.cover_text != "":
		doing = d.cover_text
	t["Overview"] += "%s · %s · from %s\n" % [d.hall, "dorm: " + sim.map.room_name(d.dorm), d.home]
	t["Overview"] += "\n[b]Right now:[/b] %s%s\n" % [doing, "   [url=why:doing:%d][color=#d8b060]why?[/color][/url]" % d.id if asking else ""]
	t["Overview"] += "[b]Mood:[/b] %s%s\n" % [_mood_word(d.mood), ("   [b]Seems:[/b] " + m._emotion_word(m.dominant_emotion(0.2))) if m != null and m.dominant_emotion(0.2) != "" else ""]
	if d.is_down():
		t["Overview"] += "[color=#ff8080][b]DOWN[/b][/color]  (see Health)\n"
	elif d.health() < 0.9:
		t["Overview"] += "[b]Hurt:[/b] health %d%%  (see Health)\n" % int(d.health() * 100.0)
	if d.fame > 0.0:
		t["Overview"] += "[b]Fame:[/b] %.1f\n" % d.fame
	for scar in d.scars:
		t["Overview"] += "[b]Old hurt:[/b] %s%s\n" % [scar.text, "   [url=why:event:%d][color=#d8b060]why?[/color][/url]" % scar.event if asking else ""]
	if asking and not sim.annals.is_empty():
		t["Overview"] += "[url=why:life:%d][color=#d8b060]Their years before this Season[/color][/url]\n" % d.id
	if m != null and not m.ambition.is_empty() and all_seeing:
		t["Overview"] += "[color=#ffd080][b]Wants this Season:[/b] %s[/color]\n" % m.ambition["name"]

	# --- Needs and mood.
	var n := _rows([["[b]Mood[/b]", 0.5 + d.mood * 0.5, _mood_col(d.mood), _mood_word(d.mood)],
		["[b]Fed[/b]", 1.0 - d.hunger, _need_col(1.0 - d.hunger), "%d%%" % int((1.0 - d.hunger) * 100)],
		["[b]Rested[/b]", d.energy, _need_col(d.energy), "%d%%" % int(d.energy * 100)]])
	if d.has_method("mood_reasons") and d.get("controlled") == true:
		var why: Array = d.mood_reasons(4)
		if not why.is_empty():
			n += "\n[b]Why you feel this way[/b]\n"
			for w in why:
				n += "  · %s\n" % w
	if m != null and all_seeing:
		n += "\n[b]Needs[/b]  [i](full = satisfied)[/i]\n"
		var keys: Array = m.needs.keys()
		keys.sort_custom(func(a, b): return float(m.needs[a]) > float(m.needs[b]))
		var nr: Array = []
		for k in keys:
			var satisfaction := 1.0 - float(m.needs[k])
			nr.append([String(k).capitalize(), satisfaction, _need_col(satisfaction), _need_word(satisfaction)])
		n += _rows(nr)
		var es: Array = []
		for e in m.emo.keys():
			if float(m.emo[e]) > 0.05:
				es.append([float(m.emo[e]), e])
		es.sort_custom(func(a, b): return a[0] > b[0])
		n += "\n[b]Feelings right now[/b]\n"
		if es.is_empty():
			n += "  calm\n"
		var er: Array = []
		for row in es:
			er.append([m._emotion_word(row[1]), clampf(row[0], 0.0, 1.0), Color(0.75, 0.6, 0.95), ""])
		n += _rows(er)
		n += "\n[b]Fortune today:[/b] +%d%%%s\n" % [int(d.fortune * 100.0), "" if d.fortune > 0.0 else " (did not pray)"]
	elif m != null:
		n += "\n[i]Their deeper needs and feelings show with All-seeing.[/i]\n"
	if m != null and sim.player_needs_effects and d.get("controlled") == true:
		if m.comfort_limits_meditation():
			n += "\n[b]Low Comfort:[/b] Meditation gains are reduced by 25%. Rest somewhere comfortable first.\n"
		if m.spirit_steadies_fear():
			n += "\n[b]High Spirit:[/b] Fear fades faster. Prayer is one way to tend Spirit.\n"
	t["Needs"] = n

	# --- Health.
	var h := _rows([["[b]Health[/b]", d.health(), _need_col(d.health()), "%d%%" % int(d.health() * 100.0)],
		["[b]Meridians[/b]", d.meridians, Color(0.45, 0.75, 1.0), "%d%%" % int(d.meridians * 100.0)]])
	if d.down:
		h += "[color=#ff8080][b]DOWN[/b][/color]: cannot stand\n"
	var wr: Array = []
	for part in d.lost:
		h += "[color=#e08070]Lost their %s on day %d. It will not grow back.[/color]%s\n" % [d.LIMB_NAMES[part], int(d.lost[part]),
			"   [url=why:hurt:%d:%s][color=#d8b060]why?[/color][/url]" % [d.id, part] if asking and d.hurts.has(part) else ""]
	for part in d.hurts:
		if not d.lost.has(part) and d.limb(part) >= 0.4:
			h += "[b]Hurt %s[/b]%s\n" % [d.LIMB_NAMES[part], "   [url=why:hurt:%d:%s][color=#d8b060]why?[/color][/url]" % [d.id, part] if asking else ""]
	for k in d.wounds.keys():
		var v: float = float(d.wounds[k])
		if v > 0.03:
			wr.append([("internal injury" if k == "internal" else String(k)).capitalize(), clampf(v, 0.0, 1.0), Color(0.9, 0.35, 0.3), "%d%%" % int(v * 100.0)])
	if wr.is_empty():
		h += "\nNo wounds.\n"
	else:
		h += "\n[b]Wounds[/b]\n" + _rows(wr)
	t["Health"] = h

	# --- Thoughts and memories.
	var th := ""
	if all_seeing:
		th += "[b]Recent memories[/b]  [i](newest first)[/i]\n"
		var mems: Array = d.memories.slice(maxi(0, d.memories.size() - 14))
		mems.reverse()
		if mems.is_empty():
			th += "  nothing yet\n"
		for mm in mems:
			th += "  [color=#a89a80]Day %d %s[/color]  %s%s\n" % [mm["day"], sim.fmt_time(mm["time"]), mm["text"],
				"   [url=why:memory:%d:%d][color=#d8b060]why?[/color][/url]" % [d.id, mm["n"]] if asking and mm.has("n") else ""]
		if m != null:
			if not m.ambition.is_empty():
				var def: Dictionary = MindData.ambitions().get(m.ambition["id"], {})
				th += "\n[color=#ffd080][b]Ambition:[/b] %s (step %d/%d, method: %s)[/color]\n" % [m.ambition["name"], int(m.ambition["step"]) + 1,
					def.get("steps", []).size(), MindData.action(m.ambition["method"]).get("name", "?") if m.ambition["method"] != "" else "deciding"]
			if not m.last_scores.is_empty():
				th += "\n[b]Considering[/b]\n"
				for row in m.last_scores:
					var k: String = row[1]
					var nm: String = k
					if k.begins_with("mind:join:"):
						nm = "join a gathering"
					elif k.begins_with("mind:"):
						nm = MindData.action(k.substr(5)).get("name", k)
					th += "  %.2f  %s\n" % [row[0], nm]
			var rum: Array = m.beliefs.values().filter(func(b): return b.get("kind", "") == "rumour")
			if not rum.is_empty():
				th += "\n[b]%s (%d)[/b]\n" % ["Believes" if asking else "What you have been told, and by whom", rum.size()]
				# Your own page is not All-seeing: it says where a thing came from, never whether it is true.
				for b in rum.slice(maxi(0, rum.size() - (5 if asking else 12))):
					th += heard_line(sim, b, d) + ("  [color=#ff8080](false)[/color]" if asking and not b["truth"] else "") \
						+ ("   [url=why:rumour:%d:%s][color=#d8b060]why?[/color][/url]" % [d.id, str(m.beliefs.find_key(b)).uri_encode()] if asking else "") + "\n"
		if not d.scheme.is_empty() and d.scheme.has("target") and sim.by_id.has(d.scheme["target"]):
			th += "[color=#ff8080][b]Scheme:[/b] steal from %s (%s)[/color]\n" % [sim.by_id[d.scheme["target"]].short_name(), d.scheme.get("stage", "?")]
	else:
		th += "[i]Their private thoughts and memories show with All-seeing.[/i]\n"
	t["Thoughts"] = th

	# --- People.
	var pe := ""
	if m != null and all_seeing:
		var people: Array = []
		if m.crush() != null:
			people.append("crush on " + m.crush().short_name())
		if m.rival() != null:
			people.append("rival: " + m.rival().short_name())
		for k in m.sworn.keys():
			if sim.by_id.has(k):
				people.append("sworn sibling of " + sim.by_id[k].short_name())
		if not m.society.is_empty():
			people.append("founded the Society of the %s (%d members)" % [m.society["name"], m.society["members"].size()])
		if m.member_of >= 0:
			people.append("secret society member")
		if not people.is_empty():
			pe += "[b]Ties:[/b] %s\n\n" % "; ".join(PackedStringArray(people))
	pe += "[b]Between them and others[/b]\n"
	var rows: Array = []
	for oid in d.rel.keys():
		if not sim.by_id.has(oid):
			continue
		var r: Dictionary = d.rel[oid]
		rows.append([absf(r["affection"]) + float(r["grudge"]), oid, r])
	rows.sort_custom(func(a, b): return a[0] > b[0])
	var shown := 0
	for row in rows:
		var r: Dictionary = row[2]
		var o = sim.by_id[row[1]]
		var word := _rel_word(r)
		if all_seeing:
			pe += "  [url=%d]%s[/url]: %s  [color=#a89a80](affection %.2f, grudge %.2f)[/color]%s\n" % [o.id, o.short_name(), word, r["affection"], r["grudge"],
				"   [url=why:bond:%d:%d][color=#d8b060]why?[/color][/url]" % [d.id, o.id] if asking else ""]
		elif word != "neutral":
			pe += "  [url=%d]%s[/url]: %s\n" % [o.id, o.short_name(), word]
		else:
			continue
		shown += 1
		if shown >= (16 if all_seeing else 8):
			break
	if shown == 0:
		pe += "  (nobody in particular yet)\n"
	t["People"] = pe

	# --- Skills.
	var sk := "[b]Fights with:[/b] %s, %s (%s)\n" % [d.style["name"], _skill_word(d.fighting), d.style.get("stance", "")]
	if all_seeing:
		sk += "[b]Signature move:[/b] %s\n" % d.signature.get("name", "?")
	var cult = sim.cultivation
	var sr: Array = [["Fighting", d.fighting, Color(0.9, 0.6, 0.3), ("%.2f" % d.fighting) if all_seeing else _practice_word(d.fighting)]]
	if cult != null:
		for k in cult.SKILLS:
			var v: float = float(d.skills.get(k, 0.0))
			sr.append([cult.SKILL_NAMES[k], v, Color(0.85, 0.75, 0.4), str(cult.skill_points(v)) if all_seeing else _practice_word(v)])
	sk += "\n[b]Practice[/b]\n" + _rows(sr)
	if m != null and not m.techniques.is_empty():
		sk += "[b]Invented:[/b] %s\n" % ", ".join(PackedStringArray(m.techniques))
	t["Skills"] = sk

	# --- Items.
	var it_s := "[b]Belongings[/b]\n"
	for it in d.items:
		if all_seeing:
			it_s += "  %s, marked with %s: %s\n" % [it["name"], it["mark"], it["location"]]
		else:
			it_s += "  %s, marked with %s%s\n" % [it["name"], it["mark"], "  [color=#ff8080](missing!)[/color]" if it["missed"] else ""]
	if d.items.is_empty():
		it_s += "  nothing of their own\n"
	if d.blade != null:
		it_s += "\n[b]Carries:[/b] [color=#%s]%s[/color], a legendary blade %s\n" % [d.blade["glow"].to_html(false), d.blade["name"], d.blade.get("desc", "")]
		it_s += SwordSpirit.sheet_text(d, -1, true)
	it_s += _sword_portrait_links(sim, d, true)
	if d.carrying != null and all_seeing:
		var owner_name: String = sim.by_id[d.carrying["owner"]].short_name() if sim.by_id.has(d.carrying["owner"]) else "someone"
		it_s += "[color=#ff8080][b]In their waist pouch:[/b] %s, which belongs to %s[/color]\n" % [d.carrying["name"], owner_name]
	if d.get("tools") != null and not d.tools.is_empty():
		it_s += "[b]Tools:[/b] %s\n" % ", ".join(PackedStringArray(d.tools))
	it_s += "[b]Coins:[/b] %d\n" % d.coins
	var pet = sim.animals.pet_of(d) if sim.get("animals")!=null else null
	if pet != null:
		it_s += "[b]Pet:[/b] %s the %s · %d lessons\n" % [pet.pet_name,pet.kind,pet.lessons]
	t["Items"] = it_s

	# --- Nature (personality).
	var na := "[b]Habits you've seen:[/b] %s\n" % ", ".join(PackedStringArray(d.quirks))
	na += "[b]Feet:[/b] %s, %s\n" % [d.foot_size, d.sandal]
	if all_seeing:
		if m != null:
			na += "\n[b]Mind[/b]  [i]%s[/i]\n" % m.hook
		na += "\n[b]Traits[/b]\n"
		var tr_rows: Array = []
		for tr in CastGenerator.TRAITS:
			var v: float = d.tv(tr)
			tr_rows.append([String(tr).capitalize(), v, _trait_col(v), Knowledge.trait_word(tr, v)])
		na += _rows(tr_rows)
		if m != null:
			var vs: Array = m.values.keys().filter(func(k): return float(m.values[k]) > 0)
			vs.sort_custom(func(a, b): return float(m.values[a]) > float(m.values[b]))
			var vnames: Array = vs.map(func(k): return MindData.personality()["values"].get(k, k))
			na += "\n[b]Values:[/b] %s\n" % ", ".join(PackedStringArray(vnames))
			var aff: Array = []
			for tp in m.affinity.keys():
				aff.append("%s %s%s" % [m.affinity[tp]["kind"], m.topic_name(tp), " (OBSESSION)" if tp == m.obsession else ""])
			na += "[b]Feels about:[/b] %s\n" % ", ".join(PackedStringArray(aff))
			if not m.contradiction.is_empty():
				na += "[b]Contradiction:[/b] %s\n" % m.contradiction["text"]
			na += "[b]Voice tics:[/b] %s\n" % ", ".join(PackedStringArray(m.voice.get("tics", [])))
		na += "[b]Coping:[/b] %s   [b]Says:[/b] \"%s\"\n" % [d.coping, d.catchphrase]
		na += "\n[b]Backstory:[/b] %s\n" % " ".join(PackedStringArray(d.backstory))
	else:
		na += "\n[i]Traits ???  (All-seeing shows their whole nature)[/i]\n"
	t["Nature"] = na

	# --- Everything the other systems add, filed by label.
	var extra := ""
	extra += sim.outdoors.describe_extra(d) if sim.outdoors != null else ""
	extra += sim.elders.describe_line(d) if sim.elders != null else ""
	extra += sim.progression.describe(d, all_seeing) if sim.progression != null else ""
	extra += sim.law.describe(d) if sim.law != null else ""
	extra += sim.lineage.describe(d, all_seeing) if sim.get("lineage") != null else ""
	extra += sim.season.describe_extra(d) if sim.season != null else ""
	extra += sim.rituals.describe_person(d) if sim.rituals != null else ""
	if sim.kin != null:
		extra += sim.kin.describe(d)
	extra += sim.kitchen.describe_person(d) if sim.kitchen != null else ""
	var env_line: String = sim.env.status_text(d) if sim.env != null else ""
	if env_line != "":
		extra += "[b]Air:[/b] %s\n" % env_line
	_merge(t, route(extra))
	return _ordered(t)


# ---------------------------------------------------------------- play mode: only what you know (§24d)

## panel is the inspect panel (it has the knowledge helpers). Same tabs, fewer facts.
static func known_tabs(panel, d) -> Array:
	var sim = panel.sim
	var k = sim.mode.knowledge
	var me = sim.mode.player
	var rec: Dictionary = k.record(d.id)
	var t := {}
	for n in TAB_NAMES:
		t[n] = ""
	var o := ""
	if k.can_see_person(d):
		var doing: String = d.cover_text if d.cover_text != "" else d.goal_text
		if d.goal_key in ["steal", "hide_loot"]:
			doing = "Walking somewhere, looking casual"
		o += "[b]Right now:[/b] %s\n" % doing
		o += "[b]Looks:[/b] %s\n" % panel._visible_mood(d)
	else:
		var where: String = rec["last_room"]
		if where == "":
			o += "[b]Right now:[/b] somewhere you can't see.\n"
		else:
			o += "[b]Right now:[/b] out of sight. Last seen in the %s, %s.\n" % [sim.map.room_name(where), panel._ago(float(rec["last_time"]))]
	if not k.knows_name(d):
		o += "\nYou'd have to get closer to learn who they are.\n"
		t["Overview"] = o
		return _ordered(t)
	o += "Age about %d · from %s\n" % [d.age, d.home if int(rec["chats"]) > 0 else "???"]
	var theirs: Dictionary = d.rel_to(me.id)
	var mine: Dictionary = me.rel_to(d.id)
	o += "\nThey seem %s toward you. You feel %s toward them.\n" % [Knowledge.feeling_word(theirs), Knowledge.feeling_word(mine)]
	var ties := ""
	if me.mind != null:
		if me.mind.crush() == d:
			ties += "You have a crush on %s.\n" % d.short_name()
		if me.mind.sworn.has(d.id):
			ties += "You are sworn siblings.\n"
		elif float(mine.affection) >= 0.3:
			ties += "You consider %s a friend.\n" % d.short_name()
	o += ties
	t["Overview"] = o

	# Health: only what shows.
	var h := ""
	if k.can_see_person(d):
		if d.is_down():
			h += "[color=#ff8080][b]Down on the ground.[/b][/color]\n"
		for w in d.wounds.keys():
			if float(d.wounds[w]) > 0.05:
				h += "  %s\n" % (w if w != "internal" else "pale, holding their side")
		if h == "":
			h = "They look well enough.\n"
	else:
		h = "You can't see them right now.\n"
	t["Health"] = h

	# Nature: the traits you've noticed.
	var na := ""
	var shown: Array = k.revealed_traits(d)
	var words: Array = []
	for tr in shown:
		words.append(Knowledge.trait_word(tr, d.tv(tr)))
	var unknown: int = 10 - shown.size()
	var nature := ", ".join(PackedStringArray(words))
	if unknown > 0:
		nature += ("  " if nature != "" else "") + "(??? %d more you haven't noticed yet)" % unknown
	na += "[b]Nature:[/b] %s\n" % nature
	var quirks: Array = k.seen_quirks(d)
	na += "[b]Habits you've seen:[/b] %s\n" % (", ".join(PackedStringArray(quirks)) if not quirks.is_empty() else "???")
	var interests: Array = me.mind.interests_known_about(d.id)
	if not interests.is_empty():
		var names := interests.map(func(topic): return d.mind.topic_name(topic))
		na += "[b]Likes:[/b] %s\n" % ", ".join(PackedStringArray(names))
	if float(rec["seen"]) >= 60.0:
		na += "[b]Feet:[/b] %s, %s\n" % [d.foot_size, d.sandal]
	if int(rec["chats"]) > 0:
		na += "[b]Always says:[/b] \"%s\"\n" % d.catchphrase
	t["Nature"] = na

	if float(rec["seen"]) >= 60.0:
		t["Skills"] = "[b]Fights with:[/b] %s\n" % d.style["name"]
	else:
		t["Skills"] = "You haven't watched them long enough to judge.\n"

	# Thoughts: shared memories and what you've heard.
	var th := ""
	var n_shared := 0
	for mm in me.memories:
		if String(mm["text"]).contains(d.short_name()) and n_shared < 6:
			th += "  Day %d: %s\n" % [mm["day"], mm["text"]]
			n_shared += 1
	if th != "":
		th = "[b]Your memories of them[/b]\n" + th
	var heard: Array = []
	for key in me.beliefs.keys():
		var b: Dictionary = me.beliefs[key]
		if b.get("thief", -1) == d.id and sim.by_id.has(b.get("victim", -1)):
			heard.append("They opened %s's chest. [i][color=#a89a80]%s[/color][/i]" % [sim.by_id[b["victim"]].short_name(), Provenance.describe(sim, b, me)])
		elif b.get("victim", -1) == d.id:
			heard.append("Their %s went missing." % b["item"])
	if me.mind != null:
		for b in me.mind.beliefs.values():
			if int(b.get("about", -1)) == d.id and b.get("kind", "") == "rumour":
				heard.append(heard_line(sim, b, me).strip_edges())
	for it in d.items:
		if it["missed"]:
			heard.append("Lost their %s (it was on the board)." % it["name"])
	if not heard.is_empty():
		th += "\n[b]What you know about them, and how[/b]\n"
		for hh in heard:
			th += "  %s\n" % hh
	t["Thoughts"] = th if th != "" else "You don't know what goes on in their head.\n"

	# People.
	var pe := ties
	if float(rec["seen"]) >= 120.0:
		var friends: Array = []
		var rivals: Array = []
		for oid in d.rel.keys():
			var r: Dictionary = d.rel[oid]
			if not sim.by_id.has(oid) or oid == me.id:
				continue
			var other = sim.by_id[oid]
			if not k.knows_name(other):
				continue
			if float(r["affection"]) >= 0.3:
				friends.append(other.short_name())
			elif float(r["grudge"]) > 0.3 and float(rec["seen"]) >= 240.0:
				rivals.append(other.short_name())
		if not friends.is_empty():
			pe += "[b]Friends:[/b] %s\n" % ", ".join(PackedStringArray(friends))
		if not rivals.is_empty():
			pe += "[b]Doesn't get on with:[/b] %s\n" % ", ".join(PackedStringArray(rivals))
	t["People"] = pe if pe != "" else "You haven't seen enough of them to know their friends.\n"

	# Items: anything with your mark on it is a clue (§14).
	var c = d.carrying
	var it_s := ""
	if c != null and k.can_see_person(d) and int(c["owner"]) == me.id:
		it_s += "[color=#ff8080][b]Something in their waist pouch is marked with %s. That's YOUR mark.[/b][/color]\n" % c["mark"]
	if d.blade != null:
		it_s += SwordSpirit.sheet_text(d, me.id, false)   # what you know about it, which may be nothing
	if k.can_see_person(d):
		it_s += _sword_portrait_links(sim, d, false)
	t["Items"] = it_s if it_s != "" else "Nothing you've seen.\n"
	t["Needs"] = "[b]Looks:[/b] %s\n\n[i]You can only guess how they really feel.[/i]\n" % panel._visible_mood(d)
	return _ordered(t)


static func _sword_portrait_links(sim, d, show_name: bool) -> String:
	var links := ""
	for sword in sim.gear.carried_legendary_swords(d):
		var label := "View sword portrait"
		if show_name:
			label = "View portrait of " + str(sword["name"]).replace("[", "[lb]")
		links += "[url=sword:%d]%s[/url]\n" % [sword["uid"], label]
	return links


## Sheet as one long string (the old inspect text), for tests and anything that wants it whole.
static func joined(tab_list: Array) -> String:
	var s := ""
	for pair in tab_list:
		if String(pair[1]).strip_edges() == "":
			continue
		s += "\n[b]— %s —[/b]\n%s" % [pair[0], pair[1]]
	return s


# ---------------------------------------------------------------- routing other systems' lines

## Splits inspect text into blocks (a line plus the indented lines under it) and files each
## block under a tab by the words in its first bold label.
static func route(text: String) -> Dictionary:
	var out := {}
	var block := ""
	var head := ""
	for raw in text.split("\n"):
		var line: String = raw
		if line.strip_edges() == "":
			continue
		var indented := line.begins_with("  ")
		if not indented and block != "":
			_add(out, _tab_for(head), block)
			block = ""
		if not indented:
			head = line
		block += line + "\n"
	if block != "":
		_add(out, _tab_for(head), block)
	return out


static func _tab_for(line: String) -> String:
	var label := line.to_lower()
	var b := label.find("[b]")
	if b >= 0:
		var e := label.find("[/b]", b)
		label = label.substr(b + 3, (e - b - 3) if e > b else -1)
	for r in ROUTES:
		for word in r[1]:
			if label.contains(word):
				return r[0]
	return "Overview"


static func _add(out: Dictionary, tab: String, block: String) -> void:
	out[tab] = String(out.get(tab, "")) + block


static func _merge(t: Dictionary, extra: Dictionary) -> void:
	for k in extra.keys():
		var sep := "\n" if String(t.get(k, "")) != "" else ""
		t[k] = String(t.get(k, "")) + sep + String(extra[k])


static func _ordered(t: Dictionary) -> Array:
	var out: Array = []
	for n in TAB_NAMES:
		out.append([n, String(t.get(n, ""))])
	return out


# ---------------------------------------------------------------- words and bars

## Label / bar / word rows, lined up in a table.
static func _rows(rows: Array) -> String:
	var s := "[table=3]"
	for r in rows:
		s += "[cell]  %s   [/cell][cell]%s[/cell][cell]  %s[/cell]" % [r[0], _bar(float(r[1]), r[2]), r[3]]
	return s + "[/table]\n"


## A solid bar drawn with background colour (the fallback font has no block glyphs).
static func _bar(v: float, col: Color, width: int = 30) -> String:
	var n := clampi(int(round(clampf(v, 0.0, 1.0) * width)), 0, width)
	var s := ""
	if n > 0:
		s += "[bgcolor=#%s]%s[/bgcolor]" % [col.to_html(false), " ".repeat(n)]
	if n < width:
		s += "[bgcolor=#2a2420]%s[/bgcolor]" % " ".repeat(width - n)
	return s


static func _need_col(v: float) -> Color:
	if v > 0.6:
		return Color(0.45, 0.8, 0.4)
	if v > 0.3:
		return Color(0.9, 0.75, 0.3)
	return Color(0.9, 0.35, 0.3)


static func _mood_col(m: float) -> Color:
	return _need_col(0.5 + m * 0.5)


static func _trait_col(v: float) -> Color:
	return Color(0.4, 0.6, 0.95).lerp(Color(0.95, 0.6, 0.35), clampf(v, 0.0, 1.0))


static func _need_word(v: float) -> String:
	if v > 0.75:
		return "content"
	if v > 0.5:
		return "fine"
	if v > 0.25:
		return "wanting"
	return "[color=#ff8080]badly in need[/color]"


static func _practice_word(v: float) -> String:
	if v > 0.75:
		return "masterful"
	if v > 0.5:
		return "skilled"
	if v > 0.3:
		return "solid"
	if v > 0.15:
		return "green"
	return "raw"


static func _rel_word(r: Dictionary) -> String:
	var a: float = float(r["affection"])
	var g: float = float(r["grudge"])
	if g > 0.5:
		return "[color=#ff8080]hates[/color]"
	if g > 0.25:
		return "[color=#ffb080]resents[/color]"
	if a >= 0.6:
		return "[color=#90e090]close friend[/color]"
	if a >= 0.3:
		return "friendly"
	if a > 0.08:
		return "warm"
	return "neutral"


static func _skill_word(v: float) -> String:
	if v > 0.75:
		return "a master"
	if v > 0.5:
		return "skilled"
	if v > 0.3:
		return "competent"
	if v > 0.15:
		return "a beginner"
	return "hopeless"


static func _mood_word(m: float) -> String:
	if m > 0.4:
		return "happy"
	if m > 0.1:
		return "content"
	if m > -0.1:
		return "calm"
	if m > -0.4:
		return "low"
	return "miserable"
