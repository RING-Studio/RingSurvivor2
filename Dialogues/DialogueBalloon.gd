extends CanvasLayer
## 原有 DialogueManager.dialogue_ended 仍负责恢复场景。
## finished 在其之前发出，供流程区分读完和跳过。
signal finished(skipped: bool)

const STORY_PATH: String = "res://DialogueData/WaterTest.dialogue"
const STORY_TITLES: Dictionary = {
	"before_patrol": "别让桶响",
	"after_patrol": "送到哪儿",
	"after_salvage": "干着跑",
}
const GOLD: Color = Color("f3be71")
const JADE: Color = Color("78cfc4")
const MIST: Color = Color("b7c9d2")

var _can_skip_story: bool = false
var _skipped: bool = false
var _advancing: bool = false
var _accent: Color = GOLD

## The action to use for advancing the dialogue
@export var next_action: StringName = &"ui_accept"

## The action to use to skip typing the dialogue
@export var skip_action: StringName = &"ui_cancel"

## The dialogue resource
var resource: DialogueResource

## Temporary game states
var temporary_game_states: Array = []

## See if we are waiting for the player
var is_waiting_for_input: bool = false

## See if we are running a long mutation and should hide the balloon
var will_hide_balloon: bool = false

## A dictionary to store any ephemeral variables
var locals: Dictionary = {}

var _locale: String = TranslationServer.get_locale()

## The current line
var dialogue_line: DialogueLine:
	set(value):
		if value:
			dialogue_line = value
			apply_dialogue_line()
		else:
			balloon.hide()
			queue_free()
			finished.emit(_skipped)
	get:
		return dialogue_line

## A cooldown timer for delaying the balloon hide when encountering a mutation.
var mutation_cooldown: Timer = Timer.new()

## The base balloon anchor
@onready var balloon: Control = %Balloon

## The label showing the name of the currently speaking character
@onready var character_label: Label = %CharacterLabel
@onready var _speaker_mark: Control = %SpeakerMark
@onready var _scene_title: Label = %SceneTitle
@onready var _hint: Label = %AdvanceHint
@onready var _skip_button: Button = %SkipStory

## The label showing the currently spoken dialogue
@onready var dialogue_label: DialogueLabel = %DialogueLabel

## The menu of responses
@onready var responses_menu: DialogueResponsesMenu = %ResponsesMenu


func _ready() -> void:
	balloon.hide()
	_speaker_mark.draw.connect(_draw_speaker_mark)
	Engine.get_singleton("DialogueManager").mutated.connect(_on_mutated)

	# If the responses menu doesn't have a next action set, use this one
	if responses_menu.next_action.is_empty():
		responses_menu.next_action = next_action

	mutation_cooldown.timeout.connect(_on_mutation_cooldown_timeout)
	add_child(mutation_cooldown)


func _draw_speaker_mark() -> void:
	_speaker_mark.draw_rect(Rect2(0, 0, 196, 4), _accent)
	for i in 4:
		var height: int = [13, 27, 21, 10][i]
		_speaker_mark.draw_rect(Rect2(i * 9, 47 - int(height / 2), 5, height), _accent)


func _input(event: InputEvent) -> void:
	if not balloon.visible or is_queued_for_deletion():
		return
	if _can_skip_story and event.is_action_pressed(skip_action):
		get_viewport().set_input_as_handled()
		skip_story()
	elif responses_menu.visible and event is InputEventKey and event.pressed and not event.echo:
		var index: int = event.keycode - KEY_1
		var items: Array = responses_menu.get_menu_items()
		if index >= 0 and index < mini(items.size(), 9):
			get_viewport().set_input_as_handled()
			_on_responses_menu_response_selected(items[index].get_meta("response"))


func _unhandled_input(_event: InputEvent) -> void:
	# Only the balloon is allowed to handle input while it's showing
	get_viewport().set_input_as_handled()


func _notification(what: int) -> void:
	## Detect a change of locale and update the current dialogue line to show the new language
	if what == NOTIFICATION_TRANSLATION_CHANGED and _locale != TranslationServer.get_locale() and is_instance_valid(dialogue_label) and dialogue_line:
		_locale = TranslationServer.get_locale()
		var visible_ratio = dialogue_label.visible_ratio
		self.dialogue_line = await resource.get_next_dialogue_line(dialogue_line.id)
		if visible_ratio < 1:
			dialogue_label.skip_typing()


## Start some dialogue
func start(dialogue_resource: DialogueResource, title: String, extra_game_states: Array = []) -> void:
	temporary_game_states = [self] + extra_game_states
	is_waiting_for_input = false
	resource = dialogue_resource
	_can_skip_story = resource.resource_path == STORY_PATH and STORY_TITLES.has(title)
	_skip_button.visible = _can_skip_story
	_scene_title.text = "十分钟的水　/　" + str(STORY_TITLES[title]) if _can_skip_story else "水源镇　/　军营"
	next(title)


## 只允许跳过独立剧本，避免把未读的 NPC 段落计入存档。
func skip_story() -> void:
	if not _can_skip_story or _advancing or is_queued_for_deletion():
		return
	_skipped = true
	next(DMConstants.ID_END_CONVERSATION)


## Apply any changes to the balloon given a new [DialogueLine].
func apply_dialogue_line() -> void:
	mutation_cooldown.stop()

	is_waiting_for_input = false
	balloon.show()
	balloon.focus_mode = Control.FOCUS_ALL
	balloon.grab_focus()

	# 旧版营地台词的冒号后无空格，插件会将姓名一并读进正文。
	if dialogue_line.character.is_empty():
		var split_at: int = dialogue_line.text.find(":「")
		if split_at > 0 and dialogue_line.text.left(split_at) in ["军需官", "机械师"]:
			dialogue_line.character = dialogue_line.text.left(split_at)
			dialogue_line.text = dialogue_line.text.substr(split_at + 1)
	var actor: String = dialogue_line.character
	character_label.text = tr(actor, "dialogue") if not actor.is_empty() else "旁白"
	_accent = MIST if actor.is_empty() else (JADE if actor in ["机械师", "花匠"] else GOLD)
	character_label.add_theme_color_override("font_color", _accent)
	_speaker_mark.queue_redraw()

	dialogue_label.hide()
	dialogue_label.dialogue_line = dialogue_line

	responses_menu.hide()
	responses_menu.responses = dialogue_line.responses

	will_hide_balloon = false

	_hint.text = "单击或回车显示整句"
	dialogue_label.show()
	if not dialogue_line.text.is_empty():
		dialogue_label.type_out()
		await dialogue_label.finished_typing

	# Wait for input
	if dialogue_line.responses.size() > 0:
		var choices: Array = responses_menu.get_menu_items()
		for i in mini(9, choices.size()):
			choices[i].text = "%02d　 %s" % [i + 1, choices[i].text]
		_hint.text = "上下键选择　回车确认　/　直接点击选项"
		balloon.focus_mode = Control.FOCUS_NONE
		responses_menu.show()
	elif dialogue_line.time != "":
		_hint.text = "自动继续"
		var time = dialogue_line.text.length() * 0.02 if dialogue_line.time == "auto" else dialogue_line.time.to_float()
		await get_tree().create_timer(time).timeout
		next(dialogue_line.next_id)
	else:
		_hint.text = "单击或回车继续"
		is_waiting_for_input = true
		balloon.focus_mode = Control.FOCUS_ALL
		balloon.grab_focus()


## Go to the next line
func next(next_id: String) -> void:
	if _advancing or is_queued_for_deletion():
		return
	_advancing = true
	is_waiting_for_input = false
	var line: DialogueLine = await resource.get_next_dialogue_line(next_id, temporary_game_states)
	_advancing = false
	self.dialogue_line = line


#region Signals


func _on_mutation_cooldown_timeout() -> void:
	if will_hide_balloon:
		will_hide_balloon = false
		balloon.hide()


func _on_mutated(_mutation: Dictionary) -> void:
	is_waiting_for_input = false
	will_hide_balloon = true
	mutation_cooldown.start(0.1)


func _on_balloon_gui_input(event: InputEvent) -> void:
	# See if we need to skip typing of the dialogue
	if dialogue_label.is_typing:
		var mouse_was_clicked: bool = event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.is_pressed()
		var skip_button_was_pressed: bool = event.is_action_pressed(skip_action)
		if mouse_was_clicked or skip_button_was_pressed or event.is_action_pressed(next_action):
			get_viewport().set_input_as_handled()
			dialogue_label.skip_typing()
			return

	if not is_waiting_for_input: return
	if dialogue_line.responses.size() > 0: return

	# When there are no response options the balloon itself is the clickable thing
	get_viewport().set_input_as_handled()

	if event is InputEventMouseButton and event.is_pressed() and event.button_index == MOUSE_BUTTON_LEFT:
		next(dialogue_line.next_id)
	elif event.is_action_pressed(next_action) and get_viewport().gui_get_focus_owner() == balloon:
		next(dialogue_line.next_id)


func _on_responses_menu_response_selected(response: DialogueResponse) -> void:
	next(response.next_id)


#endregion
