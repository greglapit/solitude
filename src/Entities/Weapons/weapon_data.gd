class_name WeaponData
extends Resource

@export var rank : int = -1
@export var file_name : String
@export var display_name : String = "Queen's Standard Issue"
#@export var second_name : String 
@export var special_name: String = "null"
@export_multiline var short_description : String		## Shown when unlocking
@export_multiline var description : String				## Shown in battle and journal
@export_multiline var lore : String = "null"
@export var display_texture : Resource
@export var has_special : bool = false
@export var special_cost : int = 1
@export var int1 : int
@export var int2 : int
@export var int3 : int



# Player/Enemy info
@export var player_idle_anim : String
@export var player_attack_anim : String
@export var player_defend_anim : String
@export var player_special_anim : String
