class_name WeaponDesc
extends Control

signal weapon_display_update ## Emitted after the weapon description display finishes updating.
signal weapon_box_click ## Emitted when the weapon description popup is left-clicked while open.

var displayed_weapon: Weapon = null
var card: MiniCard = null
var is_open: bool = false
var is_pressed: bool = false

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
@onready var special_name: Label = $MarginContainer/VBoxContainer/MarginContainer2/HBoxContainer/SpecialName
@onready var top_left_rank: Label = $MarginContainer/MarginContainer2/TopLeftRank
@onready var bottom_right_rank: Label = $MarginContainer/MarginContainer/BottomRightRank
@onready var crit_cost_pips: Array[Control] = [crit_cost_1, crit_cost_2, crit_cost_3]
@onready var crit_cost_sprites: Array[AnimatedSprite2D] = [crit_cost_1_sprite, crit_cost_2_sprite, crit_cost_3_sprite]


# === Built In =================================================================

func _ready() -> void:
	animated_sprite.animation_finished.connect(_on_animated_sprite_animation_finished)
	clear_display()
	play(&"RESET")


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
		load_weapon_data(weapon.weap_data, stored_crits)
		update_durability(mini_card.durability)
		if not is_open:
			play(&"open")
		else:
			content_container.show()
	else:
		clear_display()
		if is_open or visible:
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
	else:
		special_name.text = ""
		crit_cost_container.hide()
		special_container.hide()
		update_crit_cost(0)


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


## Shows durability tick controls based on the equipped card's durability.
func update_durability(amount: int) -> void:
	durability_indicator.update_durability(amount)


## Shows crit_cost_1..3 based on the weapon's special cost (clamped to 0..3).
## Plays &"full" for pips covered by stored crits and &"empty" for remaining pips.
func update_crit_cost(cost: int, stored_crits: int = 0) -> void:
	var clamped_cost: int = clampi(cost, 0, crit_cost_pips.size())
	for i: int in range(crit_cost_pips.size()):
		crit_cost_pips[i].visible = i < clamped_cost
		if i < clamped_cost:
			crit_cost_sprites[i].play(&"full" if i < stored_crits else &"empty")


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
			content_container.hide()
			animated_sprite.play(&"close")
			animated_sprite.set_frame_and_progress(0, 0.0)
		&"idle":
			is_open = true
			show()
			content_container.show()
			animated_sprite.play(&"idle")
		_:
			is_open = false
			is_pressed = false
			content_container.hide()
			animated_sprite.stop()
			hide()


## Returns true if the popup is currently playing its open or close animation.
func is_animating() -> bool:
	return animated_sprite.is_playing() and (animated_sprite.animation == &"open" or animated_sprite.animation == &"close")


# === Signal Callbacks =========================================================

func _on_animated_sprite_animation_finished() -> void:
	if animated_sprite.animation == &"open" and is_open:
		content_container.show()
		animated_sprite.play(&"idle")
	elif animated_sprite.animation == &"close" and not is_open:
		hide()
