class_name FighterStateMachine
extends RefCounted
## Machine à états et postures d'un combattant (Mission 015).
##
## Source unique de vérité pour :
## - l'état courant (valeurs 0..7 alignées sur Fighter.State) et le compteur de frames ;
## - la posture courante (STANDING / KO ; extensible vers AIR, CROUCHING, GROUNDED) ;
## - les transitions autorisées et interdites (STATE_RULES) ;
## - les priorités entre actions simultanées (FREE_ACTION_PRIORITY).
##
## Toute transition d'état passe par transition_to() ou reset() : aucun autre script ne peut
## modifier arbitrairement l'état du combattant.

signal state_changed(previous: int, current: int)
signal posture_changed(previous: Posture, current: Posture)

enum State { IDLE, WALK, ATTACK, BLOCK, DODGE, HITSTUN, BLOCKSTUN, KO, JUMP, CROUCH }
enum Posture { STANDING, AIR, CROUCHING, KO }

## Priorité des actions volontaires depuis un état libre (du plus prioritaire au moins prioritaire).
const FREE_ACTION_PRIORITY: Array[int] = [
	State.DODGE,
	State.BLOCK,
	State.ATTACK,
	State.JUMP,
	State.CROUCH,
]

## Règles déclaratives par état : posture, capacités et transitions autorisées.
## Les futurs états (KNOCKDOWN, GETUP) s'ajoutent ici sans réécrire la machine.
const STATE_RULES := {
	State.IDLE: {
		"posture": Posture.STANDING,
		"free_move": true,
		"update_facing": true,
		"accepts_input_actions": true,
		"transitions": [
			State.WALK,
			State.ATTACK,
			State.BLOCK,
			State.DODGE,
			State.JUMP,
			State.CROUCH,
			State.HITSTUN,
			State.KO,
		],
	},
	State.WALK: {
		"posture": Posture.STANDING,
		"free_move": true,
		"update_facing": true,
		"accepts_input_actions": true,
		"transitions": [
			State.IDLE,
			State.ATTACK,
			State.BLOCK,
			State.DODGE,
			State.JUMP,
			State.CROUCH,
			State.HITSTUN,
			State.KO,
		],
	},
	State.ATTACK: {
		"posture": Posture.STANDING,
		"free_move": false,
		"update_facing": false,
		"accepts_input_actions": false,
		"transitions": [
			State.IDLE,
			State.HITSTUN,
			State.KO,
		],
	},
	State.BLOCK: {
		"posture": Posture.STANDING,
		"free_move": false,
		"update_facing": true,
		"accepts_input_actions": false,
		"transitions": [
			State.IDLE,
			State.DODGE,
			State.BLOCKSTUN,
			State.KO,
		],
	},
	State.DODGE: {
		"posture": Posture.STANDING,
		"free_move": false,
		"update_facing": false,
		"accepts_input_actions": false,
		"transitions": [
			State.IDLE,
			State.HITSTUN,
			State.KO,
		],
	},
	State.HITSTUN: {
		"posture": Posture.STANDING,
		"free_move": false,
		"update_facing": false,
		"accepts_input_actions": false,
		"transitions": [
			State.IDLE,
			State.KO,
		],
	},
	State.BLOCKSTUN: {
		"posture": Posture.STANDING,
		"free_move": false,
		"update_facing": false,
		"accepts_input_actions": false,
		"transitions": [
			State.IDLE,
			State.KO,
		],
	},
	State.KO: {
		"posture": Posture.KO,
		"free_move": false,
		"update_facing": false,
		"accepts_input_actions": false,
		"transitions": [],
	},
	State.JUMP: {
		"posture": Posture.AIR,
		"free_move": false,
		"update_facing": false,
		"accepts_input_actions": false,
		"transitions": [
			State.IDLE,
			State.HITSTUN,
			State.KO,
		],
	},
	State.CROUCH: {
		"posture": Posture.CROUCHING,
		"free_move": false,
		"update_facing": true,
		"accepts_input_actions": false,
		"transitions": [
			State.IDLE,
			State.ATTACK,
			State.BLOCK,
			State.DODGE,
			State.HITSTUN,
			State.KO,
		],
	},
}

var current_state: int = State.IDLE
var posture: Posture = Posture.STANDING
var state_frame: int = 0


## Vérifie si la transition from_state -> to_state est explicitement autorisée par STATE_RULES.
static func is_transition_allowed(from_state: int, to_state: int) -> bool:
	if from_state == to_state:
		return false
	var rule: Dictionary = STATE_RULES.get(from_state, {})
	if rule.is_empty():
		return false
	var allowed: Array = rule["transitions"]
	return allowed.has(to_state)


func can_transition_to(next_state: int) -> bool:
	return is_transition_allowed(current_state, next_state)


func allows_free_movement() -> bool:
	return bool(STATE_RULES.get(current_state, {}).get("free_move", false))


func allows_facing_update() -> bool:
	return bool(STATE_RULES.get(current_state, {}).get("update_facing", false))


func accepts_input_actions() -> bool:
	return bool(STATE_RULES.get(current_state, {}).get("accepts_input_actions", false))


func advance_frame() -> void:
	state_frame += 1


## Tente une transition validée par STATE_RULES. Retourne false si l'état est identique ou interdit.
func transition_to(next_state: int) -> bool:
	if not can_transition_to(next_state):
		return false
	var previous := current_state
	var previous_posture := posture
	current_state = next_state
	state_frame = 0
	var next_posture: Posture = STATE_RULES[next_state]["posture"]
	if next_posture != previous_posture:
		posture = next_posture
		posture_changed.emit(previous_posture, posture)
	state_changed.emit(previous, current_state)
	return true


## Remise à zéro dédiée au début d'une manche (seul chemin autorisé pour sortir de KO).
## Préserve state_frame si le combattant est déjà en IDLE (compatibilité stricte avec
## la trace déterministe V0.5.0 vérifiée par la CI).
func reset() -> void:
	var previous := current_state
	var previous_posture := posture
	current_state = State.IDLE
	posture = Posture.STANDING
	if previous != current_state:
		state_frame = 0
	if previous_posture != posture:
		posture_changed.emit(previous_posture, posture)
	if previous != current_state:
		state_changed.emit(previous, current_state)


## Résout la priorité des actions volontaires dans un état libre (IDLE / WALK).
## Retourne l'état d'action à engager, ou -1 si le combattant reste en mouvement libre.
## Saut et accroupissement sont mutuellement exclusifs : maintenir crouch empêche jump.
func resolve_free_action(intent: FighterIntent, can_dodge: bool, has_buffered_attack: bool, can_jump: bool = false) -> int:
	if not accepts_input_actions():
		return -1
	for action in FREE_ACTION_PRIORITY:
		match action:
			State.DODGE:
				if intent.dodge and can_dodge and can_transition_to(State.DODGE):
					return State.DODGE
			State.BLOCK:
				if intent.block and can_transition_to(State.BLOCK):
					return State.BLOCK
			State.ATTACK:
				if has_buffered_attack and can_transition_to(State.ATTACK):
					return State.ATTACK
			State.JUMP:
				if intent.jump and not intent.crouch and can_jump and can_transition_to(State.JUMP):
					return State.JUMP
			State.CROUCH:
				if intent.crouch and can_jump and can_transition_to(State.CROUCH):
					return State.CROUCH
	return -1


## Résout la sortie ou l'interruption volontaire depuis BLOCK (DODGE prioritaire sur maintien garde).
## Retourne DODGE, IDLE ou -1 pour rester en BLOCK.
func resolve_block_action(intent: FighterIntent, can_dodge: bool) -> int:
	if current_state != State.BLOCK:
		return -1
	if intent.dodge and can_dodge and can_transition_to(State.DODGE):
		return State.DODGE
	if not intent.block and can_transition_to(State.IDLE):
		return State.IDLE
	return -1


## Résout la sortie ou l'interruption volontaire depuis CROUCH selon les priorités FSM.
## Le saut direct depuis CROUCH est strictement interdit (absent des transitions).
## Retourne DODGE, BLOCK, ATTACK, IDLE ou -1 pour rester en CROUCH.
func resolve_crouch_action(intent: FighterIntent, can_dodge: bool, has_buffered_attack: bool) -> int:
	if current_state != State.CROUCH:
		return -1
	if intent.dodge and can_dodge and can_transition_to(State.DODGE):
		return State.DODGE
	if intent.block and can_transition_to(State.BLOCK):
		return State.BLOCK
	if has_buffered_attack and can_transition_to(State.ATTACK):
		return State.ATTACK
	if not intent.crouch and can_transition_to(State.IDLE):
		return State.IDLE
	return -1
