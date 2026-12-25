extends "res://scenes/Levels/LevelDesert/level_desert.gd"
## 使用正式巡逻关卡和任务判定。试玩不写入本篇的军营存档。

func _ready() -> void:
	super()
	var engine = preload("res://demo/engine.gd").new()
	engine.motion = _get_player().velocity_component
	add_child(engine)
	# Player 在首帧读取本篇配装，等基础贴图初始化后再装炮塔。
	await get_tree().process_frame
	var player := _get_player()
	var setup := GameManager.get_vehicle_config(GameManager.current_vehicle)
	var mount := preload("res://demo/mount.gd").new()
	player.get_node("Visuals").add_child(mount)
	mount.assemble(player.get_node("Visuals/Sprite2D"),
		mount.Kit.HULLS.find(setup["车辆类型"]), mount.Kit.GUNS.find(setup["主武器类型"]), true)
	var hud := preload("res://demo/armament_hud.gd").new()
	hud.car = player
	$CanvasLayer.add_child(hud)
	var strike: Node
	if not ("waypoint" in self):
		strike = preload("res://demo/patrol_strike.gd").new()
		strike.car = player
		add_child(strike)
	var radar := preload("res://demo/minimap.gd").new()
	radar.level = self
	radar.car = player
	radar.strike = strike
	$CanvasLayer.add_child(radar)


func _on_victory() -> void:
	_finish(true)


func _on_player_died() -> void:
	GameManager.session_player_died = true
	_finish(false)


func _on_defeat() -> void:
	_finish(false)


func _finish(won: bool) -> void:
	if not GameManager.apply_mission_result("victory" if won else "defeat", objective_manager.get_completed_secondary_ids(), _get_victory_bonus() if won else {}, _get_objective_rewards() if won else {}):
		return
	get_tree().paused = true
	$Dispatch.show_result(won)


func _unhandled_input(_event: InputEvent) -> void:
	# 试玩暂停键由 Dispatch 统一处理。
	pass
