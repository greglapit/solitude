class_name Battle
extends Node2DScene

signal pause_input_update(val: bool)

const DRAG_THRESHOLD: float = 1.0
const SELECT_COOLDOWN_DURATION: float = 0.2
const FAILSAFE_LOCK_TIMEOUT: float = 3.0

# Used internally
var mini_equipped: MiniCard # Current card player has equipped
var curr_weapon: Weapon: # Current player weapon
	set(value):
		curr_weapon = value
		active_weapon(value)
var player_weapons: Dictionary = {} ## Rank : Weapon
var enemies: Array = []
var hp: int = Globals.hp:
	set(value):
		Globals.hp = value
		hp = value
var attacks: int = Globals.attacks # Attacks player has left
var actions: int = Globals.actions # Actions player has left (draw, cut, socket)
var crits_stored: int = 0: # Number of crits stored
	set(value):
		crits_stored = 3 if crit_infinite else value
var drawing: bool = false # Turned on when drawing started, off when it ends
var chaining: bool = false # Turned on when chain attack is occurring
var pausing_weapons: Array[Weapon] = [] # Weapon pausing chaining for effects to take place
var combat_data: Dictionary = {
	"hp_delta": 0,
	"durability_delta": 0,
	"attacks": 0,
}
var pause_input: bool = true: # Stops minicard/attack inputs when drawing or attacking
	set(value):
		pause_input_update.emit(value)
		pause_input = value
		if not value:
			locked_idle_duration = 0.0
var turn_order_flipped: bool = false:
	set(value):
		turn_order_flipped = value
		update_turn_clock()
var enemy_just_attacked: bool = false

# MiniCard dragging and equipping
var click_pos: Vector2 = Vector2.ZERO
var drag_offset: Vector2 = Vector2.ZERO
var pressed_card: MiniCard = null
var dragging: bool = false
var dragged_card: MiniCard = null
var select_on_cooldown: bool = false
var select_cooldown_token: int = 0
var is_transitioning_weapon_desc: bool = false
var is_reopening_weapon_desc: bool = false
var weapon_desc_reopen_token: int = 0
var align_cards_tween: Tween = null

# Failsafe
var locked_idle_duration: float = 0.0
var battle_ending: bool = false

# Presets
var curr_round: int = 1
var max_rounds: int = 5

# DEV TOOLS
var crit_infinite: bool = false:
	set(value):
		crit_infinite = value
		if crit_infinite:
			crits_stored = 3

@onready var firework_particle: GPUParticles2D = $FireworkGPUParticles2D
@onready var tatters_particle: GPUParticles2D = $TattersGPUParticles2D # DEPRECATED

@onready var player: Player = $Player
@onready var weapon_desc: WeaponDesc = get_node_or_null("UI/BottomLeftUI/WeaponDesc") as WeaponDesc
@onready var weapon_gems: WeaponGems = get_node_or_null("UI/BottomLeftUI/MarginContainer/WeaponGems") as WeaponGems
@onready var joker_reactions: JokerReactions = get_node_or_null("UI/BottomRightUI/JokerReactions") as JokerReactions
@onready var dialogue_box: BattleDialogueBox = get_node_or_null("UI/BottomRightUI/JokerReactions/BattleDialogueBox") as BattleDialogueBox
@onready var health_bar: PanelContainer = get_node_or_null("UI/BottomRightUI/HealthBar") as PanelContainer
@onready var chain_button: TextureButton = get_node_or_null("UI/BottomCenterUI/HBoxContainer/ChainButton") as TextureButton
@onready var attack_button: TextureButton = get_node_or_null("UI/BottomCenterUI/HBoxContainer/AttackButton") as TextureButton
@onready var crit_indicator: CritIndicator = get_node_or_null("UI/BottomCenterUI/CritContainer/CritIndicator") as CritIndicator
@onready var turn_clock: TurnClock = get_node_or_null("UI/TurnClock") as TurnClock
@onready var hands_label: Label = get_node_or_null("UI/HandsLabel/Label") as Label
@onready var spam_timer: Timer = $SpamTimer
@onready var input_failsafe_timer: Timer = $InputFailsafeTimer
@onready var camera: Camera2D = $BattleCamera2D
@onready var mini_card_container: Control = $UI/BottomRightUI/MiniCardContainer
@onready var armory_capacity_label: Label = get_node_or_null("UI/BottomRightUI/MiniCardContainer/ArmoryCapacityLabel") as Label
@onready var enemy_target_pos_node: Marker2D = $EnemyTargetPosition
@onready var enemy_positions: Array[Vector2] = get_enemy_positions()


# === Built In =================================================================
#region

func _init() -> void:
	scene_id = Globals.scenes.BATTLE


func _ready() -> void:
	hp = Globals.hp
	if crit_infinite:
		crits_stored = 3
	if is_instance_valid(hands_label):
		hands_label.text = "Hands: %d/%d" % [curr_round, max_rounds]
	Globals.recalculate_rank_weights()

	load_armory()
	connect_battle_ui()
	if is_instance_valid(player):
		player.clicked.connect(_on_player_clicked)
	if is_instance_valid(mini_card_container):
		mini_card_container.resized.connect(_on_mini_card_container_resized)
	equip_mini_card(null)
	align_mini_cards.call_deferred(false)
	update_cards_highlight()
	update_armory_capacity()
	

func _input(event: InputEvent) -> void:
	if not is_instance_valid(pressed_card):
		pressed_card = null
		return

	if pause_input or pressed_card.used:
		pressed_card = null
		dragging = false
		dragged_card = null
		return

	if event is InputEventMouseMotion:
		var mouse_pos: Vector2 = get_viewport().get_mouse_position()
		if not dragging and mouse_pos.distance_to(click_pos) >= DRAG_THRESHOLD:
			dragging = true
			dragged_card = pressed_card
			dragged_card.deselect()
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
		var released_card: MiniCard = pressed_card
		pressed_card = null
		if not dragging:
			transition_equip_mini_card(released_card)
			spam_timer.wait_time = 0.5
			spam_timer.start()
		else:
			dragging = false
			dragged_card = null
			var return_tween: Tween = align_mini_cards()
			start_drag_return_select_cooldown(return_tween)


func _unhandled_input(event: InputEvent) -> void:
	if pause_input:
		return

	if event.is_action_pressed("draw_button"):
		if actions <= 0:
			return
		request_draw()
	elif event.is_action_pressed("attack_button"):
		_on_attack_button_pressed()
	elif event.is_action_pressed("chain_button"):
		_on_chain_button_pressed()
	elif event.is_action_pressed("pass_button"):
		if curr_weapon != null and is_instance_valid(weapon_desc) and weapon_desc.is_open:
			await transition_equip_mini_card(null, false, false)
		else:
			equip_mini_card(null)
		pause_input = true
		initiate_combat()


func _process(_delta: float) -> void:
	if dragging and dragged_card:
		# Failsafe to stop dragging when not holding button
		if not Input.is_action_pressed("left_click"):
			dragging = false
			pressed_card = null
			var return_tween: Tween = align_mini_cards()
			start_drag_return_select_cooldown(return_tween)
			dragged_card = null
		else:
			dragged_card.deselect()
			dragged_card.z_index += 1
			dragged_card.position = mini_card_container.get_local_mouse_position() + drag_offset

#endregion


# === Helper Methods ===========================================================
#region

## Collects enemy slot positions from EnemyTargetPosition and its child Marker2Ds
func get_enemy_positions() -> Array[Vector2]:
	var positions: Array[Vector2] = [to_local(enemy_target_pos_node.global_position)]
	for child: Node in enemy_target_pos_node.get_children():
		if child is Marker2D:
			positions.append(to_local((child as Marker2D).global_position))
	return positions


## Returns all valid, alive Enemy nodes currently in battle
func get_active_enemies() -> Array[Enemy]:
	var result: Array[Enemy] = []
	for node: Node in get_tree().get_nodes_in_group("enemies"):
		if node is Enemy and is_instance_valid(node) and not node.is_dead:
			result.append(node as Enemy)
	return result


## Returns all valid, unbroken MiniCard nodes currently in the player's hand
func get_hand_cards() -> Array[MiniCard]:
	var result: Array[MiniCard] = []
	for node: Node in get_tree().get_nodes_in_group("mini_cards"):
		if (
				node is MiniCard
				and is_instance_valid(node)
				and not node.is_queued_for_deletion()
				and (node as MiniCard).durability > 0
		):
			result.append(node as MiniCard)
	return result


## Sorts MiniCards horizontally by their current global X position
func sort_cards_by_position(cards: Array) -> void:
	cards.sort_custom(func(a: MiniCard, b: MiniCard) -> bool:
			return a.global_position.x < b.global_position.x
	)


## Returns the center of MiniCardContainer in its local coordinates
func get_armory_center() -> Vector2:
	var target_size: Vector2 = mini_card_container.size
	if target_size.x <= 0.0 and is_instance_valid(health_bar):
		target_size.x = health_bar.get_combined_minimum_size().x
	if target_size.y <= 0.0:
		target_size.y = mini_card_container.custom_minimum_size.y
	return target_size * 0.5


## Connects standard interaction and lifecycle signals for a MiniCard
func connect_mini_card_signals(mini_card: MiniCard) -> void:
	mini_card.input_event.connect(_on_mini_card_input_event.bind(mini_card))
	mini_card.mouse_entered.connect(_on_mini_card_mouse_entered.bind(mini_card))
	mini_card.mouse_exited.connect(_on_mini_card_mouse_exited.bind(mini_card))
	mini_card.damaged.connect(_on_mini_card_damaged.bind(mini_card))
	mini_card.free.connect(_on_mini_card_free)
	mini_card.tree_exited.connect(_on_mini_card_tree_exited)


## Connects battle and weapon signals for a spawned Enemy
func connect_enemy_signals(enemy: Enemy) -> void:
	enemy.animation_player.animation_finished.connect(_on_enemy_animation_finished.bind(enemy))
	enemy.damaged.connect(_on_enemy_damaged.bind(enemy))
	enemy.freed.connect(_on_enemy_freed)

	for weapon: Weapon in player_weapons.values():
		enemy.attack_impact.connect(weapon._on_enemy_attack_impact.bind(enemy))
		enemy.rank_update.connect(weapon._on_enemy_rank_update.bind(enemy))
		enemy.attack_prevented.connect(weapon._on_enemy_attack_prevented.bind(enemy))
		enemy.freed.connect(weapon._on_enemy_freed)
		weapon._on_enemy_spawned(enemy)

#endregion


# === Custom Methods ===========================================================
# General
#-------------------------------------------------------------------------------
#region

func initialize() -> void:
	spawn_enemy(3)

	for card: MiniCard in get_hand_cards():
		connect_mini_card_signals(card)

	update_cards_highlight()
	pause_input = false


func end_round() -> void:
	curr_round += 1

	if curr_round > max_rounds:
		end_battle()
		return

	if is_instance_valid(hands_label):
		hands_label.text = "Hands: %d/%d" % [curr_round, max_rounds]
	spawn_enemy(3)


func end_battle() -> void:
	battle_ending = true
	pause_input = true
	if is_instance_valid(weapon_desc):
		weapon_desc.play(&"RESET")
	if is_instance_valid(weapon_gems):
		weapon_gems.hide()
	if is_instance_valid(joker_reactions):
		joker_reactions.play(&"RESET")
	player.play("base_bow")
	await player.anim_finished
	firework_particle.emitting = true
	await get_tree().create_timer(4.0).timeout
	change_scn.emit(Globals.scenes.CAMP, false, false)


## Loads all player weapons into scene
func load_armory() -> void:
	for i: int in Globals.armory.keys():
		var weapon_name: String = Globals.armory[i]
		var scene: PackedScene = load("res://Entities/Weapons/%d/%s/%s.tscn" % [i, weapon_name, weapon_name])
		var weapon: Weapon = scene.instantiate()
		weapon.name = weapon_name
		weapon.weapon_used.connect(_on_weapon_weapon_used)
		weapon.combat_fin.connect(_on_weapon_combat_fin.bind(weapon))
		weapon.crit.connect(_on_weapon_crit)
		weapon.attack_impact.connect(_on_weapon_attack_impact)
		weapon.hp_update.connect(_on_weapon_hp_update)
		weapon.pause.connect(_on_weapon_pause)
		weapon.resume.connect(_on_weapon_resume)
		player.anim_finished.connect(weapon._on_player_anim_finished)
		player.attack_impact.connect(weapon._on_player_attack_impact)
		player.weap_effect_start.connect(weapon._on_player_weap_effect_start)
		add_child(weapon)

		# After because property gets assigned after added to tree
		if weapon.has_special:
			player.special_impact.connect(weapon._on_player_special_impact)

		player_weapons[i] = weapon


## Synchronously marks active weapon for weapon signals to avoid timing races
func active_weapon(_weapon: Weapon = null) -> void:
	for weapon: Weapon in player_weapons.values():
		weapon.active = false
	if _weapon:
		_weapon.active = true


func connect_battle_ui() -> void:
	if is_instance_valid(weapon_desc):
		weapon_desc.weapon_box_click.connect(_on_weapon_desc_clicked)
		weapon_desc.special_clicked.connect(_on_special_name_clicked)
		weapon_desc.content_shown.connect(_on_weapon_desc_content_shown)
	if is_instance_valid(weapon_gems):
		weapon_gems.gem_added.connect(_on_weapon_gem_added)
		weapon_gems.gem_removed.connect(_on_weapon_gem_removed)
	if is_instance_valid(joker_reactions):
		joker_reactions.card_drawn.connect(_on_joker_card_drawn)


func reset_globals() -> void:
	pause_input = false
	chaining = false
	attacks = Globals.attacks
	actions = Globals.actions


func spawn_enemy(num: int = 1, enemy_data: Dictionary = {}) -> void:
	for i: int in range(num):
		enemies = get_tree().get_nodes_in_group("enemies")
		var enemy: Enemy = Enemy.new_enemy(MiniCard.Suits.HEART, range(1, 6)) # 2 * (2 + randi() % 2)
		var pos_idx: int = clamp(enemies.size(), 0, enemy_positions.size() - 1)
		enemy.position = enemy_positions[pos_idx]
		enemy.z_index = 8 - pos_idx

		if enemy_data:
			for prop: String in enemy_data.keys():
				if prop in ["filename", "parent", "pos_x", "pos_y"]:
					continue
				enemy.set(prop, enemy_data[prop])

		add_child(enemy)
		connect_enemy_signals(enemy)
		await get_tree().create_timer(0.2).timeout

	await align_enemies(false)
	update_crit_indicator()


func align_enemies(tweening: bool = true) -> void:
	await weapon_pause()
	enemies = get_tree().get_nodes_in_group("enemies")
	if enemies.is_empty():
		return

	var target_count: int = min(enemies.size(), enemy_positions.size())
	if tweening:
		var tween: Tween = create_tween().set_parallel(true)
		for i: int in target_count:
			tween.tween_property(enemies[i], "global_position", to_global(enemy_positions[i]), 0.3) \
					.set_trans(Tween.TRANS_SINE) \
					.set_ease(Tween.EASE_OUT)
		await tween.finished
	else:
		for i: int in target_count:
			enemies[i].global_position = to_global(enemy_positions[i])
			enemies[i].z_index = 8 - i


func initiate_combat() -> void:
	enemies = get_tree().get_nodes_in_group("enemies")
	if curr_weapon:
		combat_data = curr_weapon.resolve_combat()
		return
	elif not enemies.is_empty():
		var target: Enemy = enemies[0]
		var was_disabled: bool = target.attack_disabled
		combat_data = target.attack(null, combat_data)
		for weapon: Weapon in player_weapons.values():
			weapon.combat_data = combat_data

		if target.animation_player.current_animation.contains("attack"):
			await target.attack_impact
			player.play("base_defend")
			_on_weapon_hp_update(combat_data["hp_delta"])
			await player.anim_finished
		else:
			if is_instance_valid(target) and target.animation_player.is_playing():
				await target.animation_player.animation_finished
			if was_disabled:
				await weapon_pause()
			_on_weapon_hp_update(combat_data["hp_delta"])
		_on_weapon_combat_fin(null)
	else:
		_on_weapon_combat_fin(null)

#endregion


# Combat UI Updates
#-------------------------------------------------------------------------------
#region

func can_use_special() -> bool:
	return (
			curr_weapon != null
			and is_instance_valid(mini_equipped)
			and curr_weapon.has_special
			and curr_weapon.has_valid_spec_target(get_active_enemies())
			and crits_stored >= curr_weapon.special_cost
	)


func update_crit_indicator() -> void:
	if is_instance_valid(crit_indicator):
		crit_indicator.update_crits(crits_stored)
	if is_instance_valid(weapon_desc):
		if is_instance_valid(curr_weapon) and curr_weapon.has_special:
			weapon_desc.update_crit_cost(curr_weapon.special_cost, crits_stored)
		weapon_desc.set_special_usable(can_use_special())


func update_cards_highlight() -> void:
	if not is_instance_valid(player):
		return
	var hand_cards: Array[MiniCard] = get_hand_cards()
	var can_draw: bool = actions > 0 and hand_cards.size() + int(mini_equipped != null) < Globals.max_draw
	player.set_cards_highlight(hand_cards.is_empty() and mini_equipped == null and can_draw)


func update_armory_capacity() -> void:
	if not is_inside_tree() or not is_instance_valid(armory_capacity_label):
		return
	var equipped_count: int = int(is_instance_valid(mini_equipped) and not mini_equipped.is_queued_for_deletion())
	var current_count: int = get_hand_cards().size() + equipped_count
	armory_capacity_label.text = "%d/%d" % [current_count, Globals.max_draw]


func update_weapon_gems() -> void:
	if not is_instance_valid(weapon_gems):
		return
	var show_gems: bool = (
			curr_weapon != null
			and is_instance_valid(mini_equipped)
			and is_instance_valid(weapon_desc)
			and (weapon_desc.is_content_visible() or is_reopening_weapon_desc)
	)
	if not show_gems:
		weapon_gems.hide()
		return
	var can_modify: bool = actions >= 1 and mini_equipped.durability > 1
	var allow_add: bool = Globals.armory.keys().has(mini_equipped.rank + 1)
	var allow_remove: bool = Globals.armory.keys().has(mini_equipped.rank - 1)
	weapon_gems.update_gems(mini_equipped.rank, can_modify, allow_add, allow_remove)
	weapon_gems.show()


## Waits for any weapons undergoing pause effects, with timeout safety
func weapon_pause(max_wait_time: float = 5.0) -> void:
	var time_elapsed: float = 0.0
	while not pausing_weapons.is_empty():
		await get_tree().process_frame
		time_elapsed += get_process_delta_time()
		if time_elapsed >= max_wait_time:
			push_warning("weapon_pause timed out waiting for weapons: %s" % [pausing_weapons])
			pausing_weapons.clear()
			break


func update_attack_buttons() -> void:
	if not is_instance_valid(attack_button) or not is_instance_valid(chain_button):
		return
	var active_enemies: Array[Enemy] = get_active_enemies()
	var can_attack: bool = (
			curr_weapon != null
			and is_instance_valid(mini_equipped)
			and not chaining
			and not active_enemies.is_empty()
	)
	attack_button.disabled = not can_attack
	chain_button.disabled = not can_attack


func update_turn_clock() -> void:
	if not is_instance_valid(turn_clock):
		return
	# Flip clock if turn order is flipped
	var tween: Tween = create_tween()
	tween.tween_property(turn_clock, "scale", Vector2(1, 1 - 2 * int(turn_order_flipped)), 0.3) \
			.set_trans(Tween.TRANS_SINE) \
			.set_ease(Tween.EASE_OUT)

	# Adjust clock hand
	enemies = get_tree().get_nodes_in_group("enemies")
	if enemies.is_empty():
		turn_clock.show_turn(turn_clock.turn.HALF)
		return

	var target: Enemy = enemies[0]
	if target.rank <= 0 or not mini_equipped or (enemy_just_attacked and mini_equipped.used):
		turn_clock.show_turn(turn_clock.turn.HALF)
		return

	if (
			(target.rank >= mini_equipped.rank and not mini_equipped.used)
			or enemy_just_attacked
			or target.attack_disabled
			or target.slowed
	):
		turn_clock.show_turn(turn_clock.turn.DOWN)
	else:
		turn_clock.show_turn(turn_clock.turn.UP)

#endregion


# Failsafe Logic
#-------------------------------------------------------------------------------
#region

## Returns true if any animations, actions, dialogues, or weapon pauses are currently resolving
func is_resolving() -> bool:
	if battle_ending or curr_round > max_rounds:
		return true

	# Active dialogue balloons in scene
	if is_instance_valid(dialogue_box) and dialogue_box.visible:
		return true
	for child: Node in get_tree().root.get_children():
		if child is Balloon:
			return true

	# Drawing sequence in progress
	if drawing:
		return true

	# Weapon description popup animating (open / close)
	if is_instance_valid(weapon_desc) and weapon_desc.is_animating():
		return true

	# Weapon gems add/remove animation in progress
	if is_instance_valid(weapon_gems) and weapon_gems.is_animating:
		return true

	# Joker reaction animation in progress
	if is_instance_valid(joker_reactions) and joker_reactions.is_animating():
		return true

	# Crit indicator pip animation in progress
	if is_instance_valid(crit_indicator) and crit_indicator.is_animating():
		return true

	# Weapons pausing combat for visual effects
	if not pausing_weapons.is_empty():
		return true

	# Player actively playing an action animation
	if is_instance_valid(player) and is_instance_valid(player.animation_player):
		if player.animation_player.is_playing():
			var p_anim: String = player.animation_player.current_animation
			if not p_anim.is_empty() and not p_anim.contains("idle") and p_anim != "RESET":
				return true

	# Active enemies (including dying ones playing "death") playing an action animation
	for node: Node in get_tree().get_nodes_in_group("enemies"):
		if node is Enemy and not node.is_queued_for_deletion():
			var enemy: Enemy = node as Enemy
			if is_instance_valid(enemy.animation_player) and enemy.animation_player.is_playing():
				var e_anim: String = enemy.animation_player.current_animation
				if not e_anim.is_empty() and not e_anim.contains("idle") and e_anim != "RESET":
					return true

	# Current weapon effects animation
	if is_instance_valid(curr_weapon) and is_instance_valid(curr_weapon.animation_player):
		if curr_weapon.animation_player.is_playing():
			var w_anim: String = curr_weapon.animation_player.current_animation
			if not w_anim.is_empty() and w_anim != "RESET":
				return true

	return false


## Restores player input and resets UI when input has been locked with nothing resolving
func recover_from_input_lock() -> void:
	push_warning("Battle failsafe triggered: input was locked (pause_input=true) for %.1fs with nothing resolving. Restoring input." % FAILSAFE_LOCK_TIMEOUT)
	locked_idle_duration = 0.0

	# Release any locked states
	drawing = false
	chaining = false
	pausing_weapons.clear()
	if dragging or pressed_card:
		dragging = false
		pressed_card = null
		dragged_card = null
	select_cooldown_token += 1
	select_on_cooldown = false

	# Restore input
	pause_input = false

	# Ensure player visual state is idle
	if curr_weapon:
		curr_weapon.equip()
	elif is_instance_valid(player):
		player.play("base_idle")

	# Re-enable UI elements and recalculate button states
	update_attack_buttons()
	update_turn_clock()
	align_mini_cards()
	if is_instance_valid(weapon_desc) and curr_weapon and is_instance_valid(mini_equipped):
		weapon_desc.display_weapon(curr_weapon, mini_equipped, actions, crits_stored)
	update_crit_indicator()
	update_weapon_gems()

#endregion


# Mini Cards Hand Management
#-------------------------------------------------------------------------------
#region

## Spawn card. ONLY USE WHEN LOADING SAVE. NO CHECKS FOR GOING OVER LIMIT
func spawn_card(mini_data: Dictionary) -> void:
	var mini_card: MiniCard = MiniCard.new_random_card(Globals.armory.keys())
	mini_card.position = get_armory_center()
	mini_card_container.add_child(mini_card)

	Globals.assign_vars_from_dict(mini_card, mini_data)
	mini_card.update_visuals()
	connect_mini_card_signals(mini_card)
	update_armory_capacity()


## Draws card through joker animation
func draw_card(amount: int = 1) -> void:
	var available_slots: int = Globals.max_draw - get_hand_cards().size() - int(mini_equipped != null)

	drawing = true
	amount = min(amount, available_slots)

	if amount <= 0:
		push_warning("No space to draw")
		drawing = false
		pause_input = false
		return

	for i: int in range(amount):
		var mini_card: MiniCard = MiniCard.new_random_card(Globals.armory.keys())
		mini_card.position = get_armory_center()
		mini_card.visible = false
		mini_card.input_pickable = false
		mini_card_container.add_child(mini_card)

		if i == 0 and is_instance_valid(joker_reactions):
			joker_reactions.card = mini_card

		connect_mini_card_signals(mini_card)


func align_mini_cards(tweening: bool = true) -> Tween:
	if align_cards_tween and align_cards_tween.is_valid():
		align_cards_tween.kill()
	align_cards_tween = null

	update_armory_capacity()

	var spacing: float = 30.0
	var mini_cards: Array[MiniCard] = get_hand_cards()
	var num_cards: int = mini_cards.size()
	if num_cards == 0:
		return null

	var half: float = (num_cards - 1) / 2.0
	var armory_center: Vector2 = get_armory_center()
	var positions: Array[Vector2] = []

	sort_cards_by_position(mini_cards)

	for i: int in range(num_cards):
		var offset_x: float = (i - half) * spacing
		positions.append(armory_center + Vector2(offset_x, 0))

	var tween: Tween = create_tween().set_parallel(true) if tweening else null
	align_cards_tween = tween
	for i: int in range(num_cards):
		if mini_cards[i] != mini_equipped:
			mini_cards[i].visible = true
			mini_cards[i].input_pickable = true
		mini_cards[i].z_index = 0
		if tweening and tween:
			tween.tween_property(mini_cards[i], "position", positions[i], 0.3) \
					.set_trans(Tween.TRANS_SINE) \
					.set_ease(Tween.EASE_OUT)
		else:
			mini_cards[i].position = positions[i]
	return tween


func start_drag_return_select_cooldown(return_tween: Tween) -> void:
	select_cooldown_token += 1
	var token: int = select_cooldown_token
	select_on_cooldown = true
	if return_tween and return_tween.is_valid():
		await return_tween.finished
	await get_tree().create_timer(SELECT_COOLDOWN_DURATION).timeout
	if token == select_cooldown_token:
		select_on_cooldown = false


func equip_mini_card(mini_card: MiniCard = null, player_update: bool = true, cancel_reopen: bool = true, play_card_equip: bool = true) -> void:
	if cancel_reopen:
		cancel_weapon_desc_reopen()

	if mini_card:
		player.set_cards_highlight(false)
		if curr_weapon:
			curr_weapon.unequip()

		curr_weapon = player_weapons[mini_card.rank]
		curr_weapon.player = player
		curr_weapon.enemies = get_tree().get_nodes_in_group("enemies")
		if (
				is_instance_valid(mini_equipped)
				and mini_equipped != mini_card
				and not mini_equipped.is_queued_for_deletion()
				and mini_equipped.durability > 0
		):
			var mini_cards: Array[MiniCard] = get_hand_cards()
			sort_cards_by_position(mini_cards)
			if not mini_cards.is_empty():
				mini_equipped.position = mini_cards.back().position + Vector2(30, 0)
			else:
				mini_equipped.position = get_armory_center()
			mini_equipped.visible = true
			mini_equipped.input_pickable = true
			mini_equipped.play("spawn")
			mini_equipped.add_to_group("mini_cards")
		mini_equipped = mini_card
		if play_card_equip:
			mini_card.deselect()
			mini_card.input_pickable = false
			mini_card.play("equip")
		mini_equipped.remove_from_group("mini_cards")
	else:
		if curr_weapon:
			curr_weapon.unequip()
		curr_weapon = null

		if (
				is_instance_valid(mini_equipped)
				and not mini_equipped.is_queued_for_deletion()
				and mini_equipped.durability > 0
		):
			mini_equipped.position = get_armory_center() + (Vector2(30, 0) * get_hand_cards().size())
			mini_equipped.visible = true
			mini_equipped.input_pickable = true
			mini_equipped.play("spawn")
			mini_equipped.add_to_group("mini_cards")
		mini_equipped = null

	# DISPLAY: Update child variables
	if is_instance_valid(weapon_desc):
		weapon_desc.displayed_weapon = curr_weapon
		weapon_desc.card = mini_equipped
	if is_instance_valid(joker_reactions):
		joker_reactions.card = mini_equipped

	# PLAYER: Only update when equipping different weapon
	if player_update:
		if curr_weapon:
			curr_weapon.equip()
		else:
			player.play("base_idle")

	# Doesn't update weapon display until after drawing
	if not drawing:
		update_attack_buttons()
		if is_instance_valid(weapon_desc):
			weapon_desc.display_weapon(curr_weapon, mini_equipped, actions, crits_stored)
		update_weapon_gems()
		update_crit_indicator()
		update_turn_clock()

	align_mini_cards()


## Transitions weapon_desc open/close before equipping or unequipping target_card.
func transition_equip_mini_card(target_card: MiniCard = null, keep_gems_visible: bool = false, unlock_input: bool = true) -> void:
	if not is_instance_valid(weapon_desc):
		equip_mini_card(target_card)
		return

	if is_transitioning_weapon_desc:
		return

	weapon_desc_reopen_token += 1
	var token: int = weapon_desc_reopen_token
	is_transitioning_weapon_desc = true
	is_reopening_weapon_desc = keep_gems_visible
	pause_input = true
	if is_instance_valid(weapon_gems):
		weapon_gems.accept_input = false

	# Opening from closed state: wait until weapon_desc finishes opening before equipping
	if not weapon_desc.is_open:
		if weapon_desc.is_animating():
			await weapon_desc.closed
			if token != weapon_desc_reopen_token:
				return

		if not is_instance_valid(target_card):
			finish_weapon_desc_transition(unlock_input)
			return

		var target_weapon: Weapon = player_weapons.get(target_card.rank) as Weapon
		if not is_instance_valid(target_weapon):
			finish_weapon_desc_transition(unlock_input)
			return

		target_card.deselect()
		target_card.input_pickable = false
		target_card.play("equip")
		weapon_desc.display_weapon(target_weapon, target_card, actions, crits_stored)
		update_weapon_gems()
		await weapon_desc.content_shown
		if token != weapon_desc_reopen_token:
			return

		if is_instance_valid(target_card):
			equip_mini_card(target_card, true, false, false)
		else:
			weapon_desc.play(&"RESET")
		finish_weapon_desc_transition(unlock_input)
		return

	# Currently open: wait until weapon_desc finishes closing before unequipping / switching
	var play_card_equip: bool = true
	if is_instance_valid(target_card) and target_card != mini_equipped:
		target_card.deselect()
		target_card.input_pickable = false
		target_card.play("equip")
		play_card_equip = false
	weapon_desc.play(&"close")
	update_weapon_gems()
	await weapon_desc.closed
	if token != weapon_desc_reopen_token:
		return

	if not is_instance_valid(target_card):
		equip_mini_card(null, true, false)
		finish_weapon_desc_transition(unlock_input)
		return

	equip_mini_card(target_card, true, false, play_card_equip)
	if weapon_desc.is_open and not weapon_desc.is_content_visible():
		await weapon_desc.content_shown
		if token != weapon_desc_reopen_token:
			return

	finish_weapon_desc_transition(unlock_input)


## Clears weapon_desc transition state and optionally re-enables player and gem input.
func finish_weapon_desc_transition(unlock_input: bool = true) -> void:
	is_transitioning_weapon_desc = false
	is_reopening_weapon_desc = false
	if is_instance_valid(weapon_gems):
		weapon_gems.accept_input = true
	if unlock_input:
		pause_input = false
	update_weapon_gems()


## Cancels any active weapon_desc equip/unequip/gem transition.
func cancel_weapon_desc_reopen() -> void:
	if not is_transitioning_weapon_desc and not is_reopening_weapon_desc:
		return
	weapon_desc_reopen_token += 1
	is_transitioning_weapon_desc = false
	is_reopening_weapon_desc = false
	if is_instance_valid(weapon_gems):
		weapon_gems.accept_input = true
	pause_input = false


func request_draw() -> void:
	if pause_input:
		return

	if is_instance_valid(weapon_desc):
		weapon_desc.play(&"RESET")
	update_weapon_gems()
	pause_input = true
	if get_hand_cards().size() + int(mini_equipped != null) >= Globals.max_draw:
		pause_input = false
		return
	actions -= 1
	player.set_cards_highlight(false)
	draw_card(Globals.draw_amt)
	if is_instance_valid(joker_reactions):
		player.play(&"base_concentrate")
		joker_reactions.play(&"open_mouth")
	else:
		finish_draw()


func finish_draw() -> void:
	if not drawing:
		return

	drawing = false
	align_mini_cards()
	if mini_equipped:
		curr_weapon.equip()
		update_attack_buttons()
		update_turn_clock()
		if is_instance_valid(weapon_desc):
			weapon_desc.display_weapon(curr_weapon, mini_equipped, actions, crits_stored)
		update_crit_indicator()
		update_weapon_gems()
	else:
		player.play("base_idle")
		if is_instance_valid(attack_button):
			attack_button.disabled = true
		if is_instance_valid(chain_button):
			chain_button.disabled = true
		if is_instance_valid(weapon_desc):
			weapon_desc.display_weapon(null, null, actions)
		update_weapon_gems()
	pause_input = false


#endregion


# === Signals ==================================================================
# UI
#-------------------------------------------------------------------------------
#region

func _on_weapon_desc_clicked() -> void:
	if pause_input or not spam_timer.is_stopped():
		return
	if is_instance_valid(weapon_desc) and weapon_desc.is_animating():
		return
	transition_equip_mini_card(null)


func _on_weapon_desc_content_shown() -> void:
	update_weapon_gems()


func _on_player_clicked() -> void:
	if pause_input or pressed_card or dragging or not spam_timer.is_stopped():
		return
	if is_instance_valid(weapon_desc) and weapon_desc.is_animating():
		return
	if curr_weapon != null:
		transition_equip_mini_card(null)
		return
	if actions <= 0:
		return
	request_draw()


func _on_weapon_gem_added(_new_rank: int) -> void:
	if pause_input or not is_instance_valid(mini_equipped):
		update_weapon_gems()
		return
	var socketed: bool = mini_equipped.socket()
	if not socketed:
		update_weapon_gems()
		return
	actions -= 1
	transition_equip_mini_card(mini_equipped, true)


func _on_weapon_gem_removed(_new_rank: int) -> void:
	if pause_input or not is_instance_valid(mini_equipped):
		update_weapon_gems()
		return
	var cut: bool = mini_equipped.cut()
	if not cut:
		update_weapon_gems()
		return
	actions -= 1
	transition_equip_mini_card(mini_equipped, true)


func _on_attack_button_pressed() -> void:
	if pause_input:
		return
	if is_instance_valid(attack_button):
		attack_button.disabled = true
	if is_instance_valid(chain_button):
		chain_button.disabled = true
	if not curr_weapon or not is_instance_valid(mini_equipped) or get_active_enemies().is_empty():
		return
	pause_input = true
	initiate_combat()


func _on_chain_button_pressed() -> void:
	if pause_input:
		return
	if is_instance_valid(attack_button):
		attack_button.disabled = true
	if is_instance_valid(chain_button):
		chain_button.disabled = true
	if not curr_weapon or not is_instance_valid(mini_equipped) or get_active_enemies().is_empty():
		return
	pause_input = true
	chaining = true
	initiate_combat()


func _on_special_name_clicked() -> void:
	if pause_input or not spam_timer.is_stopped() or not can_use_special():
		return
	if is_instance_valid(weapon_desc) and weapon_desc.is_animating():
		return
	pause_input = true
	if is_instance_valid(weapon_desc):
		weapon_desc.play_special_activate()
	crits_stored = clamp(crits_stored - curr_weapon.special_cost, 0, Globals.max_crits)
	update_crit_indicator()

	enemies = get_tree().get_nodes_in_group("enemies")
	curr_weapon.special_attack()

	# Visuals
	await player.special_impact
	if is_instance_valid(joker_reactions):
		joker_reactions.play(&"crit_expend")


func _on_joker_card_drawn() -> void:
	finish_draw()

#endregion


# Mini Cards Interaction
#-------------------------------------------------------------------------------
#region

func _on_mini_card_input_event(_viewport: Node, event: InputEvent, _shape_idx: int, mini_card: MiniCard) -> void:
	if not spam_timer.is_stopped() or pause_input or mini_card.used:
		return
	if is_instance_valid(weapon_desc) and weapon_desc.is_animating():
		return

	if pressed_card or dragged_card:
		return

	if event is InputEventMouseButton \
			and event.button_index == MOUSE_BUTTON_LEFT \
			and event.pressed:
		click_pos = get_viewport().get_mouse_position()
		drag_offset = mini_card.position - mini_card_container.get_local_mouse_position()
		pressed_card = mini_card
		dragging = false
		dragged_card = null


func _on_mini_card_mouse_entered(mini_card: MiniCard) -> void:
	if dragging or select_on_cooldown or mini_card.used:
		return

	for card: MiniCard in get_hand_cards():
		card.deselect()
	mini_card.select()


func _on_mini_card_mouse_exited(mini_card: MiniCard) -> void:
	mini_card.deselect()


func _on_mini_card_damaged(mini_card: MiniCard) -> void:
	if mini_equipped:
		if mini_card != mini_equipped:
			return
		if is_instance_valid(weapon_desc):
			weapon_desc.display_weapon(curr_weapon, mini_equipped, actions, crits_stored)
		update_weapon_gems()


func _on_mini_card_free(_mini_card: MiniCard) -> void:
	_mini_card.remove_from_group("mini_cards")
	if _mini_card == mini_equipped and not chaining:
		await player.anim_finished
		equip_mini_card(null)


func _on_mini_card_tree_exited() -> void:
	update_armory_capacity()


func _on_mini_card_container_resized() -> void:
	if not dragging and not drawing and not chaining:
		align_mini_cards(false)


func _on_input_failsafe_timer_timeout() -> void:
	if not pause_input:
		locked_idle_duration = 0.0
		return

	if is_resolving():
		locked_idle_duration = 0.0
		return

	locked_idle_duration += input_failsafe_timer.wait_time
	if locked_idle_duration >= FAILSAFE_LOCK_TIMEOUT:
		recover_from_input_lock()

#endregion


# Weapons
#-------------------------------------------------------------------------------
#region

## Only called when player card < enemy card. After weapon is used and must be unequipped.
## Do not call if enemy died from attack.
func _on_weapon_weapon_used(_weapon: Weapon) -> void:
	if not _weapon.active:
		return
	await weapon_pause()

	var mini_cards: Array[MiniCard] = get_hand_cards()
	var active_enemies: Array[Enemy] = get_active_enemies()

	# If all weapons have been used
	if mini_cards.all(func(n: MiniCard) -> bool: return n.used) or mini_cards.is_empty():
		attacks = 0
		if Weapon.TURN_ATTACK_DELAY > 0.0:
			await get_tree().create_timer(Weapon.TURN_ATTACK_DELAY).timeout
		initiate_combat() # Resolves combat with defend
		return

	# Chaining
	if chaining and not active_enemies.is_empty():
		sort_cards_by_position(mini_cards)

		var sorted_unused: Array = mini_cards.filter(func(e: MiniCard) -> bool: return not e.used)
		sorted_unused.erase(mini_equipped)
		if not sorted_unused.is_empty():
			var next_mini: MiniCard = sorted_unused[0]
			if is_instance_valid(weapon_desc) and weapon_desc.is_breaking():
				await weapon_desc.closed
			equip_mini_card(next_mini)
			await get_tree().create_timer(0.3).timeout # Allow turnclock to adjust
			initiate_combat()
		else:
			await weapon_pause()
			chaining = false
			pause_input = false
			equip_mini_card(null)
	else:
		await weapon_pause()
		chaining = false
		pause_input = false
		equip_mini_card(null)


## After weapon is used and combat cycle restarts
func _on_weapon_combat_fin(_weapon: Weapon, block_unequip: bool = false) -> void:
	pause_input = true

	for weapon: Weapon in player_weapons.values():
		weapon.post_combat()
		await weapon_pause()

	reset_globals()
	pause_input = false

	var mini_cards: Array[MiniCard] = get_hand_cards()
	var space_in_armory: bool = Globals.max_draw > mini_cards.size() + int(mini_equipped != null)

	# Reset Used MiniCards
	for mini_card: MiniCard in mini_cards:
		mini_card.used = false

	if mini_equipped:
		mini_equipped.used = false

	# Unequip if space in armory
	if space_in_armory and not block_unequip:
		equip_mini_card(null)
		player.set_cards_highlight(true)

	# Stops player from equipping when round is over
	if curr_weapon:
		curr_weapon.equip()

	align_mini_cards()
	update_attack_buttons()
	update_crit_indicator()
	update_weapon_gems()


func _on_weapon_crit() -> void:
	if is_instance_valid(joker_reactions):
		joker_reactions.play(&"crit")
	crits_stored = clamp(crits_stored + 1, 0, Globals.max_crits)
	update_crit_indicator()


func _on_weapon_attack_impact() -> void:
	if is_instance_valid(weapon_desc):
		weapon_desc.display_weapon(curr_weapon, mini_equipped, actions, crits_stored)
	update_weapon_gems()


func _on_weapon_hp_update(_hp_delta: int = combat_data["hp_delta"]) -> void:
	hp = clamp(hp + _hp_delta, 0, Globals.max_hp)
	if is_instance_valid(health_bar):
		health_bar.display_hp(hp, Globals.max_hp)


func _on_weapon_pause(_weapon: Weapon) -> void:
	pausing_weapons.append(_weapon)


func _on_weapon_resume(_weapon: Weapon) -> void:
	pausing_weapons.erase(_weapon)

#endregion


# Enemy Signals
#-------------------------------------------------------------------------------
#region

func _on_enemy_damaged(_amt: int, _enemy: Enemy) -> void:
	if curr_weapon:
		camera.shake(curr_weapon.rank / 2.0)


func _on_enemy_animation_finished(anim: String, enemy: Enemy) -> void:
	enemies = get_tree().get_nodes_in_group("enemies")
	if enemies.is_empty() or enemy != enemies[0]:
		return
	if anim.contains("attack"):
		enemy_just_attacked = true
		update_turn_clock()
		enemy_just_attacked = false


func _on_enemy_freed(_enemy: Enemy) -> void:
	# Loot
	var loot_dict: Dictionary = _enemy.generate_loot()
	for item: String in loot_dict.keys():
		if item == "tatter":
			tatters_particle.position = _enemy.position
			tatters_particle.z_index = _enemy.z_index + 1
			tatters_particle.amount = loot_dict["tatter"]
			tatters_particle.emitting = true
		Globals.add_item(item, loot_dict[item])

	enemies.erase(_enemy)
	await _enemy.tree_exited
	var player_animation: String = player.animation_player.current_animation
	if player_animation.contains("attack") or player_animation.contains("special"):
		await player.anim_finished
	enemies = get_tree().get_nodes_in_group("enemies")
	if enemies.is_empty():
		end_round()
	else:
		align_enemies()
	update_turn_clock()
	update_crit_indicator()

#endregion
