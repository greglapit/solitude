@tool
class_name HealthBarNew
extends PanelContainer

# Intended only to display visual health values, not keep track of health.

const BAR_HEIGHT: float = 15.0
const BAR_PADDING_X: float = 2.0
const BAR_MIN_WIDTH: float = 4.0
const SHIELD_BASE_WIDTH: float = 147.0
const WIGGLE_AMT: float = 1.0

@export var bar_width: float = 147.0:
	set(value):
		bar_width = maxf(value, BAR_MIN_WIDTH + BAR_PADDING_X * 2.0)
		if is_node_ready():
			apply_bar_width()

var bar_value: float = 100.0
var last_hp: int = -1

@onready var animation_player: AnimationPlayer = $AnimationPlayer
@onready var color_flash_animation_player: AnimationPlayer = $ColorFlashAnimationPlayer
@onready var nums: Label = $HBoxContainer/Label
@onready var bar_bg: NinePatchRect = $HBoxContainer/MarginContainer/BarBackground
@onready var bar_fill: NinePatchRect = $HBoxContainer/MarginContainer/BarBackground/BarFill
@onready var shield: AnimatedSprite2D = $HBoxContainer/MarginContainer/Shield


# === Built In =================================================================

func _ready() -> void:
	apply_bar_width()
	if Engine.is_editor_hint():
		set_bar_value(100.0)
		return
	display_hp(Globals.hp)


# === Custom Methods ===========================================================

## Returns the maximum pixel width for the inner fill bar.
func get_bar_max_width() -> float:
	return maxf(bar_width - BAR_PADDING_X * 2.0, BAR_MIN_WIDTH)


## Applies bar_width to the background, fill, and shield overlay.
func apply_bar_width() -> void:
	if is_instance_valid(bar_bg):
		bar_bg.custom_minimum_size = Vector2(bar_width, BAR_HEIGHT)
		bar_bg.size = Vector2(bar_width, BAR_HEIGHT)

	if is_instance_valid(shield):
		shield.scale.x = bar_width / SHIELD_BASE_WIDTH

	set_bar_value(bar_value)


## Health is scaled out of 100 as a percentage of max_health while keeping rounded bar ends.
func display_hp(health: int, max_health: int = Globals.max_hp) -> void:
	var hp_decreased: bool = last_hp >= 0 and health < last_hp
	last_hp = health

	var hp_100: float = 0.0
	if max_health > 0:
		hp_100 = clampf(float(health) / float(max_health) * 100.0, 0.0, 100.0)

	set_bar_value(hp_100)

	if hp_decreased and is_instance_valid(color_flash_animation_player):
		color_flash_animation_player.stop()
		color_flash_animation_player.play(&"flash")

	if health > 0 and health < max_health:
		animation_player.play("wiggle")
	else:
		animation_player.play("RESET")

	nums.text = "HP %d/%d" % [health, max_health]


## Updates bar_value (0..100) and snaps the NinePatchRect fill width to whole pixels.
func set_bar_value(value: float) -> void:
	bar_value = clampf(value, 0.0, 100.0)
	if not is_instance_valid(bar_fill):
		return

	if bar_value <= 0.0:
		bar_fill.visible = false
		bar_fill.size.x = 0.0
		return

	bar_fill.visible = true
	var max_fill_width: float = get_bar_max_width()
	var fill_width: float = roundf((bar_value / 100.0) * max_fill_width)
	bar_fill.offset_left = BAR_PADDING_X
	bar_fill.size.x = clampf(fill_width, BAR_MIN_WIDTH, max_fill_width)


## Toggles optional shield overlay if present in the scene.
func health_shield(toggle: bool) -> void:
	shield.visible = toggle
	
	if shield.visible:
		shield.play("default")


## Nudges bar fill up for the wiggle animation.
func up() -> void:
	if bar_value <= 99.0:
		set_bar_value(bar_value + WIGGLE_AMT)


## Nudges bar fill down for the wiggle animation.
func down() -> void:
	if bar_value >= 1.0:
		set_bar_value(bar_value - WIGGLE_AMT)
