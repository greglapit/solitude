class_name Player
extends Node2D

# Status Effects
var dazed : bool = false:
	set(value):
		dazed = value
		status_logic_update()

var attack_disabled : bool = false
var hurtbox_pressed : bool = false
var hurtbox_hovered : bool = false

# Effect Logic

@onready var animation_player : AnimationPlayer = $Sprite2D/AnimationPlayer
@onready var effects_animation_player : AnimationPlayer = $Effects/AnimationPlayer
@onready var hurtbox : Area2D = $Hurtbox

@warning_ignore("unused_signal")
signal attack_impact				## Time in animation when animation hits. Emitted by animation player
@warning_ignore("unused_signal")
signal special_impact				## Time in animation when animation hits. Emitted by animation player
@warning_ignore("unused_signal")
signal weap_effect_start			## Time in animation when weapon effect should start. Sent to weapon in battle scene
signal anim_finished(anim : String)
signal clicked						## Emitted when the player's hurtbox is left-clicked

# === Custom Methods ===========================================================

func play(anim : StringName) -> void:
	animation_player.play(anim)
	await animation_player.animation_finished
	
func effect(anim : StringName) -> void:
	effects_animation_player.play(anim)
	return
	
func queue(anim : StringName) -> void:
	animation_player.queue(anim)
	return

func status_logic_update() -> void:
	if dazed:
		attack_disabled = true
	else:
		attack_disabled = false

# === Built In =================================================================

func _ready() -> void:
	animation_player.queue("base_idle")
	hurtbox.input_event.connect(_on_hurtbox_input_event)
	hurtbox.mouse_entered.connect(_on_hurtbox_mouse_entered)
	hurtbox.mouse_exited.connect(_on_hurtbox_mouse_exited)


func _input(event: InputEvent) -> void:
	if not hurtbox_pressed:
		return

	if event is InputEventMouseButton \
			and event.button_index == MOUSE_BUTTON_LEFT \
			and not event.pressed:
		var should_emit : bool = hurtbox_hovered
		hurtbox_pressed = false
		if should_emit:
			clicked.emit()

func _process(_delta: float) -> void:
	pass

# === Signals ==================================================================

func _on_animation_player_animation_finished(anim_name: StringName) -> void:
	anim_finished.emit(anim_name)
	 #Loops idle animations
	if anim_name.contains("idle"):
		animation_player.play(anim_name)


func _on_hurtbox_input_event(_viewport: Node, event: InputEvent, _shape_idx: int) -> void:
	if event is InputEventMouseButton \
			and event.button_index == MOUSE_BUTTON_LEFT \
			and event.pressed:
		hurtbox_pressed = true
		hurtbox_hovered = true


func _on_hurtbox_mouse_entered() -> void:
	hurtbox_hovered = true


func _on_hurtbox_mouse_exited() -> void:
	hurtbox_hovered = false
