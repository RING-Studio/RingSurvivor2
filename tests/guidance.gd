extends SceneTree
## Godot --headless --fixed-fps 60 --script res://tests/guidance.gd
## 每一帧使用正式弹体，移动受控靶。额外用 1/10 秒长帧覆盖跨靶命中。
var _missile: PackedScene
var _errors := 0
var _arena: Node2D
var _points: Array[Vector2] = []


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, msg: String) -> void:
	if not ok:
		push_error(msg)
		_errors += 1


func _target(at: Vector2) -> Node2D:
	var enemy: Node2D = load("res://scenes/game_object/tank_enemy/tank_enemy.tscn").instantiate()
	enemy.position = at
	enemy.process_mode = Node.PROCESS_MODE_DISABLED
	_arena.add_child(enemy)
	enemy.initialize_enemy({"max_health":5000,"armor_thickness":5})
	return enemy


func _fire(enemy: Node2D, heading := 0.0) -> Node2D:
	_points.clear()
	var shot := _missile.instantiate() as Node2D
	_arena.add_child(shot)
	shot.set_physics_process(false)
	shot.setup(enemy, 40.0, 38.0)
	shot.rotation = heading
	shot.detonated.connect(func(point: Vector2): _points.append(point))
	return shot


func _flight(name: String, start: Vector2, velocity: Vector2, heading: float, hz: int) -> void:
	var victim := _target(start)
	var shot := _fire(victim, heading)
	var dt := 1.0 / hz
	var led := false
	for frame in range(hz * 3):
		victim.position += velocity * dt
		var angle := shot.rotation
		shot._physics_process(dt)
		_check(absf(angle_difference(angle,shot.rotation)) <= shot.MAX_TURN * dt + 0.0001, "单帧转向越界")
		if shot.rotation > (victim.position-shot.position).angle() + 0.06:
			led = true
		if not _points.is_empty():
			break
		if frame == hz / 3 and name in ["反向","高速折返"]:
			velocity *= -1.0
	var error := victim.position.distance_to(shot.position)
	print("[guidance] ",name," @",hz," contact=",snappedf(error,0.1)," hits=",_points.size())
	_check(error <= shot.CONTACT + 0.001 and _points.size() == 1, "未捕获 " + name)
	_check(victim.get_node("HealthComponent").current_health < 5000, "未结算伤害 " + name)
	if name in ["横移","飞掠"]:
		_check(led, "未提前转向移动靶")
	shot._physics_process(0.2)
	_check(_points.size() == 1, "重复结算")
	victim.free()
	shot.free()


func _run() -> void:
	_missile = load("res://scenes/ability/external_missile_ability/missile.tscn")
	_arena = Node2D.new()
	root.add_child(_arena)
	_arena.add_to_group("foreground_layer")
	for hz in [30,60,120]:
		_flight("横移",Vector2(200,-40),Vector2(0,120),0.0,hz)
		_flight("反向",Vector2(217,0),Vector2(0,145),0.0,hz)
		_flight("飞掠",Vector2(155,-80),Vector2(0,320),-0.85,hz)
		_flight("高速折返",Vector2(180,-35),Vector2(0,345),-1.15,hz)
		_flight("草地急袭",Vector2(109,-90),Vector2(0,410),-1.05,hz)
		_flight("错身",Vector2(-16,2),Vector2.ZERO,0.0,hz)
		_flight("贴脸",Vector2(6,0),Vector2.ZERO,PI,hz)
	# 两帧的端点约为 20.1 和 49.8，都在触发半径之外。
	_flight("长帧",Vector2(35,0),Vector2.ZERO,0.0,10)
	_check(_points.size() == 1 and _points[0].is_equal_approx(Vector2(35,0)), "未在飞越途中触发")
	# 30 Hz 渲染帧驱动的甲虫，每两个物理帧集中移动一次。
	var charger := _target(Vector2(150,-30)) as CharacterBody2D
	var pursuit := _fire(charger)
	charger.velocity = Vector2(0,247)
	for i in 18:
		if i % 2 == 1:
			charger.position += charger.velocity / 30.0
		pursuit._physics_process(1.0/60.0)
	_check(pursuit._drift.y > 225, "低帧率丢失冲锋提前量")
	charger.position.x += 90
	pursuit._physics_process(1.0/60.0)
	_check(pursuit._drift == Vector2.ZERO, "传送后应清空趋势")
	charger.free()
	pursuit.free()
	var original := _target(Vector2(120,0))
	var shot := _fire(original)
	shot._physics_process(0.05)
	original.free()
	var dead := _target(Vector2(20,0))
	dead.get_node("HealthComponent").current_health = 0.0
	var far := _target(Vector2(230,0))
	shot._physics_process(0.05)
	_check(not is_instance_valid(shot.target), "重锁了死亡或圈外目标")
	var fresh := _target(Vector2(110,50))
	for i in 10:
		shot._physics_process(1.0/60.0)
	_check(shot.target == fresh, "再次搜索未捕获新目标")
	fresh.free()
	dead.free()
	far.free()
	for i in 155:
		shot._physics_process(1.0/60.0)
	_check(_points.size() == 1 and shot.is_queued_for_deletion(), "丢失后未按寿命清理")
	_arena.queue_free()
	await process_frame
	print("[guidance] ", "PASS" if _errors == 0 else "FAIL")
	quit(1 if _errors else 0)
