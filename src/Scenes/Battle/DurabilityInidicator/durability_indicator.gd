class_name DurabilityIndicator
extends HBoxContainer


# === Custom Methods ===========================================================

## Shows durability tick controls based on amount (clamped to available tick children).
## Plays &"blink" when only 1 durability remains, and &"default" otherwise.
func update_durability(amount: int) -> void:
	var ticks: Array[Node] = get_children()
	var clamped_amount: int = clampi(amount, 0, ticks.size())
	var target_anim: StringName = &"blink" if clamped_amount == 1 else &"default"

	for i: int in range(ticks.size()):
		if ticks[i] is Control:
			var tick: Control = ticks[i] as Control
			var is_shown: bool = i < clamped_amount
			tick.visible = is_shown

			var sprite: AnimatedSprite2D = tick.get_node_or_null("AnimatedSprite2D") as AnimatedSprite2D
			if not is_instance_valid(sprite):
				continue

			if is_shown:
				if sprite.animation != target_anim or (target_anim == &"blink" and not sprite.is_playing()):
					sprite.play(target_anim)
					sprite.set_frame_and_progress(0, 0.0)
			else:
				sprite.stop()
