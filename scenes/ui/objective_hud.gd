extends PanelContainer
class_name ObjectiveHUD
## 目标 HUD — 右上角显示目标列表，从 ObjectiveManager 读取状态
## 作为子节点放入关卡场景树（在 CanvasLayer 下）

@export var objective_manager: ObjectiveManager

@onready var container: VBoxContainer = $MarginContainer/VBoxContainer

var _labels: Dictionary = {}  # obj_id → Label


func _ready() -> void:
	var panel: StyleBoxFlat = StyleBoxFlat.new()
	panel.bg_color = Color("211d24ec")
	panel.border_color = Color("a97c4f")
	panel.set_border_width_all(2)
	panel.border_width_left = 5
	panel.set_content_margin_all(6.0)
	add_theme_stylebox_override("panel", panel)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	# 延迟一帧等 ObjectiveManager 填充完目标
	call_deferred("_build_hud")


func _build_hud() -> void:
	for child in container.get_children():
		child.queue_free()
	_labels.clear()

	if not objective_manager:
		return

	var objectives: Array[Dictionary] = objective_manager.get_all_objectives()
	visible = not objectives.is_empty()

	# 主目标
	var title: Label = Label.new()
	title.text = "主要目标"
	title.add_theme_color_override("font_color", Color(1.0, 0.85, 0.4))
	title.add_theme_font_size_override("font_size", 19)
	container.add_child(title)

	for obj in objectives:
		if obj["primary"]:
			var label: Label = _make_label()
			container.add_child(label)
			_labels[obj["id"]] = label

	# 次要目标
	var has_secondary: bool = false
	for obj in objectives:
		if not obj["primary"]:
			has_secondary = true
			break

	if has_secondary:
		var sub_title: Label = Label.new()
		sub_title.text = "次要目标"
		sub_title.add_theme_color_override("font_color", Color(0.7, 0.85, 1.0))
		sub_title.add_theme_font_size_override("font_size", 19)
		container.add_child(sub_title)

		for obj in objectives:
			if not obj["primary"]:
				var label: Label = _make_label()
				container.add_child(label)
				_labels[obj["id"]] = label


func _make_label() -> Label:
	var label: Label = Label.new()
	label.add_theme_font_size_override("font_size", 21)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size = Vector2(250, 0)
	return label


func _process(_delta: float) -> void:
	if not objective_manager:
		return
	_update_all()


func _update_all() -> void:
	var objectives: Array[Dictionary] = objective_manager.get_all_objectives()
	for obj in objectives:
		var label: Label = _labels.get(obj["id"]) as Label
		if label == null:
			continue
		_update_label(label, obj)


func _update_label(label: Label, obj: Dictionary) -> void:
	var display_name: String = obj["display_name"]
	var state: String = obj["state"]

	match state:
		"hidden":
			label.text = "???"
			label.add_theme_color_override("font_color", Color(0.5, 0.5, 0.5, 0.5))
		"active":
			var progress_text: String = _progress_text(obj)
			label.text = display_name + progress_text
			if obj["primary"]:
				label.add_theme_color_override("font_color", Color(1.0, 1.0, 0.9))
			else:
				label.add_theme_color_override("font_color", Color(0.8, 0.9, 1.0))
		"completed":
			label.text = "已完成  " + display_name
			label.add_theme_color_override("font_color", Color(0.3, 1.0, 0.3))
		"failed":
			label.text = "未达成  " + display_name
			label.add_theme_color_override("font_color", Color(1.0, 0.3, 0.3))


func _progress_text(obj: Dictionary) -> String:
	var text: String = ""
	var target: int = obj["target"]
	if target > 0:
		text = "  %d/%d" % [obj["progress"], target]
	var limit: float = obj["time_limit"]
	if limit > 0:
		var remaining: int = ceili(maxf(limit - obj["timer"], 0.0))
		text += "  %02d:%02d" % [remaining / 60, remaining % 60]
	return text
