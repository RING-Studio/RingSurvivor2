extends CanvasLayer
## 标题和战斗共用。试玩图纸、音量和通关记录独立于本篇。
const FRONT = "res://demo/demo.tscn"
const PATROL = "res://demo/patrol.tscn"
const SAVE = "user://water_demo.cfg"
const COVER = preload("res://demo/art/crossing.png")
const PUMP = preload("res://demo/art/pump_house.png")
const Board = preload("res://demo/dispatch_board.gd")
const TRAINING = "res://demo/training.tscn"
const Research = preload("res://demo/research.gd")
const Blueprint = preload("res://demo/loadout.gd")
const Ammo = preload("res://demo/ammunition.gd")
const ShellProfile = preload("res://scenes/ability/shell_profile.gd")

const TYPE = preload("res://Assets/Fonts/ChillRoundM.ttf")
const INK = Color("0a1a23")
const GOLD = Color("ffbe69")
const CREAM = Color("fff0cb")
const MINT = Color("85dbce")
const MUTED = Color("b8c5c1")

var page: String = ""
var config = ConfigFile.new()
var sheet: Control
var buttons: Array[Button] = []
var audio = AudioStreamPlayer.new()
var battle: Node
var level_name: String
var volume_text: Label
var training_id := ""
var from_camp := false


func _ready() -> void:
	DebugConsole.set_process_input(false)
	TranslationServer.set_locale("zh_CN")
	if FileAccess.file_exists(SAVE):
		config.load(SAVE)
	_set_volume(config.get_value("audio", "master", 70))
	add_child(audio)
	DialogueManager.got_dialogue.connect(_on_dialogue_line)
	if get_parent() is BaseLevel:
		battle = get_parent()
		training_id = GameManager.get_meta("training_id","")
		var setup := GameManager.get_vehicle_config(GameManager.current_vehicle)
		level_name = JsonManager.get_category_by_id("车辆类型", setup["车辆类型"]).Name + "  /  " + JsonManager.get_category_by_id("主武器类型", setup["主武器类型"]).Name
		page = "drive"
		return
	get_tree().paused = false
	var dest: String = GameManager.get_meta("water_page", "title")
	if GameManager.has_meta("water_page"):
		GameManager.remove_meta("water_page")
	match dest:
		"ending": _story.call_deferred(true)
		"camp": _camp()
		"missions": _missions()
		"research": _research()
		"drive","fire","patrol": _launch.call_deferred(dest)
		"prepare": _prepare()
		_: _title()


func _input(event: InputEvent) -> void:
	if not event is InputEventKey or event.echo or not event.pressed:
		return
	# 结算页按 Esc 会切换场景，返回时当前节点已经不在树中。
	var viewport := get_viewport()
	if event.keycode == KEY_F11:
		_window()
	elif event.keycode == KEY_ESCAPE and page != "story":
		match page:
			"drive":
				if not get_tree().paused:
					_pause()
			"pause": _resume()
			"settings": _back()
			"camp": _title()
			"research","missions","training_result":
				if battle: _leave("camp")
				else: _camp()
			"prepare": sheet.cancel()
			"credits": _title()
	elif event.keycode == KEY_Q and page in ["drive", "pause"]:
		if page == "drive" and get_tree().paused:
			return
		Ammo.cycle(battle.get_node("ExperienceManager").current_level)
		if page == "pause":
			_pause()
	elif page in ["camp","missions"] and event.keycode in [KEY_UP,KEY_DOWN,KEY_LEFT,KEY_RIGHT]:
		sheet.move_selection(-1 if event.keycode in [KEY_UP,KEY_LEFT] else 1)
	elif page == "prepare" and event.keycode == KEY_SPACE and sheet.slot < 0:
		sheet.start()
	elif event.keycode in [KEY_UP, KEY_DOWN] and buttons.size() > 0:
		var index: int = buttons.find(get_viewport().gui_get_focus_owner())
		buttons[posmod(index + (1 if event.keycode == KEY_DOWN else -1), buttons.size())].grab_focus()
	else:
		return
	viewport.set_input_as_handled()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and page == "drive" and not get_tree().paused:
		# 系统通知在场景树遍历中传播，遍历结束前不能挂入菜单。
		_pause_on_focus_loss.call_deferred()


func _pause_on_focus_loss() -> void:
	if is_inside_tree() and page == "drive" and not get_tree().paused:
		_pause()


func _clear(next: String) -> void:
	page = next
	buttons.clear()
	if sheet:
		sheet.hide()
		sheet.queue_free()
		sheet = null


func _paper(next: String, width: int = 0) -> void:
	_clear(next)
	sheet = Control.new()
	add_child(sheet)
	sheet.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if battle == null:
		var picture = TextureRect.new()
		picture.texture = COVER if page != "credits" else PUMP
		picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		picture.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		sheet.add_child(picture)
		picture.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	else:
		_rect(0, 0, 1920, 1080, Color("09142090"))
	if width > 0:
		_rect(0, 0, width, 1080, Color("0a1923ef"))
		_rect(width, 0, 3, 1080, Color("dfae67"))
		for i in 24:
			_rect(width - (23 if i % 4 == 0 else 10), 79 + i * 40, 23 if i % 4 == 0 else 10, 2, Color("967c56"))
	_text("R I N G   S T U D I O     /     试玩版   06a", 108, 988, 21, MUTED)
	_rect(1628, 980, 167, 48, Color("0a1923c0"))
	_text("F11    全屏", 1655, 989, 22, CREAM)


func _rect(x: int, y: int, w: int, h: int, color: Color) -> void:
	var bar = ColorRect.new()
	bar.position = Vector2(x, y)
	bar.size = Vector2(w, h)
	bar.color = color
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sheet.add_child(bar)


func _text(value: String, x: int, y: int, pts: int, color: Color = CREAM, heavy: bool = false) -> Label:
	var label = Label.new()
	label.text = value
	label.position = Vector2(x, y)
	var font = FontVariation.new()
	font.base_font = TYPE
	if heavy:
		font.variation_embolden = 0.65
		font.variation_transform = Transform2D(Vector2(1, 0), Vector2(-0.105, 1), Vector2.ZERO)
	label.add_theme_font_override("font", font)
	label.add_theme_color_override("font_color", color)
	label.add_theme_font_size_override("font_size", pts)
	label.add_theme_constant_override("shadow_offset_y", 2)
	label.add_theme_color_override("font_shadow_color", Color("051318bb"))
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sheet.add_child(label)
	return label


func _heading(tag: String, heading: String) -> void:
	_rect(110, 115, 56, 5, MINT)
	_text(tag, 188, 96, 26, MINT)
	_text(heading, 102, 154, 74, CREAM, true)


func _button(value: String, y: int, action: Callable, width: int = 440) -> Button:
	var button = Button.new()
	button.text = value
	button.clip_text = true
	button.position = Vector2(108, y)
	button.custom_minimum_size = Vector2(width, 72)
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.add_theme_font_override("font", TYPE)
	button.add_theme_font_size_override("font_size", 31)
	for state: String in ["normal", "hover", "focus", "pressed", "hover_pressed", "disabled"]:
		var active: bool = state != "normal"
		var box = StyleBoxFlat.new()
		box.bg_color = (MINT if state == "pressed" else GOLD) if active else Color("102530cf")
		box.border_width_left = 5
		box.border_color = CREAM if active else Color("5c8986")
		box.content_margin_left = 28
		box.skew = Vector2(0.09, 0)
		button.add_theme_stylebox_override(state, box)
		var key: String = "font_color" if not active else "font_" + state + "_color"
		button.add_theme_color_override(key, INK if active else CREAM)
	button.mouse_entered.connect(button.grab_focus)
	button.size = Vector2(width, 72)
	button.pressed.connect(_act.bind(action))
	sheet.add_child(button)
	buttons.append(button)
	if buttons.size() == 1:
		button.grab_focus()
	return button


func _act(action: Callable) -> void:
	audio.stream = preload("res://Assets/audio/click2.ogg")
	audio.volume_db = -10.0
	audio.play()
	action.call()


func _title() -> void:
	_paper("title")
	_rect(110, 199, 65, 5, MINT)
	_text("水 源 镇     /     野 外 巡 逻", 198, 182, 26, MINT)
	_text("十分钟的水", 92, 235, 113, CREAM, true)
	_text("泵一响，整条公路上的虫子都听得见。", 110, 407, 29, GOLD)
	_button("进入营地", 553, _camp)
	_button("选择关卡", 644, _missions)
	_button("设置", 735, _settings)
	_button("退出游戏", 826, _exit_demo)
	if config.get_value("patrol", "clear", false):
		_button("重读结尾", 462, _story.bind(true))
		_text("最高击杀  %d" % config.get_value("patrol", "best", 0), 475, 988, 21, MINT)


func _exit_demo() -> void:
	audio.stop()
	get_tree().quit()


func _on_dialogue_line(line: DialogueLine) -> void:
	if page != "story" or line.text != "铛。" or AudioServer.get_driver_name() == "Dummy":
		return
	# 松开提梁。用三个非整数倍的泛音模拟空铁桶，余音跟到片尾。
	var samples = PackedByteArray()
	samples.resize(22050 * 3)
	for i in 33075:
		var t: float = i / 22050.0
		var phase: float = TAU * t
		var tone = 0.38 * sin(375 * phase) + 0.28 * sin(794 * phase) + 0.21 * sin(1440 * phase) * exp(-6 * t)
		samples.encode_s16(i * 2, roundi(tone * 26000 * exp(-3.9 * t)))
	var wav = AudioStreamWAV.new()
	wav.mix_rate = 22050
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.data = samples
	audio.volume_db = -6.0
	audio.stream = wav
	audio.play()


func _story(ending: bool) -> void:
	_clear("story")
	DialogueRunner.start(load("res://DialogueData/WaterTest.dialogue"), "after_patrol" if ending else "before_patrol", {
		"mode": "fullscreen", "bg_texture": PUMP
	})
	await DialogueRunner.dialogue_ended
	if ending:
		_credits()
	else:
		_drive(_blueprint(),"patrol")


func _blueprint():
	var kit := Blueprint.new()
	kit.restore(config.get_value("workshop","blueprint",{}))
	kit.bonuses = Research.bonuses(config)
	return kit


func _camp() -> void:
	_open_board(false)


func _missions() -> void:
	_open_board(true)


func _open_board(missions: bool) -> void:
	_clear("missions" if missions else "camp")
	var board := Board.new()
	sheet = board
	add_child(board)
	board.activate.connect(_visit)
	board.open(config,_blueprint(),missions)


func _visit(id: String) -> void:
	match id:
		"missions": _act(_missions)
		"prepare": _act(_prepare)
		"research": _act(_research)
		"settings": _act(_settings)
		"title": _act(_title)
		"camp": _act(_camp)
		"drive","fire","patrol": _act(_launch.bind(id))


func _launch(id: String) -> void:
	if id == "patrol":
		_story(false)
	elif id in ["drive","fire"]:
		_drive(_blueprint(),id)


func _research() -> void:
	_clear("research")
	var desk = load("res://demo/research_ui.gd").new()
	sheet = desk
	add_child(desk)
	desk.back.connect(_camp)
	desk.changed.connect(_save)
	desk.open(config)


func _save() -> void:
	var err := config.save(SAVE)
	if err != OK:
		push_error("无法保存营地记录 " + error_string(err))


func _store_kit(kit) -> void:
	config.set_value("workshop","blueprint",kit.as_config())
	_save()
	_camp()


func _prepare() -> void:
	_clear("prepare")
	var workshop := preload("res://demo/workshop.gd").new()
	sheet = workshop
	add_child(workshop)
	workshop.back.connect(_camp)
	workshop.store_plan.connect(_store_kit)
	workshop.launch.connect(_select_after_workshop)
	workshop.kit.bonuses = Research.bonuses(config)
	workshop.open(config.get_value("workshop", "blueprint", {}))


func _select_after_workshop(kit) -> void:
	config.set_value("workshop","blueprint",kit.as_config())
	_save()
	_missions()


func _drive(kit, id: String) -> void:
	if not kit.deploy():
		_prepare()
		return
	if id != "patrol":
		GameManager.set_meta("training_id",id)
	config.set_value("workshop","blueprint",kit.as_config())
	_save()
	_clear("loading")
	get_tree().change_scene_to_file(PATROL if id == "patrol" else TRAINING)


func _leave(dest: String) -> void:
	_clear("loading")
	GameManager.set_meta("water_page", dest)
	get_tree().paused = false
	get_tree().change_scene_to_file(FRONT)


func _pause() -> void:
	get_tree().paused = true
	_paper("pause", 824)
	var practice := not training_id.is_empty()
	_heading(("训练暂停    /    " if practice else "巡逻暂停    /    ") + level_name, "停车检查")
	_text("W 加速     A / D 转向     S 刹车后倒车     W + S 刹停", 110, 313, 26, MINT)
	if practice:
		_text("训练不限时。跟随青色标记，右下方可以查看弹种和装填。",110,367,23)
		_text("Q 换弹    1 / 2 / 3 选牌    Esc 继续",110,419,24)
	else:
		_text("M 展开地图。避开毒区，把追兵引入炮击圈后及时驶离。", 110, 367, 23)
		_text("Q 换弹    1 / 2 / 3 选牌    R 刷新    空格抢修    Esc 继续", 110, 419, 24)
	_button("继续训练" if practice else "继续巡逻", 518, _resume)
	_button("设置", 609, _settings)
	_button("放弃本局，返回营地", 700, _leave.bind("camp"))
	_inspect()


func _resume() -> void:
	_clear("drive")
	get_tree().paused = false


func _settings() -> void:
	from_camp = page == "camp"
	_paper("settings", 775)
	_heading("音量与显示", "设置")
	_text("游戏音量", 110, 332, 33)
	volume_text = _text("", 545, 332, 33, MINT)
	_set_volume(config.get_value("audio", "master", 70))
	_button("提高音量    + 10", 427, _adjust.bind(10))
	_button("降低音量    − 10", 518, _adjust.bind(-10))
	_button("切换全屏    F11", 609, _window)
	_button("返回", 700, _back)


func _back() -> void:
	if battle:
		_pause()
	elif from_camp:
		_camp()
	else:
		_title()


func _window() -> void:
	var window = get_window()
	window.mode = Window.MODE_WINDOWED if window.mode == Window.MODE_FULLSCREEN else Window.MODE_FULLSCREEN


func _adjust(step: int) -> void:
	_set_volume(clampi(config.get_value("audio", "master", 70) + step, 0, 100))
	config.save(SAVE)


func _set_volume(amount: int) -> void:
	config.set_value("audio", "master", amount)
	AudioServer.set_bus_mute(0, amount == 0)
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(0.01, amount * 0.01)))
	if is_instance_valid(volume_text):
		volume_text.text = "%d %%" % amount


func show_training_result(won: bool) -> void:
	if page == "training_result":
		return
	get_tree().paused = true
	var first := training_id == "drive"
	var reward := Research.complete_training(config,training_id) if won else 0
	if reward > 0:
		_save()
	_paper("training_result",920)
	_heading("训练记录    /    " + ("桥头试车" if first else "靶场来客"),"训练完成" if won else "训练中断")
	_text("机械师",110,305,27,MINT)
	var note := "「车稳稳停在线里。现在去靶场试试炮。」" if first else "「看清这身厚甲了吧？下回出发前，记得看一眼穿深。」"
	if not won:
		note = "「慢慢来。先练一遍，车修好了再开。」"
	_text(note,110,360,33)
	_rect(110,438,680,2,Color("59716d"))
	var tip := "首通入库    +%d 污染能量" % reward if reward else ("已领取首通奖励" if won else "本次练习未消耗营地物资")
	_text(tip,110,485,30,GOLD)
	_text("现有污染能量   %d     /     基础科技每项 20 能量起" % Research.wallet(config).pollution_energy,110,543,24,MINT)
	_training_report(first,won)
	if won:
		_button("下一关    " + ("靶场来客" if first else "十分钟的水"),601,_leave.bind("fire" if first else "patrol"),520)
		_button("回营研究",690,_leave.bind("research"),520)
	else:
		_button("重新训练",601,_leave.bind(training_id),520)
		_button("车辆改装",690,_leave.bind("prepare"),520)
	_button("选择关卡",779,_leave.bind("missions"),520)
	_button("返回营地",868,_leave.bind("camp"),520)
	audio.stream = preload("res://Assets/audio/jingles_victory.ogg") if won else preload("res://Assets/audio/jingles_defeat.ogg")
	audio.volume_db = -8
	audio.play()


func _training_report(first: bool, won: bool) -> void:
	var index := 0 if first else 1
	var seconds := int(battle.objective_manager.get_time_elapsed())
	_rect(1102,169,677,762,Color("07121880"))
	_rect(1090,157,677,762,Color("f3e2bf"))
	_rect(1090,157,677,10,Color("397974"))
	_paper_text("水源镇    /    训练记录     0%d" % (index+1),1124,194,29)
	_paper_text("通过" if won else "待补训",1620,194,29)
	var photo := TextureRect.new()
	var picture := AtlasTexture.new()
	picture.atlas = Board.ROUTES
	picture.region = Board.artwork(index)
	photo.texture = picture
	photo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	photo.size = Vector2(611,463)
	photo.position = Vector2(1123,264)
	sheet.add_child(photo)
	_paper_text(level_name,1125,750,32)
	_rect(1125,809,605,2,Color("aa9475"))
	var score := "通过旗门并停稳" if first else "清场   %d / %d" % [battle.patrol_kills,battle.FIRE_COUNT]
	_paper_text("用时   %02d:%02d          %s" % [seconds/60,seconds%60,score],1125,839,27)


func show_result(won: bool) -> void:
	if page == "result":
		return
	var settlement := GameManager.get_last_settlement()
	var gain := Research.settle(config, settlement)
	var car: Node = battle.get_node_or_null("Entities/Player")
	var elapsed: int = mini(600, int(battle.objective_manager.get_time_elapsed()))
	for hud in ["CanvasLayer", "ObjectiveHUDLayer", "ArenaTimeUI"]:
		battle.get_node(hud).hide()
	_paper("result", 900)
	_heading("巡逻记录    /    " + level_name, "试泵完成" if won else "试泵中断")
	_text("军需官", 110, 298, 26, MINT)
	_text("「同一个泵号，怎么打了两张单子？」" if won else "「关泵。表上写『中断』，别填零。」", 110, 352, 35)
	_rect(110, 449, 654, 2, Color("6b766c"))
	_text("巡逻  %02d:%02d      击杀  %d      等级  %d" % [elapsed / 60, elapsed % 60, battle.patrol_kills, battle.get_node("ExperienceManager").current_level], 110, 491, 31, GOLD)
	if car:
		_text("有效撞击  %d      撞毁  %d      撞击伤害  %d" % [car.ram_hits, car.ram_kills, roundi(car.ram_damage)], 110, 553, 28)
		if car.armor_hits > 0:
			_text("装甲受击  %d      被击穿  %d      未穿  %d" % [car.armor_hits, car.armor_pierced, car.armor_hits-car.armor_pierced], 110, 606, 26, MINT)
	_text("入库    污染能量 +%d     甲壳 +%d     废金属 +%d" % [gain.get("pollution_energy",0),gain.get("scarab_chitin",0),gain.get("scrap_metal",0)], 110, 658, 25, GOLD)
	if won:
		_ticket(215, "水源镇     /     试泵记录", "实测水量      0 升", "试泵时长     10 分钟")
		_ticket(546, "拜拉达市立花园     /     回单", "供水量      900 升", "收讫人      ______________")
		config.set_value("patrol", "clear", true)
	elif not config.get_value("patrol", "clear", false):
		_note()
	config.set_value("patrol", "best", maxi(config.get_value("patrol", "best", 0), battle.patrol_kills))
	_save()
	_button("回泵房看单子" if won else "返回营地", 743, _leave.bind("ending" if won else "camp"))
	_button("返回营地" if won else "车辆改装", 836, _leave.bind("camp" if won else "prepare"))
	var reward := int(settlement.get("victory_bonus_pe",0)) + int(settlement.get("total_obj_pe",0))
	_text("全部回收，含任务奖励 %d 能量" % reward if won else "本次回收 %d%%，每坚守 1 分钟多带回 3%%" % roundi(settlement.keep_ratio*100),110,936,22,MINT)
	audio.stream = preload("res://Assets/audio/jingles_victory.ogg") if won else preload("res://Assets/audio/jingles_defeat.ogg")
	audio.volume_db = -6.0
	audio.play()


func _ticket(y: int, title: String, amount: String, footer: String) -> void:
	_rect(1118, y + 10, 602, 270, Color("09162370"))
	_rect(1108, y, 602, 270, Color("f1dfb9"))
	_rect(1108, y, 602, 9, Color("397974"))
	_paper_text(title, 1152, y + 33, 27)
	for i in 31:
		_rect(1152 + 17 * i, y + 89, 10, 2, Color("968365"))
	_paper_text(amount, 1152, y + 118, 44)
	_paper_text(footer, 1152, y + 201, 26)


func _paper_text(content: String, x: int, y: int, pts: int) -> void:
	var line = _text(content, x, y, pts, INK)
	line.add_theme_color_override("font_shadow_color", Color.TRANSPARENT)


func _note() -> void:
	_rect(1060, 246, 702, 599, Color("09162370"))
	_rect(1050, 236, 702, 599, Color("f1dfb9"))
	_rect(1050, 236, 702, 9, Color("397974"))
	_paper_text("致下一班巡逻车", 1102, 287, 38)
	_rect(1102, 361, 592, 2, Color("968365"))
	var lines = [
		"有人问，既然一滴水也没出来，",
		"写个零不就完了？",
		"我上回就是这么填的。等了两天，退件。",
		"这回记「中断」，下个班还能接着申请试泵。",
		"车钥匙挂在老地方。布条给我留着，",
		"今晚还得挪桶。"
	]
	for i in lines.size():
		_paper_text(lines[i], 1102, 397 + 51 * i, 28)
	_paper_text("—— 军需官", 1488, 745, 30)


func _credits() -> void:
	_paper("credits", 773)
	_heading("水源镇    /    巡逻结束", "十分钟的水")
	_text("实测水量", 110, 318, 28, MINT)
	_text("水源镇       0 升", 110, 368, 43)
	_text("应急供水    一车", 110, 442, 43)
	_rect(110, 544, 510, 2, Color("6b766c"))
	_text("感谢试玩。", 110, 596, 29, GOLD)
	_button("返回标题", 714, _title)
	_button("返回营地", 805, _camp)

func _inspect() -> void:
	var setup := GameManager.get_vehicle_config(GameManager.current_vehicle)
	var armor := GameManager.get_vehicle_profile()
	var shell := ShellProfile.current(Ammo.active_gun())
	var car: Node = battle.get_node("Entities/Player")
	# 场景刚切入就失焦时，车辆可能还没装好主炮。
	var depth_mod := 0
	for ability in car.abilities.get_children():
		if "_depth_bonus" in ability:
			depth_mod = int(ability._depth_bonus)
			break
	_rect(910, 82, 937, 909, Color("0b1c26f9"))
	_rect(910, 82, 937, 6, MINT)
	_text("出击图纸    /    " + level_name + ("    ·    两栖化" if setup.get("两栖化",false) else ""), 960, 125, 33, GOLD)
	_text("装甲  %d mm    覆甲  %d%%     %s    穿深  %d mm" % [armor.armor_mm,roundi(armor.coverage*100),Ammo.name_for(Ammo.active_gun(),shell.id),ShellProfile.depth_mm(shell,depth_mod)], 960, 202, 26)
	_text("受击  %d      被击穿  %d      撞毁  %d" % [car.armor_hits, car.armor_pierced, car.ram_kills], 960, 255, 25, MINT)
	_rect(960, 321, 828, 2, Color("36545d"))
	_text("随车配件", 960, 350, 27, GOLD)
	_text("本局强化与新增配件", 960, 520, 27, GOLD)
	var brought: Array = setup["配件"]
	if brought.is_empty():
		_text("空载", 960, 410, 25, MUTED)
	var acquired := []
	for id in GameManager.current_upgrades:
		if GameManager.current_upgrades[id].level > 0 and id not in brought:
			acquired.append(id)
	var scroll := ScrollContainer.new()
	scroll.position = Vector2(955,574)
	scroll.size = Vector2(857,372)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sheet.add_child(scroll)
	var list := Control.new()
	list.custom_minimum_size = Vector2(808,ceilf(acquired.size()/2.0) * 55.0)
	scroll.add_child(list)
	for items in [brought,acquired]:
		var startup: bool = is_same(items,brought)
		for i in items.size():
			var id: String = items[i]
			var entry = AbilityUpgradeData.get_entry(id)
			if not entry:
				continue
			var x: int = (i%2)*420 + (960 if startup else 5)
			var y: int = (i/2)*55 + (403 if startup else 0)
			var icon := TextureRect.new()
			icon.texture = AbilityUpgradeData.get_icon(id)
			icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			icon.position = Vector2(x,y)
			icon.size = Vector2(45,45)
			var line := _text("%s   Lv.%d" % [entry.name,GameManager.current_upgrades[id].level], x+60, y+4, 23)
			if startup:
				sheet.add_child(icon)
			else:
				line.reparent(list,false)
				list.add_child(icon)
	if acquired.is_empty():
		_text("升级后在这里查看本局获得的强化。", 960, 588, 24, MUTED)
