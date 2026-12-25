extends SceneTree
## 在空白 ../qa/ APPDATA 下用 --fixed-fps 60 --script res://tests/terrain06.gd。
## 带窗口时附加 -- capture 会在独立测试存档目录保留实机图。
const Cover := preload("res://scenes/Levels/LevelDesert/patrol_cover.gd")
var failed := false
var capture := false
var car: CharacterBody2D
var ground: Node2D


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	if not ok:
		failed = true
		push_error("TERRAIN " + label)
	else:
		print("PASS ", label)


func _frames(count: int) -> void:
	for i in count:
		var desk := current_scene.get_node("Dispatch")
		if paused and desk.page == "pause":
			desk._resume()
		await physics_frame


func _snap(id: String) -> void:
	if capture:
		await RenderingServer.frame_post_draw
		_check(root.get_texture().get_image().save_png("user://" + id + ".png") == OK, id)


func _drive_to(point: Vector2) -> void:
	car.global_position = point
	car.reset_physics_interpolation()
	await _frames(32 if capture else 8)


func _shell(point: Vector2, dir: Vector2, kind: String) -> void:
	var shell = load("res://scenes/ability/tank_gun_ability/tank_shell.tscn").instantiate()
	shell.ammo = {"id":kind, "radius":2.7, "depth_mm":12 if kind == "he" else 90}
	shell.position = point
	shell.setup(dir,25.0,0,0)
	current_scene.get_node("Foreground").add_child(shell)
	await _frames(18)


func _run() -> void:
	var qa := ProjectSettings.globalize_path("res://").path_join("../qa").simplify_path()
	var data := OS.get_user_data_dir().replace("\\","/").simplify_path()
	if not data.begins_with(qa + "/") or FileAccess.file_exists("user://autosave.json") or FileAccess.file_exists("user://game.save"):
		push_error("需要空的 qa 用户目录")
		quit(2)
		return
	capture = DisplayServer.get_name() != "headless" and "capture" in OS.get_cmdline_user_args()
	var kit = load("res://demo/loadout.gd").new()
	kit.preset(1)
	kit.slots.fill("")
	kit.shell = "he"
	if not kit.deploy() or not root.get_node("GameManager").select_mission("recon_patrol"):
		quit(3)
		return
	change_scene_to_file("res://demo/patrol.tscn")
	await scene_changed
	var manager := current_scene.get_node("EnemyManager")
	manager.timer.stop()
	car = current_scene.get_node("Entities/Player")
	car.get_node("Abilities").process_mode = Node.PROCESS_MODE_DISABLED
	ground = current_scene.get_node("Regions/TerrainZones")
	var home := car.global_position
	await _frames(80 if capture else 6)
	var house: StaticBody2D
	var nearest := {}
	var counts := {"grass":0, "toxic":0}
	var mismatches := 0
	var houses := get_nodes_in_group("patrol_building")
	for building in houses:
		if not house or home.distance_to(house.global_position) > home.distance_to(building.global_position):
			house = building
		var distance := absf(wrapf(building.position.x + 160.0, -1050.0,1050.0))
		if distance > 210 or distance < building.radius + 71 or ground.surface_at(building.global_position) != "default":
			mismatches += 1
	for patch in get_nodes_in_group("patrol_patch"):
		var id: String = patch.terrain_name
		counts[id] += 1
		if ground.surface_at(patch.global_position) != id:
			mismatches += 1
		if manager._inside_cover(patch.global_position):
			continue
		if not nearest.has(id) or home.distance_to(nearest[id]) > home.distance_to(patch.global_position):
			nearest[id] = patch.global_position
	_check(mismatches == 0 and houses.size() > 50 and counts.grass > 50 and counts.toxic > 30, "房屋 %d 草地 %d 毒区 %d 落点冲突 %d" % [houses.size(), counts.grass, counts.toxic, mismatches])
	_check(ground.surface_at(ground.to_global(Vector2(-160,188))) == "hard_ground" and ground.surface_at(ground.to_global(Vector2(0,188))) == "river" and ground.surface_at(ground.to_global(Vector2(390,-130))) == "soft_sand", "地图辨认桥面、河道、松沙")
	if not house or nearest.size() != 2:
		quit(1)
		return
	var speed: float = car.velocity_component.terrain_speed_multiplier
	var grip: float = car.velocity_component.terrain_grip_multiplier
	await _drive_to(nearest.grass)
	var bug: CharacterBody2D = manager.sand_scarab_scene.instantiate()
	bug.position = car.global_position + Vector2(-52,18)
	current_scene.get_node("Entities").add_child(bug)
	manager.initialize_enemy_properties(bug,true)
	bug.set_process(false)
	await _frames(6)
	var vc := bug.get_node("VelocityComponent")
	_check(car.current_terrain == "grass" and is_equal_approx(speed,car.velocity_component.terrain_speed_multiplier) and is_equal_approx(grip,car.velocity_component.terrain_grip_multiplier), "车辆草地速度与抓地同普通沙地")
	_check(is_equal_approx(vc.terrain_speed_multiplier,1.3), "实敌入草加速 %.2f" % vc.terrain_speed_multiplier)
	await _snap("grass")
	bug.global_position = home
	await _frames(6)
	_check(is_equal_approx(vc.terrain_speed_multiplier,1.0), "离草撤销增益")
	bug.queue_free()
	var hp: float = car.health_component.current_health
	await _drive_to(nearest.toxic)
	_check(car.current_terrain == "toxic" and hp == car.health_component.current_health,"入毒区未满一秒不扣血")
	await _snap("toxic")
	paused = true
	for i in 62:
		await physics_frame
	paused = false
	_check(hp == car.health_component.current_health,"暂停时无毒伤")
	await _frames(120)
	_check(is_equal_approx(hp-car.health_component.current_health,12.0), "毒伤两秒 %.1f" % (hp-car.health_component.current_health))
	var center := house.global_position
	var from := center + ground.global_transform.x.normalized() * 100.0
	var to := center + from.direction_to(center) * 72.0
	await _drive_to(from)
	await _frames(62)
	_check(is_equal_approx(hp-car.health_component.current_health,12.0), "离开后停止毒伤")
	_check(car.test_move(car.global_transform,to-from) and Cover.intercept(self,from,to,100.0,false) != Vector2.INF and Cover.intercept(self,from,to,101.0,false) == Vector2.INF, "房屋阻车、挡弹与岩石同穿深")
	await _snap("houses")
	await _shell(from,from.direction_to(center),"ap")
	_check(house.integrity == 3,"穿甲弹不拆房")
	for i in 2:
		await _shell(from,from.direction_to(center),"he")
		_check(house.integrity == 2-i, "榴弹命中序号 %d" % (i+1))
	await _snap("damaged")
	await _shell(from,from.direction_to(center),"he")
	await _frames(30)
	_check(not is_instance_valid(house) and get_node_count_in_group("patrol_building") == houses.size()-1, "第三发 HE 移除建筑")
	_check(not car.test_move(car.global_transform,to-from) and Cover.intercept(self,from,to,12.0,false) == Vector2.INF and ground.surface_at(center) == "default", "倒塌后可通车、直射，原地平沙")
	await _snap("cleared")
	var rock := ground.to_global(Vector2(148,-181))
	for i in 4:
		Cover.blast(self,rock,50.0)
	await _frames(2)
	_check(manager._inside_cover(rock), "岩石保持完好")
	unload_current_scene()
	await process_frame
	for gun in 4:
		await _automatic_breach(gun)
	OS.delay_msec(250)
	await process_frame
	quit(int(failed))


func _automatic_breach(gun: int) -> void:
	# 在破障炮也能打到的窄房背后放固定靶，验证自动索敌、直射和曲射的真实路径。
	var kit = load("res://demo/loadout.gd").new()
	kit.preset(gun)
	kit.shell = "he"
	kit.slots.fill("")
	_check(kit.deploy(), "HE 预设出击")
	change_scene_to_file("res://demo/patrol.tscn")
	await scene_changed
	current_scene.get_node("EnemyManager").timer.stop()
	car = current_scene.get_node("Entities/Player")
	var house: StaticBody2D
	for building in get_nodes_in_group("patrol_building"):
		if building.radius < 30 and (not house or car.global_position.distance_to(building.global_position) < car.global_position.distance_to(house.global_position)):
			house = building
	car.global_position = house.global_position - Vector2(48,0)
	var target: Node2D = load("res://scenes/game_object/tank_enemy/tank_enemy.tscn").instantiate()
	target.position = house.global_position + Vector2(40,0)
	target.collision_layer = 0
	target.collision_mask = 0
	current_scene.add_child(target)
	target.set_process(false)
	target.initialize_enemy({"armor_thickness": 0, "armor_coverage": 0, "max_health": 5000})
	for i in 110:
		await _frames(1)
		if house.integrity < 3:
			break
	_check(house.integrity == 2, "%s HE 自动锁定房后目标并炸损一格" % ["机炮","坦克炮","榴弹炮","破障炮"][gun])
	unload_current_scene()
	await process_frame
