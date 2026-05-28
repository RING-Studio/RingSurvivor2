extends Control

@export var button_template: Button
@export var button_root: Control
@export var confirm_panel: ConfirmPanel


func _ready() -> void:
	Transitions.transition(Transitions.transition_type.Diamond, true)
	if button_template:
		button_template.hide()

	refresh()
	

func refresh():
	if not button_root or not button_template:
		return
	for child in button_root.get_children():
		if child == button_template:
			continue
		child.queue_free()

	for i in range(20):
		var file_path = "save" + str(i)

		if i == 0:
			file_path = "autosave"

		var info = str(i) + " 空"

		if i == 0:
			info = "自动存档"
		
		if GlobalSaveData.HasSave(file_path):
			var save_data = GlobalSaveData.get_save_time(file_path)
			if save_data is Dictionary and save_data.has("game_state"):
				var save_time = save_data.get("save_time", "")
				var game_state: Dictionary = save_data.get("game_state", {})
				var day = game_state.get("day", 1)
				var chapter = game_state.get("chapter", 1)
				info = "{0} {1}  第{2}天 章节:{3}".format([i, save_time, day as int , chapter as int] )

		var button = create_button(info)
		if button == null:
			continue

		button.button_up.connect(func():
			if info == "自动存档" or info.contains("空"):
				return
			if not confirm_panel or not confirm_panel.cancel or not confirm_panel.ok:
				return

			confirm_panel.pop_up("是否加载存档？")
			confirm_panel.cancel.button_up.connect(func():
				confirm_panel.hide()
			)

			confirm_panel.ok.button_up.connect(func():
				confirm_panel.hide()
				GlobalSaveData.load_game("user://" + file_path + ".json")
				Transitions.set_next_scene("res://scenes/Levels/MilitaryCamp/MilitaryCamp.tscn")
				Transitions.transition(Transitions.transition_type.Diamond)
			)
		)

		if button.get_child_count() > 0 and button.get_child(0) is Button:
			var delete_button: Button = button.get_child(0)
			delete_button.button_up.connect(func():
				if GlobalSaveData.HasSave(file_path):
					var path = "user://" + file_path + ".json"
					DirAccess.remove_absolute(path)
					refresh()
			)


func create_button(text: String):
	if not button_template or not button_root:
		return null
	var button: Button = button_template.duplicate()
	button.text = text
	button.show()
	button_root.add_child(button)
	return button


func _on_exit_button_up() -> void:
	Transitions.set_next_scene("res://scenes/Levels/MilitaryCamp/MilitaryCamp.tscn")
	Transitions.transition(Transitions.transition_type.Diamond)
