extends SceneTree
## 独立 APPDATA 在 ../qa/ 下。--fixed-fps 60 --script res://tests/ordnance_fx.gd -- capture
## 从正式巡逻场景发射真弹，保存炮口、弹道、首个爆炸帧和烟尘。支持 --headless 校验结算。
const FX := preload("res://scenes/effects/ordnance_fx.gd")
var failed := false
var capture := false
var field: Node
var player: Node2D
var gun: Node
var graphics := false


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, label: String) -> void:
	if not condition:
		push_error(label)
		failed = true


func _run() -> void:
	if not OS.get_user_data_dir().replace("\\","/").contains("/qa/"):
		push_error("请使用 qa 下的独立存档")
		quit(2)
		return
	graphics = DisplayServer.get_name() != "headless"
	capture = graphics and OS.get_cmdline_user_args().has("capture")
	for index in 4:
		var kit = load("res://demo/loadout.gd").new()
		kit.preset(index)
		kit.slots.fill("")
		_check(kit.deploy(), "出击")
		field = load("res://demo/patrol.tscn").instantiate()
		field.get_node("EnemyManager").process_mode = Node.PROCESS_MODE_DISABLED
		root.add_child(field)
		# 后台图形测试无人工输入，避免窗口失焦时被暂停菜单覆盖。
		field.get_node("Dispatch").page = "qa"
		await _frames(68)
		player = field.get_node("Entities/Player")
		gun = player.get_node("Abilities/" + ["MachineGun", "TankGun", "Howitzer", "Howitzer"][index] + "AbilityController")
		gun.set_physics_process(false)
		gun.get_node("Timer").stop()
		var mount := player.get_node("Visuals/Mount")
		mount.global_rotation = 0.0
		if index > 0:
			gun._mount = mount
		for shell in [["he","ap"], ["ap","apfsds","he"], ["he","heat"], ["rocket"]][index]:
			await _fire(index, shell, mount)
		if index == 3:
			if graphics:
				await _check_plume()
			_limits()
		field.queue_free()
		await _frames(4)
		_check(get_node_count_in_group("ordnance_blast") == 0, "战场卸载时清理效果")
	print("[ordnance_fx] ", "FAIL" if failed else "PASS", " graphics=", graphics)
	quit(1 if failed else 0)


func _fire(index: int, shell: String, mount: Node) -> void:
	_check(load("res://demo/ammunition.gd").equip(shell,10), "装填 " + shell)
	if index == 0:
		gun._recalculate_all_attributes({})
	else:
		gun._on_upgrade_added("", {})
	var aim := Vector2.RIGHT
	var distance: float = [93.0,111.0,166.0,125.0][index]
	var dummy := _target(distance,0.0)
	var second := _target(distance + 46.0,0.0)
	var flank := _target(distance,45.0)
	await _frames(2)
	mount.kick()
	if index == 0:
		gun._muzzle = mount.muzzle()
		gun._shoot(player.global_position, aim)
	else:
		gun._fire(player.global_position, aim, distance, gun.shell_speed)
	var label := "%d-%s" % [index,shell]
	var hit := -1
	for frame in 70:
		await physics_frame
		if hit == -1 and dummy.get_node("HealthComponent").current_health < 5000.0:
			hit = frame
		if capture and (frame in [0,2,5] or (index == 2 and frame in [17,28]) or (hit >= 0 and frame - hit in [2,6,13])):
			# 不在物理循环里等待绘制，30 FPS 下每次等待会漏掉一次物理步。
			_capture(label, frame)
		if frame == hit + 2 and hit >= 0 and graphics:
			if shell in ["he","heat","rocket"]:
				var burst := get_first_node_in_group("ordnance_blast")
				_check(burst != null and is_equal_approx(burst.radius, gun.ammo.radius * 16.0), "真实半径 " + label)
			elif index == 0:
				_check(get_node_count_in_group("ordnance_trail") >= 1, "机炮命中后保留一段尾迹")
	_check(hit > 0, "主目标受伤 " + label)
	if index >= 2:
		_check((flank.get_node("HealthComponent").current_health < 5000.0) == (gun.ammo.radius * 16.0 >= 45.0), "破片半径 " + label)
	_check(get_node_count_in_group("ordnance_blast") == 0 and get_node_count_in_group("ordnance_trail") == 0, "弹道清理 " + label)
	print("[ordnance_fx] ", label, " hit=", hit)
	for target in [dummy, second, flank]:
		target.queue_free()
	await _frames(3)


func _capture(label: String, frame: int) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("user://%s-%02d.png" % [label,frame])


func _target(x: float, y: float) -> Node2D:
	var actor: Node2D = load("res://scenes/game_object/tank_enemy/tank_enemy.tscn").instantiate()
	actor.position = player.global_position + Vector2(x,y)
	actor.collision_layer = 0
	actor.collision_mask = 0
	field.add_child(actor)
	actor.set_process(false)
	actor.initialize_enemy({"armor_thickness":45,"armor_coverage":.8,"max_health":5000})
	return actor


func _check_plume() -> void:
	# 在空地核对真实像素，避免空白着色器仅靠节点数通过测试。
	await RenderingServer.frame_post_draw
	var before := root.get_texture().get_image()
	var center := player.global_position + Vector2(-85,-40)
	var radius := 52.0
	FX.blast(self, center, radius)
	await _frames(4)
	await RenderingServer.frame_post_draw
	var after := root.get_texture().get_image()
	if capture:
		after.save_png("user://plume.png")
	var screen := root.get_final_transform() * root.canvas_transform
	var lit := 0
	for y in range(-12,13):
		for x in range(-12,13):
			var px := Vector2i(screen * (center + Vector2(x, y) * radius / 24.0))
			var color := after.get_pixelv(px)
			if color.r > .94 and color.r - before.get_pixelv(px).r > .07:
				lit += 1
	print("[ordnance_fx] blast lit=", lit, "/625")
	_check(lit > 100, "爆心有大范围火光")
	await _frames(35)


func _limits() -> void:
	seed(709)
	var expected := randf()
	seed(709)
	for i in 90:
		FX.blast(self, player.global_position, 36.0, "missile")
		FX.afterimage(self, player.global_position, player.global_position + Vector2.RIGHT * 30.0, Vector2.RIGHT, "ap", true)
	_check(randf() == expected, "特效不推进战斗随机数")
	_check(get_node_count_in_group("ordnance_blast") == (FX.BLAST_LIMIT if graphics else 0), "爆炸上限")
	_check(get_node_count_in_group("ordnance_trail") == (FX.TRAIL_LIMIT if graphics else 0), "尾迹上限")


func _frames(count: int) -> void:
	for i in count:
		await physics_frame
