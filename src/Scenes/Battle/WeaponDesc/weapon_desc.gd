class_name WeaponDesc
extends Control

signal weapon_display_update ## Emitted after the weapon description display finishes updating.
signal weapon_box_click ## Emitted when the weapon description popup is left-clicked while open.
signal special_clicked ## Emitted when SpecialName is left-clicked while the special can be used.
signal content_shown ## Emitted when the popup content becomes visible after opening.
signal closed ## Emitted when the popup finishes its close or break animation.

var displayed_weapon: Weapon = null
var card: MiniCard = null
var is_open: bool = false
var is_pressed: bool = false
var is_special_pressed: bool = false
var can_use_special: bool = false

@onready var animated_sprite: AnimatedSprite2D = $AnimatedSprite2D
@onready var content_container: MarginContainer = $MarginContainer
@onready var weapon_type: Label = $MarginContainer/VBoxContainer/HBoxContainer/VBoxContainer/WeaponType
@onready var durability_indicator: DurabilityIndicator = $MarginContainer/VBoxContainer/HBoxContainer/MarginContainer3/HBoxContainer/PanelContainer/MarginContainer/DurabilityIndicator
@onready var display_name: Label = $MarginContainer/VBoxContainer/DisplayName
@onready var crit_cost_container: HBoxContainer = $MarginContainer/VBoxContainer/MarginContainer/VBoxContainer/CritCost
@onready var crit_cost_1: Control = $MarginContainer/VBoxContainer/MarginContainer/VBoxContainer/CritCost/VBoxContainer/HBoxContainer/CritCost1
@onready var crit_cost_2: Control = $MarginContainer/VBoxContainer/MarginContainer/VBoxContainer/CritCost/VBoxContainer/HBoxContainer/CritCost2
@onready var crit_cost_3: Control = $MarginContainer/VBoxContainer/MarginContainer/VBoxContainer/CritCost/VBoxContainer/CritCost3
@onready var crit_cost_1_sprite: AnimatedSprite2D = $MarginContainer/VBoxContainer/MarginContainer/VBoxContainer/CritCost/VBoxContainer/HBoxContainer/CritCost1/AnimatedSprite2D
@onready var crit_cost_2_sprite: AnimatedSprite2D = $MarginContainer/VBoxContainer/MarginContainer/VBoxContainer/CritCost/VBoxContainer/HBoxContainer/CritCost2/AnimatedSprite2D
@onready var crit_cost_3_sprite: AnimatedSprite2D = $MarginContainer/VBoxContainer/MarginContainer/VBoxContainer/CritCost/VBoxContainer/CritCost3/AnimatedSprite2D
@onready var special_container: MarginContainer = $MarginContainer/VBoxContainer/MarginContainer2
@onready var special_bg: AnimatedSprite2D = $MarginContainer/VBoxContainer/MarginContainer2/SpecialNameBG
@onready var special_name: Label = $MarginContainer/VBoxContainer/MarginContainer2/SpecialName
@onready var top_left_rank: Label = $MarginContainer3/TopLeftRank
@onready var bottom_right_rank: Label = $MarginContainer2/BottomRightRank
@onready var crit_cost_pips: Array[Control] = [crit_cost_1, crit_cost_2, crit_cost_3]
@onready var crit_cost_sprites: Array[AnimatedSprite2D] = [crit_cost_1_sprite, crit_cost_2_sprite, crit_cost_3_sprite]


# === Built In =================================================================

func _ready() -> void:
	animated_sprite.animation_finished.connect(_on_animated_sprite_animation_finished)
	special_bg.animation_finished.connect(_on_special_bg_animation_finished)
	special_name.item_rect_changed.connect(_on_special_name_item_rect_changed)
	special_name.gui_input.connect(_on_special_name_gui_input)
	clear_display()
	play(&"RESET")
	update_special_bg.call_deferred()


func _gui_input(event: InputEvent) -> void:
	if not displayed_weapon or not is_open or is_animating():
		is_pressed = false
		return

	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			is_pressed = true
		elif is_pressed:
			is_pressed = false
			if Rect2(Vector2.ZERO, size).has_point(event.position):
				weapon_box_click.emit()


# === Custom Methods ===========================================================

## Updates the weapon description display from the equipped Weapon and MiniCard.
func display_weapon(weapon: Weapon = displayed_weapon, mini_card: MiniCard = card, _actions: int = 0, stored_crits: int = 0) -> void:
	displayed_weapon = weapon
	card = mini_card

	if weapon and mini_card:
		weapon.mini_equipped = mini_card
		if mini_card.durability <= 0:
			clear_display()
			if is_open and not is_breaking():
				play(&"break")
		else:
			load_weapon_data(weapon.weap_data, stored_crits)
			update_durability(mini_card.durability)
			if not is_open:
				play(&"open")
			elif not is_animating():
				content_container.show()
	else:
		clear_display()
		if (is_open or visible) and not is_breaking():
			play(&"close")

	weapon_display_update.emit()


## Populates all display fields and crit cost pips from a WeaponData resource.
func load_weapon_data(data: WeaponData, stored_crits: int = 0) -> void:
	if not data:
		clear_display()
		return

	var rank_text: String = ""
	if data.rank >= 0 and data.rank < Globals.ranks.size():
		rank_text = str(Globals.ranks[data.rank])
	top_left_rank.text = rank_text
	bottom_right_rank.text = rank_text

	if data.rank >= 0 and data.rank < Globals.rank_weapon_types.size():
		weapon_type.text = str(Globals.rank_weapon_types[data.rank]).to_upper()
	else:
		weapon_type.text = ""

	display_name.text = data.display_name

	if data.has_special:
		special_name.text = "" if data.special_name == "null" else data.special_name
		crit_cost_container.show()
		special_container.show()
		update_crit_cost(data.special_cost, stored_crits)
		set_special_usable(can_use_special)
		update_special_bg.call_deferred()
	else:
		special_name.text = ""
		crit_cost_container.hide()
		special_container.hide()
		update_crit_cost(0)
		set_special_usable(false)


## Clears all weapon text and hides special cost indicators.
func clear_display() -> void:
	weapon_type.text = ""
	display_name.text = ""
	special_name.text = ""
	top_left_rank.text = ""
	bottom_right_rank.text = ""
	crit_cost_container.hide()
	special_container.hide()
	update_crit_cost(0)
	update_durability(0)
	set_special_usable(false)


## Shows durability tick controls based on the equipped card's durability.
func update_durability(amount: int) -> void:
	durability_indicator.update_durability(amount)


## Centers and stretches special_bg behind SpecialName to fill its custom_maximum_size.
func update_special_bg() -> void:
	if not is_instance_valid(special_bg) or not special_bg.sprite_frames:
		return
	var anim: StringName = special_bg.animation
	if not special_bg.sprite_frames.has_animation(anim) or special_bg.sprite_frames.get_frame_count(anim) == 0:
		return
	var frame_texture: Texture2D = special_bg.sprite_frames.get_frame_texture(anim, special_bg.frame)
	if not frame_texture:
		return
	var texture_size: Vector2 = frame_texture.get_size()
	if texture_size.x <= 0.0 or texture_size.y <= 0.0:
		return
	var max_size: Vector2 = special_name.custom_maximum_size
	var target_size: Vector2 = Vector2(
			max_size.x if max_size.x > 0.0 else special_name.size.x,
			max_size.y if max_size.y > 0.0 else special_name.size.y
	)
	special_bg.centered = true
	special_bg.scale = target_size / texture_size
	special_bg.position = special_name.position + special_name.size * 0.5


## Shows crit_cost_1..3 based on the weapon's special cost (clamped to 0..3).
## Plays &"full" for pips covered by stored crits and &"empty" for remaining pips.
func update_crit_cost(cost: int, stored_crits: int = 0) -> void:
	var clamped_cost: int = clampi(cost, 0, crit_cost_pips.size())
	for i: int in range(crit_cost_pips.size()):
		crit_cost_pips[i].visible = i < clamped_cost
		if i < clamped_cost:
			crit_cost_sprites[i].play(&"full" if i < stored_crits else &"empty")


## Enables or disables clicking SpecialName and switches SpecialNameBG between &"pulse" and &"default".
func set_special_usable(usable: bool) -> void:
	can_use_special = usable and displayed_weapon != null and displayed_weapon.has_special
	if not can_use_special:
		is_special_pressed = false
	special_name.mouse_filter = Control.MOUSE_FILTER_STOP if can_use_special else Control.MOUSE_FILTER_IGNORE
	if is_instance_valid(special_bg) and special_bg.sprite_frames:
		if special_bg.animation == &"activate" and special_bg.is_playing():
			return
		var target_anim: StringName = &"pulse" if can_use_special else &"default"
		if special_bg.sprite_frames.has_animation(target_anim) and (special_bg.animation != target_anim or not special_bg.is_playing()):
			special_bg.play(target_anim)


## Plays the &"activate" animation on SpecialNameBG when the special attack is triggered.
func play_special_activate() -> void:
	if not is_instance_valid(special_bg) or not special_bg.sprite_frames:
		return
	if not special_bg.sprite_frames.has_animation(&"activate"):
		return
	special_bg.play(&"activate")
	special_bg.set_frame_and_progress(0, 0.0)


## Plays open, close, idle, or RESET animations on the popup frame.
func play(anim: StringName = &"RESET") -> void:
	match anim:
		&"open":
			is_open = true
			show()
			content_container.hide()
			animated_sprite.play(&"open")
			animated_sprite.set_frame_and_progress(0, 0.0)
		&"close":
			is_open = false
			is_pressed = false
			is_special_pressed = false
			content_container.hide()
			animated_sprite.play(&"close")
			animated_sprite.set_frame_and_progress(0, 0.0)
		&"break":
			is_open = false
			is_pressed = false
			is_special_pressed = false
			content_container.hide()
			animated_sprite.play(&"break")
			animated_sprite.set_frame_and_progress(0, 0.0)
		&"idle":
			is_open = true
			show()
			content_container.show()
			animated_sprite.play(&"idle")
		_:
			is_open = false
			is_pressed = false
			is_special_pressed = false
			content_container.hide()
			animated_sprite.stop()
			if is_instance_valid(special_bg) and special_bg.sprite_frames and special_bg.sprite_frames.has_animation(&"default"):
				special_bg.play(&"default")
			hide()


## Returns true if the popup is currently playing its open, close, or break animation.
func is_animating() -> bool:
	return (
			animated_sprite.is_playing()
			and (
					animated_sprite.animation == &"open"
					or animated_sprite.animation == &"close"
					or animated_sprite.animation == &"break"
			)
	)


## Returns true if the popup is currently playing its break animation.
func is_breaking() -> bool:
	return animated_sprite.is_playing() and animated_sprite.animation == &"break"


## Returns true if the popup is open and its content container is currently visible.
func is_content_visible() -> bool:
	return is_open and content_container.visible


# === Signal Callbacks =========================================================

func _on_animated_sprite_animation_finished() -> void:
	if animated_sprite.animation == &"open" and is_open:
		content_container.show()
		animated_sprite.play(&"idle")
		content_shown.emit()
		update_special_bg.call_deferred()
	elif (animated_sprite.animation == &"close" or animated_sprite.animation == &"break") and not is_open:
		hide()
		closed.emit()


func _on_special_name_item_rect_changed() -> void:
	update_special_bg()


func _on_special_bg_animation_finished() -> void:
	if special_bg.animation == &"activate":
		special_bg.play(&"pulse" if can_use_special else &"default")


func _on_special_name_gui_input(event: InputEvent) -> void:
	if not can_use_special or not displayed_weapon or not is_open or is_animating():
		is_special_pressed = false
		return

	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			is_special_pressed = true
		elif is_special_pressed:
			is_special_pressed = false
			if Rect2(Vector2.ZERO, special_name.size).has_point(event.position):
				special_clicked.emit()
