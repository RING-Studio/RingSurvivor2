extends Node
## godot --headless --fixed-fps 60 res://tests/water_story.tscn
## 只在内存里设定章节进度，实际进入军营、打开对白、读完两个选项。

var _failed: bool = false
var _camp: Node
var _capture: bool
var _outcomes: Array[bool] = []

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_capture = OS.get_cmdline_user_args().has("capture")
	await get_tree().process_frame
	reparent(get_tree().root)
	GameManager.init_game()
	for stage: int in 3:
		if stage > 0:
			GameManager.record_mission_clear("recon_patrol" if stage == 1 else "salvage_run")
		get_tree().change_scene_to_file("res://scenes/Levels/MilitaryCamp/MilitaryCamp.tscn")
		await get_tree().scene_changed
		_camp = get_tree().current_scene
		await get_tree().create_timer(1.2).timeout
		var expected: String = ["before_patrol", "after_patrol", "after_salvage"][stage]
		_check(_camp.get_water_story_title() == expected, "进度与剧本不一致")
		_check(_camp.get_node("CampStory/ReplayButton").visible == (stage > 0), "回顾状态")
		if stage == 0:
			_camp.play_water_story(1)
			_check(not DialogueRunner.is_active(), "剧透")
		await _picture("camp_%d" % stage)
		var previous: Dictionary = GameManager.npc_dialogues.duplicate()
		if stage == 0:
			await _check_skip_and_input()
		var story: String = await _read_story(0)
		if stage == 0:
			_check(story.contains("那行小字归我印"), "缺少试泵申请")
		if stage == 1:
			_check(story.contains("借厕所") and not story.contains("树苗") and story.contains("铛"), "水车分支")
			var second: String = await _read_story(1)
			_check(second.contains("树苗") and not second.contains("借厕所") and second.contains("铛"), "花匠分支")
			var skipped: String = await _read_story(-1)
			_check(not skipped.contains("树苗") and not skipped.contains("借厕所"), "选择时跳过不应进入任一回答")
		if stage == 2:
			_check(story.contains("这盒螺丝"), "工坊段落未闭合")
			var first: String = await _read_story(0, 0)
			_check(first.contains("那行小字归我印"), "回顾第一场")
		_check(GameManager.npc_dialogues == previous, "故事消耗了日常索引")
		_check(not get_tree().paused and _camp.player.is_physics_processing(), "未恢复军营交互")
		if _failed:
			break
	if not _failed:
		await _check_npc_progress()
	print("[water_story] ", "FAIL" if _failed else "PASS")
	get_tree().quit(1 if _failed else 0)


func _read_story(choice: int, replay: int = -1) -> String:
	if replay == -1:
		_camp.get_node("CampStory/StoryButton").pressed.emit()
	else:
		_camp.get_node("CampStory/ReplayButton").get_popup().id_pressed.emit(replay)
	_check(DialogueRunner.is_active() and not _camp.get_node("CampStory").visible, "入口未生效")
	_watch_outcome()
	var text: String = ""
	var last_line: DialogueLine
	for i in 600:
		await get_tree().process_frame
		if not DialogueRunner.is_active():
			break
		var balloon: Node = DialogueRunner._balloon
		if not is_instance_valid(balloon) or not balloon.dialogue_line:
			continue
		if balloon.dialogue_label.is_typing:
			balloon.dialogue_label.skip_typing()
			continue
		var line: DialogueLine = balloon.dialogue_line
		if line == last_line:
			continue
		var room: float = balloon.get_node("Balloon/Frame/Rule").global_position.y - balloon.dialogue_label.global_position.y
		_check(balloon.dialogue_label.get_content_height() <= room, "正文压住操作提示 " + line.text)
		if balloon.responses_menu.visible and line.responses.size() > 0:
			last_line = line
			_check(line.responses.size() == 2, "缺少剧情分支")
			await get_tree().process_frame
			var items: Array = balloon.responses_menu.get_menu_items()
			_check(items.size() == 2 and items[0].has_focus(), "第一项未聚焦")
			_check(not items[1].get_global_rect().intersects(balloon.get_node("Balloon/Frame").get_global_rect()), "选项遮挡正文")
			await _picture("choice")
			if choice < 0:
				_key(KEY_ESCAPE)
			elif choice == 0:
				_click(items[0].get_global_rect().get_center())
			else:
				_key(KEY_DOWN)
				_check(items[1].has_focus(), "方向键未切换选项")
				_key(KEY_ENTER)
		elif balloon.is_waiting_for_input:
			last_line = line
			text += line.text
			if line.text.contains("半条街"):
				await _picture("bucket")
			balloon.next(line.next_id)
	_check(not DialogueRunner.is_active() and _camp.get_node("CampStory").visible, "对白超时或未恢复军营")
	_check(_outcomes == [choice < 0], "结束状态错误或未严格通知一次")
	print("[story] ", _camp.get_water_story_title(), " branch=", choice, " replay=", replay, " chars=", text.length())
	await get_tree().process_frame
	return text


func _watch_outcome() -> void:
	_outcomes.clear()
	DialogueRunner._balloon.finished.connect(func(skipped: bool): _outcomes.append(skipped))


func _key(code: Key) -> void:
	for pressed in [true, false]:
		var event: InputEventKey = InputEventKey.new()
		event.keycode = code
		event.pressed = pressed
		get_viewport().push_input(event, true)


func _click(point: Vector2) -> void:
	var move: InputEventMouseMotion = InputEventMouseMotion.new()
	move.position = point
	get_viewport().push_input(move, true)
	for pressed in [true, false]:
		var event: InputEventMouseButton = InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = point
		event.pressed = pressed
		get_viewport().push_input(event, true)


func _check_skip_and_input() -> void:
	for by_mouse in [false, true]:
		_camp.play_water_story()
		_watch_outcome()
		await get_tree().process_frame
		await get_tree().process_frame
		var balloon: Node = DialogueRunner._balloon
		var first: DialogueLine = balloon.dialogue_line
		_check(balloon.dialogue_label.is_typing, "新场景未开始打字")
		if by_mouse:
			_click(balloon.get_node("%SkipStory").get_global_rect().get_center())
		else:
			_key(KEY_ENTER)
			_check(balloon.is_waiting_for_input and balloon.dialogue_line == first, "首次回车应补全当前句")
			_click(balloon.dialogue_label.get_global_rect().get_center())
			_check(balloon.dialogue_line != first, "点击正文未继续")
			_key(KEY_ESCAPE)
		await get_tree().process_frame
		await get_tree().process_frame
		_check(_outcomes == [true], "跳过必须且仅通知一次")
		_check(not DialogueRunner.is_active() and not get_tree().paused, "跳过后仍在暂停")
		if _failed:
			break


func _check_npc_progress() -> void:
	var previous: int = GameManager.get_npc_dialogue_index("npc_mechanic")
	_camp.npc()
	_watch_outcome()
	await get_tree().process_frame
	await get_tree().process_frame
	var balloon: Node = DialogueRunner._balloon
	_check(not balloon.get_node("%SkipStory").visible, "日常对话不应显示剧情跳过按钮")
	_check(balloon.character_label.text == "机械师" and not balloon.dialogue_line.text.begins_with("机械师"), "日常对话发言人识别错误")
	balloon.skip_story()
	_check(DialogueRunner.is_active() and _outcomes.is_empty(), "日常对话不能被整段跳过")
	for i in 60:
		if not DialogueRunner.is_active():
			break
		_key(KEY_ENTER)
		await get_tree().process_frame
	_check(_outcomes == [false] and GameManager.get_npc_dialogue_index("npc_mechanic") == previous + 1, "日常对话索引应只推进一次")


func _picture(label: String) -> void:
	if _capture:
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("user://" + label + ".png")


func _check(ok: bool, reason: String) -> void:
	if not ok:
		push_error(reason)
		_failed = true
