extends RefCounted
## The Elders commission one off-map party at a time. Decisions and reports share the
## same meeting agenda in play and watch mode. The Season journal reproduces the journey.

const Why = preload("res://scripts/why/why.gd")
const ROUTES := [
	{"client": "A medicine trader", "road": "Pine Pass", "cargo": "winter remedies",
		"problem": "a rockslide cut the pass", "risk": 0.48, "days": 1, "reward": "notoginseng"},
	{"client": "A grain caravan", "road": "Reed Ferry", "cargo": "three carts of grain",
		"problem": "the ferry broke loose in high water", "risk": 0.43, "days": 1, "reward": "rice"},
	{"client": "A family of pilgrims", "road": "Cloud Stair", "cargo": "an injured pilgrim",
		"problem": "a pilgrim could no longer walk", "risk": 0.55, "days": 2, "reward": "lamp_oil"},
	{"client": "A village delegation", "road": "Black Pine Road", "cargo": "the village's winter savings",
		"problem": "a rival escort company blocked the road", "risk": 0.52, "days": 2, "reward": "millet"},
]
const APPROACHES := [
	"Take the safer road · slower, fewer injuries",
	"Press on · faster, greater risk if opposed",
	"Negotiate · relies on the lead's social skill",
]
const REVIEWS := [
	"Enter the account in the minutes",
	"Commend service and consider the lead for examination",
	"Hear both accounts and settle the dispute",
]
const DEPARTURE := 450.0
const ROAD_ENCOUNTERS := ["illness", "village", "shortcut", "aid", "mentor", "toll", "beast", "beast"]
const VILLAGE_LOVES := ["a potter", "an innkeeper", "a ferry pilot", "a scribe", "a weaver"]
const GATE_DEADLINE := 630.0

var sim
var rng := RandomNumberGenerator.new()
var request: Dictionary = {}
var journey: Dictionary = {}
var report: Dictionary = {}
var recommended: Dictionary = {}
var client_trust: Dictionary = {}
var route_knowledge: Dictionary = {}
var settlements: Dictionary = {}
var beast_pursuits: Dictionary = {}
var next_offer := 1
var _serial := 0
var _route_offset := 0


func setup(temple) -> void:
	sim = temple
	rng.seed = int(sim.season_seed) ^ 0x35C047
	_route_offset = rng.randi_range(0, ROUTES.size() - 1)


func new_day() -> void:
	var notice_count: int = sim.notices.size()
	sim.notices = sim.notices.filter(func(n): return n["kind"] != "escort" or int(n["expires"]) >= sim.day())
	if sim.notices.size() != notice_count:
		sim.notices_version += 1
	for id in recommended.keys():
		if not is_recommended(id):
			recommended.erase(id)
	if sim.season.state != "living" or agenda_id() != -1 or not journey.is_empty() or sim.day() < next_offer:
		return
	_serial += 1
	var route: Dictionary = ROUTES[(_serial - 1 + _route_offset) % ROUTES.size()]
	request = route.duplicate()
	request["id"] = _serial
	request["expires"] = sim.day() + 1
	_notice("Escort requested", request_text())


func agenda_id() -> int:
	if not report.is_empty():
		return int(report["id"])
	return int(request.get("id", -1))


func request_text() -> String:
	var text := "%s requests two disciples to escort %s along %s. The usual trip takes %d day%s." % [
		request["client"], request["cargo"], request["road"], request["days"],
		"" if int(request["days"]) == 1 else "s"]
	var trust: int = client_trust.get(request["road"], 0)
	if trust > 0:
		text += " The client remembers the last escort and offers a bonus if this one succeeds."
	elif trust < 0:
		text += " The client has heard about the last escort and will travel only by the safer road."
	if route_knowledge.has(request["road"]):
		text += " The temple knows a shortcut along this route."
	return text


func can_discuss(elder) -> bool:
	var minute: float = sim.minute_of_day()
	return agenda_id() != -1 and sim.season.state == "living" and sim.elders.is_elder(elder) 		and sim.elders.available(elder) and not elder.asleep and sim.map.room_at(elder.tile) == "elders_court" 		and minute >= sim.elders.MEETING_START and minute < sim.elders.MEETING_END


func allowed_approaches() -> Array:
	return [0] if int(client_trust.get(request["road"], 0)) < 0 else [0, 1, 2]


func assigned(d) -> bool:
	return journey.get("stage", "") == "muster" and d.id in journey["ids"]


func assignment_text() -> String:
	return "Report to the Mountain Gate on Day %d at %s for %s" % [
		journey["depart_day"], sim.fmt_time(DEPARTURE), journey["route"]["road"]]


func _eligible(d) -> bool:
	if d == null or not sim.cast.has(d) or sim.elders.is_elder(d):
		return false
	if d == sim.mode.player and not sim.player_escorts_enabled:
		return false
	return not d.dead and not d.gone and not d.is_down() and d.health() >= 0.45 and d.fight == null \
		and d.rescuer == null and d.rescue_patient == null and not sim.season.hearts.held(d) \
		and d.goal_key != "w:care" and not sim.outdoors.medicine.is_sick(d) and not sim.kitchen.has_tray(d)

func candidates() -> Array:
	return sim.cast.filter(_eligible)


func candidate_label(d) -> String:
	var duty: String = sim.outdoors.staff_title(d)
	if duty.is_empty():
		duty = "Temple cook" if d.role == "cook" else sim.progression.duty_label(d)
	return "%s · %s · Fighting %d · Sociability %d" % [
		d.full_title(), duty, roundi(d.fighting * 100.0), roundi(d.tv("sociability") * 100.0)]


func decide(elder, id: int, lead_id: int, partner_id: int, approach: int) -> bool:
	if request.is_empty() or agenda_id() != id or not can_discuss(elder):
		return false
	if approach == -1:
		_notice("Escort declined", "%s declines the request for %s." % [elder.full_title(), request["road"]])
		request = {}
		next_offer = sim.day() + 2
		return true
	var lead = sim.by_id.get(lead_id)
	var partner = sim.by_id.get(partner_id)
	if not allowed_approaches().has(approach) or lead_id == partner_id 		or not _eligible(lead) or not _eligible(partner) or sim.cast.size() < 5:
		return false
	journey = {"route": request, "ids": [lead_id, partner_id], "approach": approach, "stage": "muster",
		"depart_day": sim.day() + 1, "notes": [], "state": "safe", "injuries": {}, "loss": -1,
		"bonds": 0.0, "traits": {}, "reward": 0.0}
	request = {}
	_notice("Escort approved", "%s assigns %s and %s to %s. They meet at the Mountain Gate tomorrow at %s" % [
		elder.full_title(), lead.short_name(), partner.short_name(), journey["route"]["road"],
		sim.fmt_time(DEPARTURE)])
	if assigned(sim.mode.player) and not sim.mode.replaying:
		sim.ui.toast("You've been assigned to an escort. " + assignment_text(), 12.0)
	return true


func should_muster(d) -> bool:
	var minute: float = sim.minute_of_day()
	return sim.season.state == "living" and journey.get("stage", "") == "muster" and sim.day() == int(journey["depart_day"]) 		and minute >= DEPARTURE and minute < GATE_DEADLINE and d.id in journey["ids"] and _eligible(d)


func muster_plan(d) -> Array:
	if not should_muster(d):
		return []
	return [{"walk": sim.map.GATE_INSIDE, "text": "Meeting the escort at the Mountain Gate"},
		{"act": "escort_wait", "until": GATE_DEADLINE, "text": "Waiting for the escort party"}]


func step() -> void:
	if sim.season.ended:
		return
	if sim.escort_encounters_enabled and sim.season.state == "living":
		_process_pursuits()
	var minute: float = sim.minute_of_day()
	var meeting_open: bool = minute >= sim.elders.MEETING_END - 2.0 and minute < sim.elders.MEETING_END
	if sim.season.state == "living" and agenda_id() >= 0 and meeting_open:
		_decide_for_npcs()
	if not request.is_empty() and sim.day() >= int(request["expires"]) and minute >= sim.elders.MEETING_END:
		_notice("Escort request expired", "%s left without an escort." % request["client"])
		request = {}
		next_offer = sim.day() + 2
	match journey.get("stage", ""):
		"muster":
			if sim.season.state == "living":
				_check_departure(minute)
		"road":
			if sim.total_minutes >= float(journey["due"]):
				_road_event()
		"return":
			if sim.total_minutes >= float(journey["due"]):
				_finish()


func _decide_for_npcs() -> void:
	var chair = null
	for elder in sim.elders.elders:
		if can_discuss(elder) and elder.get("controlled") != true:
			chair = elder
			break
	if chair == null:
		return
	if not report.is_empty():
		var response := 0
		if report["state"] == "success" or report["state"] == "costly":
			response = 1
		elif float(report["bonds"]) < 0.0:
			response = 2
		review(chair, agenda_id(), response)
		return
	var pool := candidates()
	if pool.size() < 2 or sim.cast.size() < 5 or sim.combat.beast_active():
		decide(chair, agenda_id(), -1, -1, -1)
		return
	var approach := 0
	if chair.tv("kindness") >= 0.6 and chair.tv("sociability") >= 0.5:
		approach = 2
	elif chair.tv("courage") > 0.7:
		approach = 1
	if not allowed_approaches().has(approach):
		approach = 0
	pool.sort_custom(func(a, b): return _candidate_score(a, approach) > _candidate_score(b, approach))
	decide(chair, agenda_id(), pool[0].id, pool[1].id, approach)


func _candidate_score(d, approach: int) -> float:
	var score: float = d.combat_skill() + d.health() * 0.3 + d.tv("diligence") * 0.25
	if approach == 2:
		score += d.tv("sociability") * 0.7 + d.tv("honesty") * 0.25
	if d.id == sim.outdoors.physician_id or d.role == "cook":
		score -= 0.35
	return score


func _check_departure(minute: float) -> void:
	var depart_day: int = journey["depart_day"]
	if sim.day() < depart_day or (sim.day() == depart_day and minute < DEPARTURE):
		return
	var party := _party()
	var player_assigned: bool = assigned(sim.mode.player)
	if player_assigned and minute == DEPARTURE and not sim.mode.replaying:
		sim.ui.toast("Your escort is mustering at the Mountain Gate. The party leaves by %s" % sim.fmt_time(GATE_DEADLINE), 10.0)
	if sim.day() > depart_day or minute >= GATE_DEADLINE:
		_notice("Escort cancelled", "The party for %s could not muster at the gate. The client went on without them." % journey["route"]["road"])
		journey = {}
		next_offer = sim.day() + 2
		if player_assigned and not sim.mode.replaying:
			sim.ui.toast("Your escort was canceled. The party did not muster in time.", 8.0)
		return
	if sim.cast.size() < 5 or sim.combat.beast_active() or not party.all(_eligible):
		return
	if not party.all(func(d): return not d.asleep and d.tile == sim.map.GATE_INSIDE):
		return
	journey["indices"] = party.map(func(d): return sim.cast.find(d))
	journey["stage"] = "road"
	journey["due"] = sim.total_minutes + 290.0
	journey["rain"] = sim.weather.precip()
	for d in party:
		d._abort()
		d.goal_key = ""
		d.goal_text = "Away escorting travelers on %s" % journey["route"]["road"]
		d.gone = true
		d.hide()
		d.set_process(false)
		sim.cast.erase(d)
	if player_assigned:
		sim.mode.begin_escort_travel(str(journey["route"]["road"]))
	_notice("Escort departed", "%s and %s set out along %s. Their duties at home must wait or be covered." % [
		party[0].short_name(), party[1].short_name(), journey["route"]["road"]])


func away_members() -> Array:
	if journey.get("stage", "") in ["road", "return"]:
		return _party().filter(func(d): return d.gone and not d.dead)
	return []


func _party() -> Array:
	return journey["ids"].map(func(id): return sim.by_id[id])


func _note(line: String) -> void:
	journey["notes"].append(line)


func _road_event() -> void:
	var route: Dictionary = journey["route"]
	var party := _party()
	var lead = party[0]
	var partner = party[1]
	var approach: int = journey["approach"]
	var risk: float = float(route["risk"]) + 0.16 * float(journey["rain"])
	var delay := 0.0
	if route_knowledge.has(route["road"]):
		risk -= 0.12
		delay -= 150.0
		_note("The party used the shortcut marked by a previous escort.")
	if approach == 0:
		risk -= 0.15
		delay += 280.0
		_note("They took the longer road and found shelter before nightfall.")
	elif approach == 1:
		risk += 0.10
		delay -= 240.0
	if rng.randf() >= risk:
		journey["state"] = "success"
		journey["reward"] = 8.0
		journey["bonds"] = 0.07
		_note("They delivered %s without incident and shared a meal with their hosts." % route["cargo"])
	else:
		_note("On the road, %s." % route["problem"])
		delay += _resolve_trouble(lead, partner, approach)
	if sim.escort_encounters_enabled and rng.randf() < 0.72:
		var events := ROAD_ENCOUNTERS.duplicate()
		if route["road"] == "Cloud Stair" or float(journey["rain"]) > 0.4:
			events.append("illness")
		delay += _encounter(events[rng.randi_range(0, events.size() - 1)])
	journey["stage"] = "return"
	journey["due"] = sim.total_minutes + float(route["days"]) * 1440.0 - 290.0 + delay


func _resolve_trouble(lead, partner, approach: int) -> float:
	var bond: Dictionary = lead.rel_to(partner.id)
	var teamwork: float = 0.14 * float(bond["affection"]) - 0.15 * float(bond["grudge"])
	var skill: float = 0.26 * lead.tv("diligence") + 0.20 * partner.tv("diligence")
	match approach:
		1:
			skill = 0.30 * lead.combat_skill() + 0.24 * partner.combat_skill() + 0.12 * lead.tv("courage")
		2:
			skill = 0.42 * lead.tv("sociability") + 0.16 * lead.tv("honesty") + 0.10 * partner.tv("kindness")
	var result: float = rng.randf() - skill - teamwork
	if result < 0.12:
		journey["state"] = "success"
		journey["reward"] = 12.0
		journey["bonds"] = 0.18
		_shift(lead.id, "courage", 0.08)
		_shift(partner.id, "diligence", 0.07)
		_note([
			"They found a way around the obstruction and brought everyone through.",
			"They took the lead through the worst stretch and brought everyone through.",
			"They secured help from people along the road and brought everyone through.",
		][approach])
		return 120.0
	if result < 0.38:
		journey["state"] = "costly"
		journey["reward"] = 5.0
		journey["bonds"] = 0.22
		_wound(lead.id, "bruise", 0.42)
		_shift(lead.id, "diligence", 0.10)
		_shift(partner.id, "courage", 0.09)
		_note("%s was hurt. %s took over and got the client to safety, but part of the cargo was lost." % [lead.short_name(), partner.short_name()])
		return 450.0
	if result < 0.62 or (approach == 0 and result < 0.76):
		journey["state"] = "withdrawn"
		journey["bonds"] = 0.08 if float(bond["grudge"]) < 0.2 else -0.12
		_shift(lead.id, "courage", -0.10)
		_shift(partner.id, "diligence", 0.08)
		_note("They brought the client back alive. The client never reached the destination, and there was no payment.")
		return 60.0
	journey["state"] = "failed"
	journey["bonds"] = -0.24
	_wound(lead.id, "cut", 0.30)
	_shift(lead.id, "courage", -0.13)
	_shift(lead.id, "temper", 0.08)
	if result >= 0.77 and rng.randf() < (0.58 if approach == 1 else 0.30):
		var lost = lead if rng.randf() < 0.45 else partner
		var survivor = partner if lost == lead else lead
		journey["loss"] = lost.id
		_shift(survivor.id, "courage", -0.12)
		_shift(survivor.id, "diligence", 0.10)
		_note("%s died getting the others clear. %s brought them home. The escort never reached its destination." % [
			lost.short_name(), survivor.short_name()])
	else:
		_wound(partner.id, "internal", 0.24)
		_shift(partner.id, "temper", 0.12)
		_note("The client fled with what they could carry. Both disciples came home hurt, each blaming the other's decision.")
	return 540.0


func _encounter(kind: String) -> float:
	var survivors := _party().filter(func(d): return d.id != int(journey["loss"]))
	if survivors.is_empty():
		return 0.0
	var d = survivors[rng.randi_range(0, survivors.size() - 1)]
	var road: String = journey["route"]["road"]
	match kind:
		"illness":
			_road_illness(d)
			return 100.0
		"village":
			if survivors.size() == 2 and d.age >= 18:
				_village_attachment(d, road)
			return 90.0
		"shortcut":
			if not route_knowledge.has(road):
				route_knowledge[road] = true
				_note("%s marked a sheltered shortcut on a scrap of paper. Later escorts can use it." % d.short_name())
				_shift(d.id, "curiosity", 0.07)
			return -80.0
		"aid":
			if d.tv("kindness") >= 0.45:
				journey["mercy"] = d.id
				_shift(d.id, "kindness", 0.10)
				_note("%s lost half a day taking an injured stranger to shelter. The client sent word of the kindness ahead." % d.short_name())
				return 360.0
			_note("They passed travelers whose cart was stuck in the mud. %s wondered afterward whether they should have stopped." % d.short_name())
		"mentor":
			journey["learned"] = {"id": d.id, "skill": "footwork" if d.tv("diligence") > 0.5 else "breathing"}
			_note("A retired teacher shared a few lessons in %s with %s at a roadside inn." % [journey["learned"]["skill"], d.short_name()])
			return 180.0
		"toll":
			if d.coins >= 2 and (int(journey["approach"]) == 2 or d.tv("greed") < 0.5):
				journey["toll"] = d.id
				_note("%s paid the extra toll out of their own purse when the ferryman refused to take the party across." % d.short_name())
			else:
				_note("The toll keeper turned them away. They waited until morning for the lower crossing.")
				return 250.0
		"beast":
			_road_beast(d)
			return 180.0
	return 0.0


func _road_illness(d) -> void:
	var kind := "cold"
	if journey["route"]["road"] == "Cloud Stair" or rng.randf() < 0.45:
		kind = "plague" if rng.randf() < 0.34 and not sim.outdoors.medicine.immune.has(d.id) else "fever"
	journey["illness"] = {"id": d.id, "kind": kind, "exposed": sim.total_minutes}
	_note("%s fell quiet after a night in a crowded roadside shelter. They said they felt well enough to finish the journey." % d.short_name())


func _village_attachment(d, road: String) -> void:
	var person: String = VILLAGE_LOVES[rng.randi_range(0, VILLAGE_LOVES.size() - 1)]
	var chance: float = 0.22 + d.tv("romance") * 0.55 - d.tv("loyalty") * 0.42 - d.tv("piety") * 0.15
	if d.ordained:
		chance -= 0.20
	if rng.randf() < clampf(chance, 0.05, 0.55):
		var settlement := "Stayed in the village near %s with %s" % [road, person]
		journey["settlement"] = {"id": d.id, "text": settlement}
		_note("%s sent a letter. They had fallen in love with %s and decided to stay in the village." % [d.short_name(), person])
	else:
		_shift(d.id, "romance", 0.12)
		_note("%s fell for %s, but came home. They kept a letter tucked inside their robe." % [d.short_name(), person])


func _road_beast(d) -> void:
	var seed_value := rng.randi()
	var wound: float = clampf(0.17 + d.combat_skill() * 0.35, 0.18, 0.48)
	var name: String = sim.combat._get_encounter().road_beast(seed_value, d.id, wound)
	journey["beast"] = {"seed": seed_value, "rival": d.id,
		"follow": rng.randf() < 0.68, "delay": rng.randf_range(360.0, 1200.0)}
	var existing: Dictionary = journey["injuries"].get(d.id, {})
	_wound(d.id, "cut", maxf(0.36, float(existing.get("amount", 0.0))))
	_shift(d.id, "courage", 0.08)
	_note("A %s attacked. %s gashed its flank and took a wound in return. The beast fled into cover. It may have picked up their trail." % [name, d.short_name()])


func _process_pursuits() -> void:
	if beast_pursuits.is_empty():
		return
	var encounters = sim.combat._get_encounter()
	for seed_value in beast_pursuits.keys():
		var pursuit: Dictionary = beast_pursuits[seed_value]
		var rival = sim.by_id.get(pursuit["rival"])
		if rival == null or rival.dead or rival.gone or int(encounters.lore[seed_value]["visits"]) > 0:
			beast_pursuits.erase(seed_value)
		elif sim.total_minutes >= float(pursuit["due"]) and encounters.prepare_road_pursuit(seed_value):
			beast_pursuits.erase(seed_value)
			break


func _shift(id: int, trait_name: String, amount: float) -> void:
	var shifts: Dictionary = journey["traits"].get_or_add(id, {})
	shifts[trait_name] = float(shifts.get(trait_name, 0.0)) + amount


func _wound(id: int, kind: String, amount: float) -> void:
	journey["injuries"][id] = {"kind": kind, "amount": amount}


func _finish() -> void:
	var party := _party()
	var route: Dictionary = journey["route"]
	var story := " ".join(PackedStringArray(journey["notes"]))
	var ids: Array = journey["ids"]
	var order := [0, 1]
	order.sort_custom(func(a, b): return int(journey["indices"][a]) < int(journey["indices"][b]))
	var returning: Array = []
	var settlement: Dictionary = journey.get("settlement", {})
	for i in order:
		var d = party[i]
		if d.dead or not d.gone:
			continue
		if d.id == int(settlement.get("id", -1)):
			_settle(d, str(settlement["text"]))
			continue
		sim.cast.insert(mini(int(journey["indices"][i]), sim.cast.size()), d)
		d.gone = false
		d.tile = sim.map.GATE_INSIDE
		d.position = sim.map.tile_center(d.tile)
		d.show()
		d.set_process(true)
		d.goal_text = "Back from " + str(route["road"])
		d.think_timer = 0.0
		returning.append(d)
	for d in returning:
		if d.id == int(journey["loss"]):
			d.die("escort")
			continue
		if sim.day() > int(journey["depart_day"]):
			# They missed the temple's dawn assignment and daily reset while off-map.
			d.new_day()
			if d.role == "outer" and d.rank_level == 0:
				d.job = ""
				d.duty_room = ""
		if not d.dead:
			_apply_return(d, story)
	if returning.size() == 2 and not returning[0].dead and not returning[1].dead:
		var bond: float = journey["bonds"]
		if bond >= 0.0:
			returning[0].add_affection(returning[1], bond, "we went on an escort together")
			returning[1].add_affection(returning[0], bond, "we went on an escort together")
		else:
			returning[0].add_grudge(returning[1], -bond, "what happened on the escort")
			returning[1].add_grudge(returning[0], -bond, "what happened on the escort")
	var beast: Dictionary = journey.get("beast", {})
	if not beast.is_empty():
		var seed_value: int = beast["seed"]
		sim.combat._get_encounter().lore[seed_value]["fate"] = "escaped"
		var rival = sim.by_id[beast["rival"]]
		if bool(beast["follow"]) and not rival.dead and not rival.gone:
			beast_pursuits[seed_value] = {"rival": beast["rival"], "due": sim.total_minutes + float(beast["delay"])}
	var reward: int = int(journey["reward"])
	var trust: int = client_trust.get(route["road"], 0)
	if journey["state"] in ["success", "costly"]:
		reward += maxi(0, trust) * 2
		client_trust[route["road"]] = mini(trust + 1, 2)
		var supply: String = route["reward"]
		var supply_name := supply.replace("_", " ")
		if supply == "notoginseng":
			var garden = sim.outdoors.garden
			garden.store[supply] = int(garden.store.get(supply, 0)) + reward
			supply_name = garden.crop_name(supply)
		else:
			sim.kitchen.receive(supply, float(reward))
		story += " The temple received %d measures of %s." % [reward, supply_name]
	elif journey["state"] == "failed":
		client_trust[route["road"]] = -1
	report = {"id": route["id"], "road": route["road"], "text": story, "ids": ids.duplicate(),
		"state": journey["state"], "bonds": journey["bonds"], "loss": journey["loss"]}
	if sim.social_threads_enabled:
		sim.conversations.threads.note_return(returning, report)
	sim.conversations.news.happened("escort", ids, sim.season.GATE, "the " + str(route["road"]))
	sim.season.add_moment("The escort on %s. %s" % [route["road"], story], 0.95 if int(journey["loss"]) >= 0 else 0.65, "escort", ids.duplicate())
	journey = {}
	next_offer = sim.day() + 2
	_notice("Escort report", "%s. %s The Elders can review the account at their next meeting." % [route["road"], story])
	if not sim.mode.escort_route.is_empty():
		sim.mode.finish_escort_travel()


func _settle(d, reason: String) -> void:
	settlements[d.id] = reason
	d.goal_text = reason
	d.add_memory(reason + ".", 1.0)
	sim.kin.gone[d.id] = {"d": d, "reason": reason, "day": sim.day()}
	for friend in sim.cast:
		if float(friend.rel_to(d.id)["affection"]) >= 0.25:
			friend.mood = maxf(-1.0, friend.mood - 0.15)
			friend.add_memory("%s wrote to say they are staying in the village." % d.short_name(), 0.7)


func _apply_return(d, story: String) -> void:
	var injury: Dictionary = journey["injuries"].get(d.id, {})
	if not injury.is_empty():
		d.take_hit(str(injury["kind"]), float(injury["amount"]))
		if d.dead:
			return
	var sickness: Dictionary = journey.get("illness", {})
	if d.id == int(sickness.get("id", -1)):
		var med = sim.outdoors.medicine
		med.catch(d, str(sickness["kind"]), "after lodging on the escort road")
		var case: Dictionary = med.ill(d)
		if case.get("kind") == "plague":
			case["age"] = minf(sim.total_minutes - float(sickness["exposed"]), med.PLAGUE_INCUBATE - 1.0)
	var lesson: Dictionary = journey.get("learned", {})
	if d.id == int(lesson.get("id", -1)):
		sim.cultivation.practise(d, str(lesson["skill"]), 0.10)
	if d.id == int(journey.get("mercy", -1)):
		d.merit += 1.0
	if d.id == int(journey.get("toll", -1)):
		d.coins = maxi(0, d.coins - 2)
	var shifts: Dictionary = journey["traits"].get(d.id, {})
	for trait_name in shifts:
		d.traits[trait_name] = clampf(d.tv(trait_name) + float(shifts[trait_name]), 0.02, 0.98)
	var completed: bool = journey["state"] in ["success", "costly"]
	d.energy = maxf(0.0, d.energy - (0.18 if completed else 0.30))
	d.mood = clampf(d.mood + (0.18 if completed else -0.27), -1.0, 1.0)
	d.face += 0.10 if completed else -0.09
	if completed:
		d.merit += 1.0
	if d.mind != null:
		var tale := "On the escort to %s: %s" % [journey["route"]["road"], story]
		d.mind.remember(tale, 0.9, [], [], journey["ids"], 0.2 if completed else 0.0)
		d.mind.feel("pride" if completed else ("grief" if int(journey["loss"]) >= 0 else "shame"), 0.45)
	else:
		d.add_memory(story, 0.9)


func review(elder, id: int, response: int) -> bool:
	if report.is_empty() or agenda_id() != id or not can_discuss(elder) or response < 0 or response >= REVIEWS.size():
		return false
	var lead = sim.by_id[report["ids"][0]]
	var partner = sim.by_id[report["ids"][1]]
	var line := "%s enters the account of %s in the minutes." % [elder.full_title(), report["road"]]
	if response == 1:
		var nominee = lead if not lead.dead and not lead.gone else partner
		if not nominee.dead and not nominee.gone:
			nominee.merit += 1.0
			nominee.face += 0.12
			nominee.add_memory("%s spoke for my service on the escort." % elder.short_name(), 0.75)
			line = "%s commends %s for service on %s." % [elder.full_title(), nominee.short_name(), report["road"]]
			if nominee.role == "outer" and nominee.rank_level < 3:
				recommended[nominee.id] = sim.day() + 3
				line += " The Elders will consider them for a rank examination if they qualify within three days."
	elif response == 2:
		line = "%s hears the party's account of %s." % [elder.full_title(), report["road"]]
		for d in [lead, partner]:
			if d.dead or d.gone:
				continue
			var other = partner if d == lead else lead
			var rel: Dictionary = d.rel_to(other.id)
			Why.shift(d, other, "grudge", maxf(0.0, float(rel["grudge"]) - 0.18), "their escort was looked over and put right")
			d.mood = minf(1.0, d.mood + 0.12)
			d.add_memory("%s heard my account of the escort." % elder.short_name(), 0.7)
	_notice("Elders reviewed the escort", line)
	report = {}
	return true


func is_recommended(id: int) -> bool:
	return int(recommended.get(id, 0)) >= sim.day()


func _notice(title: String, body: String) -> void:
	sim.notices.append({"kind": "escort", "title": title, "by": "Elders' Court", "text": body,
		"expires": sim.day() + 3})
	sim.notices_version += 1
	sim.log_event("%s. %s" % [title, body], true)
