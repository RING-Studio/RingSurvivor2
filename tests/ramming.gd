extends Node
## godot --headless --fixed-fps 60 res://tests/ramming.tscn
## 真实巡逻车与敌人的碰撞形状，关停随机刷怪和主武器，仅把靶子的追击速度设为零。

const LIGHT: PackedScene = preload("res://scenes/game_object/sand_scarab/sand_scarab.tscn")
const HEAVY: PackedScene = preload("res://scenes/game_object/tank_enemy/tank_enemy.tscn")
const START: Vector2 = Vector2(9600, 5400)

var _failed: bool = false
var _level: Node
var _car: Node
var _vc: Node
var _enemy: Node
var _events: Array[Dictionary] = []


func _ready() -> void:
	GameManager.current_mission_id = "recon_patrol"
	_level = load("res://scenes/Levels/LevelDesert/LevelDesert.tscn").instantiate()
	_level.get_node("EnemyManager").process_mode = Node.PROCESS_MODE_DISABLED
	_car = _level.get_node("Entities/Player")
	_car.get_node("Abilities").process_mode = Node.PROCESS_MODE_DISABLED
	# 加速模拟时后台音频线程可能尚未播放完，本测试仅验证物理与伤害。
	_car.get_node("HitRandomStreamPlayer").streams.clear()
	_vc = _car.get_node("VelocityComponent")
	_car.ram_impact.connect(_record)
	add_child(_level)
	await _frames(65)
	await _controls()
	await _contact()
	var bare: Dictionary = await _drive_at(LIGHT, 0, 0.0)
	var side: Dictionary = await _drive_at(LIGHT, 0, 12.0)
	var kit: Dictionary = await _drive_at(LIGHT, 1, 0.0)
	var heavy: Dictionary = await _drive_at(HEAVY, 0, 0.0)
	var tank: Dictionary = await _drive_at(HEAVY, 0, 0.0, "tank")
	_check(bare.frontal and not side.frontal and bare.dealt > 2 * side.dealt, "正撞强于侧擦")
	_check(kit.dealt > bare.dealt and kit.speed > bare.speed, "破障设备提高伤害、减少损速")
	_check(bare.displacement > 8.0 and heavy.displacement < 0.1, "轻敌被推开，重甲免疫")
	_check(heavy.speed < bare.speed and heavy.hp_loss > bare.hp_loss, "撞重甲减速并反伤")
	_check(tank.dealt > heavy.dealt and tank.speed > heavy.speed and tank.hp_loss < heavy.hp_loss, "重型底盘抵御反作用")
	await _approach()
	var final_hit: Dictionary = await _drive_at(LIGHT, 1, 0.0, "improved_sedan", 25.0)
	_check(final_hit.killed and final_hit.dealt == 25.0 and _car.ram_kills == 1, "只记实际扣血和本次撞杀")
	var total: float = 0.0
	for hit: Dictionary in _events:
		total += hit.dealt
	_check(_car.ram_hits == _events.size() and is_equal_approx(total, _car.ram_damage), "碰撞信号与玩家累计一致")
	_release()
	_level.queue_free()
	await _frames(8)
	if not _failed:
		print("[ramming] PASS")
	get_tree().quit(1 if _failed else 0)


func _record(target: Node2D, damage: float, killed: bool, frontal: bool) -> void:
	_events.append({
		"dealt": damage, "killed": killed, "frontal": frontal, "position": target.global_position,
		"speed": _vc.current_speed, "hp_loss": _car.health_component.max_health - _car.health_component.current_health
	})


func _controls() -> void:
	Input.action_press("right")
	await _frames(25)
	_check(is_zero_approx(_car.rotation), "轮式车停车不旋转")
	_release()
	await _frames(8)
	Input.action_press("up")
	await _frames(62)
	_check(is_equal_approx(_vc.current_speed, 90.0), "加速至满速")
	Input.action_press("right")
	await _frames(25)
	var powered: float = _car.rotation
	Input.action_release("up")
	await _frames(23)
	_check(_car.rotation - powered > powered, "松油收紧弯道")
	_release()
	Input.action_press("up")
	Input.action_press("down")
	await _frames(60)
	_check(is_zero_approx(_vc.current_speed), "双踏板只刹停")
	_release()
	await _reset(0)
	Input.action_press("up")
	await _frames(62)
	Input.action_release("up")
	Input.action_press("down")
	await _frames(37)
	_check(is_zero_approx(_vc.current_speed), "从前进刹停留出松手时间")
	await _frames(30)
	_check(_vc.current_speed < 0.0, "持续刹车开始倒车")
	Input.action_press("right")
	await _frames(20)
	_check(_car.rotation < 0.0, "倒车反向转向")
	await _reset(0, "tank")
	Input.action_press("right")
	await _frames(24)
	_check(_car.rotation > 0.10, "履带车原地转向")


func _contact() -> void:
	await _reset(1)
	_spawn(LIGHT, 18.0, 0, 300.0)
	await _frames(72)
	_check(_car.ram_hits == 0 and _car.health_component.current_health < 98.0, "停车挨打，无冲击伤害")
	await _reset(0)
	_spawn(HEAVY, 90.0, 0, 300.0)
	Input.action_press("up")
	await _wait_hit()
	Input.action_press("down")
	var before: float = _car.health_component.current_health
	await _frames(90)
	_check(_car.ram_hits == 1 and _car.health_component.current_health < before, "持续接触只冲击一次，接触伤害恢复")
	await _reset(0)
	_spawn(LIGHT, 90.0, 0, 300.0)
	Input.action_press("up")
	await _wait_hit()
	var previous: int = _car.ram_hits
	# 将同一目标短暂分离再贴回车头，模拟挤在怪群中的重叠抖动。
	_enemy.position = _car.position + Vector2(70, 2)
	await _frames(3)
	_enemy.position = _car.position + Vector2(17, 2)
	await _frames(3)
	_check(_car.ram_hits == previous, "短暂分离不能重复触发")
	_enemy.position = _car.position + Vector2(120, 2)
	await _frames(38)
	_enemy.position = _car.position + Vector2(17, 2)
	await _frames(3)
	_check(_car.ram_hits == previous + 1, "脱离后可以再次冲撞")


func _approach() -> void:
	# 在同一组接触向量上单独改变漂移标记、相对速度与前进方向。
	await _reset(1)
	_spawn(LIGHT, 18.0, 0, 300.0)
	_car.velocity = Vector2(90, 0)
	var impact: RefCounted = _car._impact
	var straight = impact.evaluate(_car, _enemy, 100, 1, false)
	var drifting = impact.evaluate(_car, _enemy, 100, 1, true)
	_check(absf(drifting.damage - straight.damage * 1.5) <= 0.5, "破障设备的漂移倍率")
	_enemy.velocity = Vector2(120, 0)
	_check(impact.evaluate(_car, _enemy, 100, 1, false) == null, "目标正在远离时不撞击")
	_enemy.velocity = Vector2(-75, 0)
	_car.velocity = Vector2(30, 0)
	_check(impact.evaluate(_car, _enemy, 100, 1, false) == null, "低速不借迎面冲击刷伤害")
	_car.velocity = Vector2(-60, 0)
	_check(impact.evaluate(_car, _enemy, 100, 1, false) == null, "倒车不触发车头冲撞")


func _drive_at(scene: PackedScene, kit: int, offset: float, chassis: String = "improved_sedan", hp: float = 300.0) -> Dictionary:
	await _reset(kit, chassis)
	_spawn(scene, 126.0, offset, hp)
	Input.action_press("up")
	await _wait_hit()
	var event: Dictionary = _events[-1]
	Input.action_release("up")
	await _frames(12)
	event.displacement = _enemy.position.distance_to(event.position) if is_instance_valid(_enemy) else 0.0
	print("[ramming] ", chassis, " vs ", scene.resource_path.get_file(), " kit=", kit, " ", event)
	return event


func _wait_hit() -> void:
	var count: int = _events.size()
	for i: int in 175:
		await get_tree().physics_frame
		if _events.size() > count:
			return
	_check(false, "实车未撞上目标")
	get_tree().quit(1)


func _reset(kit: int, chassis: String = "improved_sedan") -> void:
	_release()
	if is_instance_valid(_enemy):
		_enemy.queue_free()
	_vc.current_speed = 0.0
	_vc.steering = 0.0
	_car.rotation = 0.0
	_car.position = START
	GameManager.vehicles_config["0"]["车辆类型"] = chassis
	_car._apply_vehicle_type_physics()
	_car.on_ability_upgrade_added("breach_equip", {"breach_equip": {"level": kit}})
	_car.health_component.current_health = _car.health_component.max_health
	_car.damage_interval_timer.stop()
	await _frames(4)


func _spawn(scene: PackedScene, distance: float, offset: float, hp: float) -> void:
	_enemy = scene.instantiate()
	_enemy.position = START + Vector2(distance, 2.0 + offset)
	_level.get_node("Entities").add_child(_enemy)
	_enemy.initialize_enemy({"max_health": hp})
	_enemy.velocity_component.max_speed = 0
	_enemy.get_node("DeathComponent/HitRandomAudioPlayerComponent").streams.clear()
	_enemy.get_node("VialDropComponent").drop_percent = 0.0


func _release() -> void:
	for action: String in ["up", "down", "left", "right"]:
		Input.action_release(action)


func _frames(count: int) -> void:
	for i: int in count:
		await get_tree().physics_frame


func _check(condition: bool, label: String) -> void:
	if not condition:
		_failed = true
		push_error("[ramming] FAIL " + label)
