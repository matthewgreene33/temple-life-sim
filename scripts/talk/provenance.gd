extends RefCounted
## Where somebody's knowledge came from. Every belief may carry one record, belief.how:
##   chain    [{id, day, at, said}], the oldest teller first and whoever told the holder last.
##            said is how that teller claimed to know: "saw", "told", "think", "self" (it is about
##            themselves) or "" (they did not say). Empty when the holder saw it or worked it out.
##   saw      who is said to have seen it, or -1. The holder's own id only if they saw it themselves.
##   sure     0 to 1, how far the holder trusted it when they took it in.
##   quiet    they were asked to keep it to themselves.
##   checked  "" (only heard), "saw", "admitted" or "denied".
##   also     ids of others who told them the same thing later.
## It holds what the holder was told, so it can be wrong. Whether the thing is true is belief.truth,
## which only All-seeing may show. Read the record with of(): it fills in beliefs that have none.

const LONGEST := 6
const CLAIMED := {"saw": "They say they saw it.", "told": "They say somebody told them.", "think": "They only think so.",
	"self": "They said it about themselves.", "": "They did not say how they know."}


static func _blank(sure: float) -> Dictionary:
	return {"chain": [], "saw": -1, "sure": sure, "quiet": false, "checked": "", "also": []}


static func seen(holder) -> Dictionary:
	var h := _blank(1.0)
	h.saw = holder.id
	h.checked = "saw"
	return h


static func _link(sim, id: int, said: String) -> Dictionary:
	return {"id": id, "day": sim.day(), "at": sim.total_minutes, "said": said}


static func _of_chain(chain: Array, sure: float, quiet: bool) -> Dictionary:
	var h := _blank(sure)
	h.chain = chain.slice(maxi(0, chain.size() - LONGEST))
	h.quiet = quiet
	if not chain.is_empty() and chain[0].said in ["saw", "self"]:
		h.saw = int(chain[0].id)
	return h


## Told in so many words (Talk To). Only what the teller said about how they know is kept.
static func told(sim, teller, c: Dictionary, sure: float, quiet: bool) -> Dictionary:
	var src := str(c.get("src", ""))
	if int(c.get("who", -1)) == teller.id:
		return _of_chain([_link(sim, teller.id, "self")], sure, quiet)
	if src.begins_with("told:"):
		var from := int(src.get_slice(":", 1))
		var said := str(c.get("via", ""))
		if said == "" and from == int(c.get("who", -1)):
			said = "self"
		return _of_chain([_link(sim, from, said), _link(sim, teller.id, "told")], sure, quiet)
	return _of_chain([_link(sim, teller.id, "think" if src.begins_with("think") else src)], sure, quiet)


## Passed on as gossip: the teller hands over the whole chain, with themselves at the end of it.
static func passed(sim, teller, b: Dictionary, sure: float, quiet := false) -> Dictionary:
	var h := of(sim, b, teller)
	var said := "think"
	if _subject(b) == teller.id:
		said = "self"
	elif int(h.saw) == teller.id:
		said = "saw"
	elif not h.chain.is_empty():
		said = "told"
	return _of_chain((h.chain if said == "told" else []) + [_link(sim, teller.id, said)], sure, quiet)


static func _subject(b: Dictionary) -> int:
	return int(b.get("about", b.get("thief", b.get("who", -1))))


## The record of a belief. Older code only writes a source text, and that is read here.
static func of(sim, b: Dictionary, holder) -> Dictionary:
	if b.has("how"):
		return b.how
	var text := str(b.get("source", ""))
	if text == "saw it":
		return seen(holder)
	var id := int(b.get("source_id", -1))
	if text == "confided":
		id = _subject(b)
	for lead in ["heard from ", "told by "]:
		if id < 0 and text.begins_with(lead):
			for other in sim.by_id:
				if sim.by_id[other].short_name() == text.trim_prefix(lead):
					id = other
	if id < 0 or id == holder.id:
		return _blank(0.7)
	var link := _link(sim, id, "self" if id == _subject(b) else "")
	link.day = int(b.get("day", sim.day()))
	link.erase("at")
	return _of_chain([link], 0.7, b.get("confided", false))


## Somebody else says the same. It counts for more than hearing it twice from one mouth.
static func same_again(sim, b: Dictionary, holder, teller) -> void:
	var h: Dictionary = of(sim, b, holder)
	b.how = h
	if h.chain.any(func(l): return int(l.id) == teller.id) or teller.id in h.also or int(h.saw) == holder.id:
		return
	if teller.id == _subject(b):
		h.checked = "admitted"
		h.sure = 1.0
		return
	h.also.append(teller.id)
	h.sure = lerpf(float(h.sure), 1.0, 0.35)


static func denied(sim, b: Dictionary, holder) -> void:
	var h: Dictionary = of(sim, b, holder)
	b.how = h
	if h.checked == "":
		h.checked = "denied"


## The last teller, or -1. This is who the holder can name when somebody asks "Who says so?".
static func teller(sim, b: Dictionary, holder) -> int:
	var h := of(sim, b, holder)
	return int(h.chain.back().id) if not h.chain.is_empty() else -1


static func sure_words(sure: float) -> String:
	return "sure of it" if sure >= 0.85 else ("fairly sure" if sure >= 0.6 else "not sure")


## The record in plain words, from the holder's side. The player's own reads "you".
static func describe(sim, b: Dictionary, holder) -> String:
	var h := of(sim, b, holder)
	var mine: bool = sim.mode != null and not sim.mode.watch and sim.mode.player == holder
	var me: String = "you" if mine else holder.short_name()
	var name := func(id) -> String:
		return me if int(id) == holder.id else (sim.by_id[int(id)].short_name() if sim.by_id.has(int(id)) else "somebody")
	var out := []
	if int(h.saw) == holder.id:
		return "%s saw it %s." % ["You" if mine else me, "yourself" if mine else "themselves"]
	if h.chain.is_empty():
		var text := str(b.get("source", ""))
		return "%s %s." % ["You" if mine else me, text if text in ["found the letter", "found the jar", "heard it"] else "worked it out"]
	var last: Dictionary = h.chain.back()
	var first: Dictionary = h.chain[0]
	out.append("%s told %s on day %d." % [name.call(last.id), me, int(last.day)])
	if h.chain.size() == 1:
		out.append(CLAIMED[last.said])
	else:
		var line := "They had it from %s" % name.call(h.chain[-2].id)
		if h.chain.size() > 2:
			line += ", and it began with %s" % name.call(first.id)
		line += {"saw": ", who is said to have seen it", "self": ", who it is about", "think": ", who only guessed"}.get(first.said, "")
		out.append(line + ".")
	if not h.also.is_empty():
		out.append("%s said the same." % " and ".join(PackedStringArray(h.also.map(name))))
	match str(h.checked):
		"admitted": out.append("%s admitted it." % name.call(_subject(b)))
		"denied": out.append("%s denies it." % name.call(_subject(b)))
	if h.quiet:
		out.append("%s asked %s to keep it quiet." % [name.call(last.id), me])
	out.append("%s %s %s." % ["You" if mine else me, "are" if mine else "is", sure_words(float(h.sure))])
	return " ".join(PackedStringArray(out))
