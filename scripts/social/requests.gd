extends RefCounted
## Drafts stay in the session so previewing, cancelling and replaying do not
## create promises. Only confirming a specific sentence can change the world.
const TOOLS := ["bucket", "broom", "rake", "hatchet", "hoe", "trowel", "pruners"]
const VOLUMES := ["Whisper", "Normal", "Loud"]
const TONES := ["Polite", "Friendly", "Blunt"]

static func tool(sim, a, b):
	var g = sim.gear
	var h = g.hand_of(b)
	if h == null or h.kind not in TOOLS or g.hand_of(a) != null or a.carrying != null:
		return null
	if g.offhand_of(a) != null and (g.two_handed(h) or g.two_handed(g.offhand_of(a))):
		return null
	if a.tile.distance_squared_to(b.tile) > 1 or not sim.map.in_view(a.tile, b.tile):
		return null
	return h

static func sentence(t, draft: Dictionary) -> String:
	var verb: String
	if draft.get("task",false):
		verb = t.sim.conversations.obligations.verb(draft)
	elif draft.kind == "tool":
		verb = "pass me the " + draft.item
	else:
		var action := "practise with me for five minutes" if draft.kind == "practice" else "meet me"
		verb = "%s at the %s on %s" % [action, t.place_name(draft.place), t.time_label(draft.at)]
	match draft.tone:
		0: return "Could you please %s?" % verb
		1: return "Would you do me a favor and %s?" % verb
	return verb.left(1).to_upper() + verb.substr(1) + "."

static func choices(c, a, b) -> Array:
	var t = c.threads
	var d: Dictionary = c.active.draft
	var out := []
	match d.stage:
		"favor":
			if not t._has_plan(a.id, b.id) and not t.open_times(a, b, true).is_empty():
				out.append(["ask:practice", "Be my practice partner in the training yard"])
			var h = tool(c.sim, a, b)
			if h != null:
				out.append(["ask:tool", "Pass me the " + h.name])
			out.append_array(c.obligations.candidates(a,b))
		"place":
			out = [["ask:well", "At the well"], ["ask:board", "At the notice board"]]
		"time":
			for at in t.open_times(a, b, d.kind == "practice"):
				out.append(["ask:at:" + str(int(at)), t.time_label(at)])
		"preview":
			out.append(["ask:confirm", "[LIE] Say it" if d.kind == "lie" else "Say it"])
			out.append(["ask:volume", "Change volume"])
			for i in TONES.size():
				if i != d.tone:
					out.append(["ask:tone:" + str(i), "Change tone to " + TONES[i].to_lower()])
		"volume":
			for i in VOLUMES.size():
				if i != 0 or c._distance(a, b) <= 1:
					out.append(["ask:volume:" + str(i), VOLUMES[i]])
		_:
			out.append_array(c.obligations.choices(a,b,d))
	out.append(["ask:cancel", "Cancel and return to topics"])
	return out

static func choose(c, a, b, key: String) -> void:
	if key == "cancel":
		c.active.erase("draft")
		return
	if key in ["favor", "place"]:
		c.active.draft = {"stage":key, "tone":0, "volume":1}
		return
	var d: Dictionary = c.active.draft
	if key in ["well", "board", "practice"]:
		d.kind = "practice" if key == "practice" else "meet"
		d.place = "yard" if key == "practice" else key
		d.stage = "time"
	elif key.begins_with("at:"):
		d.at = float(key.get_slice(":", 1))
		d.stage = "preview"
	elif key == "tool":
		var h = tool(c.sim, a, b)
		d.merge({"kind":"tool", "uid":h.uid, "item":h.name, "stage":"preview"}, true)
	elif key == "volume":
		d.stage = "volume"
	elif key.begins_with("volume:"):
		d.volume = int(key.get_slice(":", 1))
		d.stage = "preview"
	elif key.begins_with("tone:"):
		d.tone = int(key.get_slice(":", 1))
	elif key == "confirm":
		c.active.erase("draft")
		resolve(c, c.active, a, b, d)
	else:
		c.obligations.draft(a,b,d,key)

static func speak(c, session: Dictionary, a, b, d: Dictionary) -> void:
	var words := sentence(c.threads, d)
	c._line(session, a, words)
	session.lines.back().volume = VOLUMES[d.volume]
	if d.kind == "lie":
		session.lines.back().marker = "[LIE] "
	overhear(c,a,b,words,d.volume)


static func overhear(c,a,b,words: String,volume: int) -> void:
	var radius: int = [0, 2, 5][volume]
	if radius == 0:
		return
	for listener in c.sim.cast:
		if listener == a or listener == b or listener.gone or listener.asleep or listener.is_down():
			continue
		if listener.tile.distance_to(a.tile) <= radius and c.sim.map.in_view(listener.tile, a.tile):
			listener.add_memory("I heard %s say to %s, “%s”" % [a.short_name(), b.short_name(), words], 0.35)


static func initiate(c, session: Dictionary, a, b, interactive: bool) -> bool:
	if a.tv("diligence") < 0.7 or a.energy < 0.35 or a.health() < 0.55 or a.rel_to(b.id).affection < 0.25:
		return false
	var t = c.threads
	if t._has_plan(a.id, b.id):
		return false
	var times: Array = t.open_times(a, b, true)
	if times.is_empty():
		return false
	var d := {"kind":"practice", "at":times.front(), "place":"yard", "tone":0, "volume":1}
	if interactive:
		speak(c, session, a, b, d)
		session.practice_offer = d
	else:
		resolve(c, session, a, b, d)
		b.say(session.lines.back().text)
	return true


static func resolve(c, session: Dictionary, a, b, d: Dictionary) -> void:
	var t = c.threads
	speak(c, session, a, b, d)
	if d.get("task",false):
		c.obligations.negotiate(c,session,a,b,d)
		return
	var rel = b.rel_to(a.id)
	var reply := ""
	if rel.grudge >= 0.22 or rel.affection < -0.05:
		reply = "I’d rather keep my distance right now."
	elif d.tone == 2 and b.tv("pride") > 0.6:
		reply = "Don’t order me around."
	elif d.kind == "tool":
		var h = tool(c.sim, a, b)
		if h == null or h.uid != d.uid:
			reply = "I can’t pass that to you now."
		elif b.tv("kindness") + rel.affection < 0.3:
			reply = "I’m keeping it."
		else:
			var g = c.sim.gear
			g.hands[a.id] = g._take_off(b, "hand")
			g._changed()
			reply = "Here you go."
			b.add_memory("Passed the %s to %s." % [d.item, a.short_name()], 0.4)
	elif t._has_plan(a.id, b.id) or not t.open_times(a, b, d.kind == "practice").has(d.at):
		reply = "That time won’t work for me."
	elif d.kind == "practice" and (b.health() < 0.55 or b.energy < 0.2):
		reply = "I’m not up to training."
	else:
		t.schedule(a, b, d.kind, d.at, d.place, d.volume == 2)
		reply = "I’ll be there."
	c._line(session, b, reply)
	c._end_exchange(session)
