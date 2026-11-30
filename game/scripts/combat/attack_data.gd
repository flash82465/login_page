class_name AttackData
extends Resource
## Données d'une attaque. Les frames sont comptées à 60 Hz (logique de jeu fixe).
## Les types reprennent ceux du Damage Priority & Resolution System (docs/technical/damage-system.md §7).

enum AttackType { SLASH, BLUNT, PIERCE, HEAVY, EXPLOSIVE, ELEMENTAL }
enum Height { HIGH, MID, LOW }

@export var id: StringName = &"attack"
@export var attack_type: AttackType = AttackType.BLUNT
@export var height: Height = Height.MID
@export_range(1, 60) var startup_frames: int = 6
@export_range(1, 30) var active_frames: int = 3
@export_range(1, 60) var recovery_frames: int = 12
## Force de l'impact, en unités d'impact (échelle du système de dégâts).
@export var force: float = 40.0
## Durée d'étourdissement infligée à la touche, et en garde.
@export_range(0, 60) var hitstun_frames: int = 14
@export_range(0, 60) var blockstun_frames: int = 8
## Arrêt sur image partagé par les deux combattants à l'impact (sensation de poids).
@export_range(0, 20) var hitstop_frames: int = 4
## Vitesse de recul infligée, en m/s pour un défenseur de 80 kg.
@export var knockback: float = 1.8
## Échelle de la pose provisoire du bras pendant l'attaque.
@export var arm_scale: float = 1.0
## Volume de frappe dans le repère local du combattant (+X avant, +Y haut, Z = 0).
## Valeurs par défaut identiques à la géométrie de référence de fighter.tscn.
@export var hitbox_offset: Vector3 = Vector3(0.55, 1.25, 0.0)
@export var hitbox_size: Vector3 = Vector3(0.45, 0.6, 0.3)


func total_frames() -> int:
	return startup_frames + active_frames + recovery_frames


func first_active_frame() -> int:
	return startup_frames + 1


func last_active_frame() -> int:
	return startup_frames + active_frames


func is_high() -> bool:
	return height == Height.HIGH


func is_mid() -> bool:
	return height == Height.MID


func is_low() -> bool:
	return height == Height.LOW


func preferred_body_zone() -> StringName:
	match height:
		Height.HIGH:
			return &"head"
		Height.LOW:
			return &"legs"
		_:
			return &"torso"


func hitbox_volume() -> float:
	return maxf(0.0, hitbox_size.x) * maxf(0.0, hitbox_size.y) * maxf(0.0, hitbox_size.z)


func hitbox_y_bounds() -> Vector2:
	var half_y := maxf(0.0, hitbox_size.y) * 0.5
	return Vector2(hitbox_offset.y - half_y, hitbox_offset.y + half_y)
