extends Node2D
## A stand-in for a disciple on the battle simulator's stage. DiscipleSprite2D reads a lot of
## live state off the disciple it draws (position, facing, activity, fight, gear...); this node
## carries just enough of it, so the real art, guard stances and attack animations play on the
## stage without touching the temple's real people.

const DiscipleSprite2D = preload("res://scripts/render/disciple_sprite_2d.gd")

## Gear lookups the sprite makes (sim.gear.holds_sword / hand_of), answered by the puppet itself.
const Gear = preload("res://scripts/items/gear.gd")

class PuppetGear:
	extends RefCounted
	func holds_sword(p) -> bool:
		return p != null and p.get("armed") == true and not (p.hand as Dictionary).is_empty()
	func hand_of(p):
		return p.hand if p != null and not p.hand.is_empty() and (p.armed or p.hand.kind != "sword") else null
	func scabbard_of(_p):
		return null      # in a fight the blade is out; no scabbard on the back
	func draw_item(ci: CanvasItem, kind: String, at: Vector2, angle := 0.0, spec := {}) -> void:
		Gear.draw_item(ci, kind, at, angle, spec)

## The bits of the sim the sprite asks for.
class PuppetSim:
	extends RefCounted
	var season_seed = 0
	var gear = PuppetGear.new()
	func get_gear():
		return gear

## A map for a Great Beast on the stage: every tile is the beast's stage spot.
class StageMap:
	extends RefCounted
	var spot = Vector2.ZERO
	func tile_center(_t) -> Vector2:
		return spot

# ---- what DiscipleSprite2D reads
var id := 0
var rank_level := 0
var role := "outer"
var sister := false
var look_override := {}
var sim = PuppetSim.new()
var facing := Vector2i(1, 0)
var controlled := true          # so the sprite takes `facing` as given
var activity := ""
var fight = {}                  # non-null: the sprite stands in its fighting guard
var asleep := false
var down := false
var dead := false
var map = null
var tile := Vector2i.ZERO
var bed_tile := Vector2i(-99, -99)
var held_stance := ""
var style := {}
# ---- ours
var armed := true
var hand := {}
var foe_point := Vector2.ZERO
var art: Node2D


## who: a temple disciple to copy the look of (or null for a made-up one with this seed).
func setup(who, season_seed: int, seed_id: int, sword: Dictionary) -> void:
	sim.season_seed = season_seed
	if who != null:
		id = int(who.id)
		rank_level = int(who.rank_level)
		role = str(who.role)
		sister = bool(who.sister)
		var o = who.get("look_override")
		if o is Dictionary:
			look_override = o.duplicate()
		var st = who.get("style")
		if st is Dictionary:
			style = st
	else:
		id = seed_id
	hand = sword
	if DiscipleSprite2D.available():
		art = DiscipleSprite2D.new()
		add_child(art)
		art.setup(self)


func show_held(item) -> void:
	armed = item != null and item.kind == "sword"
	hand = item if item != null else {}


func face_point():
	return foe_point


func is_stepping() -> bool:
	return false


func is_down() -> bool:
	return down
