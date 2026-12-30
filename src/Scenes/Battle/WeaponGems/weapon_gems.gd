class_name WeaponGems
extends HBoxContainer

signal gem_added(new_rank: int) ## Emitted after the add animation completes.
signal gem_removed(new_rank: int) ## Emitted after the remove animation completes.

const MIN_RANK: int = 1
const MAX_GEMS: int = 10
const HIGHLIGHT_INITIAL_DELAY: float = 0.5 ## Seconds after showing gems before the first highlight cycle.

@export_range(1, 10) var initial_rank: int = 5
@export var standalone_has_action: bool = true

var current_rank: int = 0
var has_action: bool = true
var can_add: bool = true
var can_remove: bool = true
var is_animating: bool = false
var accept_input: bool = true
var anim_token: int = 0
var hovered_index: int = -1
var pressed_index: int = -1
var highlight_remove_index: int = -1
var highlight_add_index: int = -1
var highlight_interval: float = 2.0
var is_initial_highlight_delay: bool = false

var slots: Array[Control] = []
var sprites: Array[AnimatedSprite2D] = []
var highlights: Array[AnimatedSprite2D] = []
var anim_players: Array[AnimationPlayer] = []

@onready var highlight_timer: Timer = $HighlightTimer
@onready var highlight_stagger_timer: Timer = $HighlightStaggerTimer


# === Built In =================================================================

func _ready() -> void:
	collect_slots()
	highlight_interval = highlight_timer.wait_time
	highlight_timer.timeout.connect(_on_highlight_timer_timeout)
	highlight_stagger_timer.timeout.connect(_on_highlight_stagger_timer_timeout)
	visibility_changed.connect(_on_visibility_changed)
	current_rank = clampi(initial_rank, MIN_RANK, MAX_GEMS)
	has_action = standalone_has_action
	can_add = current_rank < MAX_GEMS
	can_remove = current_rank > MIN_RANK
	refresh_display()


# === Custom Methods ===========================================================

## Gathers all gem slot Controls, AnimatedSprite2Ds, Highlights, and AnimationPlayers in order.
func collect_slots() -> void:
	slots.clear()
	sprites.clear()
	highlights.clear()
	anim_players.clear()

	for child: Node in get_children():
		if child is Control:
			var slot: Control = child as Control
			var sprite: AnimatedSprite2D = slot.get_node_or_null("AnimatedSprite2D") as AnimatedSprite2D
			var anim_player: AnimationPlayer = slot.get_node_or_null("AnimationPlayer") as AnimationPlayer
			if not is_instance_valid(sprite) or not is_instance_valid(anim_player):
				continue

			var highlight: AnimatedSprite2D = sprite.get_node_or_null("Highlight") as AnimatedSprite2D
			if not is_instance_valid(highlight):
				continue

			var idx: int = slots.size()
			slots.append(slot)
			sprites.append(sprite)
			highlights.append(highlight)
			anim_players.append(anim_player)

			highlight.stop()
			highlight.hide()
			highlight.animation_finished.connect(_on_highlight_animation_finished.bind(highlight))
			slot.mouse_entered.connect(_on_slot_mouse_entered.bind(idx))
			slot.mouse_exited.connect(_on_slot_mouse_exited.bind(idx))
			slot.gui_input.connect(_on_slot_gui_input.bind(idx))


## Updates gem rank and whether add/remove actions are currently available.
func update_gems(rank: int, action_available: bool, allow_add: bool = true, allow_remove: bool = true) -> void:
	anim_token += 1
	current_rank = clampi(rank, 0, MAX_GEMS)
	has_action = action_available
	can_add = allow_add and current_rank < MAX_GEMS
	can_remove = allow_remove and current_rank > MIN_RANK
	is_animating = false
	refresh_display()


## Updates whether the player currently has an action available to add or remove a gem.
func set_action_available(action_available: bool, allow_add: bool = true, allow_remove: bool = true) -> void:
	has_action = action_available
	can_add = allow_add and current_rank < MAX_GEMS
	can_remove = allow_remove and current_rank > MIN_RANK
	if not is_animating:
		refresh_display()


## Returns true if slot index is the currently interactive add slot.
func is_add_slot(index: int) -> bool:
	return has_action and can_add and current_rank < MAX_GEMS and index == current_rank


## Returns true if slot index is the currently interactive remove slot (last filled gem).
func is_remove_slot(index: int) -> bool:
	return has_action and can_remove and current_rank > MIN_RANK and index == current_rank - 1


## Updates visibility and idle/hover animations for every gem slot.
func refresh_display() -> void:
	var show_add_slot: bool = has_action and can_add and current_rank < MAX_GEMS

	for i: int in range(slots.size()):
		var slot: Control = slots[i]
		var sprite: AnimatedSprite2D = sprites[i]

		if i < current_rank:
			slot.show()
			if i == hovered_index and is_remove_slot(i):
				play_sprite(sprite, &"remove_hover")
			else:
				play_sprite(sprite, &"default")
		elif i == current_rank and show_add_slot:
			slot.show()
			if i == hovered_index:
				play_sprite(sprite, &"add_hover")
			else:
				play_sprite(sprite, &"add_idle")
		else:
			slot.hide()
			sprite.stop()

	update_highlights()


## Synchronizes highlight target slots and timers with current add/remove availability.
func update_highlights() -> void:
	if is_animating or not is_visible_in_tree():
		stop_highlights()
		return

	var target_remove_index: int = current_rank - 1 if is_remove_slot(current_rank - 1) else -1
	var target_add_index: int = current_rank if is_add_slot(current_rank) else -1
	if target_remove_index < 0 and target_add_index < 0:
		stop_highlights()
		return

	if (
			target_remove_index == highlight_remove_index
			and target_add_index == highlight_add_index
			and not highlight_timer.is_stopped()
	):
		return

	stop_highlights()
	highlight_remove_index = target_remove_index
	highlight_add_index = target_add_index
	is_initial_highlight_delay = true
	highlight_timer.start(HIGHLIGHT_INITIAL_DELAY)


## Plays the remove highlight immediately and staggers the add highlight if both are active.
func trigger_highlight_cycle() -> void:
	if is_animating or not is_visible_in_tree():
		stop_highlights()
		return

	if highlight_remove_index >= 0:
		play_highlight(highlight_remove_index)
		if highlight_add_index >= 0:
			highlight_stagger_timer.start()
	elif highlight_add_index >= 0:
		play_highlight(highlight_add_index)


## Stops highlight timers and hides every slot's highlight sprite.
func stop_highlights() -> void:
	highlight_timer.stop()
	highlight_timer.wait_time = highlight_interval
	highlight_stagger_timer.stop()
	is_initial_highlight_delay = false
	highlight_remove_index = -1
	highlight_add_index = -1
	for highlight: AnimatedSprite2D in highlights:
		highlight.stop()
		highlight.hide()


## Plays the highlight glint animation from frame 0 on the given slot index.
func play_highlight(index: int) -> void:
	if index < 0 or index >= highlights.size():
		return
	var highlight: AnimatedSprite2D = highlights[index]
	highlight.show()
	highlight.play(&"default")
	highlight.set_frame_and_progress(0, 0.0)


## Plays an AnimatedSprite2D animation cleanly from frame 0.
func play_sprite(sprite: AnimatedSprite2D, anim_name: StringName) -> void:
	sprite.play(anim_name)
	sprite.set_frame_and_progress(0, 0.0)


## Plays the shake animation on the given gem slot.
func play_shake(index: int) -> void:
	if index < 0 or index >= anim_players.size():
		return
	var anim_player: AnimationPlayer = anim_players[index]
	anim_player.stop()
	anim_player.play(&"shake")


## Plays the add animation on the next gem slot and increments current_rank.
func perform_add() -> void:
	if is_animating or current_rank >= MAX_GEMS:
		return

	var target_index: int = current_rank
	var sprite: AnimatedSprite2D = sprites[target_index]
	anim_token += 1
	var token: int = anim_token
	is_animating = true
	pressed_index = -1
	stop_highlights()
	play_sprite(sprite, &"add")
	await sprite.animation_finished
	if token != anim_token:
		return

	current_rank += 1
	can_add = current_rank < MAX_GEMS
	can_remove = current_rank > MIN_RANK
	is_animating = false
	refresh_display()
	gem_added.emit(current_rank)


## Plays the remove animation on the last filled gem slot and decrements current_rank.
func perform_remove() -> void:
	if is_animating or current_rank <= MIN_RANK:
		return

	var target_index: int = current_rank - 1
	var sprite: AnimatedSprite2D = sprites[target_index]
	anim_token += 1
	var token: int = anim_token
	is_animating = true
	pressed_index = -1
	stop_highlights()
	play_sprite(sprite, &"remove")
	await sprite.animation_finished
	if token != anim_token:
		return

	current_rank -= 1
	can_add = current_rank < MAX_GEMS
	can_remove = current_rank > MIN_RANK
	is_animating = false
	refresh_display()
	gem_removed.emit(current_rank)


# === Signal Callbacks =========================================================

func _on_highlight_timer_timeout() -> void:
	if is_initial_highlight_delay:
		is_initial_highlight_delay = false
		highlight_timer.start(highlight_interval)
	trigger_highlight_cycle()


func _on_highlight_stagger_timer_timeout() -> void:
	if is_animating or not is_visible_in_tree():
		stop_highlights()
		return

	if highlight_add_index >= 0:
		play_highlight(highlight_add_index)


func _on_highlight_animation_finished(highlight: AnimatedSprite2D) -> void:
	highlight.hide()


func _on_visibility_changed() -> void:
	if is_visible_in_tree():
		update_highlights()
	else:
		stop_highlights()


func _on_slot_mouse_entered(index: int) -> void:
	hovered_index = index
	if is_animating or not accept_input:
		return

	if is_add_slot(index):
		play_sprite(sprites[index], &"add_hover")
	elif is_remove_slot(index):
		play_sprite(sprites[index], &"remove_hover")


func _on_slot_mouse_exited(index: int) -> void:
	if hovered_index == index:
		hovered_index = -1
	if is_animating or not accept_input:
		return

	if index == current_rank and has_action and can_add and current_rank < MAX_GEMS:
		play_sprite(sprites[index], &"add_idle")
	elif index < current_rank:
		play_sprite(sprites[index], &"default")


func _on_slot_gui_input(event: InputEvent, index: int) -> void:
	if not (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT):
		return

	if event.pressed:
		pressed_index = index
		return

	if pressed_index != index:
		return

	pressed_index = -1
	if not Rect2(Vector2.ZERO, slots[index].size).has_point(event.position):
		return

	if is_animating or not accept_input:
		return

	if not has_action:
		play_shake(index)
		return

	if is_add_slot(index):
		perform_add()
	elif is_remove_slot(index):
		perform_remove()
	else:
		play_shake(index)
