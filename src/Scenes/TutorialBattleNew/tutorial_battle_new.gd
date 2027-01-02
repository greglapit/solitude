class_name TutorialBattleNew
extends Battle

const DIALOGUE_PATH: String = "res://Scenes/TutorialBattleNew/tutorial_new.dialogue"
const EXPLAIN_READ_DELAY: float = 1.0

enum Explains {
	INITIATIVE,
	CHAIN,
	CUT_SOCKET,
}

var cards_left_on_ground: int = 4
var grabbed_last_card: bool = false
var allowed_draw: bool = false
var finished_tutorial: bool = false
var reached_max_hand: bool = false
var equipped_first_card: bool = false
var equipped_second_card: bool = false
var equipped_fourth_card: bool = false
var hinted_grab_new_card: bool = false
var explained_initiative: bool = false
var explained_chain: bool = false
var explained_cut_socket: bool = false
var force_grab_card: bool = false
var force_equip_rank: int = 0
var force_chain_attack: bool = false
var force_cut: bool = false
var enemy_freed_counter: int = 0
var highlighted_card: MiniCard = null
var ground_cards_pressed: bool = false
var ground_cards_hovered: bool = false

var tutorial_cards: Array[Dictionary] = [
	{"rank": 2},
	{"rank": 1},
	{"rank": 2},
	{"rank": 3, "durability": 2},
]

var tutorial_enemies: Array[Dictionary] = [
	# First wave
	{"rank": 3, "true_rank": 3},
	{"rank": 2, "true_rank": 2},
	{"rank": 5, "true_rank": 5},
	# Second wave
	{"rank": 3, "true_rank": 3},
	{"rank": 2, "true_rank": 2},
	{"rank": 1, "true_rank": 1},
]

@onready var cards_on_ground: Sprite2D = $CardsOnGround
@onready var cards_on_ground_area: Area2D = $CardsOnGround/ClickArea
@onready var mini_card_highlight: AnimatedSprite2D = $MiniCardHighlight
@onready var button_highlight: AnimatedSprite2D = $UI/ButtonHighlight
@onready var tutorial_ap: AnimationPlayer = $TutorialAnimationPlayer
@onready var hands_panel: PanelContainer = get_node_or_null("UI/HandsLabel") as PanelContainer
@onready var bottom_center_ui: HBoxContainer = get_node_or_null("UI/BottomCenterUI") as HBoxContainer
@onready var explanations: CanvasLayer = $Explanations
@onready var explanation_dimmer: ColorRect = $Explanations/Dimmer


# === Built In =================================================================
#region

func _init() -> void:
	scene_id = Globals.scenes.TUTORIAL_BATTLE


func _ready() -> void:
	super()
	if is_instance_valid(bottom_center_ui):
		bottom_center_ui.hide()
		bottom_center_ui.modulate = Color(1, 1, 1, 0)
	if is_instance_valid(chain_button):
		chain_button.hide()
		chain_button.modulate = Color(1, 1, 1, 0)
	if is_instance_valid(turn_clock):
		turn_clock.hide()
		turn_clock.modulate = Color(1, 1, 1, 0)
	if is_instance_valid(mini_card_container):
		mini_card_container.modulate = Color(1, 1, 1, 0)
	if is_instance_valid(health_bar):
		health_bar.modulate = Color(1, 1, 1, 0)
	if is_instance_valid(hands_panel):
		hands_panel.hide()
		hands_panel.modulate = Color(1, 1, 1, 0)

	explanation_dimmer.gui_input.connect(_on_explanations_gui_input)
	tutorial_ap.animation_finished.connect(_on_tutorial_ap_animation_finished)
	cards_on_ground_area.input_event.connect(_on_cards_on_ground_input_event)
	cards_on_ground_area.mouse_entered.connect(_on_cards_on_ground_mouse_entered)
	cards_on_ground_area.mouse_exited.connect(_on_cards_on_ground_mouse_exited)

	cards_on_ground.frame = 0
	max_rounds = 3
	player.force_hide_cards = true
	player.play(&"tutorial_laying")


func _input(event: InputEvent) -> void:
	if ground_cards_pressed and event is InputEventMouseButton \
			and event.button_index == MOUSE_BUTTON_LEFT \
			and not event.pressed:
		var should_grab: bool = ground_cards_hovered
		ground_cards_pressed = false
		if should_grab:
			_on_cards_on_ground_clicked()
	super(event)


func _unhandled_input(event: InputEvent) -> void:
	if pause_input:
		return
	if explanations.visible and not (event is InputEventMouseMotion) and event.is_pressed() and not event.is_echo():
		dismiss_explanation()
		get_viewport().set_input_as_handled()
		return
	super(event)


func _process(_delta: float) -> void:
	super(_delta)
	if is_instance_valid(highlighted_card) and is_instance_valid(highlighted_card.sprite2d):
		mini_card_highlight.global_position = highlighted_card.sprite2d.global_position

#endregion


# === Custom Methods ===========================================================
#region

## Plays a tutorial dialogue cue in the embedded BattleDialogueBox and hooks Joker talking animations.
func balloon_and_connect(starting_loc: String) -> void:
	if not is_instance_valid(dialogue_box):
		push_error("BattleDialogueBox is missing from UI/BottomRightUI/JokerReactions.")
		return
	dialogue_box.skippable = false
	if not dialogue_box.dialogue_label.started_typing.is_connected(_on_started_typing):
		dialogue_box.dialogue_label.started_typing.connect(_on_started_typing)
	if not dialogue_box.dialogue_label.finished_typing.is_connected(_on_finished_typing):
		dialogue_box.dialogue_label.finished_typing.connect(_on_finished_typing)
	if is_instance_valid(joker_reactions):
		joker_reactions.stay_spawned = true
	dialogue_box.start(load(DIALOGUE_PATH), starting_loc, [self])
	await dialogue_box.dialogue_finished
	if is_instance_valid(joker_reactions):
		joker_reactions.stay_spawned = false
		joker_reactions.play_despawn()


## Waits for the specified duration in seconds.
func wait(sec: float) -> void:
	await get_tree().create_timer(sec).timeout


func initialize() -> void:
	await balloon_and_connect("start")
	force_grab_card = true
	set_grab_highlight(true)
	pause_input = false


func end_battle() -> void:
	battle_ending = true
	pause_input = true
	if is_instance_valid(weapon_desc):
		weapon_desc.play(&"RESET")
	if is_instance_valid(weapon_gems):
		weapon_gems.hide()
	if is_instance_valid(joker_reactions):
		joker_reactions.play(&"RESET")
	equip_mini_card(null)
	for mini_card: MiniCard in get_hand_cards():
		mini_card.damage(mini_card.durability)
	player.play(&"base_dazed")
	await get_tree().create_timer(3.0).timeout

	ProgressTracker.force_encounters = [Globals.scenes.KOD]
	ProgressTracker.force_gift_weapon = "1_philo_weapon"
	change_scn.emit(Globals.scenes.MAIN_MENU, false, false)


func spawn_enemy(num: int = 1, enemy_data: Dictionary = {}) -> void:
	if tutorial_enemies.is_empty():
		super(num, enemy_data)
		return

	var tutorial_enemies_left: int = mini(tutorial_enemies.size(), 3)
	var left_over: int = num - tutorial_enemies_left
	for i: int in range(tutorial_enemies_left):
		var next_enemy_data: Dictionary = tutorial_enemies[0]
		tutorial_enemies.remove_at(0)
		await super(1, next_enemy_data)

	if left_over >= 1:
		super(left_over)


## Spawns the next scripted tutorial card from the ground pile.
func spawn_tutorial_card(amt: int = 1) -> void:
	if cards_left_on_ground == 0:
		return

	for i: int in range(amt):
		if tutorial_cards.is_empty():
			break
		spawn_card(tutorial_cards[0])
		tutorial_cards.remove_at(0)

	align_mini_cards(true)
	cards_left_on_ground = maxi(cards_left_on_ground - amt, 0)
	cards_on_ground.frame = mini(cards_on_ground.frame + amt, 4)

	match cards_left_on_ground:
		3:
			var hand_cards: Array[MiniCard] = get_hand_cards()
			if not hand_cards.is_empty():
				highlight_mini_card(hand_cards[0])
		2:
			force_equip_rank = 1
			highlight_card_by_rank(force_equip_rank)
		1:
			force_equip_rank = 2
			highlight_card_by_rank(force_equip_rank)

	if cards_left_on_ground == 0:
		grabbed_last_card = true
		cards_on_ground_area.input_pickable = false


## Finds and highlights the first MiniCard in hand matching the given rank.
func highlight_card_by_rank(rank: int) -> void:
	var matching_cards: Array[MiniCard] = []
	for card: MiniCard in get_hand_cards():
		if card.rank == rank:
			matching_cards.append(card)
	if matching_cards.is_empty():
		push_error("Forcing rank %d card that player doesn't have." % rank)
		return
	highlight_mini_card(matching_cards[0])


## Displays the requested tutorial explanation overlay and briefly locks input.
func explain(scn: Explains) -> void:
	if explanations.visible:
		return
	pause_input = true
	match scn:
		Explains.INITIATIVE:
			tutorial_ap.play(&"explain_initiative")
			await tutorial_ap.animation_finished
			explained_initiative = true
		Explains.CHAIN:
			tutorial_ap.play(&"explain_chain")
			await tutorial_ap.animation_finished
			tutorial_ap.play(&"chain_button_show")
			await tutorial_ap.animation_finished
			force_chain_attack = true
			explained_chain = true
		Explains.CUT_SOCKET:
			explained_cut_socket = true
			force_cut = true
			tutorial_ap.play(&"explain_cut_socket")
			await tutorial_ap.animation_finished
			update_weapon_gems()

	await get_tree().create_timer(EXPLAIN_READ_DELAY).timeout
	pause_input = false


## Dynamically positions and plays ButtonHighlight centered over the target Control.
func highlight_control(target: Control) -> void:
	if not is_instance_valid(target) or not is_instance_valid(button_highlight):
		return
	var target_rect: Rect2 = target.get_global_rect()
	button_highlight.global_position = target_rect.get_center()
	button_highlight.scale = Vector2(
			maxf(target_rect.size.x / 48.0, 1.0),
			maxf(target_rect.size.y / 32.0, 1.0)
	)
	button_highlight.show()
	button_highlight.play(&"default")
	button_highlight.set_frame_and_progress(0, 0.0)
	await button_highlight.animation_finished
	button_highlight.hide()


## Highlights the currently removable WeaponGems slot (or the whole gem bar as fallback).
func highlight_weapon_gem_remove() -> void:
	if not is_instance_valid(weapon_gems):
		return
	var remove_idx: int = weapon_gems.current_rank - 1
	if remove_idx >= 0 and remove_idx < weapon_gems.slots.size():
		await highlight_control(weapon_gems.slots[remove_idx])
	else:
		await highlight_control(weapon_gems)


func update_weapon_gems() -> void:
	if not explained_cut_socket:
		if is_instance_valid(weapon_gems):
			weapon_gems.hide()
		return
	super()
	if (
			force_cut
			and is_instance_valid(weapon_gems)
			and is_instance_valid(mini_equipped)
			and curr_weapon != null
			and is_instance_valid(weapon_desc)
			and (weapon_desc.is_content_visible() or is_reopening_weapon_desc)
	):
		var can_modify: bool = actions >= 1 and mini_equipped.durability > 1
		var allow_remove: bool = Globals.armory.keys().has(mini_equipped.rank - 1)
		weapon_gems.update_gems(mini_equipped.rank, can_modify, false, allow_remove)


## Hides the currently displayed explanation overlay.
func dismiss_explanation() -> void:
	if not explanations.visible:
		return
	pause_input = true
	tutorial_ap.play(&"explain_hide")
	await tutorial_ap.animation_finished
	pause_input = false


## Highlights the ground card pile via shader blink (and Player cards highlight when visible).
func set_grab_highlight(enabled: bool) -> void:
	var ground_mat: ShaderMaterial = cards_on_ground.material as ShaderMaterial
	if is_instance_valid(ground_mat):
		ground_mat.set_shader_parameter("enabled", enabled and not grabbed_last_card)

	if is_instance_valid(player):
		player.set_cards_highlight(enabled)


## Highlights a specific MiniCard in the hand.
func highlight_mini_card(card: MiniCard = null) -> void:
	highlighted_card = card
	if not is_instance_valid(card):
		mini_card_highlight.hide()
		mini_card_highlight.stop()
		return

	if card != mini_equipped:
		mini_card_highlight.global_position = card.sprite2d.global_position
		mini_card_highlight.show()
		mini_card_highlight.play(&"default")
		await mini_card_highlight.animation_finished
		mini_card_highlight.hide()


func update_cards_highlight() -> void:
	if force_grab_card and curr_weapon == null and actions > 0:
		set_grab_highlight(true)
		return
	set_grab_highlight(false)
	super()


func transition_equip_mini_card(target_card: MiniCard = null, keep_gems_visible: bool = false, unlock_input: bool = true) -> void:
	if is_instance_valid(target_card) and force_grab_card:
		await balloon_and_connect("hint_grab_new_card")
		return

	if is_instance_valid(target_card) and force_equip_rank > 0 and target_card.rank != force_equip_rank:
		await balloon_and_connect("hint_equip_crit_card")
		if is_instance_valid(highlighted_card):
			highlight_mini_card(highlighted_card)
		return

	if is_instance_valid(target_card):
		highlight_mini_card(null)

	await super(target_card, keep_gems_visible, false)

	if is_instance_valid(mini_equipped) and (not grabbed_last_card or not equipped_fourth_card):
		match cards_left_on_ground:
			3:
				if mini_equipped.rank == 2 and not equipped_first_card:
					equipped_first_card = true
					await balloon_and_connect("equip_first_card")
					if explanations.visible:
						return
			2:
				if mini_equipped.rank == 1 and not equipped_second_card:
					equipped_second_card = true
					await balloon_and_connect("equip_second_card")
			0:
				if mini_equipped.rank == 3 and not equipped_fourth_card:
					equipped_fourth_card = true
					await balloon_and_connect("equip_fourth_card")

	if finished_tutorial and not reached_max_hand:
		if get_hand_cards().size() + int(is_instance_valid(mini_equipped)) == Globals.max_draw:
			reached_max_hand = true
			await balloon_and_connect("reached_max_hand")

	if unlock_input and not explanations.visible:
		pause_input = false


func equip_mini_card(mini_card: MiniCard = null, player_update: bool = true, cancel_reopen: bool = true, play_card_equip: bool = true) -> void:
	if is_instance_valid(mini_card):
		highlight_mini_card(null)

	super(mini_card, player_update, cancel_reopen, play_card_equip)


## Handles grabbing a scripted ground card from the pile.
func grab_ground_card() -> void:
	if pause_input or actions <= 0:
		return

	pause_input = true
	force_grab_card = false
	set_grab_highlight(false)
	actions -= 1
	await player.play(&"tutorial_grab_cards")
	if is_instance_valid(mini_card_container) and mini_card_container.modulate.a < 1.0:
		var tween: Tween = create_tween()
		tween.tween_property(mini_card_container, "modulate", Color(1, 1, 1, 1), 0.3)
	spawn_tutorial_card(1)
	player.play(&"base_idle")
	pause_input = false

#endregion


# === Signal Callbacks =========================================================
#region

func _on_started_typing() -> void:
	if is_instance_valid(joker_reactions):
		joker_reactions.play("talking")


func _on_finished_typing() -> void:
	if is_instance_valid(joker_reactions):
		joker_reactions.play("idle")


func _on_cards_on_ground_input_event(_viewport: Node, event: InputEvent, _shape_idx: int) -> void:
	if event is InputEventMouseButton \
			and event.button_index == MOUSE_BUTTON_LEFT \
			and event.pressed:
		ground_cards_pressed = true
		ground_cards_hovered = true


func _on_cards_on_ground_mouse_entered() -> void:
	ground_cards_hovered = true


func _on_cards_on_ground_mouse_exited() -> void:
	ground_cards_hovered = false


func _on_cards_on_ground_clicked() -> void:
	if pause_input or pressed_card or dragging or not spam_timer.is_stopped():
		return
	if is_instance_valid(weapon_desc) and weapon_desc.is_animating():
		return
	if grabbed_last_card or curr_weapon != null or actions <= 0:
		return
	grab_ground_card()


func _on_player_clicked() -> void:
	if pause_input or pressed_card or dragging or not spam_timer.is_stopped():
		return
	if is_instance_valid(weapon_desc) and weapon_desc.is_animating():
		return
	if curr_weapon != null:
		super()
		return
	if actions <= 0:
		return

	if not grabbed_last_card:
		return

	if allowed_draw:
		force_grab_card = false
		set_grab_highlight(false)
		super()
	else:
		await balloon_and_connect("no_more_cards_left")


func _on_joker_card_drawn() -> void:
	super()
	if finished_tutorial and is_instance_valid(hands_panel) and not hands_panel.visible:
		await balloon_and_connect("generated_first_time")
		if is_instance_valid(joker_reactions):
			joker_reactions.play("crit_expend")
		tutorial_ap.play(&"hands_label_show")
		await tutorial_ap.animation_finished


func _on_weapon_gem_added(_new_rank: int) -> void:
	if force_cut:
		await balloon_and_connect("hint_cut")
		await highlight_weapon_gem_remove()
		return
	super(_new_rank)


func _on_weapon_gem_removed(_new_rank: int) -> void:
	force_cut = false
	super(_new_rank)


func _on_attack_button_pressed() -> void:
	if force_cut:
		await balloon_and_connect("hint_cut")
		await highlight_weapon_gem_remove()
		return
	if force_chain_attack:
		await balloon_and_connect("hint_chain_attack")
		await highlight_control(chain_button)
		return
	super()


func _on_chain_button_pressed() -> void:
	if force_cut:
		await balloon_and_connect("hint_cut")
		await highlight_weapon_gem_remove()
		return
	super()
	force_chain_attack = false


func _on_weapon_combat_fin(_weapon: Weapon, block_unequip: bool = false) -> void:
	if finished_tutorial:
		super(_weapon, block_unequip)
		return

	var play_first_time_draw: bool = false
	if enemy_freed_counter == 3 or enemy_freed_counter == 4:
		block_unequip = true
	elif enemy_freed_counter == 5:
		allowed_draw = true
		play_first_time_draw = true

	super(_weapon, block_unequip)

	if equipped_first_card and not hinted_grab_new_card:
		await balloon_and_connect("hint_grab_new_card")
		force_grab_card = true
		hinted_grab_new_card = true
		update_cards_highlight()

	if play_first_time_draw:
		await balloon_and_connect("first_time_draw")
		finished_tutorial = true
		if is_instance_valid(player):
			player.force_hide_cards = false
			player.update_cards_visibility(player.animation_player.current_animation)
		force_grab_card = true
		update_cards_highlight()


func _on_enemy_freed(_enemy: Enemy) -> void:
	enemy_freed_counter += 1
	var kill_count: int = enemy_freed_counter
	await super(_enemy)

	match kill_count:
		1:
			force_equip_rank = 0
			highlighted_card = null
			force_grab_card = true
			update_cards_highlight()
		2:
			await explain(Explains.CHAIN)
		3:
			force_equip_rank = 0
			equip_mini_card(null)
			var cards_to_break: Array[MiniCard] = get_hand_cards()
			for card: MiniCard in cards_to_break:
				card.damage(card.durability)
			if not cards_to_break.is_empty() and is_instance_valid(cards_to_break.back()):
				await cards_to_break.back().tree_exited
			await balloon_and_connect("weapon_break")
			equip_mini_card(null)
			force_grab_card = true
			update_cards_highlight()
		4:
			await explain(Explains.CUT_SOCKET)


func _on_explanations_gui_input(event: InputEvent) -> void:
	_unhandled_input(event)


func _on_tutorial_ap_animation_finished(anim_name: StringName) -> void:
	if anim_name == &"explain_hide" and is_instance_valid(turn_clock) and not turn_clock.visible:
		tutorial_ap.play(&"attack_buttons_show")

#endregion
