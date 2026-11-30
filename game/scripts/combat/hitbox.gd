class_name Hitbox
extends Area3D
## Zone de frappe. Elle reste surveillée en permanence (coût négligeable pour 2 combattants)
## et n'est interrogée que pendant les frames actives d'une attaque : la détection ne dépend
## donc pas d'une activation différée de la physique.
## Un même coup ne touche une cible qu'une seule fois, même si plusieurs zones du corps
## sont touchées en même temps ou pendant plusieurs frames (docs, Damage System §10).

signal hit_detected(hurtbox: Hurtbox, attack: AttackData, attack_id: int)

var owner_fighter: Fighter
var _attack: AttackData
var _attack_id: int = 0
var _already_hit: Dictionary = {}
var _default_offset: Vector3 = Vector3(0.55, 1.25, 0.0)
var _default_size: Vector3 = Vector3(0.45, 0.6, 0.3)

@onready var _shape: CollisionShape3D = $CollisionShape3D


func _ready() -> void:
	_default_offset = _shape.position
	if _shape.shape != null:
		_shape.shape = _shape.shape.duplicate()
		var box := _shape.shape as BoxShape3D
		if box != null:
			_default_size = box.size


## Configure position et dimensions depuis AttackData avant les frames actives (Mission 017).
func configure_for_attack(attack: AttackData) -> void:
	if attack == null:
		reset_shape()
		return
	_shape.position = Vector3(attack.hitbox_offset.x, attack.hitbox_offset.y, 0.0)
	var box := _shape.shape as BoxShape3D
	if box != null:
		box.size = Vector3(
			maxf(0.01, attack.hitbox_size.x),
			maxf(0.01, attack.hitbox_size.y),
			maxf(0.01, attack.hitbox_size.z)
		)


func reset_shape() -> void:
	_shape.position = _default_offset
	var box := _shape.shape as BoxShape3D
	if box != null:
		box.size = _default_size


func get_hitbox_offset() -> Vector3:
	return _shape.position


func get_hitbox_size() -> Vector3:
	var box := _shape.shape as BoxShape3D
	return box.size if box != null else Vector3.ZERO


func get_hitbox_volume() -> float:
	var s := get_hitbox_size()
	return s.x * s.y * s.z


func get_active_attack() -> AttackData:
	return _attack


func get_collision_shape() -> Shape3D:
	return _shape.shape


func activate(attack: AttackData, attack_id: int) -> void:
	_attack = attack
	_attack_id = attack_id
	_already_hit.clear()


func deactivate() -> void:
	_attack = null


func is_active() -> bool:
	return _attack != null


func contact_point() -> Vector3:
	return _shape.global_position


## À appeler à chaque frame active : émet au plus une touche par cible pour ce coup.
func scan() -> void:
	if _attack == null:
		return
	var best: Dictionary = {}
	for area in get_overlapping_areas():
		var hurtbox := area as Hurtbox
		if hurtbox == null or hurtbox.owner_fighter == null or hurtbox.owner_fighter == owner_fighter:
			continue
		var target := hurtbox.owner_fighter
		var target_id := target.get_instance_id()
		if _already_hit.has(target_id) or target.is_invulnerable():
			continue
		var current: Hurtbox = best.get(target_id)
		if current == null or _zone_rank(hurtbox.body_zone) < _zone_rank(current.body_zone):
			best[target_id] = hurtbox
	for target_id in best:
		_already_hit[target_id] = true
		hit_detected.emit(best[target_id], _attack, _attack_id)


func _zone_rank(zone: StringName) -> int:
	var order: Array
	match _attack.height:
		AttackData.Height.HIGH:
			order = [&"head", &"torso", &"legs"]
		AttackData.Height.LOW:
			order = [&"legs", &"torso", &"head"]
		_:
			order = [&"torso", &"head", &"legs"]
	var index := order.find(zone)
	return index if index >= 0 else order.size()
