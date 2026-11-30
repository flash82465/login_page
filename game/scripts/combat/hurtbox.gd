class_name Hurtbox
extends Area3D
## Zone du corps qui peut être touchée. Le nom de zone suit le modèle du système de dégâts
## (docs/technical/damage-system.md §2) ; le prototype n'utilise que head, torso et legs.

@export var body_zone: StringName = &"torso"

var owner_fighter: Fighter
var _default_offset: Vector3 = Vector3.ZERO
var _default_box_size: Vector3 = Vector3.ZERO
var _default_sphere_radius: float = 0.0

@onready var _shape: CollisionShape3D = $CollisionShape3D


func _ready() -> void:
	_default_offset = _shape.position
	if _shape.shape != null:
		_shape.shape = _shape.shape.duplicate()
		var box := _shape.shape as BoxShape3D
		if box != null:
			_default_box_size = box.size
		var sphere := _shape.shape as SphereShape3D
		if sphere != null:
			_default_sphere_radius = sphere.radius


func apply_box_profile(offset: Vector3, size: Vector3) -> void:
	_shape.position = Vector3(offset.x, offset.y, 0.0)
	var box := _shape.shape as BoxShape3D
	if box != null:
		box.size = Vector3(maxf(0.01, size.x), maxf(0.01, size.y), maxf(0.01, size.z))


func apply_sphere_profile(offset: Vector3, radius: float) -> void:
	_shape.position = Vector3(offset.x, offset.y, 0.0)
	var sphere := _shape.shape as SphereShape3D
	if sphere != null:
		sphere.radius = maxf(0.01, radius)


func reset_to_standing() -> void:
	_shape.position = _default_offset
	var box := _shape.shape as BoxShape3D
	if box != null:
		box.size = _default_box_size
	var sphere := _shape.shape as SphereShape3D
	if sphere != null:
		sphere.radius = _default_sphere_radius


func get_shape_offset() -> Vector3:
	return _shape.position


func get_shape_y_bounds() -> Vector2:
	var half_y := 0.0
	var box := _shape.shape as BoxShape3D
	if box != null:
		half_y = box.size.y * 0.5
	else:
		var sphere := _shape.shape as SphereShape3D
		if sphere != null:
			half_y = sphere.radius
	return Vector2(_shape.position.y - half_y, _shape.position.y + half_y)


func get_collision_shape() -> Shape3D:
	return _shape.shape
