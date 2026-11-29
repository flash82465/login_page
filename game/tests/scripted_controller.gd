extends FighterController
## Contrôleur piloté par les tests : maintient un axe et une garde, envoie des appuis brefs.

var move_axis: float = 0.0
var block: bool = false
var crouch: bool = false
var _light: bool = false
var _heavy: bool = false
var _dodge: bool = false
var _jump: bool = false


func press_light() -> void:
	_light = true


func press_heavy() -> void:
	_heavy = true


func press_dodge() -> void:
	_dodge = true


func press_jump() -> void:
	_jump = true


func read_intent(_fighter: Fighter, intent: FighterIntent) -> void:
	intent.clear()
	intent.move_axis = move_axis
	intent.block = block
	intent.crouch = crouch
	intent.attack_light = _light
	intent.attack_heavy = _heavy
	intent.dodge = _dodge
	intent.jump = _jump
	_light = false
	_heavy = false
	_dodge = false
	_jump = false
