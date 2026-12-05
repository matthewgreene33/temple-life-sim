extends Node2D
## A stand-in person for menus (title screen procession, character maker preview): just the
## fields the layered sprite (render/disciple_sprite_2d.gd) reads, so the real sprite code draws it.

const DiscipleSprite2D = preload("res://scripts/render/disciple_sprite_2d.gd")

var sim = self             # the sprite reads d.sim.season_seed
var season_seed := 1
var id := 0
var sister := false
var role := "outer"
var rank_level := 0
var blade = null
var backstory: Array = []
var fighting := 0.2
var down := false
var asleep := false
var fight = null
var look_override := {}
var art = null
var walk_velocity := Vector2.ZERO
var wrap_x := Vector2(-1, -1)   # (min, max) x: walking off one side comes back on the other


## Builds (or rebuilds) the sprite. Returns false when the generated art is missing.
func build() -> bool:
	queue_redraw()
	if art != null:
		art.queue_free()
		art = null
	if not DiscipleSprite2D.available():
		return false
	art = DiscipleSprite2D.new()
	add_child(art)
	art.setup(self)
	return true


func face(dir: String) -> void:
	if art != null:
		art.facing = dir
		queue_redraw()


func _draw() -> void:
	if art != null and blade != null:
		var facing: String = art.facing
		if not is_zero_approx(walk_velocity.x):
			facing = "right" if walk_velocity.x > 0.0 else "left"
		DiscipleSprite2D.draw_scabbard(self, facing, DiscipleSprite2D.SwordSmith.legendary_look(blade, id + season_seed))


func _process(delta: float) -> void:
	if walk_velocity == Vector2.ZERO:
		return
	position += walk_velocity * delta
	if wrap_x.x < wrap_x.y:
		if position.x > wrap_x.y:
			position.x = wrap_x.x
			if art != null:
				art._last_pos = position
		elif position.x < wrap_x.x:
			position.x = wrap_x.y
			if art != null:
				art._last_pos = position
