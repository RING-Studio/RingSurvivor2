extends SceneTree
## --headless --fixed-fps 60 --script res://tests/turret_ammo.gd
## 使用试玩真实炮塔、预设车辆、升级与装填时钟，车后固定靶测半圈转炮。
var _failed := false
var _level: Node
var _player: Node2D
var _gun: Node
var _mount: Node2D
var _timer: Timer


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	seed(180)
	var mount = load("res://demo/mount.gd")
	for i in 4:
		_check(mount.traverse_deg(1,i,1) > mount.traverse_deg(3,i,1), "轮式底盘转炮快于坦克")
		_check(mount.traverse_deg(3,i,1) > mount.traverse_deg(3,i,2), "重甲工程坦克转炮最慢")
		if i > 0:
			_check(mount.traverse_deg(3,i-1,1) > mount.traverse_deg(3,i,1), "主炮转速依次递减")
		var kit = load("res://demo/loadout.gd").new()
		kit.preset(i)
		kit.slots.fill("")
		if i == 2:
			kit.slots[0] = "external_missile"
		kit.bonuses = {"traverse": 0.1, "reload": 0.2, "depth": 10}
		_check(kit.deploy(), "预设出击")
		_level = load("res://demo/patrol.tscn").instantiate()
		_level.get_node("EnemyManager").process_mode = Node.PROCESS_MODE_DISABLED
		root.add_child(_level)
		await _frames(15)
		_player = _level.get_node("Entities/Player")
		_gun = _player.get_node("Abilities/" + ["MachineGun","TankGun","Howitzer","Howitzer"][i] + "AbilityController")
		_mount = _player.get_node("Visuals/Mount")
		_timer = _gun.get_node("Timer")
		var speed: float = mount.traverse_deg(kit.hull,i,kit.armor)*1.1
		_check(is_equal_approx(rad_to_deg(_mount.traverse_speed),speed), "科技生效：转速")
		_check(is_equal_approx(_timer.wait_time,60.0/(_gun.fire_rate_per_minute*1.2)), "科技生效：装填")
		await _reverse(i,speed)
		match i:
			0: await _machine_gun()
			1: await _tank()
			2: await _howitzer()
			3: await _breacher()
		_level.queue_free()
		await _frames(5)
	print("[turret_ammo] ", "FAIL" if _failed else "PASS")
	quit(1 if _failed else 0)


func _reverse(index: int, speed: float) -> void:
	_mount.global_rotation = 0.0
	var enemy := _target(-80,0,25)
	var frames := 0
	var before := _mount.global_rotation
	while frames < 150:
		await _frames(1)
		frames += 1
		var step := absf(angle_difference(before, _mount.global_rotation))
		_check(step <= deg_to_rad(speed/60.0)+0.0001, "每帧转角受限")
		if frames == 1:
			_check(step < deg_to_rad(speed/60.0) * 0.9, "炮塔从静止加速")
		before = _mount.global_rotation
		if not _timer.is_stopped():
			break
	var remaining := absf(angle_difference(_mount.global_rotation,PI))
	_check(remaining <= _mount.tolerance + 0.0001 and frames < 150, "只能在炮口对齐后开炮")
	print("[turret_ammo] gun=%s deg/s=%.1f 180deg=%df" % [index,speed,frames])
	enemy.queue_free()
	var front := _target(80,0,25)
	await _frames(6)
	_check(_mount.cannon.position.is_zero_approx(), "炮座不随炮管后移")
	if index != 0:
		_check(_mount.tube.position.x < -1.0, "开火后炮管独立后坐")
	_check(absf(angle_difference(_mount.global_rotation,PI)) > 0.08, "装填期间提前转炮")
	await _frames(205 if index == 3 else 130)
	_check(_loss(front) > 0, "转炮后命中")
	if index == 0:
		_check(front.get_node("HurtboxComponent")._last_armor_tag == "击穿", "机炮科技穿深 20+10 > 25")
	front.queue_free()
	await _frames(2)


func _machine_gun() -> void:
	_switch("he")
	var center := _target(100)
	var flank := _target(100,19)
	await _frames(26)
	_check(_loss(center)>0 and _loss(flank)>0, "机炮 HE 溅射")
	center.queue_free()
	flank.queue_free()
	await _frames(2)
	_add_rock()
	var front := _target(102,0,100)
	var rear := _target(155,0,100)
	_switch("ap")
	await _frames(30)
	_check(_loss(front)==0 and _timer.is_stopped(), "机炮普通弹不锁定岩石后的目标")
	_switch("apfsds")
	await _frames(32)
	_check(_loss(front)>0 and _loss(rear)>0 and _gun.bullet_penetration == 1, "机炮脱壳弹链贯穿岩石与两靶")


func _tank() -> void:
	_switch("he")
	_timer.stop()
	var center := _target(130)
	var flank := _target(130,28)
	var rear := _target(210)
	await _frames(22)
	_check(_loss(center)>0 and _loss(flank)>0 and _loss(rear)==0, "坦克 HE 在首靶爆炸")
	center.queue_free()
	flank.queue_free()
	rear.queue_free()
	_switch("apfsds")
	await _frames(2)
	_check(_gun.penetration_capacity == 4 and not _timer.is_stopped(), "切换脱壳弹不会清空装填")
	var line := []
	for i in 5:
		line.append(_target(60+i*45,0,265))
	_timer.stop()
	await _frames(23)
	_check(_loss(line.back())>0, "坦克脱壳弹贯穿五靶")
	for target in line:
		target.queue_free()
	await _frames(2)
	_add_rock()
	_switch("guided")
	var mobile := _target(240,0,150)
	_timer.stop()
	await _frames(8)
	_check(not _timer.is_stopped(), "炮射导弹发射")
	mobile.position.y += 85
	_switch("he")
	await _frames(2)
	_check(_gun.ammo.id=="he", "炮射导弹未命中前已切换 HE")
	_gun.set_physics_process(false)
	await _frames(70)
	print("[turret_ammo] mobile=", _loss(mobile), " ", mobile.get_node("HurtboxComponent")._last_armor_tag)
	_check(_loss(mobile)>0 and mobile.get_node("HurtboxComponent")._last_armor_tag == "击穿", "换弹后在途导弹继续追踪移动重甲靶")
	mobile.queue_free()
	_gun.set_physics_process(true)
	var draft := _level.get_node("UpgradeManager")
	draft.apply_upgrade("windmill")
	for i in 3:
		draft.apply_upgrade("windmill_speed")
	_timer.stop()
	var before := _mount.global_rotation
	await _frames(18)
	_check(not _timer.is_stopped() and absf(angle_difference(before,_mount.global_rotation))>0.5, "高阶风车持续扫射")
	# 以 --fixed-fps 30 再跑一次，防止渲染帧合并角度后被单个物理步限速截断。
	var start := _mount.rotation
	await _frames(60)
	var swept := absf(rad_to_deg(angle_difference(start, _mount.rotation)))
	_check(absf(swept - minf(171.0,rad_to_deg(_mount.traverse_speed))) < 0.05, "风车角度与帧率无关")
	print("[turret_ammo] windmill=%.2f deg/s" % swept)


func _howitzer() -> void:
	_add_rock()
	var armor := _target(165,0,205)
	for kind in ["ap","sap","heat"]:
		var old := _loss(armor)
		_switch(kind)
		_timer.stop()
		await _frames(46)
		_check(_loss(armor)>old and _gun.ammo.id == kind, "榴弹炮装填并命中 " + kind)
	_check(armor.get_node("HurtboxComponent")._last_armor_tag == "击穿", "HEAT 正面破甲")
	armor.queue_free()
	_gun.set_physics_process(false)
	await _frames(2)
	var external := _player.get_node_or_null("Abilities/ExternalMissileAbilityController")
	_check(external != null, "装配外挂导弹生成发射器")
	if not external:
		return
	var first := _target(110)
	var next := _target(123,45)
	external._on_timeout()
	await _frames(4)
	first.queue_free()
	await _frames(48)
	_check(_loss(next)>0, "外挂导弹丢失首靶后重锁")


func _breacher() -> void:
	var he: Dictionary = _gun.ammo
	var armor := _target(130,0,235)
	_switch("heat")
	_timer.stop()
	await _frames(15)
	var heat: Dictionary = _gun.ammo
	_check(heat.id=="heat" and heat.damage==23 and heat.depth==230 and is_equal_approx(heat.radius,1.85), "破障炮 HEAT 伤害、穿深与半径")
	_check(heat.damage < he.damage and heat.radius < he.radius and heat.depth > he.depth, "破甲弹头以伤害和范围换穿深")
	_check(heat.depth_mm==240 and is_equal_approx(_gun.explosion_radius_m,heat.radius), "破甲弹头叠加 10 mm 科技穿深")
	_check(_loss(armor)==0 and _timer.is_stopped(), "射程之外保留破障弹")
	armor.position.x -= 60
	var inner := _target(70,20)
	var outer := _target(70,35)
	await _frames(15)
	_check(_loss(armor)>0 and armor.get_node("HurtboxComponent")._last_armor_tag=="击穿", "破甲弹头击穿 235 mm 装甲")
	var heat_armor := _loss(armor)
	var heat_soft := _loss(inner)
	_check(heat_soft>0 and _loss(outer)==0, "HEAT 覆盖近侧目标，不波及远侧目标")
	_switch("he")
	_timer.stop()
	await _frames(15)
	var he_armor := _loss(armor)-heat_armor
	var he_soft := _loss(inner)-heat_soft
	_check(heat_armor>he_armor and heat_soft<he_soft and _loss(outer)>0, "HEAT 对重甲更有效，HE 对无甲更强且范围更大")
	print("[turret_ammo] HEAT vs HE depth=",heat.depth_mm,"/",he.depth_mm," armor=",heat_armor,"/",he_armor," soft=",heat_soft,"/",he_soft)
	armor.queue_free()
	inner.queue_free()
	outer.queue_free()
	_switch("rocket")
	var far := _target(135)
	var flank := _target(135,55)
	_timer.stop()
	await _frames(24)
	_check(_loss(far)>0 and _loss(flank)>0, "火箭增程弹射程与半径均增加")


func _switch(id: String) -> void:
	_check(load("res://demo/ammunition.gd").equip(id,10), "切换弹种 " + id)


func _add_rock() -> void:
	var rock: Node2D = load("res://scenes/Levels/LevelDesert/patrol_cover.gd").new()
	rock.radius = 12.0
	rock.position = _player.global_position + Vector2(64,0)
	_level.add_child(rock)


func _target(x: float, y := 0, thickness := 0) -> Node2D:
	var enemy: Node2D = load("res://scenes/game_object/tank_enemy/tank_enemy.tscn").instantiate()
	enemy.position = _player.global_position + Vector2(x,y)
	enemy.collision_layer = 0
	enemy.collision_mask = 0
	_level.add_child(enemy)
	enemy.set_process(false)
	enemy.initialize_enemy({"armor_thickness": thickness, "armor_coverage": 0.8 if thickness else 0.0, "max_health": 5000})
	return enemy


func _loss(enemy: Node2D) -> int:
	return int(5000.0 - enemy.get_node("HealthComponent").current_health)


func _frames(count: int) -> void:
	for i in count:
		await physics_frame


func _check(ok: bool, message: String) -> void:
	if not ok:
		push_error(message)
		_failed = true
