class_name BattleDialogueBox
extends Control
## Embedded Control-based dialogue balloon for Battle scenes using Dialogue Manager 4.3.

signal char_spoke(character_name: String) ## Emitted when a character starts a dialogue line.
signal dialogue_finished ## Emitted after the dialogue sequence finishes and the box hides.

@export var dialogue_resource: DialogueResource
@export var start_from_cue: String = ""
@export var auto_start: bool = false
@export var will_block_other_input: bool = true
@export var next_action: StringName = &"ui_accept"
@export var skip_action: StringName = &"ui_cancel"

var temporary_game_states: Array = []
var is_waiting_for_input: bool = false
var will_hide_balloon: bool = false
var locals: Dictionary = {}
var locale: String = TranslationServer.get_locale()
var skippable: bool = true
var mutation_cooldown: Timer = Timer.new()

var dialogue_line: DialogueLine:
	set(value):
		if value:
			dialogue_line = value
			apply_dialogue_line()
		else:
			dialogue_line = null
			hide()
			dialogue_finished.emit()
	get:
		return dialogue_line

@onready var character_label: RichTextLabel = %CharacterLabel
@onready var dialogue_label: DialogueLabel = %DialogueLabel
@onready var responses_menu: DialogueResponsesMenu = %ResponsesMenu
@onready var progress: Polygon2D = %Progress
@onready var panel_container: PanelContainer = $PanelContainer
@onready var animation_player: AnimationPlayer = $PanelContainer/AnimationPlayer
@onready var audio_stream_player: AudioStreamPlayer = %AudioStreamPlayer


# === Built In =================================================================

func _ready() -> void:
	hide()
	Engine.get_singleton("DialogueManager").mutated.connect(_on_mutated)

	if responses_menu.next_action.is_empty():
		responses_menu.next_action = next_action

	mutation_cooldown.timeout.connect(_on_mutation_cooldown_timeout)
	add_child(mutation_cooldown)

	if auto_start:
		if not is_instance_valid(dialogue_resource):
			assert(false, DMConstants.get_error_message(DMConstants.ERR_MISSING_RESOURCE_FOR_AUTOSTART))
		start()


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return

	_on_gui_input(event)
	if will_block_other_input:
		get_viewport().set_input_as_handled()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and locale != TranslationServer.get_locale() and is_instance_valid(dialogue_label):
		locale = TranslationServer.get_locale()
		if dialogue_line != null:
			var visible_ratio: float = dialogue_label.visible_ratio
			dialogue_line = await dialogue_resource.get_next_dialogue_line(dialogue_line.id)
			if visible_ratio < 1.0:
				dialogue_label.skip_typing()


# === Custom Methods ===========================================================

## Starts a dialogue sequence inside this embedded Control box.
func start(with_dialogue_resource: DialogueResource = null, cue: String = "", extra_game_states: Array = []) -> void:
	temporary_game_states = [self] + extra_game_states
	is_waiting_for_input = false
	if is_instance_valid(with_dialogue_resource):
		dialogue_resource = with_dialogue_resource
	if not cue.is_empty():
		start_from_cue = cue

	var next_line: DialogueLine = await dialogue_resource.get_next_dialogue_line(start_from_cue, temporary_game_states)
	if next_line != null:
		show()
	dialogue_line = next_line


## Applies a DialogueLine to labels, responses, and typing animation.
func apply_dialogue_line() -> void:
	mutation_cooldown.stop()
	progress.hide()
	is_waiting_for_input = false
	focus_mode = Control.FOCUS_ALL
	grab_focus()

	character_label.text = tr(dialogue_line.character, "dialogue")
	char_spoke.emit(character_label.text)

	dialogue_label.hide()
	dialogue_label.dialogue_line = dialogue_line

	responses_menu.hide()
	responses_menu.responses = dialogue_line.responses

	will_hide_balloon = false
	panel_container.hide()
	var joker_parent: JokerReactions = get_parent() as JokerReactions
	if is_instance_valid(joker_parent):
		await joker_parent.spawn_and_wait()

	show()
	panel_container.show()
	animation_player.play(&"fade_in")
	await animation_player.animation_finished

	dialogue_label.show()
	if not dialogue_line.text.is_empty():
		dialogue_label.type_out()
		await dialogue_label.finished_typing

	if dialogue_line == null:
		return

	if dialogue_line.has_tag("voice"):
		audio_stream_player.stream = load(dialogue_line.get_tag_value("voice"))
		audio_stream_player.play()
		await audio_stream_player.finished
		next(dialogue_line.next_id)
	elif dialogue_line.responses.size() > 0:
		focus_mode = Control.FOCUS_NONE
		responses_menu.show()
	elif dialogue_line.time != "":
		var time: float = dialogue_line.text.length() * 0.02 if dialogue_line.time == "auto" else dialogue_line.time.to_float()
		await get_tree().create_timer(time).timeout
		next(dialogue_line.next_id)
	else:
		is_waiting_for_input = true
		focus_mode = Control.FOCUS_ALL
		grab_focus()


## Advances to the next dialogue line ID.
func next(next_id: String) -> void:
	dialogue_line = await dialogue_resource.get_next_dialogue_line(next_id, temporary_game_states)


# === Signal Callbacks =========================================================

func _on_mutation_cooldown_timeout() -> void:
	if will_hide_balloon:
		will_hide_balloon = false
		panel_container.hide()


func _on_mutated(mutation: Dictionary) -> void:
	if not mutation.is_inline:
		is_waiting_for_input = false
		will_hide_balloon = true
		mutation_cooldown.start(0.1)


func _on_gui_input(event: InputEvent) -> void:
	if not visible or dialogue_line == null:
		return

	if dialogue_label.is_typing:
		var mouse_was_clicked: bool = event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.is_pressed()
		var skip_button_was_pressed: bool = event.is_action_pressed(skip_action)
		var next_button_was_pressed: bool = event.is_action_pressed(next_action)
		if (mouse_was_clicked or skip_button_was_pressed or next_button_was_pressed) and skippable:
			get_viewport().set_input_as_handled()
			dialogue_label.skip_typing()
			return

	if not is_waiting_for_input:
		return
	if dialogue_line.responses.size() > 0:
		return

	get_viewport().set_input_as_handled()

	if event is InputEventMouseButton and event.is_pressed() and event.button_index == MOUSE_BUTTON_LEFT:
		next(dialogue_line.next_id)
	elif event.is_action_pressed(next_action) and get_viewport().gui_get_focus_owner() == self:
		next(dialogue_line.next_id)


func _on_responses_menu_response_selected(response: DialogueResponse) -> void:
	next(response.next_id)
