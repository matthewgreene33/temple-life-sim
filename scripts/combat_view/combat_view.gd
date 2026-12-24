extends CanvasLayer
## The cinematic combat view: zoom in on a duel, a spar or a beast fight and watch it move by move.
##
## It is only a presentation layer over combat.gd, which reports every blow through its `blow`
## signal. Blows are queued as beats: each beat plays the attacker's attack animation (the shared
## disciple strikes or the beast body's attack), then a pixelfx hit effect, a floating wound word
## and a line of commentary. While watching, time slows so the sim's exchanges come at the pace
## the beats are told; outside the view the same beats play at once, so fights look alive anywhere.
##
## How you get in: a "Watch" alert when a duel or beast fight starts (in watch mode, or in play
## mode only if your character can see it), "Watch the fight" in the right-click menu, or W while
## a fighter is selected. Esc leaves.
##
## main.gd hooks: _ready (create, connect combat.blow), speed() (slow time), and play_mode's
## update_camera (zoom and frame the fighters) and context menu.

const HitFX = preload("res://scripts/combat_view/hit_fx.gd")
const Commentary = preload("res://scripts/combat_view/commentary.gd")
const SpectatorStage = preload("res://scripts/combat_view/spectator_stage.gd")
const TempleMap = preload("res://scripts/temple_map.gd")
const Style = preload("res://scripts/ui/ui_style.gd")

const SLOW_SPEED := 0.4         # game minutes per real second while watching (one blow ~2.5 s)
const BEAT_GAP := 2.0           # seconds between beats while watching: half the old pace
const IMPACT_DELAY := 0.22      # attack wind-up before the hit lands
const ZOOM := 3.6
const OUTRO := 3.0              # seconds the result stays up before the view closes
const MAX_IDLE_QUEUE := 4

var sim
var active := false
var focus = null                # a fight dictionary from combat.fights, or "beast"
var fighters: Array = []        # [left, right] for the name plates
var queue: Array = []           # beats waiting to be shown
var offered := {}               # fight key -> true, so each fight is offered once
var rng := RandomNumberGenerator.new()   # presentation only: never the sim's rng
var lines: Array = []
var _gap := 0.0
var _pending: Array = []        # [time_left, beat] impacts waiting on the wind-up
var _outro := -1.0
var _result := ""
var _saved_zoom := Vector2.ONE
var _beats_shown := 0
var _cam_target := Vector2.ZERO
var stage: Node = null          # spectator_stage.gd while watching in the diorama, else null
var _words_layer: Control       # wound words over the staged fighters
var _stage_words: Array = []    # {node, text, col, t, row}

var _root: Control
var _title: Label
var _plates: Array = []         # [{name: Label, bar: ProgressBar, style: Label}] x2
var _log: RichTextLabel
var _bars: Array = []
var _hidden_layers: Array = []  # the HUD layers (season panel, status line...) hidden while watching


func _ready() -> void:
	layer = 6
	rng.seed = 7741
	_build_ui()
	_root.visible = false


# ---------------------------------------------------------------- blows in

func on_blow(info: Dictionary) -> void:
	var key = _key_for(info)
	if key == null:
		return
	if not offered.has(_key_str(key)):
		offered[_key_str(key)] = true
		_offer(key, info)
	var beat := info.duplicate()
	beat["key"] = key
	if active and _same(key, focus):
		queue.append(beat)
	else:
		_present(beat, false)   # out of the view: animate at once, no commentary


func _key_for(info: Dictionary):
	for x in [info["att"], info["def"]]:
		if x != null and is_instance_valid(x) and x.get("beast_name") != null:
			return "beast"
	var f = info["att"].get("fight")
	if f is Dictionary and not f.is_empty():
		return f
	f = info["def"].get("fight")
	if f is Dictionary and not f.is_empty():
		return f
	return null


func _key_str(key) -> String:
	if key is Dictionary:
		return "fight:%d:%d:%s" % [key["a"].get_instance_id(), key["b"].get_instance_id(), str(key.get("event", {}).get("id", key["kind"]))]
	return "beast:%d" % (sim.combat.beast.get_instance_id() if sim.combat.beast != null else 0)


static func _same(a, b) -> bool:
	if a is Dictionary and b is Dictionary:
		return a["a"] == b["a"] and a["b"] == b["b"]
	return typeof(a) == typeof(b) and a == b


## Offer a Watch alert for duels and beast fights (spars are too common to shout about; they
## are in the right-click menu). Only in watch mode, or when the player's character can see it.
func _offer(key, info: Dictionary) -> void:
	if active or sim.ui == null:
		return
	var kind: String = "beast" if key is String else str(key["kind"])
	if kind == "spar":
		return
	var where: Vector2i = info["def"].tile if "tile" in info["def"] else Vector2i(-1, -1)
	if not _player_sees(where):
		return
	var title: String
	if kind == "beast":
		var b = sim.combat.beast
		title = "The %s is fighting in the temple!" % (b.beast_name if b != null else "beast")
	else:
		title = "The duel begins: %s against %s!" % [Commentary.name_of(key["a"]), Commentary.name_of(key["b"])]
	_last_offer = key
	sim.ui.toast("[b]%s[/b]   [url=watchfight:][color=#d8b060]Watch (W)[/color][/url]" % title, 8.0)


var _last_offer = null


func _player_sees(t: Vector2i) -> bool:
	var m = sim.mode
	if m == null or m.watch:
		return true
	if m.knowledge == null or t == Vector2i(-1, -1):
		return false
	return m.knowledge.can_see(t)


## The toast's Watch link, or W: watch the last offered fight (or the selected person's).
func watch_offered() -> void:
	if sim.selected != null and _fight_of(sim.selected) != null:
		watch(sim.selected)
	elif _last_offer != null and _still_on(_last_offer):
		_start(_last_offer)


# ---------------------------------------------------------------- entering and leaving

func _fight_of(d):
	if d == null:
		return null
	if d.get("fight") is Dictionary and not d.fight.is_empty() and sim.combat.fights.has(d.fight):
		return d.fight
	if sim.combat.beast_active() and (d.get("activity") == "fight_beast" or d == sim.combat.beast):
		return "beast"
	return null


func can_watch(d) -> bool:
	return _fight_of(d) != null


func watch(d) -> void:
	var key = _fight_of(d)
	if key != null:
		_start(key)


func _still_on(key) -> bool:
	if key is Dictionary:
		return sim.combat.fights.has(key)
	return sim.combat.beast_active()


func _start(key) -> void:
	if active:
		_stop()
	active = true
	focus = key
	queue.clear()
	lines.clear()
	_pending.clear()
	_outro = -1.0
	_result = ""
	_beats_shown = 0
	_gap = 0.3
	_saved_zoom = sim.camera.zoom
	if key is Dictionary:
		fighters = [key["a"], key["b"]]
		var kind_word: String = {"duel": "DUEL", "spar": "SPARRING"}.get(str(key["kind"]), "FIGHT")
		_title.text = "%s  ·  %s  vs  %s" % [kind_word, Commentary.name_of(key["a"]), Commentary.name_of(key["b"])]
		_say("[i]%s (%s) faces %s (%s).[/i]" % [Commentary.name_of(key["a"]), key["a"].style.get("name", "?"), Commentary.name_of(key["b"]), key["b"].style.get("name", "?")])
	else:
		var b = sim.combat.beast
		fighters = [_nearest_fighter(b), b]
		_title.text = "GREAT BEAST  ·  %s" % b.beast_name
		_say("[i]%s[/i]" % b.title)
	_root.visible = true
	sim.ui.visible = false   # the cinematic view takes the whole screen
	_hidden_layers.clear()
	# The diorama is a CanvasLayer too, and the flat map under it is not drawn while it is up:
	# hiding it with the HUD left a plain grey screen.
	var dv = sim.get("diorama_view")
	if dv != null and not dv.visible:
		dv = null
	for n in sim.find_children("*", "CanvasLayer", true, false):
		if n != self and n != dv and n.visible and n.layer < layer:
			n.visible = false
			_hidden_layers.append(n)
	if dv != null:
		stage = SpectatorStage.new()
		add_child(stage)
		var at: Vector2 = fighters[1].position if fighters[0] == null or key is String else (fighters[0].position + fighters[1].position) * 0.5
		stage.open(sim, dv, at)
		_sync_stage()


## Who is on the diorama stage: the two duellists, or everyone fighting the beast.
func _sync_stage() -> void:
	if stage == null:
		return
	if focus is Dictionary:
		stage.sync([focus["a"]], [focus["b"]])
		return
	var b = sim.combat.beast
	if b == null or not is_instance_valid(b):
		return
	var people: Array = []
	var lb = sim.combat.beast_battle
	if lb != null:
		for f in lb.battle.fighters:
			var n = lb.real.get(f.id)
			if f.kind == "disciple" and n != null and is_instance_valid(n) and (f.alive() or f.out in ["down", "dead"]):
				people.append(n)
	if people.is_empty():
		for d in sim.cast:
			if d.get("activity") == "fight_beast":
				people.append(d)
	if people.size() > 6:
		people.resize(6)
	stage.sync(people, [b])


func _stop() -> void:
	active = false
	focus = null
	_root.visible = false
	if sim.ui != null:
		sim.ui.visible = true
	for n in _hidden_layers:
		if is_instance_valid(n):
			n.visible = true
	_hidden_layers.clear()
	sim.camera.zoom = _saved_zoom
	if stage != null:
		stage.close()
		stage.queue_free()
		stage = null
	_stage_words.clear()
	queue.clear()
	_pending.clear()


func _nearest_fighter(b):
	var best = null
	var bd := INF
	for d in sim.cast:
		if d.get("activity") == "fight_beast" and not d.is_down():
			var dist: float = d.position.distance_to(b.position)
			if dist < bd:
				bd = dist
				best = d
	return best


## main.speed(): time crawls while watching (never faster than the player's own setting).
func speed_override(base: float) -> float:
	if not active or base <= 0.0 or _outro >= 0.0:
		return base
	return minf(base, SLOW_SPEED)


# ---------------------------------------------------------------- per frame

func _process(delta: float) -> void:
	_tick_words(delta)
	for p in _pending.duplicate():
		p[0] -= delta
		if p[0] <= 0.0:
			_pending.erase(p)
			_impact(p[1], true)
	if not active:
		return
	_update_plates()
	_sync_stage()
	if _outro >= 0.0:
		_outro -= delta
		if _outro < 0.0:
			_stop()
		return
	_gap -= delta
	if _gap <= 0.0 and not queue.is_empty():
		_gap = BEAT_GAP
		var beat: Dictionary = queue.pop_front()
		_present(beat, true)
		_beats_shown += 1
		if _beats_shown % 5 == 0:
			var who = fighters[rng.randi() % 2]
			if who != null and is_instance_valid(who) and "style" in who:
				var st := Commentary.stance_line(who, rng)
				if st != "":
					_say("[color=#b8b0a0]%s[/color]" % st)
	if queue.is_empty() and _pending.is_empty() and not _still_on(focus):
		_finish()


func _finish() -> void:
	var a = fighters[0]
	var b = fighters[1]
	if focus is Dictionary:
		var a_out: bool = a.is_down() or a.health() < float(focus["yield_at"])
		var b_out: bool = b.is_down() or b.health() < float(focus["yield_at"])
		if a_out and not b_out:
			_result = "%s wins!" % Commentary.name_of(b)
		elif b_out and not a_out:
			_result = "%s wins!" % Commentary.name_of(a)
		else:
			_result = "A draw. Both too stubborn to fall."
	else:
		var beast = sim.combat.beast
		if beast == null or not is_instance_valid(beast) or beast.state == "slain":
			_result = "The beast is slain!"
		elif beast.state in ["sealed", "tamed", "bargained"]:
			_result = "The beast is %s." % beast.state
		else:
			_result = "The beast flees!"
	_say("[b][color=#ffd890]%s[/color][/b]" % _result)
	_outro = OUTRO


## Show one blow. In the view: attack animation now, impact (fx, wound word, commentary) after
## the wind-up. Outside the view: the animation and a smaller impact, no commentary.
func _present(beat: Dictionary, told: bool) -> void:
	var att = beat["att"]
	var def = beat["def"]
	if att == null or def == null or not is_instance_valid(att) or not is_instance_valid(def):
		return
	if beat.has("skip"):   # a lost turn: no swing, just the word over their head
		if told or _on_screen(att):
			_pending.append([0.0, beat.merged({"told": told})])
		return
	var actor = stage.actor(att) if stage != null else null
	var art = att.get("_art")
	if actor != null:
		actor.strike(beat["move"], rng)
	elif art != null and art.has_method("play_attack"):
		art.play_attack(def, beat["move"], rng)
	elif att.has_method("play_attack"):
		att.play_attack(def, beat["move"])
	if told or (stage == null and _on_screen(def)):
		_pending.append([IMPACT_DELAY, beat.merged({"told": told})])


func _on_screen(n) -> bool:
	var vp: Rect2 = sim.get_viewport().get_visible_rect()
	var p: Vector2 = sim.get_viewport().get_canvas_transform() * n.global_position
	return vp.grow(80).has_point(p)


func _impact(beat: Dictionary, _late: bool) -> void:
	var att = beat["att"]
	var def = beat["def"]
	if def == null or not is_instance_valid(def) or att == null or not is_instance_valid(att):
		return
	var flip: bool = att.position.x > def.position.x
	var at: Vector2 = def.position + Vector2(0, -16)
	var upright := 1.0 / TempleMap.OBLIQUE_Y
	if stage == null:   # the flat map's effects would not show in the diorama
		for fx in fx_for(beat):
			HitFX.spawn(sim, fx, at, flip, upright)
	var wound := ""
	for w in words_for(beat, sim.combat):
		_float_word(def if not w[2] else att, w[0], w[1])
	var def_actor = stage.actor(def) if stage != null else null
	var def_art = def.get("_art")
	if def_actor != null:
		if beat["hit"] and not beat.has("skip"):
			def_actor.hit(float(beat.get("dealt", 0.0)) * 8.0)
	elif def_art != null and def_art.has_method("react_hit") and not beat.has("skip"):
		if beat["hit"]:
			def_art.react_hit(att.position.x, float(beat.get("dealt", 0.0)) * 8.0)
		else:
			def_art.react_miss(att.position.x, str(beat.get("how", "dodge")))
	if beat["hit"] and not beat.has("skip"):
		wound = sim.combat.wound_word(float(beat.get("dealt", 0.0)), str(beat.get("dmg", "")))
	if beat.get("told", false):
		for l in Commentary.lines_for(beat, rng, wound):
			_say(l)
		if beat["hit"] and (beat["move"].get("signature", false) or float(beat.get("dealt", 0.0)) > 0.09):
			_shake = 0.25


const WRESTLE_WORDS := {"grab": "grabbed!", "throw": "thrown!", "lock": "arm locked!", "gouge": "eye gouged!",
	"headbutt": "headbutt!", "trip": "tripped!"}
const SKIP_WORDS := {"dizzy": "dizzy...", "held": "held!", "free": "breaks free!", "winded": "winded...", "stumbles": "stumbles!"}
const HOW_WORDS := {"dodge": "dodged!", "block": "blocked!", "parry": "parried!"}


## The words that float up for a beat, in order: [text, colour, over_attacker]. A skipped turn
## shows over the one who lost it; everything else over the one it happened to.
static func words_for(beat: Dictionary, combat) -> Array:
	var out: Array = []
	if beat.has("skip"):
		out.append([SKIP_WORDS.get(str(beat["skip"]), str(beat["skip"])), Color(0.85, 0.8, 1.0), true])
		return out
	var effect: String = str(beat.get("effect", ""))
	if not beat["hit"]:
		if beat.get("near", false):
			out.append(["near miss!", Color(0.9, 0.9, 0.95), false])
		else:
			out.append([HOW_WORDS.get(str(beat.get("how", "dodge")), "missed!"), Color(0.75, 0.85, 0.95), false])
		return out
	if effect.begins_with("wrestle:"):
		out.append([WRESTLE_WORDS.get(effect.substr(8), "grappled!"), Color(1.0, 0.95, 0.7), false])
	if float(beat.get("dealt", 0.0)) > 0.0 and combat != null:
		out.append([combat.wound_word(float(beat["dealt"]), str(beat.get("dmg", ""))), _dmg_colour(str(beat.get("dmg", ""))), false])
	var limb_word := limb_word_for(beat)
	if limb_word != "":
		out.append([limb_word, Color(1.0, 0.45, 0.35), false])
	return out


## "left arm broken!", "dazed!", "half-blind!" for a blow that crossed an injury threshold.
static func limb_word_for(beat: Dictionary) -> String:
	var ll: String = str(beat.get("limb_line", ""))
	if ll == "":
		return ""
	var broke: bool = ll.contains("break") or ll.contains("cracks") or ll.contains("blinded")
	match str(beat.get("limb", "")):
		"head":
			return "skull cracked!" if broke else "dazed!"
		"eyes":
			return "half-blind!" if broke else "eye swollen!"
		"torso":
			return "ribs broken!" if broke else "winded!"
	var part: String = str(beat.get("part", "limb"))
	return "%s %s!" % [part, "broken" if broke else "hurt"]


## Which pixelfx effects a blow gets: the damage type or element, plus a crit flash for
## signature moves and terrible wounds, a parry clash for near misses.
static func fx_for(beat: Dictionary) -> Array:
	var move: Dictionary = beat["move"]
	if beat.has("skip"):
		return []
	if not beat["hit"]:
		return ["parry"] if beat.get("near", false) or beat.get("how", "") == "parry" else []
	var out: Array = []
	var effect: String = str(beat.get("effect", ""))
	var dmg: String = str(beat.get("dmg", ""))
	var el: String = str(move.get("element", ""))
	if effect == "drain":
		out.append("drain")
	elif effect == "stun" and beat.get("stunned", false):
		out.append("thunder")
	elif move.get("poison", false):
		out.append("poison")
	elif dmg == "burn" or el == "fire":
		out.append("burn")
	elif dmg == "chill" or el == "water":
		out.append("chill")
	elif dmg == "internal":
		out.append("internal")
	elif dmg == "cut":
		out.append("slash" if move.get("blade", false) else ("jade" if el == "wood" else "cut"))
	else:
		out.append("bruise")
	if move.get("signature", false) or float(beat.get("dealt", 0.0)) > 0.09 or beat.get("downed", false):
		out.append("crit")
	return out


static func _dmg_colour(dmg: String) -> Color:
	return {"cut": Color(1.0, 0.55, 0.5), "bruise": Color(1.0, 0.85, 0.6), "internal": Color(0.8, 0.6, 1.0),
		"chill": Color(0.6, 0.85, 1.0), "burn": Color(1.0, 0.6, 0.25)}.get(dmg, Color(1, 1, 1))


var _words := {}   # target instance id -> live FloatWords over it, so words stack, not fuse


func _float_word(over, text: String, col: Color) -> void:
	if over == null or not is_instance_valid(over):
		return
	if stage != null:
		if stage.actor(over) != null:
			var row: int = _stage_words.filter(func(w): return w.node == over).size()
			_stage_words.append({"node": over, "text": text, "col": col, "t": 0.0, "row": row})
			_words_layer.queue_redraw()
		return
	var id: int = over.get_instance_id()
	var live: Array = _words.get(id, []).filter(func(x): return is_instance_valid(x) and not x.is_queued_for_deletion())
	var w := FloatWord.new()
	w.text = text
	w.col = col
	w.position = over.position + Vector2(0, -40 - 13 * live.size())
	w.scale = Vector2(1.0, 1.0 / TempleMap.OBLIQUE_Y)
	w.z_index = 30
	live.append(w)
	_words[id] = live
	sim.add_child(w)


func _tick_words(delta: float) -> void:
	if _stage_words.is_empty():
		return
	for w in _stage_words:
		w.t += delta
	_stage_words = _stage_words.filter(func(w): return w.t < FloatWord.LIFE)
	_words_layer.queue_redraw()


## The same floating words as the flat map's, over each staged fighter's head on screen.
func _draw_stage_words() -> void:
	var cam := stage.dv.rig.camera as Camera3D if stage != null else null
	if cam == null:
		return
	var f := ThemeDB.fallback_font
	var k: float = get_viewport().get_visible_rect().size.x / maxf(1.0, stage.dv.vp.size.x)
	for w in _stage_words:
		var a = stage.actor(w.node)
		if a == null:
			continue
		var head: Vector3 = a.position + Vector3(0, a.head_height, 0)
		if cam.is_position_behind(head):
			continue
		var at: Vector2 = cam.unproject_position(head) * k + Vector2(-120, -8.0 - 24.0 * w.row - 14.0 * w.t)
		var alpha := clampf((FloatWord.LIFE - w.t) / 0.5, 0.0, 1.0)
		_words_layer.draw_string_outline(f, at, w.text, HORIZONTAL_ALIGNMENT_CENTER, 240, 22, 6, Color(0, 0, 0, alpha))
		_words_layer.draw_string(f, at, w.text, HORIZONTAL_ALIGNMENT_CENTER, 240, 22, Color(w.col, alpha))


class FloatWord extends Node2D:
	const LIFE := 2.2
	var text := ""
	var col := Color.WHITE
	var t := 0.0

	func _process(delta: float) -> void:
		t += delta
		position.y -= delta * 9.0
		if t > LIFE:
			queue_free()
		queue_redraw()

	func _draw() -> void:
		var f := ThemeDB.fallback_font
		var a := clampf((LIFE - t) / 0.5, 0.0, 1.0)
		draw_string_outline(f, Vector2(-70, 0), text, HORIZONTAL_ALIGNMENT_CENTER, 140, 12, 4, Color(0, 0, 0, a))
		draw_string(f, Vector2(-70, 0), text, HORIZONTAL_ALIGNMENT_CENTER, 140, 12, Color(col, a))


# ---------------------------------------------------------------- camera (play_mode.update_camera)

var _shake := 0.0


## Returns true while the view drives the camera.
func drive_camera(delta: float) -> bool:
	if not active:
		return false
	var a = fighters[0]
	var b = fighters[1]
	var pts: Array = []
	for x in [a, b]:
		if x != null and is_instance_valid(x):
			pts.append(x.position)
	if pts.is_empty():
		return false
	var c: Vector2 = pts[0] if pts.size() == 1 else (pts[0] + pts[1]) * 0.5
	c += Vector2(0, -18)
	var cam: Camera2D = sim.camera
	var k := minf(1.0, delta * 4.0)
	cam.position = cam.position.lerp(c, k)
	var z := lerpf(cam.zoom.x, ZOOM, k)
	cam.zoom = Vector2(z, z * TempleMap.OBLIQUE_Y)
	if _shake > 0.0:
		_shake -= delta
		cam.position += Vector2(rng.randf_range(-3, 3), rng.randf_range(-2, 2))
	return true


# ---------------------------------------------------------------- input

func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey) or not event.pressed or event.echo:
		return
	if event.keycode == KEY_ESCAPE and active:
		_stop()
		get_viewport().set_input_as_handled()
	elif event.keycode == KEY_W and not active and sim.mode != null and sim.mode.watch:
		# W pans the camera in play mode, so the key works in watch mode only; the alert's link works anywhere.
		if _last_offer != null or (sim.selected != null and can_watch(sim.selected)):
			watch_offered()
			get_viewport().set_input_as_handled()


# ---------------------------------------------------------------- overlay

func _say(text: String) -> void:
	lines.append(text)
	while lines.size() > 4:
		lines.pop_front()
	if _log != null:
		_log.text = "\n".join(PackedStringArray(lines))


func _build_ui() -> void:
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	var vig := ColorRect.new()   # darken the edges so the eye goes to the fighters
	vig.set_anchors_preset(Control.PRESET_FULL_RECT)
	vig.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sh := Shader.new()
	sh.code = """shader_type canvas_item;
void fragment() {
	vec2 q = (UV - vec2(0.5, 0.47)) * vec2(1.25, 1.6);
	float v = smoothstep(0.32, 0.85, length(q));
	COLOR = vec4(0.03, 0.02, 0.02, v * 0.78);
}"""
	var vm := ShaderMaterial.new()
	vm.shader = sh
	vig.material = vm
	_root.add_child(vig)
	for top in [true, false]:   # letterbox bars
		var bar := ColorRect.new()
		bar.color = Color(0, 0, 0, 0.85)
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bar.anchor_right = 1.0
		if top:
			bar.offset_bottom = 70
		else:
			bar.anchor_top = 1.0
			bar.anchor_bottom = 1.0
			bar.offset_top = -120
		_root.add_child(bar)
		_bars.append(bar)
	_title = Label.new()
	_title.anchor_right = 1.0
	_title.offset_top = 6
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.add_theme_font_size_override("font_size", 20)
	_title.add_theme_color_override("font_color", Color(0.96, 0.86, 0.6))
	_root.add_child(_title)
	for i in 2:
		var box := VBoxContainer.new()
		box.offset_top = 32
		box.custom_minimum_size = Vector2(300, 0)
		if i == 0:
			box.offset_left = 24
		else:
			box.anchor_left = 1.0
			box.anchor_right = 1.0
			box.offset_left = -324
			box.offset_right = -24
		var nm := Label.new()
		nm.add_theme_font_size_override("font_size", 14)
		nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT if i == 0 else HORIZONTAL_ALIGNMENT_RIGHT
		var bar := ProgressBar.new()
		bar.max_value = 1.0
		bar.step = 0.001
		bar.show_percentage = false
		bar.custom_minimum_size = Vector2(300, 10)
		var fill := StyleBoxFlat.new()
		fill.bg_color = Color(0.85, 0.22, 0.18)
		bar.add_theme_stylebox_override("fill", fill)
		var bg := StyleBoxFlat.new()
		bg.bg_color = Color(0.2, 0.15, 0.12)
		bar.add_theme_stylebox_override("background", bg)
		box.add_child(nm)
		box.add_child(bar)
		_root.add_child(box)
		_plates.append({"name": nm, "bar": bar})
	_log = RichTextLabel.new()
	_log.bbcode_enabled = true
	_log.scroll_active = false
	_log.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_log.anchor_top = 1.0
	_log.anchor_bottom = 1.0
	_log.anchor_right = 1.0
	_log.offset_top = -112
	_log.offset_left = 40
	_log.offset_right = -40
	_log.offset_bottom = -22
	_log.add_theme_font_size_override("normal_font_size", 15)
	_log.add_theme_font_size_override("bold_font_size", 15)
	_root.add_child(_log)
	var hint := Label.new()
	hint.text = "Esc: leave the fight"
	hint.anchor_top = 1.0
	hint.anchor_bottom = 1.0
	hint.anchor_left = 1.0
	hint.anchor_right = 1.0
	hint.offset_left = -200
	hint.offset_top = -22
	hint.add_theme_font_size_override("font_size", 11)
	hint.add_theme_color_override("font_color", Color(0.7, 0.66, 0.6))
	_root.add_child(hint)
	_words_layer = Control.new()
	_words_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	_words_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_words_layer.draw.connect(_draw_stage_words)
	_root.add_child(_words_layer)


func _update_plates() -> void:
	for i in 2:
		var x = fighters[i] if i < fighters.size() else null
		var p: Dictionary = _plates[i]
		if x == null or not is_instance_valid(x):
			p["name"].text = ""
			p["bar"].value = 0.0
			continue
		var style := ""
		if "style" in x and x.style is Dictionary:
			style = "  ·  " + str(x.style.get("name", ""))
		p["name"].text = Commentary.name_of(x) + style
		p["bar"].value = x.health()
	if focus is String and (fighters[0] == null or not is_instance_valid(fighters[0]) or fighters[0].is_down()):
		fighters[0] = _nearest_fighter(sim.combat.beast) if sim.combat.beast != null else null
