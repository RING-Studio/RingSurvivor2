extends SceneTree
## 隔离存档验证炮击与地图。可带 -- capture 记录预警和爆心。
var failed := false


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, desc: String) -> void:
	if not ok:
		failed = true
		push_error(desc)
	else:
		print("PASS ",desc)


func _snap(label: String) -> void:
	if not OS.get_cmdline_user_args().has("capture"): return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("user://"+label+".png")


func _map() -> void:
	for down in [true,false]:
		var key := InputEventKey.new()
		key.keycode = KEY_M
		key.pressed = down
		Input.parse_input_event(key)
		await process_frame
	await process_frame


func _run() -> void:
	var qa := ProjectSettings.globalize_path("res://").path_join("../qa").simplify_path()
	var data := OS.get_user_data_dir().replace("\\","/").simplify_path()
	if not data.begins_with(qa+"/") or FileAccess.file_exists("user://autosave.json") or FileAccess.file_exists("user://game.save"):
		quit(2)
		return
	seed(68)
	var kit = load("res://demo/loadout.gd").new()
	kit.preset(0)
	if not kit.deploy() or not root.get_node("GameManager").select_mission("recon_patrol"):
		quit(3)
		return
	change_scene_to_file("res://demo/patrol.tscn")
	await scene_changed
	var mgr := current_scene.get_node("EnemyManager")
	mgr.timer.stop()
	var car := current_scene.get_node("Entities/Player")
	car.get_node("Abilities").process_mode = Node.PROCESS_MODE_DISABLED
	var terrain := current_scene.get_node("Regions/TerrainZones")
	car.global_position = terrain.to_global(Vector2(-182,0))
	for i in 120: await physics_frame
	var radar := current_scene.get_node("CanvasLayer/Minimap")
	var gun := get_first_node_in_group("patrol_strike")
	var health: float = car.health_component.current_health
	_check(not radar.expanded and gun.remaining>20.0 and gun.remaining<35.0,"常驻地图，首发延时")
	if DisplayServer.get_name()!="headless":
		_check(radar._layers.size()>550,"小地图读取实际地图轮廓")
	await _map()
	_check(radar.expanded,"M 展开图例")
	gun.remaining = 0.01
	for i in 3: await physics_frame
	var mark: Vector2 = gun.center
	_check(gun.active and mark.distance_to(car.global_position)<gun.radius,"预警落在车辆附近")
	var frozen: float = gun.remaining
	paused = true
	for i in 6: await process_frame
	_check(gun.remaining==frozen,"暂停冻结预警")
	paused = false
	for offset in [Vector2(0,65),Vector2(-66,0),Vector2(125,0)]:
		mgr.spawn_random_enemy(mark+offset)
		for bug in get_nodes_in_group("enemy"):
			bug.set_process(false)
	for i in 35: await physics_frame
	await _snap("expanded")
	await _map()
	_check(not radar.expanded,"M 复原比例")
	var dest: Vector2 = terrain.to_global(Vector2(-156,-137))
	car.global_position = dest
	for i in 65: await physics_frame
	_check(gun.active and gun.center==mark and current_scene.patrol_kills==0 and car.health_component.current_health==health,"预警期无伤，离开后不跟车")
	await _snap("warning")
	for i in 105: await physics_frame
	await _snap("blast")
	_check(not gun.active and gun.kills==2 and current_scene.patrol_kills==2 and get_node_count_in_group("enemy")==1,"圈内两只计入击杀，圈外目标保留")
	_check(gun.hits==0 and car.health_component.current_health==health,"圈外车辆无伤")
	gun.remaining = 0.01
	for i in 4: await physics_frame
	var second: Vector2 = gun.center
	for i in 203: await physics_frame
	_check(gun.impacts==2 and gun.hits==1 and car.health_component.current_health<health and second!=mark,"未规避第二发，车体受损")
	_check(gun.remaining>24 and gun.remaining<45,"下次落点间隔")
	var house := get_first_node_in_group("patrol_building")
	gun.center = house.global_position
	gun._impact()
	_check(house.integrity==2,"炮击削去废墟一格耐久")
	car.global_position = terrain.to_global(Vector2(0,188))
	for i in 12: await physics_frame
	gun.remaining = 0.01
	for i in 3: await physics_frame
	_check(gun.remaining>4.0,"涉水延长预警")
	unload_current_scene()
	# 固定帧率无头模式下战斗先于真实音频线程跑完，等待最后两只虫的击中音效释放。
	if AudioServer.get_driver_name()=="Dummy":
		OS.delay_msec(400)
	for i in 10: await process_frame
	print("HAZARDS ", "FAIL" if failed else "PASS")
	quit(1 if failed else 0)
