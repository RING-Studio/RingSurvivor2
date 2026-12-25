extends Node
## 用空的 ../qa/<本次测试目录> 作为 APPDATA，再从项目根目录执行
## godot --headless --max-fps 60 res://tests/mission_flow.tscn -- --mission-flow

func _ready() -> void:
	# 胜利会触发游戏自身的两种存档。只允许在隔离目录中首次写入。
	var qa_root: String = ProjectSettings.globalize_path("res://").path_join("../qa").simplify_path()
	var data_dir: String = OS.get_user_data_dir().replace("\\", "/").simplify_path()
	if not OS.get_cmdline_user_args().has("--mission-flow") or not data_dir.begins_with(qa_root + "/"):
		_fail("需要 --mission-flow 和隔离目录，当前 user:// 为 " + data_dir)
		return
	if FileAccess.file_exists("user://autosave.json") or FileAccess.file_exists("user://game.save"):
		_fail("目录已有存档，请另用空目录 " + data_dir)
		return

	for entry: Dictionary in AbilityUpgradeData.entries:
		if not ResourceLoader.exists("res://Assets/Upgrades/%s.png" % entry.get("icon", entry["id"])):
			_fail("缺少升级图标 " + entry["id"])
			return
	var icon: Texture2D = AbilityUpgradeData.get_icon("mine")
	if icon == null or AbilityUpgradeData.get_icon("mine") != icon or AbilityUpgradeData.get_icon("invalid") != null:
		_fail("升级图标按需读取失败")
		return
	var tree: SceneTree = get_tree()
	await tree.process_frame
	reparent(tree.root)
	tree.create_timer(30.0).timeout.connect(_fail.bind("场景切换超时"))
	tree.change_scene_to_file("res://scenes/Levels/MainMenu.tscn")
	var menu: Node = await _scene("MainMenu")
	GameManager.day = 6
	GameManager.pollution = 1234
	GameManager.roll_points = 3
	var start: BaseButton = menu.get_node("PanelContainer/VBoxContainer/Start")
	start.button_up.emit()
	var camp: Node = await _scene("MilitaryCamp")
	if GameManager.day != 1 or GameManager.pollution != 7000 or GameManager.roll_points != 0:
		_fail("START 未重置新游戏")
		return

	# 预装 Lv2 地雷，打开再关闭任务地图，不应扣费或丢失配装。
	GameManager.pollution_energy = 1000
	GameManager.unlocked_parts["配件"].append("mine")
	GameManager.equip_part(0, "配件", "mine")
	GameManager.set_accessory_level(0, "mine", 2)
	camp.depart()
	var map: MissionMap = camp.get_node("MissionMap")
	map.close_button.pressed.emit()
	if map.visible:
		_fail("任务地图未关闭")
		return
	camp.depart()
	var cost: Dictionary = GameManager.get_total_sortie_cost()
	if not map.visible or GameManager.pollution_energy != 1000 or cost.get("pollution_energy") != 150:
		_fail("再次打开任务地图时配装、余额或费用异常")
		return
	var patrol: Button = map.map_container.get_node("Dest_patrol_zone")
	patrol.pressed.emit()
	if patrol.disabled or not map.detail_panel.visible or map.confirm_button.disabled:
		_fail("初始巡逻任务不可选")
		return
	map.confirm_button.pressed.emit()
	var level: Node = await _scene("LevelDesert")
	if (GameManager.current_mission_id != "recon_patrol" or GameManager.pollution_energy != 850
			or GameManager.current_upgrades.get("mine", {}).get("level") != 2):
		_fail("实际出击的任务、扣费或带入等级异常")
		return

	# 只快进目标系统，结算、存档与回营沿用正式关卡的信号和按钮。
	var objectives: ObjectiveManager = level.get_node("ObjectiveManager")
	objectives.report_progress("kill_30", 60)
	if not objectives.is_completed("kill_30") or not objectives.is_active("survive_patrol"):
		_fail("次要击杀目标未独立完成")
		return
	GameManager.collect_session_material("scarab_chitin", 2)
	level.get_node("ArenaTimeManager/Timer").timeout.emit()
	if GameManager.mission_resolved or tree.paused:
		_fail("旧计时器抢先结算，绕过目标和奖励")
		return
	objectives._process(600.0)
	var settlement: Dictionary = GameManager.get_last_settlement()
	if not tree.paused or not level.has_node("EndScreen") or settlement.get("result") != "victory":
		_fail("生存目标完成后未进入胜利界面")
		return
	var balance: int = GameManager.pollution_energy
	if (settlement.get("victory_bonus_pe") != 200 or settlement.get("total_obj_pe") != 100
			or balance != 850 + 200 + 100 + int(settlement.get("total_upgrade_energy_final", 0))):
		_fail("巡逻通关或次要目标奖励异常")
		return
	var resume: BaseButton = level.get_node("EndScreen").get_node("%ContinueButton")
	resume.pressed.emit()
	await _scene("MilitaryCamp")
	if (tree.paused or GameManager.get_mission_clear_count("recon_patrol") != 1
			or not FileAccess.file_exists("user://autosave.json")):
		_fail("回营后进度或自动存档异常")
		return

	GameManager.init_game()
	GlobalSaveData.load_game()
	if (GameManager.time_phase != 2 or GameManager.pollution != 6900
			or not GameManager.is_mission_unlocked("salvage_run")
			or "kill_30" not in GameManager.get_mission_completed_objectives("recon_patrol")):
		_fail("读档后时段、污染或任务进度异常")
		return
	if (GameManager.pollution_energy != balance or GameManager.materials.get("scarab_chitin") != 2
			or GameManager.get_brought_in_accessory_level(0, "mine") != 2):
		_fail("读档后能量、素材或配装异常")
		return
	# 直接进入其余七个正式任务，检查各自的胜负边界，不依赖随机刷怪。
	for mission_id: String in ["salvage_run", "containment", "extermination", "high_risk_sweep",
			"outpost_defense", "titan_hunt", "hive_assault"]:
		if not await _check_result(mission_id):
			_fail("结算条件或奖励错误 " + mission_id)
			return
	# 卸载最后的结算场景，等音频线程释放胜利音效后再退出。
	tree.paused = false
	tree.unload_current_scene()
	await tree.create_timer(0.25).timeout
	print("[mission_flow] PASS ", data_dir)
	tree.quit()


func _scene(expected: String) -> Node:
	var tree: SceneTree = get_tree()
	while not tree.current_scene or tree.current_scene.name != expected or Transitions.animation_player.is_playing():
		await tree.process_frame
	return tree.current_scene


func _fail(reason: String) -> void:
	push_error("[mission_flow] FAIL " + reason)
	get_tree().quit(1)


func _check_result(mission_id: String) -> bool:
	var tree: SceneTree = get_tree()
	tree.paused = false
	GameManager.init_game()
	GameManager.current_mission_id = mission_id
	var path: String = MissionData.get_mission(mission_id)["scene_path"]
	tree.change_scene_to_file(path)
	var level: Node = await _scene(path.get_file().get_basename())
	var goals: ObjectiveManager = level.get_node("ObjectiveManager")
	var clock: Node = level.get_node("ArenaTimeManager")
	clock.get_node("Timer").timeout.emit()
	if GameManager.mission_resolved:
		return false
	var result: String = "victory"
	var bonus: int = 0
	match mission_id:
		"salvage_run":
			goals.report_progress("collect_cores", 79)
			goals._process(601.0)
			if GameManager.mission_resolved or clock.get_time_elapsed() < 601.0:
				return false
			GameEvents.collectible_collected.emit("energy_core")
		"containment":
			goals._process(600.0)
		"extermination":
			goals.report_progress("kill_80", 149)
			goals._process(600.0)
			result = "defeat"
		"high_risk_sweep":
			goals.report_progress("kill_120", 200)
		"outpost_defense":
			if level._outpost.global_position.distance_to(level.get_node("Entities/Player").global_position) > 200.0:
				return false
			for hazard in level.get_node("HazardZones").get_children():
				if hazard.global_position.distance_to(level._outpost.global_position) <= hazard.get_node("CollisionShape2D").shape.radius:
					return false
			level._outpost.take_damage(75.0)
			goals._process(600.0)
			bonus = 250
		"titan_hunt", "hive_assault":
			goals._process(601.0)
			if GameManager.mission_resolved:
				return false
			level.get_node("Entities/Player").position = Vector2(3800, 2700)
			for i: int in 5:
				await tree.physics_frame
			var boss: Node = tree.get_first_node_in_group("fixed_enemy")
			if not boss:
				return false
			boss.get_node("HealthComponent").damage(1000000.0)
			await tree.process_frame
			await tree.process_frame
			if mission_id == "titan_hunt":
				bonus = 300
	var settlement: Dictionary = GameManager.get_last_settlement()
	return (tree.paused and goals.is_finished() and settlement.get("result") == result
			and settlement.get("total_obj_pe") == bonus)
