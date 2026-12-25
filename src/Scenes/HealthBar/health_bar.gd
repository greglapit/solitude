class_name HealthBarNew
extends PanelContainer

# Intended only to display visual health values, not keep track of health.

const BAR_MAX_WIDTH: float = 143.0
const BAR_MIN_WIDTH: float = 4.0
const WIGGLE_AMT: float = 1.0

var bar_value: float = 100.0

@onready var animation_player: AnimationPlayer = $AnimationPlayer
@onready var nums: Label = $HBoxContainer/Label
@onready var bar_fill: NinePatchRect = $HBoxContainer/MarginContainer/BarBackground/BarFill
@onready var shield: AnimatedSprite2D = $HBoxContainer/MarginContainer/Shield


# === Built In =================================================================

func _ready() -> void:
	display_hp(Globals.hp)


# === Custom Methods ===========================================================

## Health is scaled out of 100 as a percentage of max_health while keeping rounded bar ends.
func display_hp(health: int, max_health: int = Globals.max_hp) -> void:
	var hp_100: float = 0.0
	if max_health > 0:
		hp_100 = clampf(float(health) / float(max_health) * 100.0, 0.0, 100.0)

	set_bar_value(hp_100)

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
	var fill_width: float = roundf((bar_value / 100.0) * BAR_MAX_WIDTH)
	bar_fill.size.x = clampf(fill_width, BAR_MIN_WIDTH, BAR_MAX_WIDTH)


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
