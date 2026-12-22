extends Weapon

@onready var chain_duration: int = weap_data.int1
@onready var init_dmg: int = weap_data.int2
@onready var break_dmg: int = weap_data.int3
@onready var chain_line_spawner: Node2D = $ChainLineSpawner

var chain_enemy_dict: Dictionary
var chain_chain_effect_dict: Dictionary
var enemy_chain_turn_counter: Dictionary
var chain_effect_scn: PackedScene


func has_valid_spec_target(_enemies: Array) -> bool:
	for enemy: Enemy in _enemies:
		if enemy not in chain_enemy_dict.values():
			return true
	return false


func break_chain(chain: Line2D, damaging: bool = true) -> void:
	if not chain or not chain_enemy_dict.has(chain):
		return

	var enemy: Enemy = chain_enemy_dict[chain]
	var temp_chain_effect: AnimatedSprite2D = chain_chain_effect_dict.get(chain)
	chain_chain_effect_dict.erase(chain)
	chain_enemy_dict.erase(chain)
	if is_instance_valid(enemy):
		enemy_chain_turn_counter.erase(enemy)
	if not is_instance_valid(temp_chain_effect):
		if is_instance_valid(chain):
			chain.queue_free()
		if is_instance_valid(enemy):
			enemy.chained = false
		return

	if is_instance_valid(chain):
		chain.queue_free()
	if damaging:
		temp_chain_effect.play("break")
		if is_instance_valid(enemy):
			enemy.damage(break_dmg)
		await temp_chain_effect.tree_exited
		#await enemy.animation_player.animation_finished
	else:
		if is_instance_valid(enemy) and not enemy.is_dead:
			enemy.play("shake")
		temp_chain_effect.play("break")
		await temp_chain_effect.tree_exited
	if is_instance_valid(enemy):
		enemy.chained = false


func post_combat() -> void:
	pause.emit(self)
	var temp_dict: Dictionary = chain_enemy_dict.duplicate()
	for chain: Line2D in temp_dict.keys():
		var enemy: Enemy = temp_dict[chain]
		if not is_instance_valid(enemy) or enemy.is_dead or not enemy_chain_turn_counter.has(enemy):
			if is_instance_valid(enemy):
				enemy_chain_turn_counter.erase(enemy)
			break_chain(chain, false)
			continue
		if enemy_chain_turn_counter[enemy] >= chain_duration:
			enemy_chain_turn_counter.erase(enemy)
			if chain != temp_dict.keys().back():
				break_chain(chain, false)
			else:
				await break_chain(chain, false)
		else:
			enemy_chain_turn_counter[enemy] += 1
	resume.emit(self)


func _ready() -> void:
	super()
	chain_effect_scn = load("res://Entities/Weapons/ArtWeaponEffects/chained.tscn")


func _on_player_special_impact() -> void:
	if not active:
		return
	for enemy: Enemy in enemies:
		# Skip enemies with chain attached
		if enemy in chain_enemy_dict.values():
			return

		# Spawn chains and damage
		var chain: Line2D = chain_line_spawner.add_chain(player.global_position, enemy.global_position)
		chain_enemy_dict[chain] = enemy

		if reciprocal_attack:
			enemy_chain_turn_counter[enemy] = 0
		else:
			enemy_chain_turn_counter[enemy] = 1

		chain.z_index = enemy.z_index + 1
		var chain_effect: AnimatedSprite2D = chain_effect_scn.instantiate()
		chain_chain_effect_dict[chain] = chain_effect
		chain_effect.scale = Vector2(0.9, 0.9)
		enemy.collision_shape.add_child(chain_effect)
		enemy.damage(init_dmg)

		enemy.chained = true
		await get_tree().create_timer(0.05).timeout


func _process(_delta: float) -> void:
	var temp_chains: Array = chain_enemy_dict.keys()
	for chain: Line2D in temp_chains:
		var enemy: Enemy = chain_enemy_dict[chain]
		if not is_instance_valid(enemy) or enemy.is_dead:
			break_chain(chain, false)
			continue

		chain.set_point_position(0, enemy.collision_shape.global_position)


func _on_enemy_attack_prevented(enemy: Enemy) -> void:
	if (
			not is_instance_valid(enemy)
			or not enemy.chained
			or not is_instance_valid(player)
			or player.animation_player.current_animation.contains("attack")
	):
		return

	# Capture state before awaiting in case break_dmg kills and frees the enemy
	var active_weapon: Weapon = battle_node.curr_weapon
	var target_list: Array = get_tree().get_nodes_in_group("enemies")
	var was_front_enemy: bool = not target_list.is_empty() and enemy == target_list[0]

	# ADD PLAYER ANIMATION PAUSE
	pause.emit(self)
	enemy.play("struggle")
	await enemy.animation_player.animation_finished
	if is_instance_valid(enemy):
		var chain: Line2D = chain_enemy_dict.find_key(enemy)
		await break_chain(chain)
	var enemy_died_on_break: bool = not is_instance_valid(enemy) or enemy.is_dead
	resume.emit(self)

	# Continues combat using the active weapon (curr_weapon), not necessarily Locklash
	if is_instance_valid(active_weapon) and active_weapon.active:
		if enemy_died_on_break and was_front_enemy:
			active_weapon.reciprocal_attack = false # Stops player from sending next hitting enemy2 if enemy died
		active_weapon._on_player_anim_finished(active_weapon.player_defend_anim)
