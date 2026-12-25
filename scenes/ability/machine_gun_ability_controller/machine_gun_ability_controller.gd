extends Node
class_name MachineGunAbilityController

const GunFeedback = preload("res://scenes/ability/machine_gun_ability_controller/machine_gun_feedback.gd")
const Shell = preload("res://scenes/ability/shell_profile.gd")
const Cover = preload("res://scenes/Levels/LevelDesert/patrol_cover.gd")
const MAX_RANGE = 200
var ammo: Dictionary
var _shell_id := ""
var _locked: Node2D
var _loaded := false
var _muzzle := Vector2.INF
var _held_direction := Vector2.ZERO
var _scan_in := 0.0
const FIRE_RATE_MIN = 1
const RECOIL_SPREAD_INCREASE_PER_SHOT_DEG = 0.4
const RECOIL_SPREAD_DECAY_DEG_PER_SEC = 1.5

enum SpreadPattern {
	FOCUSED,  # 集中散射：按散射角在基础方向两侧分布
	UNIFORM,  # 均匀分布：360° 均匀分布（风车）
	RANDOM    # 随机分布：每发独立随机方向（乱射）
}

@export var machine_gun_ability: PackedScene
@export var bullet_lifetime: float = 3.0  # 子弹生存时间（秒）
@export var bullet_penetration: int = 0
@export var bullet_critical_chance: float = 0.0
@export var bullet_critical_damage_multiplier: float = 2.0
@export var spread_count: int = 1
@export var splash_count: int = 0
@export var splash_damage_ratio: float = 0.5
@export var bleed_layers: int = 0
@export var bleed_damage_per_layer: float = 1.0
@export var fire_rate_per_minute: float = 300.0
@export var base_damage: float = 4.0
@export var bullet_speed: float = 1000.0

# 散射角（度）：集中散射时每发弹道相对基础方向的夹角，可被强化影响
var spread_angle_deg: float = 3.0
var fire_rate_bonus: float = 0.0
var _recoil_spread_bonus_deg: float = 0.0
var _feedback: GunFeedback
@onready var _timer: Timer = $Timer

func _ready():
	var stats: Dictionary = JsonManager.get_category_by_id("主武器类型", "machine_gun")
	fire_rate_per_minute = stats.get("FireRatePerMinute", fire_rate_per_minute)
	bullet_speed = stats.get("BulletVelocity", bullet_speed)
	if DisplayServer.get_name() != "headless":
		_feedback = GunFeedback.new()
		add_child(_feedback)
	_timer.timeout.connect(on_timer_timeout)
	GameEvents.ability_upgrade_added.connect(on_ability_upgrade_added)
	
	# 初始化时，根据已有升级重新计算属性
	_recalculate_all_attributes(GameManager.current_upgrades)

func _physics_process(delta: float):
	# 连射、过载会随开火和时间升降，临时加速也会在两次升级之间过期。
	if GameManager.get_meta("shell_id", "") != _shell_id:
		_recalculate_all_attributes(GameManager.current_upgrades)
	_update_timer_interval()
	var player := get_tree().get_first_node_in_group("player") as Node2D
	if player:
		var mount := player.get_node_or_null("Visuals/Mount") as Node2D
		if mount:
			_mounted_aim(player, mount, delta)
	if _recoil_spread_bonus_deg <= 0.0:
		return
	_recoil_spread_bonus_deg = max(_recoil_spread_bonus_deg - RECOIL_SPREAD_DECAY_DEG_PER_SEC * delta, 0.0)

func _update_timer_interval():
	var base_rate = fire_rate_per_minute
	var modifier = 0.0
	
	# 使用 WeaponUpgradeHandler 获取射速修正
	if WeaponUpgradeHandler.instance:
		modifier = WeaponUpgradeHandler.instance.get_fire_rate_modifier()
	
	# 加上原有的机炮专属射速加成
	modifier += fire_rate_bonus + float(GameManager.get_meta("research_bonuses",{}).get("reload",0.0))
	
	var effective_rate = max(base_rate * (1.0 + modifier), FIRE_RATE_MIN)
	var interval: float = 60.0 / effective_rate
	if is_equal_approx(_timer.wait_time, interval):
		return
	# 保留这发已完成的装填比例。start 会同时写入 wait_time，故最后恢复完整周期。
	if not _timer.is_stopped():
		var remaining: float = _timer.time_left / _timer.wait_time
		_timer.start(maxf(interval * remaining, 0.00001))
	_timer.wait_time = interval

func _mounted_aim(player: Node2D, mount: Node2D, delta: float) -> void:
	var origin := player.global_position
	_scan_in -= delta
	if is_instance_valid(_locked) and (_locked.is_queued_for_deletion() or origin.distance_to(_locked.global_position) > MAX_RANGE):
		_locked = null
		_scan_in = 0.0
	if not is_instance_valid(_locked) and _scan_in <= 0.0:
		var best := INF
		var depth := Shell.depth_mm(ammo)
		for enemy: Node2D in get_tree().get_nodes_in_group("enemy"):
			var offset := enemy.global_position-origin
			if enemy.is_queued_for_deletion() or offset.length_squared() > MAX_RANGE*MAX_RANGE:
				continue
			var cost := offset.length() + absf(angle_difference(mount.global_rotation,offset.angle())) * 22.0
			if cost >= best:
				continue
			if depth <= Cover.THICKNESS and Cover.intercept(get_tree(),origin,enemy.global_position,depth,false,ammo.id == "he") != Vector2.INF:
				continue
			best = cost
			_locked = enemy
		_scan_in = 0.05
	var direction := Vector2.ZERO
	if GameManager.current_upgrades.get("chaos_fire",{}).get("level",0)>0:
		if _held_direction == Vector2.ZERO:
			_held_direction = Vector2.from_angle(randf()*TAU)
		direction = _held_direction
	elif is_instance_valid(_locked):
		direction = _resolve_fire_direction(origin,[_locked])
	elif GameManager.current_upgrades.has("windmill") or GameManager.current_upgrades.has("sweep_fire"):
		direction = _resolve_fire_direction(origin,[])
	var windmill: bool = GameManager.current_upgrades.get("windmill",{}).get("level",0) > 0
	if not mount.track(direction,delta,windmill) or direction == Vector2.ZERO or not _loaded:
		return
	_loaded = false
	_timer.start()
	_locked = null
	_scan_in = 0.0
	_held_direction = Vector2.ZERO
	mount.kick()
	_muzzle = mount.muzzle()
	_shoot(origin,Vector2.from_angle(mount.global_rotation))


func on_timer_timeout():
	var player = get_tree().get_first_node_in_group("player") as Node2D
	if player == null:
		return

	if player.has_node("Visuals/Mount"):
		_timer.stop()
		_loaded = true
		return
	var enemies = get_tree().get_nodes_in_group("enemy").filter(func(enemy: Node2D):
		return enemy.global_position.distance_squared_to(player.global_position) < pow(MAX_RANGE, 2)
	)
	# 无敌人时：仅当拥有扫射/风车/乱射（射击方向变更）时仍射击
	if enemies.size() == 0:
		var current_upgrades = GameManager.current_upgrades
		var has_fire_direction_change = (
			current_upgrades.get("sweep_fire", {}).get("level", 0) > 0 or
			current_upgrades.get("windmill", {}).get("level", 0) > 0 or
			current_upgrades.get("chaos_fire", {}).get("level", 0) > 0
		)
		if not has_fire_direction_change:
			return

	_shoot(player.global_position, _resolve_fire_direction(player.global_position,enemies))


func _shoot(player_position: Vector2, fire_direction: Vector2) -> void:
	_apply_recoil_on_fire()
	
	# 通知 WeaponUpgradeHandler 武器发射
	var extra_shot_count = 0
	if WeaponUpgradeHandler.instance:
		extra_shot_count = WeaponUpgradeHandler.instance.on_weapon_fire()

	_fire_shot(player_position, fire_direction)
	
	# 散弹额外射击：每次额外射击使用随机方向
	for i in range(extra_shot_count):
		var random_direction = Vector2.RIGHT.rotated(randf_range(0, TAU))
		_fire_shot(player_position, random_direction)
	
	# 多路供弹：概率免费额外射击
	if WeaponUpgradeHandler.instance and WeaponUpgradeHandler.instance.check_multi_feed():
		_fire_shot(player_position, fire_direction)

func _get_spread_pattern() -> SpreadPattern:
	"""根据当前升级返回弹道分布模式"""
	var current_upgrades = GameManager.current_upgrades
	if current_upgrades.get("windmill", {}).get("level", 0) > 0:
		return SpreadPattern.UNIFORM
	if current_upgrades.get("chaos_fire", {}).get("level", 0) > 0:
		return SpreadPattern.RANDOM
	return SpreadPattern.FOCUSED

func _get_base_spread_angle_deg() -> float:
	var base = spread_angle_deg
	if WeaponUpgradeHandler.instance:
		base *= WeaponUpgradeHandler.instance.get_spread_angle_modifier()
	return base

func _get_recoil_extra_cap_deg(base_spread: float) -> float:
	var cap_modifier = 1.0
	if WeaponUpgradeHandler.instance:
		cap_modifier = WeaponUpgradeHandler.instance.get_recoil_cap_modifier()
	return max(base_spread * 2.0 * cap_modifier, 0.0)

func _apply_recoil_on_fire():
	var base_spread = _get_base_spread_angle_deg()
	var extra_cap = _get_recoil_extra_cap_deg(base_spread)
	if extra_cap <= 0.0:
		_recoil_spread_bonus_deg = 0.0
		return
	_recoil_spread_bonus_deg = min(
		_recoil_spread_bonus_deg + RECOIL_SPREAD_INCREASE_PER_SHOT_DEG,
		extra_cap
	)

func _get_effective_spread_angle_deg() -> float:
	return _get_base_spread_angle_deg() + _recoil_spread_bonus_deg

func _fire_shot(player_position: Vector2, base_direction: Vector2):
	"""
	执行一次射击（处理多弹道逻辑）
	base_direction: 基础射击方向（由外部决定：指向敌人/顺时针旋转/随机方向）
	"""
	# 风车、扩散和机炮专属弹道已在 _recalculate_all_attributes 统一结算。
	var shot_count = maxi(spread_count, 1)
	var pattern = _get_spread_pattern()
	_distribute_bullets(pattern, base_direction, shot_count, player_position)

func _distribute_bullets(pattern: SpreadPattern, base_direction: Vector2, shot_count: int, player_position: Vector2):
	"""根据弹道分布模式发射子弹"""
	match pattern:
		SpreadPattern.FOCUSED:
			# 集中散射：每发按散射角在基础方向两侧分布
			var spread_angle = _get_effective_spread_angle_deg()
			for i in range(shot_count):
				var angle_offset = (float(i) - float(shot_count - 1) / 2.0) * deg_to_rad(spread_angle)
				var bullet_direction = base_direction.rotated(angle_offset)
				_emit_bullet(player_position, bullet_direction)
		SpreadPattern.UNIFORM:
			# 均匀分布：360° 均匀分布（风车）
			var angle_step = TAU / float(shot_count)
			for i in range(shot_count):
				var angle_offset = float(i) * angle_step
				var bullet_direction = base_direction.rotated(angle_offset)
				_emit_bullet(player_position, bullet_direction)
		SpreadPattern.RANDOM:
			# 随机分布：每发独立随机方向（乱射）
			for i in range(shot_count):
				var random_direction = base_direction if i==0 else Vector2.RIGHT.rotated(randf_range(0, TAU))
				_emit_bullet(player_position, random_direction)

func _resolve_fire_direction(player_position: Vector2, enemies: Array) -> Vector2:
	# 先计算基础方向
	var base_direction: Vector2
	if enemies.size() == 0:
		base_direction = Vector2.RIGHT.rotated(randf_range(0, TAU))
	else:
		var nearest_enemy: Node2D = null
		var nearest_distance_squared: float = INF
		
		for enemy in enemies:
			var delta = enemy.global_position - player_position
			var distance_squared = delta.length_squared()
			if distance_squared < nearest_distance_squared:
				nearest_distance_squared = distance_squared
				nearest_enemy = enemy
		
		if nearest_enemy != null:
			var delta: Vector2 = nearest_enemy.global_position - player_position
			if nearest_enemy is CharacterBody2D and WeaponUpgradeHandler.instance:
				var lead: float = WeaponUpgradeHandler.instance.get_target_computer_accuracy_bonus()
				delta += nearest_enemy.velocity * delta.length() / bullet_speed * lead
			if delta.length_squared() >= 0.0001:
				base_direction = delta.normalized()
			else:
				base_direction = Vector2.RIGHT.rotated(randf_range(0, TAU))
		else:
			base_direction = Vector2.RIGHT.rotated(randf_range(0, TAU))
	
	# 使用 WeaponUpgradeHandler 获取方向修正（处理扫射、乱射、风车）
	if WeaponUpgradeHandler.instance:
		return WeaponUpgradeHandler.instance.get_fire_direction_modifier(base_direction, player_position)
	
	return base_direction

func _emit_bullet(player_position: Vector2, direction: Vector2):
	var bullet_instance = machine_gun_ability.instantiate() as MachineGunAbility
	var speed_multiplier = 1.0
	var lifetime_multiplier = 1.0
	if WeaponUpgradeHandler.instance:
		speed_multiplier = WeaponUpgradeHandler.instance.get_bullet_speed_modifier()
		lifetime_multiplier = WeaponUpgradeHandler.instance.get_bullet_lifetime_modifier()
	# 在 add_child 之前设置所有参数，确保 _ready() 中的初始化使用正确的值
	bullet_instance.global_position = player_position
	bullet_instance.direction = direction
	bullet_instance.rotation = direction.angle()
	bullet_instance.bullet_lifetime = bullet_lifetime * lifetime_multiplier
	bullet_instance.ammo = ammo
	bullet_instance.penetration_capacity = bullet_penetration
	bullet_instance.critical_chance = bullet_critical_chance
	bullet_instance.critical_damage_multiplier = bullet_critical_damage_multiplier
	bullet_instance.bullet_speed = bullet_speed * speed_multiplier
	bullet_instance.splash_count = splash_count
	bullet_instance.splash_damage_ratio = splash_damage_ratio
	bullet_instance.bleed_layers = bleed_layers
	bullet_instance.bleed_damage_per_layer = bleed_damage_per_layer
	# 检查扩散效果
	var spread_level = GameManager.current_upgrades.get("spread_shot", {}).get("level", 0)
	if spread_level > 0:
		bullet_instance.has_spread_effect = true
		bullet_instance.spread_damage_ratio = [0.50, 0.40, 0.30][min(spread_level - 1, 2)]
	# 设置controller引用，用于通知暴击
	if bullet_instance.has_method("set_controller"):
		bullet_instance.set_controller(self)
	# 现在才 add_child，此时 _ready() 会使用正确的 penetration_capacity
	get_tree().get_first_node_in_group("foreground_layer").add_child(bullet_instance)
	bullet_instance.set_base_damage(_compute_bullet_damage())
	bullet_instance.set_hits_remaining(bullet_penetration + 1)
	if _feedback:
		_feedback.fire(player_position, direction, _muzzle)

func show_impact(point: Vector2, direction: Vector2, critical: bool, killed: bool, pierced: bool, kind: String) -> void:
	if _feedback:
		_feedback.impact(point, direction, critical, killed, pierced, kind)

func _compute_bullet_damage() -> float:
	var damage = base_damage
	# 使用 WeaponUpgradeHandler 获取伤害修正（在计算护甲之前）
	if WeaponUpgradeHandler.instance:
		damage = WeaponUpgradeHandler.instance.get_damage_modifier(damage)
	return damage

func on_ability_upgrade_added(upgrade_id: String, current_upgrades: Dictionary):
	# 不再累加，而是重新计算所有属性
	_recalculate_all_attributes(current_upgrades)

func _reset_to_base_values():
	"""重置所有属性到基础值。基础伤害来自 GameManager（车型+装甲+主武器）。"""
	fire_rate_bonus = 0.0
	bullet_critical_chance = 0.0
	bullet_critical_damage_multiplier = 2.0  # 基础值
	base_damage = GameManager.get_player_base_damage()  # 与配装一致
	bullet_penetration = 0
	spread_count = 1  # 基础值
	spread_angle_deg = 3.0  # 散射角（度），可被强化修正
	bleed_layers = 0

func _recalculate_all_attributes(current_upgrades: Dictionary):
	"""根据当前所有升级重新计算属性"""
	# 先重置到基础值
	_reset_to_base_values()
	_shell_id = GameManager.get_meta("shell_id","")
	ammo = Shell.current(0)
	base_damage += ammo.damage_delta
	bullet_penetration += ammo.pierce
	_locked = null
	_scan_in = 0.0
	
	# 遍历所有机炮相关升级，累加效果
	for upgrade_id in current_upgrades.keys():
		if not upgrade_id.begins_with("mg_"):
			continue
		
		var level = current_upgrades[upgrade_id].get("level", 0)
		if level <= 0:
			continue
		
		var effect_value = UpgradeEffectManager.get_effect(upgrade_id, level)
		
		match upgrade_id:
			"mg_fire_rate_1", "mg_fire_rate_2", "mg_fire_rate_3":
				fire_rate_bonus += effect_value
			"mg_precision_1", "mg_precision_2", "mg_precision_3":
				bullet_critical_chance += effect_value
			"mg_crit_damage":
				bullet_critical_damage_multiplier += effect_value
			"mg_damage_1", "mg_damage_2":
				base_damage += effect_value
			"mg_penetration":
				bullet_penetration += int(effect_value)
			"mg_spread":
				spread_count += int(effect_value)
			"mg_bleed":
				bleed_layers += int(effect_value)
			"mg_heavy_round":
				# 射速 -10lv%，基础伤害+1lv
				fire_rate_bonus -= 0.10 * float(level)
				base_damage += float(level)
			"mg_he_round":
				# 基础伤害+3，穿透固定为1
				base_damage += 3.0
				bullet_penetration = 1  # 固定为1
			"mg_programmed":
				var cfg: Dictionary = UpgradeEffectManager.get_config("mg_programmed")
				fire_rate_bonus += float(cfg.get("fire_rate_per_level", 0.10)) * float(level)
	
	# 使用 WeaponUpgradeHandler 获取穿透和弹道修正
	if WeaponUpgradeHandler.instance:
		bullet_penetration = WeaponUpgradeHandler.instance.get_penetration_modifier(bullet_penetration)
		spread_count = WeaponUpgradeHandler.instance.get_spread_modifier(spread_count)
	
	var base_spread = _get_base_spread_angle_deg()
	_recoil_spread_bonus_deg = min(_recoil_spread_bonus_deg, _get_recoil_extra_cap_deg(base_spread))
	
	_update_timer_interval()

func on_critical_hit():
	"""当机炮造成暴击时调用此方法（保留用于未来扩展）"""
	# 激射效果已移除，此方法保留用于未来可能的扩展
	pass
