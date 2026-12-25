extends CanvasLayer

signal upgrade_selected(upgrade: String)

@export var upgrade_card_scene: PackedScene

@onready var card_container: HBoxContainer = $%CardContainer
@onready var roll_button: RollButton = $%RollButton

var upgrade_manager: Node = null
var current_upgrades: Array[Dictionary] = []
var is_roll_busy: bool = false
var choosing: bool = false
const ROLL_BUSY_TIME: float = 0.35
const Ammo = preload("res://demo/ammunition.gd")
const Shell = preload("res://scenes/ability/shell_profile.gd")
var _ammo_level := 0
var _ammo_buttons := {}
var _ammo_detail: Label

func _ready():
	get_tree().paused = true
	if GameManager.get_meta("workshop_demo", false):
		var config := GameManager.get_vehicle_config(GameManager.current_vehicle)
		var gun: String = JsonManager.get_category_by_id("主武器类型",config["主武器类型"]).Name
		$MarginContainer/VBoxContainer/Title.text = "转换器升级    /    " + gun
		$MarginContainer/VBoxContainer/Controls.text = "点击或按 1 / 2 / 3 选取一项     ·     装上配件可解锁专属强化     ·     仅本局生效"
	# 清除当前卡片
	if card_container:
		for child in card_container.get_children():
			card_container.remove_child(child)
			child.queue_free()
	# 连接刷新按钮
	if roll_button and not roll_button.pressed.is_connected(on_roll_pressed):
		roll_button.pressed.connect(on_roll_pressed)
	update_roll_display()

func set_upgrade_manager(manager: Node):
	upgrade_manager = manager
	if GameManager.get_meta("workshop_demo", false) and manager.experience_manager:
		_ammo_level = manager.experience_manager.current_level
		_add_ammo_bar()


func _add_ammo_bar() -> void:
	var gun := Ammo.active_gun()
	var panel := ColorRect.new()
	panel.position = Vector2(0,903)
	panel.size = Vector2(1920,177)
	panel.color = Color("0d1c26")
	add_child(panel)
	var row := HBoxContainer.new()
	row.position = Vector2(0,924)
	row.size = Vector2(1920,57)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 14)
	add_child(row)
	var tag := Label.new()
	tag.text = "Q   换弹     "
	tag.add_theme_font_size_override("font_size",24)
	row.add_child(tag)
	for id: String in Ammo.allowed(gun,_ammo_level):
		var title: String = Ammo.CODES[id]
		if title != Ammo.name_for(gun,id):
			title += "   " + Ammo.name_for(gun,id)
		if Ammo.rank_for(gun,id) == _ammo_level:
			$MarginContainer/VBoxContainer/Title.text += "     ·     %d 级解锁  %s" % [_ammo_level,Ammo.name_for(gun,id)]
			$MarginContainer/VBoxContainer/Controls.text = "新弹种已加入弹药箱，按 Q 试用或点击下方弹种     ·     仍可按 1 / 2 / 3 选择一项强化"
			title = "新   " + title
		var b := Button.new()
		b.text = title
		b.custom_minimum_size = Vector2(230,57)
		b.add_theme_font_size_override("font_size",23)
		b.focus_mode = Control.FOCUS_NONE
		b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		b.tooltip_text = Shell.get_profile(gun,id).hint
		b.pressed.connect(_choose_ammo.bind(id))
		row.add_child(b)
		_ammo_buttons[id] = b
	_ammo_detail = Label.new()
	_ammo_detail.position = Vector2(0,997)
	_ammo_detail.size = Vector2(1920,43)
	_ammo_detail.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_ammo_detail.add_theme_font_size_override("font_size",23)
	_ammo_detail.add_theme_color_override("font_color",Color("a1e8dc"))
	add_child(_ammo_detail)
	_update_ammo_bar()


func _choose_ammo(id: String) -> void:
	if not choosing and Ammo.equip(id,_ammo_level):
		_update_ammo_bar()


func _update_ammo_bar() -> void:
	var active := Ammo.active()
	for id in _ammo_buttons:
		var b: Button = _ammo_buttons[id]
		var box := StyleBoxFlat.new()
		box.bg_color = Color("91e0cf") if id == active else Color("172e39")
		box.content_margin_left = 24
		box.content_margin_right = 24
		box.border_width_bottom = 3
		box.border_color = Color("91e0cf") if id == active else Color("446675")
		b.add_theme_stylebox_override("normal",box)
		b.add_theme_color_override("font_color",Color("0b222c") if id == active else Color("fff0d6"))
		var hover := box.duplicate() as StyleBoxFlat
		hover.border_color = Color("ffbe69")
		hover.bg_color = Color("385569")
		b.add_theme_stylebox_override("hover",hover)
	var ammo := Shell.current(Ammo.active_gun())
	_ammo_detail.text = "当前   %s     /     %s" % [Ammo.name_for(Ammo.active_gun(),active),ammo.hint]

func set_ability_upgrades(upgrades: Array[Dictionary]):
	if not card_container or upgrade_card_scene == null:
		return
	current_upgrades = upgrades
	var delay: float = 0.0
	var slot: int = 0
	for upgrade_data in upgrades:
		var card_instance = upgrade_card_scene.instantiate()
		slot += 1
		card_instance.slot = slot
		card_container.add_child(card_instance)
		card_instance.set_upgrade_data(upgrade_data)
		card_instance.play_in(delay)
		card_instance.selected.connect(on_upgrade_selected)
		card_instance.selection_started.connect(_lock_choice)
		delay += 0.08
	
	# 播放Roll按钮的进入动画（延迟到最后一个卡片之后）
	play_roll_button_in(delay)

func _lock_choice() -> void:
	choosing = true
	roll_button.disabled = true


func _unhandled_key_input(event: InputEvent) -> void:
	if choosing or not event is InputEventKey or not event.pressed or event.echo:
		return
	if event.keycode == KEY_Q and _ammo_level > 0:
		get_viewport().set_input_as_handled()
		Ammo.cycle(_ammo_level)
		_update_ammo_bar()
		return
	if event.keycode == KEY_R and not roll_button.disabled:
		get_viewport().set_input_as_handled()
		on_roll_pressed()
		return
	var slot: int = [KEY_1, KEY_2, KEY_3].find(event.keycode)
	if slot >= 0 and slot < card_container.get_child_count():
		get_viewport().set_input_as_handled()
		card_container.get_child(slot).select_card()


func play_roll_button_in(delay: float = 0):
	"""播放Roll按钮的进入动画"""
	if roll_button and roll_button.has_method("play_in"):
		roll_button.play_in(delay)

func update_roll_display():
	if roll_button:
		var roll_points = GameManager.roll_points
		if GameManager.debug_mode:
			roll_points = 9999
		roll_button.disabled = roll_points <= 0
		# 替换占位符 {r} 为实际的剩余次数
		roll_button.text = "R    刷新    × %d" % roll_points

func on_roll_pressed():
	if is_roll_busy or choosing or roll_button.disabled:
		return
	is_roll_busy = true
	get_tree().create_timer(ROLL_BUSY_TIME).timeout.connect(_clear_roll_busy)

	# 中断按钮当前动画，立即缩放为0
	if roll_button:
		var anim_player = roll_button.get_node_or_null("AnimationPlayer")
		if anim_player:
			anim_player.stop()
		roll_button.scale = Vector2.ZERO
		roll_button.modulate = Color.TRANSPARENT

	var roll_points = GameManager.roll_points
	if GameManager.debug_mode:
		roll_points = 9999
	
	if roll_points <= 0:
		update_roll_display()
		return
	
	# 消耗1个roll点
	if not GameManager.debug_mode:
		GameManager.roll_points -= 1
	
	# 清除当前卡片
	if card_container:
		for child in card_container.get_children():
			card_container.remove_child(child)
			child.queue_free()
	
	# 重新抽取升级
	if upgrade_manager:
		var new_upgrades = upgrade_manager.pick_upgrades()
		set_ability_upgrades(new_upgrades)
		update_roll_display()

func _clear_roll_busy():
	is_roll_busy = false

func on_upgrade_selected(upgrade: String):
	_lock_choice()
	upgrade_selected.emit(upgrade)
	$AnimationPlayer.play("out")
	await $AnimationPlayer.animation_finished
	if not GameManager.mission_resolved:
		get_tree().paused = false
	queue_free()
