extends SceneTree
## 空白 ../qa/ APPDATA 下以 --fixed-fps 60 --script res://tests/amphibious.gd 运行。
## 图形模式追加 -- --capture 保存工坊和涉水实机画面。
var failed := false


func _initialize() -> void:
	_run.call_deferred()


func _process(_delta: float) -> bool:
	if Engine.get_process_frames() > 1600:
		push_error("两栖改装测试超时")
		quit(3)
	return false


func _check(ok: bool, label: String) -> void:
	if not ok:
		failed = true
		push_error("AMPHIBIOUS " + label)


func _capture(id: String) -> void:
	if "--capture" in OS.get_cmdline_user_args() and DisplayServer.get_name() != "headless":
		await process_frame
		await RenderingServer.frame_post_draw
		var dest := "user://amphibious_" + id + ".png"
		_check(root.get_texture().get_image().save_png(dest) == OK, ProjectSettings.globalize_path(dest))


func _workshop() -> void:
	root.get_node("GameManager").set_meta("water_page", "prepare")
	change_scene_to_file("res://demo/demo.tscn")
	await scene_changed
	var shop: Node = current_scene.sheet
	for id in ["preset0", "gun1", "slot3", "tab2", "external_missile", "apply"]:
		shop.fields[id].pressed.emit()
	var old: Dictionary = shop.kit.as_config()
	var before: Dictionary = shop.kit.stats()
	_check(shop.kit.total() == 900 and not old.has("两栖化"), "旧图纸")
	await _capture("before")
	shop.fields.amphibious.pressed.emit()
	var fit: Dictionary = shop.kit.as_config()
	var after: Dictionary = shop.kit.stats()
	_check(shop.kit.total() == 1000 and fit.get("两栖化", false) and fit["配件"] == old["配件"], "独立两栖改装不占四配件位")
	_check(before.river_alternate == after.river_speed and after.river_alternate == before.river_speed and before.speed == after.speed, "改装前后预览")
	await _capture("after")
	shop.fields.save.pressed.emit()
	var config := ConfigFile.new()
	_check(config.load("user://water_demo.cfg") == OK and config.get_value("workshop", "blueprint") == fit, "写入营地图纸")
	current_scene._prepare()
	shop = current_scene.sheet
	_check(shop.kit.as_config() == fit and not shop.fields.amphibious.disabled, "重新载入图纸")
	shop.fields.amphibious.pressed.emit()
	_check(shop.kit.as_config() == old and shop.kit.total() == 900, "无损拆卸")
	for id in ["slot0", "plus", "apply"]:
		shop.fields[id].pressed.emit()
	_check(shop.fields.amphibious.disabled, "预算不足禁用")
	await _capture("disabled")
	shop.kit.amphibious = true
	_check(not shop.kit.deploy(), "拒绝超额出击")
	shop.kit.restore(shop.kit.as_config())
	_check(not shop.kit.amphibious and shop.kit.total() == 950 and shop.kit.slots[3] == "external_missile", "超额时保留原有武器")
	old["两栖化"] = "true"
	shop.kit.restore(old)
	_check(not shop.kit.amphibious, "忽略异常值")


func _drive(frames: int, throttle := false) -> void:
	var desk := current_scene.get_node("Dispatch")
	for i in frames:
		if paused and desk.page == "pause":
			desk._resume()
		if throttle:
			Input.action_press("up")
		await physics_frame
	Input.action_release("up")


func _travel(kit, retained: float, suspension := false) -> void:
	var preview: Dictionary = kit.stats()
	var label := "%s 两栖 %s 悬挂 %s" % [kit.HULLS[kit.hull], kit.amphibious, suspension]
	_check(kit.deploy(), "出击 " + label)
	change_scene_to_file("res://demo/patrol.tscn")
	await scene_changed
	current_scene.get_node("EnemyManager").process_mode = Node.PROCESS_MODE_DISABLED
	var car := current_scene.get_node("Entities/Player")
	car.get_node("Abilities").process_mode = Node.PROCESS_MODE_DISABLED
	var ground := current_scene.get_node("Regions/TerrainZones")
	var motion: Node = car.velocity_component
	car.global_position = ground.to_global(Vector2(0, 188))
	car.global_rotation = ground.global_rotation
	await _drive(5)
	# 带着公路极速入水，不能靠惯性跳过水阻。
	motion.current_speed = motion.max_speed * 1.42
	await _drive(36, true)
	var actual := roundi(motion.current_speed * 3.6 / 16.0)
	print(label, " 预览/实测 km/h ", preview.river_speed, "/", actual, " 倍率 ", motion.terrain_speed_multiplier)
	_check(car.current_terrain == "river" and is_equal_approx(motion.terrain_speed_multiplier, retained), "水阻 " + label)
	_check(actual == preview.river_speed and preview.river_speed < preview.speed, "涉水预览 " + label)
	if kit.hull == 1 and not suspension:
		await _capture("river_fit" if kit.amphibious else "river")
	car.global_position = ground.to_global(Vector2(-160, 188))
	await _drive(5)
	_check(car.current_terrain == "hard_ground" and motion.immersion_drag == 0.0, "桥上消除水阻")
	for entry in [["hard_ground", 1.1, "road_speed"], ["soft_sand", 0.75, "sand_speed"], ["contaminated", 0.8, "mud_speed"], ["grass", 1.0, "speed"]]:
		car.set_terrain(entry[1], 1.0, entry[0])
		_check(roundi(motion.max_speed * motion.terrain_speed_multiplier * 3.6 / 16.0) == preview[entry[2]], entry[0] + label)


func _run() -> void:
	var qa := ProjectSettings.globalize_path("res://").path_join("../qa").simplify_path()
	if not OS.get_user_data_dir().replace("\\", "/").begins_with(qa + "/") or FileAccess.file_exists("user://water_demo.cfg"):
		push_error("需要 qa 下的空存档目录")
		quit(2)
		return
	await _workshop()
	var kit = load("res://demo/loadout.gd").new()
	for hull in 4:
		kit.preset(0)
		kit.select_hull(hull)
		kit.slots.fill("")
		var wet: float = [0.30, 0.26, 0.40, 0.48][hull]
		await _travel(kit, wet)
		kit.amphibious = true
		await _travel(kit, wet + (1.0 - wet) * 0.65)
	kit.select_hull(1)
	kit.slots[0] = "hydro_pneumatic"
	kit.slots[1] = "gas_turbine"
	for fit in [false, true]:
		kit.amphibious = fit
		await _travel(kit, 0.8705 if fit else 0.63, true)
	unload_current_scene()
	for i in 5:
		await process_frame
	print("AMPHIBIOUS ", "FAIL" if failed else "PASS")
	quit(1 if failed else 0)
