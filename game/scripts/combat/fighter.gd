class_name Fighter
extends CharacterBody3D
## Combattant du prototype : machine à états à pas fixe (60 Hz), déplacement 2,5D sur l'axe X.
##
## États : IDLE / WALK (libre), ATTACK (démarrage → frames actives → récupération),
## BLOCK (garde tenue ; parade si la garde vient d'être levée), DODGE (pas d'esquive avec
## frames d'invulnérabilité), HITSTUN / BLOCKSTUN (réaction à un coup), KO.
## Les animations sont provisoires : poses du bras, inclinaison du corps, bouclier, éclat rouge.

enum State { IDLE, WALK, ATTACK, BLOCK, DODGE, HITSTUN, BLOCKSTUN, KO, JUMP, CROUCH }

signal health_changed(current: float, maximum: float)
signal state_changed(previous: State, current: State)
signal posture_changed(previous: FighterStateMachine.Posture, current: FighterStateMachine.Posture)
signal knocked_out(fighter: Fighter)
signal attack_started(fighter: Fighter, attack: AttackData)

const INPUT_BUFFER_FRAMES := 6
const PARRY_WINDOW_FRAMES := 8
## Une nouvelle fenêtre de parade ne s'ouvre pas avant ce délai : marteler le bouclier
## ne rend pas invulnérable.
const PARRY_REARM_FRAMES := 30
const DODGE_FRAMES := 20
const DODGE_INVULNERABLE_FROM := 2
const DODGE_INVULNERABLE_TO := 14
const DODGE_SPEED := 5.5
const DODGE_COOLDOWN_FRAMES := 30
const FLASH_FRAMES := 6
## Pendant un étourdissement, le corps glisse davantage : le recul reste visible.
const STUN_FRICTION_FACTOR := 0.35
## Physique du saut (Mission 013) : hauteur max ~1,14 m, durée en l'air ~0,60 s à 60 Hz.
const JUMP_VELOCITY := 7.8  ## m/s (impulsion verticale initiale)
const JUMP_GRAVITY := 26.0  ## m/s² (gravité aérienne réactive, sans flottement)
const JUMP_TAKEOFF_SPEED_FACTOR := 0.85  ## part de max_speed au décollage directionnel
const GROUND_EPSILON := 0.02  ## tolérance verticale de détection du sol (m)
## Profil Hurtboxes en posture CROUCHING (Mission 017) : cohérent avec les visuels capsule/silhouette.
## En STANDING, chaque Hurtbox conserve strictement sa géométrie de référence (fighter.tscn).
const CROUCH_HURTBOX_PROFILES := {
	&"head": {"offset": Vector3(0.0, 1.06, 0.0), "radius": 0.16},
	&"torso": {"offset": Vector3(0.0, 0.72, 0.0), "size": Vector3(0.5, 0.46, 0.35)},
	&"legs": {"offset": Vector3(0.0, 0.27, 0.0), "size": Vector3(0.46, 0.54, 0.3)},
}

@export var display_name: String = "Combattant"
@export var max_health: float = 100.0
@export var mass_kg: float = 80.0
@export var body_color: Color = Color(0.55, 0.42, 0.3)
@export var light_attack: AttackData
@export var heavy_attack: AttackData
## Génération visuelle (mission 005). Vide : le visuel de la scène (capsule, comme V0.4.1).
@export var visual_scene: PackedScene

var controller: FighterController
var opponent: Fighter
var health: float = 0.0
var state_machine := FighterStateMachine.new()
var state: State:
	get:
		return state_machine.current_state as State
var posture: FighterStateMachine.Posture:
	get:
		return state_machine.posture
var facing: float = 1.0  ## +1 = regarde vers +X, -1 = regarde vers -X.
var input_enabled: bool = true
var current_attack: AttackData
var current_attack_id: int = 0

var _intent := FighterIntent.new()
var _gravity: float = float(ProjectSettings.get_setting("physics/3d/default_gravity", 9.8))
var _frame: int = 0
var _state_frame: int:
	get:
		return state_machine.state_frame
var _freeze_frames: int = 0
var _stun_frames: int = 0
var _dodge_dir: float = 0.0
var _dodge_cooldown: int = 0
var _block_started_frame: int = -1000
var _parry_armed: bool = false
var _next_parry_frame: int = 0
var _buffered_attack: AttackData
var _buffer_frames: int = 0
var _was_airborne: bool = false
var _spawn_position: Vector3
var _visual: FighterVisual
var _hurtboxes: Dictionary = {}

@onready var motor: FighterMotor = $Motor
@onready var hitbox: Hitbox = $Hitbox


func _ready() -> void:
	_spawn_position = global_position
	health = max_health
	add_to_group(&"fighters")
	state_machine.state_changed.connect(_on_state_machine_changed)
	state_machine.posture_changed.connect(_on_posture_changed)
	hitbox.owner_fighter = self
	for child in $Hurtboxes.get_children():
		if child is Hurtbox:
			var h := child as Hurtbox
			h.owner_fighter = self
			_hurtboxes[h.body_zone] = h
	_setup_visual()
	_update_visuals()


## Remet le combattant à neuf pour une nouvelle manche (restauration prévue par le mode, docs §48).
func reset_for_round() -> void:
	global_position = _spawn_position
	velocity = Vector3.ZERO
	health = max_health
	input_enabled = true
	current_attack = null
	_buffered_attack = null
	_buffer_frames = 0
	_was_airborne = false
	_freeze_frames = 0
	_stun_frames = 0
	_dodge_cooldown = 0
	if _visual != null:
		_visual.reset_visual()
	_block_started_frame = -1000
	_parry_armed = false
	_next_parry_frame = 0
	hitbox.deactivate()
	hitbox.reset_shape()
	state_machine.reset()
	_apply_hurtbox_posture(state_machine.posture)
	health_changed.emit(health, max_health)
	_update_visuals()


func _physics_process(delta: float) -> void:
	_frame += 1
	if _freeze_frames > 0:
		_freeze_frames -= 1
		return
	if controller != null and input_enabled:
		controller.read_intent(self, _intent)
	else:
		_intent.clear()
	if _dodge_cooldown > 0:
		_dodge_cooldown -= 1
	_capture_buffered_attack()
	state_machine.advance_frame()

	if state_machine.allows_facing_update():
		_update_facing()

	match state:
		State.IDLE, State.WALK:
			_process_free(delta)
		State.ATTACK:
			_process_attack(delta)
		State.BLOCK:
			_process_block(delta)
		State.DODGE:
			_process_dodge()
		State.JUMP:
			_process_jump(delta)
		State.CROUCH:
			_process_crouch(delta)
		State.HITSTUN, State.BLOCKSTUN:
			_process_stun(delta)
		State.KO:
			velocity.x = motor.compute_velocity_x(velocity.x, 0.0, delta, mass_kg)

	var airborne := state == State.JUMP or global_position.y > GROUND_EPSILON or velocity.y > 0.0
	if airborne:
		_was_airborne = true
		velocity.y -= JUMP_GRAVITY * delta
	elif not is_on_floor():
		velocity.y -= _gravity * delta
	velocity.z = 0.0
	move_and_slide()
	if global_position.y < 0.0:
		global_position.y = 0.0
		velocity.y = maxf(0.0, velocity.y)
	global_position.z = 0.0
	if _was_airborne and is_grounded() and (state != State.JUMP or _state_frame >= 1):
		global_position.y = 0.0
		velocity.y = 0.0
		_was_airborne = false
		if state == State.JUMP:
			_transition_to(State.IDLE)
	_update_visuals()


# --- Questions posées par le système de dégâts et la machine à états ---------------------

func is_invulnerable() -> bool:
	if state == State.KO:
		return true
	return state == State.DODGE and _state_frame >= DODGE_INVULNERABLE_FROM and _state_frame <= DODGE_INVULNERABLE_TO


func is_blocking() -> bool:
	return state == State.BLOCK or state == State.BLOCKSTUN


func is_parrying() -> bool:
	return state == State.BLOCK and _parry_armed and _frame - _block_started_frame <= PARRY_WINDOW_FRAMES


func is_attacking() -> bool:
	return state == State.ATTACK


func is_jumping() -> bool:
	return state == State.JUMP


func is_crouching() -> bool:
	return state == State.CROUCH


func is_grounded() -> bool:
	return is_on_floor() or (global_position.y <= GROUND_EPSILON and velocity.y <= 0.0)


## Vrai pendant la récupération d'une attaque : le combattant est punissable.
func is_recovering() -> bool:
	return state == State.ATTACK and current_attack != null \
		and _state_frame > current_attack.startup_frames + current_attack.active_frames


func can_move() -> bool:
	return state_machine.allows_free_movement()


func can_transition_to(next: State) -> bool:
	return state_machine.can_transition_to(next)


func get_posture() -> FighterStateMachine.Posture:
	return state_machine.posture


func get_hurtbox(zone: StringName) -> Hurtbox:
	return _hurtboxes.get(zone) as Hurtbox


# --- Conséquences appliquées par le système de dégâts ------------------------------------

func apply_hit(damage: float, stun_frames: int, knockback_velocity: float, blocked: bool) -> void:
	if state == State.KO:
		return
	health = maxf(0.0, health - damage)
	health_changed.emit(health, max_health)
	hitbox.deactivate()
	current_attack = null
	velocity.x = knockback_velocity
	if not blocked:
		_flash(Color(1.0, 0.3, 0.25))
	if health <= 0.0:
		velocity.x = knockback_velocity * 1.5
		_transition_to(State.KO)
		knocked_out.emit(self)
		return
	_stun_frames = maxi(0, stun_frames)
	_transition_to(State.BLOCKSTUN if blocked else State.HITSTUN)


func apply_parry_stagger(stun_frames: int) -> void:
	if state == State.KO:
		return
	hitbox.deactivate()
	current_attack = null
	_stun_frames = maxi(0, stun_frames)
	velocity.x = -facing * 1.5
	_flash(Color(1.0, 1.0, 0.85))
	_transition_to(State.HITSTUN)


func apply_freeze(frames: int) -> void:
	_freeze_frames = maxi(_freeze_frames, frames)


# --- Traitement des états ----------------------------------------------------------------

func _capture_buffered_attack() -> void:
	if state == State.KO or state == State.JUMP:
		return
	if _intent.attack_heavy and heavy_attack != null:
		_buffered_attack = heavy_attack
		_buffer_frames = INPUT_BUFFER_FRAMES
	elif _intent.attack_light and light_attack != null:
		_buffered_attack = light_attack
		_buffer_frames = INPUT_BUFFER_FRAMES
	elif _buffer_frames > 0:
		_buffer_frames -= 1
		if _buffer_frames == 0:
			_buffered_attack = null


func _process_free(delta: float) -> void:
	var action := state_machine.resolve_free_action(
		_intent, _dodge_cooldown == 0, _buffered_attack != null, is_grounded()
	)
	match action:
		State.DODGE:
			_start_dodge()
			return
		State.BLOCK:
			_start_block()
			return
		State.ATTACK:
			_start_attack(_buffered_attack)
			return
		State.JUMP:
			_start_jump()
			return
		State.CROUCH:
			_start_crouch()
			return
	velocity.x = motor.compute_velocity_x(velocity.x, _intent.move_axis, delta, mass_kg)
	_transition_to(State.WALK if absf(velocity.x) > 0.05 else State.IDLE)


func _start_attack(attack: AttackData) -> void:
	if attack == null or not state_machine.can_transition_to(State.ATTACK):
		return
	current_attack = attack
	current_attack_id += 1
	_buffered_attack = null
	_buffer_frames = 0
	hitbox.configure_for_attack(attack)
	_transition_to(State.ATTACK)
	attack_started.emit(self, attack)


func _process_attack(delta: float) -> void:
	velocity.x = motor.compute_velocity_x(velocity.x, 0.0, delta, mass_kg)
	var attack := current_attack
	if attack == null:
		_transition_to(State.IDLE)
		return
	var first_active := attack.first_active_frame()
	var last_active := attack.last_active_frame()
	if _state_frame == first_active:
		hitbox.activate(attack, current_attack_id)
	if _state_frame >= first_active and _state_frame <= last_active:
		hitbox.scan()
	if _state_frame == last_active + 1:
		hitbox.deactivate()
	# hitbox.scan() peut avoir déclenché une parade adverse qui interrompt cette attaque.
	if state == State.ATTACK and _state_frame >= attack.total_frames():
		_transition_to(State.IDLE)


func _start_block() -> void:
	if not state_machine.can_transition_to(State.BLOCK):
		return
	_block_started_frame = _frame
	_parry_armed = _frame >= _next_parry_frame
	if _parry_armed:
		_next_parry_frame = _frame + PARRY_REARM_FRAMES
	_transition_to(State.BLOCK)


func _process_block(delta: float) -> void:
	velocity.x = motor.compute_velocity_x(velocity.x, 0.0, delta, mass_kg)
	var next := state_machine.resolve_block_action(_intent, _dodge_cooldown == 0)
	if next == State.DODGE:
		_start_dodge()
	elif next == State.IDLE:
		_transition_to(State.IDLE)


func _start_dodge() -> void:
	if not state_machine.can_transition_to(State.DODGE):
		return
	_dodge_dir = signf(_intent.move_axis) if absf(_intent.move_axis) > 0.3 else -facing
	_dodge_cooldown = DODGE_COOLDOWN_FRAMES
	_transition_to(State.DODGE)


func _process_dodge() -> void:
	var t := float(_state_frame) / DODGE_FRAMES
	velocity.x = _dodge_dir * DODGE_SPEED * (1.0 - 0.7 * t)
	if _state_frame >= DODGE_FRAMES:
		_transition_to(State.IDLE)


func _start_jump() -> void:
	if not is_grounded() or not state_machine.can_transition_to(State.JUMP):
		return
	_buffered_attack = null
	_buffer_frames = 0
	velocity.y = JUMP_VELOCITY
	if absf(_intent.move_axis) > 0.1:
		var takeoff_vx := clampf(_intent.move_axis, -1.0, 1.0) * motor.max_speed * JUMP_TAKEOFF_SPEED_FACTOR
		if signf(velocity.x) != signf(takeoff_vx) or absf(velocity.x) < absf(takeoff_vx):
			velocity.x = takeoff_vx
	_transition_to(State.JUMP)


func _process_jump(delta: float) -> void:
	velocity.x = motor.compute_air_velocity_x(velocity.x, _intent.move_axis, delta, mass_kg)


func _start_crouch() -> void:
	if not is_grounded() or not state_machine.can_transition_to(State.CROUCH):
		return
	_transition_to(State.CROUCH)


func _process_crouch(delta: float) -> void:
	var next := state_machine.resolve_crouch_action(_intent, _dodge_cooldown == 0, _buffered_attack != null)
	match next:
		State.DODGE:
			_start_dodge()
			return
		State.BLOCK:
			_start_block()
			return
		State.ATTACK:
			_start_attack(_buffered_attack)
			return
		State.IDLE:
			_transition_to(State.IDLE)
			return
	velocity.x = motor.compute_crouch_velocity_x(velocity.x, _intent.move_axis, delta, mass_kg)


func _process_stun(delta: float) -> void:
	velocity.x = move_toward(velocity.x, 0.0, motor.deceleration * STUN_FRICTION_FACTOR * delta)
	if _state_frame >= _stun_frames and is_grounded():
		_transition_to(State.IDLE)


func _update_facing() -> void:
	if opponent == null:
		return
	var dx := opponent.global_position.x - global_position.x
	if absf(dx) > 0.01:
		facing = signf(dx)
	rotation.y = 0.0 if facing > 0.0 else PI


func _transition_to(next: State) -> bool:
	return state_machine.transition_to(next)


func _on_state_machine_changed(previous: int, current: int) -> void:
	_on_exit_state(previous as State)
	if current == State.KO:
		_buffered_attack = null
		_buffer_frames = 0
		_parry_armed = false
		_stun_frames = 0
		if velocity.y > 0.0:
			velocity.y = 0.0
	state_changed.emit(previous as State, current as State)


func _on_exit_state(previous: State) -> void:
	match previous:
		State.ATTACK:
			hitbox.deactivate()
			hitbox.reset_shape()
			current_attack = null
		State.BLOCK:
			_parry_armed = false
		State.HITSTUN, State.BLOCKSTUN:
			_stun_frames = 0


func _on_posture_changed(previous: FighterStateMachine.Posture, current: FighterStateMachine.Posture) -> void:
	_apply_hurtbox_posture(current)
	posture_changed.emit(previous, current)


func _apply_hurtbox_posture(target_posture: FighterStateMachine.Posture) -> void:
	if target_posture == FighterStateMachine.Posture.CROUCHING:
		for zone: StringName in _hurtboxes:
			var h: Hurtbox = _hurtboxes[zone]
			var profile: Dictionary = CROUCH_HURTBOX_PROFILES.get(zone, {})
			if profile.has("radius"):
				h.apply_sphere_profile(profile["offset"], float(profile["radius"]))
			elif profile.has("size"):
				h.apply_box_profile(profile["offset"], profile["size"])
	else:
		for h: Hurtbox in _hurtboxes.values():
			h.reset_to_standing()


func _flash(color: Color) -> void:
	if _visual != null:
		_visual.flash(color, FLASH_FRAMES)


# --- Affichage : délégué à la génération visuelle (mission 005) ---------------------------

## Frame courante dans l'état (lecture seule, pour les visuels).
func get_state_frame() -> int:
	return state_machine.state_frame


func _setup_visual() -> void:
	if visual_scene != null:
		var previous := get_node_or_null("Visual")
		if previous != null:
			remove_child(previous)
			previous.queue_free()
		var replacement := visual_scene.instantiate()
		replacement.name = "Visual"
		add_child(replacement)
	_visual = get_node_or_null("Visual") as FighterVisual
	if _visual != null:
		_visual.bind(self)


func _update_visuals() -> void:
	if _visual != null:
		_visual.update_visual(self)
