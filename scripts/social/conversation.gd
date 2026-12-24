extends RefCounted
## Talk To. One system for the player and everybody else (docs/talk-to.md).
##
## A session is a list of lines two people (and anyone who joins) have said. Each line is its
## meaning first (scripts/talk/pieces.gd), and the words are written from that. say() is the only
## way anything is ever said. One line takes one temple minute, so the answer comes a minute later
## and other people have time to walk over.

const Why = preload("res://scripts/why/why.gd")
const ConversationThreads = preload("res://scripts/social/conversation_threads.gd")
const Data = preload("res://scripts/talk/talk_data.gd")
const MindData = preload("res://scripts/mind/mind_data.gd")
const COOLDOWN := 45.0
const INVITATION_COOLDOWN := 75.0
const CLOSERS := ["inform", "deny", "confess", "forgive", "comfort", "accuse", "blame", "justify", "reject", "declare", "advice", "praise", "thank", "greet",
	"goodbye", "tease", "mock", "insult", "gesture", "share", "flirt", "story", "boast", "defend", "offer", "swear", "promise", "apologize", "threaten", "challenge", "request", "bet"]
const MEET_CHANCE := 0.05       # per minute that two idle people side by side start talking
const PASSING_CHANCE := 0.02
const TALKS_A_DAY := 7          # nobody starts more than this many in a day
## Things people can do and talk at the same time.
const BUSY_HANDS := ["eat", "rest", "tend_brazier", "repair", "clear_rubble", "brew", "sweep", "dust", "eat_ration", "chop", "garden", "wash", "change_robe"]
const ON_DUTY := ["attend:", "cook:", "elders:", "law_", "word_", "social_meeting", "promise", "plot"]
const FREE := ["", "look", "sit", "read", "wander", "train"]

var sim
var rng := RandomNumberGenerator.new()   # talk rolls its own dice, so chatting never shifts the rest of the Season
var facts
var small                      # thoughts and questions about anything, and their words
var news                       # what really happened, and who saw it
var afterwards                 # what people go and do because of talk
var opinions                   # what people think, who told them, and how talk changes it
var play                       # made-up riddles and stories
var words
var pieces
var deeds
var hearing
var answers
var openers
var errands
var ventures
var outcome
var history
var restitution
var encounters
var information
var obligations
var threads: ConversationThreads
var active: Dictionary = {}     # the conversation the player is in
var talks: Array = []           # conversations between everybody else
var cooldowns := {}
var next_invitation_at := 0.0
var speaking := -1
var started_today := {}         # id -> talks they started today
var _today := -1
var serial := 0


func _init(temple) -> void:
	sim = temple
	rng.seed = int(sim.season_seed) * 97 + 13
	history = preload("res://scripts/social/shared_history.gd").new(sim)
	restitution = preload("res://scripts/social/restitution.gd").new(sim)
	encounters = preload("res://scripts/social/encounters.gd").new(sim)
	information = preload("res://scripts/social/information.gd").new(sim)
	obligations = preload("res://scripts/social/obligations.gd").new(sim)
	threads = ConversationThreads.new(sim)
	facts = preload("res://scripts/talk/facts.gd").new(sim)
	words = preload("res://scripts/talk/words.gd").new(sim)
	pieces = preload("res://scripts/talk/pieces.gd").new(sim, facts, words)
	play = preload("res://scripts/talk/play.gd").new(sim)
	afterwards = preload("res://scripts/talk/afterwards.gd").new(sim)
	news = preload("res://scripts/talk/news.gd").new(sim)
	small = preload("res://scripts/talk/small_talk.gd").new(sim)
	opinions = preload("res://scripts/talk/opinions.gd").new(sim)
	deeds = preload("res://scripts/talk/deeds.gd").new(sim)
	hearing = preload("res://scripts/talk/hearing.gd").new(sim)
	answers = preload("res://scripts/talk/answers.gd").new(sim)
	openers = preload("res://scripts/talk/openers.gd").new(sim)
	errands = preload("res://scripts/talk/errands.gd").new(sim)
	ventures = preload("res://scripts/talk/ventures.gd").new(sim)
	outcome = preload("res://scripts/talk/outcome.gd").new(sim)


func _pair(a, b) -> Vector2i:
	return Vector2i(mini(a.id, b.id), maxi(a.id, b.id))


func _distance(a, b) -> int:
	var delta: Vector2i = a.tile - b.tile
	return absi(delta.x) + absi(delta.y)


func available(d, current := false) -> bool:
	return is_instance_valid(d) and not d.dead and not d.gone and not d.asleep and not d.is_down() \
		and d.fight == null and d.rescuer == null and d.rescue_patient == null \
		and (d.activity in FREE or (current and d.activity in ["conversation", "report", "chat"]))


func can_approach(a, b) -> bool:
	if sim.social_threads_enabled and is_instance_valid(b) and b.activity == "train" and not threads.next_meeting(b).is_empty() and (sim.mode.watch or a != sim.mode.player):
		return false
	return is_instance_valid(a) and a != b and not a.dead and not a.gone and _open_to(a, b) \
		and (sim.mode.watch or b != sim.mode.player or sim.total_minutes >= next_invitation_at) \
		and float(cooldowns.get(_pair(a, b), -1.0)) <= sim.total_minutes


## The player may cut in on two people chatting. Everyone else waits.
func _open_to(a, b) -> bool:
	if not sim.mode.watch and a == sim.mode.player and active.is_empty() and talking(b.id):
		return available(b, true)
	return available(b) and not talking(b.id)


func _cut_in(b) -> void:
	for s in talks.duplicate():
		if b.id in [s.opener, s.other]:
			talks.erase(s)
			_part(s)
			_release(sim.by_id.get(s.opener))
			_release(sim.by_id.get(s.other))


func _session(a, b) -> Dictionary:
	serial += 1
	return {"id": serial, "opener": a.id, "other": b.id, "log": [], "closed": {}, "pending": [], "met": false, "started": sim.total_minutes}


func talking(id: int) -> bool:
	return (not active.is_empty() and id in [active.opener, active.other]) or talks.any(func(s): return id in [s.opener, s.other])


func lies_by(id: int, to := -1) -> int:
	var row: Dictionary = hearing.lies.get(id, {})
	if to >= 0:
		return int(row.get(to, 0))
	var n := 0
	for k in row:
		n += int(row[k])
	return n


# ---------------------------------------------------------------- opening

func _played(a, b) -> bool:
	return not sim.mode.watch and (a == sim.mode.player or b == sim.mode.player)


## a stops b to talk. Computer characters say their first line at once. The player builds theirs.
func begin(a, b) -> bool:
	if active.is_empty() and not sim.mode.watch and a == sim.mode.player and encounters.open(b, false):
		return true
	if not available(a) or not can_approach(a, b) or _distance(a, b) > 2:
		return false
	if sim.live_confrontations and not sim.map.in_view(a.tile, b.tile):
		return false
	if _played(a, b) and (not active.is_empty() or not sim.mode.can_open_conversation(a == sim.mode.player)):
		return false
	if _played(a, b):
		_cut_in(b)
	var s := _session(a, b)
	if _played(a, b) and a == sim.mode.player:
		active = s
		# Someone with news for you does not wait to be asked.
		if openers.urgent(b, a):
			var first: Dictionary = openers.line_for(b, a, s)
			if not first.is_empty():
				say(b, a, first, s)
		_hold(s)   # or they pick something else to do before their first answer
		sim.mode.show_conversation()
		return true
	var line: Dictionary = openers.line_for(a, b, s)
	return not line.is_empty() and _launch(s, a, b, line)


## a opens with a line decided elsewhere (a demand, a favour, a dinner remark).
func open_with(a, b, line: Dictionary) -> bool:
	if talking(a.id) or talking(b.id):
		return false
	if _played(a, b) and (not available(b, true) or not sim.mode.can_open_conversation(false)):
		return false
	return _launch(_session(a, b), a, b, line)


func _launch(s: Dictionary, a, b, line: Dictionary) -> bool:
	cooldowns[_pair(a, b)] = sim.total_minutes + COOLDOWN
	if _played(a, b):
		next_invitation_at = sim.total_minutes + INVITATION_COOLDOWN
		active = s
	else:
		if b.approach_target != null or _expected(b) or _in_the_way(a.tile) or _in_the_way(b.tile):
			s.passing = true   # on their way to somebody, or in a doorway: a few words, without stopping
		talks.append(s)
	say(a, b, line, s)
	if _played(a, b):
		_hold(s)
		sim.mode.show_conversation()
	return true


## An NPC has arrived at the person they set out to speak to.
func approach(a, b) -> Array:
	if not begin(a, b):
		a._block("chat")
		return []
	return [{"act": "conversation", "mins": 1.0 if _in_the_way(a.tile) else 3.0, "text": "Talking with %s" % b.short_name(), "face_who": b}]


## Someone walked up to the player to ask a favour (scripts/player/favours.gd).
func begin_favour(a, player, f: Dictionary) -> bool:
	if not active.is_empty() or sim.mode.watch or not available(a) or _distance(a, player) > 2 or talking(a.id):
		return false
	if player.asleep or player.is_down() or player.fight != null or player.rescuer != null \
			or player.activity in ["pray", "eat", "listen", "exam", "hearing", "sleep", "witness", "kneel"]:
		return false   # wait until they are free
	if sim.live_confrontations and not sim.map.in_view(a.tile, player.tile):
		return false
	if player.activity != "":
		player._abort()
	sim.mode._walk_path.clear()
	sim.mode._pending = {}
	var s := _session(a, player)
	s.favour = f
	cooldowns[_pair(a, player)] = sim.total_minutes + COOLDOWN
	active = s
	var ask := {"i": "request", "act": {"a": "favour", "f": f}}
	if f.get("call_debt", false):
		ask.reason = "owe"
	say(a, player, openers.one(ask), s)
	sim.mode.show_conversation()
	return true


## Two people sit down to a dinner they agreed on, and one of them speaks.
func at_table(a, b, plan: Dictionary) -> void:
	if talking(a.id) or talking(b.id):
		return
	if _played(a, b) and (a == sim.mode.player or not sim.mode.can_open_conversation(false)):
		return
	var line: Dictionary = openers.table(a, b, plan)
	var s := _session(a, b)
	s.passing = true
	if pieces.problem(line, a, b, func(re): return target_of(s, re)) != "":
		return
	_launch(s, a, b, line)


# ---------------------------------------------------------------- the record of what was said

func target_of(s: Dictionary, re) -> Dictionary:
	if not (re is Dictionary) or not re.has("n") or int(re.n) < 0 or int(re.n) >= s.log.size():
		return {}
	var rec: Dictionary = s.log[int(re.n)]
	var k := int(re.get("k", 0))
	if rec.get("terms", {}).has(k):
		return rec.terms[k]
	return rec.line.ideas[k] if k < rec.line.ideas.size() else {}


## The solution of the riddle that something was an answer to, or "".
func facts_answer(s: Dictionary, t: Dictionary) -> String:
	var asked: Dictionary = target_of(s, t.re) if t.has("re") else {}
	if asked.get("i", "") == "riddle":
		return play.answer_word(asked.riddle)
	# A guess made after a hint answers the hint.
	var riddle = play.asked_by(s, owner_of(s, t.re)) if asked.get("claim", {}).get("p", "") == "clue" else null
	return play.answer_word(riddle) if riddle != null else ""


func owner_of(s: Dictionary, re) -> int:
	return int(s.log[int(re.n)].speaker) if re is Dictionary and re.has("n") and int(re.n) < s.log.size() else -1


static func _key(re: Dictionary) -> String:
	return "%d:%d" % [int(re.n), int(re.get("k", 0))]


## What others have said to this person that is still hanging, newest first.
func hanging(p, s: Dictionary) -> Array:
	var out := []
	for i in range(s.log.size() - 1, -1, -1):
		var rec: Dictionary = s.log[i]
		if rec.speaker == p.id or not (rec.to == p.id or rec.line.all):
			continue
		for k in rec.line.ideas.size():
			var re := {"n": i, "k": k}
			var d := target_of(s, re)
			var kind: String = "offer" if d.has("condition") or rec.get("terms", {}).has(k) else Data.intent(d.i).hang
			if s.closed.has(_key(re)) or (kind in ["feeling", "none"] and i < s.log.size() - 2):
				continue
			out.append({"re": re, "idea": d, "hang": kind, "who": rec.speaker, "words": rec.parts[k] if rec.has("parts") else rec.text})
	return out


## What in a line is not straight, as the speaker knows it: one row for each idea, each a list of
## [tag, why]. Only the speaker ever sees this.
func idea_marks(line: Dictionary, sp, li) -> Array:
	return line.ideas.map(func(d): return _marks_of(d, sp, li))


func _marks_of(d: Dictionary, sp, li) -> Array:
	var mean: bool = d.get("mean", true)
	for part in ["claim", "mydeed", "mine", "danger"]:
		if d.has(part) and d[part].has("p") and not d.i in ["check", "interrogate"]:
			var c: Dictionary = d[part]
			if d.i == "deny":
				c = c.duplicate()
				c["not"] = not c.get("not", false)
				c.erase("src")
			if facts.is_lie(sp, c, mean):
				return [["LIE", _why_lie(sp, c)]]
	if d.has("heard") and d.i == "chat" and not opinions.told_me(sp, int(d.heard), d.subject, d.think) \
			or d.has("heard") and d.i == "would" and not opinions.vowed(sp, int(d.heard), d):
		return [["LIE", "%s never told you this." % sim.by_id[int(d.heard)].short_name()]]
	if d.i == "chat" and not d.has("heard") and d.think.get("k", "") == "there" and news.was(sp, d.subject, d.think.v) == d.think.get("not", false):
		return [["LIE", "That is not where you were."]]
	if d.i == "chat" and not d.has("heard") and d.think.get("k", "") in news.FACTS:
		if news.fact(sp, d.subject, d.think) < 0:
			return [["LIE", "That is not what happened, as far as you know."]]
		if d.think.k == "tell" and not d.think.get("not", false) and news.fact(sp, d.subject, d.think) == 0:
			return [["LIE", "You did not see it yourself."]]
	if d.has("behalf") and not errands.jobs.any(func(j): return j.by == sp.id and j.asker == int(d.behalf) and j.who == li.id and j.msg.i == d.i):
		return [["LIE", "%s did not ask you to say this." % sim.by_id[int(d.behalf)].short_name()]]
	var proof: String = d.get("proof", {}).get("k", "")
	if proof == "saw" and d.has("claim") and not facts._saw(sp, d.claim):
		return [["LIE", "You did not see it yourself."]]
	if proof == "item" and not facts.holds(sp, d.proof.name):
		return [["LIE", "You do not have the %s." % d.proof.name]]
	if d.i == "threaten" and (not mean or (d.harm.h == "claim" and facts.knows(sp, d.harm.claim) < 0.6)):
		return [["BLUFF", "You do not mean to do it." if not mean else "You have nothing to tell."]]
	if d.i == "praise" and (not mean or (d["for"].f == "claim" and facts.knows(sp, d["for"].claim) < 0.6)):
		return [["FLATTERY", "You do not mean it." if not mean else "You do not know that they did this."]]
	if not mean:
		return [["EMPTY PROMISE", "You do not plan to do it."] if d.i in ["promise", "swear", "accept", "offer", "bargain", "invite"] else ["NOT MEANT", "You chose not to mean it."]]
	if d.i == "story" and play.is_tall(d):
		return [["TALL TALE", "Made up for fun. Nobody will call you a liar for it."]]
	return []


func _why_lie(sp, c: Dictionary) -> String:
	if c.who == sp.id:
		return "You chose not to mean it." if c.p in facts.INNER else "You know this is not so."
	match str(c.get("src", "")).get_slice(":", 0):
		"saw": return "You did not see this with your own eyes."
		"told": return "They never told you this."
		"think", "think_lie": return "You know better."
	return "You know this is not so." if facts.knows(sp, c) <= -0.6 else "You do not know this. You made it up."


func marks(line: Dictionary, sp, li) -> Array:
	var out := []
	for row in idea_marks(line, sp, li):
		for m in row:
			if not m[0] in out:
				out.append(m[0])
	return out


# ---------------------------------------------------------------- saying something

## The event the last line was about, or "".
func _going(s: Dictionary) -> String:
	if s.get("log", []).is_empty() or s.log[-1].line.ideas.is_empty():
		return ""
	var subj = small.subject_of(s.log[-1].line.ideas[-1])
	return small.key(subj) if small.is_event(subj) else ""


## Everything anyone says goes through here.
func say(sp, li, line: Dictionary, s: Dictionary) -> Dictionary:
	speaking = sp.id
	var player: bool = not sim.mode.watch and sp == sim.mode.player
	var going := _going(s)
	if going != "":
		words.line(line, sp, li)
	var whole: Array = words.parts   # with every name in it, for the log
	var rec := {"n": s.log.size(), "speaker": sp.id, "to": li.id, "line": line, "at": sim.total_minutes, "text": words.line(line, sp, li, going), "parts": words.parts}
	if going != "":
		rec.whole = whole
	words.spoken()
	if not player:
		rec.text = words.voiced(sp, rec.text, rec.n)
	else:
		rec.marks = marks(line, sp, li)
		rec.segs = words.segs
		rec.idea_marks = idea_marks(line, sp, li)
		cooldowns[_pair(sp, li)] = sim.total_minutes + COOLDOWN
	s.log.append(rec)
	s.said_at = sim.total_minutes
	sp.say(rec.text)
	_met(s, sp, li)
	var near: Array = sim.cast.filter(func(o): return o != li and hearing.can_hear(o, sp, int(line.volume)))
	var was: Dictionary = outcome.before(s, sp, li, near)
	rec.heard = {li.id: hearing.receive(sp, li, rec, s, near)}
	for id in s.get("joined", []):
		var o = sim.by_id.get(id)
		if line.all and o != null and o != sp and o != li and hearing.can_hear(o, sp, int(line.volume)):
			rec.heard[id] = hearing.receive(sp, o, rec, s, near)
	ventures.said(sp, li, line)
	opinions.overheard(sp, li, rec.text)
	for k in line.ideas.size():
		var d: Dictionary = line.ideas[k]
		if d.has("behalf"):
			errands.heard(sp, li, d, rec)
		if d.has("re"):
			_settle(sp, li, d, k, rec, s)
		for part in ["claim", "mydeed"]:
			if d.has(part) and d[part].get("p", "stock") != "stock" and not d.i in ["check", "interrogate"]:
				var c: Dictionary = d[part].duplicate()
				if d.i == "deny":
					c["not"] = not c.get("not", false)
				s.get_or_add("said", {}).get_or_add(sp.id, []).append(c)
		_recall(sp, li, d, s)
	_skips(sp, li, line, s)
	rec.interest = hearing.bystanders(sp, li, rec, s)
	outcome.after(s, rec, was)
	if not s.get("over", false):
		if line.ideas.any(func(d): return d.i == "walk_away"):
			s.over = true
		elif line.ideas.any(func(d): return d.i == "goodbye"):
			s.over = s.get("leaving", false)
			s.leaving = true
	if player and line.ideas.any(func(d): return d.i == "walk_away"):
		return rec
	s.pending = [] if s.get("over", false) or sim.word._is_player(li) and not sim.mode.watch else [li.id]
	return rec


func _met(s: Dictionary, a, b) -> void:
	deeds.note(a, "talk", b.id)
	if s.met:
		return
	s.met = true
	if _played(a, b):
		sim.mode.knowledge.on_chat(b if a == sim.mode.player else a)
		sim.log_event("%s and %s stop to talk." % [sim.link(sim.by_id[s.opener]), sim.link(sim.by_id[s.other])], true)


## An answer lands on the thing it answers: this is where a yes or a no becomes real.
func _settle(sp, li, d: Dictionary, k: int, rec: Dictionary, s: Dictionary) -> void:
	var t := target_of(s, d.re)
	if t.is_empty() or s.closed.has(_key(d.re)):
		return
	var owner = sim.by_id.get(owner_of(s, d.re))
	if owner == null or owner == sp:
		return
	var whom = sim.by_id.get(int(t.get("behalf", owner.id)))
	match d.i:
		"accept":
			if d.has("condition"):
				rec.get_or_add("terms", {})[k] = _terms(t, d.condition)
				s.closed[_key(d.re)] = true
				return
			if t.i in ["request", "plead", "threaten", "order"] and t.act.a == "carry":
				_reasons(t, owner, s)
			rec.done = hearing.accepted(sp, whom, t, d, s)
			_follow_up(sp, owner, t, d, s)
			if t.has("behalf"):
				errands.answered(sp, owner, d.get("mean", true))
		"refuse", "reject":
			hearing.refused(sp, whom, t, d, s)
			var no: Dictionary = s.get_or_add("no", {})
			no[sp.id] = int(no.get(sp.id, 0)) + 1
			if t.has("behalf"):
				errands.answered(sp, owner, false)
		"forgive":
			hearing.forgiven(sp, whom, t)
		"declare":
			if t.i == "declare" and d.get("mean", true):
				hearing.hearts(whom, sp)
		"bargain":
			s.closed[_key(d.re)] = true   # new terms replace the old ones
			return
	if d.i in CLOSERS or d.i in ["accept", "refuse"]:
		s.closed[_key(d.re)] = true
	if d.i in ["request", "bargain", "plead", "ask"]:
		var rounds: Dictionary = s.get_or_add("rounds", {})
		rounds[sp.id] = int(rounds.get(sp.id, 0)) + 1


## "Yes, but only if..." turns the thing said yes to into a bargain the other side can take or leave.
func _terms(t: Dictionary, condition: Dictionary) -> Dictionary:
	var mine: Dictionary = t.get("act", t["get"] if t.has("get") else t.get("outing", {"a": "none"}))
	var out := {"i": "bargain", "give": mine, "get": condition}
	if t.has("give") and t.give.a != condition.a:
		out.also = t.give
	if t.has("behalf"):
		out.behalf = t.behalf
	return out


## Why a message should be carried, as far as the messenger was told.
func _reasons(t: Dictionary, asker, s: Dictionary) -> void:
	t.act.hush = t.get("secret", false)
	for rec in s.log:
		if rec.speaker != asker.id:
			continue
		for d in rec.line.ideas:
			if d == t:
				if t.has("reason"):
					t.act.why = {"i": "justify", "reason": t.reason}
			elif (d.i == "inform" and d.claim.get("who", -1) == asker.id and not d.claim.p in ["stock", "answer", "clue"]) or d.i == "share" or (d.i == "justify" and d.reason != "private"):
				t.act.why = d.duplicate(true)
				t.act.hush = t.act.hush or d.get("secret", false)


## Some answers have to be followed by the thing itself: the news that was paid for, the oath.
func _follow_up(sp, owner, t: Dictionary, d: Dictionary, s: Dictionary) -> void:
	var queue: Dictionary = s.get_or_add("queue", {})
	var act: Dictionary = t.get("act", t["get"] if t.has("get") else {})
	if act.get("a", "") == "tell" and not sim.word._is_player(sp) and d.get("mean", true):
		_queue_news(queue, sp, owner, int(act.who))
	if t.get("give", {}).get("a", "") == "tell" and not sim.word._is_player(owner):
		_queue_news(queue, owner, sp, int(t.give.who))
	if act.get("a", "") == "swear" and not sim.word._is_player(sp):
		var vow := {}
		for rec in s.log:
			for i in rec.line.ideas:
				if rec.speaker == sp.id and i.i == "promise":
					vow = i.give
		if not vow.is_empty() and deeds.can(sp, owner, vow):
			queue.get_or_add(sp.id, []).append({"i": "swear", "give": vow.duplicate(true), "swear_on": "heaven"})


func _queue_news(queue: Dictionary, teller, listener, who: int) -> void:
	var c: Dictionary = deeds.news_for(teller, listener, who)
	if not c.is_empty():
		queue.get_or_add(teller.id, []).append({"i": "inform", "claim": c})


## Asking after someone is remembered, so either of them can pick it up again another day.
func _recall(sp, li, d: Dictionary, s: Dictionary) -> void:
	if d.has("about") and d.about.get("k", "") == "escort":
		threads.road_told(sp, li)
	if d.has("re") and d.i in ["inform", "share"]:
		var t := target_of(s, d.re)
		if t.get("i", "") == "ask" and t.topic.get("on", "") == "person" and int(t.topic.get("who", -1)) == sp.id:
			threads.note_answer(li, sp, threads.ASKED_AS.get(str(t.topic.ask), ""))
			threads.note_escort(li, sp)


## Talking past an accusation is noticed.
func _skips(sp, li, line: Dictionary, s: Dictionary) -> void:
	if s.log.size() < 2:
		return
	var before: Dictionary = s.log[s.log.size() - 2]
	if before.speaker != li.id:
		return
	for k in before.line.ideas.size():
		var t: Dictionary = before.line.ideas[k]
		if t.i in ["accuse", "interrogate", "blame"] and not s.closed.has("%d:%d" % [before.n, k]) \
				and not line.ideas.any(func(d): return d.has("re") and int(d.re.n) == before.n and int(d.re.get("k", 0)) == k):
			hearing.skipped(sp, li, t)


# ---------------------------------------------------------------- the player's side

func partner():
	if active.is_empty():
		return null
	var id: int = active.get("facing", active.other if active.opener == sim.mode.player.id else active.opener)
	return sim.by_id.get(id)


func problem(line: Dictionary, li = null) -> String:
	return pieces.problem(line, sim.mode.player, li if li != null else partner(), func(re): return target_of(active, re))


## The words a line would have, with everything that counts as a lie marked.
func preview(line: Dictionary, li = null) -> String:
	li = li if li != null else partner()
	if problem(line, li) != "":
		return ""
	var tags := marks(line, sim.mode.player, li)
	return ("[%s] " % ", ".join(PackedStringArray(tags)) if not tags.is_empty() else "") + "“" + words.line(line, sim.mode.player, li, _going(active)) + "”"


## People in this conversation the player could turn to.
func present() -> Array:
	var out := []
	for id in [active.other, active.opener] + active.get("joined", []):
		var d = sim.by_id.get(id)
		if d != null and d != sim.mode.player and not d in out and available(d, true) and hearing.can_hear(d, sim.mode.player, 1):
			out.append(d)
	return out


## The player says a finished line. Returns false if it no longer makes sense.
func speak(line: Dictionary) -> bool:
	if active.is_empty() or not active.pending.is_empty() or active.get("over", false) or not is_current():
		return false
	if line.has("to"):
		if int(line.to) != partner().id and int(line.to) in active.get("joined", []) + [active.opener, active.other]:
			active.facing = int(line.to)
	if problem(line) != "":
		return false
	line.tone = clampi(int(line.get("tone", 0)), 0, 2)
	line.volume = clampi(int(line.get("volume", 1)), 0, 2)
	line.all = bool(line.get("all", false))
	say(sim.mode.player, partner(), line, active)
	if is_discipline():
		active.pending = []
		sim.word.resolve_confrontation(active.discipline_case, _plea(line))
	return true


func _plea(line: Dictionary) -> String:
	for d in line.ideas:
		if d.i in ["confess", "apologize", "accept"]:
			return "confess"
		if d.i == "deny":
			return "deny"
	return "listen"


## Shortcuts for whatever is hanging. Each one is a finished idea the drop-downs could build.
func quick_replies() -> Array:
	var out := []
	var p = sim.mode.player
	var li = partner()
	if active.is_empty() or li == null or active.get("over", false):
		return out
	for h in hanging(p, active).slice(0, 2):
		var ids: Array = ["take", "decline"] if h.hang == "offer" and target_of(active, h.re).i == "bargain" and h.idea.i != "bargain" else answers.options(p, li, h.idea, active)
		for id in ids:
			if out.any(func(r): return r.id == id and r.re == h.re):
				continue
			var d: Dictionary = answers.build(id, p, li, h.idea, h.re, active, true)
			if d.is_empty() or pieces.idea_problem(d, p, li, h.idea) != "":
				continue
			out.append({"id": id, "label": answers.label(id, d, p, li), "idea": d, "tone": int(Data.reply(id).get("tone", 0)), "re": h.re, "words": h.words})
	if out.is_empty():
		for d in opinions.starters(p, li):
			if pieces.idea_problem(d, p, li, {}) == "":
				out.append({"id": "start", "label": answers.label("start", d, p, li), "idea": d, "tone": 0, "re": null, "words": ""})
	return out


func finish() -> void:
	if active.is_empty():
		return
	var other = partner()
	if active.has("encounter") and other != null:
		encounters.pending.erase(other.id)
	var p = sim.mode.player
	var was: Dictionary = outcome.before(active, p, other, []) if other != null else {}
	if other != null and not active.log.is_empty() and not active.get("over", false) and not sim.mode.watch:
		for h in hanging(p, active):
			if h.idea.i in ["accuse", "interrogate", "blame"]:
				hearing.skipped(p, other, h.idea)
			elif h.hang in ["request", "offer"]:
				if h.idea.get("act", {}).get("a", "") == "favour":
					sim.mode.favours._decline(h.idea.act.f)
				other.add_affection(p, -0.01, "asked me a favour and was turned down")
	_part(active, was)
	for id in [active.opener, active.other] + active.get("joined", []):
		_release(sim.by_id.get(id))
	active = {}


## A talk is more than its lines. One that both enjoyed brings people closer than any single remark,
## and one where nothing they said pleased the other leaves a taste as well.
func _part(s: Dictionary, was := {}) -> void:
	var a = sim.by_id.get(s.opener)
	var b = sim.by_id.get(s.other)
	var how: int = opinions.how_it_went(s)
	if was.is_empty() and how != 0:
		was = outcome.before(s, a, b, [])
	opinions.talk_over(a, b, s, how)
	outcome.close(s, was, {1: "a good talk", -1: "a talk that went nowhere good"}.get(how, ""))


func _release(d) -> void:
	if d != null and d.activity == "conversation" and not d.dead and not d.gone:
		d._abort()
		d.goal_key = ""
		d.hold_until = 0.0
		d.think_timer = 0.0


func is_current() -> bool:
	if is_discipline():
		return active.get("discipline_answered", false) or sim.word.confrontations.has(active.discipline_case)
	var other = partner()
	if active.has("passing"):
		return other != null and not other.dead and other.fight == null and sim.mode.player.fight == null and _distance(sim.mode.player, other) <= 4
	return available(sim.mode.player, true) and available(other, true) and _distance(sim.mode.player, other) <= 3


# ---------------------------------------------------------------- an Elder brings a charge

func discipline_session(a, accused, inc: Dictionary) -> Dictionary:
	var s := _session(a, accused)
	var c: Dictionary = openers._incident_claim(inc, a.id in inc.witnesses)
	if not Data.row("bad", inc.offence).has("offence"):
		c = {"p": "fact", "who": accused.id, "key": c.key, "val": -0.5, "text": "{who} {is} accused of %s" % sim.word.name_of(inc.offence)}
	var line: Dictionary = openers.one({"i": "accuse", "claim": c})
	var rec := {"n": 0, "speaker": a.id, "to": accused.id, "line": line, "at": sim.total_minutes, "text": words.line(line, a, accused), "parts": words.parts, "heard": {}}
	words.spoken()
	var ctx := {"about_me": true}
	ctx["guilty" if facts.knows(accused, c) > 0.0 else "innocent"] = true
	rec.heard[accused.id] = [ctx]
	s.log.append(rec)
	return s


func discipline_ruling(s: Dictionary, a, accused, answer: String, verdict: String) -> void:
	var end := "I believe you. Go, and be seen doing something useful." if verdict == "" else "I have heard you. The sentence is %s. The Ledger has your name." % verdict
	s.log.append({"n": s.log.size(), "speaker": a.id, "to": accused.id, "line": {"ideas": [], "tone": 0, "volume": 1, "all": false}, "at": sim.total_minutes, "text": end, "heard": {}})
	s.discipline_answered = true
	s.over = true
	s.pending = []


## A computer character answers a charge for themselves, truly or not.
func discipline_answer(s: Dictionary, a, accused) -> String:
	var line: Dictionary = answers.reply(accused, a, s.log[0], s)
	if line.is_empty():
		line = openers.one({"i": "silent"})
	s.log.append({"n": 1, "speaker": accused.id, "to": a.id, "line": line, "at": sim.total_minutes, "text": words.voiced(accused, words.line(line, accused, a), 1), "parts": words.parts, "heard": {}})
	words.spoken()
	return _plea(line)


func is_discipline() -> bool:
	return active.has("discipline_case")


# ---------------------------------------------------------------- every minute

func step() -> void:
	deeds.step()
	errands.step()
	ventures.step()
	if not active.is_empty() and not sim.mode.watch and not is_discipline():
		_hold(active)
		_turn(active)
	for s in talks.duplicate():
		var a = sim.by_id.get(s.opener)
		var b = sim.by_id.get(s.other)
		if s.get("over", false) or s.pending.is_empty() or not _able(a, s) or not _able(b, s) or _distance(a, b) > 4 or s.log.size() > 13:
			talks.erase(s)
			_part(s)
			_release(a)
			_release(b)
			continue
		_hold(s)
		_turn(s)
	if sim.social_threads_enabled:
		_meetings()


## People who happen to be near each other with nothing pressing to do fall into talk,
## and so do neighbours at a meal.
func _meetings() -> void:
	if _today != sim.day():
		_today = sim.day()
		started_today.clear()
	var free: Array = sim.cast.filter(func(d): return _can_chat(d))
	for a in free:
		if not sim.mode.watch and a == sim.mode.player or int(started_today.get(a.id, 0)) >= TALKS_A_DAY:
			continue
		var chance: float = (MEET_CHANCE if _idle(a) or a.activity == "eat" else PASSING_CHANCE) * (0.4 + 1.2 * a.tv("sociability"))
		if rng.randf() >= chance or talking(a.id):
			continue
		var best = null
		var best_score := -INF
		for b in free:
			if b == a or _distance(a, b) > 2 or talking(b.id) \
					or float(cooldowns.get(_pair(a, b), -1.0)) > sim.total_minutes or not sim.map.in_view(a.tile, b.tile):
				continue
			var score: float = float(a.rel_to(b.id).affection) - 0.5 * float(a.rel_to(b.id).grudge) + 0.3 * rng.randf() + (1.0 if openers.urgent(a, b) else 0.0)
			if score > best_score:
				best_score = score
				best = b
		if best == null:
			continue
		var s := _session(a, best)
		if not _idle(a) or not _idle(best):
			s.passing = true   # they talk while they work, eat or walk the same way
		if _played(a, best) and (sim.total_minutes < next_invitation_at or not active.is_empty() or not sim.mode.can_open_conversation(false)):
			continue
		var line: Dictionary = openers.line_for(a, best, s)
		if not line.is_empty() and _launch(s, a, best, line):
			started_today[a.id] = int(started_today.get(a.id, 0)) + 1


## Awake, not hiding anything, and doing something that leaves the mouth free.
func _can_chat(d) -> bool:
	if sim.escort_meetings_enabled and sim.elders.escorts.should_muster(d):
		return false   # expected at the gate
	if d.dead or d.gone or d.asleep or d.is_down() or d.fight != null or d.rescue_patient != null or d.rescuer != null:
		return false
	if not d.activity in BUSY_HANDS and not available(d):
		return false
	if sim.word._is_player(d) and not sim.mode.watch:
		return d.activity in ["", "look", "sit", "eat"]
	var key: String = d.goal_key
	return not (key == "hide" or key == "sleep" or key.begins_with("crime") or key.begins_with("env:") or key.begins_with("w:treat") or key.contains("sneak") or key.contains("prank") or key.contains("steal"))


## Others are waiting for them: a class to lead, a meal to cook, a rite, a meeting.
func _expected(d) -> bool:
	if sim.word._is_player(d) and not sim.mode.watch:
		return false   # the player's time is their own, and their goal is not part of a save
	return ON_DUTY.any(func(k): return str(d.goal_key).begins_with(k))


## A gap one tile wide, such as a doorway or a gate: standing there to talk shuts everybody else out.
func _in_the_way(t: Vector2i) -> bool:
	var m = sim.map
	return (not m.walkable(t + Vector2i.LEFT) and not m.walkable(t + Vector2i.RIGHT)) \
		or (not m.walkable(t + Vector2i.UP) and not m.walkable(t + Vector2i.DOWN))


## With nothing pressing to do, so they can stop and stand for a proper talk.
func _idle(d) -> bool:
	if not available(d) or d.approach_target != null:
		return false
	var key: String = d.goal_key
	return key in ["", "chat", "well", "wander", "board", "slack", "train"] or (key.begins_with("mind:") and str(MindData.action(key.trim_prefix("mind:")).get("partner", "x")) == "")


func _able(d, s: Dictionary) -> bool:
	return d in sim.cast and (available(d, true) or (s.has("passing") and _can_chat(d)))


## People who are talking stay where they are for the next minute.
func _hold(s: Dictionary) -> void:
	for id in [s.opener, s.other] + s.get("joined", []):
		var d = sim.by_id.get(id)
		if s.has("passing") or d == null or (sim.word._is_player(d) and not sim.mode.watch) or not _able(d, s) or d.activity in ["train", "read", "sit"]:
			continue
		if d.activity != "conversation":
			d._abort()
			d.activity = "conversation"
		d.activity_left = 2.0
		d.hold_until = sim.total_minutes + 1.5
		d.face_who = sim.by_id.get(s.other if id == s.opener else s.opener)
		d.goal_text = "Talking"
	for id in s.get("closer", []):
		var d = sim.by_id.get(id)
		if d != null and available(d) and d.path.is_empty() and d.tile.distance_to(sim.by_id[s.opener].tile) > 2.0:
			d._abort()
			d.plan = [{"walk": d.free_spot_near(sim.by_id[s.opener].tile, 2), "text": "Drifting closer to listen"}, {"act": "look", "mins": 3.0, "text": "Pretending not to listen"}]
			d._next_step()
	s.closer = []


func _turn(s: Dictionary) -> void:
	if s.pending.is_empty() or s.get("over", false):
		return
	var rec: Dictionary = s.log.back()
	var sp = sim.by_id.get(rec.speaker)
	var p = sim.by_id.get(s.pending.pop_front())
	if p == null or sp == null or not _able(p, s):
		return
	var line := _compose(p, sp, rec, s)
	if line.is_empty():
		line = _carry_on(p, sp, s)
	if line.is_empty():
		if s == active:
			line = openers.one({"i": "gesture", "gesture": "nod"})
		else:
			s.over = true
			return
	say(p, sp, line, s)
	if s == active or rec.line.all:
		_chime_in(rec, sp, p, s)
	if s.has("votes"):
		_tally(rec, sp, s)


func _compose(p, sp, rec: Dictionary, s: Dictionary) -> Dictionary:
	var owed: Array = s.get("queue", {}).get(p.id, [])
	var line: Dictionary = answers.reply(p, sp, rec, s)
	if not owed.is_empty():
		var next: Dictionary = owed.pop_front()
		if pieces.idea_problem(next, p, sp, {}) == "":
			line = openers.one(next, 0, 1)
	elif not line.is_empty() and line.ideas.size() == 1 and line.ideas[0].i == "accept":
		# "Yes" and the news itself can come in one breath.
		var t := target_of(s, line.ideas[0].re)
		var act: Dictionary = t.get("act", t["get"] if t.has("get") else {})
		if act.get("a", "") == "tell" and line.ideas[0].get("mean", true):
			var c: Dictionary = deeds.news_for(p, sp, int(act.who))
			if not c.is_empty():
				line.ideas.append({"i": "inform", "claim": c, "join": "and"})
				line.ideas[0].erase("condition")
	var said: int = s.log.filter(func(r): return r.speaker == p.id).size()
	if not line.is_empty() and s == active and said >= 7 + int(8.0 * p.tv("sociability") + 8.0 * maxf(0.0, float(p.rel_to(sp.id).affection))) and line.ideas.size() < 3 and not s.get("leaving", false) and not line.ideas.any(func(d): return d.i in ["walk_away", "goodbye"]):
		line.ideas.append({"i": "goodbye", "join": "but"})
	if line.is_empty() or pieces.problem(line, p, sp, func(re): return target_of(s, re)) != "":
		return {}
	if line.ideas.size() == 2 and line.ideas[1].i == "inform" and s.has("queue") and line.ideas[0].i == "accept":
		s.told_now = p.id
	return line


## Nothing is left to answer. They bring up something new, or let the talk end.
func _carry_on(p, sp, s: Dictionary) -> Dictionary:
	var said: int = s.log.filter(func(r): return r.speaker == p.id).size()
	if s != active and rng.randf() > 0.25 + 0.6 * p.tv("sociability") - 0.1 * s.log.size():
		return {}
	if s == active and (said >= 4 and rng.randf() > 0.3 + 0.6 * p.tv("sociability")):
		return openers.one({"i": "goodbye"}) if not s.get("leaving", false) else {}
	return openers.line_for(p, sp, s)


## Everyone who joined says their piece on a line meant for all of them.
func _chime_in(rec: Dictionary, sp, first, s: Dictionary) -> void:
	for id in s.get("joined", []):
		var o = sim.by_id.get(id)
		if o == null or o == first or o == sp or not _able(o, s) or not hearing.can_hear(o, sp, 2):
			continue
		if not rec.line.all and s.get("chimed", {}).has(id):
			continue
		if not rec.heard.has(id):
			rec.heard[id] = hearing.receive(sp, o, rec, s, [])
		s.get_or_add("chimed", {})[id] = true
		var line: Dictionary = answers.reply(o, sp, rec, s)
		if line.is_empty() or pieces.problem(line, o, sp, func(re): return target_of(s, re)) != "":
			continue
		var open: Dictionary = s.closed.duplicate()
		say(o, sp, line, s)
		if rec.line.all:
			s.closed = open   # one person's answer does not close the question for the others
	s.pending = []


func _tally(rec: Dictionary, sp, s: Dictionary) -> void:
	for d in rec.line.ideas:
		if d.i != "vote":
			continue
		var yes: int = 1 + s.votes.values().count(true)
		var no: int = s.votes.values().count(false)
		var who = sim.by_id.get(int(d.motion.get("who", -1)))
		var asked: String = str(Data.row("motions", d.motion.id).words).replace("{who}", who.short_name() if who != null else "")
		sim.log_event("%s calls a vote: “%s” Yes %d, no %d." % [sim.link(sp), asked, yes, no], true)
		if who != null and yes != no:
			var good: bool = (yes > no) == (d.motion.id == "trust")
			for id in s.votes:
				var r: Dictionary = sim.by_id[id].rel_to(who.id)
				Why.shift(sim.by_id[id], who, "respect", clampf(float(r.respect) + (0.05 if good else -0.05), -1.0, 1.0), "the vote went that way")
			who.face += 0.05 if good else -0.05
	s.erase("votes")
