extends Node
## Tests de gameplay du prototype (mission 003), exécutés en CI sans affichage :
##   godot --headless --path game --fixed-fps 60 res://tests/test_runner.tscn
## Chaque test crée une scène de combat neuve et la fait avancer frame par frame.
## Sortie : une ligne « TEST OK » ou « TEST ÉCHEC » par test, puis « TESTS OK n/n » et code 0,
## ou « TESTS ÉCHEC » et code 1.

const MAIN_SCENE := preload("res://scenes/main/main.tscn")
const ScriptedController := preload("res://tests/scripted_controller.gd")
const LIGHT_DAMAGE := 7.5
const HEAVY_DAMAGE := 17.5

var _name: String = ""
## Génération visuelle appliquée par _new_match : aucune (capsules, passe par défaut) ou les pantins
## animés (passe lancée avec « -- --generation=silhouette », mission 006).
var _generation = null
var _ok: bool = true
var _passed: int = 0
var _failed: int = 0


func _ready() -> void:
	if OS.get_cmdline_user_args().has("--generation=silhouette"):
		_generation = load("res://assets/visual/generation_silhouette_v05.tres")
		print("TEST INFO passe « pantins animés » : tous les scénarios de jeu sont rejoués avec la génération silhouette")
	var size := get_viewport().get_visible_rect().size
	print("TEST INFO viewport %s, fenêtre %s" % [size, DisplayServer.window_get_size()])
	await _test_touch_hold_moves_and_position_persists()
	await _test_touch_tap_triggers_attack()
	await _test_free_movement_within_arena()
	await _test_bodies_push_and_never_overlap()
	await _test_camera_does_not_drag_player_back()
	await _test_light_attack_hits_once_and_reacts()
	await _test_heavy_attack_stronger()
	await _test_missed_attack_does_nothing()
	await _test_block_reduces_damage()
	await _test_parry_negates_and_staggers()
	await _test_dodge_evades_attack()
	await _test_ko_victory_and_restart()
	await _test_time_out_victory()
	await _test_ai_approaches_and_attacks()
	# Mission 004 — stabilisation
	await _test_simultaneous_hits_trade()
	await _test_double_ko_is_a_draw()
	await _test_ai_side_ko_names_ai_winner()
	await _test_restart_by_touch_any_finger_without_phantom_attack()
	await _test_parry_mashing_does_not_rearm()
	await _test_multitouch_move_attack_and_guard()
	await _test_slide_between_arrows_switches_direction()
	await _test_ai_balance()
	# Mission 005 — générations visuelles
	if _generation == null:  # test propre aux capsules
		await _test_capsule_visual_identical_to_v041()
	await _test_silhouette_proportions_and_zones()
	await _test_silhouette_mirror()
	await _test_combat_identical_across_generations()
	# Mission 005, étape 3 — animations des silhouettes
	await _test_silhouette_strikes_in_hitbox()
	await _test_silhouette_animation_fluid_and_deterministic()
	await _test_silhouette_walk_feet_planted()
	# Mission 006 — intégration jouable
	await _test_game_starts_with_pantins_and_toggles()
	# Mission 012 — retrait propre du déplacement Z et préservation du couloir horizontal V0.5.0
	await _test_depth_removed_and_horizontal_locked()
	# Mission 015 — machine à états et postures
	await _test_state_machine_transitions_and_postures()
	await _test_state_machine_forbids_invalid_transitions()
	await _test_state_machine_action_priorities()
	await _test_state_machine_clean_exits_and_visual_sync()
	await _test_state_machine_ai_stability_and_valid_transitions()
	# Mission 013 — système de saut
	await _test_jump_physics_arc_and_from_idle_walk()
	await _test_jump_no_double_jump_hold_and_rapid_taps()
	await _test_jump_air_horizontal_movement_and_arena_bounds()
	await _test_jump_interactions_with_combat_states_and_reset()
	await _test_jump_touch_controls_visual_and_camera()
	await _test_jump_ai_stability_and_normal_combat()
	# Mission 014 — accroupissement
	await _test_crouch_transitions_hold_release_and_movement()
	await _test_crouch_mutual_exclusion_with_jump_and_fsm_rules()
	await _test_crouch_interactions_attack_block_dodge_hitstun_ko_reset()
	await _test_crouch_touch_controls_and_visual_sync()
	await _test_crouch_ai_stability_and_no_regression()
	# Mission 017 — classification des attaques, hitboxes dynamiques et hurtboxes par posture
	await _test_attack_data_classification_and_reference_values()
	await _test_dynamic_hitbox_independence_and_pre_active_configuration()
	await _test_hitbox_height_detection_hits_and_misses()
	await _test_hurtbox_posture_profiles_interruptions_and_reset()
	await _test_hitbox_height_vs_crouch_hurtbox_geometry()
	var total := _passed + _failed
	if _failed == 0:
		print("TESTS OK %d/%d" % [_passed, total])
		get_tree().quit(0)
	else:
		printerr("TESTS ÉCHEC %d/%d en échec" % [_failed, total])
		get_tree().quit(1)


# --- Outils ------------------------------------------------------------------------------

func _begin(test_name: String) -> void:
	_name = test_name
	_ok = true


func _end() -> void:
	if _ok:
		_passed += 1
		print("TEST OK     ", _name)
	else:
		_failed += 1
		printerr("TEST ÉCHEC  ", _name)


func _check(condition: bool, message: String) -> void:
	if not condition:
		_ok = false
		printerr("    ✗ ", message)


func _frames(count: int) -> void:
	for i in count:
		await get_tree().physics_frame


func _new_match(scripted_a: bool, scripted_b: bool):
	var m = MAIN_SCENE.instantiate()
	if _generation != null:
		_generation.apply_to(m)
	add_child(m)
	await _frames(1)
	if scripted_a:
		var ca := ScriptedController.new()
		m.add_child(ca)
		m.fighter_a.controller = ca
	if scripted_b:
		var cb := ScriptedController.new()
		m.add_child(cb)
		m.fighter_b.controller = cb
	return m


## Contrôleur de test d'un combattant (accès dynamique à ses commandes).
func _ctrl(fighter: Fighter):
	return fighter.controller


func _close(m: Node3D) -> void:
	m.queue_free()
	await _frames(2)


func _place(fighter: Fighter, x: float) -> void:
	fighter.global_position = Vector3(x, 0.0, 0.0)
	fighter.velocity = Vector3.ZERO


func _button_center(button: TouchScreenButton) -> Vector2:
	var local := button.texture_normal.get_size() * 0.5
	return button.get_viewport().get_final_transform() * (button.get_global_transform_with_canvas() * local)


func _touch(index: int, position: Vector2, pressed: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.index = index
	event.position = position
	event.pressed = pressed
	Input.parse_input_event(event)


func _control_center(control: Control) -> Vector2:
	return control.get_viewport().get_final_transform() * control.get_global_rect().get_center()


func _drag(index: int, from: Vector2, to: Vector2) -> void:
	var event := InputEventScreenDrag.new()
	event.index = index
	event.position = to
	event.relative = to - from
	Input.parse_input_event(event)


func _tap(index: int, position: Vector2) -> void:
	_touch(index, position, true)
	await _frames(2)
	_touch(index, position, false)
	await _frames(2)


func _states_during(fighter: Fighter, frames: int) -> Array:
	var seen: Array = []
	for i in frames:
		await get_tree().physics_frame
		if not seen.has(fighter.state):
			seen.append(fighter.state)
	return seen


# --- Déplacement -------------------------------------------------------------------------

func _test_touch_hold_moves_and_position_persists() -> void:
	_begin("Tactile : doigt maintenu = déplacement continu ; relâché = le combattant reste où il est")
	var m = await _new_match(false, true)
	var a: Fighter = m.fighter_a
	var button: TouchScreenButton = m.get_node("Interface/TouchControls/LeftPad/MoveLeft")
	var start := a.global_position.x
	_touch(0, _button_center(button), true)
	await _frames(10)
	_check(button.is_pressed(), "le bouton gauche n'est pas enfoncé par le toucher simulé")
	var mid := a.global_position.x
	await _frames(35)
	var held := a.global_position.x
	_check(mid < start - 0.05, "aucun déplacement après 10 frames (%.2f → %.2f)" % [start, mid])
	_check(held < mid - 0.5, "le déplacement ne continue pas tant que le doigt est posé (%.2f → %.2f)" % [mid, held])
	_touch(0, _button_center(button), false)
	await _frames(60)
	var after := a.global_position.x
	_check(not Input.is_action_pressed(&"move_left"), "l'action reste enfoncée après le relâchement")
	_check(after <= held + 0.01, "le combattant est revenu en arrière (%.2f → %.2f)" % [held, after])
	_check(after < start - 1.0, "la position finale n'est pas conservée (%.2f)" % after)
	await _close(m)
	_end()


func _test_touch_tap_triggers_attack() -> void:
	_begin("Tactile : un appui bref sur attaque légère déclenche une attaque")
	var m = await _new_match(false, true)
	var a: Fighter = m.fighter_a
	var button: TouchScreenButton = m.get_node("Interface/TouchControls/RightPad/LightAttack")
	_touch(1, _button_center(button), true)
	await _frames(2)
	_touch(1, _button_center(button), false)
	await _frames(2)
	_check(a.current_attack_id == 1, "aucune attaque déclenchée (id %d)" % a.current_attack_id)
	await _close(m)
	_end()


func _test_free_movement_within_arena() -> void:
	_begin("Déplacement libre dans les deux sens, arrêté aux limites de l'arène")
	var m = await _new_match(true, true)
	var a: Fighter = m.fighter_a
	_place(m.fighter_b, 6.0)
	_ctrl(a).move_axis = -1.0
	await _frames(400)
	_check(a.global_position.x >= -8.16 and a.global_position.x <= -8.0, "limite gauche non respectée (x = %.2f)" % a.global_position.x)
	_ctrl(a).move_axis = 1.0
	await _frames(120)
	_check(a.global_position.x > -4.0, "le retour vers la droite ne fonctionne pas (x = %.2f)" % a.global_position.x)
	_ctrl(a).move_axis = 0.0
	var stopped := a.global_position.x
	await _frames(60)
	_check(absf(a.global_position.x - stopped) < 0.3, "le combattant ne s'arrête pas (%.2f → %.2f)" % [stopped, a.global_position.x])
	await _close(m)
	_end()


func _test_bodies_push_and_never_overlap() -> void:
	_begin("Les corps ne se traversent pas : avancer pousse l'adversaire")
	var m = await _new_match(true, true)
	var a: Fighter = m.fighter_a
	var b: Fighter = m.fighter_b
	_place(a, -0.5)
	_place(b, 0.5)
	_ctrl(a).move_axis = 1.0
	var min_distance := 99.0
	for i in 90:
		await _frames(1)
		min_distance = minf(min_distance, absf(b.global_position.x - a.global_position.x))
	_check(min_distance >= 0.69, "chevauchement des corps (distance min %.2f m)" % min_distance)
	_check(b.global_position.x > 1.0, "l'adversaire n'a pas été poussé (x = %.2f)" % b.global_position.x)
	await _close(m)
	_end()


func _test_camera_does_not_drag_player_back() -> void:
	_begin("Caméra : après un pas puis l'arrêt, le combattant ne glisse pas à l'écran")
	var m = await _new_match(true, true)
	var a: Fighter = m.fighter_a
	var camera: Camera3D = m.camera
	_ctrl(a).move_axis = 1.0
	await _frames(20)
	_ctrl(a).move_axis = 0.0
	await _frames(15)
	var screen_stop := camera.unproject_position(a.global_position + Vector3(0, 0.9, 0)).x
	await _frames(90)
	var screen_later := camera.unproject_position(a.global_position + Vector3(0, 0.9, 0)).x
	_check(absf(screen_later - screen_stop) < 25.0, "le combattant glisse de %.0f px à l'écran après l'arrêt" % (screen_later - screen_stop))
	await _close(m)
	_end()


# --- Attaques et réactions ----------------------------------------------------------------

func _test_light_attack_hits_once_and_reacts() -> void:
	_begin("Attaque légère : touche une seule fois, réaction, recul et effet d'impact")
	var m = await _new_match(true, true)
	var a: Fighter = m.fighter_a
	var b: Fighter = m.fighter_b
	_place(a, -0.45)
	_place(b, 0.45)
	await _frames(1)
	_ctrl(a).press_light()
	var states := []
	var fx_seen := false
	for i in 30:
		await _frames(1)
		if not states.has(b.state):
			states.append(b.state)
		fx_seen = fx_seen or get_tree().get_nodes_in_group(&"impact_fx").size() > 0
	_check(is_equal_approx(b.health, b.max_health - LIGHT_DAMAGE), "vie attendue %.1f, obtenue %.1f" % [b.max_health - LIGHT_DAMAGE, b.health])
	_check(states.has(Fighter.State.HITSTUN), "aucune réaction (états vus : %s)" % [states])
	_check(b.global_position.x > 0.6, "aucun recul (x = %.2f)" % b.global_position.x)
	_check(fx_seen, "aucun effet visuel d'impact")
	await _frames(30)
	_check(get_tree().get_nodes_in_group(&"impact_fx").size() == 0, "l'effet d'impact ne disparaît pas")
	_check(b.state == Fighter.State.IDLE, "l'adversaire ne récupère pas après l'étourdissement")
	await _close(m)
	_end()


func _test_heavy_attack_stronger() -> void:
	_begin("Attaque lourde : plus de dégâts et plus de recul que la légère")
	var m = await _new_match(true, true)
	var a: Fighter = m.fighter_a
	var b: Fighter = m.fighter_b
	_place(a, -0.45)
	_place(b, 0.45)
	await _frames(1)
	_ctrl(a).press_heavy()
	await _frames(50)
	_check(is_equal_approx(b.health, b.max_health - HEAVY_DAMAGE), "vie attendue %.1f, obtenue %.1f" % [b.max_health - HEAVY_DAMAGE, b.health])
	_check(b.global_position.x > 1.0, "recul de l'attaque lourde trop faible (x = %.2f)" % b.global_position.x)
	await _close(m)
	_end()


func _test_missed_attack_does_nothing() -> void:
	_begin("Attaque hors de portée : aucun dégât")
	var m = await _new_match(true, true)
	var a: Fighter = m.fighter_a
	var b: Fighter = m.fighter_b
	_place(a, -1.5)
	_place(b, 1.5)
	await _frames(1)
	_ctrl(a).press_heavy()
	await _frames(50)
	_check(a.current_attack_id == 1, "l'attaque n'a pas été lancée")
	_check(b.health == b.max_health, "dégâts à distance (vie %.1f)" % b.health)
	await _close(m)
	_end()


# --- Défense -----------------------------------------------------------------------------

func _test_block_reduces_damage() -> void:
	_begin("Garde (bouclier maintenu) : dégâts réduits à 20 %, étourdissement de garde")
	var m = await _new_match(true, true)
	var a: Fighter = m.fighter_a
	var b: Fighter = m.fighter_b
	_place(a, -0.45)
	_place(b, 0.45)
	_ctrl(b).block = true
	await _frames(20)
	_ctrl(a).press_light()
	var states: Array = await _states_during(b, 30)
	_check(is_equal_approx(b.health, b.max_health - LIGHT_DAMAGE * 0.2), "vie attendue %.1f, obtenue %.1f" % [b.max_health - LIGHT_DAMAGE * 0.2, b.health])
	_check(states.has(Fighter.State.BLOCKSTUN), "pas d'étourdissement de garde (états : %s)" % [states])
	await _close(m)
	_end()


func _test_parry_negates_and_staggers() -> void:
	_begin("Parade (garde levée juste avant l'impact) : aucun dégât, l'attaquant est déséquilibré")
	var m = await _new_match(true, true)
	var a: Fighter = m.fighter_a
	var b: Fighter = m.fighter_b
	_place(a, -0.45)
	_place(b, 0.45)
	await _frames(1)
	_ctrl(a).press_light()
	_ctrl(b).block = true
	var states: Array = await _states_during(a, 30)
	_check(b.health == b.max_health, "la parade n'a pas annulé les dégâts (vie %.1f)" % b.health)
	_check(states.has(Fighter.State.HITSTUN), "l'attaquant n'est pas déséquilibré (états : %s)" % [states])
	await _close(m)
	_end()


func _test_dodge_evades_attack() -> void:
	_begin("Esquive (double flèche) : un pas de côté invulnérable évite le coup")
	var m = await _new_match(true, true)
	var a: Fighter = m.fighter_a
	var b: Fighter = m.fighter_b
	_place(a, -0.45)
	_place(b, 0.45)
	await _frames(1)
	_ctrl(a).press_heavy()
	await _frames(8)
	var before_x := b.global_position.x
	_ctrl(b).press_dodge()
	var states: Array = await _states_during(b, 40)
	_check(states.has(Fighter.State.DODGE), "l'esquive ne s'est pas déclenchée (états : %s)" % [states])
	_check(b.health == b.max_health, "l'esquive n'a pas évité le coup (vie %.1f)" % b.health)
	_check(b.global_position.x > before_x + 0.5, "aucun déplacement d'esquive (%.2f → %.2f)" % [before_x, b.global_position.x])
	await _close(m)
	_end()


# --- Fin de combat -----------------------------------------------------------------------

func _test_ko_victory_and_restart() -> void:
	_begin("K.O. : vainqueur affiché, puis « Rejouer » relance un combat neuf")
	var m = await _new_match(true, true)
	var a: Fighter = m.fighter_a
	var b: Fighter = m.fighter_b
	_place(a, -0.45)
	_place(b, 0.45)
	b.health = 5.0
	await _frames(1)
	_ctrl(a).press_light()
	await _frames(30)
	var overlay: ResultOverlay = m.result_overlay
	_check(b.state == Fighter.State.KO, "l'adversaire n'est pas K.O. (état %s)" % b.state)
	_check(m.match_over, "le combat n'est pas terminé")
	_check(m.winner == a, "mauvais vainqueur")
	_check(overlay.visible, "l'écran de victoire n'est pas affiché")
	_check(overlay.result_text().contains(a.display_name), "le nom du vainqueur n'est pas affiché (« %s »)" % overlay.result_text())
	_ctrl(a).press_light()
	await _frames(30)
	_check(a.current_attack_id == 1, "le combattant agit encore après la fin du combat")
	overlay.restart_button().pressed.emit()
	await _frames(2)
	_check(not overlay.visible, "l'écran de victoire reste affiché après « Rejouer »")
	_check(not m.match_over, "le combat ne redémarre pas")
	_check(a.health == a.max_health and b.health == b.max_health, "les vies ne sont pas remises à neuf")
	_check(b.state == Fighter.State.IDLE, "l'adversaire est toujours K.O.")
	_check(is_equal_approx(a.global_position.x, -1.5) and is_equal_approx(b.global_position.x, 1.5), "positions de départ non restaurées")
	_ctrl(a).press_light()
	await _frames(3)
	_check(a.current_attack_id == 2, "le joueur ne peut plus agir après « Rejouer »")
	await _close(m)
	_end()


func _test_time_out_victory() -> void:
	_begin("Fin du temps : le combattant le plus en vie l'emporte")
	var m = await _new_match(true, true)
	m.fighter_b.health = 60.0
	m._time_left = 0.05
	await _frames(5)
	_check(m.match_over, "le combat ne se termine pas à la fin du temps")
	_check(m.winner == m.fighter_a, "mauvais vainqueur au temps")
	_check(m.result_overlay.result_text().contains(m.fighter_a.display_name), "vainqueur non affiché")
	await _close(m)
	_end()


# --- IA ----------------------------------------------------------------------------------

func _test_ai_approaches_and_attacks() -> void:
	_begin("IA : Mabé s'approche, attaque et touche Tandé ; elle n'est pas immobile")
	var m = await _new_match(true, false)
	var a: Fighter = m.fighter_a
	var b: Fighter = m.fighter_b
	var idle_frames := 0
	var idle_run := 0
	var longest_idle := 0
	var moved := 0.0
	var last_x := b.global_position.x
	for i in 600:
		await _frames(1)
		if b.state == Fighter.State.IDLE:
			idle_frames += 1
			idle_run += 1
			longest_idle = maxi(longest_idle, idle_run)
		else:
			idle_run = 0
		moved += absf(b.global_position.x - last_x)
		last_x = b.global_position.x
	_check(b.current_attack_id >= 3, "l'IA attaque trop peu (%d attaques en 10 s)" % b.current_attack_id)
	_check(a.health < a.max_health, "l'IA n'a jamais touché Tandé")
	_check(moved > 1.0, "l'IA ne se déplace pas (%.2f m parcourus)" % moved)
	_check(longest_idle < 120, "l'IA reste immobile %d frames d'affilée (plus de 2 s)" % longest_idle)
	print("    IA : %d attaques, Tandé à %.1f PV, %.1f m parcourus, %d frames immobile (au plus %d d'affilée)" % [b.current_attack_id, a.health, moved, idle_frames, longest_idle])
	await _close(m)
	_end()


# --- Mission 004 : cohérence de fin de combat ----------------------------------------------

func _test_simultaneous_hits_trade() -> void:
	_begin("Coups simultanés : les deux combattants sont touchés (aucun avantage lié à l'ordre)")
	var m = await _new_match(true, true)
	var a: Fighter = m.fighter_a
	var b: Fighter = m.fighter_b
	_place(a, -0.45)
	_place(b, 0.45)
	await _frames(1)
	_ctrl(a).press_light()
	_ctrl(b).press_light()
	await _frames(30)
	_check(is_equal_approx(a.health, a.max_health - LIGHT_DAMAGE), "Tandé n'a pas été touché (vie %.1f)" % a.health)
	_check(is_equal_approx(b.health, b.max_health - LIGHT_DAMAGE), "Mabé n'a pas été touchée (vie %.1f)" % b.health)
	await _close(m)
	_end()


func _test_double_ko_is_a_draw() -> void:
	_begin("Double K.O. simultané : égalité, aucun vainqueur")
	var m = await _new_match(true, true)
	var a: Fighter = m.fighter_a
	var b: Fighter = m.fighter_b
	_place(a, -0.45)
	_place(b, 0.45)
	a.health = 5.0
	b.health = 5.0
	await _frames(1)
	_ctrl(a).press_light()
	_ctrl(b).press_light()
	await _frames(30)
	_check(a.state == Fighter.State.KO and b.state == Fighter.State.KO, "les deux ne sont pas K.O. (états %s / %s)" % [a.state, b.state])
	_check(m.match_over and m.winner == null, "un vainqueur a été désigné pour un double K.O.")
	_check(m.result_overlay.result_text().contains("égalité"), "égalité non affichée (« %s »)" % m.result_overlay.result_text())
	await _close(m)
	_end()


func _test_ai_side_ko_names_ai_winner() -> void:
	_begin("K.O. infligé par Mabé : Mabé est désignée vainqueur")
	var m = await _new_match(true, true)
	var a: Fighter = m.fighter_a
	var b: Fighter = m.fighter_b
	_place(a, -0.45)
	_place(b, 0.45)
	a.health = 5.0
	await _frames(1)
	_ctrl(b).press_light()
	await _frames(30)
	_check(m.winner == b, "mauvais vainqueur")
	_check(m.result_overlay.result_text().contains(b.display_name), "nom de Mabé absent (« %s »)" % m.result_overlay.result_text())
	await _close(m)
	_end()


func _test_restart_by_touch_any_finger_without_phantom_attack() -> void:
	_begin("« Rejouer » au doigt (1er ou 2e doigt), deux revanches de suite, sans attaque fantôme")
	var m = await _new_match(false, true)
	var a: Fighter = m.fighter_a
	var b: Fighter = m.fighter_b
	var overlay: ResultOverlay = m.result_overlay
	var light: TouchScreenButton = m.get_node("Interface/TouchControls/RightPad/LightAttack")
	var left: TouchScreenButton = m.get_node("Interface/TouchControls/LeftPad/MoveLeft")
	var restarts := [0]
	overlay.restart_requested.connect(func() -> void: restarts[0] += 1)
	# Manche 1 : K.O. au doigt, tap pendant l'écran de victoire, doigt posé sur une flèche,
	# puis « Rejouer » avec un deuxième doigt.
	_place(a, -0.45)
	_place(b, 0.45)
	b.health = 5.0
	await _tap(1, _button_center(light))
	await _frames(30)
	_check(overlay.visible, "écran de victoire absent après le K.O.")
	await _tap(1, _button_center(light))
	_touch(0, _button_center(left), true)
	await _frames(5)
	await _tap(1, _control_center(overlay.restart_button()))
	_check(restarts[0] == 1, "« Rejouer » (2e doigt) : %d revanche(s) demandée(s) au lieu de 1" % restarts[0])
	_check(not m.match_over and not overlay.visible, "le combat n'a pas redémarré")
	var attacks_before := a.current_attack_id
	var x_before := a.global_position.x
	await _frames(15)
	_check(a.current_attack_id == attacks_before, "attaque fantôme après la revanche (tap fait pendant l'écran de victoire)")
	_check(a.global_position.x < x_before - 0.2, "le doigt resté sur la flèche ne déplace pas le combattant après la revanche")
	_touch(0, _button_center(left), false)
	await _frames(5)
	# Manche 2 : nouveau K.O., « Rejouer » avec le premier doigt (clic émulé par Android).
	_place(a, -0.45)
	_place(b, 0.45)
	b.health = 5.0
	await _frames(2)
	await _tap(1, _button_center(light))
	await _frames(30)
	_check(overlay.visible, "écran de victoire absent au 2e K.O.")
	await _tap(0, _control_center(overlay.restart_button()))
	_check(restarts[0] == 2, "« Rejouer » (1er doigt) : %d revanche(s) au total au lieu de 2" % restarts[0])
	_check(not m.match_over and b.health == b.max_health and b.state == Fighter.State.IDLE, "la 2e revanche ne remet pas le combat à neuf")
	await _close(m)
	_end()


# --- Mission 004 : parade et commandes tactiles -------------------------------------------

func _test_parry_mashing_does_not_rearm() -> void:
	_begin("Parade : marteler le bouclier ne rouvre pas la fenêtre (simple garde)")
	var m = await _new_match(true, true)
	var a: Fighter = m.fighter_a
	var b: Fighter = m.fighter_b
	_place(a, -0.45)
	_place(b, 0.45)
	await _frames(1)
	_ctrl(a).press_heavy()
	_ctrl(b).block = true
	await _frames(3)
	_ctrl(b).block = false
	await _frames(6)
	_ctrl(b).block = true
	var states: Array = await _states_during(a, 40)
	_check(is_equal_approx(b.health, b.max_health - HEAVY_DAMAGE * 0.2), "attendu une garde simple (vie %.1f), obtenu %.1f" % [b.max_health - HEAVY_DAMAGE * 0.2, b.health])
	_check(not states.has(Fighter.State.HITSTUN), "l'attaquant a été déséquilibré : la parade s'est rouverte")
	await _close(m)
	_end()


func _test_multitouch_move_attack_and_guard() -> void:
	_begin("Multitouch : flèche maintenue + attaque d'un autre doigt, puis + bouclier maintenu")
	var m = await _new_match(false, true)
	var a: Fighter = m.fighter_a
	var left: TouchScreenButton = m.get_node("Interface/TouchControls/LeftPad/MoveLeft")
	var light: TouchScreenButton = m.get_node("Interface/TouchControls/RightPad/LightAttack")
	var block: TouchScreenButton = m.get_node("Interface/TouchControls/RightPad/Block")
	_touch(0, _button_center(left), true)
	await _frames(10)
	await _tap(1, _button_center(light))
	_check(a.current_attack_id == 1, "l'attaque d'un 2e doigt n'est pas prise en compte pendant le déplacement")
	_check(Input.is_action_pressed(&"move_left"), "la flèche a été relâchée par le 2e doigt")
	await _frames(30)
	var x1 := a.global_position.x
	await _frames(10)
	_check(a.global_position.x < x1 - 0.2, "le déplacement ne reprend pas après l'attaque")
	_touch(2, _button_center(block), true)
	await _frames(10)
	_check(a.state == Fighter.State.BLOCK, "le bouclier maintenu par un autre doigt ne met pas en garde (état %s)" % a.state)
	var x2 := a.global_position.x
	await _frames(20)
	_check(absf(a.global_position.x - x2) < 0.2, "le combattant avance en garde")
	_touch(2, _button_center(block), false)
	await _frames(15)
	_check(a.state == Fighter.State.WALK, "le déplacement ne reprend pas après la garde (état %s)" % a.state)
	_touch(0, _button_center(left), false)
	await _frames(5)
	_check(not Input.is_action_pressed(&"move_left") and not Input.is_action_pressed(&"block"), "des actions restent enfoncées après relâchement")
	await _close(m)
	_end()


func _test_slide_between_arrows_switches_direction() -> void:
	_begin("Glisser le doigt d'une flèche à l'autre change de direction sans relever le doigt")
	var m = await _new_match(false, true)
	var a: Fighter = m.fighter_a
	var left: TouchScreenButton = m.get_node("Interface/TouchControls/LeftPad/MoveLeft")
	var right: TouchScreenButton = m.get_node("Interface/TouchControls/LeftPad/MoveRight")
	var from := _button_center(left)
	var to := _button_center(right)
	_touch(0, from, true)
	await _frames(20)
	_drag(0, from, to)
	await _frames(3)
	_check(not Input.is_action_pressed(&"move_left") and Input.is_action_pressed(&"move_right"), "la flèche n'a pas changé en glissant")
	var x := a.global_position.x
	await _frames(35)
	_check(a.global_position.x > x + 0.2, "le combattant ne repart pas vers la droite")
	_touch(0, to, false)
	await _frames(3)
	_check(not Input.is_action_pressed(&"move_right"), "la flèche droite reste enfoncée")
	await _close(m)
	_end()


# --- Mission 004 : équilibrage de l'IA ----------------------------------------------------

func _simulate_round(seed_value: int, mode: String) -> Dictionary:
	var m = await _new_match(true, false)
	var a: Fighter = m.fighter_a
	var b: Fighter = m.fighter_b
	var ai: AIController = b.controller
	ai.rng_seed = seed_value
	ai.reset()
	var ctrl = _ctrl(a)
	var frames := 0
	var limit: int = m.round_seconds * 60 + 30
	while not m.match_over and frames < limit:
		if mode == "spam":
			var dx := b.global_position.x - a.global_position.x
			ctrl.move_axis = signf(dx) if absf(dx) > 0.9 else 0.0
			if absf(dx) <= 1.0 and (a.state == Fighter.State.IDLE or a.state == Fighter.State.WALK):
				ctrl.press_light()
		await _frames(1)
		frames += 1
	var winner := "égalité"
	if m.winner == a:
		winner = "Tandé"
	elif m.winner == b:
		winner = "Mabé"
	var result := {
		"winner": winner, "seconds": frames / 60.0, "ko": a.state == Fighter.State.KO or b.state == Fighter.State.KO,
		"tande": a.health, "mabe": b.health, "ai_attacks": b.current_attack_id, "player_attacks": a.current_attack_id,
	}
	await _close(m)
	return result


func _test_ai_balance() -> void:
	_begin("Équilibrage IA (mesure) : un joueur passif tient au moins 12 s ; contre un joueur qui martèle, les deux combattants sont touchés")
	var seeds := [20261119, 7, 99]
	for seed_value in seeds:
		var r: Dictionary = await _simulate_round(seed_value, "idle")
		print("    BALANCE joueur passif   graine %8d : %s gagne en %5.1f s, Tandé %5.1f PV, Mabé %5.1f PV, %2d attaques IA" % [seed_value, r["winner"], r["seconds"], r["tande"], r["mabe"], r["ai_attacks"]])
		_check(r["winner"] == "Mabé" and r["ko"], "contre un joueur passif, l'IA doit gagner par K.O. (graine %d)" % seed_value)
		_check(r["seconds"] >= 12.0 and r["seconds"] <= 60.0, "K.O. d'un joueur passif en %.1f s, hors de la plage 12–60 s (graine %d)" % [r["seconds"], seed_value])
	for seed_value in seeds:
		var r: Dictionary = await _simulate_round(seed_value, "spam")
		print("    BALANCE joueur marteleur graine %8d : %s gagne en %5.1f s, Tandé %5.1f PV, Mabé %5.1f PV, %2d attaques IA, %3d attaques joueur" % [seed_value, r["winner"], r["seconds"], r["tande"], r["mabe"], r["ai_attacks"], r["player_attacks"]])
		_check(r["tande"] < 100.0, "le marteleur gagne sans être touché (graine %d) : l'IA ne se défend pas" % seed_value)
		_check(r["mabe"] < 100.0, "l'IA gagne sans être touchée par le marteleur (graine %d)" % seed_value)
	_end()


# --- Mission 005 : générations visuelles ---------------------------------------------------

const CAPSULE_VISUAL_SCENE := preload("res://scenes/fighters/visuals/capsule_v04.tscn")


func _test_capsule_visual_identical_to_v041() -> void:
	_begin("Visuel capsule (ancienne génération) : structure et poses identiques à V0.4.1, génération sélectionnable")
	var m = await _new_match(true, true)
	var a: Fighter = m.fighter_a
	var b: Fighter = m.fighter_b
	for f: Fighter in [a, b]:
		var v: Node3D = f.get_node("Visual")
		_check(v is CapsuleVisual, "%s : le visuel par défaut n'est pas la génération capsule" % f.display_name)
		_check(_same_v3((v.get_node("Body") as Node3D).position, Vector3(0, 0.9, 0))
			and _same_v3((v.get_node("FacingMarker") as Node3D).position, Vector3(0.32, 1.6, 0))
			and _same_v3((v.get_node("ArmPivot") as Node3D).position, Vector3(0, 1.3, 0.22))
			and _same_v3((v.get_node("ArmPivot/Arm") as Node3D).position, Vector3(0.25, 0, 0))
			and _same_v3((v.get_node("Shield") as Node3D).position, Vector3(0.48, 1.2, 0)),
			"%s : position des pièces différente de V0.4.1" % f.display_name)
		var body := (v.get_node("Body") as MeshInstance3D).mesh as CapsuleMesh
		_check(body != null and is_equal_approx(body.radius, 0.35) and is_equal_approx(body.height, 1.8), "%s : corps différent de V0.4.1" % f.display_name)
		_check(_same_v3(((v.get_node("ArmPivot/Arm") as MeshInstance3D).mesh as BoxMesh).size, Vector3(0.5, 0.13, 0.13)), "%s : bras différent de V0.4.1" % f.display_name)
		_check(_same_v3(((v.get_node("Shield") as MeshInstance3D).mesh as BoxMesh).size, Vector3(0.06, 0.75, 0.55)), "%s : bouclier différent de V0.4.1" % f.display_name)
		_check(_capsule_color(f).is_equal_approx(f.body_color), "%s : couleur du corps différente" % f.display_name)

	# Séquence couvrant tous les états ; chaque frame, la pose est comparée à la formule de V0.4.1.
	var ca = _ctrl(a)
	var cb = _ctrl(b)
	var red := Color(1.0, 0.3, 0.25)
	var parry_color := Color(1.0, 1.0, 0.85)
	var compared := 0
	var mismatches := 0
	var red_frames_b := 0
	var parry_frames_b := 0
	var states_seen := {}
	for frame in 420:
		match frame:
			0, 60, 170, 210, 270, 330:
				_place(a, -0.45)
				_place(b, 0.45)
			10:
				ca.press_light()  # A touche B : coup reçu, éclair rouge
			62:
				ca.block = true  # A garde depuis longtemps...
			100:
				cb.press_heavy()  # ... B frappe lourd : coup bloqué
			160:
				ca.block = false
			175:
				ca.press_dodge()  # esquive
			215:
				cb.press_light()  # B attaque...
			217:
				ca.block = true  # ... A lève la garde juste avant l'impact : parade, B déséquilibré
			260:
				ca.block = false
			275:
				ca.move_axis = -1.0  # marche
			290:
				ca.move_axis = 0.0
			332:
				b.health = 1.0
			333:
				ca.press_light()  # K.O.
		await _frames(1)
		for f: Fighter in [a, b]:
			states_seen[f.state] = true
			# Hors arrêt sur image et hors frame où le système de dégâts vient de changer l'état
			# (le visuel n'est alors pas encore mis à jour, dans V0.4.1 comme maintenant).
			if f.get_state_frame() >= 1 and int(f.get("_freeze_frames")) == 0:
				compared += 1
				if not _capsule_pose_matches_v041(f):
					mismatches += 1
		var color_b := _capsule_color(b)
		if frame < 60 and color_b.is_equal_approx(red):
			red_frames_b += 1
		if frame >= 210 and frame < 270 and color_b.is_equal_approx(parry_color):
			parry_frames_b += 1
	_check(mismatches == 0, "%d poses sur %d diffèrent de la formule de V0.4.1" % [mismatches, compared])
	_check(compared >= 600, "trop peu de frames comparées (%d)" % compared)
	for s in [Fighter.State.IDLE, Fighter.State.WALK, Fighter.State.ATTACK, Fighter.State.BLOCK, Fighter.State.DODGE,
			Fighter.State.HITSTUN, Fighter.State.BLOCKSTUN, Fighter.State.KO]:
		_check(states_seen.has(s), "état %s non couvert par la séquence" % Fighter.State.keys()[s])
	_check(red_frames_b == 6, "éclair rouge du coup reçu : %d frames au lieu de 6" % red_frames_b)
	_check(parry_frames_b == 6, "éclair du déséquilibre après parade : %d frames au lieu de 6" % parry_frames_b)
	print("    VISUEL capsule : %d poses comparées à V0.4.1, %d différences ; éclairs %d et %d frames" % [compared, mismatches, red_frames_b, parry_frames_b])
	await _close(m)

	# La génération visuelle se choisit par la propriété visual_scene du combattant.
	var m2 = MAIN_SCENE.instantiate()
	(m2.get_node("Fighters/FighterA") as Fighter).visual_scene = CAPSULE_VISUAL_SCENE
	add_child(m2)
	await _frames(2)
	var fa: Fighter = m2.fighter_a
	var visuals := fa.get_children().filter(func(c: Node) -> bool: return c.name == "Visual")
	_check(visuals.size() == 1 and visuals[0] is CapsuleVisual, "visual_scene ne remplace pas proprement le visuel")
	await _close(m2)
	_end()


## Pose de la génération capsule selon la formule de Fighter._update_visuals() de V0.4.1,
## recopiée telle quelle comme référence.
func _capsule_pose_matches_v041(f: Fighter) -> bool:
	var state_frame := f.get_state_frame()
	var arm_x := 0.0
	var arm_scale := 1.0
	var lean := 0.0
	if f.state == Fighter.State.ATTACK and f.current_attack != null:
		var attack := f.current_attack
		arm_scale = attack.arm_scale
		if state_frame <= attack.startup_frames:
			var t := float(state_frame) / attack.startup_frames
			arm_x = -0.15 * t
			lean = 0.08 * t
		elif state_frame <= attack.startup_frames + attack.active_frames:
			arm_x = 0.32
			lean = -0.18 * arm_scale
		else:
			var t := float(state_frame - attack.startup_frames - attack.active_frames) / attack.recovery_frames
			arm_x = 0.32 * (1.0 - t)
			lean = -0.18 * arm_scale * (1.0 - t)
	elif f.state == Fighter.State.HITSTUN:
		lean = 0.25
	elif f.state == Fighter.State.KO:
		lean = 1.35
	var scale_y := 0.85 if f.is_invulnerable() and f.state == Fighter.State.DODGE else 1.0
	var v: Node3D = f.get_node("Visual")
	var pivot: Node3D = v.get_node("ArmPivot")
	return is_equal_approx(pivot.position.x, arm_x) \
		and pivot.scale.is_equal_approx(Vector3(arm_scale, arm_scale, arm_scale)) \
		and is_equal_approx(v.rotation.z, lean) \
		and is_equal_approx(v.scale.y, scale_y) \
		and (v.get_node("Shield") as Node3D).visible == f.is_blocking()


func _capsule_color(f: Fighter) -> Color:
	var mesh := f.get_node("Visual/Body") as MeshInstance3D
	return (mesh.material_override as StandardMaterial3D).albedo_color


func _same_v3(u: Vector3, w: Vector3) -> bool:
	return u.is_equal_approx(w)


# --- Mission 005, étape 2 : génération silhouette (environnement de revue) ----------------

const SILHOUETTE_GENERATION := preload("res://assets/visual/generation_silhouette_v05.tres")


func _new_match_with(generation):
	var m = MAIN_SCENE.instantiate()
	if generation != null:
		generation.apply_to(m)
	add_child(m)
	await _frames(1)
	var ca := ScriptedController.new()
	m.add_child(ca)
	m.fighter_a.controller = ca
	var cb := ScriptedController.new()
	m.add_child(cb)
	m.fighter_b.controller = cb
	return m


func _test_silhouette_proportions_and_zones() -> void:
	_begin("Silhouettes : tête à 8 cm au plus de sa zone, pieds au sol, torse dans sa zone ; silhouettes distinctes d'au moins 15 %")
	var m = await _new_match_with(SILHOUETTE_GENERATION)
	var a: Fighter = m.fighter_a
	var b: Fighter = m.fighter_b
	_place(a, -1.0)
	_place(b, 1.0)
	var ratios := {}
	for pose: StringName in [&"attente", &"garde"]:
		_ctrl(a).block = pose == &"garde"
		_ctrl(b).block = pose == &"garde"
		await _frames(6)
		for f: Fighter in [a, b]:
			var v := f.get_node("Visual") as SilhouetteVisual
			_check(v != null, "%s : la génération silhouette n'est pas appliquée" % f.display_name)
			if v == null:
				continue
			_check(v.current_pose() == pose, "%s : pose %s au lieu de %s" % [f.display_name, v.current_pose(), pose])
			var head := v.joint_global(&"head")
			var zone := (f.get_node("Hurtboxes/Head/CollisionShape3D") as Node3D).global_position
			var offset := Vector2(head.x - zone.x, head.y - zone.y).length()
			_check(offset <= 0.08, "%s (%s) : tête à %.1f cm du centre de sa zone" % [f.display_name, pose, offset * 100.0])
			var feet := v.lowest_point_global()
			_check(feet >= -0.01 and feet <= 0.02, "%s (%s) : pieds à %.1f cm du sol" % [f.display_name, pose, feet * 100.0])
			var torso := f.get_node("Hurtboxes/Torso/CollisionShape3D") as CollisionShape3D
			var half := (torso.shape as BoxShape3D).size * 0.5
			for joint: StringName in [&"waist", &"chest"]:
				var p := v.joint_global(joint) - torso.global_position
				_check(absf(p.x) <= half.x and absf(p.y) <= half.y, "%s (%s) : %s hors de la zone du torse" % [f.display_name, pose, joint])
			var ratio := v.extent_ratio()
			ratios["%s/%s" % [f.display_name, pose]] = ratio
			print("    SILHOUETTE %s, %s : tête à %.1f cm de sa zone, pieds à %+.1f cm, largeur/hauteur %.3f" % [f.display_name, pose, offset * 100.0, feet * 100.0, ratio])
		if ratios.has("%s/%s" % [a.display_name, pose]) and ratios.has("%s/%s" % [b.display_name, pose]):
			var diff: float = float(ratios["%s/%s" % [b.display_name, pose]]) / float(ratios["%s/%s" % [a.display_name, pose]]) - 1.0
			_check(diff >= 0.15, "silhouettes trop proches (%s) : écart %.0f %%" % [pose, diff * 100.0])
			print("    SILHOUETTE écart Mabé / Tandé (%s) : %.0f %%" % [pose, diff * 100.0])
	await _close(m)
	_end()


func _test_silhouette_mirror() -> void:
	_begin("Silhouettes : miroir 2D, le bras avant reste devant et le poing avant vers l'adversaire, dans les deux orientations")
	var m = await _new_match_with(SILHOUETTE_GENERATION)
	var a: Fighter = m.fighter_a
	var b: Fighter = m.fighter_b
	for side: float in [1.0, -1.0]:
		_place(a, -1.0 * side)
		_place(b, 1.0 * side)
		await _frames(6)
		for f: Fighter in [a, b]:
			var v := f.get_node("Visual") as SilhouetteVisual
			if v == null:
				_check(false, "%s : la génération silhouette n'est pas appliquée" % f.display_name)
				continue
			var chest := v.joint_global(&"chest")
			var near := v.joint_global(&"wrist_n")
			var far := v.joint_global(&"wrist_f")
			var looking := "à droite" if f.facing > 0.0 else "à gauche"
			_check(near.z > chest.z and far.z < chest.z, "%s regardant %s : bras avant et bras arrière inversés" % [f.display_name, looking])
			_check((near.x - f.global_position.x) * f.facing > 0.0, "%s regardant %s : poing avant du mauvais côté" % [f.display_name, looking])
	await _close(m)
	_end()


func _test_combat_identical_across_generations() -> void:
	_begin("Combat identique quelle que soit la génération visuelle (capsule ou silhouette) : positions, états et vie, frame par frame")
	var with_capsule: PackedStringArray = await _record_fight(null)
	var with_silhouette: PackedStringArray = await _record_fight(SILHOUETTE_GENERATION)
	var first := -1
	for i in mini(with_capsule.size(), with_silhouette.size()):
		if with_capsule[i] != with_silhouette[i]:
			first = i
			break
	_check(with_capsule.size() == with_silhouette.size() and first == -1,
		"première différence à la frame %d : « %s » / « %s »" % [first, with_capsule[maxi(first, 0)], with_silhouette[maxi(first, 0)]])
	print("    GÉNÉRATIONS : %d frames comparées, %s" % [with_capsule.size(), "identiques" if first == -1 else "différentes"])
	_end()


func _record_fight(generation) -> PackedStringArray:
	var m = await _new_match_with(generation)
	var a: Fighter = m.fighter_a
	var b: Fighter = m.fighter_b
	var ca = _ctrl(a)
	var cb = _ctrl(b)
	var trace := PackedStringArray()
	_place(a, -1.2)
	_place(b, 1.2)
	for frame in 480:
		match frame:
			5:
				ca.move_axis = 1.0
			30:
				ca.move_axis = 0.0
			40:
				ca.press_light()
			90:
				cb.move_axis = -1.0
			110:
				cb.move_axis = 0.0
			115:
				cb.press_heavy()
			118:
				ca.block = true
			200:
				ca.block = false
			210:
				ca.press_dodge()
			250:
				cb.press_light()
			300:
				ca.move_axis = 1.0
			330:
				ca.move_axis = 0.0
			335:
				ca.press_heavy()
			400:
				cb.block = true
			405:
				ca.press_light()
			440:
				cb.block = false
		await _frames(1)
		trace.append("%d %d %d %.5f %.5f %.3f %.3f %d %d" % [frame, a.state, b.state, a.global_position.x, b.global_position.x,
			a.health, b.health, a.get_state_frame(), b.get_state_frame()])
	await _close(m)
	return trace


# --- Mission 005, étape 3 : animations des silhouettes -------------------------------------

func _inside_hitbox(f: Fighter, p: Vector3) -> bool:
	var shape := f.hitbox.get_node("CollisionShape3D") as CollisionShape3D
	var half := (shape.shape as BoxShape3D).size * 0.5
	var d := p - shape.global_position
	return absf(d.x) <= half.x and absf(d.y) <= half.y and absf(d.z) <= half.z


func _test_silhouette_strikes_in_hitbox() -> void:
	_begin("Animations : le poing qui frappe est dans la zone de frappe à chaque image active et le coup part à la première (Tandé, Mabé, légère, lourde, deux orientations)")
	for side: float in [1.0, -1.0]:
		var m = await _new_match_with(SILHOUETTE_GENERATION)
		var a: Fighter = m.fighter_a
		var b: Fighter = m.fighter_b
		_place(a, -1.2 * side)
		_place(b, 1.2 * side)
		await _frames(8)
		for f: Fighter in [a, b]:
			var v := f.get_node("Visual") as SilhouetteVisual
			for heavy: bool in [false, true]:
				var attack: AttackData = f.heavy_attack if heavy else f.light_attack
				var wrist: StringName = &"wrist_f" if heavy else &"wrist_n"
				if heavy:
					_ctrl(f).press_heavy()
				else:
					_ctrl(f).press_light()
				var active := 0
				var inside := 0
				var before := -INF
				var contact := -INF
				for i in 90:
					await _frames(1)
					if i > 2 and f.state != Fighter.State.ATTACK:
						break
					var fist := v.joint_global(wrist)
					var reach := (fist.x - f.global_position.x) * f.facing
					if f.get_state_frame() == attack.startup_frames:
						before = reach
					if f.hitbox.is_active():
						active += 1
						if f.get_state_frame() == attack.startup_frames + 1:
							contact = reach
						if _inside_hitbox(f, fist):
							inside += 1
				var label := "%s, %s, regard %s" % [f.display_name, "lourde" if heavy else "légère", "à droite" if f.facing > 0.0 else "à gauche"]
				_check(active == attack.active_frames, "%s : %d images actives au lieu de %d" % [label, active, attack.active_frames])
				_check(inside == active, "%s : poing hors de la zone de frappe sur %d image(s) active(s)" % [label, active - inside])
				_check(contact > before + 0.01, "%s : l'allonge maximale n'est pas atteinte à la première image active (%.2f m puis %.2f m)" % [label, before, contact])
				if side > 0.0:
					print("    COUP %s : %d/%d images actives avec le poing dans la zone ; allonge %.2f m à la fin de la préparation, %.2f m à l'impact" % [label, inside, active, before, contact])
				await _frames(12)
		await _close(m)
	_end()


func _test_silhouette_animation_fluid_and_deterministic() -> void:
	_begin("Animations : déterministes (deux combats identiques donnent les mêmes poses) et fluides (aucun saut de plus de 25 cm ni de 40° d'une image à l'autre)")
	var first: Dictionary = await _animation_trace()
	var second: Dictionary = await _animation_trace()
	_check(first["trace"] == second["trace"], "les poses diffèrent entre deux combats identiques")
	_check(float(first["step"]) <= 0.25, "saut d'articulation de %.1f cm en une image (%s)" % [float(first["step"]) * 100.0, first["step_at"]])
	_check(float(first["turn"]) <= deg_to_rad(40.0), "rotation d'os de %.0f° en une image (%s)" % [rad_to_deg(float(first["turn"])), first["turn_at"]])
	var seen: Dictionary = first["seen"]
	var first_trace: PackedStringArray = first["trace"]
	for anim: StringName in [&"locomotion", &"garde", &"coup_bloque", &"legere", &"lourde", &"recul", &"esquive", &"ko"]:
		_check(seen.has(anim), "animation %s jamais jouée par la séquence" % anim)
	print("    ANIMATIONS : %d poses comparées entre deux combats, identiques : %s ; plus grand déplacement d'articulation en une image %.1f cm (%s) ; plus grande rotation %.0f° (%s)" % [
		first_trace.size(), "oui" if first["trace"] == second["trace"] else "non",
		float(first["step"]) * 100.0, first["step_at"], rad_to_deg(float(first["turn"])), first["turn_at"]])
	_end()


func _animation_trace() -> Dictionary:
	var m = await _new_match_with(SILHOUETTE_GENERATION)
	var a: Fighter = m.fighter_a
	var b: Fighter = m.fighter_b
	var ca = _ctrl(a)
	var cb = _ctrl(b)
	var trace := PackedStringArray()
	var seen := {}
	var last := {}
	var step := 0.0
	var turn := 0.0
	var step_at := ""
	var turn_at := ""
	_place(a, -1.2)
	_place(b, 1.2)
	for frame in 560:
		match frame:
			0:
				ca.move_axis = 1.0  # marche avant
			25:
				ca.move_axis = -1.0  # marche arrière
			45:
				ca.move_axis = 0.0
			70, 130, 230, 270, 330, 400:
				_place(a, -0.45)
				_place(b, 0.45)
			75:
				ca.press_light()  # coup reçu par Mabé
			132:
				ca.block = true  # garde...
			160:
				cb.press_heavy()  # ... coup bloqué
			220:
				ca.block = false
			235:
				ca.press_dodge()  # esquive
			275:
				cb.press_light()
			277:
				ca.block = true  # parade : Mabé déséquilibré
			320:
				ca.block = false
			335:
				cb.press_heavy()  # coup lourd reçu par Tandé
			402:
				b.health = 1.0
			404:
				ca.press_heavy()  # K.O.
		await _frames(1)
		for f: Fighter in [a, b]:
			var v := f.get_node("Visual") as SilhouetteVisual
			seen[v.current_animation()] = true
			var joints := PackedVector2Array()
			var row := PackedStringArray()
			for joint in SilhouetteVisual.JOINTS:
				var p := v.joint_local(joint)
				joints.append(p)
				row.append("%.5f,%.5f" % [p.x, p.y])
			var angles := v.bone_angles()
			trace.append("%d %s %s" % [frame, f.name, " ".join(row)])
			if last.has(f.name):
				var prev: Dictionary = last[f.name]
				var prev_joints: PackedVector2Array = prev["joints"]
				var prev_angles: PackedFloat64Array = prev["angles"]
				for i in joints.size():
					var d := joints[i].distance_to(prev_joints[i])
					if d > step:
						step = d
						step_at = "%s, %s, %s, image %d" % [f.display_name, v.current_animation(), SilhouetteVisual.JOINTS[i], frame]
				for i in angles.size():
					var t := absf(wrapf(angles[i] - prev_angles[i], -PI, PI))
					if t > turn:
						turn = t
						turn_at = "%s, %s, os %d, image %d" % [f.display_name, v.current_animation(), i, frame]
			last[f.name] = {"joints": joints, "angles": angles}
	await _close(m)
	return {"trace": trace, "seen": seen, "step": step, "turn": turn, "step_at": step_at, "turn_at": turn_at}


func _test_silhouette_walk_feet_planted() -> void:
	_begin("Marche avant et arrière : un pied en appui ne glisse pas de plus de 2 cm (Tandé et Mabé)")
	var m = await _new_match_with(SILHOUETTE_GENERATION)
	var a: Fighter = m.fighter_a
	var b: Fighter = m.fighter_b
	_place(a, -3.0)
	_place(b, 3.0)
	await _frames(4)
	var worst := 0.0
	var stances := 0
	for f: Fighter in [a, b]:
		var v := f.get_node("Visual") as SilhouetteVisual
		var c = _ctrl(f)
		for direction: float in [1.0, -1.0]:
			c.move_axis = direction * f.facing
			var tracks := {&"n": PackedFloat64Array(), &"f": PackedFloat64Array()}
			for i in 45:
				await _frames(1)
				for side: StringName in [&"n", &"f"]:
					var x := v.joint_global(&"ankle_n" if side == &"n" else &"ankle_f").x
					var track: PackedFloat64Array = tracks[side]
					if v.foot_planted(side):
						track.append(x)
					else:
						if track.size() >= 3:
							var lo := INF
							var hi := -INF
							for value in track:
								lo = minf(lo, value)
								hi = maxf(hi, value)
							worst = maxf(worst, hi - lo)
							stances += 1
						track = PackedFloat64Array()
					tracks[side] = track
			c.move_axis = 0.0
			await _frames(20)
	_check(stances >= 8, "trop peu d'appuis observés (%d)" % stances)
	_check(worst <= 0.02, "un pied en appui glisse de %.1f cm" % (worst * 100.0))
	print("    MARCHE : %d appuis observés, glissement maximal d'un pied posé %.2f cm" % [stances, worst * 100.0])
	await _close(m)
	_end()


# --- Mission 006 : intégration jouable ----------------------------------------------------

const GAME_SCENE := preload("res://scenes/main/game.tscn")


func _test_game_starts_with_pantins_and_toggles() -> void:
	_begin("Jeu : démarre en pantins animés ; le bouton Visuel (2e doigt pendant qu'une flèche est tenue) passe aux capsules, le choix est conservé, puis retour aux pantins")
	VisualSettings.clear()
	var game = GAME_SCENE.instantiate()
	add_child(game)
	await _frames(3)
	var m = game.match_scene
	_check(m.fighter_a.get_node("Visual") is SilhouetteVisual and m.fighter_b.get_node("Visual") is SilhouetteVisual, "le jeu ne démarre pas en pantins animés")
	var toggle := m.get_node_or_null("Interface/VisualToggle") as VisualToggle
	_check(toggle != null, "bouton Visuel absent")
	if toggle != null:
		var arrow: TouchScreenButton = m.get_node("Interface/TouchControls/LeftPad/MoveRight")
		var arrow_position := _button_center(arrow)  # le bouton disparaît avec l'ancien combat
		_touch(0, arrow_position, true)
		await _frames(2)
		var center := _control_center(toggle.button())
		_touch(1, center, true)
		await _frames(1)
		_touch(1, center, false)
		await _frames(3)
		_touch(0, arrow_position, false)
		await _frames(10)
	m = game.match_scene
	_check(absf(m.fighter_a.velocity.x) < 0.05 and m.fighter_a.state == Fighter.State.IDLE, "après le changement de visuel, un déplacement reste bloqué")
	_check(m.fighter_a.get_node("Visual") is CapsuleVisual and m.fighter_b.get_node("Visual") is CapsuleVisual, "le bouton Visuel ne passe pas aux capsules")
	_check(VisualSettings.load_choice() == &"capsules", "choix des capsules non enregistré")
	_check(m.fighter_a.health == m.fighter_a.max_health and not m.match_over, "le changement de visuel ne relance pas un combat neuf")
	game.queue_free()
	await _frames(2)
	var again = GAME_SCENE.instantiate()
	add_child(again)
	await _frames(3)
	m = again.match_scene
	_check(m.fighter_a.get_node("Visual") is CapsuleVisual, "le choix des capsules n'est pas conservé au relancement")
	(m.get_node("Interface/VisualToggle") as VisualToggle).button().pressed.emit()
	await _frames(3)
	m = again.match_scene
	_check(m.fighter_a.get_node("Visual") is SilhouetteVisual, "retour aux pantins impossible")
	_check(VisualSettings.load_choice() == &"pantins", "retour aux pantins non enregistré")
	again.queue_free()
	VisualSettings.clear()
	await _frames(2)
	_end()


# --- Mission 012 : retrait propre du déplacement Z et préservation du couloir horizontal -----

func _has_key_binding(action: StringName, keycode: Key) -> bool:
	if not InputMap.has_action(action):
		return false
	for ev in InputMap.action_get_events(action):
		var k := ev as InputEventKey
		if k != null and k.physical_keycode == keycode:
			return true
	return false


func _test_depth_removed_and_horizontal_locked() -> void:
	_begin("Mission 012 : aucun bouton Profondeur ni MoveUp/MoveDown, actions Haut/Bas conservées sans effet Z, couloir horizontal Z = 0")
	# 1. Interface du jeu : pas de DepthToggle, pas de MoveUp/MoveDown, LeftPad à sa position V0.5.0.
	VisualSettings.clear()
	var game = GAME_SCENE.instantiate()
	add_child(game)
	await _frames(3)
	var m = game.match_scene
	_check(m.get_node_or_null("Interface/DepthToggle") == null, "DepthToggle est encore présent dans l'interface")
	_check(m.get_node_or_null("Interface/VisualToggle") != null, "VisualToggle a disparu")
	var left_pad: Control = m.get_node("Interface/TouchControls/LeftPad")
	_check(left_pad.get_node_or_null("MoveUp") == null and left_pad.get_node_or_null("MoveDown") == null,
		"MoveUp ou MoveDown est encore présent dans LeftPad")
	_check(left_pad.offset_top == -200.0 and left_pad.offset_bottom == -32.0, "LeftPad n'est pas à sa position V0.5.0")
	var move_left: TouchScreenButton = left_pad.get_node("MoveLeft")
	var move_right: TouchScreenButton = left_pad.get_node("MoveRight")
	_check(move_left.position == Vector2(0, 24) and move_right.position == Vector2(150, 24),
		"MoveLeft ou MoveRight n'est pas à sa position V0.5.0")
	# 2. Les icônes btn_up.svg et btn_down.svg sont conservées pour Saut/Accroupissement futurs.
	_check(ResourceLoader.exists("res://assets/ui/btn_up.svg") and ResourceLoader.exists("res://assets/ui/btn_down.svg"),
		"btn_up.svg ou btn_down.svg a été supprimé")
	# 3. Les actions clavier move_up (W/UP) et move_down (S/DOWN) restent prêtes mais n'ont aucun effet Z.
	_check(_has_key_binding(&"move_up", KEY_W) and _has_key_binding(&"move_up", KEY_UP), "W/UP non conservés sur move_up")
	_check(_has_key_binding(&"move_down", KEY_S) and _has_key_binding(&"move_down", KEY_DOWN), "S/DOWN non conservés sur move_down")
	var a: Fighter = m.fighter_a
	Input.action_press(&"move_up")
	await _frames(15)
	_check(a.global_position.z == 0.0 and a.velocity.z == 0.0, "move_up provoque encore un mouvement Z")
	Input.action_release(&"move_up")
	Input.action_press(&"move_down")
	await _frames(15)
	_check(a.global_position.z == 0.0 and a.velocity.z == 0.0, "move_down provoque encore un mouvement Z")
	Input.action_release(&"move_down")
	# 4. Même déplacé hors Z = 0, un combattant revient immédiatement sur le couloir Z = 0.
	a.global_position = Vector3(-1.5, 0.0, 0.8)
	await _frames(1)
	_check(a.global_position.z == 0.0 and a.velocity.z == 0.0, "verrouillage Z = 0 rompu")
	game.queue_free()
	VisualSettings.clear()
	await _frames(2)
	_end()


# --- Mission 015 : machine à états et postures ---------------------------------------------

func _test_state_machine_transitions_and_postures() -> void:
	_begin("Mission 015 : transitions normales, parité d'énumération, postures et remise à zéro de manche")
	# 1. Parité exacte entre Fighter.State et FighterStateMachine.State (compatibilité trace V0.5.0).
	_check(Fighter.State.keys() == FighterStateMachine.State.keys(),
		"les noms d'états Fighter.State et FighterStateMachine.State divergent")
	for key in Fighter.State.keys():
		_check(int(Fighter.State[key]) == int(FighterStateMachine.State[key]),
			"valeur numérique divergente pour l'état %s" % key)
	# 2. Transitions normales de la machine à états autonome et suivi des postures.
	var sm := FighterStateMachine.new()
	var posture_events: Array[Array] = []
	sm.posture_changed.connect(func(prev: FighterStateMachine.Posture, curr: FighterStateMachine.Posture) -> void:
		posture_events.append([prev, curr])
	)
	_check(sm.current_state == FighterStateMachine.State.IDLE and sm.posture == FighterStateMachine.Posture.STANDING,
		"état ou posture initiale incorrecte")
	var valid_paths := [
		[FighterStateMachine.State.WALK, FighterStateMachine.State.IDLE],
		[FighterStateMachine.State.ATTACK, FighterStateMachine.State.IDLE],
		[FighterStateMachine.State.BLOCK, FighterStateMachine.State.IDLE],
		[FighterStateMachine.State.BLOCK, FighterStateMachine.State.DODGE, FighterStateMachine.State.IDLE],
		[FighterStateMachine.State.DODGE, FighterStateMachine.State.IDLE],
		[FighterStateMachine.State.HITSTUN, FighterStateMachine.State.IDLE],
		[FighterStateMachine.State.BLOCK, FighterStateMachine.State.BLOCKSTUN, FighterStateMachine.State.IDLE],
	]
	for path in valid_paths:
		for target in path:
			_check(sm.transition_to(target), "transition autorisée refusée vers %d depuis %d" % [target, sm.current_state])
			_check(sm.current_state == target and sm.state_frame == 0,
				"état ou state_frame incorrect après transition vers %d" % target)
			_check(sm.posture == FighterStateMachine.Posture.STANDING,
				"posture attendue STANDING pour l'état actif %d" % target)
	_check(sm.transition_to(FighterStateMachine.State.KO), "transition IDLE -> KO refusée")
	_check(sm.posture == FighterStateMachine.Posture.KO, "posture attendue KO en état KO")
	sm.reset()
	_check(sm.current_state == FighterStateMachine.State.IDLE and sm.posture == FighterStateMachine.Posture.STANDING,
		"reset() ne restaure pas IDLE / STANDING")
	_check(posture_events.size() == 2
		and posture_events[0] == [FighterStateMachine.Posture.STANDING, FighterStateMachine.Posture.KO]
		and posture_events[1] == [FighterStateMachine.Posture.KO, FighterStateMachine.Posture.STANDING],
		"signal posture_changed incohérent : %s" % [posture_events])
	# 3. Intégration sur un Fighter réel : accès lecture, _state_frame et reset_for_round().
	var m = await _new_match(true, true)
	var a: Fighter = m.fighter_a
	var fighter_postures: Array[Array] = []
	a.posture_changed.connect(func(prev: FighterStateMachine.Posture, curr: FighterStateMachine.Posture) -> void:
		fighter_postures.append([prev, curr])
	)
	_check(a.get_posture() == FighterStateMachine.Posture.STANDING and a.posture == FighterStateMachine.Posture.STANDING,
		"posture initiale du Fighter incorrecte")
	_check(a.can_transition_to(Fighter.State.WALK) and not a.can_transition_to(Fighter.State.BLOCKSTUN),
		"can_transition_to() incohérent depuis IDLE")
	await _frames(3)
	_check(int(a.get("_state_frame")) == a.get_state_frame() and a.get_state_frame() > 0,
		"propriété _state_frame désynchronisée de get_state_frame()")
	a.apply_hit(a.max_health + 10.0, 12, -2.0, false)
	_check(a.state == Fighter.State.KO and a.get_posture() == FighterStateMachine.Posture.KO,
		"KO non reflété sur le Fighter")
	a.reset_for_round()
	_check(a.state == Fighter.State.IDLE and a.get_posture() == FighterStateMachine.Posture.STANDING and a.get_state_frame() == 0,
		"reset_for_round() ne réinitialise pas l'état/posture du Fighter")
	_check(fighter_postures.size() == 2, "posture_changed non relayé par Fighter : %d" % fighter_postures.size())
	await _close(m)
	_end()


func _test_state_machine_forbids_invalid_transitions() -> void:
	_begin("Mission 015 : transitions interdites bloquées, KO irréversible hors reset, anti-oscillation")
	var sm := FighterStateMachine.new()
	var emitted := [0]
	sm.state_changed.connect(func(_p: int, _c: int) -> void:
		emitted[0] += 1
	)
	# Auto-transition refusée sans remise à zéro de state_frame ni signal parasite.
	sm.advance_frame()
	sm.advance_frame()
	var frame_before := sm.state_frame
	_check(not sm.transition_to(FighterStateMachine.State.IDLE), "auto-transition IDLE -> IDLE acceptée")
	_check(sm.state_frame == frame_before and emitted[0] == 0,
		"auto-transition a réinitialisé state_frame ou émis state_changed")

	# Matrice des transitions interdites par état.
	var forbidden := {
		FighterStateMachine.State.IDLE: [FighterStateMachine.State.IDLE, FighterStateMachine.State.BLOCKSTUN],
		FighterStateMachine.State.WALK: [FighterStateMachine.State.WALK, FighterStateMachine.State.BLOCKSTUN],
		FighterStateMachine.State.ATTACK: [
			FighterStateMachine.State.WALK, FighterStateMachine.State.ATTACK,
			FighterStateMachine.State.BLOCK, FighterStateMachine.State.DODGE,
			FighterStateMachine.State.BLOCKSTUN,
		],
		FighterStateMachine.State.BLOCK: [
			FighterStateMachine.State.WALK, FighterStateMachine.State.ATTACK,
			FighterStateMachine.State.BLOCK, FighterStateMachine.State.HITSTUN,
		],
		FighterStateMachine.State.DODGE: [
			FighterStateMachine.State.WALK, FighterStateMachine.State.ATTACK,
			FighterStateMachine.State.BLOCK, FighterStateMachine.State.DODGE,
			FighterStateMachine.State.BLOCKSTUN,
		],
		FighterStateMachine.State.HITSTUN: [
			FighterStateMachine.State.WALK, FighterStateMachine.State.ATTACK,
			FighterStateMachine.State.BLOCK, FighterStateMachine.State.DODGE,
			FighterStateMachine.State.HITSTUN, FighterStateMachine.State.BLOCKSTUN,
		],
		FighterStateMachine.State.BLOCKSTUN: [
			FighterStateMachine.State.WALK, FighterStateMachine.State.ATTACK,
			FighterStateMachine.State.BLOCK, FighterStateMachine.State.DODGE,
			FighterStateMachine.State.HITSTUN, FighterStateMachine.State.BLOCKSTUN,
		],
		FighterStateMachine.State.KO: [
			FighterStateMachine.State.IDLE, FighterStateMachine.State.WALK,
			FighterStateMachine.State.ATTACK, FighterStateMachine.State.BLOCK,
			FighterStateMachine.State.DODGE, FighterStateMachine.State.HITSTUN,
			FighterStateMachine.State.BLOCKSTUN, FighterStateMachine.State.KO,
		],
	}
	for from_state in forbidden:
		sm.reset()
		if from_state == FighterStateMachine.State.BLOCKSTUN:
			sm.transition_to(FighterStateMachine.State.BLOCK)
		if from_state != FighterStateMachine.State.IDLE:
			_check(sm.transition_to(from_state), "préparation vers état %d impossible" % from_state)
		sm.advance_frame()
		var kept_frame := sm.state_frame
		var before_emits: int = emitted[0]
		for to_state in forbidden[from_state]:
			_check(not sm.can_transition_to(to_state),
				"can_transition_to(%d -> %d) devrait être faux" % [from_state, to_state])
			_check(not sm.transition_to(to_state),
				"transition interdite %d -> %d acceptée" % [from_state, to_state])
			_check(sm.current_state == from_state and sm.state_frame == kept_frame,
				"état ou state_frame altéré après refus %d -> %d" % [from_state, to_state])
		_check(emitted[0] == before_emits, "state_changed émis malgré transitions interdites depuis %d" % from_state)
	_end()


func _test_state_machine_action_priorities() -> void:
	_begin("Mission 015 : priorités d'actions simultanées (DODGE > BLOCK > ATTACK > WALK, HEAVY > LIGHT)")
	var m = await _new_match(true, true)
	var a: Fighter = m.fighter_a
	var ca = _ctrl(a)
	# 1. Tous les inputs simultanés depuis IDLE : DODGE gagne.
	ca.move_axis = 1.0
	ca.block = true
	ca.press_light()
	ca.press_heavy()
	ca.press_dodge()
	await _frames(1)
	_check(a.state == Fighter.State.DODGE, "DODGE doit primer sur BLOCK/ATTACK/WALK (état=%d)" % a.state)
	# 2. Pendant DODGE, les autres actions ne l'interrompent pas.
	ca.block = true
	ca.press_light()
	await _frames(5)
	_check(a.state == Fighter.State.DODGE, "une action volontaire a interrompu DODGE")
	# Attente fin de DODGE (toujours en cooldown d'esquive : 30 - 20 = 10 frames restantes).
	ca.move_axis = 0.0
	ca.block = false
	await _frames(Fighter.DODGE_FRAMES)
	_check(a.state == Fighter.State.IDLE, "DODGE n'est pas revenu en IDLE")
	# 3. Esquive en cooldown : BLOCK prime sur ATTACK + WALK.
	ca.move_axis = 1.0
	ca.block = true
	ca.press_heavy()
	ca.press_dodge()
	await _frames(1)
	_check(a.state == Fighter.State.BLOCK, "BLOCK doit primer sur ATTACK/WALK quand DODGE est en cooldown (état=%d)" % a.state)
	# 4. Depuis BLOCK, une fois le cooldown terminé, DODGE interrompt la garde.
	ca.move_axis = 0.0
	await _frames(Fighter.DODGE_COOLDOWN_FRAMES)
	_check(a.state == Fighter.State.BLOCK, "la garde maintenue ne devrait pas se rompre seule")
	ca.press_dodge()
	await _frames(1)
	_check(a.state == Fighter.State.DODGE, "DODGE doit interrompre BLOCK")
	ca.block = false
	await _frames(Fighter.DODGE_FRAMES)
	_check(a.state == Fighter.State.IDLE, "retour en IDLE attendu à la fin exacte de l'esquive depuis garde")
	await _frames(15)
	_check(a.state == Fighter.State.IDLE, "retour en IDLE attendu après décélération de l'esquive")
	# 5. HEAVY prime sur LIGHT lorsque pressés simultanément, et ATTACK bloque les autres actions volontaires.
	ca.press_light()
	ca.press_heavy()
	await _frames(1)
	_check(a.state == Fighter.State.ATTACK and a.current_attack == a.heavy_attack,
		"HEAVY doit primer sur LIGHT")
	ca.move_axis = 1.0
	ca.block = true
	ca.press_dodge()
	await _frames(4)
	_check(a.state == Fighter.State.ATTACK, "une action volontaire a interrompu ATTACK")
	ca.move_axis = 0.0
	ca.block = false
	await _frames(a.heavy_attack.total_frames() + 2)
	# 6. Pendant HITSTUN et KO, aucune commande volontaire ne change l'état.
	a.apply_hit(5.0, 14, -1.0, false)
	_check(a.state == Fighter.State.HITSTUN, "HITSTUN attendu")
	ca.move_axis = 1.0
	ca.block = true
	ca.press_dodge()
	ca.press_heavy()
	await _frames(5)
	_check(a.state == Fighter.State.HITSTUN, "une commande volontaire a interrompu HITSTUN")
	a.apply_hit(a.max_health, 10, -2.0, false)
	_check(a.state == Fighter.State.KO, "KO attendu")
	ca.press_dodge()
	ca.press_light()
	await _frames(10)
	_check(a.state == Fighter.State.KO, "une commande a fait sortir le combattant de KO")
	await _close(m)
	_end()


func _test_state_machine_clean_exits_and_visual_sync() -> void:
	_begin("Mission 015 : sorties d'état propres, aucun état bloqué, nettoyage hitbox/garde et synchro visuelle")
	var m = await _new_match(true, true)
	var a: Fighter = m.fighter_a
	var b: Fighter = m.fighter_b
	var ca = _ctrl(a)
	var cb = _ctrl(b)
	_place(a, -0.5)
	_place(b, 0.5)
	await _frames(2)

	# 1. can_move() vrai en IDLE/WALK, faux dans les états engagés.
	_check(a.can_move(), "can_move() devrait être vrai en IDLE")
	ca.move_axis = 1.0
	await _frames(4)
	_check(a.state == Fighter.State.WALK and a.can_move(), "can_move() devrait être vrai en WALK")
	ca.move_axis = 0.0
	await _frames(20)

	# 2. Sortie naturelle d'ATTACK : hitbox désactivée, current_attack == null, retour IDLE.
	_place(a, -3.0)
	_place(b, 3.0)
	await _frames(2)
	ca.press_light()
	await _frames(1)
	_check(a.state == Fighter.State.ATTACK and not a.can_move(), "ATTACK attendu avec can_move() == false")
	await _frames(a.light_attack.total_frames() + 1)
	_check(a.state == Fighter.State.IDLE and not a.hitbox.is_active() and a.current_attack == null,
		"sortie naturelle d'ATTACK incomplète (state=%d, hitbox=%s)" % [a.state, a.hitbox.is_active()])

	# 3. Interruption d'ATTACK pendant les frames actives (parade) : hitbox coupée et retour IDLE après HITSTUN.
	_place(a, -0.45)
	_place(b, 0.45)
	await _frames(2)
	ca.press_light()
	await _frames(a.light_attack.startup_frames)
	cb.block = true
	await _frames(2)
	_check(a.state == Fighter.State.HITSTUN and not a.can_move(), "l'attaquant paré doit passer en HITSTUN")
	_check(not a.hitbox.is_active() and a.current_attack == null,
		"la hitbox ou current_attack n'a pas été nettoyé à la sortie forcée d'ATTACK")
	cb.block = false
	await _frames(DamageService.PARRY_FREEZE_FRAMES + DamageService.PARRY_STAGGER_FRAMES + 5)
	_check(a.state == Fighter.State.IDLE and b.state == Fighter.State.IDLE,
		"états bloqués après parade (A=%d, B=%d)" % [a.state, b.state])

	# 4. Sortie de BLOCK et de BLOCKSTUN + synchronisation visuelle (Capsule et Silhouette).
	cb.block = true
	await _frames(Fighter.PARRY_WINDOW_FRAMES + 3)
	_check(b.state == Fighter.State.BLOCK and not b.can_move(), "BLOCK attendu")
	var visual_b := b.get_node("Visual")
	if visual_b is CapsuleVisual:
		_check((visual_b.get_node("Shield") as MeshInstance3D).visible, "bouclier capsule non visible en BLOCK")
	elif visual_b is SilhouetteVisual:
		_check((visual_b as SilhouetteVisual).current_animation() == &"garde", "animation silhouette non synchronisée en BLOCK")
	ca.press_light()
	await _frames(a.light_attack.startup_frames + a.light_attack.active_frames + 1)
	_check(b.state == Fighter.State.BLOCKSTUN and not b.can_move(), "BLOCKSTUN attendu après coup bloqué")
	cb.block = false
	await _frames(a.light_attack.hitstop_frames + a.light_attack.blockstun_frames + 4)
	_check(b.state == Fighter.State.IDLE and not b.is_parrying(), "sortie de BLOCKSTUN vers IDLE ou nettoyage parade manqué")
	if visual_b is CapsuleVisual:
		_check(not (visual_b.get_node("Shield") as MeshInstance3D).visible, "bouclier capsule resté visible après BLOCK")
	elif visual_b is SilhouetteVisual:
		_check((visual_b as SilhouetteVisual).current_animation() != &"garde", "animation garde restée figée après sortie de BLOCK")

	await _close(m)
	_end()


func _test_state_machine_ai_stability_and_valid_transitions() -> void:
	_begin("Mission 015 : stabilité IA contre IA et validité exhaustive des transitions en combat réel")
	var m = await _new_match(false, false)
	var a: Fighter = m.fighter_a
	var b: Fighter = m.fighter_b
	var ai_a := AIController.new()
	ai_a.rng_seed = 101
	m.add_child(ai_a)
	a.controller = ai_a
	var ai_b: AIController = b.controller
	ai_b.rng_seed = 202
	ai_b.reset()

	var invalid_transitions: Array[String] = []
	var transition_count := [0]
	for f: Fighter in [a, b]:
		f.state_changed.connect(func(previous: Fighter.State, current: Fighter.State) -> void:
			transition_count[0] += 1
			if not FighterStateMachine.is_transition_allowed(previous, current):
				invalid_transitions.append("%s: %d -> %d" % [f.display_name, previous, current])
		)

	var max_timed_state_frame := 0
	for _i in 600:
		await _frames(1)
		for f: Fighter in [a, b]:
			if f.state in [Fighter.State.ATTACK, Fighter.State.DODGE, Fighter.State.HITSTUN, Fighter.State.BLOCKSTUN]:
				max_timed_state_frame = maxi(max_timed_state_frame, f.get_state_frame())
		if m.match_over:
			break

	_check(transition_count[0] >= 20, "trop peu de transitions observées en combat IA vs IA (%d)" % transition_count[0])
	_check(invalid_transitions.is_empty(), "transitions illégales détectées : %s" % [invalid_transitions])
	_check(max_timed_state_frame <= 60, "état temporisé bloqué trop longtemps (%d frames)" % max_timed_state_frame)
	_check(a.global_position.z == 0.0 and b.global_position.z == 0.0, "dérive Z détectée pendant le combat IA")
	await _close(m)
	_end()


# --- Mission 013 : système de saut ---------------------------------------------------------

func _button_rect(button: TouchScreenButton) -> Rect2:
	var origin: Vector2 = button.get_global_transform_with_canvas().origin
	return Rect2(origin, button.texture_normal.get_size())


func _test_jump_physics_arc_and_from_idle_walk() -> void:
	_begin("Mission 013 : saut depuis IDLE et WALK, impulsion, montée, apex, descente, retour au sol, Z = 0")
	var m = await _new_match(true, true)
	var a: Fighter = m.fighter_a
	var ca = _ctrl(a)
	var postures: Array[Array] = []
	a.posture_changed.connect(func(prev: FighterStateMachine.Posture, curr: FighterStateMachine.Posture) -> void:
		postures.append([prev, curr])
	)

	# 1. Saut depuis IDLE : impulsion initiale, montée, apex, descente, retour au sol, IDLE.
	await _frames(3)
	var start_x := a.global_position.x
	ca.press_jump()
	await _frames(1)
	_check(a.state == Fighter.State.JUMP and a.is_jumping(), "saut depuis IDLE non déclenché (state=%d)" % a.state)
	_check(a.get_posture() == FighterStateMachine.Posture.AIR, "posture AIR attendue en saut")
	_check(a.velocity.y > 6.5 and a.global_position.y > 0.05,
		"impulsion initiale insuffisante (vy=%.2f, y=%.3f)" % [a.velocity.y, a.global_position.y])

	var saw_ascent := false
	var saw_apex := false
	var saw_descent := false
	var prev_vy := a.velocity.y
	var max_y := a.global_position.y
	var min_y := a.global_position.y
	var max_abs_z := absf(a.global_position.z)
	var air_frames := 1
	for _i in 60:
		await _frames(1)
		max_y = maxf(max_y, a.global_position.y)
		min_y = minf(min_y, a.global_position.y)
		max_abs_z = maxf(max_abs_z, absf(a.global_position.z))
		if a.state == Fighter.State.JUMP:
			air_frames += 1
			if a.velocity.y > 0.5:
				saw_ascent = true
			if prev_vy > 0.0 and a.velocity.y <= 0.0:
				saw_apex = true
			if a.velocity.y < -0.5:
				saw_descent = true
			prev_vy = a.velocity.y
		else:
			break

	_check(saw_ascent and saw_apex and saw_descent,
		"phases du saut incomplètes (montée=%s, apex=%s, descente=%s)" % [saw_ascent, saw_apex, saw_descent])
	_check(max_y >= 0.9 and max_y <= 1.4, "hauteur maximale incohérente (%.3f m)" % max_y)
	_check(min_y >= 0.0, "passage sous le sol détecté (min_y=%.4f)" % min_y)
	_check(air_frames >= 28 and air_frames <= 45, "durée du saut hors plage raisonnable (%d frames)" % air_frames)
	_check(a.state == Fighter.State.IDLE and a.get_posture() == FighterStateMachine.Posture.STANDING,
		"retour en IDLE / STANDING manqué à l'atterrissage (state=%d)" % a.state)
	_check(a.is_grounded() and is_equal_approx(a.global_position.y, 0.0),
		"retour au sol imprécis (y=%.4f, grounded=%s)" % [a.global_position.y, a.is_grounded()])
	_check(absf(a.global_position.x - start_x) < 0.05,
		"un saut neutre ne doit pas dériver horizontalement (dx=%.3f)" % (a.global_position.x - start_x))
	_check(max_abs_z == 0.0 and a.velocity.z == 0.0, "dérive Z détectée pendant le saut (%.4f)" % max_abs_z)
	_check(postures.size() == 2
		and postures[0] == [FighterStateMachine.Posture.STANDING, FighterStateMachine.Posture.AIR]
		and postures[1] == [FighterStateMachine.Posture.AIR, FighterStateMachine.Posture.STANDING],
		"signaux posture_changed incohérents : %s" % [postures])

	# 2. Saut depuis WALK : transition WALK -> JUMP, arc avant, retour au sol propre.
	ca.move_axis = -1.0
	await _frames(8)
	_check(a.state == Fighter.State.WALK, "WALK attendu avant saut en marche (state=%d)" % a.state)
	var walk_x := a.global_position.x
	ca.press_jump()
	await _frames(1)
	_check(a.state == Fighter.State.JUMP and a.velocity.x < -1.0,
		"saut depuis WALK non déclenché ou élan perdu (state=%d, vx=%.2f)" % [a.state, a.velocity.x])
	ca.move_axis = 0.0
	for _i in 60:
		await _frames(1)
		if a.state != Fighter.State.JUMP:
			break
	_check(a.state == Fighter.State.IDLE and a.is_grounded() and is_equal_approx(a.global_position.y, 0.0),
		"atterrissage après saut depuis WALK incomplet (state=%d, y=%.4f)" % [a.state, a.global_position.y])
	_check(a.global_position.x < walk_x - 0.5,
		"le saut depuis WALK devrait avancer sur son élan (dx=%.2f)" % (a.global_position.x - walk_x))
	await _close(m)
	_end()


func _test_jump_no_double_jump_hold_and_rapid_taps() -> void:
	_begin("Mission 013 : pas de double saut ni saut en l'air, maintien sans rebond, pressions répétées propres")
	# 1. Impossible de double-sauter pendant montée, apex et descente (ScriptedController).
	var m = await _new_match(true, true)
	var a: Fighter = m.fighter_a
	var ca = _ctrl(a)
	await _frames(2)
	ca.press_jump()
	await _frames(6)
	var vy_mid_ascent := a.velocity.y
	var frame_mid := a.get_state_frame()
	ca.press_jump()
	await _frames(1)
	_check(a.velocity.y < vy_mid_ascent and a.get_state_frame() == frame_mid + 1,
		"double saut accepté en montée (vy=%.2f vs %.2f)" % [a.velocity.y, vy_mid_ascent])
	await _frames(14)  # phase descendante
	var vy_desc := a.velocity.y
	ca.press_jump()
	await _frames(1)
	_check(a.velocity.y < vy_desc, "double saut accepté en descente (vy=%.2f vs %.2f)" % [a.velocity.y, vy_desc])
	# Impossibilité de sauter en l'air via la machine à états (can_jump = false).
	var sm := FighterStateMachine.new()
	var jump_intent := FighterIntent.new()
	jump_intent.jump = true
	_check(sm.resolve_free_action(jump_intent, true, false, false) == -1,
		"resolve_free_action ne devrait pas autoriser JUMP lorsque can_jump = false")
	await _close(m)

	# 2. Input maintenu + pressions répétées via le vrai PlayerInputController (action move_up).
	var m2 = await _new_match(false, true)
	var p: Fighter = m2.fighter_a
	var jump_starts := [0]
	p.state_changed.connect(func(_prev: Fighter.State, curr: Fighter.State) -> void:
		if curr == Fighter.State.JUMP:
			jump_starts[0] += 1
	)
	await _frames(2)
	Input.action_press(&"move_up")
	await _frames(90)  # largement plus long que 2 sauts complets (~36 frames chacun)
	_check(jump_starts[0] == 1, "maintenir move_up ne doit déclencher qu'un seul saut (observé=%d)" % jump_starts[0])
	_check(p.state == Fighter.State.IDLE and p.is_grounded(),
		"après un saut avec touche maintenue, le combattant doit rester au sol en IDLE")
	Input.action_release(&"move_up")
	await _frames(3)

	# Pressions rapides en l'air puis nouvelle pression après retour au sol.
	Input.action_press(&"move_up")
	await _frames(2)
	Input.action_release(&"move_up")
	for _tap in 4:
		await _frames(3)
		Input.action_press(&"move_up")
		await _frames(1)
		Input.action_release(&"move_up")
	await _frames(40)
	_check(jump_starts[0] == 2,
		"des pressions rapides en l'air ne doivent pas déclencher de double saut (observé=%d)" % jump_starts[0])
	_check(p.state == Fighter.State.IDLE and p.is_grounded(), "retour au sol attendu après pressions rapides")

	# Nouveau saut propre après retour complet au sol.
	Input.action_press(&"move_up")
	await _frames(2)
	Input.action_release(&"move_up")
	_check(jump_starts[0] == 3 and p.state == Fighter.State.JUMP,
		"un nouveau saut doit être possible après retour complet au sol (observé=%d)" % jump_starts[0])
	await _close(m2)
	_end()


func _test_jump_air_horizontal_movement_and_arena_bounds() -> void:
	_begin("Mission 013 : mobilité horizontale modérée en l'air et respect des limites de l'arène")
	var m = await _new_match(true, true)
	var a: Fighter = m.fighter_a
	var b: Fighter = m.fighter_b
	var ca = _ctrl(a)
	_place(a, -3.0)
	_place(b, 4.0)
	await _frames(2)

	# 1. Saut directionnel + contrôle modéré en vol (sans dépasser max_speed).
	var x0 := a.global_position.x
	ca.move_axis = 1.0
	ca.press_jump()
	var max_air_vx := 0.0
	for _i in 45:
		await _frames(1)
		max_air_vx = maxf(max_air_vx, absf(a.velocity.x))
		if a.state != Fighter.State.JUMP:
			break
	ca.move_axis = 0.0
	var dx_forward := a.global_position.x - x0
	_check(dx_forward > 0.7 and dx_forward < 2.2,
		"portée horizontale du saut avant hors plage raisonnable (dx=%.2f m)" % dx_forward)
	_check(max_air_vx <= a.motor.max_speed + 0.05,
		"vitesse horizontale aérienne supérieure à max_speed (%.2f > %.2f)" % [max_air_vx, a.motor.max_speed])

	# 2. Réajustement en plein vol depuis un saut neutre.
	await _frames(15)
	var x_neutral := a.global_position.x
	ca.move_axis = 0.0
	ca.press_jump()
	await _frames(5)
	ca.move_axis = -1.0
	for _i in 45:
		await _frames(1)
		if a.state != Fighter.State.JUMP:
			break
	ca.move_axis = 0.0
	_check(a.global_position.x < x_neutral - 0.25 and a.global_position.x > x_neutral - 1.5,
		"réajustement horizontal aérien insuffisant ou excessif (dx=%.2f m)" % (a.global_position.x - x_neutral))

	# 3. Limites de l'arène pendant un saut contre le mur gauche.
	await _frames(15)
	_place(a, -m.ARENA_HALF_WIDTH)
	await _frames(2)
	ca.move_axis = -1.0
	ca.press_jump()
	var out_of_bounds := false
	for _i in 45:
		await _frames(1)
		if absf(a.global_position.x) > m.ARENA_HALF_WIDTH + 0.01 or a.global_position.z != 0.0:
			out_of_bounds = true
		if a.state != Fighter.State.JUMP:
			break
	ca.move_axis = 0.0
	_check(not out_of_bounds, "le saut contre un mur a dépassé les limites de l'arène ou dérivé en Z")
	await _close(m)
	_end()


func _test_jump_interactions_with_combat_states_and_reset() -> void:
	_begin("Mission 013 : interactions JUMP avec ATTACK, BLOCK, DODGE, HITSTUN, KO, reset et règles FSM")
	# 1. Matrice FSM des transitions interdites impliquant JUMP.
	var sm := FighterStateMachine.new()
	for non_free in [
		FighterStateMachine.State.ATTACK, FighterStateMachine.State.BLOCK,
		FighterStateMachine.State.DODGE, FighterStateMachine.State.HITSTUN,
		FighterStateMachine.State.BLOCKSTUN, FighterStateMachine.State.KO,
		FighterStateMachine.State.JUMP,
	]:
		_check(not FighterStateMachine.is_transition_allowed(non_free, FighterStateMachine.State.JUMP),
			"transition interdite %d -> JUMP autorisée dans STATE_RULES" % non_free)
	for forbidden_from_jump in [
		FighterStateMachine.State.WALK, FighterStateMachine.State.ATTACK,
		FighterStateMachine.State.BLOCK, FighterStateMachine.State.DODGE,
		FighterStateMachine.State.BLOCKSTUN, FighterStateMachine.State.JUMP,
	]:
		_check(not FighterStateMachine.is_transition_allowed(FighterStateMachine.State.JUMP, forbidden_from_jump),
			"transition interdite JUMP -> %d autorisée dans STATE_RULES" % forbidden_from_jump)

	var m = await _new_match(true, true)
	var a: Fighter = m.fighter_a
	var b: Fighter = m.fighter_b
	var ca = _ctrl(a)
	_place(a, -3.0)
	_place(b, 3.0)
	await _frames(2)

	# 2. ATTACK bloque le saut ; attaquer en l'air ne déclenche ni attaque aérienne ni attaque fantôme.
	ca.press_light()
	await _frames(1)
	_check(a.state == Fighter.State.ATTACK, "ATTACK attendu")
	ca.press_jump()
	await _frames(2)
	_check(a.state == Fighter.State.ATTACK and a.is_grounded(), "JUMP ne doit pas interrompre ATTACK")
	await _frames(a.light_attack.total_frames() + 2)

	ca.press_jump()
	await _frames(8)
	_check(a.state == Fighter.State.JUMP, "JUMP attendu")
	ca.press_light()
	ca.press_heavy()
	ca.block = true
	ca.press_dodge()
	await _frames(6)
	_check(a.state == Fighter.State.JUMP and not a.is_attacking() and not a.is_blocking(),
		"ATTACK/BLOCK/DODGE ne doivent pas se déclencher en l'air (state=%d)" % a.state)
	ca.block = false
	for _i in 40:
		await _frames(1)
		if a.state != Fighter.State.JUMP:
			break
	await _frames(2)
	_check(a.state == Fighter.State.IDLE and not a.is_attacking(),
		"une attaque pressée en l'air ne doit pas se déclencher à l'atterrissage")

	# 3. BLOCK et DODGE empêchent le saut.
	ca.block = true
	await _frames(2)
	_check(a.state == Fighter.State.BLOCK, "BLOCK attendu")
	ca.press_jump()
	await _frames(2)
	_check(a.state == Fighter.State.BLOCK, "JUMP ne doit pas interrompre BLOCK")
	ca.block = false
	await _frames(2)
	ca.press_dodge()
	await _frames(2)
	_check(a.state == Fighter.State.DODGE, "DODGE attendu")
	ca.press_jump()
	await _frames(2)
	_check(a.state == Fighter.State.DODGE, "JUMP ne doit pas interrompre DODGE")
	await _frames(Fighter.DODGE_FRAMES + 10)

	# 4. HITSTUN en l'air : retombe proprement au sol et revient en IDLE.
	ca.press_jump()
	await _frames(10)
	_check(a.state == Fighter.State.JUMP and a.global_position.y > 0.5, "en l'air attendu avant HITSTUN")
	a.apply_hit(5.0, 10, -2.0, false)
	_check(a.state == Fighter.State.HITSTUN, "HITSTUN attendu après coup en l'air")
	for _i in 50:
		await _frames(1)
		if a.state == Fighter.State.IDLE:
			break
	_check(a.state == Fighter.State.IDLE and a.is_grounded() and is_equal_approx(a.global_position.y, 0.0),
		"HITSTUN en l'air n'a pas ramené proprement au sol en IDLE (state=%d, y=%.3f)" % [a.state, a.global_position.y])

	# 5. KO en l'air : coupe la montée, retombe au sol et reste en KO.
	ca.press_jump()
	await _frames(5)
	_check(a.state == Fighter.State.JUMP and a.velocity.y > 1.0, "phase ascendante attendue avant KO")
	a.apply_hit(a.max_health + 10.0, 12, -2.5, false)
	_check(a.state == Fighter.State.KO and a.get_posture() == FighterStateMachine.Posture.KO and a.velocity.y <= 0.0,
		"KO en l'air doit couper l'impulsion ascendante (state=%d, vy=%.2f)" % [a.state, a.velocity.y])
	await _frames(40)
	_check(a.state == Fighter.State.KO and a.is_grounded() and is_equal_approx(a.global_position.y, 0.0),
		"après KO en l'air, le combattant doit retomber au sol et rester KO (state=%d, y=%.3f)" % [a.state, a.global_position.y])

	# 6. reset_for_round() en plein saut : restaure sol, IDLE et posture STANDING.
	a.reset_for_round()
	await _frames(2)
	ca.press_jump()
	await _frames(10)
	_check(a.state == Fighter.State.JUMP and a.global_position.y > 0.5, "en l'air attendu avant reset_for_round")
	a.reset_for_round()
	_check(a.state == Fighter.State.IDLE and a.get_posture() == FighterStateMachine.Posture.STANDING
		and is_equal_approx(a.global_position.y, 0.0) and a.velocity == Vector3.ZERO,
		"reset_for_round() en plein saut n'a pas restauré sol/IDLE/STANDING")
	await _close(m)
	_end()


func _test_jump_touch_controls_visual_and_camera() -> void:
	_begin("Mission 013 : bouton tactile Saut, synchro visuelle (capsule/silhouette) et cadrage caméra")
	var m = await _new_match(false, true)
	var a: Fighter = m.fighter_a
	var left_pad: Control = m.get_node("Interface/TouchControls/LeftPad")
	var right_pad: Control = m.get_node("Interface/TouchControls/RightPad")
	var jump_btn: TouchScreenButton = left_pad.get_node_or_null("Jump")
	var move_left: TouchScreenButton = left_pad.get_node("MoveLeft")
	var move_right: TouchScreenButton = left_pad.get_node("MoveRight")
	_check(jump_btn != null and jump_btn.visible, "bouton tactile LeftPad/Jump manquant ou invisible")
	_check(jump_btn.action == "move_up" and not jump_btn.passby_press,
		"Jump doit être relié à move_up avec passby_press = false")

	# Aucun chevauchement avec MoveLeft, MoveRight et les boutons d'attaque/défense.
	var jump_rect := _button_rect(jump_btn)
	_check(not jump_rect.intersects(_button_rect(move_left)) and not jump_rect.intersects(_button_rect(move_right)),
		"le bouton Jump chevauche MoveLeft ou MoveRight")
	for child in right_pad.get_children():
		var rb := child as TouchScreenButton
		if rb != null:
			_check(not jump_rect.intersects(_button_rect(rb)), "le bouton Jump chevauche %s" % rb.name)

	# Glisser entre MoveLeft et MoveRight ne déclenche pas de saut.
	_touch(0, _button_center(move_left), true)
	await _frames(3)
	_drag(0, _button_center(move_left), _button_center(move_right))
	await _frames(3)
	_check(a.state != Fighter.State.JUMP, "glisser entre les flèches a déclenché un saut involontaire")
	_touch(0, _button_center(move_right), false)
	await _frames(15)

	# Tap tactile sur Jump + maintien prolongé = un seul saut ; vérifier visuel et caméra à l'apex.
	var jump_center := _button_center(jump_btn)
	var jump_count := [0]
	a.state_changed.connect(func(_p: Fighter.State, c: Fighter.State) -> void:
		if c == Fighter.State.JUMP:
			jump_count[0] += 1
	)
	_touch(0, jump_center, true)
	await _frames(3)
	_check(a.state == Fighter.State.JUMP, "tap tactile sur Jump n'a pas déclenché le saut")

	var visual := a.get_node("Visual")
	var rise_angles := PackedFloat64Array()
	if visual is CapsuleVisual:
		_check((visual as Node3D).scale.y > 1.0, "étirement capsule attendu en montée")
	elif visual is SilhouetteVisual:
		var sv := visual as SilhouetteVisual
		_check(sv.current_animation() == &"saut", "animation silhouette &'saut' attendue en montée")
		rise_angles = sv.bone_angles().duplicate()

	await _frames(14)  # proche de l'apex
	var head_top := a.global_position + Vector3(0.0, 1.8, 0.0)
	var cam: FightCamera = m.camera
	var viewport_rect := get_viewport().get_visible_rect()
	var projected := cam.unproject_position(head_top)
	_check(not cam.is_position_behind(head_top) and projected.y >= 0.0 and projected.y <= viewport_rect.size.y,
		"tête hors écran à l'apex du saut (projected=%s, viewport=%s)" % [projected, viewport_rect.size])
	if visual is SilhouetteVisual:
		_check((visual as SilhouetteVisual).lowest_point_global() > 0.5,
			"pieds de la silhouette non décollés du sol à l'apex")

	await _frames(10)  # descente
	if visual is SilhouetteVisual:
		var desc_angles := (visual as SilhouetteVisual).bone_angles()
		var max_diff := 0.0
		for i in mini(rise_angles.size(), desc_angles.size()):
			max_diff = maxf(max_diff, absf(rise_angles[i] - desc_angles[i]))
		_check(max_diff > 0.05, "pose de descente identique à la montée (diff=%.3f)" % max_diff)

	await _frames(45)  # bouton toujours maintenu après atterrissage
	_check(jump_count[0] == 1 and a.state == Fighter.State.IDLE,
		"maintenir le bouton tactile Jump ne doit déclencher qu'un saut (count=%d, state=%d)" % [jump_count[0], a.state])
	if visual is CapsuleVisual:
		_check(is_equal_approx((visual as Node3D).scale.y, 1.0), "échelle capsule non restaurée à l'atterrissage")
	elif visual is SilhouetteVisual:
		_check((visual as SilhouetteVisual).current_animation() == &"locomotion",
			"animation silhouette non revenue à locomotion après atterrissage")
	_touch(0, jump_center, false)
	await _frames(3)
	await _close(m)
	_end()


func _test_jump_ai_stability_and_normal_combat() -> void:
	_begin("Mission 013 : stabilité de l'IA face à un joueur qui saute et validité des transitions")
	var m = await _new_match(true, false)
	var a: Fighter = m.fighter_a
	var b: Fighter = m.fighter_b
	var ca = _ctrl(a)
	var ai: AIController = b.controller
	ai.rng_seed = 20261119
	ai.reset()

	var invalid: Array[String] = []
	for f: Fighter in [a, b]:
		f.state_changed.connect(func(previous: Fighter.State, current: Fighter.State) -> void:
			if not FighterStateMachine.is_transition_allowed(previous, current):
				invalid.append("%s: %d -> %d" % [f.display_name, previous, current])
		)

	var jumps_done := 0
	var max_air_streak := 0
	var air_streak := 0
	for frame in 300:
		if frame % 55 == 5 and a.is_grounded() and (a.state == Fighter.State.IDLE or a.state == Fighter.State.WALK):
			ca.move_axis = 1.0 if frame % 110 == 5 else -1.0
			ca.press_jump()
			jumps_done += 1
		else:
			ca.move_axis = 0.0
		await _frames(1)
		if a.state == Fighter.State.JUMP:
			air_streak += 1
			max_air_streak = maxi(max_air_streak, air_streak)
		else:
			air_streak = 0
		if m.match_over:
			break

	_check(jumps_done >= 3, "pas assez de sauts simulés face à l'IA (%d)" % jumps_done)
	_check(invalid.is_empty(), "transitions illégales face à l'IA : %s" % [invalid])
	_check(max_air_streak <= 45, "combattant resté bloqué en l'air (%d frames)" % max_air_streak)
	_check(a.global_position.z == 0.0 and b.global_position.z == 0.0, "dérive Z détectée face à l'IA")
	_check(b.global_position.is_finite() and a.global_position.is_finite(), "position non finie détectée")
	await _close(m)
	_end()


# --- Mission 014 : accroupissement ---------------------------------------------------------

func _test_crouch_transitions_hold_release_and_movement() -> void:
	_begin("Mission 014 : IDLE/WALK -> CROUCH, maintien sans oscillation, relâchement, déplacement accroupi, Z = 0")
	var m = await _new_match(true, true)
	var a: Fighter = m.fighter_a
	var ca = _ctrl(a)
	var transitions: Array[Array] = []
	var postures: Array[Array] = []
	a.state_changed.connect(func(prev: Fighter.State, curr: Fighter.State) -> void:
		transitions.append([prev, curr])
	)
	a.posture_changed.connect(func(prev: FighterStateMachine.Posture, curr: FighterStateMachine.Posture) -> void:
		postures.append([prev, curr])
	)

	await _frames(3)
	transitions.clear()
	postures.clear()

	# 1. IDLE -> CROUCH + maintien prolongé (60 frames) sans oscillation.
	ca.crouch = true
	await _frames(60)
	_check(a.state == Fighter.State.CROUCH and a.is_crouching(), "CROUCH attendu depuis IDLE (state=%d)" % a.state)
	_check(a.get_posture() == FighterStateMachine.Posture.CROUCHING, "posture CROUCHING attendue")
	_check(transitions.size() == 1 and transitions[0] == [Fighter.State.IDLE, Fighter.State.CROUCH],
		"oscillation détectée pendant maintien prolongé : %s" % [transitions])
	_check(a.get_state_frame() >= 55, "state_frame réinitialisé pendant maintien (%d)" % a.get_state_frame())
	_check(a.global_position.z == 0.0 and a.velocity.z == 0.0, "dérive Z pendant accroupissement")

	# 2. Relâchement -> retour propre en IDLE / STANDING.
	ca.crouch = false
	await _frames(5)
	_check(a.state == Fighter.State.IDLE and not a.is_crouching() and a.get_posture() == FighterStateMachine.Posture.STANDING,
		"retour debout en IDLE manqué après relâchement (state=%d)" % a.state)
	_check(transitions.size() == 2 and transitions[1] == [Fighter.State.CROUCH, Fighter.State.IDLE],
		"transitions de relâchement incohérentes : %s" % [transitions])
	_check(postures.size() == 2
		and postures[0] == [FighterStateMachine.Posture.STANDING, FighterStateMachine.Posture.CROUCHING]
		and postures[1] == [FighterStateMachine.Posture.CROUCHING, FighterStateMachine.Posture.STANDING],
		"posture_changed incohérent : %s" % [postures])

	# 3. Appuis et relâchements rapides : propres et sans blocage.
	for _cycle in 3:
		ca.crouch = true
		await _frames(3)
		_check(a.state == Fighter.State.CROUCH, "cycle rapide : entrée CROUCH manquée")
		ca.crouch = false
		await _frames(3)
		_check(a.state == Fighter.State.IDLE, "cycle rapide : sortie IDLE manquée")

	# 4. Transition WALK -> CROUCH.
	ca.move_axis = -1.0
	await _frames(8)
	_check(a.state == Fighter.State.WALK, "WALK attendu avant accroupissement en marche")
	transitions.clear()
	ca.crouch = true
	await _frames(3)
	_check(a.state == Fighter.State.CROUCH and transitions.size() == 1
		and transitions[0] == [Fighter.State.WALK, Fighter.State.CROUCH],
		"transition WALK -> CROUCH invalide : %s" % [transitions])

	# 5. Déplacement horizontal accroupi : vitesse réduite, aucune oscillation CROUCH <-> WALK, Z = 0.
	var x_before := a.global_position.x
	ca.move_axis = -1.0
	var max_crouch_vx := 0.0
	for _i in 25:
		await _frames(1)
		max_crouch_vx = maxf(max_crouch_vx, absf(a.velocity.x))
	var expected_max := a.motor.max_speed * a.motor.crouch_speed_factor
	_check(a.state == Fighter.State.CROUCH and transitions.size() == 1,
		"déplacement accroupi ne doit pas osciller hors CROUCH : %s" % [transitions])
	_check(a.global_position.x < x_before - 0.3,
		"le combattant accroupi doit se déplacer horizontalement (dx=%.2f)" % (a.global_position.x - x_before))
	_check(absf(a.velocity.x) <= expected_max + 0.05,
		"vitesse accroupie excessive (%.2f > %.2f)" % [absf(a.velocity.x), expected_max])
	_check(a.global_position.z == 0.0 and a.velocity.z == 0.0, "dérive Z pendant déplacement accroupi")

	ca.move_axis = 0.0
	ca.crouch = false
	await _frames(15)
	_check(a.state == Fighter.State.IDLE and a.get_posture() == FighterStateMachine.Posture.STANDING,
		"retour IDLE après déplacement accroupi manqué")
	await _close(m)
	_end()


func _test_crouch_mutual_exclusion_with_jump_and_fsm_rules() -> void:
	_begin("Mission 014 : exclusion mutuelle CROUCH/JUMP et cohérence exhaustive des règles FSM")
	# 1. Règles déclaratives FSM pour CROUCH.
	_check(FighterStateMachine.is_transition_allowed(FighterStateMachine.State.IDLE, FighterStateMachine.State.CROUCH),
		"IDLE -> CROUCH doit être autorisé")
	_check(FighterStateMachine.is_transition_allowed(FighterStateMachine.State.WALK, FighterStateMachine.State.CROUCH),
		"WALK -> CROUCH doit être autorisé")
	for forbidden_to_crouch in [
		FighterStateMachine.State.ATTACK, FighterStateMachine.State.BLOCK,
		FighterStateMachine.State.DODGE, FighterStateMachine.State.JUMP,
		FighterStateMachine.State.HITSTUN, FighterStateMachine.State.BLOCKSTUN,
		FighterStateMachine.State.KO, FighterStateMachine.State.CROUCH,
	]:
		_check(not FighterStateMachine.is_transition_allowed(forbidden_to_crouch, FighterStateMachine.State.CROUCH),
			"transition interdite %d -> CROUCH autorisée" % forbidden_to_crouch)
	for forbidden_from_crouch in [
		FighterStateMachine.State.WALK, FighterStateMachine.State.JUMP,
		FighterStateMachine.State.BLOCKSTUN, FighterStateMachine.State.CROUCH,
	]:
		_check(not FighterStateMachine.is_transition_allowed(FighterStateMachine.State.CROUCH, forbidden_from_crouch),
			"transition interdite CROUCH -> %d autorisée" % forbidden_from_crouch)

	var m = await _new_match(true, true)
	var a: Fighter = m.fighter_a
	var ca = _ctrl(a)
	await _frames(2)

	# 2. Impossible de sauter directement depuis CROUCH.
	ca.crouch = true
	await _frames(4)
	_check(a.state == Fighter.State.CROUCH and not a.can_transition_to(Fighter.State.JUMP),
		"CROUCH ne doit pas pouvoir transitionner vers JUMP")
	ca.press_jump()
	await _frames(5)
	_check(a.state == Fighter.State.CROUCH and a.is_grounded() and a.global_position.y <= Fighter.GROUND_EPSILON,
		"saut déclenché depuis CROUCH (state=%d, y=%.3f)" % [a.state, a.global_position.y])

	# 3. Après relâchement explicite (CROUCH -> IDLE), le saut redevient possible.
	ca.crouch = false
	await _frames(2)
	_check(a.state == Fighter.State.IDLE, "IDLE attendu après relâchement")
	ca.press_jump()
	await _frames(2)
	_check(a.state == Fighter.State.JUMP and a.global_position.y > 0.1, "saut impossible après retour debout")

	# 4. Maintenir crouch en plein saut ne passe pas en CROUCH en l'air.
	ca.crouch = true
	await _frames(6)
	_check(a.state == Fighter.State.JUMP and a.get_posture() == FighterStateMachine.Posture.AIR,
		"CROUCH ne doit pas interrompre JUMP en l'air")
	ca.crouch = false
	for _i in 45:
		await _frames(1)
		if a.state != Fighter.State.JUMP:
			break

	# 5. Entrées simultanées jump + crouch depuis IDLE : mutuellement exclusives (crouch bloque jump).
	await _frames(3)
	ca.crouch = true
	ca.press_jump()
	await _frames(2)
	_check(a.state == Fighter.State.CROUCH and a.get_posture() == FighterStateMachine.Posture.CROUCHING,
		"jump + crouch simultanés doivent rester exclusifs en CROUCH (state=%d)" % a.state)
	ca.crouch = false
	await _close(m)
	_end()


func _test_crouch_interactions_attack_block_dodge_hitstun_ko_reset() -> void:
	_begin("Mission 014 : interactions CROUCH avec ATTACK, BLOCK, DODGE, HITSTUN, KO et reset de manche")
	var m = await _new_match(true, true)
	var a: Fighter = m.fighter_a
	var b: Fighter = m.fighter_b
	var ca = _ctrl(a)
	_place(a, -3.0)
	_place(b, 3.0)
	await _frames(2)

	# 1. CROUCH + ATTACK : conforme aux priorités FSM (CROUCH -> ATTACK), puis ATTACK non interrompu par crouch.
	ca.crouch = true
	await _frames(3)
	_check(a.state == Fighter.State.CROUCH, "CROUCH attendu avant attaque")
	ca.press_light()
	await _frames(2)
	_check(a.state == Fighter.State.ATTACK and a.get_posture() == FighterStateMachine.Posture.STANDING,
		"CROUCH + ATTACK doit lancer ATTACK selon les priorités FSM (state=%d)" % a.state)
	await _frames(4)
	_check(a.state == Fighter.State.ATTACK, "maintenir crouch ne doit pas interrompre ATTACK")
	ca.crouch = false
	await _frames(a.light_attack.total_frames() + 2)

	# 2. CROUCH + BLOCK : priorité BLOCK > CROUCH sans oscillation ; BLOCK non interrompu par crouch.
	ca.crouch = true
	await _frames(3)
	ca.block = true
	await _frames(10)
	_check(a.state == Fighter.State.BLOCK and a.is_blocking(),
		"CROUCH + BLOCK doit passer en BLOCK sans oscillation (state=%d)" % a.state)
	ca.block = false
	ca.crouch = false
	await _frames(3)

	# 3. CROUCH + DODGE : DODGE interrompt CROUCH et n'est pas interrompu par crouch.
	ca.crouch = true
	await _frames(3)
	ca.press_dodge()
	await _frames(2)
	_check(a.state == Fighter.State.DODGE, "CROUCH + DODGE doit lancer DODGE (state=%d)" % a.state)
	await _frames(6)
	_check(a.state == Fighter.State.DODGE, "maintenir crouch ne doit pas interrompre DODGE")
	ca.crouch = false
	await _frames(Fighter.DODGE_FRAMES + 10)

	# 4. Interruption par HITSTUN.
	ca.crouch = true
	await _frames(3)
	_check(a.state == Fighter.State.CROUCH, "CROUCH attendu avant HITSTUN")
	a.apply_hit(5.0, 12, -1.5, false)
	_check(a.state == Fighter.State.HITSTUN and a.get_posture() == FighterStateMachine.Posture.STANDING,
		"HITSTUN doit interrompre CROUCH (state=%d)" % a.state)
	ca.crouch = false
	await _frames(16)
	_check(a.state == Fighter.State.IDLE, "retour IDLE attendu après HITSTUN")

	# 5. Interruption par KO.
	ca.crouch = true
	await _frames(3)
	a.apply_hit(a.max_health + 10.0, 12, -2.0, false)
	_check(a.state == Fighter.State.KO and a.get_posture() == FighterStateMachine.Posture.KO,
		"KO doit interrompre CROUCH")
	await _frames(8)
	ca.crouch = false
	await _frames(5)
	_check(a.state == Fighter.State.KO, "relâcher crouch ne doit pas sortir de KO")

	# 6. Reset de round pendant CROUCH.
	a.reset_for_round()
	await _frames(2)
	ca.crouch = true
	await _frames(4)
	_check(a.state == Fighter.State.CROUCH, "CROUCH attendu avant reset_for_round")
	a.reset_for_round()
	_check(a.state == Fighter.State.IDLE and a.get_posture() == FighterStateMachine.Posture.STANDING
		and a.velocity == Vector3.ZERO,
		"reset_for_round() pendant CROUCH doit restaurer IDLE / STANDING")
	ca.crouch = false
	await _close(m)
	_end()


func _test_crouch_touch_controls_and_visual_sync() -> void:
	_begin("Mission 014 : bouton tactile Crouch, multitouch, glissement sans faux accroupissement et synchro visuelle")
	var m = await _new_match(false, true)
	var a: Fighter = m.fighter_a
	var left_pad: Control = m.get_node("Interface/TouchControls/LeftPad")
	var right_pad: Control = m.get_node("Interface/TouchControls/RightPad")
	var crouch_btn: TouchScreenButton = left_pad.get_node_or_null("Crouch")
	var jump_btn: TouchScreenButton = left_pad.get_node("Jump")
	var move_left: TouchScreenButton = left_pad.get_node("MoveLeft")
	var move_right: TouchScreenButton = left_pad.get_node("MoveRight")
	_check(crouch_btn != null and crouch_btn.visible, "bouton tactile LeftPad/Crouch manquant ou invisible")
	_check(crouch_btn.action == "move_down" and not crouch_btn.passby_press,
		"Crouch doit être relié à move_down avec passby_press = false")

	# Aucun chevauchement avec les boutons voisins ni dépassement du viewport.
	var crouch_rect := _button_rect(crouch_btn)
	var vp_rect := get_viewport().get_visible_rect()
	_check(vp_rect.encloses(crouch_rect),
		"le bouton Crouch dépasse du viewport (rect=%s, vp=%s)" % [crouch_rect, vp_rect])
	_check(not crouch_rect.intersects(_button_rect(move_left))
		and not crouch_rect.intersects(_button_rect(move_right))
		and not crouch_rect.intersects(_button_rect(jump_btn)),
		"le bouton Crouch chevauche MoveLeft, MoveRight ou Jump")
	for child in right_pad.get_children():
		var rb := child as TouchScreenButton
		if rb != null:
			_check(not crouch_rect.intersects(_button_rect(rb)), "le bouton Crouch chevauche %s" % rb.name)

	# Glisser entre MoveLeft et MoveRight ne déclenche aucun accroupissement involontaire.
	_touch(0, _button_center(move_left), true)
	await _frames(3)
	_drag(0, _button_center(move_left), _button_center(move_right))
	await _frames(3)
	_check(a.state != Fighter.State.CROUCH, "glisser entre les flèches a déclenché un accroupissement involontaire")
	_touch(0, _button_center(move_right), false)
	await _frames(15)

	# Mesure visuelle debout avant accroupissement.
	var visual := a.get_node("Visual")
	var standing_head_y := 0.0
	if visual is SilhouetteVisual:
		standing_head_y = (visual as SilhouetteVisual).joint_global(&"head").y

	# Maintien tactile sur Crouch = reste accroupi ; multitouch + MoveLeft = déplacement accroupi.
	var crouch_center := _button_center(crouch_btn)
	_touch(0, crouch_center, true)
	await _frames(8)
	_check(a.state == Fighter.State.CROUCH and a.get_posture() == FighterStateMachine.Posture.CROUCHING,
		"maintien tactile sur Crouch n'a pas activé CROUCH")

	# Vérification synchronisation visuelle capsule & silhouette.
	if visual is CapsuleVisual:
		var v3 := visual as Node3D
		_check(is_equal_approx(v3.scale.y, 0.65) and v3.rotation.z < -0.05,
			"visuel capsule non abaissé en CROUCH (scale.y=%.2f, rot.z=%.2f)" % [v3.scale.y, v3.rotation.z])
	elif visual is SilhouetteVisual:
		var sv := visual as SilhouetteVisual
		_check(sv.current_animation() == &"accroupi", "animation silhouette &'accroupi' attendue")
		var crouch_head_y := sv.joint_global(&"head").y
		_check(standing_head_y - crouch_head_y >= 0.25,
			"hauteur de tête silhouette insuffisamment abaissée (debout=%.3f, accroupi=%.3f)" % [standing_head_y, crouch_head_y])
		_check(absf(sv.lowest_point_global()) < 0.05,
			"pieds silhouette décollés ou sous le sol en CROUCH (%.3f)" % sv.lowest_point_global())

	# Multitouch simultané : Crouch (doigt 0) + MoveLeft (doigt 1) -> déplacement accroupi.
	var x_start := a.global_position.x
	_touch(1, _button_center(move_left), true)
	await _frames(20)
	_check(a.state == Fighter.State.CROUCH and a.global_position.x < x_start - 0.2,
		"multitouch Crouch + MoveLeft n'a pas déplacé le combattant accroupi")
	_touch(1, _button_center(move_left), false)
	await _frames(4)
	_check(a.state == Fighter.State.CROUCH, "relâcher MoveLeft ne doit pas quitter CROUCH")

	# Relâchement du bouton Crouch -> retour debout et aucune déformation visuelle permanente.
	_touch(0, crouch_center, false)
	await _frames(10)
	_check(a.state == Fighter.State.IDLE and a.get_posture() == FighterStateMachine.Posture.STANDING,
		"relâcher Crouch n'a pas remis le combattant debout")
	if visual is CapsuleVisual:
		var v3 := visual as Node3D
		_check(is_equal_approx(v3.scale.y, 1.0) and is_equal_approx(v3.rotation.z, 0.0),
			"déformation permanente capsule après CROUCH (scale.y=%.2f, rot.z=%.2f)" % [v3.scale.y, v3.rotation.z])
	elif visual is SilhouetteVisual:
		var sv := visual as SilhouetteVisual
		_check(sv.current_animation() == &"locomotion", "animation silhouette non revenue à locomotion")
		var recovered_head_y := sv.joint_global(&"head").y
		_check(absf(recovered_head_y - standing_head_y) < 0.04,
			"déformation permanente silhouette après CROUCH (avant=%.3f, après=%.3f)" % [standing_head_y, recovered_head_y])

	# Vérification clavier move_down maintenu via PlayerInputController.
	Input.action_press(&"move_down")
	await _frames(5)
	_check(a.state == Fighter.State.CROUCH, "action clavier move_down n'active pas CROUCH")
	Input.action_release(&"move_down")
	await _frames(5)
	_check(a.state == Fighter.State.IDLE, "relâcher move_down ne remet pas debout")
	await _close(m)
	_end()


func _test_crouch_ai_stability_and_no_regression() -> void:
	_begin("Mission 014 : stabilité de l'IA face à un joueur qui s'accroupit et validité des transitions")
	var m = await _new_match(true, false)
	var a: Fighter = m.fighter_a
	var b: Fighter = m.fighter_b
	var ca = _ctrl(a)
	var ai: AIController = b.controller
	ai.rng_seed = 20261119
	ai.reset()

	var invalid: Array[String] = []
	for f: Fighter in [a, b]:
		f.state_changed.connect(func(previous: Fighter.State, current: Fighter.State) -> void:
			if not FighterStateMachine.is_transition_allowed(previous, current):
				invalid.append("%s: %d -> %d" % [f.display_name, previous, current])
		)

	var crouch_entries := [0]
	a.state_changed.connect(func(_p: Fighter.State, c: Fighter.State) -> void:
		if c == Fighter.State.CROUCH:
			crouch_entries[0] += 1
	)

	for frame in 300:
		var phase := frame % 60
		ca.crouch = phase >= 10 and phase < 35
		ca.move_axis = -1.0 if phase >= 15 and phase < 30 else 0.0
		await _frames(1)
		if m.match_over:
			break
	ca.crouch = false
	ca.move_axis = 0.0

	_check(crouch_entries[0] >= 3, "pas assez de cycles d'accroupissement simulés face à l'IA (%d)" % crouch_entries[0])
	_check(invalid.is_empty(), "transitions illégales face à l'IA : %s" % [invalid])
	_check(a.global_position.z == 0.0 and b.global_position.z == 0.0, "dérive Z détectée face à l'IA")
	_check(a.global_position.is_finite() and b.global_position.is_finite(), "position non finie détectée")
	await _close(m)
	_end()


# --- Mission 017 : classification des attaques, hitboxes dynamiques et hurtboxes ----------

func _make_test_attack(
	id: StringName,
	attack_type: AttackData.AttackType,
	height: AttackData.Height,
	offset: Vector3,
	size: Vector3
) -> AttackData:
	var a := AttackData.new()
	a.id = id
	a.attack_type = attack_type
	a.height = height
	a.startup_frames = 5
	a.active_frames = 3
	a.recovery_frames = 8
	a.force = 20.0
	a.hitstun_frames = 10
	a.blockstun_frames = 6
	a.hitstop_frames = 2
	a.knockback = 1.5
	a.hitbox_offset = offset
	a.hitbox_size = size
	return a


func _test_attack_data_classification_and_reference_values() -> void:
	_begin("Mission 017 : classification AttackData, helpers et valeurs de référence light/heavy")
	var m = await _new_match(true, true)
	var a: Fighter = m.fighter_a
	var light := a.light_attack
	var heavy := a.heavy_attack

	# 1. Valeurs de référence exactes conservées sur light_attack et heavy_attack.
	_check(light.id == &"light" and light.attack_type == AttackData.AttackType.BLUNT and light.is_mid(),
		"classification de light_attack inattendue")
	_check(heavy.id == &"heavy" and heavy.attack_type == AttackData.AttackType.HEAVY and heavy.is_mid(),
		"classification de heavy_attack inattendue")
	_check(light.preferred_body_zone() == &"torso" and heavy.preferred_body_zone() == &"torso",
		"zone prioritaire attendue &'torso' pour MID")
	_check(_same_v3(light.hitbox_offset, Vector3(0.55, 1.25, 0.0)) and _same_v3(light.hitbox_size, Vector3(0.45, 0.6, 0.3)),
		"volume hitbox de référence light_attack modifié")
	_check(_same_v3(heavy.hitbox_offset, Vector3(0.55, 1.25, 0.0)) and _same_v3(heavy.hitbox_size, Vector3(0.45, 0.6, 0.3)),
		"volume hitbox de référence heavy_attack modifié")
	_check(is_equal_approx(light.hitbox_volume(), 0.45 * 0.6 * 0.3),
		"volume calculé incorrect (%.5f)" % light.hitbox_volume())
	_check(is_equal_approx(light.hitbox_y_bounds().x, 0.95) and is_equal_approx(light.hitbox_y_bounds().y, 1.55),
		"bornes Y de light_attack incorrectes : %s" % light.hitbox_y_bounds())
	_check(light.first_active_frame() == 6 and light.last_active_frame() == 8 and light.total_frames() == 18,
		"helpers de timing light_attack incorrects")
	_check(heavy.first_active_frame() == 15 and heavy.last_active_frame() == 18 and heavy.total_frames() == 40,
		"helpers de timing heavy_attack incorrects")

	# 2. Classification HIGH / MID / LOW sur AttackData personnalisées.
	var high_atk := _make_test_attack(&"test_high", AttackData.AttackType.SLASH, AttackData.Height.HIGH,
		Vector3(0.55, 1.62, 0.0), Vector3(0.45, 0.28, 0.30))
	var low_atk := _make_test_attack(&"test_low", AttackData.AttackType.PIERCE, AttackData.Height.LOW,
		Vector3(0.55, 0.30, 0.0), Vector3(0.48, 0.34, 0.30))
	_check(high_atk.is_high() and not high_atk.is_mid() and not high_atk.is_low() and high_atk.preferred_body_zone() == &"head",
		"helpers HIGH incohérents")
	_check(low_atk.is_low() and not low_atk.is_mid() and not low_atk.is_high() and low_atk.preferred_body_zone() == &"legs",
		"helpers LOW incohérents")
	_check(is_equal_approx(high_atk.hitbox_y_bounds().x, 1.48) and is_equal_approx(high_atk.hitbox_y_bounds().y, 1.76),
		"bornes Y HIGH incorrectes")
	_check(is_equal_approx(low_atk.hitbox_y_bounds().x, 0.13) and is_equal_approx(low_atk.hitbox_y_bounds().y, 0.47),
		"bornes Y LOW incorrectes")
	await _close(m)
	_end()


func _test_dynamic_hitbox_independence_and_pre_active_configuration() -> void:
	_begin("Mission 017 : hitboxes dynamiques indépendantes par combattant, configurées avant frames actives et réinitialisées")
	var m = await _new_match(true, true)
	var a: Fighter = m.fighter_a
	var b: Fighter = m.fighter_b
	var ca = _ctrl(a)
	_place(a, -3.0)
	_place(b, 3.0)
	await _frames(2)

	# 1. Les Shape3D des hitboxes de FighterA et FighterB doivent être strictement indépendantes.
	_check(a.hitbox.get_collision_shape() != b.hitbox.get_collision_shape(),
		"FighterA et FighterB partagent la même instance BoxShape3D de hitbox")

	# 2. Configuration appliquée dès la frame 0 (avant first_active_frame), sans affecter FighterB.
	var custom := _make_test_attack(&"test_reach", AttackData.AttackType.SLASH, AttackData.Height.LOW,
		Vector3(0.70, 0.32, 0.0), Vector3(0.60, 0.28, 0.30))
	var default_offset := b.hitbox.get_hitbox_offset()
	var default_size := b.hitbox.get_hitbox_size()
	a.light_attack = custom
	ca.press_light()
	await _frames(1)
	_check(a.state == Fighter.State.ATTACK and not a.hitbox.is_active(),
		"l'attaque doit être en startup (avant frames actives)")
	_check(_same_v3(a.hitbox.get_hitbox_offset(), custom.hitbox_offset)
		and _same_v3(a.hitbox.get_hitbox_size(), custom.hitbox_size),
		"hitbox de FighterA non configurée avant frames actives (offset=%s, size=%s)" % [a.hitbox.get_hitbox_offset(), a.hitbox.get_hitbox_size()])
	_check(is_equal_approx(a.hitbox.get_hitbox_volume(), custom.hitbox_volume()),
		"volume actif de hitbox incohérent")
	_check(_same_v3(b.hitbox.get_hitbox_offset(), default_offset)
		and _same_v3(b.hitbox.get_hitbox_size(), default_size),
		"modifier la hitbox de FighterA a altéré celle de FighterB")

	# 3. Sortie naturelle -> restauration de la géométrie par défaut.
	await _frames(custom.total_frames() + 1)
	_check(a.state == Fighter.State.IDLE and _same_v3(a.hitbox.get_hitbox_offset(), default_offset)
		and _same_v3(a.hitbox.get_hitbox_size(), default_size),
		"hitbox non restaurée après sortie naturelle d'ATTACK")

	# 4. Interruption forcée par HITSTUN -> restauration immédiate de la hitbox par défaut.
	ca.press_light()
	await _frames(2)
	_check(_same_v3(a.hitbox.get_hitbox_offset(), custom.hitbox_offset), "hitbox custom attendue avant interruption")
	a.apply_hit(5.0, 10, -1.0, false)
	_check(a.state == Fighter.State.HITSTUN and not a.hitbox.is_active()
		and _same_v3(a.hitbox.get_hitbox_offset(), default_offset)
		and _same_v3(a.hitbox.get_hitbox_size(), default_size),
		"hitbox non restaurée après interruption HITSTUN")

	# 5. reset_for_round() en cours d'attaque -> restauration immédiate.
	await _frames(14)
	ca.press_light()
	await _frames(2)
	a.reset_for_round()
	_check(_same_v3(a.hitbox.get_hitbox_offset(), default_offset)
		and _same_v3(a.hitbox.get_hitbox_size(), default_size),
		"hitbox non restaurée après reset_for_round()")
	await _close(m)
	_end()


func _test_hitbox_height_detection_hits_and_misses() -> void:
	_begin("Mission 017 : détection physique HIGH (head), MID (torso), LOW (legs) et coup manqué hors volume")
	var m = await _new_match(true, true)
	var a: Fighter = m.fighter_a
	var b: Fighter = m.fighter_b
	var ca = _ctrl(a)

	var hits: Array[Dictionary] = []
	a.hitbox.hit_detected.connect(func(hurtbox: Hurtbox, attack: AttackData, _attack_id: int) -> void:
		hits.append({"zone": hurtbox.body_zone, "height": attack.height, "id": attack.id})
	)

	var cases := [
		{
			"atk": _make_test_attack(&"probe_high", AttackData.AttackType.BLUNT, AttackData.Height.HIGH,
				Vector3(0.55, 1.62, 0.0), Vector3(0.50, 0.28, 0.30)),
			"zone": &"head",
			"should_hit": true,
		},
		{
			"atk": _make_test_attack(&"probe_mid", AttackData.AttackType.BLUNT, AttackData.Height.MID,
				Vector3(0.55, 1.18, 0.0), Vector3(0.50, 0.40, 0.30)),
			"zone": &"torso",
			"should_hit": true,
		},
		{
			"atk": _make_test_attack(&"probe_low", AttackData.AttackType.BLUNT, AttackData.Height.LOW,
				Vector3(0.55, 0.32, 0.0), Vector3(0.50, 0.32, 0.30)),
			"zone": &"legs",
			"should_hit": true,
		},
		{
			"atk": _make_test_attack(&"probe_short_miss", AttackData.AttackType.BLUNT, AttackData.Height.MID,
				Vector3(0.20, 1.18, 0.0), Vector3(0.20, 0.30, 0.30)),
			"zone": &"",
			"should_hit": false,
		},
	]

	for c in cases:
		a.reset_for_round()
		b.reset_for_round()
		_place(a, -0.45)
		_place(b, 0.45)
		await _frames(3)
		hits.clear()
		var atk: AttackData = c["atk"]
		var hp_before := b.health
		a.light_attack = atk
		ca.press_light()
		await _frames(atk.total_frames() + 4)
		if c["should_hit"]:
			_check(hits.size() == 1 and hits[0]["zone"] == c["zone"] and hits[0]["height"] == atk.height,
				"%s : zone/hauteur attendue %s, observé %s" % [atk.id, c["zone"], hits])
			_check(b.health < hp_before, "%s : aurait dû infliger des dégâts" % atk.id)
		else:
			_check(hits.is_empty() and is_equal_approx(b.health, hp_before),
				"%s : aurait dû manquer la cible (hits=%s, hp=%.1f)" % [atk.id, hits, b.health])

	await _close(m)
	_end()


func _test_hurtbox_posture_profiles_interruptions_and_reset() -> void:
	_begin("Mission 017 : hurtboxes STANDING vs CROUCHING, indépendance par combattant, interruptions et reset")
	var m = await _new_match(true, true)
	var a: Fighter = m.fighter_a
	var b: Fighter = m.fighter_b
	var ca = _ctrl(a)
	await _frames(2)

	# 1. Shapes Hurtbox strictement indépendantes entre FighterA et FighterB.
	for zone: StringName in [&"head", &"torso", &"legs"]:
		_check(a.get_hurtbox(zone).get_collision_shape() != b.get_hurtbox(zone).get_collision_shape(),
			"FighterA et FighterB partagent la même Shape3D de hurtbox (%s)" % zone)

	# 2. Valeurs de référence exactes STANDING (fighter.tscn).
	var head_a := a.get_hurtbox(&"head")
	var torso_a := a.get_hurtbox(&"torso")
	var legs_a := a.get_hurtbox(&"legs")
	var head_b := b.get_hurtbox(&"head")
	var torso_b := b.get_hurtbox(&"torso")
	var legs_b := b.get_hurtbox(&"legs")
	var stand_head := head_a.get_shape_y_bounds()
	var stand_torso := torso_a.get_shape_y_bounds()
	var stand_legs := legs_a.get_shape_y_bounds()
	_check(is_equal_approx(stand_head.x, 1.46) and is_equal_approx(stand_head.y, 1.78),
		"bornes Head STANDING modifiées : %s" % stand_head)
	_check(is_equal_approx(stand_torso.x, 0.855) and is_equal_approx(stand_torso.y, 1.505),
		"bornes Torso STANDING modifiées : %s" % stand_torso)
	_check(is_equal_approx(stand_legs.x, 0.0) and is_equal_approx(stand_legs.y, 0.90),
		"bornes Legs STANDING modifiées : %s" % stand_legs)

	# 3. Passage en CROUCHING : hurtboxes de FighterA abaissées, FighterB strictement inchangé.
	ca.crouch = true
	await _frames(3)
	_check(a.get_posture() == FighterStateMachine.Posture.CROUCHING, "posture CROUCHING attendue")
	var crouch_head := head_a.get_shape_y_bounds()
	var crouch_torso := torso_a.get_shape_y_bounds()
	var crouch_legs := legs_a.get_shape_y_bounds()
	_check(is_equal_approx(crouch_head.x, 0.90) and is_equal_approx(crouch_head.y, 1.22),
		"bornes Head CROUCHING incorrectes : %s" % crouch_head)
	_check(is_equal_approx(crouch_torso.x, 0.49) and is_equal_approx(crouch_torso.y, 0.95),
		"bornes Torso CROUCHING incorrectes : %s" % crouch_torso)
	_check(is_equal_approx(crouch_legs.x, 0.0) and is_equal_approx(crouch_legs.y, 0.54),
		"bornes Legs CROUCHING incorrectes : %s" % crouch_legs)
	_check(head_b.get_shape_y_bounds().is_equal_approx(stand_head)
		and torso_b.get_shape_y_bounds().is_equal_approx(stand_torso)
		and legs_b.get_shape_y_bounds().is_equal_approx(stand_legs),
		"accroupir FighterA a altéré les hurtboxes de FighterB")

	# 4. Relâchement vers STANDING -> restauration exacte.
	ca.crouch = false
	await _frames(3)
	_check(head_a.get_shape_y_bounds().is_equal_approx(stand_head)
		and torso_a.get_shape_y_bounds().is_equal_approx(stand_torso)
		and legs_a.get_shape_y_bounds().is_equal_approx(stand_legs),
		"hurtboxes non restaurées après retour debout")

	# 5. Interruption par HITSTUN pendant CROUCH -> restauration immédiate.
	ca.crouch = true
	await _frames(3)
	a.apply_hit(5.0, 10, -1.0, false)
	_check(a.state == Fighter.State.HITSTUN and head_a.get_shape_y_bounds().is_equal_approx(stand_head)
		and torso_a.get_shape_y_bounds().is_equal_approx(stand_torso)
		and legs_a.get_shape_y_bounds().is_equal_approx(stand_legs),
		"hurtboxes non restaurées après interruption HITSTUN")
	ca.crouch = false
	await _frames(14)

	# 6. Interruption par KO pendant CROUCH -> restauration immédiate.
	ca.crouch = true
	await _frames(3)
	a.apply_hit(a.max_health + 10.0, 10, -1.5, false)
	_check(a.state == Fighter.State.KO and head_a.get_shape_y_bounds().is_equal_approx(stand_head),
		"hurtboxes non restaurées après KO")
	ca.crouch = false

	# 7. reset_for_round() pendant CROUCH -> restauration immédiate.
	a.reset_for_round()
	await _frames(2)
	ca.crouch = true
	await _frames(3)
	_check(head_a.get_shape_y_bounds().is_equal_approx(crouch_head), "profil accroupi attendu avant reset")
	a.reset_for_round()
	_check(head_a.get_shape_y_bounds().is_equal_approx(stand_head)
		and torso_a.get_shape_y_bounds().is_equal_approx(stand_torso)
		and legs_a.get_shape_y_bounds().is_equal_approx(stand_legs),
		"hurtboxes non restaurées après reset_for_round()")
	ca.crouch = false
	await _close(m)
	_end()


func _test_hitbox_height_vs_crouch_hurtbox_geometry() -> void:
	_begin("Mission 017 : exploitabilité géométrique HIGH manque un volume accroupi, LOW touche debout et accroupi")
	var m = await _new_match(true, true)
	var a: Fighter = m.fighter_a
	var b: Fighter = m.fighter_b
	var ca = _ctrl(a)
	var cb = _ctrl(b)

	var hits: Array[StringName] = []
	a.hitbox.hit_detected.connect(func(hurtbox: Hurtbox, _attack: AttackData, _attack_id: int) -> void:
		hits.append(hurtbox.body_zone)
	)

	var high_atk := _make_test_attack(&"geo_high", AttackData.AttackType.BLUNT, AttackData.Height.HIGH,
		Vector3(0.55, 1.62, 0.0), Vector3(0.50, 0.28, 0.30))  # Y ∈ [1.48, 1.76]
	var low_atk := _make_test_attack(&"geo_low", AttackData.AttackType.BLUNT, AttackData.Height.LOW,
		Vector3(0.55, 0.30, 0.0), Vector3(0.50, 0.34, 0.30))  # Y ∈ [0.13, 0.47]

	# 1. HIGH sur FighterB accroupi (sommet hurtboxes = 1.22 m) -> manque géométriquement.
	_place(a, -0.45)
	_place(b, 0.45)
	cb.crouch = true
	await _frames(4)
	_check(b.get_posture() == FighterStateMachine.Posture.CROUCHING, "FighterB doit être accroupi")
	hits.clear()
	var hp_crouch := b.health
	a.light_attack = high_atk
	ca.press_light()
	await _frames(high_atk.total_frames() + 4)
	_check(hits.is_empty() and is_equal_approx(b.health, hp_crouch),
		"une hitbox HIGH [1.48..1.76] ne devrait pas toucher une cible accroupie [0.00..1.22] (hits=%s)" % [hits])

	# 2. LOW sur FighterB accroupi (Legs ∈ [0.00, 0.54]) -> touche &'legs'.
	hits.clear()
	a.light_attack = low_atk
	ca.press_light()
	await _frames(low_atk.total_frames() + 4)
	_check(hits.size() == 1 and hits[0] == &"legs" and b.health < hp_crouch,
		"une hitbox LOW [0.13..0.47] doit toucher &'legs' sur cible accroupie (hits=%s)" % [hits])

	cb.crouch = false
	await _close(m)
	_end()




