extends RefCounted
## Procedurally generated lore pages for the temple the player lives in:
##   focus_page(temple, focus)  the history of the Sacred Focus on the altar
##   temple_page(temple, focus) the temple as a whole: god, domains, precepts, founding, site
## Each returns {title, sub, body} (BBCode). Stories use their own RNG seeded from the god and
## the focus, so they never disturb the simulation's random stream and are stable per temple.

const ERAS := ["the Late Zhou", "the Han", "the Three Kingdoms", "the Sui", "the Tang", "the Song", "the Yuan", "the Ming", "the Qing"]
const FINDERS := ["a charcoal burner", "a goatherd girl", "a wandering monk with a bad knee", "a deserter from the border army",
	"a blind ferryman", "the temple's first cook", "a widow gathering mushrooms", "two children chasing a runaway duck",
	"a tax collector who had lost his way", "a hermit who had not spoken in nine years"]
const PRICES := ["Nobody who stole from it ever slept well again.", "It is said to take one small memory from every pilgrim.",
	"It is quiet for years, then loud on the one night nobody is ready.", "The monks argue about whether it is watching them. They are all correct.",
	"Those who lie in front of it find their tongues swollen by morning.", "Every century it asks for one thing back, and no one knows what until it is gone.",
	"It is cold to the touch on the eve of any death in the temple."]
const PILGRIMS := ["a pilgrim wept for an hour, and was embarrassed to be asked why", "a general knelt, and left his sword at the gate for a year",
	"a child asked it a question and swears it was answered", "a thief returned three days later with everything he had taken",
	"a cook claimed the soup tasted better for a month after she prayed", "an old abbot fell asleep before it and woke up forty years younger in mood, if not in body"]

# kind -> list of origin stories. {finder} {era} {god} {disaster} are filled in.
const ORIGINS := {
	"buddha": [
		"The statue was cast in {era} from the melted bells of seven ruined temples. {finder} carried the last bell up the mountain on their back, and the face came out smiling, which the casters had not planned.",
		"It was carved from a single fallen cedar during {era}. The sculptor, a pupil of {god}, refused payment and asked only that the eyes be left unpainted until someone truly deserved to be seen by it.",
		"Nobody agrees who made it. {finder} says it was already sitting in the hall when the first roof was raised, and that the roof was built around it."],
	"sword": [
		"In {era} a champion drove this blade into the living rock, swearing to draw it only when the mountain itself had need. The champion was never seen again. The sword has not moved, though {finder} claims it hums at night.",
		"{finder} found the sword upright in a stream bed, the water parting around it. Seven strong men have failed to move it, and one very small nun nearly did.",
		"It is said to be the blade that {god} lent a mortal hero in {era}, and the hero was not given a chance to give it back."],
	"lamp": [
		"The flame was lit in {era} from a spark of lightning that struck the old altar and burned nothing else. It has not gone out since, not in the flood, not in {disaster}.",
		"{finder} carried this lamp up the mountain in {era}, shielding it from the wind for three days. The first monk to ask for the oil was told, kindly, that there is no oil.",
		"A single wick, a single flame, and a bowl no one has ever seen filled. The founders called it a gift from {god}; the cook calls it a fire hazard."],
	"pearl": [
		"The pearl lay in the mud of the lower pond until {finder} stubbed a toe on it in {era}. When it was washed it began, very softly, to breathe.",
		"They say a dragon slept beneath this mountain and left a single pearl in the hall when it turned over in its dreams during {era}. It will be missed, the monks add, when it wakes.",
		"The pearl came down in a thunderstorm in {era}. The roof was mended around the hole it left, and the hole is still shown to visitors."],
	"bell": [
		"The bell was found hanging in the gate tower in {era}, ringing, though no rope was attached. {finder} stopped it with their hands and was deaf in one ear for a year afterwards.",
		"It was cast to commemorate {disaster}, and it rang by itself at the exact hour the rebuilding was completed. It has rung unprompted four times since.",
		"{god} is said to have struck this bell once, in {era}, to wake a sleeping empire. The note is still travelling."],
	"tree": [
		"The tree was a seedling when {finder} planted it in {era}, as a promise to a friend. The friend never came back, and the tree took the promise personally.",
		"It sprouted, according to the founders, on the exact spot where {god} first set foot on the mountain, and has refused to die in every winter since, including {disaster}.",
		"Its roots lift the hall's floor a hand's breadth every decade and the monks lay the tiles again without complaint, because the alternative is to cut it down."],
	"star": [
		"The star fell in {era}, in the middle of the night prayer, and landed softly in the hall's centre. {finder} was the first to touch it and said it was warm, like bread.",
		"It dropped from the sky in {era} and the temple was built around the hole. Astrologers come from three provinces to argue about it and are fed regardless.",
		"A fragment of heaven, says the abbot. A very expensive rock, says the cook. {god} has not commented."],
	"body": [
		"The Founder died sitting up in {era}, in meditation, and did not fall over. The monks lacquered the body, gilded it, and have been faintly afraid of it ever since.",
		"When the founder passed in {era}, the body would not be moved from the hall floor, nor would it decay. {finder} swears the fingernails still grow.",
		"The Founder left instructions: sit me before the altar, and ask me anything. The monks do, and report the answers are, annoyingly, always correct."],
	"bones": [
		"The bones were uncovered in {era} while digging the foundations, a rib cage as long as the main hall. {finder} counted them twice, and then went to sit down.",
		"A great beast died here in {era}, they say, mid-sentence, and the temple grew up around its skeleton. The monks refuse to say what it was in the middle of saying.",
		"{god} is said to have set this creature to sleep in {era} and to have kept the bones as a reminder, to the beast, of who is in charge."],
	"spring": [
		"{finder} struck the ground with a staff in {era} and the spring has not frozen since, not even in {disaster}. The staff is displayed beside it, a little embarrassed.",
		"The water rises warm from beneath the altar in {era} and no one has ever found its source, though the cook has dug for three summers.",
		"The spring appeared the night the founders prayed for rain, in {era}, and it has been a polite and constant guest ever since."],
	"mirror": [
		"The mirror came to the temple in {era} as a bride's dowry, and was left behind when the bride, after a long look into it, chose the nunnery instead.",
		"{finder} dug it from the ground in {era}. It shows no reflection of anyone who has told a recent lie, which made the first week awkward.",
		"Cast in bronze for {god}, it was meant to reflect the heavens. It reflects the person kneeling before it, with a candour the monks find rude."],
}

const CONSEQUENCES := {
	"buddha": "Those who kneel before it at dawn are granted a little extra Fortune.",
	"sword": "In a fight, Fortune counts double for anyone who has prayed here, and training goes quicker.",
	"lamp": "Praying by its light lifts the heart for the whole day.",
	"pearl": "Wounds knit faster for those who have prayed before it.",
	"bell": "Its note gives the faithful a sudden burst of energy.",
	"tree": "Under its branches, wounds heal and the gardens grow.",
	"star": "Insight and fortune flash upon those who kneel beneath it.",
	"body": "The Founder is said to whisper advice to the sincere, and the advice turns up as Fortune.",
	"bones": "Praying beside the bones puts fierce courage in the heart for a fight.",
	"spring": "Its warm water heals wounds and keeps the cold out of the bones.",
	"mirror": "It shows a person their own heart, clear and steady, and they leave lighter.",
}


static func _rng(t: Dictionary, focus: Dictionary, salt: String) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	var god_name: String = t["god"]["name"] if not t.is_empty() else focus.get("name", "x")
	r.seed = hash("%s|%s|%s" % [god_name, focus.get("id", "x"), salt])
	return r


static func _pick(r: RandomNumberGenerator, a: Array):
	return a[r.randi_range(0, a.size() - 1)]


static func _fill(s: String, god: String, r: RandomNumberGenerator, disaster: String) -> String:
	return s.replace("{finder}", _pick(r, FINDERS)).replace("{era}", _pick(r, ERAS)).replace("{god}", god).replace("{disaster}", disaster)


## Which of the kind's origin stories this temple tells (focus_design.gd builds to match).
static func origin_index(t: Dictionary, focus: Dictionary) -> int:
	var pool: Array = ORIGINS.get(focus.get("id", ""), ORIGINS["buddha"])
	return _rng(t, focus, "focus").randi_range(0, pool.size() - 1)


static func focus_page(t: Dictionary, focus: Dictionary, marks: Array = []) -> Dictionary:
	var r := _rng(t, focus, "focus")
	var kind: String = focus["id"]
	var god_name: String = focus.get("god_name", "the Honoured One")
	var disaster := "a hard winter"
	if not t.is_empty() and not t["history"].is_empty():
		disaster = "the fire of old days"
	var pool: Array = ORIGINS.get(kind, ORIGINS["buddha"])
	var body := "[b]Origin[/b]\n%s\n\n" % _fill(_pick(r, pool), god_name, r, disaster)
	body += "[b]Why it is here[/b]\n%s\n\n" % _bond(t, focus, r)
	if not marks.is_empty():
		body += "[b]What you can see[/b]\n"
		for m in marks:
			body += "  %s\n" % m
		body += "\n"
	body += "[b]What it does[/b]\n%s Praying before it at dawn brings %s.\n\n" % [CONSEQUENCES.get(kind, ""), focus["blessing_text"]]
	body += "[b]What the pilgrims say[/b]\nOne year, %s. %s\n\n" % [_pick(r, PILGRIMS), _pick(r, PRICES)]
	if not t.is_empty():
		var god: Dictionary = t["god"]
		if not god.get("myths", []).is_empty():
			body += "[b]A tale of %s that the monks connect to it[/b]\n%s\n\n" % [god["name"], _pick(r, god["myths"])]
		if t["rival_god"] != "":
			body += "[b]A rival claim[/b]\nThe sect of %s says it was stolen from them. They say it every year, loudly, at the market.\n\n" % t["rival_god"]
	body += "[i]Kneel on a prayer cushion at dawn to receive its blessing. Right-click it to pray.[/i]"
	return {"title": focus["name"].capitalize() if focus["name"].begins_with("the ") else focus["name"],
		"sub": "The Sacred Focus of the %s" % focus["hall"], "body": body}


static func _bond(t: Dictionary, focus: Dictionary, r: RandomNumberGenerator) -> String:
	if t.is_empty():
		return "The founders built the whole temple around it, and nobody remembers why."
	var god: Dictionary = t["god"]
	var opts := [
		"%s, %s of %s, is honoured here through it. The monks say the god's attention is strongest before it." % [god["name"], god["rank"].to_lower(), " and ".join(god["domains"])],
		"The temple exists to keep it. Everything else, the dorms, the kitchens, the very great deal of dust, is a way of staying near enough to look after it.",
		"The monks here make their offerings of %s to %s through it, because the god is %s and prefers it that way." % [" and ".join(god["offerings"]), god["name"], god["temperament"]]]
	return _pick(r, opts)


static func temple_page(t: Dictionary, focus: Dictionary) -> Dictionary:
	if t.is_empty():
		return {"title": "The Mountain Temple", "sub": "an old and humble place",
			"body": "No records survive of who built this temple or why. The monks preserve it from habit. The altar holds %s." % focus["name"]}
	var god: Dictionary = t["god"]
	var s := "[b]The god[/b]\n[b]%s[/b], %s\n%s, %s. %s. The god is %s.\n\n" % [god["name"], god["title"], god["rank"], "god of " + " and ".join(god["domains"]), god["form_desc"], god["temperament"]]
	s += "[b]Pleased by[/b] %s.\n[b]Offended by[/b] %s.\n[b]Offerings[/b] %s.\n" % [", ".join(god["virtues"]), ", ".join(god["taboos"].map(func(x): return x["text"])), ", ".join(god["offerings"])]
	var sc: Dictionary = god["sacred"]
	s += "[b]Sacred to the god[/b] the %s, the colour %s, the number %d, %s, %s, %s.\n\n" % [sc["animal"], sc["colour"], sc["number"], sc["plant"], sc["season"], sc["time"]]
	if god.get("mortal_life", "") != "":
		s += "[b]In life, the god[/b] %s\n\n" % god["mortal_life"]
	if not god.get("relations", []).is_empty():
		s += "[b]Among the gods[/b]\n"
		for rel in god["relations"]:
			s += "  %s: %s\n" % [rel["kind"].capitalize(), rel["name"]]
		s += "\n"
	if not god.get("myths", []).is_empty():
		s += "[b]Tales told in the temple[/b]\n"
		for m in god["myths"]:
			s += "  %s\n" % m
		s += "\n"
	s += "[b]The Precepts[/b]\n"
	for p in t["precepts"]:
		s += "  \"%s\"\n" % p
	s += "\n[b]Holy days[/b]\n"
	for h in t["festivals"]:
		s += "  Day %d, %s: %s\n" % [h["day"], h["name"], h["rite"]]
	s += "\n[b]The place[/b]\n"
	if not t["layout"].is_empty():
		s += "It stands on %s, %s. Water comes from %s.\n" % [t["layout"]["site_name"], t["condition"], t["layout"]["water_source"]]
		var notes: Array = t["layout"]["feng_shui"]["notes"]
		if not notes.is_empty():
			s += "Feng shui: %s\n" % " ".join(notes.slice(0, 3))
	s += "\n[b]History[/b]\n"
	for h in t["history"]:
		s += "  %s\n" % h
	if t.get("hearth_spirit", "") != "":
		s += "  The kitchen keeps a small shrine to %s, a hearth spirit, and nobody remembers why.\n" % t["hearth_spirit"]
	s += "\n[b]At the altar[/b]\n%s: %s\n" % [focus["hall"], focus["name"]]
	s += "[i]Click the altar to read its full story.[/i]"
	return {"title": "The Temple of %s" % god["name"], "sub": "%s · %s" % [god["title"], t["condition"]], "body": s}
