extends "res://demo/patrol.gd"
## 两种训练沿用巡逻的车辆、装甲、弹种与升级界面。独立布置目标，不触发试泵结算。

const Grounds := preload("res://demo/training/grounds.gd")
const Guide := preload("res://demo/training/guide.gd")
const Ammo := preload("res://demo/ammunition.gd")
const Shell := preload("res://scenes/ability/shell_profile.gd")
const Ironback := preload("res://demo/training/ironback.gd")
const IRONBACK := preload("res://demo/training/ironback.tscn")
const VIAL := preload("res://scenes/game_object/experience_vial/experience_vial.tscn")
const DRIVE_STEPS := 5
const ARMOR_PHASE := 5
const FIRE_STEPS := ARMOR_PHASE + 1
const STOP_TIME := 0.75
const SWARM_COUNT := 11
const FIRE_COUNT := SWARM_COUNT + 1
const CORE_DEPTH := 90
const CORE_LIMIT := 3
var driving := true
var phase := 0
var car: CharacterBody2D
var waypoint := Vector2.INF
var marker := ""
var park_progress := 0.0
var switched := false
var _initial_ammo := ""
var _elapsed := 0.0
var _reserve_time := 0.0
var _spawns := 0
var _needle: Node2D
var ironback: Ironback
var cores := 0


func _setup_objectives() -> void:
	driving = GameManager.get_meta("training_id","drive") == "drive"
	objective_manager.add_objective({"id":"training","display_name":"桥头试车" if driving else "靶场来客"})


func _configure_level() -> void:
	$EnemyManager.timer.stop()
	$ArenaTimeUI.hide()
	$ObjectiveHUDLayer.hide()
	car = _get_player()
	_initial_ammo = Ammo.active()
	car.get_node("PhantomCamera2D").zoom = Vector2.ONE * 2.25
	$GameCamera.zoom = Vector2.ONE * 2.25
	$ExperienceManager.target_experience = 3
	GameEvents.experience_updated.emit(0,3)
	car.get_node("PickupArea2D").scale = Vector2.ONE * 8.0
	var status := PatrolStatus.new()
	status.player = car
	status.experience = $ExperienceManager
	$CanvasLayer/UserInterface.add_child(status)
	var guide := Guide.new()
	guide.lesson = self
	$CanvasLayer.add_child(guide)
	if driving:
		_drive_goal()


func _finish(won: bool) -> void:
	if GameManager.mission_resolved:
		return
	GameManager.mission_resolved = true
	GameManager.set_process(false)
	get_tree().paused = true
	$CanvasLayer.hide()
	$Dispatch.show_training_result(won)


func step_count() -> int:
	return DRIVE_STEPS if driving else FIRE_STEPS


func _step() -> void:
	phase += 1
	_elapsed = 0.0
	waypoint = Vector2.INF
	if driving:
		$Regions/TerrainZones.current = phase
		$Regions/TerrainZones.queue_redraw()
		if phase < DRIVE_STEPS:
			_drive_goal()
	elif phase == ARMOR_PHASE:
		ironback = IRONBACK.instantiate()
		ironback.position = $Entities.to_local(_field_point(Vector2.from_angle(car.rotation) * 252.0))
		$Entities.add_child(ironback)
		ironback.health_component.died.connect(notify_enemy_killed.bind(ironback))
	elif phase == FIRE_STEPS:
		_clear_cores()


func _process(delta: float) -> void:
	if GameManager.mission_resolved or not is_instance_valid(car):
		return
	_elapsed += delta
	if phase >= step_count():
		if _elapsed >= 1.35:
			objective_manager.report_complete("training")
	elif driving:
		_drive(delta)
	else:
		_fire(delta)


func _drive_goal() -> void:
	waypoint = $Regions/TerrainZones.to_global(Grounds.COURSE[phase])
	marker = ["旗门 01","旗门 02","木桥","出口","停车区"][phase]


func gate_radius() -> float:
	return Grounds.DRIVE_RADIUS[mini(phase,DRIVE_STEPS-1)]


func _drive(delta: float) -> void:
	var inside := car.global_position.distance_to(waypoint) <= gate_radius()
	if phase == DRIVE_STEPS-1:
		if inside and car.velocity.length() < 2.0:
			park_progress = minf(1.0,park_progress+delta/STOP_TIME)
			if park_progress >= 1.0:
				_step()
		else:
			park_progress = 0.0
	elif inside:
		_step()


func _fire(delta: float) -> void:
	if _initial_ammo != Ammo.active():
		switched = true
	var enemy: Node2D = _closest(get_tree().get_nodes_in_group("enemy"))
	waypoint = Vector2.INF
	if enemy:
		waypoint = enemy.global_position
		marker = "接敌"
	match phase:
		0:
			# 第一对从不同方向入场，炮塔需要越过车尾换向。
			if _spawns == 0 and _elapsed >= 1.3:
				_spawn(Vector2(320,-60))
			elif _spawns == 1 and _elapsed >= 4.5:
				_spawn(Vector2(-285,115))
			if patrol_kills >= 2:
				_step()
		1:
			if switched and _elapsed >= 1.25:
				_step()
		2:
			if _spawns < 5 and _elapsed >= 1.1 + (_spawns-2)*1.2:
				# 两瓶从虫身上掉，最后一瓶由靶场提供。近距离碾压也不会提前跳过拾取教学。
				_spawn([Vector2(280,95),Vector2(260,15),Vector2(278,-85)][_spawns-2],_spawns < 4)
			if patrol_kills >= 5:
				_step()
				if $ExperienceManager.current_level == 1:
					_drop_supply()
		3:
			# 真实拾取事件会打开三选一，完成选牌、解除暂停后才进入实战。
			if $ExperienceManager.current_level > 1:
				_step()
				return
			var vials: Array[Node] = []
			for child in $Entities.get_children():
				if child.scene_file_path == VIAL.resource_path and not child.is_queued_for_deletion():
					vials.append(child)
			var vial := _closest(vials)
			if vial:
				waypoint = vial.global_position
				marker = "能量瓶"
				_reserve_time = 0.0
			else:
				# 兼容会转化掉落的配件。只补实体瓶，不直接加经验或代选卡片。
				_reserve_time += delta
				if _reserve_time > 1.0:
					_reserve_time = 0.0
					_drop_supply()
		4:
			if _spawns < SWARM_COUNT and _elapsed >= 2.0 + (_spawns-5)*1.85:
				var offsets := [Vector2(-292,-56), Vector2(301,99), Vector2(266,-92),
					Vector2(335,-23), Vector2(-311,105), Vector2(302,95)]
				_spawn(offsets[_spawns-5],false,_spawns == 5)
			if is_instance_valid(_needle) and _needle.health_component.current_health > 0:
				waypoint = _needle.global_position
				marker = "针脊虫"
			if patrol_kills >= SWARM_COUNT:
				_step()
		ARMOR_PHASE:
			marker = "铁背巨甲"
			if patrol_kills >= FIRE_COUNT:
				_step()


func training_depth() -> int:
	return cores * CORE_DEPTH if not driving and phase == ARMOR_PHASE else 0


func gun_depth() -> int:
	var gun: Node = car.abilities.get_child(0)
	return Shell.depth_mm(gun.ammo,gun._depth_bonus if "_depth_bonus" in gun else 0)


func _clear_cores() -> void:
	cores = 0
	car.abilities.get_child(0).ammo = Shell.current(Ammo.active_gun())


func _unhandled_input(event: InputEvent) -> void:
	if not event is InputEventKey or event.keycode != KEY_E or not event.pressed or event.echo:
		return
	if get_tree().paused or not is_instance_valid(ironback) or Ammo.active() != Ammo.armor_round(Ammo.active_gun()) or cores >= CORE_LIMIT:
		return
	cores += 1
	# 替换弹药快照，不重置装填计时，也不影响已发射的炮弹。
	car.abilities.get_child(0).ammo = Shell.current(Ammo.active_gun())
	get_viewport().set_input_as_handled()


func _field_point(offset: Vector2) -> Vector2:
	var point := car.global_position + offset
	if not Rect2(24,24,19152,10752).has_point(point):
		point = car.global_position.direction_to(Vector2(9600,5400))*offset.length()+car.global_position
	return point


func _drop_supply() -> void:
	var reserve := VIAL.instantiate() as Node2D
	reserve.position = $Entities.to_local(_field_point(Vector2.from_angle(car.rotation)*296.0))
	$Entities.add_child(reserve)


func _spawn(offset: Vector2, drop := false, needle := false) -> void:
	var prefab: PackedScene = $EnemyManager.NEEDLE_LANCER if needle else $EnemyManager.sand_scarab_scene
	var enemy := prefab.instantiate() as Node2D
	enemy.position = $Entities.to_local(_field_point(offset))
	$Entities.add_child(enemy)
	$EnemyManager.initialize_enemy_properties(enemy,true)
	enemy.get_node("VialDropComponent").drop_percent = 1.0 if drop else 0.0
	_spawns += 1
	if needle:
		_needle = enemy


func _closest(group: Array[Node]) -> Node2D:
	var nearest: Node2D
	var distance := INF
	for node: Node2D in group:
		if not is_instance_valid(node) or node.is_queued_for_deletion():
			continue
		var d := node.global_position.distance_squared_to(car.global_position)
		if d < distance:
			distance = d
			nearest = node
	return nearest


func _steer_hint() -> String:
	var line := waypoint - car.global_position
	var angle := angle_difference(car.rotation,line.angle())
	if phase == DRIVE_STEPS-1:
		if line.length() <= gate_radius():
			return "W + S   刹停，稳住车身" if park_progress <= 0.0 else "停稳了，再等一下。"
		if line.length() < 190 and absf(angle) > 2.56:
			return "开过头了，按 S 倒回圈内，再按 W + S 刹停。"
	if absf(angle) > 0.22:
		return "W + A   前进左转，车头对准青色标记。" if angle < 0 else "W + D   前进右转，车头对准青色标记。"
	return "W   加速前进       A / D   微调方向"


func briefing() -> Array:
	# 标题、车内电台、操作提示、右侧即时记录
	if driving:
		if phase >= DRIVE_STEPS:
			return ["停稳了","钥匙先别拔，靶场那边有动静。","试车完成","通过  05 / 05"]
		var job: String = ["开到第一道旗门","向左并入公路","从木桥过河","沿公路驶出桥头","右转，停进白圈"][phase]
		var line: String = ["先听听发动机。看见那对黄旗了吗？","前面左转。入弯前松一松油门，车头更听话。",
			"桥板虽然旧，跑起来可比下水快。","过桥了。沿路再走一段，出口在右手边。",
			"看着地上那个 P，把车停在圈里。"][phase]
		if phase == Grounds.BRIDGE and car.current_terrain == "river":
			line = "下水也能开。慢慢打方向，回到桥面。"
		var distance := roundi(car.global_position.distance_to(waypoint)/GlobalFomulaManager.METERS_TO_PIXELS)
		return [job,line,_steer_hint(),"距目标   %d m" % distance]
	var count := "清除   %d / %d" % [patrol_kills,FIRE_COUNT]
	var gun := Ammo.active_gun()
	var armor_round := Ammo.armor_round(gun)
	var round_name := Ammo.name_for(gun,armor_round)
	var round_label := "%s %s" % [Ammo.CODES[armor_round],round_name]
	match phase:
		0:
			return ["观察自动转炮","这两只交给炮手。仔细看，炮管会跟着目标转。","靠近目标自动开火，炮口短线变青就对准了。",count]
		1:
			if switched:
				return ["换弹完成","好，弹种显示在右下角。","留意炮塔旁的装填进度。",Ammo.name_for(Ammo.active_gun(),Ammo.active())]
			return ["切换一次弹种","弹药箱里有两种弹，装另一种试试。","Q   换弹      %s     /     HE 榴弹" % round_label,Ammo.name_for(gun,Ammo.active())]
		2:
			return ["清理三只甲虫","掉下来的能量瓶别落下，靠近就能捡。","W   前进       A / D   转向       Q   随时换弹",count]
		3:
			return ["回收能量瓶","加上靶场备的那瓶，够你升一次转换器。","开到瓶子附近，升级时点击卡片或按 1 / 2 / 3 选一项。","已回收   %d / 3" % $ExperienceManager.current_experience]
		4:
			if _spawns <= 5 or (is_instance_valid(_needle) and _needle.health_component.current_health > 0):
				return ["躲开针刺，清场","有针脊虫！橙线在瞄准，变红时它就不再追你了。","斜着接近，横移躲过红线，再调头撞它。",count]
			return ["守住靶场","剩下的就交给你。别让虫群围住车身。","朝标记开，进入射程后会自动开火。",count]
		ARMOR_PHASE:
			var core := "破甲芯" if armor_round == "heat" else "穿甲芯"
			var record := "训练%s   × %d" % [core,cores]
			if Ammo.active() != armor_round:
				return ["换上"+round_name,"铁背巨甲！别硬撞，榴弹也炸不透它。","Q   换 %s，看看穿深够不够。" % round_label,record]
			if gun_depth() <= Ironback.ARMOR_MM:
				var needed := ceili(float(Ironback.ARMOR_MM+1-gun_depth()) / CORE_DEPTH)
				var tip := "破甲弹头能打更厚的甲，但伤害比榴弹低。" if armor_round == "heat" else "这身甲撞不动。穿深得比它的甲厚大。"
				return ["叠加穿深",tip,"E   加装靶场%s，每层 +%d mm，还需 %d 层。" % [core,CORE_DEPTH,needed],record]
			return ["击毁铁背巨甲","能打穿了！让它留在射程内，别贴脸。","实战可研究「弹芯改良」，或换高穿深弹种。",record]
	return ["靶场安全","枪响没把它们吓跑，倒把它们引来了。","训练完成",count]
