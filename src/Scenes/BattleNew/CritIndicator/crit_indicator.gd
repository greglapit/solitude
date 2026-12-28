class_name CritIndicator
extends VBoxContainer

var displayed_crits: int = 0

@onready var pip_control_1: Control = $HBoxContainer/Pip1
@onready var pip_control_2: Control = $HBoxContainer/Pip2
@onready var pip_control_3: Control = $Pip3
@onready var pip_1: AnimatedSprite2D = $HBoxContainer/Pip1/Pip1
@onready var pip_2: AnimatedSprite2D = $HBoxContainer/Pip2/Pip2
@onready var pip_3: AnimatedSprite2D = $Pip3/Pip3
@onready var pip_controls: Array[Control] = [pip_control_1, pip_control_2, pip_control_3]
@onready var pips: Array[AnimatedSprite2D] = [pip_1, pip_2, pip_3]


# === Built In =================================================================

func _ready() -> void:
	for i: int in range(pips.size()):
		pips[i].animation_finished.connect(_on_pip_animation_finished.bind(i))
	update_crits(0, false)


# === Custom Methods ===========================================================

## Updates displayed crit pips to target_amount (clamped 0..3), playing gain/use animations when animate is true.
## Inactive pips hide their Control node (after the use animation completes when animated).
func update_crits(target_amount: int, animate: bool = true) -> void:
	var clamped_target: int = clampi(target_amount, 0, pips.size())
	if not animate:
		for i: int in range(pips.size()):
			var pip: AnimatedSprite2D = pips[i]
			if i < clamped_target:
				pip_controls[i].show()
				pip.animation = &"gain"
				pip.frame = pip.sprite_frames.get_frame_count(&"gain") - 1
				pip.stop()
			else:
				pip.stop()
				pip.animation = &"default"
				pip.frame = 0
				pip_controls[i].hide()
		displayed_crits = clamped_target
		return

	if clamped_target == displayed_crits:
		return

	if clamped_target > displayed_crits:
		for i: int in range(displayed_crits, clamped_target):
			pip_controls[i].show()
			play_pip(pips[i], &"gain")
	else:
		for i: int in range(displayed_crits - 1, clamped_target - 1, -1):
			pip_controls[i].show()
			play_pip(pips[i], &"use")

	displayed_crits = clamped_target


## Plays a pip animation cleanly from frame 0.
func play_pip(pip: AnimatedSprite2D, anim_name: StringName) -> void:
	pip.play(anim_name)
	pip.set_frame_and_progress(0, 0.0)


## Returns true if any pip is currently playing a gain or use animation.
func is_animating() -> bool:
	for pip: AnimatedSprite2D in pips:
		if pip.is_playing() and (pip.animation == &"gain" or pip.animation == &"use"):
			return true
	return false


# === Signal Callbacks =========================================================

func _on_pip_animation_finished(index: int) -> void:
	if pips[index].animation == &"use" and index >= displayed_crits:
		pip_controls[index].hide()
