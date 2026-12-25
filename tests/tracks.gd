extends SceneTree
## 空白 ../qa/ APPDATA 下以 --fixed-fps 60 --script res://tests/tracks.gd 运行。
## 图形模式追加 -- --capture 保存试玩实机画面。
var failed := false
var car: CharacterBody2D
var trail: Node2D
var ground: Node2D


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	if ok:
		print("PASS ", label)
	else:
		failed = true
		push_error("TRACKS " + label)


func _frames(count: int, keys := []) -> void:
	for i in count:
		# 在后台截图时，系统切换焦点会自动暂停并松开按键。
		var desk := current_scene.get_node("Dispatch")
		if paused and desk.page == "pause":
			desk._resume()
		for key in keys:
			Input.action_press(key)
		await physics_frame
	for key in keys:
		Input.action_release(key)


func _capture(id: String) -> void:
	if "--capture" in OS.get_cmdline_user_args() and DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		var dest := "user://tracks_" + id + ".png"
		_check(root.get_texture().get_image().save_png(dest) == OK, ProjectSettings.globalize_path(dest))


func _start(preset: int, hull := -1) -> void:
	var kit = load("res://demo/loadout.gd").new()
	kit.preset(preset)
	if hull >= 0:
		kit.select_hull(hull)
	_check(kit.deploy(), "出击 %d" % preset)
	change_scene_to_file("res://demo/patrol.tscn")
	await scene_changed
	current_scene.get_node("EnemyManager").process_mode = Node.PROCESS_MODE_DISABLED
	car = current_scene.get_node("Entities/Player")
	car.get_node("Abilities").process_mode = Node.PROCESS_MODE_DISABLED
	trail = car.get_node("DriftTrail")
	ground = current_scene.get_node("Regions/TerrainZones")
	await _frames(5)


func _place(x: float, y: float, facing: float) -> void:
	car.global_position = ground.to_global(Vector2(x, y))
	car.global_rotation = ground.global_rotation + facing
	car.velocity_component.current_speed = 0.0
	await _frames(5)


func _run() -> void:
	var qa := ProjectSettings.globalize_path("res://").path_join("../qa").simplify_path()
	var data := OS.get_user_data_dir().replace("\\", "/").simplify_path()
	if not data.begins_with(qa + "/") or FileAccess.file_exists("user://autosave.json") or FileAccess.file_exists("user://game.save"):
		push_error("需要空的 qa 用户目录")
		quit(2)
		return
	await _start(0)
	_check(trail._wheels.size() == 6, "六轮独立接地点")
	await _frames(168, ["up"])
	await _frames(90, ["up", "right"])
	_check(trail._marks.any(func(m): return m.skid and m.terrain == "soft_sand"), "轮式甩尾压深车辙")
	await _capture("drift")
	await _place(-160, -25, PI * 0.5)
	await _frames(146, ["up"])
	_check(car.current_terrain == "hard_ground" and trail._marks.all(func(m): return m.terrain == "hard_ground" and m.spray == Vector2.ZERO), "硬地过桥无扬尘与水花")
	await _capture("road")
	await _place(0, 83, PI * 0.5)
	await _frames(123, ["up"])
	_check(car.current_terrain == "river" and trail._marks.any(func(m): return m.terrain == "river" and m.spray.length() > 0.0), "涉水尾波")
	await _capture("water")
	await _place(-89, 151, PI * 0.5)
	_check(trail._surface(ground.to_global(Vector2(-94, 188))) == "hard_ground" and trail._surface(ground.to_global(Vector2(-84, 188))) == "river", "桥缘两侧分别压痕与溅水")
	await _frames(61, ["up"])
	_check(trail._marks.any(func(m): return m.terrain == "hard_ground" and m.age < 0.3) and trail._marks.any(func(m): return m.terrain == "river" and m.age < 0.3), "半车涉水两侧反馈")
	await _capture("edge")
	await _start(0, 0)
	_check(not trail._tracked and trail._wheels.size() == 4, "公务车双轴")
	await _start(1)
	_check(trail._tracked and not car._pivot_turn, "装甲车宽履带不改变操控")
	await _start(3)
	var start := car.global_position
	await _frames(116, ["left"])
	_check(car.global_position.is_equal_approx(start) and trail._wheels[0].roll * trail._wheels[1].roll < 0.0 and trail._marks.size() >= 8, "坦克支点转向两带反转")
	await _capture("pivot")
	await _frames(142, ["up"])
	await _capture("tank")
	await _place(0, 0, 0)
	await _frames(115)
	_check(trail._marks.is_empty(), "停车淡出")
	var prev: float = trail._wheels[0].roll
	await _frames(83, ["down"])
	_check(trail._wheels[0].roll < prev and not trail._marks.is_empty(), "倒车带动滚纹回退")
	_check_sampling()
	unload_current_scene()
	await process_frame
	quit(1 if failed else 0)


func _check_sampling() -> void:
	car.rotation = 0
	var counts := []
	for fps: int in [20, 60, 120]:
		car.position += Vector2(600, 0)
		trail._physics_process(2.0)
		_check(trail._marks.is_empty(), "传送断线 %d" % fps)
		for i in fps:
			car.position.x += 120.0 / fps
			trail._physics_process(1.0 / fps)
		counts.append(trail._marks.size())
	_check(counts.min() > 0 and counts.max() == counts.min(), "等距压印 20/60/120 Hz %s" % str(counts))
	for i in 120:
		car.position.x += 9
		trail._physics_process(1.0 / 60.0)
	_check(trail._marks.size() == trail.MAX_MARKS, "超速时遵守压印预算")
