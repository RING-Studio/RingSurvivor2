extends SceneTree
## 使用空白 ../qa/ APPDATA，Godot --headless --fixed-fps 60 --script res://tests/field.gd
var failed := false


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	if not ok:
		failed = true
		push_error("FIELD " + label)
	else:
		print("PASS ", label)


func _run() -> void:
	var qa := ProjectSettings.globalize_path("res://").path_join("../qa").simplify_path()
	var data := OS.get_user_data_dir().replace("\\", "/").simplify_path()
	if not data.begins_with(qa + "/") or FileAccess.file_exists("user://autosave.json") or FileAccess.file_exists("user://game.save"):
		push_error("需要空的 qa 用户目录")
		quit(2)
		return
	var gm := root.get_node("GameManager")
	var kit = load("res://demo/loadout.gd").new()
	kit.preset(3)
	if not kit.deploy() or not gm.select_mission("recon_patrol"):
		quit(3)
		return
	change_scene_to_file("res://demo/patrol.tscn")
	await scene_changed
	var manager := current_scene.get_node("EnemyManager")
	manager.timer.stop()
	var player := current_scene.get_node("Entities/Player")
	player.get_node("Abilities").process_mode = Node.PROCESS_MODE_DISABLED
	var ground := current_scene.get_node("Regions/TerrainZones")
	var start: Vector2 = player.global_position
	var cover = load("res://scenes/Levels/LevelDesert/patrol_cover.gd")
	var rock: Vector2 = ground.to_global(Vector2(148, -181))
	var a := rock - Vector2(86, 0)
	var b := rock + Vector2(86, 0)
	for i in 4:
		await physics_frame
	_check(get_node_count_in_group("patrol_cover") > 100 and get_node_count_in_group("patrol_river") > 10, "试泵战场布置")
	_check(not manager._inside_cover(start) and manager._inside_cover(rock), "增援避开岩石")
	_check(cover.intercept(self, a, b, 100.0).distance_to(rock) < 30, "100 mm 直射被挡")
	_check(cover.intercept(self, a, b, 101.0) == Vector2.INF, "101 mm 直射贯穿")
	for path in ["spore_caster/spore_projectile", "spitter_enemy/spitter_projectile"]:
		var bullet = load("res://scenes/game_object/" + path + ".tscn").instantiate()
		current_scene.add_child(bullet)
		bullet.setup(Vector2.RIGHT, 172.0, 5, 3.0, 320)
		bullet.global_position = a - Vector2(0, 55)
		bullet._process(1.0)
		_check(not bullet.is_queued_for_deletion(), path + " 空地通过")
		bullet.global_position = a
		bullet._process(1.0)
		_check(bullet.is_queued_for_deletion(), path + " 岩石阻挡")
	player.global_position = a
	_check(player.test_move(player.global_transform, b - a), "车辆无法穿过岩石")
	player.global_position = ground.to_global(Vector2(0, 188))
	for i in 5:
		await physics_frame
	var wet_speed: float = player.velocity_component.terrain_speed_multiplier
	_check(player.current_terrain == "river" and wet_speed < 0.7, "涉水减速 %.2f" % wet_speed)
	player.global_position = ground.to_global(Vector2(-160, 188))
	for i in 5:
		await physics_frame
	var bridge_speed: float = player.velocity_component.terrain_speed_multiplier
	_check(player.current_terrain == "hard_ground" and bridge_speed > wet_speed, "公路桥恢复抓地 %.2f" % bridge_speed)
	player.global_position = start
	manager._update_patrol(121.0)
	manager.spawn_random_enemy(start + Vector2(160, 0))
	var sniper := get_first_node_in_group("needle_lancer")
	_check(sniper != null, "第二分钟末出现针脊虫")
	if sniper:
		sniper.set_process(false)
		_check(sniper.armor_thickness == 2 and sniper.health_component.max_health < 12, "轻甲低血量")
		var hp: float = player.health_component.current_health
		var pierced: int = player.armor_pierced
		sniper._fire_timer = 0.0
		sniper._process(0.45)
		_check(sniper.is_aiming_player and sniper._locked == Vector2.ZERO, "跟踪期间未锁定")
		sniper._process(0.36)
		_check(sniper._locked != Vector2.ZERO and sniper.shots == 0, "锁定射线留出闪避时间")
		player.global_position += Vector2(0, 50)
		sniper._process(0.60)
		_check(sniper.shots == 1 and player.health_component.current_health == hp, "锁定后转向规避")
		player.global_position = b
		sniper.global_position = a
		sniper._fire_timer = 0.0
		sniper._process(0.45)
		_check(not sniper.is_aiming_player, "岩石遮挡瞄准")
		player.global_position = start
		sniper.global_position = start + Vector2(160, 0)
		sniper._fire_timer = 0.0
		sniper._process(0.81)
		sniper._process(0.60)
		var loss: float = hp - player.health_component.current_health
		_check(sniper.shots == 2 and player.armor_pierced == pierced + 1 and loss > 6.0, "正面击穿重甲扣血 %.1f" % loss)
		sniper._fire_timer = 0.0
		sniper._process(0.81)
		sniper.disable_aiming(1.0)
		sniper._process(0.60)
		_check(sniper.shots == 2 and not sniper.is_aiming_player, "干扰中止锁定")
		sniper.queue_free()
	player.global_position = a
	Input.action_press("up")
	for i in 120:
		await physics_frame
	var stopped: Vector2 = player.global_position
	_check(stopped.distance_to(rock) < 50.0 and stopped.x < rock.x, "重坦正撞岩壁停车")
	Input.action_press("right")
	for i in 150:
		await physics_frame
	Input.action_release("up")
	Input.action_release("right")
	var escaped: float = stopped.distance_to(player.global_position)
	_check(escaped > 25.0, "重坦顶石后原地转向脱离 %.1f" % escaped)
	unload_current_scene()
	await process_frame
	gm.set_meta("workshop_demo", false)
	change_scene_to_file("res://scenes/Levels/LevelDesert/LevelDesert.tscn")
	await scene_changed
	for i in 5:
		await physics_frame
	_check(not has_group("patrol_cover") and not has_group("patrol_river") and not current_scene.get_node("EnemyManager")._workshop, "未启用试玩模式时不注入新地形或怪物")
	unload_current_scene()
	await process_frame
	OS.delay_msec(200)
	await process_frame
	quit(int(failed))
