extends RefCounted
## A statement has an original subject, an evidence key and a speaker.
## A listener receives an attributed account, never the speaker's witness record.
const Word = preload("res://scripts/word.gd")
var sim
var agreements := {} # speaker -> evidence key -> buyer
var accounts := {} # listener -> evidence key -> statements heard
var demands := []
var attempts := {} # speaker -> target -> last demand time

func _init(world) -> void:
	sim = world

func sealed(speaker, key: String) -> bool:
	return agreements.get(speaker.id,{}).has(key)

func evidence(person) -> Array:
	var out := []
	var seen := {}
	for r in sim.word.recent_observations(person):
		var k := Word.observation_key(r)
		if seen.has(k) or r.who == person.id or r.get("offence","") == "" or not sim.by_id.has(r.who):
			continue
		seen[k] = true
		out.append({"key":k,"about":r.who,"text":str(r.line),"direct":true,
			"sensitive":r.get("offence","") != "", "inc":r.get("inc",-1)})
	for b in person.mind.beliefs.values():
		var k: String = b.key
		if seen.has(k) or not sim.by_id.has(b.about):
			continue
		var words: String = sim.minds.rumour_text(b)
		if words == "" or words == "something happened":
			continue
		seen[k] = true
		out.append({"key":k,"about":b.about,"text":words,"direct":false,
			"sensitive":b.get("secret",false) or b.get("valence",0.0) < 0,"inc":-1})
	return out

func _new_to(listener, claim: Dictionary) -> bool:
	if listener.mind.beliefs.has(claim.key) or accounts.get(listener.id,{}).has(claim.key):
		return false
	return not sim.word.recent_observations(listener).any(func(r): return Word.observation_key(r) == claim.key)

func marker(d: Dictionary) -> String:
	if d.get("bluff",false):
		return "[BLUFF] "
	if d.kind == "deny":
		return "[LIE] "
	if d.has("claim") and not d.claim.get("direct",true):
		return "[HEARSAY] "
	return ""

func _description(claim: Dictionary) -> String:
	return ("Witnessed · " if claim.direct else "Heard · ") + claim.text

func _say(claim: Dictionary) -> String:
	return ("I saw this myself. " if claim.direct else "I heard this. ") + claim.text

func _open(person, listener) -> Array:
	return evidence(person).filter(func(r): return not sealed(person,r.key) and r.about != listener.id and _new_to(listener,r))

func news_choices(a,b) -> Array:
	var out := []
	for r in _open(a,b):
		var tag := "[HEARSAY] " if not r.direct else ""
		out.append(["news:" + r.key,tag + _say(r)])
	out.append(["direct","Keep it private"])
	return out

func share_news(c,s: Dictionary,a,b,key: String) -> bool:
	for r in _open(a,b):
		if r.key == key:
			_transfer(c,s,a,b,r)
			c._line(s,b,"I’ll remember what you told me.")
			c._connect(s,a,b,0.01)
			c._end_exchange(s)
			return true
	return false

func can_demand(a,b) -> bool:
	return sim.total_minutes - attempts.get(a.id,{}).get(b.id,-1440.0) >= 1440.0 and not sim.word.is_authority(b)

func _knows_holder(buyer, holder, r: Dictionary) -> bool:
	if r.about != buyer.id or not r.sensitive or sealed(holder,r.key):
		return false
	if r.inc >= 0 and sim.word.exposed.get(buyer.id,{}).get(holder.id,-1) == r.inc:
		return true
	return accounts.get(buyer.id,{}).get(r.key,[]).any(func(line): return line.speaker == holder.id)

func _catalog(a,b) -> Array:
	var out := []
	var offered := _open(a,b)
	var want := _open(b,a)
	# The other person's information is described only by subject until both agree.
	want = want.filter(func(r): return r.about != b.id and not (r.sensitive and b.tv("loyalty") > 0.7 and b.rel_to(a.id).affection < 0.3))
	if b.rel_to(a.id).grudge >= 0.3:
		want.clear()
	if not want.is_empty():
		var r: Dictionary = want.front()
		var subject: String = sim.by_id[r.about].short_name()
		if a.coins > 0:
			out.append({"kind":"buy","label":"Buy news about %s · 1 coin" % subject,"other":r,"words":"One coin for your news about %s?" % subject})
		out.append({"kind":"owe","label":"Buy news about %s · owe a favor" % subject,"other":r,"words":"Tell me about %s and I’ll owe you a favor." % subject})
	for r in offered:
		var who: String = sim.by_id[r.about].short_name()
		for price in ["coin","favor","swap"]:
			if price == "swap" and want.is_empty():
				continue
			var terms: String = {"coin":"one coin","favor":"a favor later","swap":"your news in return"}[price]
			var deal := {"kind":price,"claim":r,"label":"For %s · %s" % [terms,_description(r)],"words":"I have news about %s. Will you give me %s for it?" % [who,terms]}
			if price == "swap":
				deal.other = want.front()
			out.append(deal)
	for r in evidence(a):
		if sealed(a,r.key):
			if r.about != b.id and _new_to(b,r):
				out.append({"kind":"break","claim":r,"label":"Break paid silence · " + r.text,"words":_say(r)})
			continue
		if r.direct and r.about != b.id and not accounts.get(b.id,{}).get(r.key,[]).any(func(line): return line.speaker == a.id and line.deny):
			out.append({"kind":"deny","claim":r,"label":"Deny what you saw · " + r.text,"words":"I know this didn’t happen. “%s”" % r.text})
		if r.about == b.id and r.sensitive and can_demand(a,b):
			for price in ["coin","favor"]:
				out.append(_demand(r,price))
	if can_demand(a,b):
		out.append(_demand({},"coin"))
	for r in evidence(b):
		if a.coins > 0 and _knows_holder(a,b,r):
			out.append({"kind":"silence","claim":r,"label":"Buy silence · " + r.text,"words":"One coin to keep this between us. %s" % r.text})
	return out

func _demand(r: Dictionary, price: String) -> Dictionary:
	var bluff := r.is_empty()
	var terms := "one coin" if price == "coin" else "a favor"
	var opening := "I know your secret." if bluff else _say(r)
	return {"kind":"demand","claim":r,"price":price,"bluff":bluff,
		"label":("Demand payment without evidence" if bluff else "Threaten exposure · " + _description(r)) + " · " + terms,
		"words":"%s Give me %s or I’ll tell the temple." % [opening,terms]}

func choices(s: Dictionary) -> Array:
	if s.has("incoming_demand"):
		var responses := [["info:refuse","Refuse and keep the evidence"],["info:expose","Refuse and tell a nearby Elder"]]
		if s.incoming_demand.price == "favor":
			responses.push_front(["info:pay","Owe a favor for silence"])
		elif sim.mode.player.coins > 0:
			responses.push_front(["info:pay","Pay one coin for silence"])
		if _elder(sim.mode.player,sim.conversations.partner()) == null:
			responses.pop_back()
		return responses
	if s.has("offer"):
		return [["info:confirm",marker(s.offer) + "Say it"],["info:back","Back"],["info:cancel","Cancel"]]
	var out := []
	for i in s.catalog.size():
		out.append(["info:pick:%d" % i,marker(s.catalog[i]) + s.catalog[i].label])
	out.append(["info:cancel","Back to topics"])
	return out

func choose(c, s: Dictionary, a, b, key: String) -> void:
	if key == "menu":
		s.catalog = _catalog(a,b)
	elif key == "back":
		s.erase("offer")
	elif key == "cancel":
		s.erase("catalog")
		s.erase("offer")
	elif key.begins_with("pick:"):
		s.offer = s.catalog[int(key.get_slice(":",1))]
	elif s.has("incoming_demand"):
		var event: Dictionary = s.incoming_demand
		s.erase("incoming_demand")
		_answer(c,s,b,a,event,key)
	else:
		var d: Dictionary = s.offer
		s.erase("offer")
		s.erase("catalog")
		resolve(c,s,a,b,d)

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
		b.add_affection(a,-0.05)
		b.rel_to(a.id).respect = clampf(b.rel_to(a.id).respect - 0.08,-1.0,1.0)
		b.add_memory("The accounts disagree about “%s”." % r.text,0.75)

func _transfer(c,s: Dictionary,a,b,r: Dictionary,speak := true) -> void:
	if speak:
		c._line(s,a,_say(r))
	if not r.direct:
		s.lines.back().marker = "[HEARSAY] "
	_record(a,b,r)
	var belief: Dictionary
	if r.direct:
		belief = {"key":r.key,"kind":"rumour","about":r.about,"partner":-1,"action":"","level":0,
			"text":r.text,"truth":true,"secret":r.sensitive,"valence":-0.3 if r.sensitive else 0.0,"juicy":0.6,"day":sim.day()}
	else:
		belief = a.mind.beliefs[r.key].duplicate(true)
	belief.source = "heard from " + a.short_name()
	b.mind.beliefs[r.key] = belief
	a.mind.told.get_or_add(r.key,{})[b.id] = true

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

func resolve(c,s: Dictionary,a,b,d: Dictionary) -> void:
	# A saved preview can become stale. Never substitute another item, rumor or price.
	if not sim.conversations.obligations.nearby(a,b) or not _catalog(a,b).has(d):
		c._line(s,b,"We can’t make that deal now.")
		c._end_exchange(s)
		return
	if d.kind == "demand":
		_threat(c,s,a,b,d,false)
		return
	c._line(s,a,d.words)
	s.lines.back().marker = marker(d)
	var book = c.obligations
	var r: Dictionary = d.get("claim",{})
	if d.kind == "deny":
		_record(a,b,r,true)
		var last: Dictionary = accounts[b.id][r.key].back()
		if not last.conflict:
			var k: String = "denial:" + r.key
			b.mind.beliefs[k] = {"key":k,"kind":"rumour","about":r.about,"partner":-1,"action":"","level":0,
				"text":"The account was false. “%s”" % r.text,"truth":false,"secret":false,"valence":0.0,"juicy":0.5,
				"day":sim.day(),"source":"heard from " + a.short_name()}
		c._line(s,b,"That contradicts what I know." if last.conflict else "That’s your account, then.")
	elif d.kind == "break":
		break_seal(a,r.key,s.get("_delivery",{}).get("volume",1))
		_transfer(c,s,a,b,r,false)
	elif d.kind == "silence":
		if b.tv("honesty") > b.tv("greed") or b.rel_to(a.id).grudge >= 0.3:
			c._line(s,b,"No. You can’t buy my silence.")
			sim.word.witness(b,a,"bribery","offer a coin for silence",b)
		else:
			a.coins -= 1
			b.coins += 1
			_seal(b,a,r)
			c._line(s,b,"I’ll keep quiet about that.")
	elif b.rel_to(a.id).grudge >= 0.3 or (d.kind == "coin" and b.coins < 1) or (d.kind == "favor" and book.owed(b,a) > 0):
		c._line(s,b,"No deal.")
	else:
		c._line(s,b,"Agreed.")
		for pair in [[a,b],[b,a]]:
			var rel = pair[0].rel_to(pair[1].id)
			rel.respect = clampf(rel.respect + 0.02,-1.0,1.0)
		match d.kind:
			"coin":
				b.coins -= 1
				a.coins += 1
			"buy":
				a.coins -= 1
				b.coins += 1
			"owe": book.credit(a,b)
			"favor": book.credit(b,a)
		if not r.is_empty():
			_transfer(c,s,a,b,r)
		if d.has("other"):
			_transfer(c,s,b,a,d.other)
	c._end_exchange(s)

func _elder(victim, speaker):
	for elder in sim.word.authorities():
		if elder != speaker and elder != victim and sim.conversations.obligations.nearby(victim,elder):
			return elder
	return null

func _threat(c,s: Dictionary,a,b,d: Dictionary,interactive: bool) -> void:
	attempts.get_or_add(a.id,{})[b.id] = sim.total_minutes
	c._line(s,a,d.words)
	if a == sim.mode.player and not sim.mode.watch:
		s.lines.back().marker = marker(d)
	if not d.bluff:
		_record(a,b,d.claim)
	var event := {"speaker":a.id,"target":b.id,"at":sim.total_minutes,"words":s.lines.back().text,
		"claim":d.claim,"price":d.price,"bluff":d.bluff,"result":"pending"}
	demands.append(event)
	b.mind.feel("fear",0.3)
	b.add_affection(a,-0.18)
	b.add_grudge(a,0.25,"demanded payment for silence")
	# The victim witnessed the demand, regardless of the truth of its premise.
	sim.word.witness(b,a,"blackmail","demand payment for silence",b)
	if interactive:
		s.incoming_demand = event
		return
	var resolve_score: float = b.tv("courage") + b.tv("pride") * 0.4
	var pays: bool = resolve_score < (0.3 if d.bluff else 0.95 if d.claim.direct else 0.65)
	_answer(c,s,a,b,event,"pay" if pays else "refuse")

func _answer(c,s: Dictionary,a,b,event: Dictionary,choice: String) -> void:
	if event.result != "pending":
		return
	if choice == "pay" and (event.price == "favor" or b.coins > 0):
		if event.price == "coin":
			b.coins -= 1
			a.coins += 1
			c._line(s,b,"Take the coin. Keep quiet.")
		else:
			c.obligations.credit(b,a)
			c._line(s,b,"I’ll owe you a favor. Keep quiet.")
		if not event.bluff:
			_seal(a,b,event.claim)
		event.result = "paid"
	else:
		event.result = "refused"
		c._line(s,b,"No. I won’t pay you.")
		if choice == "expose":
			var elder = _elder(b,a)
			if elder != null:
				for id in sim.word.reports_about(b,a):
					var inc = sim.word.incident_by_id(id)
					if inc.offence == "blackmail" and inc.victim == b.id:
						sim.word.reports[b.id].erase(id)
						sim.word.stats.delivered += 1
						sim.word._open_case(inc,b,elder)
						event.result = "reported"
						c._line(s,b,"Elder, I was just threatened for payment.")
						break
	c._end_exchange(s)

func npc_demand(a,b) -> bool:
	var c = sim.conversations
	if b == null or a.fight != null or b.fight != null or not c.obligations.nearby(a,b) or c._distance(a,b) > 2 or not can_demand(a,b):
		return false
	var incoming: bool = b == sim.mode.player and not sim.mode.watch
	if incoming and (not c.active.is_empty() or not c.available(b) or not sim.mode.can_open_conversation(false)):
		return false
	for r in evidence(a):
		if r.about != b.id or not r.sensitive or sealed(a,r.key):
			continue
		var s: Dictionary = c._session(a,b)
		_threat(c,s,a,b,_demand(r,"coin"),incoming)
		if incoming:
			c.active = s
			sim.mode.show_conversation()
		else:
			a.say(s.lines.front().text)
			b.say(s.lines.back().text)
		return true
	return false

func npc_trade(c,s: Dictionary,a,b) -> bool:
	if a.tv("greed") < 0.7 or b.tv("curiosity") < 0.6 or a.mind.beliefs.is_empty() or b.rel_to(a.id).grudge >= 0.3:
		return false
	var items := _open(a,b)
	if items.is_empty():
		return false
	var catalog := _catalog(a,b)
	for price in ["swap","coin" if b.coins > 0 else "favor"]:
		for d in catalog:
			if d.kind == price:
				resolve(c,s,a,b,d)
				var replies: Array = s.lines.filter(func(line): return line.speaker == b.id)
				if not replies.is_empty():
					b.say(replies.back().text)
				return true
	return false

# The potential buyer can question the source without learning the story.
const OFFER_REPLIES := {
	"source":["Ask how they know","Did you see it yourself, or did someone tell you?"],
	"coin":["Buy the account for one coin","One coin. Tell me what you know."],
	"favor":["Offer a favor instead","I’ll owe you a favor if you tell me."],
	"decline":["Decline the deal","I’d rather stay out of it."]}
func propose(c,s: Dictionary,a,b) -> bool:
	if a.tv("greed") < 0.7 or a.rel_to(b.id).grudge >= 0.3:
		return false
	var items := _open(a,b)
	if items.is_empty():
		return false
	var r: Dictionary = items.front()
	s.news_offer = {"key":r.key,"asked":false}
	c._line(s,a,"I have news about %s. Is it worth a coin to you?" % sim.by_id[r.about].short_name())
	return true

func offer_choices(s: Dictionary) -> Array:
	var out := []
	for key in OFFER_REPLIES:
		if key == "source" and s.news_offer.asked or key == "coin" and sim.mode.player.coins < 1:
			continue
		if key == "favor" and (s.news_offer.get("no_credit",false) or sim.conversations.obligations.owed(sim.mode.player,sim.conversations.partner()) > 0):
			continue
		out.append(["trade:" + key,OFFER_REPLIES[key][0]])
	return out

func answer_offer(c,s: Dictionary,key: String) -> bool:
	var p = sim.mode.player
	var seller = c.partner()
	var valid := _open(seller,p).filter(func(r): return r.key == s.news_offer.key)
	c._line(s,p,OFFER_REPLIES[key][1])
	if key == "decline" or valid.is_empty():
		c._line(s,seller,"Then let’s leave it there.")
	elif key == "source":
		s.news_offer.asked = true
		c._line(s,seller,"I saw it myself." if valid.front().direct else "Someone told me. I didn’t see it myself.")
		return true
	elif key == "favor" and seller.rel_to(p.id).affection < 0.1:
		c._line(s,seller,"I don’t know you well enough for that. Coin only.")
		s.news_offer.no_credit = true
		return true
	else:
		if key == "coin":
			p.coins -= 1
			seller.coins += 1
		else:
			c.obligations.credit(p,seller)
		_transfer(c,s,seller,p,valid.front())
		seller.add_affection(p,0.01)
	s.erase("news_offer")
	c._end_exchange(s)
	return true
