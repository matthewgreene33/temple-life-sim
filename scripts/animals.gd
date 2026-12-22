extends Node
## Animals you can see (pets, temple cats, visitors). Things in the feed like "plays with the temple
## cats" or "comes back with a stray dog" now put a real animal on the map.
##
##   adopt(keeper, pet_text, pet_name)   a pet that follows its keeper, sleeps by their bed, mourns them
##   visit(kind, tile, minutes, n)      temporary wildlife (e.g. crickets)
##   begin_cat_play / finish_cat_play  interaction with a specific living temple cat
##   on_owner_died(d)                   the pet waits by the body, then becomes a temple animal
## Two temple cats live in the courtyard from day one. Beasts can kill animals; anything can die.
##
## Each animal is a small Node2D (Animal, below) added to main so it y-sorts with people.

const TempleMap = preload("res://scripts/temple_map.gd")

## Pet text (data/mind/personality.json "pets") -> animal kind.
const KIND_OF := {"crane": "crane", "very large frog": "frog", "stray cat": "cat", "stray dog": "dog",
	"fighting cricket": "cricket", "fox kit": "fox", "temple goat": "goat"}
const CAT_COATS := [Color(0.85, 0.55, 0.25), Color(0.15, 0.13, 0.12), Color(0.55, 0.55, 0.55), Color(0.92, 0.9, 0.85)]

var sim
var rng := RandomNumberGenerator.new()
var all: Array = []          # Animal nodes still alive
var _acc := 0.0


func setup(s, seed_value: int) -> void:
	sim = s
	rng.seed = seed_value
	for i in 2:
		var t := _open_tile_near(sim.map.BOARD_FRONT, 6)
		if t.x >= 0:
			var c = _spawn("cat", t, ["Mochi", "Old Tofu", "Lantern", "General Whiskers"][rng.randi_range(0, 3)])
			c.temple = true


func pet_of(d):
	for a in all:
		if a.owner_id == d.id and not a.temple:
			return a
	return null


## A new pet. pet_text is what the mind system calls it ("stray cat"); name is its given name.
func adopt(keeper, pet_text: String, pet_name: String):
	var old = pet_of(keeper)
	if old != null:
		return old
	if not KIND_OF.has(pet_text) or keeper.dead or keeper.gone:
		return null
	var animal = _spawn(KIND_OF[pet_text],keeper.tile,pet_name)
	return _bond(animal,keeper,pet_text,pet_name)


func _bond(animal,keeper,pet_text: String,pet_name: String):
	animal.owner_id = keeper.id
	animal.leave_at = 0.0
	animal.pet_name = pet_name
	animal.seeker = -1
	if keeper.mind != null:
		keeper.mind.pet = pet_text
	return animal


func nearby(a,d) -> bool:
	return is_instance_valid(a) and a in all and not d.dead and not d.gone and a.tile.distance_to(d.tile)<=2.0 and sim.map.in_view(a.tile,d.tile)


func begin_search(d,minutes: float) -> void:
	var wanted: String = d.mind._wanted_pet()
	if not KIND_OF.has(wanted) or pet_of(d)!=null:
		return
	for a in all:
		if a.seeker==d.id:
			a.seeker = -1
	var t := _open_tile_near(d.tile,2)
	if t.x<0 or not sim.map.in_view(t,d.tile):
		return
	var animal = _spawn(KIND_OF[wanted],t,"")
	animal.anchor = d.tile
	animal.seeker = d.id
	animal.leave_at = sim.total_minutes+minutes+10.0


func finish_search(d,pet_name: String):
	if pet_of(d)!=null:
		return null
	var wanted: String = d.mind._wanted_pet()
	for a in all:
		if a.seeker==d.id and a.leave_at>sim.total_minutes and a.kind==KIND_OF.get(wanted,"") and nearby(a,d):
			return _bond(a,d,wanted,pet_name)
	return null


func practise(d) -> bool:
	var pet = pet_of(d)
	if not nearby(pet,d) or d.is_down() or d.asleep or d.fight!=null:
		return false
	pet.lessons += 1
	pet.stay_until = sim.total_minutes + minf(3.0,pet.lessons)
	return true


## Find an actual available temple cat. A pastime cannot summon new cats.
func cat_play_spot(d) -> Vector2i:
	var best:=Vector2i(-1,-1)
	var distance:=INF
	for a in all:
		if not a.temple or a.kind!="cat" or (a.busy_until>sim.total_minutes and a.playmate_id!=d.id):
			continue
		for off in [Vector2i.ZERO,Vector2i.LEFT,Vector2i.RIGHT,Vector2i.UP,Vector2i.DOWN]:
			var tile: Vector2i=a.tile+off
			if not sim.map.walkable(tile) or not sim.map.in_view(tile,a.tile):
				continue
			var path: Array=sim.map.find_path(d.tile,tile)
			if (tile==d.tile or not path.is_empty()) and path.size()<distance:
				best=tile
				distance=path.size()
	return best


func has_playable_cat(d) -> bool:
	return all.any(func(a):return a.temple and a.kind=="cat" and (a.busy_until<=sim.total_minutes or a.playmate_id==d.id))


func begin_cat_play(d,minutes: float) -> bool:
	for a in all:
		if a.playmate_id==d.id:
			a.playmate_id=-1
			a.busy_until=0.0
	for a in all:
		if a.temple and a.kind=="cat" and a.busy_until<=sim.total_minutes and nearby(a,d):
			a.anchor=d.tile
			a.busy_until=sim.total_minutes+minutes+3.0
			a.playmate_id=d.id
			if not d.plan.is_empty() and d.plan.front().has("act"):
				d.plan.front()["face"]=a.tile
			return true
	return false


## Completion must involve the same living cat, still actually present.
func finish_cat_play(d):
	for a in all:
		if a.playmate_id!=d.id:
			continue
		a.playmate_id=-1
		a.busy_until=0.0
		if a.temple and a.kind=="cat" and nearby(a,d):
			return a
	return null


## Temporary wildlife encounter (not a replacement for dead temple cats).
func visit(kind: String, near: Vector2i, minutes: float, n: int = 1) -> void:
	if kind=="cat":
		return
	for i in n:
		var t := _open_tile_near(near, 2)
		if t.x < 0:
			return
		var a = _spawn(kind, t, "")
		a.anchor = near
		a.leave_at = sim.total_minutes + minutes + 20.0


func on_owner_died(d) -> void:
	var p = pet_of(d)
	if p == null:
		return
	p.mourning_until = sim.total_minutes + 1440.0
	p.anchor = d.tile
	p.stay_until = 0.0
	p.waiting = false


func step(m: float) -> void:
	_acc += m
	if _acc < 1.0:
		return
	var mins := _acc
	_acc = 0.0
	var beast = sim.combat.beast if sim.get("combat") != null else null
	for a in all.duplicate():
		if a.leave_at > 0.0 and sim.total_minutes >= a.leave_at:
			_remove(a)
			continue
		if a.mourning_until > 0.0 and sim.total_minutes >= a.mourning_until:
			a.mourning_until = 0.0
			var keeper = sim.by_id.get(a.owner_id)
			if keeper != null and keeper.mind != null:
				keeper.mind.pet = ""
			a.owner_id = -1
			a.temple = true   # the temple keeps it
			sim.log_event("%s the %s joins the temple animals." % [a.pet_name if a.pet_name != "" else "The", a.kind], true)
		# A beast in the temple: small animals in its way don't survive.
		if beast != null and beast.state == "hunting" and absi(beast.tile.x - a.tile.x) + absi(beast.tile.y - a.tile.y) <= 1:
			if rng.randf() < 0.08 * mins:
				_killed(a, "the %s" % beast.beast_name)
				continue
		a.think(mins)


func _killed(a, by_text: String) -> void:
	var keeper = sim.by_id.get(a.owner_id) if a.owner_id >= 0 else null
	var who: String = a.pet_name if a.pet_name != "" else "a %s" % a.kind
	if keeper != null and keeper.mind != null:
		keeper.mind.pet = ""
		var goal: Dictionary = keeper.mind.ambition
		if goal.get("id","")=="raise_animal" and goal.get("step",0)==1:
			goal.step = 0
			goal.count = 0
			goal.method = "search_for_animal"
	if keeper != null and not keeper.dead and not keeper.asleep and not keeper.is_down() and nearby(a,keeper):
		keeper.mood = maxf(-1.0, keeper.mood - 0.45)
		keeper.add_memory("%s killed %s, my %s." % [by_text.capitalize(), a.pet_name, a.kind], 1.0)
		keeper.say("No! %s!" % a.pet_name)
		sim.log_event("[b]%s killed %s, %s's %s.[/b]" % [by_text.capitalize(), who, sim.link(keeper), a.kind], true)
	else:
		sim.log_event("%s killed %s." % [by_text.capitalize(), who], true)
	_remove(a)


func _remove(a) -> void:
	all.erase(a)
	a.queue_free()


func _spawn(kind: String, t: Vector2i, pet_name: String):
	var a := Animal.new()
	a.sim = sim
	a.mgr = self
	a.kind = kind
	a.pet_name = pet_name
	a.tile = t
	a.anchor = t
	a.coat = CAT_COATS[rng.randi_range(0, CAT_COATS.size() - 1)] if kind == "cat" else Color.WHITE
	a.seed_off = rng.randf() * 10.0
	a.position = sim.map.tile_center(t)
	a.target = a.position
	sim.add_child(a)
	all.append(a)
	return a


func _open_tile_near(c: Vector2i, r: int) -> Vector2i:
	for _i in 40:
		var t := c + Vector2i(rng.randi_range(-r, r), rng.randi_range(-r, r))
		if sim.map.walkable(t):
			return t
	return c if sim.map.walkable(c) else Vector2i(-1, -1)


# ================================================================ one animal

class Animal extends Node2D:
	var sim
	var mgr
	var kind := "cat"
	var pet_name := ""
	var owner_id := -1
	var temple := false          # a temple animal: wanders the courtyard
	var tile := Vector2i.ZERO
	var anchor := Vector2i.ZERO  # where it hangs around when not following anyone
	var target := Vector2.ZERO
	var busy_until := 0.0
	var playmate_id := -1
	var leave_at := 0.0
	var mourning_until := 0.0
	var waiting := false
	var seeker := -1
	var lessons := 0
	var stay_until := 0.0
	var steps_left := 0.0
	var coat := Color.WHITE
	var seed_off := 0.0
	var _moving := false
	var _t := 0.0
	var _wander_at := 0.0

	func think(mins: float) -> void:
		steps_left = minf(1.0,steps_left) + mins*(1.0 if kind in ["frog","cricket"] else 3.0)
		var keeper = sim.by_id.get(owner_id) if owner_id >= 0 else null
		if mourning_until > 0.0:
			_go(anchor, 0)
			if not waiting and tile==anchor and keeper!=null and keeper.dead and not keeper.gone:
				waiting = true
				sim.log_event("%s the %s settles beside %s’s body." % [pet_name,kind,sim.link(keeper)],true)
			return
		if sim.total_minutes<stay_until:
			return
		if keeper != null and not keeper.get("dead"):
			if keeper.gone or not keeper.visible:
				_go(keeper.bed_tile, 1)   # keeper away: wait by their bed
			elif keeper.asleep:
				_go(keeper.bed_tile, 1)
			else:
				_go(keeper.tile, 1)
			return
		if busy_until > sim.total_minutes or leave_at > 0.0:
			_go(anchor, 1)
			return
		playmate_id=-1
		if sim.total_minutes >= _wander_at:
			_wander_at = sim.total_minutes + mgr.rng.randf_range(10.0, 40.0)
			anchor = mgr._open_tile_near(anchor if temple else tile, 4)
		_go(anchor, 0)

	func _go(t: Vector2i, slack: int) -> void:
		if absi(t.x - tile.x) + absi(t.y - tile.y) <= slack:
			return
		if not sim.map.walkable(t) or not sim.map.walkable(tile):
			return
		var path: Array = sim.map.find_path(tile,t)
		for next in path:
			if steps_left<1.0 or tile.distance_to(t)<=slack or (sim.env!=null and sim.env.is_burning(next)):
				break
			tile = next
			steps_left -= 1.0
		target = sim.map.tile_center(tile) + Vector2(fmod(seed_off * 7.0, 10.0) - 5.0, 6.0)

	func _process(delta: float) -> void:
		_t += delta
		var d := target - position
		_moving = d.length() > 1.5
		if d.length() > 220.0:
			position = target   # fast-forwarded: catch up at once
		elif _moving:
			position += d.normalized() * minf(d.length(), (70.0 if kind != "frog" else 45.0) * delta)
		if absf(d.x) > 0.5:
			scale.x = -1.0 if d.x < 0.0 else 1.0
		queue_redraw()

	func _draw() -> void:
		var bob := (sin(_t * 14.0 + seed_off) * 1.2) if _moving else 0.0
		var o := Vector2(0, bob)
		match kind:
			"cat":
				_cat(o)
			"dog":
				_dog(o)
			"crane":
				_crane(o)
			"frog":
				_frog(o)
			"cricket":
				draw_rect(Rect2(o + Vector2(-3, -3), Vector2(6, 3)), Color(0.35, 0.22, 0.1))
				draw_line(o + Vector2(2, -3), o + Vector2(6, -7), Color(0.3, 0.2, 0.1), 1.0)
			"fox":
				_fox(o)
			"goat":
				_goat(o)
		if stay_until>0.0 and sim!=null and sim.total_minutes<stay_until:
			draw_arc(Vector2(0,-3),10,0,TAU,24,Color(0.96,0.81,0.35,0.75),1.0)
		if pet_name != "" and mourning_until <= 0.0:
			draw_set_transform(Vector2.ZERO, 0.0, Vector2(scale.x, 1.0))   # keep the name readable when flipped
			draw_string(ThemeDB.fallback_font, Vector2(-30, -22), pet_name, HORIZONTAL_ALIGNMENT_CENTER, 60, 9, Color(1, 0.95, 0.8, 0.85))

	func _px(o: Vector2, x: float, y: float, w: float, h: float, c: Color) -> void:
		draw_rect(Rect2(o + Vector2(x, y), Vector2(w, h)), c)

	func _cat(o: Vector2) -> void:
		var c := coat
		var dk := c.darkened(0.35)
		var tail := sin(_t * 3.0 + seed_off) * 2.0
		_px(o, -7, -7, 11, 5, c)            # body
		_px(o, 3, -11, 6, 5, c)             # head
		_px(o, 3, -13, 2, 2, c)             # ears
		_px(o, 7, -13, 2, 2, c)
		_px(o, 7, -9, 1, 1, Color(0.2, 0.7, 0.3))   # eye
		_px(o, -6, -2, 2, 2, dk)            # legs
		_px(o, 1, -2, 2, 2, dk)
		_px(o, -10, -10 + tail, 3, 2, c)    # tail
		_px(o, -9, -8 + tail * 0.5, 2, 2, c)

	func _dog(o: Vector2) -> void:
		var c := Color(0.62, 0.45, 0.28)
		var dk := c.darkened(0.4)
		_px(o, -8, -9, 13, 6, c)
		_px(o, 4, -14, 7, 6, c)
		_px(o, 9, -11, 3, 3, c.lightened(0.2))      # snout
		_px(o, 4, -14, 2, 4, dk)                     # ear
		_px(o, 8, -12, 1, 1, Color(0.05, 0.05, 0.05))
		_px(o, -7, -3, 2, 3, dk)
		_px(o, 2, -3, 2, 3, dk)
		_px(o, -11, -12 + sin(_t * 8.0) * 1.5, 3, 2, c)

	func _crane(o: Vector2) -> void:
		var w := Color(0.96, 0.96, 0.94)
		_px(o, -6, -14, 10, 6, w)                       # body
		_px(o, -7, -13, 3, 4, Color(0.1, 0.1, 0.1))     # black tail feathers
		_px(o, 3, -24, 2, 11, w)                        # neck
		_px(o, 3, -26, 4, 3, w)                         # head
		_px(o, 4, -27, 2, 1, Color(0.85, 0.1, 0.1))     # red crown
		_px(o, 7, -25, 4, 1, Color(0.4, 0.4, 0.35))     # beak
		_px(o, -2, -8, 1, 8, Color(0.25, 0.25, 0.25))   # legs
		_px(o, 1, -8, 1, 8, Color(0.25, 0.25, 0.25))

	func _frog(o: Vector2) -> void:
		var c := Color(0.35, 0.6, 0.25)
		var hop := absf(sin(_t * 5.0 + seed_off)) * 3.0 if _moving else 0.0
		var p := o - Vector2(0, hop)
		_px(p, -7, -8, 14, 7, c)
		_px(p, -6, -11, 4, 3, c)
		_px(p, 2, -11, 4, 3, c)
		_px(p, -5, -10, 2, 2, Color(0.95, 0.85, 0.2))
		_px(p, 3, -10, 2, 2, Color(0.95, 0.85, 0.2))
		_px(p, -8, -2, 4, 2, c.darkened(0.3))
		_px(p, 4, -2, 4, 2, c.darkened(0.3))

	func _fox(o: Vector2) -> void:
		var c := Color(0.88, 0.45, 0.15)
		_px(o, -6, -7, 10, 4, c)
		_px(o, 3, -11, 5, 5, c)
		_px(o, 3, -13, 2, 2, c)
		_px(o, 6, -13, 2, 2, c)
		_px(o, 7, -8, 2, 2, Color(0.95, 0.92, 0.85))
		_px(o, -12, -9 + sin(_t * 3.0) * 1.5, 6, 3, c)
		_px(o, -13, -9 + sin(_t * 3.0) * 1.5, 2, 3, Color(0.95, 0.92, 0.85))
		_px(o, -5, -3, 2, 3, Color(0.2, 0.12, 0.08))
		_px(o, 1, -3, 2, 3, Color(0.2, 0.12, 0.08))

	func _goat(o: Vector2) -> void:
		var c := Color(0.85, 0.83, 0.78)
		_px(o, -8, -12, 13, 7, c)
		_px(o, 4, -16, 6, 6, c)
		_px(o, 4, -19, 1, 3, Color(0.45, 0.4, 0.3))   # horns
		_px(o, 7, -19, 1, 3, Color(0.45, 0.4, 0.3))
		_px(o, 8, -11, 2, 3, c.darkened(0.15))        # beard
		_px(o, 8, -14, 1, 1, Color(0.1, 0.1, 0.1))
		for x in [-7, -3, 1, 3]:
			_px(o, x, -5, 2, 5, c.darkened(0.3))
