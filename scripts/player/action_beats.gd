extends RefCounted
## The "一 二 三" beat counter over the player's head while they do something (eat, train, breathe...).
##
## The old progress ring crept forward once per sim minute and only filled at the very end, so it
## felt like nothing happened until the circle closed. But nearly every action already pays out
## minute by minute (a bowl fills you as you eat, practice adds skill every minute), so instead the
## counter loops: 一, 二, 三 light up with a small ding each, and every time 三 lights a tiny
## "+3% Fed" / "+1 Breathing" floats up showing what that loop earned you.
##
## It runs on the smooth sim clock (whole minutes + the carried fraction), so it glides at any speed
## and pauses with the game. One loop is a whole number of sim minutes, so it always ends on the
## tick that paid out.

const NUMERALS := ["一", "二", "三"]
const BEATS := 3
const LOOP_REAL_SECS := 1.5        # at fast speeds a loop covers more sim minutes, never faster than this
const MIN_LOOP_MINUTES := 2.0      # at normal speed: ~1.25 s per ding
const POPUP_SECS := 1.4
const SHOW_AT := 1.0               # pop-ups are whole numbers only; smaller gains wait for the next loop
const Cultivation := preload("res://scripts/cultivation.gd")
const MAX_POPUPS_PER_LOOP := 3
const SKILL_NAMES := {"stance": "Stance", "strength": "Strength", "striking": "Striking",
	"footwork": "Footwork", "breathing": "Breathing", "scripture": "Scripture"}
## A bell-ish ding per numeral, climbing a pentatonic step each beat (E5, G5, A5).
const PITCHES := [659.25, 783.99, 880.0]

var act := ""                # the activity being counted
var phase := 0.0             # loops done, fractional
var flash := [9.0, 9.0, 9.0] # real seconds since each numeral lit
var popups: Array = []       # {text, age, slot}
var _last_t := -1.0
var _snap := {}
var _bucket := {}
var _player: AudioStreamPlayer
static var _dings: Array = []


## Called every frame by the player character. `on` = an action worth counting is running.
## `sound` = play the dings (only for the player you control, not during a replay).
func update(d, delta: float, on: bool, sound: bool) -> void:
	for i in BEATS:
		flash[i] += delta
	for p in popups:
		p["age"] = float(p["age"]) + delta
	popups = popups.filter(func(p): return float(p["age"]) < POPUP_SECS)
	var sim = d.sim
	if not on or sim == null:
		act = ""
		_last_t = -1.0
		return
	var carry = sim.get("_min_carry")
	var t: float = float(sim.total_minutes) + (clampf(float(carry), 0.0, 0.999) if carry != null else 0.0)
	if d.activity != act or _last_t < 0.0:
		act = d.activity
		phase = 0.0
		_last_t = t
		_snap = snapshot(d)
		_bucket = {}
		flash = [9.0, 9.0, 9.0]
		return
	var dt := maxf(0.0, t - _last_t)
	_last_t = t
	if act == "eat" and sim.get("kitchen") != null and not sim.kitchen.food_for(d):
		return   # waiting for the bowl: nothing is happening yet
	var spd: float = float(sim.speed()) if sim.has_method("speed") else 0.0
	var loop_min := maxf(MIN_LOOP_MINUTES, roundf(LOOP_REAL_SECS * spd))
	var before := int(floor(phase * BEATS))
	phase += dt / loop_min
	var after := int(floor(phase * BEATS))
	if after - before > BEATS:
		before = after - BEATS   # a big jump (a long frame): don't ring a dozen bells
	for b in range(before + 1, after + 1):
		var i := (b - 1) % BEATS   # crossing beat 1 lights 一
		flash[i] = 0.0
		if sound:
			_ding(d, i)
		if i == BEATS - 1:
			_payout(d)


## True while numeral i is lit in the current loop.
func lit(i: int) -> bool:
	if flash[BEATS - 1] < 0.35:
		return true   # hold all three lit for a moment when the loop completes
	var into := fposmod(phase, 1.0) * BEATS
	return float(i) < floorf(into) or flash[i] < 0.25


## 0..1: how far the next numeral is from lighting (for a faint fill-in glow).
func filling(i: int) -> float:
	var into := fposmod(phase, 1.0) * BEATS
	return clampf(into - float(i), 0.0, 1.0) if int(floorf(into)) == i else 0.0


## Draws the counter with its row of numerals centred on `at`, and the pop-ups floating up from
## just above it. The flat map calls it from the player's _draw, the diorama from its overlay.
func draw(ci: CanvasItem, at: Vector2) -> void:
	var font := ThemeDB.fallback_font
	if act != "":
		ci.draw_rect(Rect2(at + Vector2(-23, -13), Vector2(46, 17)), Color(0, 0, 0, 0.45))
		for i in BEATS:
			var pop := maxf(0.0, 1.0 - flash[i] / 0.2)   # a quick swell as it lights
			var size := int(round(13.0 + 4.0 * pop))
			var col := Color(1, 0.82, 0.3) if lit(i) else \
				Color(0.55, 0.5, 0.42, 0.6).lerp(Color(0.85, 0.72, 0.4, 0.85), filling(i))
			var w: float = font.get_string_size(NUMERALS[i], HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
			ci.draw_string(font, at + Vector2(-14.0 + 14.0 * i - w / 2.0, (size - 13) * 0.4), NUMERALS[i],
				HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)
	for p in popups:
		var k: float = float(p["age"]) / POPUP_SECS
		var txt: String = p["text"]
		var w2: float = font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x
		var pos := at + Vector2(-w2 / 2.0, -16.0 - 11.0 * int(p["slot"]) - 16.0 * k)
		var a := clampf((1.0 - k) * 2.5, 0.0, 1.0)
		ci.draw_string(font, pos + Vector2(1, 1), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0, 0, 0, 0.7 * a))
		ci.draw_string(font, pos, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.75, 1.0, 0.6, a))


static func snapshot(d) -> Dictionary:
	var s := {}
	for k in SKILL_NAMES:
		s[SKILL_NAMES[k]] = float(d.skills.get(k, 0.0)) * Cultivation.SKILL_DISPLAY   # the same points as the sheet
	s["Qi"] = float(d.qi) * 100.0   # qi shows as a percent everywhere
	s["Fed"] = (1.0 - float(d.hunger)) * 100.0
	s["Rest"] = float(d.energy) * 100.0
	if d.sim != null and d.sim.get("player_needs_effects") and d.mind != null:
		for n in d.mind.needs:
			s[str(n).capitalize()] = (1.0 - float(d.mind.needs[n])) * 100.0
	return s


## What this loop earned, as small floating "+N Thing" lines. Gains too small to show yet are kept
## and added to the next loop's, so slow skills still pop up every few loops.
func _payout(d) -> void:
	var now := snapshot(d)
	for k in now:
		var gain := float(now[k]) - float(_snap.get(k, now[k]))
		if gain > 0.0:
			_bucket[k] = float(_bucket.get(k, 0.0)) + gain
	_snap = now
	var ready: Array = []
	for k in _bucket:
		if float(_bucket[k]) >= SHOW_AT:
			ready.append(k)
	ready.sort_custom(func(a, b): return float(_bucket[a]) > float(_bucket[b]))
	var slot := 0
	for k in ready.slice(0, MAX_POPUPS_PER_LOOP):
		var shown := floorf(float(_bucket[k]))
		_bucket[k] = float(_bucket[k]) - shown
		# Skills are points like the sheet; everything else (Fed, Rest, Qi, needs) is a percent there too.
		var fmt := "+%d %s" if SKILL_NAMES.values().has(k) else "+%d%% %s"
		popups.append({"text": fmt % [int(shown), k], "age": 0.0, "slot": slot})
		slot += 1


func _ding(d, i: int) -> void:
	if _dings.is_empty():
		for f in PITCHES:
			_dings.append(_make_ding(f))
	if _player == null or not is_instance_valid(_player):
		_player = AudioStreamPlayer.new()
		_player.volume_db = -15.0
		_player.max_polyphony = 3
		d.add_child(_player)
	_player.stream = _dings[i]
	_player.play()


static func _make_ding(f: float) -> AudioStreamWAV:
	var rate := 22050
	var n := int(rate * 0.45)
	var data := PackedByteArray()
	data.resize(n * 2)
	for j in n:
		var t := float(j) / rate
		var attack := minf(1.0, t / 0.004)
		# Small temple bell: a bright strike that rings off quickly, with bell-like overtones.
		var v := sin(TAU * f * t) * exp(-t * 7.0) * 0.55 \
			+ sin(TAU * f * 2.76 * t) * exp(-t * 14.0) * 0.22 \
			+ sin(TAU * f * 5.4 * t) * exp(-t * 30.0) * 0.1
		data.encode_s16(j * 2, int(clampf(v * attack, -1.0, 1.0) * 24000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = rate
	w.stereo = false
	w.data = data
	return w
