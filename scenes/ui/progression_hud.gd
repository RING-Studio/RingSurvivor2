extends CanvasLayer
class_name ProgressionHUD

const TEXT: Color = Color("fff2d5")
const ACCENT: Color = Color("ffd88f")
const MUTED: Color = Color("a8b6bb")
const DONE: Color = Color("8bddc0")

var _panel: PanelContainer
var _content_vbox: VBoxContainer
var _toggle_btn: Button


func _ready() -> void:
	layer = 10
	_toggle_btn = Button.new()
	_toggle_btn.pressed.connect(_toggle_panel)
	_toggle_btn.text = "作战进度　收起"
	_toggle_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_toggle_btn.add_theme_font_size_override("font_size", 24)
	_toggle_btn.add_theme_color_override("font_color", ACCENT)
	var normal: StyleBoxFlat = StyleBoxFlat.new()
	normal.bg_color = Color(0.08, 0.10, 0.14, 0.94)
	normal.border_color = Color(0.85, 0.71, 0.4)
	normal.border_width_right = 5
	_toggle_btn.add_theme_stylebox_override("normal", normal)
	var hover: StyleBoxFlat = normal.duplicate() as StyleBoxFlat
	hover.bg_color = Color(0.20, 0.26, 0.28, 0.98)
	for state in ["hover", "pressed", "focus"]:
		_toggle_btn.add_theme_stylebox_override(state, hover)
	_place_top_right(_toggle_btn, 20.0, 64.0)

	_panel = PanelContainer.new()
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = Color(0.08, 0.10, 0.14, 0.92)
	style.corner_radius_bottom_left = 6
	style.corner_radius_bottom_right = 6
	style.set_content_margin_all(16)
	_panel.add_theme_stylebox_override("panel", style)
	_content_vbox = VBoxContainer.new()
	_content_vbox.add_theme_constant_override("separation", 6)
	_panel.add_child(_content_vbox)
	_place_top_right(_panel, 87.0, 0.0)
	refresh()


func _place_top_right(control: Control, top: float, height: float) -> void:
	# 给右上改装车间和右下出击点留足空间。仅高度跟随内容变化。
	add_child(control)
	control.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	control.custom_minimum_size = Vector2(310, height)
	control.offset_left = -330
	control.offset_right = -20
	control.offset_top = top
	control.offset_bottom = top + height


func _add_row(caption: String, value: String, tint: Color = TEXT) -> void:
	var row: HBoxContainer = HBoxContainer.new()
	_content_vbox.add_child(row)
	for part in [caption, value]:
		var label: Label = Label.new()
		label.text = part
		label.add_theme_font_size_override("font_size", 21)
		label.add_theme_color_override("font_color", tint)
		if row.get_child_count() == 0:
			label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			label.clip_text = true
		row.add_child(label)


func refresh() -> void:
	for row in _content_vbox.get_children():
		_content_vbox.remove_child(row)
		row.queue_free()

	var summary: Dictionary = GameManager.get_progression_summary()
	var phase: String = MissionData.get_phase_label(GameManager.time_phase)
	_add_row("第 %d 天 · %s" % [GameManager.day, phase], "污染度 %d" % GameManager.pollution)
	_add_row("已通关任务", "%d / %d" % [summary["cleared_missions"], summary["total_missions"]])
	_content_vbox.add_child(HSeparator.new())

	for ch_id in GameManager.CHAPTER_DEFINITIONS:
		var chapter: Dictionary = GameManager.CHAPTER_DEFINITIONS[ch_id]
		var progress: Dictionary = summary["chapter_progress"].get(ch_id, {})
		var chapter_name: String = chapter["name"]
		if progress.get("completed", false):
			_add_row(chapter_name, "完成", DONE)
		elif progress.get("unlocked", false):
			_add_row(chapter_name, "当前", ACCENT)
			for mid in chapter["required_missions"]:
				var mission_name: String = "　" + str(MissionData.get_mission(mid).get("name", mid))
				if GameManager.get_mission_clear_count(mid) > 0:
					_add_row(mission_name, "完成", DONE)
				elif GameManager.is_mission_unlocked(mid):
					_add_row(mission_name, "待完成")
				else:
					_add_row(mission_name, "未解锁", MUTED)
		else:
			_add_row(chapter_name, "未解锁", MUTED)

	_content_vbox.add_child(HSeparator.new())
	_add_row("污染能量", str(GameManager.pollution_energy), ACCENT)
	for mat_id in GameManager.materials:
		var amount: int = int(GameManager.materials[mat_id])
		if mat_id != "pollution_energy" and amount > 0:
			_add_row(EquipmentCostData.get_material_name(mat_id), str(amount))
	_panel.reset_size()


func _toggle_panel() -> void:
	_panel.visible = not _panel.visible
	_toggle_btn.text = "作战进度　收起" if _panel.visible else "作战进度　展开"
