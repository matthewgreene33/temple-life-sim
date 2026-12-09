extends RefCounted
## The temple's instruments. All Chinese; each has its own sound font (instrument_synth.gd builds
## one in code, or drop a real .sf2 in user://soundfonts/<id>.sf2).
##
##   held     carried in the hands (or a sleeve, for the flutes) and played anywhere, even walking
##   dragged  too big to carry: drag it along behind you and play it where it stands
##
## lo/hi is the playable range: notes outside it are folded in by octaves.
## loud: how far it carries (tiles) and how much it wakes sleepers.

const Synth = preload("res://scripts/music/instrument_synth.gd")
const SoundFont = preload("res://scripts/music/sound_font.gd")

const LIST := {
	"dizi": {"name": "dizi", "han": "笛子", "what": "a bamboo flute with a buzzing membrane", "held": true, "small": true,
		"lo": 67, "hi": 96, "loud": 9, "vibrato": 0.006, "ornament": "grace", "colour": Color(0.78, 0.66, 0.38),
		"voice": {"kind": "wind", "lo": 67, "hi": 96, "harmonics": [1.0, 0.45, 0.28, 0.12, 0.1, 0.06, 0.05], "breath": 0.07, "chiff": 0.35, "attack": 0.04, "formant": 3200.0, "release": 0.1}},
	"xiao": {"name": "xiao", "han": "箫", "what": "an end-blown flute, soft and breathy", "held": true, "small": true,
		"lo": 55, "hi": 84, "loud": 6, "vibrato": 0.004, "ornament": "grace", "colour": Color(0.62, 0.5, 0.28),
		"voice": {"kind": "wind", "lo": 55, "hi": 84, "harmonics": [1.0, 0.18, 0.06, 0.03], "breath": 0.12, "chiff": 0.25, "attack": 0.09, "release": 0.18, "gain_db": -2.0}},
	"erhu": {"name": "erhu", "han": "二胡", "what": "a two-stringed fiddle with a snakeskin drum", "held": true,
		"lo": 62, "hi": 93, "loud": 8, "vibrato": 0.012, "ornament": "slide", "colour": Color(0.42, 0.2, 0.1),
		"voice": {"kind": "wind", "lo": 62, "hi": 93, "harmonics": [0.6, 0.2], "saw": 1.0, "saw_slope": 1.1, "formant": 1300.0, "breath": 0.03, "chiff": 0.08, "attack": 0.09, "release": 0.2}},
	"pipa": {"name": "pipa", "han": "琵琶", "what": "a pear-shaped lute, bright and quick", "held": true,
		"lo": 45, "hi": 88, "loud": 8, "ornament": "tremolo", "colour": Color(0.72, 0.45, 0.2),
		"voice": {"kind": "pluck", "lo": 45, "hi": 88, "decay": 1.3, "bright": 0.75, "release": 0.35}},
	"ruan": {"name": "ruan", "han": "阮", "what": "a round moon lute with a mellow voice", "held": true,
		"lo": 40, "hi": 79, "loud": 7, "colour": Color(0.55, 0.32, 0.16),
		"voice": {"kind": "pluck", "lo": 40, "hi": 79, "decay": 1.9, "bright": 0.45, "release": 0.5}},
	"suona": {"name": "suona", "han": "唢呐", "what": "a double-reed horn, LOUD, for weddings and funerals", "held": true,
		"lo": 62, "hi": 91, "loud": 16, "vibrato": 0.008, "ornament": "grace", "colour": Color(0.85, 0.7, 0.3),
		"voice": {"kind": "wind", "lo": 62, "hi": 91, "harmonics": [0.8, 0.6, 0.5], "saw": 1.0, "saw_slope": 0.65, "formant": 2200.0, "breath": 0.04, "chiff": 0.15, "attack": 0.03, "release": 0.08, "gain_db": 2.0}},
	"sheng": {"name": "sheng", "han": "笙", "what": "a mouth organ of bamboo pipes that plays chords", "held": true,
		"lo": 55, "hi": 86, "loud": 8, "chord": [7], "colour": Color(0.66, 0.56, 0.32),
		"voice": {"kind": "wind", "lo": 55, "hi": 86, "harmonics": [1.0, 0.55, 0.4, 0.3, 0.2, 0.12, 0.08], "breath": 0.03, "chiff": 0.05, "attack": 0.07, "release": 0.12, "gain_db": -3.0}},
	"bangu": {"name": "bangu", "han": "板鼓", "what": "a small, sharp drum that leads an opera band", "held": true, "perc": true,
		"lo": 36, "hi": 81, "loud": 10, "colour": Color(0.5, 0.18, 0.12),
		"voice": {"kind": "drum", "low_hz": 240.0, "high_hz": 520.0}},
	"muyu": {"name": "wooden fish", "han": "木鱼", "what": "a hollow wooden fish that keeps time for chanting", "held": true, "small": true, "perc": true,
		"lo": 36, "hi": 81, "loud": 7, "colour": Color(0.62, 0.28, 0.14),
		"voice": {"kind": "block", "low_hz": 520.0}},
	"guqin": {"name": "guqin", "han": "古琴", "what": "the seven-string zither of scholars, deep and quiet", "held": false,
		"lo": 36, "hi": 77, "loud": 5, "ornament": "slide", "colour": Color(0.28, 0.16, 0.1),
		"voice": {"kind": "pluck", "lo": 36, "hi": 77, "decay": 3.0, "bright": 0.2, "release": 1.2, "gain_db": -1.0}},
	"guzheng": {"name": "guzheng", "han": "古筝", "what": "a long zither of twenty-one strings", "held": false,
		"lo": 43, "hi": 91, "loud": 8, "ornament": "glissando", "colour": Color(0.6, 0.36, 0.16),
		"voice": {"kind": "pluck", "lo": 43, "hi": 91, "decay": 2.3, "bright": 0.6, "release": 0.9}},
	"yangqin": {"name": "yangqin", "han": "扬琴", "what": "a hammered dulcimer, struck with bamboo beaters", "held": false,
		"lo": 48, "hi": 89, "loud": 8, "ornament": "tremolo", "colour": Color(0.5, 0.3, 0.14),
		"voice": {"kind": "pluck", "lo": 48, "hi": 89, "decay": 1.8, "bright": 0.85, "double": true, "release": 0.7}},
	"bianzhong": {"name": "bianzhong", "han": "编钟", "what": "a frame of bronze bells, each sounding two notes", "held": false,
		"lo": 48, "hi": 84, "loud": 12, "colour": Color(0.4, 0.55, 0.42),
		"voice": {"kind": "bell", "lo": 48, "hi": 84, "decay": 2.4}},
	"tanggu": {"name": "hall drum", "han": "堂鼓", "what": "a big barrel drum on a stand", "held": false, "perc": true,
		"lo": 36, "hi": 81, "loud": 14, "colour": Color(0.62, 0.12, 0.08),
		"voice": {"kind": "drum", "low_hz": 62.0, "high_hz": 150.0, "gain_db": 1.0}},
	"luo": {"name": "gong", "han": "锣", "what": "a bronze gong hung in a frame", "held": false, "perc": true,
		"lo": 36, "hi": 81, "loud": 14, "colour": Color(0.78, 0.62, 0.25),
		"voice": {"kind": "gong", "low_hz": 110.0, "high_hz": 330.0}},
}

## Where the temple keeps its instruments at the start of a Season: [instrument, rooms to try].
const STARTING := [
	["guqin", ["scripture_hall", "prior_quarters", "elders_court"]],
	["guzheng", ["refectory", "buddha_hall"]],
	["yangqin", ["refectory", "east_dorm"]],
	["bianzhong", ["buddha_hall"]],
	["tanggu", ["training_yard", "buddha_hall"]],
	["luo", ["buddha_hall", "training_yard"]],
	["muyu", ["buddha_hall"]],
	["erhu", ["west_dorm"]],
	["pipa", ["east_dorm"]],
	["ruan", ["west_dorm", "east_dorm"]],
	["sheng", ["refectory"]],
	["suona", ["woodshed"]],
	["bangu", ["woodshed", "training_yard"]],
]

static var _fonts := {}


static func info(id: String) -> Dictionary:
	return LIST.get(id, LIST["dizi"])


static func is_perc(id: String) -> bool:
	return bool(info(id).get("perc", false))


static func centre(id: String) -> float:
	var i := info(id)
	return (float(i["lo"]) + float(i["hi"])) * 0.5


## Folds a note into the instrument's range by octaves.
static func fold(id: String, note: int) -> int:
	var i := info(id)
	if bool(i.get("perc", false)):
		return note
	var lo: int = int(i["lo"])
	var hi: int = int(i["hi"])
	while note < lo:
		note += 12
	while note > hi:
		note -= 12
	return note


## The instrument's sound font: a real .sf2 if one has been dropped in, else the built-in voice.
static func font(id: String):
	if _fonts.has(id):
		return _fonts[id]
	var f = null
	for dir in ["user://soundfonts/", "res://assets/soundfonts/"]:
		var p: String = dir + id + ".sf2"
		if FileAccess.file_exists(p):
			f = SoundFont.from_sf2(p)
			if f != null:
				break
	if f == null:
		f = Synth.font_for(id, info(id)["voice"])
	elif is_perc(id):
		f.pitch_range = Vector2(0.7, 1.5)   # a drum or block from a SoundFont: low and high strokes, not a melody
	_fonts[id] = f
	return f


## Forget loaded fonts (after the player drops new .sf2 files in).
static func reload_fonts() -> void:
	_fonts.clear()


static func label(id: String) -> String:
	var i := info(id)
	return "%s %s" % [i["name"], i["han"]]


# ---------------------------------------------------------------- pictures

## Draws an instrument centred on `at`, for the ground and the hands.
static func draw(ci: CanvasItem, id: String, at: Vector2, angle := 0.0) -> void:
	var i := info(id)
	var c: Color = i["colour"]
	var dark := c.darkened(0.45)
	var dir := Vector2(cos(angle), sin(angle))
	var side := Vector2(-dir.y, dir.x)
	match id:
		"dizi", "xiao":
			var l := 9.0 if id == "dizi" else 11.0
			ci.draw_line(at - dir * l, at + dir * l, c, 2.0)
			for k in 4:
				ci.draw_circle(at - dir * (l * 0.4) + dir * k * 3.0, 0.6, dark)
		"erhu":
			ci.draw_line(at - side * 10.0, at + side * 8.0, dark, 1.5)
			ci.draw_rect(Rect2(at + side * 7.0 - Vector2(3, 2), Vector2(6, 4)), c)
			ci.draw_line(at - dir * 6.0 + side * 2.0, at + dir * 6.0 + side * 5.0, Color(0.85, 0.8, 0.65), 1.0)
		"pipa", "ruan":
			if id == "pipa":
				var pts := PackedVector2Array([at + Vector2(0, -9), at + Vector2(5, 1), at + Vector2(4, 6), at + Vector2(-4, 6), at + Vector2(-5, 1)])
				ci.draw_colored_polygon(pts, c)
			else:
				ci.draw_circle(at + Vector2(0, 3), 5.0, c)
				ci.draw_line(at + Vector2(0, -2), at + Vector2(0, -10), dark, 2.0)
			ci.draw_line(at + Vector2(0, -9), at + Vector2(0, 5), dark, 0.8)
		"suona":
			ci.draw_line(at - dir * 7.0, at + dir * 5.0, c.darkened(0.2), 2.0)
			ci.draw_colored_polygon(PackedVector2Array([at + dir * 4.0 + side * 1.5, at + dir * 9.0 + side * 4.0, at + dir * 9.0 - side * 4.0, at + dir * 4.0 - side * 1.5]), c)
		"sheng":
			for k in 5:
				ci.draw_line(at + Vector2(-4 + k * 2, 3), at + Vector2(-4 + k * 2, -5 - (k % 3) * 2), c, 1.5)
			ci.draw_circle(at + Vector2(0, 4), 3.0, dark)
		"bangu":
			ci.draw_circle(at, 4.0, c)
			ci.draw_circle(at, 2.0, Color(0.15, 0.1, 0.08))
		"muyu":
			ci.draw_circle(at, 4.5, c)
			ci.draw_line(at + Vector2(-3, 0), at + Vector2(3, 0), dark, 1.0)
		"guqin", "guzheng", "yangqin":
			var w := 26.0 if id != "yangqin" else 18.0
			var h := 6.0 if id != "yangqin" else 9.0
			if id == "yangqin":
				ci.draw_colored_polygon(PackedVector2Array([at + Vector2(-w * 0.5, h * 0.5), at + Vector2(w * 0.5, h * 0.5), at + Vector2(w * 0.35, -h * 0.5), at + Vector2(-w * 0.35, -h * 0.5)]), c)
			else:
				ci.draw_rect(Rect2(at - Vector2(w * 0.5, h * 0.5), Vector2(w, h)), c)
			var strings := 7 if id == "guqin" else 5
			for k in strings:
				var y := at.y - h * 0.5 + (k + 0.5) * h / strings
				ci.draw_line(Vector2(at.x - w * 0.45, y), Vector2(at.x + w * 0.45, y), Color(0.92, 0.88, 0.75, 0.8), 0.5)
			if id == "guzheng":
				for k in 6:
					ci.draw_circle(Vector2(at.x - 8 + k * 3.5, at.y - 2 + (k % 3) * 2), 0.8, Color(0.95, 0.9, 0.8))
			ci.draw_rect(Rect2(at - Vector2(w * 0.5, h * 0.5), Vector2(w, h)), dark, false, 1.0)
		"bianzhong":
			ci.draw_line(at + Vector2(-13, -10), at + Vector2(13, -10), Color(0.35, 0.18, 0.1), 2.5)
			ci.draw_line(at + Vector2(-12, -10), at + Vector2(-12, 7), Color(0.35, 0.18, 0.1), 2.0)
			ci.draw_line(at + Vector2(12, -10), at + Vector2(12, 7), Color(0.35, 0.18, 0.1), 2.0)
			for k in 5:
				var bx := -8.0 + k * 4.0
				var bh := 7.0 - absf(k - 2) * 1.0
				ci.draw_colored_polygon(PackedVector2Array([at + Vector2(bx - 1.2, -9), at + Vector2(bx + 1.2, -9), at + Vector2(bx + 1.8, -9 + bh), at + Vector2(bx - 1.8, -9 + bh)]), c)
		"tanggu":
			ci.draw_rect(Rect2(at + Vector2(-7, -3), Vector2(14, 10)), c)
			ci.draw_circle(at + Vector2(0, -3), 7.0, Color(0.88, 0.8, 0.62))
			ci.draw_arc(at + Vector2(0, -3), 7.0, 0, TAU, 20, dark, 1.0)
			ci.draw_line(at + Vector2(-6, 7), at + Vector2(-8, 11), Color(0.3, 0.16, 0.08), 1.5)
			ci.draw_line(at + Vector2(6, 7), at + Vector2(8, 11), Color(0.3, 0.16, 0.08), 1.5)
		"luo":
			ci.draw_line(at + Vector2(-9, -11), at + Vector2(9, -11), Color(0.35, 0.18, 0.1), 2.0)
			ci.draw_line(at + Vector2(-9, -11), at + Vector2(-9, 9), Color(0.35, 0.18, 0.1), 2.0)
			ci.draw_line(at + Vector2(9, -11), at + Vector2(9, 9), Color(0.35, 0.18, 0.1), 2.0)
			ci.draw_circle(at + Vector2(0, -1), 7.0, c)
			ci.draw_circle(at + Vector2(0, -1), 2.5, c.lightened(0.25))
		_:
			ci.draw_rect(Rect2(at - Vector2(3, 3), Vector2(6, 6)), c)
