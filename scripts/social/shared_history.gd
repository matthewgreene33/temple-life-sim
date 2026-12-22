extends RefCounted
## Directional, bounded memories. Only a participant can initiate a callback.
var sim
var entries := {}
var serial := 0
var conversations := 0

func _init(world) -> void:
	sim = world

func remember(a,b,kind: String,detail: String) -> void:
	var shelf: Array = entries.get_or_add(a.id,[])
	serial += 1
	shelf.push_front({"id":serial,"other":b.id,"kind":kind,"detail":detail,"at":sim.total_minutes,"spoken":false})
	if shelf.size()>24:
		shelf.pop_back()

func recent(a,b) -> Dictionary:
	for m in entries.get(a.id,[]):
		if m.other == b.id and not m.spoken and sim.total_minutes - m.at < 4320:
			return m
	return {}

func wanted(a,c):
	for m in entries.get(a.id,[]):
		if m.spoken or sim.total_minutes - m.at < 30 or sim.total_minutes - m.at >= 4320:
			continue
		var b = sim.by_id.get(m.other)
		if c.can_approach(a,b) and b.tile.distance_to(a.tile)<=18 and recent(a,b).get("id",-1)==m.id:
			return b
	return null

func _question(m: Dictionary) -> String:
	match m.kind:
		"mockery": return "When I spilled the %s, you laughed. Did you mean to embarrass me?" % m.detail
		"kindness": return "You were kind to me when I spilled the %s. I appreciated that." % m.detail
		"practice": return "I’ve been thinking about our practice together. How did it feel to you?"
		"kept": return "I remember you kept your word about %s. Thank you." % m.detail
		"deceit": return "I asked the owner about %s. They said no. Why did you lie to me?" % m.detail
		"meeting": return "I’m glad we made time to meet at the %s. Are you?" % m.detail
		_: return "You gave me your word about %s. What happened?" % m.detail

func _answers(m: Dictionary) -> Dictionary:
	match m.kind:
		"mockery": return {"warm":["Apologize","I shouldn’t have laughed. I’m sorry."],"neutral":["Listen","I hear you."],"cold":["Mock them again","It’s still funny."]}
		"kindness": return {"warm":["Put them at ease","Everyone spills things. Don’t worry about it."],"neutral":["Accept their thanks","You’re welcome."],"cold":["Brush them off","I didn’t give it another thought."]}
		"practice": return {"warm":["Praise their training","I liked training with you. You kept me going."],"neutral":["Focus on technique","There’s plenty I still need to work on."],"cold":["Belittle their skill","I could have learned more on my own."]}
		"kept": return {"warm":["Reassure them","Your trust matters to me."],"neutral":["Acknowledge it","I said I’d do it."],"cold":["Ask for distance","Don’t make a habit of relying on me."]}
		"meeting": return {"warm":["Value their company","Yes. It was good to spend time together."],"neutral":["Be reserved","It was fine."],"cold":["Express regret","I wish I’d spent the time alone."]}
		"deceit": return {"warm":["Own up","I lied because I wanted you to keep quiet. I’m sorry."],"neutral":["Decline to explain","I don’t want to talk about it."],"cold":["[LIE] Double down","They gave me permission. They’re lying to you."]}
		_: return {"warm":["Apologize","I let you down. You deserved better."],"neutral":["Acknowledge the breach","I know what I said."],"cold":["Dismiss their grievance","I had more important things to do."]}

func rows(m: Dictionary) -> Array:
	var out := []
	var choices := _answers(m)
	for key in choices:
		out.append(["memory:" + key,choices[key][0]])
	return out

func words(m: Dictionary,key: String) -> String:
	return _answers(m)[key][1]

func open(c,s: Dictionary,a,b,interactive: bool) -> bool:
	var m := recent(a,b)
	if m.is_empty() or sim.total_minutes - m.at < 30:
		return false
	c._line(s,a,_question(m))
	s.memory = m
	if not interactive:
		var choice := "cold" if b.rel_to(a.id).grudge >= 0.45 else ("warm" if b.tv("kindness") + b.rel_to(a.id).affection >= 0.5 else "neutral")
		answer(c,s,a,b,choice)
		b.say(s.lines[1].text)
	return true

func answer(c,s: Dictionary,a,b,key: String) -> bool:
	var m: Dictionary = s.memory
	if m.spoken or m.other != b.id:
		return false
	c._line(s,b,words(m,key))
	var breach: bool = m.kind in ["broken","betrayed","deceit","mockery"]
	if key == "warm":
		if breach:
			c._line(s,a,c.threads.repair(b,a,0.05,"That helps. I’ll remember what happened."))
		else:
			a.add_affection(b,0.05)
			c._line(s,a,"I’m glad to hear that.")
	elif key == "cold":
		if m.kind == "deceit":
			s.lines.back().marker = "[LIE] "
		a.add_grudge(b,0.06,"dismissed me when I brought up " + m.detail)
		a.add_affection(b,-0.04)
		c._line(s,a,"I see where we stand.")
	else:
		c._line(s,a,"All right. I’ll leave it there.")
	m.spoken = true
	m.answer = key
	conversations += 1
	# A shared session is a single conversation, even though both remember it.
	for other in entries.get(b.id,[]):
		if other.other == a.id and other.kind == m.kind and other.at == m.at:
			other.spoken = true
	s.erase("memory")
	c._end_exchange(s)
	return true
