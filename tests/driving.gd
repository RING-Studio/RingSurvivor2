extends Node
## godot --headless --max-fps 60 res://tests/driving.tscn
## 追加 -- --capture 并启用图形驱动可将实机画面写入 user://。

var _failed: bool = false


func _ready() -> void:
	GameManager.current_mission_id = "recon_patrol"
	var desert: Node = load("res://scenes/Levels/LevelDesert/LevelDesert.tscn").instantiate()
	desert.get_node("EnemyManager").process_mode = Node.PROCESS_MODE_DISABLED
	add_child(desert)
	var player: Node = desert.get_node("Entities/Player")
	var vc: Node = player.velocity_component
	var hud: Node = desert.get_node("CanvasLayer/UserInterface/DrivingHUD")
	await _frames(70)
	_check(player.current_terrain == "default" and hud.visible and hud._gear == "N", "开局普通沙地与空挡")
	_check(desert.get_node("GameCamera").zoom.is_equal_approx(Vector2(2.7, 2.7)), "巡逻镜头应能纵向看见机炮最远射程")
	await _capture("start")

	Input.action_press("up")
	await _frames(85)
	_check(is_equal_approx(vc.current_speed, 90.0) and hud._gear == "D", "加速至普通沙地极速")
	var trail: Node = player.get_node("DriftTrail")
	_check(not trail._marks.is_empty() and not trail._marks[-1].skid, "普通沙地直行应留下浅轮印")
	await _frames(93)
	_check(player.current_terrain == "soft_sand" and is_equal_approx(vc.current_speed, 67.5), "直行驶入沙丘")
	Input.action_press("right")
	await _frames(95)
	_check(vc.is_drifting and hud._drifting and trail._marks.size() > 1 and trail._marks[-1].skid, "满速松沙漂移与轮印")
	var max_slip: float = vc.drift_angle
	_check(max_slip <= 45.01, "持续侧滑时车尾受控")
	await _capture("drift")
	Input.action_release("right")
	Input.action_press("left")
	await _frames(22)
	_check(vc.drift_angle < max_slip * 0.6, "反打纠偏时抓地恢复")
	Input.action_release("left")
	Input.action_release("up")
	player.on_ability_upgrade_added("hydro_pneumatic", {"hydro_pneumatic": {"level": 1}})
	_check(is_equal_approx(vc.terrain_speed_multiplier, 0.875) and is_equal_approx(vc.terrain_grip_multiplier, 0.7), "区内升级液气悬挂")
	# 松油后车辆仍在滑行，普通轮印继续生成到车速低于 22。分别检查两类轮印。
	await _frames(150)
	_check(not vc.is_drifting and is_zero_approx(vc.current_speed), "松油后停稳")
	for mark in trail._marks:
		_check(not mark.skid and mark.age < trail.TRACK_LIFETIME, "漂移轮印应已消退")
	await _frames(45)
	_check(trail._marks.is_empty(), "停车后普通轮印也应淡出")

	# 真实重叠区域被移除时应恢复外层地形。
	var overlay: TerrainZone = load("res://scenes/terrain/hard_ground.tscn").instantiate()
	overlay.position = player.position
	desert.add_child(overlay)
	await _frames(4)
	_check(player.current_terrain == "hard_ground", "后进入的路面生效")
	overlay.queue_free()
	await _frames(4)
	_check(player.current_terrain == "soft_sand", "卸载内层后恢复外层")
	player.position = Vector2(9600, 5400)
	player.rotation = 0.0
	await _frames(4)
	_check(is_equal_approx(vc.terrain_speed_multiplier, 1.0) and player.current_terrain == "default", "驶离地形")

	var enemy: Node = load("res://scenes/game_object/sand_scarab/sand_scarab.tscn").instantiate()
	enemy.position = Vector2(10000, 5400)
	desert.add_child(enemy)
	await _frames(12)
	_check(is_equal_approx(enemy.velocity_component.terrain_speed_multiplier, 0.8), "沙丘中的追兵减速")
	enemy.velocity_component.max_speed = 130
	enemy.position = Vector2(9330, 5400)
	await _frames(4)
	_check(enemy.velocity_component.max_speed == 130 and is_equal_approx(enemy.velocity_component.terrain_speed_multiplier, 1.0), "退出沙丘保留敌人自身调速")
	await _check_interference(enemy)
	enemy.queue_free()

	Input.action_press("down")
	await _frames(244)
	_check(vc.current_speed < -35 and hud._gear == "R" and player.current_terrain == "hard_ground", "静止倒车进入硬地")
	Input.action_release("down")
	await _capture("road")
	player.on_ability_upgrade_added("mobility_servos", {"mobility_servos": {"level": 1}})
	_check(is_equal_approx(vc.reverse_speed_ratio, 0.432) and is_equal_approx(player.rotation_speed, 1.512), "助力同时提升倒车和转向")
	player.on_ability_upgrade_added("mobility_servos", {"mobility_servos": {"level": 1}})
	_check(is_equal_approx(vc.reverse_speed_ratio, 0.432), "重算时不重复累加倒车加成")
	player.position = Vector2(19165, 5400)
	Input.action_press("up")
	await _frames(125)
	_check(player.position.x < 19200 and absf(vc.current_speed) < 1.0, "地图边界拦截与车速同步")
	Input.action_release("up")
	await _check_chassis(player, desert.get_node("Regions/TerrainZones"))
	_check_armor(player)
	_equip(player, "improved_sedan", null)
	desert.queue_free()
	await _frames(3)

	GameManager.current_mission_id = "containment"
	var level: Node = load("res://scenes/Levels/LevelContaminated/LevelContaminated.tscn").instantiate()
	level.get_node("EnemyManager").process_mode = Node.PROCESS_MODE_DISABLED
	add_child(level)
	player = level.get_node("Entities/Player")
	if AudioServer.get_driver_name() == "Dummy":
		player.get_node("HitRandomStreamPlayer").streams.clear()
	player.position = Vector2(4800, 3380)
	await _frames(80)
	_check(player.current_terrain == "contaminated" and is_equal_approx(player.velocity_component.terrain_speed_multiplier, 0.8), "淤泥减速")
	await _capture("hazard")
	var health: float = player.health_component.current_health
	await _frames(60)
	_check(is_equal_approx(player.health_component.current_health, health - 2.0), "淤泥沿用每两秒两点伤害")
	player.position = Vector2(5700, 3300)
	await _frames(125)
	_check(player.current_terrain == "default" and is_equal_approx(player.health_component.current_health, health - 2.0), "圆外角落无伤害")
	level.queue_free()
	await _frames(4)
	if not _failed:
		print("[driving] PASS")
	get_tree().quit(1 if _failed else 0)


func _check_interference(enemy: Node) -> void:
	var motion: Node = enemy.velocity_component
	motion.apply_slow(0.75, 0.5)
	motion.apply_slow(0.25, 1.5)
	await _frames(20)
	_check(absf(enemy.velocity.length() - 32.5) < 1.0, "重叠减速取较大强度")
	motion.max_speed = 100
	await _frames(38)
	_check(absf(enemy.velocity.length() - 75.0) < 1.0, "强减速到期后保留弱减速")
	await _frames(54)
	_check(absf(enemy.velocity.length() - 100.0) < 1.0, "减速结束后随敌人当前速度恢复")
	var drone: Node2D = preload("res://scenes/ability/decoy_drone_ability/decoy_drone.tscn").instantiate()
	drone.position = enemy.position - Vector2(50, 0)
	enemy.get_parent().add_child(drone)
	await _frames(18)
	_check(enemy.velocity.x < -80.0, "改为追击身后的近距离诱饵")
	await _frames(25)
	_check(drone.hp < 20.0, "接敌后诱饵承伤")
	drone.queue_free()
	await _frames(18)
	_check(enemy.velocity.x > 80.0, "诱饵移除后重新追击玩家")


func _equip(player: Node, chassis: String, armor: Variant) -> void:
	var cfg: Dictionary = GameManager.get_vehicle_config(GameManager.current_vehicle)
	cfg["车辆类型"] = chassis
	cfg["装甲类型"] = armor
	player._apply_vehicle_type_physics()
	player.on_ability_upgrade_added("", {})
	player.health_component.current_health = player.health_component.max_health


func _check_chassis(player: Node, patches: Node2D) -> void:
	# 同一路线、同样的按键，逐台核对配装预览与实际轮速、侧滑和原地回转。
	var vc: Node = player.velocity_component
	for chassis: String in ["improved_sedan", "wheeled_vehicle", "armored_car", "tank"]:
		_equip(player, chassis, null if chassis == "improved_sedan" else "homogeneous_steel")
		var preview: Dictionary = GameManager.get_vehicle_profile()
		vc.current_speed = 0.0
		vc.steering = 0.0
		player.rotation = 0.0
		player.position = patches.global_position
		await _frames(4)
		Input.action_press("right")
		await _frames(64)
		Input.action_release("right")
		_check(absf(player.rotation) > 1.4 if chassis == "tank" else is_zero_approx(player.rotation), "%s 原地差速 r=%.3f v=%.2f" % [chassis, player.rotation, vc.current_speed])
		await _frames(8)
		player.position = patches.to_global(Vector2(-160, 0))
		player.rotation = patches.rotation + PI / 2.0
		await _frames(4)
		Input.action_press("up")
		await _frames(115)
		var road: float = vc.current_speed
		_check(player.current_terrain == "hard_ground" and is_equal_approx(road, preview.road_speed), chassis + " 公路实测与车库相符")
		player.position = patches.to_global(Vector2(390, -130))
		player.rotation = 0.0
		await _frames(60)
		var sand: float = vc.current_speed
		_check(player.current_terrain == "soft_sand" and is_equal_approx(sand, preview.sand_speed), chassis + " 松沙实测与车库相符")
		Input.action_press("right")
		await _frames(62)
		_check(vc.is_drifting == (chassis in ["improved_sedan", "wheeled_vehicle"]), chassis + " 松沙抓地差异")
		print("[driving] %s road=%.1f sand=%.1f slip=%.1f" % [chassis, road, sand, vc.drift_angle])
		Input.action_release("up")
		Input.action_release("right")
	vc.current_speed = 0.0
	vc.steering = 0.0
	var steel: Dictionary = GameManager.get_vehicle_profile()
	_equip(player, "tank", "composite")
	var composite: Dictionary = GameManager.get_vehicle_profile()
	_check(composite.mass_kg == 72000 and composite.armor_mm == 300, "按质量、厚度系数换算复合装甲")
	_check(composite.speed < steel.speed and composite.forward_acceleration < steel.forward_acceleration and player.rotation_speed < steel.rotation_speed_base, "加重装甲牺牲机动")


func _check_armor(player: Node) -> void:
	if AudioServer.get_driver_name() == "Dummy":
		player.get_node("HitRandomStreamPlayer").streams.clear()
	var initial_hits: int = player.armor_hits
	var initial_pierces: int = player.armor_pierced
	_check(_damage(player, 20, 300) == 2.0, "等穿深不穿坦克复合装甲，90% 覆甲仍有 10% 擦伤")
	_check(_damage(player, 20, 301) == 20.0, "穿深超过甲厚即击穿")
	_check(_damage(player, 3, 1) == 1.0, "未覆甲处保底擦伤")
	player.on_ability_upgrade_added("relief_valve", {"relief_valve": {"level": 5}})
	_check(_damage(player, 20, 301) == 11.0 and _damage(player, 20, 300) == 2.0, "泄压阀仅减被击穿部分")
	_equip(player, "armored_car", "homogeneous_steel")
	_check(_damage(player, 20, 120) == 20.0, "120 mm 穿透装甲车钢甲")
	_equip(player, "armored_car", "composite")
	_check(_damage(player, 20, 120) == 8.0, "同一攻击无法穿透装甲车复合装甲")
	_equip(player, "armored_car", "light_material")
	_check(_damage(player, 20, 1) == 20.0 and GameManager.get_player_armor_coverage() == 0, "轻型材料舍弃护甲")
	_check(player.armor_hits == initial_hits + 8 and player.armor_pierced == initial_pierces + 4, "受击与击穿计数")


func _damage(player: Node, power: float, depth_mm: int) -> float:
	var before: float = player.health_component.current_health
	player.health_component.damage(power, {"depth_mm": depth_mm, "damage_source": "enemy_shot"})
	return before - player.health_component.current_health


func _frames(count: int) -> void:
	for i: int in count:
		await get_tree().physics_frame


func _check(condition: bool, label: String) -> void:
	if not condition:
		_failed = true
		push_error("[driving] FAIL " + label)


func _capture(label: String) -> void:
	if OS.get_cmdline_user_args().has("--capture") and DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		var path: String = "user://driving_" + label + ".png"
		_check(get_viewport().get_texture().get_image().save_png(path) == OK, "保存 " + path)
