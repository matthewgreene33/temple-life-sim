extends RefCounted
## A statement has an original subject, an evidence key and a speaker.
## A listener receives an attributed account, never the speaker's witness record.
const Why = preload("res://scripts/why/why.gd")
const Word = preload("res://scripts/word.gd")
var sim
var agreements := {} # speaker -> evidence key -> buyer
var accounts := {} # listener -> evidence key -> statements heard
var attempts := {} # speaker -> target -> last demand time

func _init(world) -> void:
	sim = world

func sealed(speaker, key: String) -> bool:
	return agreements.get(speaker.id,{}).has(key)

func can_demand(a,b) -> bool:
	return sim.total_minutes - attempts.get(a.id,{}).get(b.id,-1440.0) >= 1440.0 and not sim.word.is_authority(b)

## Keep what somebody was told, who told them, and whether it clashes with what they knew.
func _record(a,b,r: Dictionary,deny := false) -> void:
	var heard: Array = accounts.get_or_add(b.id,{}).get_or_add(r.key,[])
	if heard.any(func(old): return old.speaker == a.id and old.text == r.text and old.deny == deny):
		return
	var conflict := heard.any(func(old): return old.deny != deny or old.text != r.text)
	conflict = conflict or (deny and sim.word.recent_observations(b).any(func(obs): return Word.observation_key(obs) == r.key))
	heard.append({"speaker":a.id,"text":r.text,"deny":deny,"at":sim.total_minutes,"conflict":conflict})
	b.add_memory("%s %s “%s”" % [a.short_name(),"denied" if deny else "told me",r.text],0.7)
	if conflict:
		b.mind.feel("suspicion",0.25)
		b.add_affection(a,-0.05, "told what they promised to keep quiet")
		Why.shift(b, a, "respect", clampf(b.rel_to(a.id).respect - 0.08,-1.0,1.0), "told what they promised to keep quiet")
		b.add_memory("The accounts disagree about “%s”." % r.text,0.75)

func _seal(holder,buyer,r: Dictionary) -> void:
	agreements.get_or_add(holder.id,{})[r.key] = buyer.id
	if r.inc >= 0:
		sim.word.reports.get(holder.id,[]).erase(r.inc)
	holder.add_memory("I agreed to keep quiet about “%s”." % r.text,0.75)

func break_seal(holder,key: String,volume := 1) -> void:
	if not sealed(holder,key):
		return
	var id = agreements[holder.id][key]
	agreements[holder.id].erase(key)
	var buyer = sim.by_id.get(id)
	if buyer != null and volume > 0 and sim.conversations.obligations.nearby(buyer,holder,5 if volume == 2 else 2):
		buyer.add_grudge(holder,0.25,"broke a promise of silence")

## A blackmailer walks up with what they know (mind action "blackmail").
func npc_demand(a,b) -> bool:
	var c = sim.conversations
	if b == null or a.fight != null or b.fight != null or not c.obligations.nearby(a,b) or c._distance(a,b) > 2 or not can_demand(a,b):
		return false
	var line: Dictionary = c.openers.demand(a,b)
	return not line.is_empty() and c.open_with(a,b,line)
