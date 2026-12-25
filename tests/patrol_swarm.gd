extends SceneTree
## godot --headless --fixed-fps 60 --script res://tests/patrol_swarm.gd
## 只快进首巡目标时钟，手动推进刷怪节拍。不代表实战通关。图形模式追加 -- --capture。

var _failed: bool = false
var _manager: Node
var _player: Node2D
var _clock: Node
var _radio: Control


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	seed(1702)
	root.get_node("GameManager").current_mission_id = "recon_patrol"
	change_scene_to_file("res://scenes/Levels/LevelDesert/LevelDesert.tscn")
	await scene_changed
	_manager = current_scene.get_node("EnemyManager")
	_player = current_scene.get_node("Entities/Player")
	_clock = current_scene.get_node("ObjectiveManager")
	_radio = current_scene.get_node("CanvasLayer/PatrolRadio")
	_clock.set_process(false)
	_manager.timer.stop()
	for i: int in 10:
		await physics_frame
	var ui: Control = current_scene.get_node("CanvasLayer/UserInterface")
	var status: Control = ui.get_node("PatrolStatus")
	_check(status.is_visible_in_tree() and not ui.get_node("MarginContainer/InfoBar").visible, "首巡只显示新仪表")
	_check(status.player == _player and status.experience == current_scene.get_node("ExperienceManager"),
		"首巡仪表读取本局玩家和升级进度")
	_check_edges()
	_check_opponents()
	_step(531.5)
	_check(_manager.swarm_wave == 0 and _radio._last[0] == 531.0, "第一轮之前电台预警")
	await _capture("warning")
	var straggler: Node2D = _manager.tracked_enemies[0]
	var border := Vector2(28, 5400)
	straggler.set_meta("entry_beat", _manager._beat - 1)
	straggler.global_position = border + Vector2(900, 0)
	_check(not _manager._return_straggler(border, border + Vector2(0, 345)),
		"贴墙远入口的追兵下一拍仍在接近，不会被反复调位")
	straggler.global_position = _player.global_position + Vector2(1000, 0)
	var hp: float = straggler.get_node("HealthComponent").current_health
	_step(536.1)
	await process_frame
	await process_frame
	var guide: Control = current_scene.get_node("CanvasLayer/SwarmGuide")
	_check(guide.visible and guide._lead > 3.0 and guide._lead <= 4.0, "预警显示方向和倒计时")
	_check(_manager.swarm_wave == 1 and not _manager.swarm_active, "提前指出第一轮缺口")
	for side: int in [-1, 1]:
		var deviation: float = deg_to_rad(90.0) * side
		var incoming: Vector2 = _manager._flank_position(_player.global_position, side, 0, deviation)
		var direction: Vector2 = _manager.swarm_gap.rotated(deviation)
		_check(direction.dot(_player.global_position.direction_to(incoming)) > 0.98,
			"偏离缺口向侧面直行时有一列提前阻截")
	_step(540.5)
	_check(_radio._last[0] == 540.0 and _manager.swarm_active, "9:00 台词未被覆盖")
	_check(_manager.swarm_spawned == 3 and _manager.swarm_returned == 1, "双列四只，旧追兵占一个名额")
	_check(is_equal_approx(hp, straggler.get_node("HealthComponent").current_health), "保留追兵生命")
	await _capture("first")
	for wave: int in 3:
		var start: float = 540.0 + 20.0 * wave
		if wave > 0:
			var previous: Vector2 = _manager.swarm_gap
			_step(start - 3.5)
			_check(previous.dot(_manager.swarm_gap) < 0.77, "换向突围，不能三波一路直行")
			_check(_manager.swarm_wave == wave + 1 and not _manager.swarm_active, "分批预告")
		var t: float = start + (0.5 + _manager.SWARM_INTERVAL[wave] if wave == 0 else 0.01)
		while t < start + _manager.SWARM_DURATION[wave]:
			var before: int = _manager.swarm_spawned + _manager.swarm_returned
			_step(t)
			_check(_manager.swarm_spawned + _manager.swarm_returned - before <= 4, "每拍至多四个名额")
			_check(_manager.random_enemy_count <= _manager.calculate_max_random_enemies(), "存活总数不越界")
			t += _manager.SWARM_INTERVAL[wave]
		_step(start + _manager.SWARM_DURATION[wave] + 0.1)
		_check(not _manager.swarm_active, "回合间隔停止增援")
		print("[swarm] wave=", wave + 1, " active=", _manager.random_enemy_count,
			" spawned=", _manager.swarm_spawned, " returned=", _manager.swarm_returned)
		if wave == 1:
			_player.global_position += Vector2(2200, 0)
	var cap: int = _manager.calculate_max_random_enemies()
	_check(_manager.random_enemy_count == cap and cap > 25 and _manager.swarm_returned == 1 + cap,
		"第三轮满场时远处敌人全部回收，场内未脱战的敌人不挪位置")
	var total: int = _manager.swarm_returned + _manager.swarm_spawned
	_step(599.9)
	await process_frame
	await process_frame
	_check(not guide.visible, "休整时不再提示旧方向")
	_check(_manager.swarm_returned + _manager.swarm_spawned == total, "最后 1 秒不再增援")
	current_scene.get_node("CanvasLayer").hide()
	_check(not status.is_visible_in_tree(), "结算时仪表随战斗画布隐藏")
	root.get_node("GameManager").current_mission_id = "salvage_run"
	change_scene_to_file("res://scenes/Levels/LevelDesert/LevelDesert.tscn")
	await scene_changed
	# 玩家在首帧之后装载车辆和武器，等它就绪再卸载回收关。
	for i: int in 10:
		await process_frame
	ui = current_scene.get_node("CanvasLayer/UserInterface")
	_check(not ui.has_node("PatrolStatus") and ui.get_node("MarginContainer/InfoBar").visible, "回收任务保留原仪表")
	_check(not current_scene.has_node("CanvasLayer/SwarmGuide") and not current_scene.get_node("EnemyManager").patrol,
		"回收任务不启用虫潮")
	unload_current_scene()
	await process_frame
	print("[swarm] ", "FAIL" if _failed else "PASS")
	quit(1 if _failed else 0)


func _step(elapsed: float) -> void:
	_clock._time_elapsed = elapsed
	_clock.get_objective("survive_patrol")["timer"] = elapsed
	_radio._process(0.0)
	_manager._on_timer_timeout()
	_manager.timer.stop()


func _check_opponents() -> void:
	for prefab: PackedScene in [_manager.spore_caster_scene, _manager.acid_spitter_scene]:
		var shooter: Node = prefab.instantiate()
		current_scene.get_node("Entities").add_child(shooter)
		shooter.global_position = _player.global_position + Vector2(150, 0)
		_manager.initialize_enemy_properties(shooter, false)
		shooter._fire_timer = 0.05
		shooter.disable_aiming(1.0)
		shooter._process(0.1)
		_check(not shooter.is_aiming_player and is_equal_approx(shooter._fire_timer, 0.05),
			"受干扰时远程敌人停止瞄准和开火")
		shooter.free()
	var charger: Node = _manager.dune_beetle_scene.instantiate()
	current_scene.get_node("Entities").add_child(charger)
	_manager.initialize_enemy_properties(charger, false)
	charger._enter_state(DuneBeetle.State.CHARGE)
	_check(charger.hard_attack_depth_mm > 300, "冲锋能击穿最厚装甲")
	charger._enter_state(DuneBeetle.State.STUNNED)
	_check(charger.hard_attack_depth_mm < 200, "眩晕后不保留冲锋穿深")
	charger.free()
	var heavy: Node = _manager.rust_hulk_scene.instantiate()
	current_scene.get_node("Entities").add_child(heavy)
	_manager.initialize_enemy_properties(heavy, false)
	_check(heavy.armor_thickness > 20 and heavy.armor_thickness < 65, "普通重甲挡机炮，破障炮可击穿")
	heavy.enemy_rank = 1
	_manager.initialize_enemy_properties(heavy, false)
	_check(heavy.armor_thickness > 65 and heavy.armor_thickness < 200, "精英重甲挡破障，坦克炮可击穿")
	heavy.free()


func _check_edges() -> void:
	var saved: Vector2 = _player.global_position
	var rotation: float = _player.rotation
	for x: float in [28.0, 9600.0, 19172.0]:
		for y: float in [28.0, 5400.0, 10772.0]:
			var origin: Vector2 = Vector2(x, y)
			_player.global_position = origin
			for heading: int in 16:
				_player.rotation = heading * TAU / 16.0
				_manager._beat = heading
				var entry: Vector2 = _manager._patrol_position(_player)
				_check(_manager.FIELD.has_point(entry) and not _manager._visible_area(origin).has_point(entry),
					"巡逻边角也从画外入场")
				_manager.swarm_gap = _manager._select_gap(_player)
				_check(_manager.FIELD.has_point(origin + _manager.swarm_gap * 1750.0), "缺口朝向场内")
				for beat: int in 4:
					_manager._swarm_beat = beat
					_check_flanks(origin)
	_player.global_position = saved
	_player.rotation = rotation


func _check_flanks(origin: Vector2) -> void:
	var count: int = 0
	var half: Vector2 = Vector2(960, 540) / current_scene.get_node("GameCamera").zoom
	var center: Vector2 = origin.clamp(half, Vector2(19200, 10800) - half)
	for lane: int in [-2, -1, 1, 2]:
		var pos: Vector2 = _manager._flank_position(origin, signi(lane), absi(lane) - 1)
		if pos == Vector2.INF:
			continue
		count += 1
		var offset: Vector2 = pos - origin
		_check(_manager.FIELD.has_point(pos) and offset.length() > 340.0, "侧翼不贴脸、不越界")
		_check(not Rect2(center - half, half * 2.0).grow(40).has_point(pos), "屏幕边界之外入场")
		_check(absf(_manager.swarm_gap.angle_to(offset)) > deg_to_rad(16.0), "侧翼保留缺口")
	_check(count > 0, "边角仍有可用的接近路线")


func _capture(label: String) -> void:
	if OS.get_cmdline_user_args().has("--capture") and DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		_check(root.get_texture().get_image().save_png("user://swarm_%s.png" % label) == OK, label)


func _check(ok: bool, message: String) -> void:
	if not ok:
		_failed = true
		push_error(message)
