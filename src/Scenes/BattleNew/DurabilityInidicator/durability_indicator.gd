class_name DurabilityIndicator
extends HBoxContainer


# === Custom Methods ===========================================================

## Shows durability tick controls based on amount (clamped to available tick children).
func update_durability(amount: int) -> void:
	var ticks: Array[Node] = get_children()
	var clamped_amount: int = clampi(amount, 0, ticks.size())
	for i: int in range(ticks.size()):
		if ticks[i] is Control:
			(ticks[i] as Control).visible = i < clamped_amount
