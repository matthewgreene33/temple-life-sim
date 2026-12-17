extends RefCounted
## The choices made on the New Game screen, handed to the Season scene (main.gd) through statics,
## the same way main.gd's _next_seed survives reload_current_scene().
##
## While `active` is false (tests, or running scenes/main.tscn directly) nothing here is read and
## a Season generates exactly as it always has.
##
## Hand-made characters from the character maker live in user://characters.json so they are kept
## between runs; the ones ticked for this game are copied into `characters`.

const LIBRARY_PATH := "user://characters.json"
const SWORD_LIBRARY_PATH := "user://swords.json"   # hand-made swords from the sword maker

## Temple size: scales how many blocks of land the temple grows from (temple_layout.gd).
const SIZES := {
	"small": {"name": "Small", "scale": 0.8, "desc": "A hermitage: tight courtyards, few halls."},
	"medium": {"name": "Medium", "scale": 1.0, "desc": "An ordinary mountain temple."},
	"large": {"name": "Large", "scale": 1.4, "desc": "A great monastery with room to wander."},
}
const MIN_DISCIPLES := 4    # cook, incense keeper and at least two outer disciples (one old grudge needs two)
const MAX_DISCIPLES := 14   # two dormitories of eight beds, one kept free for the newcomer
const MAX_ELDERS := 4       # the Elders' Court has four cells (the Prior sleeps apart)
const MAX_HISTORY_YEARS := 100

## Roles a hand-made character can take. "rank" is what progression.gd reads.
const ROLES := {
	"outer": {"name": "Outer disciple", "role": "outer", "rank": "Outer disciple"},
	"inner": {"name": "Inner disciple", "role": "outer", "rank": "Inner disciple"},
	"core": {"name": "Core disciple", "role": "outer", "rank": "Core disciple"},
	"cook": {"name": "Cook", "role": "cook", "rank": "Inner disciple"},
	"incense": {"name": "Incense keeper", "role": "incense", "rank": "Inner disciple"},
	"elder": {"name": "Elder", "role": "elder", "rank": "Elder"},
	"prior": {"name": "Prior", "role": "prior", "rank": "Elder"},
}

static var active := false
static var season_seed := 0          # 0 = random
static var temple_size := "medium"
static var disciples := -1           # -1 = as the temple's fate decides (the old fixed cast)
static var elders := -1              # extra Elders beyond the Prior; -1 = random 0-3
static var history_years := 0
static var characters: Array = []    # hand-made characters for this game (see blank_character())
static var play_as := -1             # index into characters of the one the player plays, or -1
static var start_watch := false
static var playable_elder_start := true
static var swords: Array = []        # hand-made swords for this game: they wait on the weapon rack
static var monsters: Array = []      # Monster Builder monsters for this game (custom_monsters.gd specs): they come first, in order


static func reset() -> void:
	active = false
	season_seed = 0
	temple_size = "medium"
	disciples = -1
	elders = -1
	history_years = 0
	characters = []
	play_as = -1
	start_watch = false
	playable_elder_start = true
	swords = []
	monsters = []


static func size_scale() -> float:
	return float(SIZES.get(temple_size, SIZES["medium"])["scale"])


static func to_dict() -> Dictionary:
	return {"active": active, "season_seed": season_seed, "temple_size": temple_size, "disciples": disciples,
		"elders": elders, "history_years": history_years, "characters": characters.duplicate(true),
		"play_as": play_as, "start_watch": start_watch, "swords": swords.duplicate(true), "monsters": monsters.duplicate(true),
		"playable_elder_start": playable_elder_start}


static func from_dict(d: Dictionary) -> void:
	reset()
	active = bool(d.get("active", true))
	season_seed = int(d.get("season_seed", 0))
	temple_size = str(d.get("temple_size", "medium"))
	if not SIZES.has(temple_size):
		temple_size = "medium"
	disciples = int(d.get("disciples", -1))
	elders = int(d.get("elders", -1))
	history_years = clampi(int(d.get("history_years", 0)), 0, MAX_HISTORY_YEARS)
	for c in d.get("characters", []):
		if c is Dictionary:
			characters.append(normalised(c))
	play_as = int(d.get("play_as", -1))
	if play_as >= characters.size():
		play_as = -1
	start_watch = bool(d.get("start_watch", false))
	# Older Seasons replay the same outer-disciple start they originally used.
	playable_elder_start = bool(d.get("playable_elder_start", false))
	for s in d.get("swords", []):
		if s is Dictionary:
			swords.append(s)
	for m in d.get("monsters", []):
		if m is Dictionary:
			monsters.append(m)


## Characters placed in the cast (the one the player plays arrives separately, as the newcomer).
static func cast_characters() -> Array:
	var out: Array = []
	for i in characters.size():
		if i != play_as:
			out.append(characters[i])
	return out


static func player_character() -> Dictionary:
	if play_as >= 0 and play_as < characters.size():
		return characters[play_as]
	return {}


static func player_is_elder() -> bool:
	return active and playable_elder_start and player_character().get("role", "") == "elder"


## How many outer disciples and extra Elders this Season's cast needs, before any random roll.
## Returns {} when the old fixed cast should be used.
static func cast_plan() -> Dictionary:
	if not active:
		return {}
	var custom := cast_characters()
	var need_elders := 0
	var need_outers := 0
	for c in custom:
		match str(c.get("role", "outer")):
			"elder":
				need_elders += 1
			"outer", "inner", "core":
				need_outers += 1
	if disciples < 0 and elders < 0 and need_elders == 0 and need_outers == 0:
		return {}
	return {"disciples": disciples, "elders": elders, "need_elders": mini(need_elders, MAX_ELDERS),
		"need_outers": mini(need_outers, MAX_DISCIPLES - 2)}


# ---------------------------------------------------------------- hand-made characters

static func blank_character() -> Dictionary:
	return {
		"surname": "", "given_name": "", "sister": false, "age": 17, "role": "outer",
		"home": "", "quirks": [], "coping": "", "backstory": "", "fighting": 0.25, "blade": false,
		"traits": {},   # only the traits the player set; the rest are rolled
		"look": {"shape": "average", "skin": "warm", "eye": "dark", "face": "plain", "hair": "topknot",
			"hair_col": "black", "beard": "", "sash": "hall_indigo"},
	}


static func normalised(c: Dictionary) -> Dictionary:
	var out := blank_character()
	for k in c.keys():
		if out.has(k):
			out[k] = c[k]
	if not ROLES.has(str(out["role"])):
		out["role"] = "outer"
	out["age"] = clampi(int(out["age"]), 12, 99)
	out["fighting"] = clampf(float(out["fighting"]), 0.0, 1.0)
	var look: Dictionary = blank_character()["look"]
	if c.get("look") is Dictionary:
		for k in c["look"].keys():
			look[k] = c["look"][k]
	out["look"] = look
	if not (out["traits"] is Dictionary):
		out["traits"] = {}
	if not (out["quirks"] is Array):
		out["quirks"] = []
	return out


static func load_library() -> Array:
	if not FileAccess.file_exists(LIBRARY_PATH):
		return []
	var f := FileAccess.open(LIBRARY_PATH, FileAccess.READ)
	if f == null:
		return []
	var parsed = JSON.parse_string(f.get_as_text())
	if not (parsed is Array):
		push_warning("characters.json could not be read; keeping it as characters.json.bad")
		DirAccess.rename_absolute(ProjectSettings.globalize_path(LIBRARY_PATH), ProjectSettings.globalize_path(LIBRARY_PATH + ".bad"))
		return []
	var out: Array = []
	for c in parsed:
		if c is Dictionary:
			out.append(normalised(c))
	return out


static func save_library(lib: Array) -> void:
	var f := FileAccess.open(LIBRARY_PATH, FileAccess.WRITE)
	if f == null:
		push_warning("could not write %s" % LIBRARY_PATH)
		return
	f.store_string(JSON.stringify(lib, "\t"))


static func load_swords() -> Array:
	if not FileAccess.file_exists(SWORD_LIBRARY_PATH):
		return []
	var f := FileAccess.open(SWORD_LIBRARY_PATH, FileAccess.READ)
	if f == null:
		return []
	var parsed = JSON.parse_string(f.get_as_text())
	if not (parsed is Array):
		return []
	return parsed.filter(func(s): return s is Dictionary)


static func save_swords(lib: Array) -> void:
	var f := FileAccess.open(SWORD_LIBRARY_PATH, FileAccess.WRITE)
	if f == null:
		push_warning("could not write %s" % SWORD_LIBRARY_PATH)
		return
	f.store_string(JSON.stringify(lib, "\t"))
