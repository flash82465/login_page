class_name FighterMotor
extends Node
## Déplacement latéral avec inertie : un combattant lourd accélère et freine moins vite
## qu'un combattant léger (cahier des charges A§7).

@export var max_speed: float = 3.0  ## m/s
@export var acceleration: float = 18.0  ## m/s² pour un combattant de 80 kg
@export var deceleration: float = 24.0  ## m/s² pour un combattant de 80 kg
@export var reference_mass_kg: float = 80.0
## Contrôle horizontal modéré en l'air (Mission 013) : préserve l'arc de saut sans zig-zag excessif.
@export var air_control_factor: float = 0.35
@export var air_drag_factor: float = 0.15
@export var air_max_speed_factor: float = 0.9
## Vitesse horizontale réduite en posture accroupie (Mission 014) : ~1,35 m/s.
@export var crouch_speed_factor: float = 0.45


func compute_velocity_x(current: float, axis: float, delta: float, mass_kg: float) -> float:
	var mass_factor := clampf(reference_mass_kg / maxf(mass_kg, 1.0), 0.5, 1.5)
	var target := clampf(axis, -1.0, 1.0) * max_speed
	var rate := (acceleration if absf(axis) > 0.01 else deceleration) * mass_factor
	return move_toward(current, target, rate * delta)


func compute_air_velocity_x(current: float, axis: float, delta: float, mass_kg: float) -> float:
	var mass_factor := clampf(reference_mass_kg / maxf(mass_kg, 1.0), 0.5, 1.5)
	var air_max := max_speed * air_max_speed_factor
	if absf(axis) > 0.01:
		var target := clampf(axis, -1.0, 1.0) * air_max
		return move_toward(current, target, acceleration * air_control_factor * mass_factor * delta)
	return move_toward(current, 0.0, deceleration * air_drag_factor * mass_factor * delta)


func compute_crouch_velocity_x(current: float, axis: float, delta: float, mass_kg: float) -> float:
	var mass_factor := clampf(reference_mass_kg / maxf(mass_kg, 1.0), 0.5, 1.5)
	var target := clampf(axis, -1.0, 1.0) * max_speed * crouch_speed_factor
	var rate := (acceleration if absf(axis) > 0.01 else deceleration) * mass_factor
	return move_toward(current, target, rate * delta)
