class_name JokerReactions
extends Control

signal card_drawn ## Emitted during end_spin when the drawn card should be displayed/equipped.
signal reaction_finished ## Emitted after the despawn animation finishes.
signal spawned ## Emitted after the spawn animation finishes.

const DRAW_CARD_ANIMS: Array[StringName] = [&"open_mouth", &"spinning", &"end_spin"]
const NORMAL_SPEED_ANIMS: Array[StringName] = [&"open_mouth", &"spinning", &"end_spin", &"talking"]


var card: MiniCard = null
var is_spawned: bool = false
var pending_anim: StringName = &""
var use_fast_despawn: bool = false
var stay_spawned: bool = false
var fast_spawn_despawn_speed: int = 2

@onready var joker: Sprite2D = $Joker
@onready var mouth_label: Label = $Control/MouthLabel
@onready var card_label_1: Label = $Control/CardLabel
@onready var card_label_2: Label = $Control/CardLabel2
@onready var animation_player: AnimationPlayer = $AnimationPlayer


# === Built In =================================================================

func _ready() -> void:
	animation_player.animation_finished.connect(_on_animation_player_animation_finished)
	reset()


# === Custom Methods ===========================================================

## Spawns the Joker (if not already spawned) and waits for the spawn animation to finish.
func spawn_and_wait() -> void:
	if is_spawned and animation_player.current_animation != &"despawn":
		if animation_player.current_animation == &"spawn" and animation_player.is_playing():
			await spawned
		return
	play_reaction(&"idle")
	await spawned


## Plays a reaction animation, spawning first when hidden and despawning when finished.
## Also accepts legacy WeaponDisplay animation names called from scene method tracks.
func play(anim: String = "RESET") -> void:
	var resolved: StringName = resolve_anim_name(anim)
	match resolved:
		&"RESET":
			reset()
		&"idle":
			if animation_player.current_animation == &"end_spin":
				card_drawn.emit()
			if stay_spawned:
				start_anim(&"idle")
			else:
				play_despawn()
		&"spinning", &"end_spin":
			start_anim(resolved)
		&"despawn":
			play_despawn()
		_:
			play_reaction(resolved)


## Starts a full spawn -> reaction -> despawn sequence (or jumps straight to the reaction if already spawned).
func play_reaction(anim_name: StringName) -> void:
	var resolved: StringName = resolve_anim_name(anim_name)
	if resolved == &"RESET":
		reset()
		return
	if resolved == &"despawn":
		play_despawn()
		return

	var use_normal_speed: bool = resolved in NORMAL_SPEED_ANIMS or stay_spawned
	use_fast_despawn = not use_normal_speed

	if not is_spawned or animation_player.current_animation == &"despawn":
		pending_anim = resolved
		is_spawned = true
		joker.show()
		var spawn_speed: float = 1.0 if use_normal_speed else float(maxi(fast_spawn_despawn_speed, 1))
		animation_player.play(&"spawn", -1, spawn_speed)
	else:
		pending_anim = &""
		start_anim(resolved)


## Plays a specific animation directly on the AnimationPlayer.
func start_anim(anim_name: StringName) -> void:
	if anim_name in DRAW_CARD_ANIMS:
		use_fast_despawn = false
	joker.show()
	animation_player.play(anim_name, -1, 1.0)


## Plays the despawn animation and clears any transient shader/label state.
func play_despawn() -> void:
	pending_anim = &""
	hide_labels()
	joker.material = null
	if not is_spawned:
		use_fast_despawn = false
		joker.hide()
		reaction_finished.emit()
		return
	if animation_player.current_animation == &"despawn" and animation_player.is_playing():
		return
	var despawn_speed: float = float(maxi(fast_spawn_despawn_speed, 1)) if use_fast_despawn else 1.0
	animation_player.play(&"despawn", -1, despawn_speed)


## Immediately resets and hides the Joker without playing despawn.
func reset() -> void:
	is_spawned = false
	pending_anim = &""
	use_fast_despawn = false
	hide_labels()
	joker.material = null
	animation_player.stop()
	joker.hide()


## Kept for the end_spin animation method track; card_drawn is emitted when end_spin completes.
func display_weapon() -> void:
	pass


## Updates the rank text labels shown during the spinning/spit-out sequence.
func update_card_labels() -> void:
	var rank_text: String = ""
	if is_instance_valid(card) and card.rank >= 0 and card.rank < Globals.ranks.size():
		rank_text = str(Globals.ranks[card.rank])
	mouth_label.text = rank_text
	card_label_1.text = rank_text
	card_label_2.text = rank_text


## Hides all rank labels attached to the Joker sprite.
func hide_labels() -> void:
	mouth_label.hide()
	card_label_1.hide()
	card_label_2.hide()


## Normalizes legacy WeaponDisplay animation names to joker_reactions.tscn names.
func resolve_anim_name(anim: String) -> StringName:
	match anim:
		"joker_show", "show":
			return &"spawn"
		"joker_open_mouth":
			return &"open_mouth"
		"joker_spinning":
			return &"spinning"
		"joker_end_spin":
			return &"end_spin"
		"joker_crit":
			return &"crit"
		"joker_crit_expend":
			return &"crit_expend"
		"joker_power_idle", "joker_crit_idle":
			return &"crit_idle"
		"joker_idle":
			return &"idle"
		"joker_talking":
			return &"talking"
		_:
			return StringName(anim)


## Returns true while Joker is spawned or playing any reaction animation.
func is_animating() -> bool:
	return is_spawned or animation_player.is_playing()


# === Signal Callbacks =========================================================

func _on_animation_player_animation_finished(anim_name: StringName) -> void:
	match anim_name:
		&"spawn":
			if pending_anim == &"spawn" or pending_anim.is_empty():
				if stay_spawned:
					start_anim(&"idle")
				else:
					play_despawn()
			else:
				var next_anim: StringName = pending_anim
				pending_anim = &""
				start_anim(next_anim)
			spawned.emit()
		&"spinning":
			update_card_labels()
			start_anim(&"end_spin")
		&"crit", &"crit_expend":
			play_despawn()
		&"end_spin":
			card_drawn.emit()
			play_despawn()
		&"despawn":
			is_spawned = false
			pending_anim = &""
			use_fast_despawn = false
			hide_labels()
			joker.material = null
			joker.hide()
			reaction_finished.emit()
