extends Node3D
## The HD-2D camera rig: a narrow-FOV perspective camera tilted down at the diorama,
## orbiting a ground target, with tilt-shift depth of field kept focused on the target.
## WASD / arrows or right-drag pans, the mouse wheel zooms, Q/E turns in 15° steps.

const HD2DEnvironment = preload("res://scripts/render/hd2d_environment.gd")

@export var pitch_degrees := 38.0
@export var yaw_degrees := 0.0
@export var distance := 16.0
@export var min_distance := 5.0
@export var max_distance := 40.0
@export var fov := 30.0
@export var pan_speed := 10.0
@export var controls_enabled := true
## Keep the target inside this rectangle on the ground (x, z). Zero size = no limit.
@export var bounds := Rect2()

var camera: Camera3D
var attributes: CameraAttributesPractical
var follow: Node3D

var _yaw_target := 0.0
var _dist_target := 16.0
var _dragging := false


func _ready() -> void:
	camera = Camera3D.new()
	camera.fov = fov
	camera.near = 0.2
	camera.far = 300.0
	attributes = HD2DEnvironment.make_camera_attributes()
	camera.attributes = attributes
	add_child(camera)
	_yaw_target = yaw_degrees
	_dist_target = distance
	_place()


func make_current() -> void:
	camera.make_current()


func _process(delta: float) -> void:
	if controls_enabled:
		var move := Vector2.ZERO
		if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT): move.x -= 1
		if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT): move.x += 1
		if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP): move.y -= 1
		if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN): move.y += 1
		if move != Vector2.ZERO:
			follow = null
			_pan(move.normalized() * pan_speed * delta * (distance / 16.0))
	if follow and is_instance_valid(follow):
		position = position.lerp(Vector3(follow.global_position.x, 0, follow.global_position.z), clampf(delta * 4.0, 0, 1))
	# The short way round: a target that wraps from 359° to 1° (the diorama's free camera
	# passing due south) must not send the camera spinning back the long way for a frame.
	yaw_degrees = rad_to_deg(lerp_angle(deg_to_rad(yaw_degrees), deg_to_rad(_yaw_target), clampf(delta * 8.0, 0, 1)))
	distance = lerpf(distance, _dist_target, clampf(delta * 10.0, 0, 1))
	_place()


func _unhandled_input(event: InputEvent) -> void:
	if not controls_enabled:
		return
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP and event.pressed:
			_dist_target = clampf(_dist_target * 0.88, min_distance, max_distance)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN and event.pressed:
			_dist_target = clampf(_dist_target / 0.88, min_distance, max_distance)
		elif event.button_index == MOUSE_BUTTON_RIGHT:
			_dragging = event.pressed
	elif event is InputEventMouseMotion and _dragging:
		follow = null
		_pan(-event.relative * distance * 0.0016)
	elif event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_Q:
			_yaw_target -= 15.0
		elif event.keycode == KEY_E:
			_yaw_target += 15.0


func _pan(v: Vector2) -> void:
	var basis_y := Basis(Vector3.UP, deg_to_rad(yaw_degrees))
	position += basis_y * Vector3(v.x, 0, v.y)
	if bounds.size != Vector2.ZERO:
		position.x = clampf(position.x, bounds.position.x, bounds.end.x)
		position.z = clampf(position.z, bounds.position.y, bounds.end.y)


func _place() -> void:
	if camera == null:
		return
	var b := Basis(Vector3.UP, deg_to_rad(yaw_degrees)) * Basis(Vector3.RIGHT, deg_to_rad(-pitch_degrees))
	camera.transform = Transform3D(b, b * Vector3(0, 0, distance))
	HD2DEnvironment.set_focus(attributes, distance)
