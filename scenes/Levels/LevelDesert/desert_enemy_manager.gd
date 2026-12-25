extends Node
## 试泵巡逻使用分段包抄和末段虫潮，回收任务保留原污染曲线。

const SPAWN_RADIUS: int = 1200  # 大型关卡（19200×10800）生成半径

# 敌人场景
var sand_scarab_scene: PackedScene = preload("res://scenes/game_object/sand_scarab/sand_scarab.tscn")
var spore_caster_scene: PackedScene = preload("res://scenes/game_object/spore_caster/spore_caster.tscn")
var dune_beetle_scene: PackedScene = preload("res://scenes/game_object/charger_enemy/charger_enemy.tscn")
var bloat_tick_scene: PackedScene = preload("res://scenes/game_object/bomber_enemy/bomber_enemy.tscn")
var rust_hulk_scene: PackedScene = preload("res://scenes/game_object/tank_enemy/tank_enemy.tscn")
var acid_spitter_scene: PackedScene = preload("res://scenes/game_object/spitter_enemy/spitter_enemy.tscn")
const NEEDLE_LANCER := preload("res://scenes/game_object/needle_lancer/needle_lancer.tscn")
const Cover = preload("res://scenes/Levels/LevelDesert/patrol_cover.gd")
var _needle_at := 0
var _runner_at := 0
var _workshop := false
var _spawn_clearance: PhysicsShapeQueryParameters2D

# Boss（沙漠关卡暂无 Boss，保留接口）
var boss_titan_scene: PackedScene = preload("res://scenes/game_object/boss_titan/boss_titan.tscn")
var boss_hive_scene: PackedScene = preload("res://scenes/game_object/boss_hive/boss_hive.tscn")

@export var arena_time_manager: Node
@export var map_center: Vector2 = Vector2(9600, 5400)  # 大型地图中心（19200×10800）

@onready var timer: Timer = $Timer

var base_spawn_time: float = 0.0
var enemy_table: WeightedTable = WeightedTable.new()
var number_to_spawn: int = 1

# 区域
enum RegionType { NONE = 0, REGION_TYPE_1 = 1, REGION_TYPE_2 = 2, REGION_TYPE_3 = 3 }
const GROUP_RANDOM_ENEMY: String = "random_enemy"
const GROUP_FIXED_ENEMY: String = "fixed_enemy"

var current_region_type: int = RegionType.NONE
var random_enemy_count: int = 0
var boss_spawned: bool = false
var tracked_enemies: Array[Node2D] = []

# 难度
var mission_difficulty: int = 1
var patrol: bool = false
var patrol_stage: int = 0
var patrol_spawns: int = 0

# 每轮 4 秒预告，前后两列交错收拢。空隙是进入角度，不是无伤通道。
const SwarmGuide = preload("res://scenes/Levels/LevelDesert/swarm_guide.gd")
const SWARM_START: float = 540.0
const SWARM_PERIOD: float = 20.0
const SWARM_NOTICE: float = 4.0
const SWARM_DURATION: Array[float] = [14.5, 15.5, 19.0]
const SWARM_INTERVAL: Array[float] = [0.72, 0.62, 0.52]
const FIELD: Rect2 = Rect2(24, 24, 19152, 10752)
var swarm_wave: int = 0
var swarm_gap: Vector2 = Vector2.ZERO
var swarm_active: bool = false
var swarm_spawned: int = 0
var swarm_returned: int = 0
var _swarm_beat: int = 0
var _beat: int = 0

# 起始秒、全场存活上限、每只增援间隔、生命系数、精英概率
const PATROL_STAGES: Array[Array] = [
	[0,   12, 1.05, 1.00, 0.00],
	[45,  16, 0.96, 1.08, 0.02],
	[120, 20, 0.96, 1.16, 0.03],
	[210, 25, 0.85, 1.22, 0.04],
	[300, 30, 0.74, 1.31, 0.05],
	[450, 38, 0.61, 1.40, 0.06],
	[540, 60, 0.45, 1.56, 0.06],
]


func get_difficulty_hp_multiplier() -> float:
	match mission_difficulty:
		1: return 1.0
		2: return 1.2
		3: return 1.5
		4: return 1.8
		5: return 2.2
		_: return 1.0

func get_difficulty_spawn_bonus() -> int:
	return max(0, (mission_difficulty - 1) * 2)

func get_difficulty_elite_chance() -> float:
	if patrol:
		return PATROL_STAGES[patrol_stage][4]
	match mission_difficulty:
		1: return 0.10
		2: return 0.13
		3: return 0.18
		4: return 0.23
		5: return 0.28
		_: return 0.10


func _ready() -> void:
	var mission: Dictionary = MissionData.get_mission(GameManager.current_mission_id)
	mission_difficulty = int(mission.get("difficulty", 1))

	# 沙漠关卡的敌人权重：偏向基础近战
	patrol = GameManager.current_mission_id == "recon_patrol"
	_workshop = patrol and GameManager.get_meta("workshop_demo", false)
	if patrol:
		enemy_table.add_item(sand_scarab_scene, 10)
	else:
		_fill_desert_table()

	base_spawn_time = timer.wait_time
	if timer and not timer.timeout.is_connected(_on_timer_timeout):
		timer.timeout.connect(_on_timer_timeout)
	if arena_time_manager and not arena_time_manager.arena_difficulty_increased.is_connected(_on_arena_difficulty_increased):
		arena_time_manager.arena_difficulty_increased.connect(_on_arena_difficulty_increased)

	if mission_difficulty >= 3:
		var speed_factor: float = 1.0 - 0.05 * float(mission_difficulty - 2)
		timer.wait_time = max(base_spawn_time * speed_factor, 0.3)
		base_spawn_time = timer.wait_time


func _fill_desert_table() -> void:
	enemy_table.add_item(sand_scarab_scene, 5)
	enemy_table.add_item(spore_caster_scene, 2)
	enemy_table.add_item(dune_beetle_scene, 2)
	enemy_table.add_item(bloat_tick_scene, 1)
	enemy_table.add_item(rust_hulk_scene, 1)
	enemy_table.add_item(acid_spitter_scene, 1)

func _update_patrol(elapsed: float) -> void:
	while patrol_stage + 1 < PATROL_STAGES.size() and elapsed >= PATROL_STAGES[patrol_stage + 1][0]:
		patrol_stage += 1
		match patrol_stage:
			1: enemy_table.add_item(dune_beetle_scene, 3)
			2:
				enemy_table.add_item(spore_caster_scene, 2)
				enemy_table.add_item(rust_hulk_scene, 1)
			3: enemy_table.add_item(bloat_tick_scene, 1)
			4: enemy_table.add_item(acid_spitter_scene, 1)
			5: enemy_table.add_item(dune_beetle_scene, 2)
			6: enemy_table.add_item(sand_scarab_scene, 6)
	# 一分钟中先松后紧，成对到场。每个节拍优先维持前方的可见压力。
	_beat += 1
	var beat: float = fmod(elapsed, 60.0)
	var interval: float = PATROL_STAGES[patrol_stage][2]
	if patrol_stage > 0:
		if beat < 9.0:
			interval *= 1.5
		elif beat >= 41.0:
			interval *= 0.74
	number_to_spawn = 2 if _beat % 3 == 0 and patrol_spawns >= 3 else 1
	timer.wait_time = interval * number_to_spawn


func _visible_area(origin: Vector2) -> Rect2:
	# 采用实际缩放和相机边界，留出一只精英的尺寸与相机跟随偏差。
	var camera: Camera2D = get_node("../GameCamera")
	var half: Vector2 = camera.get_viewport_rect().size * 0.5 / camera.zoom
	var center: Vector2 = origin.clamp(half, Vector2(19200, 10800) - half)
	return Rect2(center - half, half * 2.0).grow(44.0)


func _entry(origin: Vector2, ray: Vector2, visible: Rect2) -> Vector2:
	# 横向半幅约 356px，纵向半幅约 200px。远角用第二圈场外入口。
	for radius: float in [345.0, 421.0, 480.0, 900.0]:
		var point: Vector2 = origin + ray * radius
		if FIELD.has_point(point) and not visible.has_point(point):
			if _workshop and _inside_cover(point):
				continue
			return point
	return Vector2.INF


func _inside_cover(point: Vector2) -> bool:
	if _spawn_clearance == null:
		var hull := CircleShape2D.new()
		hull.radius = 16.0
		_spawn_clearance = PhysicsShapeQueryParameters2D.new()
		_spawn_clearance.shape = hull
		_spawn_clearance.collision_mask = Cover.COVER_LAYER
	_spawn_clearance.transform = Transform2D(0.0, point)
	return not get_viewport().world_2d.direct_space_state.intersect_shape(_spawn_clearance, 1).is_empty()


func _patrol_position(player: Node2D) -> Vector2:
	var origin: Vector2 = player.global_position
	var visible: Rect2 = _visible_area(origin)
	var angle: float = player.rotation
	if patrol_spawns > 0:
		var velocity: Vector2 = player.velocity
		if velocity.length_squared() > 625.0:
			angle = velocity.angle()
		# 车头阻截、交替侧翼和散兵，第一只仍从正前方来。
		match _beat % 5:
			0: angle += randf_range(-PI, PI)
			1, 3: angle += randf_range(-0.35, 0.35)
			_: angle += randf_range(0.54, 1.24) * (-1 if _beat % 5 == 2 else 1)
	for i: int in 8:
		var point: Vector2 = _entry(origin, Vector2.from_angle(angle + i * PI / 4.0), visible)
		if point != Vector2.INF:
			return point
	return Vector2.INF


func _return_straggler(origin: Vector2, point: Vector2) -> bool:
	# 只回收已脱战而且远离画面的追兵，保留受伤、精英和掉落状态。
	var visible: Rect2 = _visible_area(origin).grow(64.0)
	# 镜头贴墙时画外入口可能远达 900px，留出接近时间，防止刚入场就再次调位。
	var distance: float = 905.0 if visible.get_center().distance_squared_to(origin) > 1.0 else 510.0
	for enemy: Node2D in tracked_enemies:
		if not is_instance_valid(enemy) or visible.has_point(enemy.global_position):
			continue
		if enemy.global_position.distance_squared_to(origin) < distance * distance:
			continue
		if enemy.get_meta("entry_beat", -1) == _beat:
			continue
		enemy.set_meta("entry_beat", _beat)
		if enemy.is_in_group("needle_lancer"):
			enemy.disable_aiming(0.5)
		enemy.global_position = point
		enemy.reset_physics_interpolation()
		return true
	return false


func _exit_tree() -> void:
	if timer and timer.timeout.is_connected(_on_timer_timeout):
		timer.timeout.disconnect(_on_timer_timeout)
	if arena_time_manager and arena_time_manager.arena_difficulty_increased.is_connected(_on_arena_difficulty_increased):
		arena_time_manager.arena_difficulty_increased.disconnect(_on_arena_difficulty_increased)


func get_spawn_position() -> Vector2:
	var player: Node2D = get_tree().get_first_node_in_group("player") as Node2D
	if player == null:
		return map_center

	if patrol:
		return _patrol_position(player)
	var spawn_position: Vector2 = Vector2.ZERO
	var random_direction: Vector2 = Vector2.RIGHT.rotated(randf_range(0, TAU))
	for i in 4:
		spawn_position = player.global_position + (random_direction * SPAWN_RADIUS)
		var additional_check_offset: Vector2 = random_direction * 20
		var query: PhysicsRayQueryParameters2D = PhysicsRayQueryParameters2D.create(
			player.global_position, spawn_position + additional_check_offset, 1)
		var result: Dictionary = get_tree().root.world_2d.direct_space_state.intersect_ray(query)
		if result.is_empty():
			break
		else:
			random_direction = random_direction.rotated(deg_to_rad(90))
	return spawn_position


func _on_timer_timeout() -> void:
	var player: Node2D = get_tree().get_first_node_in_group("player") as Node2D
	if patrol:
		var elapsed: float = arena_time_manager.get_time_elapsed()
		_update_patrol(elapsed)
		if elapsed >= SWARM_START - SWARM_NOTICE:
			if player != null and current_region_type != RegionType.NONE:
				_swarm_tick(player, elapsed)
			timer.start()
			return
	timer.start()
	if player == null:
		return
	if current_region_type == RegionType.NONE:
		return
	if patrol:
		for i: int in mini(3, 1 + patrol_stage / 2):
			var point: Vector2 = _patrol_position(player)
			if point == Vector2.INF or not _return_straggler(player.global_position, point):
				break
	var max_enemies: int = calculate_max_random_enemies()
	if random_enemy_count >= max_enemies:
		return
	for i in number_to_spawn:
		if random_enemy_count >= max_enemies:
			break
		spawn_random_enemy()


func _swarm_tick(player: Node2D, elapsed: float) -> void:
	var wave: int = clampi(1 + floori((elapsed - SWARM_START + SWARM_NOTICE) / SWARM_PERIOD), 1, 3)
	var start: float = SWARM_START + (wave - 1) * SWARM_PERIOD
	var origin: Vector2 = player.global_position
	# 每轮提前锁定一个世界方向。只有偏离路线、快要撞墙才重新找出口。
	if wave != swarm_wave or not FIELD.has_point(origin + swarm_gap * 460.0):
		swarm_gap = _select_gap(player)
	if wave != swarm_wave:
		if swarm_wave == 0 and has_node("../CanvasLayer"):
			var guide: SwarmGuide = SwarmGuide.new()
			guide.manager = self
			guide.player = player
			get_node("../CanvasLayer").add_child(guide)
		swarm_wave = wave
		_swarm_beat = 0
	var remaining: float = start + SWARM_DURATION[wave - 1] - elapsed
	swarm_active = elapsed >= start and remaining > 0.0
	if not swarm_active:
		timer.wait_time = 0.20
		return
	timer.wait_time = clampf(remaining, 0.04, SWARM_INTERVAL[wave - 1])
	# 前两轮单双列交替压入，末轮持续双列。换向空隙中不增援。
	var ranks: int = 2 if _swarm_beat % 2 == 0 or wave == 3 else 1
	var velocity: Vector2 = player.velocity
	var cutoff: float = swarm_gap.angle_to(velocity) if velocity.length_squared() > 625.0 else 0.0
	for rank: int in ranks:
		for side: int in [-1, 1]:
			var point: Vector2 = _flank_position(origin, side, rank, cutoff)
			if point == Vector2.INF:
				continue
			# 奇偶拍交换补员顺序。若只调回远处追兵，高速直行会使整波没有新虫加入。
			var room: bool = random_enemy_count < calculate_max_random_enemies()
			var fresh: bool = side == (-1 if _swarm_beat % 2 else 1)
			if room and fresh:
				spawn_random_enemy(point)
			elif _return_straggler(origin, point):
				swarm_returned += 1
			elif room:
				spawn_random_enemy(point)
	_swarm_beat += 1


func _select_gap(player: Node2D) -> Vector2:
	var best: Vector2 = Vector2.RIGHT
	var best_cost: float = INF
	for i: int in 16:
		var direction: Vector2 = Vector2.from_angle(player.rotation + i * TAU / 16.0)
		if not FIELD.has_point(player.global_position + direction * 1750.0):
			continue
		var cost: float = 1.0 - player.transform.x.normalized().dot(direction)
		# 下一轮从不同方位压上，避免一直向前就能通过三轮。
		if swarm_wave > 0 and swarm_gap.dot(direction) > 0.76:
			cost += 3.0
		for enemy: Node2D in tracked_enemies:
			if not is_instance_valid(enemy):
				continue
			var offset: Vector2 = enemy.global_position - player.global_position
			if offset.length_squared() < 550.0 * 550.0 and direction.dot(offset.normalized()) > 0.8:
				cost += 1.5 - offset.length() / 550.0
		if cost < best_cost:
			best = direction
			best_cost = cost
	return best


func _flank_position(origin: Vector2, side: int, rank: int = 0, cutoff: float = 0.0) -> Vector2:
	var visible: Rect2 = _visible_area(origin)
	var angle: float = 17.0 + (_swarm_beat % 4) * 8.0 + rank * 39.0
	# 偏离缺口后，近侧一列从行进方向阻截。两侧都不会在青色箭头内刷新。
	if rank == 0 and cutoff * side > deg_to_rad(32.0):
		angle = minf(168.0, rad_to_deg(absf(cutoff))) + (_swarm_beat % 3 - 1) * 8.0
	for degrees: float in [angle, 31.0, 85.0, 126.0, 165.0]:
		var point: Vector2 = _entry(origin, swarm_gap.rotated(deg_to_rad(degrees) * side), visible)
		if point != Vector2.INF:
			return point
	return Vector2.INF


func _on_arena_difficulty_increased(arena_difficulty: int) -> void:
	if patrol:
		return
	var time_off: float = (.1 / 12) * arena_difficulty
	time_off = min(time_off, .7)
	timer.wait_time = base_spawn_time - time_off
	if (arena_difficulty % 6) == 0:
		number_to_spawn += 1

	# 精英波事件：每隔一段时间触发一波精英
	if (arena_difficulty % 10) == 0 and arena_difficulty > 0:
		_spawn_elite_wave(2 + int(arena_difficulty / 10.0))


func set_current_region(region_type: int) -> void:
	current_region_type = region_type


func calculate_point_pollution() -> float:
	var global_pollution: int = GameManager.pollution
	return 1000.0 + global_pollution


func calculate_max_random_enemies() -> int:
	if patrol:
		return PATROL_STAGES[patrol_stage][1]
	var point_pollution: float = calculate_point_pollution()
	var bonus: int = get_difficulty_spawn_bonus()
	# 大型关卡（19200×10800）：更高的生成上限，确保大地图不空旷
	return int(18 + point_pollution / 600.0) + bonus


func calculate_enemy_property_multiplier() -> float:
	if patrol:
		# 新游戏 7000 污染是巡逻基准，连续失败仍可重试。
		var pollution_factor: float = clampf(1.0 + (GameManager.pollution - 7000) / 20000.0, 0.85, 1.25)
		return PATROL_STAGES[patrol_stage][3] * pollution_factor
	var point_pollution: float = calculate_point_pollution()
	return 1.0 + point_pollution / 1000.0


# 装甲单位穿深和爆炸伤害分档，使不同车体有各自能挡住的敌人。
func _patrol_stats(enemy: Node2D) -> Dictionary:
	var late: int = int(patrol_stage >= 4)
	if enemy.is_in_group("needle_lancer"):
		return {"max_health":7, "armor_thickness":2.0, "armor_coverage":0.10,
			"base_damage":1, "hard_attack_depth_mm":1}
	if enemy is RustHulk:
		return {"max_health": 30, "armor_thickness": 100.0 if enemy.enemy_rank else 45.0,
			"base_damage": 4 + late, "hard_attack_depth_mm": 320}
	if enemy is DuneBeetle:
		return {"max_health": 13, "armor_thickness": 10.0, "armor_coverage": 0.30,
			"base_damage": 3, "hard_attack_depth_mm": 120}
	if enemy is BloatTick:
		return {"max_health": 9, "base_damage": 6 + late, "hard_attack_depth_mm": 220}
	if enemy is SporeCaster:
		return {"max_health": 13, "base_damage": 4, "hard_attack_depth_mm": 55}
	if enemy is AcidSpitter:
		return {"max_health": 16, "base_damage": 6, "hard_attack_depth_mm": 320 if enemy.enemy_rank else 220}
	# 末段甲虫斜切车头，精英能撕穿轮式车的均质钢。
	var surge := patrol_stage == 6
	return {"max_health": 15, "base_damage": 2 + late + int(surge),
		"hard_attack_depth_mm": 65 if late and enemy.enemy_rank else 1}


func initialize_enemy_properties(enemy: Node2D, is_random: bool = true) -> void:
	var properties: Dictionary = {}
	var multiplier: float = calculate_enemy_property_multiplier()
	var base_health: float = 20.0
	if enemy is SandScarab:
		base_health = 20.0
	elif enemy is SporeCaster:
		base_health = 15.0
	elif enemy is DuneBeetle:
		base_health = 12.0
	elif enemy is BloatTick:
		base_health = 8.0
	elif enemy is RustHulk:
		base_health = 40.0
	elif enemy is AcidSpitter:
		base_health = 18.0
	if patrol:
		properties = _patrol_stats(enemy)
		base_health = properties["max_health"]
		if enemy is SandScarab:
			enemy.velocity_component.max_speed = [72, 76, 80, 83, 88, 94, 106][patrol_stage]
			enemy.intercept = patrol_stage >= 4 and patrol_spawns % 3 != 0
			# 末轮增援中混入赤壳斥候。分散切入，能追上巡航中的轮车，增压仍可甩开。
			if _workshop and is_random and patrol_stage >= 3 and not enemy.enemy_rank and patrol_spawns >= _runner_at and not get_tree().has_group("fast_runner"):
				_runner_at = patrol_spawns + (48 if swarm_active else 24)
				enemy.become_runner()
				base_health = 8.0
				properties.merge({"armor_thickness":2.0,"base_damage":3,"hard_attack_depth_mm":60},true)
			elif patrol_stage == 6 and patrol_spawns % 3 == 1:
				enemy.visuals.modulate = Color(1.35, 0.55, 0.47)
				enemy.velocity_component.max_speed = 126
				properties.merge({"armor_thickness": 35.0, "armor_coverage": 0.60,
					"base_damage": 5, "hard_attack_depth_mm": 90}, true)
		if enemy is RustHulk:
			enemy.velocity_component.max_speed = 45
	properties["max_health"] = base_health * multiplier * get_difficulty_hp_multiplier()
	if enemy.has_method("initialize_enemy"):
		enemy.initialize_enemy(properties)
	if is_random:
		enemy.add_to_group(GROUP_RANDOM_ENEMY)
		_track_enemy(enemy)
	else:
		enemy.add_to_group(GROUP_FIXED_ENEMY)


func spawn_random_enemy(position_override: Vector2 = Vector2.INF) -> void:
	var enemy_scene: PackedScene = enemy_table.pick_item()
	if enemy_scene == null:
		return
	var point: Vector2 = get_spawn_position() if position_override == Vector2.INF else position_override
	if point == Vector2.INF:
		return
	# 第 2 分钟起稳定混入针脊虫。分开到场，不在高密度末段铺满多重锁定线。
	if _workshop and patrol_stage >= 2 and patrol_spawns >= _needle_at and get_tree().get_node_count_in_group("needle_lancer") < 2:
		enemy_scene = NEEDLE_LANCER
		_needle_at = patrol_spawns + (56 if swarm_active else 34)
	var enemy: Node2D = enemy_scene.instantiate() as Node2D
	var entities_layer: Node = get_tree().get_first_node_in_group("entities_layer")
	if entities_layer == null:
		add_child(enemy)
	else:
		entities_layer.add_child(enemy)
	enemy.global_position = point
	if position_override != Vector2.INF:
		swarm_spawned += 1

	var is_elite_spawn: bool = enemy_scene != NEEDLE_LANCER and randf() < get_difficulty_elite_chance()
	if is_elite_spawn:
		enemy.scale = Vector2(1.5, 1.5)
		if enemy.get("enemy_rank") != null:
			enemy.enemy_rank = 1

	initialize_enemy_properties(enemy, true)
	if patrol:
		enemy.set_meta("entry_beat", _beat)
		patrol_spawns += 1
		if patrol_spawns <= 3:
			enemy.get_node("VialDropComponent").drop_percent = 1.0

	if is_elite_spawn:
		if enemy.has_node("HealthComponent"):
			var hc: Node = enemy.get_node("HealthComponent")
			hc.max_health *= 2.0 if patrol else 3.0
			hc.current_health = hc.max_health
		if enemy.has_node("VialDropComponent"):
			enemy.get_node("VialDropComponent").drop_percent = 1.0


func spawn_boss(boss_id: String = "boss_titan") -> void:
	# 沙漠关卡暂无 Boss，保留接口
	pass


func _spawn_elite_wave(count: int) -> void:
	"""生成一波精英敌人"""
	var player: Node2D = get_tree().get_first_node_in_group("player") as Node2D
	if player == null:
		return
	var entities_layer: Node = get_tree().get_first_node_in_group("entities_layer")
	if entities_layer == null:
		return
	print("[DesertEM] 精英波! 数量=%d" % count)
	for i in count:
		var enemy_scene: PackedScene = enemy_table.pick_item()
		if enemy_scene == null:
			continue
		var enemy: Node2D = enemy_scene.instantiate() as Node2D
		entities_layer.add_child(enemy)
		# 在玩家周围随机方向生成
		var angle: float = randf_range(0, TAU)
		enemy.global_position = player.global_position + Vector2.RIGHT.rotated(angle) * (SPAWN_RADIUS * 0.8)
		# 强制精英
		enemy.scale = Vector2(1.5, 1.5)
		if enemy.get("enemy_rank") != null:
			enemy.enemy_rank = 1
		initialize_enemy_properties(enemy, true)
		if enemy.has_node("HealthComponent"):
			var hc: Node = enemy.get_node("HealthComponent")
			hc.max_health *= 3.0
			hc.current_health = hc.max_health
		if enemy.has_node("VialDropComponent"):
			enemy.get_node("VialDropComponent").drop_percent = 1.0


func _track_enemy(enemy: Node2D) -> void:
	if enemy == null or tracked_enemies.has(enemy):
		return
	random_enemy_count += 1
	tracked_enemies.append(enemy)
	if enemy.has_node("HealthComponent"):
		var hc: Node = enemy.get_node("HealthComponent")
		var death_callback: Callable = _on_random_enemy_died.bind(enemy)
		if not hc.died.is_connected(death_callback):
			hc.died.connect(death_callback)


func _on_random_enemy_died(enemy: Node2D) -> void:
	if enemy in tracked_enemies:
		tracked_enemies.erase(enemy)
		random_enemy_count = max(0, random_enemy_count - 1)
	var level_script: Node = get_parent()
	if level_script and level_script.has_method("notify_enemy_killed"):
		level_script.notify_enemy_killed(enemy)
