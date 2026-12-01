extends RefCounted
## The spotlight director (systems-map.md §24b, npc-minds.md §10).
##
## Every feed entry gets an interest score from what it is about (a duel beats a spilled bowl).
## Highlights are offered to the viewer as a toast with a "Watch" link. With the auto-director
## on, the camera cuts between them like a nature documentary, and between highlights it drifts
## to whoever is doing something characteristic ("Meanwhile...").

const MIN_HOLD := 6.0          # real seconds a shot is held before a cut is allowed
const QUIET_CUT := 14.0        # real seconds without highlights before a "meanwhile" shot
const HIGHLIGHT := 0.55        # score worth a toast

## Score by keyword. First match wins, so put the specific phrases first.
const RULES := [
	["comes through the Mountain Gate", 1.0, "A beast at the gate!"],
	["is slain", 0.95, "The beast falls"],
	["The duel begins", 0.95, "A duel begins"],
	["wins the duel", 0.9, "The duel is decided"],
	["is Down", 0.85, "Someone is down"],
	["takes ", 0.9, "A theft in progress"],
	["sees ", 0.8, "Someone saw something"],
	["challenges", 0.85, "A challenge is issued"],
	["hides the", 0.75, "Something is hidden"],
	["is gone", 0.8, "Something is missing"],
	["LOST notice", 0.6, "A LOST notice goes up"],
	["prints", 0.55, "Footprints in the dust"],
	["hears from", 0.6, "Gossip reaches the victim"],
	["decides", 0.7, "A dark decision"],
	["start sparring", 0.5, "Sparring in the yard"],
	["spills", 0.55, "Congee disaster"],
	["laughs at", 0.55, "Mockery at breakfast"],
	["praises", 0.6, "Praise at supper"],
	["become friends", 0.5, "A new friendship"],
	["cold shoulder", 0.45, "A cold shoulder"],
	["finds", 0.45, "Seat trouble"],
	["never shows up", 0.6, "A no-show"],
	["napped instead", 0.35, "Slacking"],
	["Tea with", 0.5, "A gathering"],
]

var sim
var auto := false
var shot_target = null        # Node2D the camera is on
var shot_age := 999.0
var shot_score := 0.0
var quiet := 0.0
var user_hold := 0.0          # the viewer grabbed the camera: back off for a while
var caption := ""


static func score(text: String) -> Array:
	for r in RULES:
		if text.contains(r[0]):
			return [float(r[1]), String(r[2])]
	return [0.15, ""]


## Called for every feed entry the viewer is allowed to see.
func on_entry(entry: Dictionary) -> void:
	var sc := score(entry["text"])
	entry["interest"] = sc[0]
	if float(sc[0]) < HIGHLIGHT:
		return
	var subject = subject_of(entry)
	if sc[1] != "" and sim.ui != null:
		sim.ui.director_highlight(entry, sc[1], auto)
	if auto and subject != null:
		if shot_age >= MIN_HOLD or float(sc[0]) > shot_score + 0.2:
			_cut(subject, float(sc[0]), sc[1])
	quiet = 0.0


func subject_of(entry: Dictionary):
	var ids: Array = entry.get("ids", [])
	if not ids.is_empty() and sim.by_id.has(ids[0]):
		return sim.by_id[ids[0]]
	var b = sim.combat.beast if sim.combat != null else null
	if b != null and is_instance_valid(b):
		return b
	return null


func _cut(target, sc: float, why: String) -> void:
	shot_target = target
	shot_age = 0.0
	shot_score = sc
	caption = why


func update(delta: float) -> void:
	shot_age += delta
	quiet += delta
	if user_hold > 0.0:
		user_hold -= delta
	if not auto:
		return
	if shot_target != null and not is_instance_valid(shot_target):
		shot_target = null
	shot_score = maxf(0.0, shot_score - delta * 0.04)
	if quiet >= QUIET_CUT and shot_age >= MIN_HOLD:
		_meanwhile()
		quiet = 0.0


## Between highlights, find someone doing something that shows who they are.
func _meanwhile() -> void:
	var options: Array = []
	for d in sim.cast:
		if d.asleep or d.is_down() or d == shot_target:
			continue
		if not sim.all_seeing and d.goal_key in ["steal", "hide_loot"]:
			continue    # the fair view must not give a schemer away
		var w := 1.0
		if d.activity in ["chat", "eat", "train", "fight", "steal", "hide", "watch", "gather"]:
			w = 3.0
		elif d.activity in ["nap", "sit", "pray", "dust", "cook"]:
			w = 2.0
		elif d.activity == "":
			w = 0.6
		options.append([w, d])
	if options.is_empty():
		return
	var total := 0.0
	for o in options:
		total += float(o[0])
	var pick := randf() * total
	for o in options:
		pick -= float(o[0])
		if pick <= 0.0:
			var d = o[1]
			var doing: String = d.goal_text
			if not sim.all_seeing and d.cover_text != "":
				doing = d.cover_text
			_cut(d, 0.2, "Meanwhile, %s: %s" % [d.short_name(), doing.to_lower()])
			if sim.ui != null:
				sim.ui.director_caption(caption)
			return


func camera_target():
	if not auto or user_hold > 0.0:
		return null
	if shot_target != null and is_instance_valid(shot_target):
		return shot_target
	return null
