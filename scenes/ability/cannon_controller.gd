extends Node
## 坦克炮、榴弹炮和破障炮的公共装填与发射逻辑。
## 装填完毕后保留炮弹，目标进入射界才开火，近战车不会因空转错过贴脸窗口。

const GunFeedback = preload("res://scenes/ability/machine_gun_ability_controller/machine_gun_feedback.gd")

@export var shell_scene: PackedScene
@onready var _timer: Timer = $Timer
@onready var _player := get_tree().get_first_node_in_group("player") as CharacterBody2D
const Shell = preload("res://scenes/ability/shell_profile.gd")
const Cover = preload("res://scenes/Levels/LevelDesert/patrol_cover.gd")
var ammo: Dictionary
var _shell_id := ""
var _locked: Node2D
var _held_direction := Vector2.ZERO
var _mount: Node2D
var _feedback: GunFeedback
var _weapon_id: String
var _base_damage: float
var _range_px: float = 300.0
var _scan_in: float = 0.0
var _reload_bonus: float = 0.0
var _charge_bonus: float = 0.0
var _depth_bonus: int = 0
var fire_rate_per_minute: float
var shell_speed: float


func _ready() -> void:
	_weapon_id = GameManager.get_vehicle_config(GameManager.current_vehicle).get("主武器类型", "")
	var stats: Dictionary = JsonManager.get_category_by_id("主武器类型", _weapon_id)
	fire_rate_per_minute = stats.get("FireRatePerMinute", 60.0)
	shell_speed = stats.get("BulletVelocity", 1000.0)
	if DisplayServer.get_name() != "headless":
		_feedback = GunFeedback.new()
		_feedback.caliber = 2.2 if _weapon_id == "breacher" else 1.8
		add_child(_feedback)
	_timer.one_shot = true
	_timer.process_callback = Timer.TIMER_PROCESS_PHYSICS
	_timer.stop()
	GameEvents.ability_upgrade_added.connect(_on_upgrade_added)
	_on_upgrade_added("", GameManager.current_upgrades)


func _on_upgrade_added(_id: String, upgrades: Dictionary) -> void:
	_shell_id = GameManager.get_meta("shell_id", "")
	ammo = Shell.current(Shell.GUNS.find(_weapon_id))
	shell_speed = ammo.speed
	_range_px = ammo.reach * GlobalFomulaManager.METERS_TO_PIXELS
	_base_damage = GameManager.get_player_base_damage() + ammo.damage_delta
	_scan_in = 0.0
	_locked = null
	_recalculate_all_attributes(upgrades)
	_update_timer_interval()


func _recalculate_all_attributes(_upgrades: Dictionary) -> void:
	pass


func _effect(upgrades: Dictionary, id: String) -> float:
	return UpgradeEffectManager.get_effect(id, upgrades.get(id, {}).get("level", 0))


func _physics_process(delta: float) -> void:
	if not is_instance_valid(_player):
		return
	if GameManager.get_meta("shell_id", "") != _shell_id:
		_on_upgrade_added("", GameManager.current_upgrades)
	_update_timer_interval()
	_mount = _player.get_node_or_null("Visuals/Mount")
	if not _mount and not _timer.is_stopped():
		return
	var origin: Vector2 = _player.global_position
	# 破障炮提前捕捉即将接敌的目标，越过有效射程时仍保留装填。
	var lock_range := _range_px + (75.0 if _mount and _weapon_id == "breacher" else 0.0)
	var ready := _timer.is_stopped()
	_scan_in -= delta
	if _scan_in <= 0.0 or not is_instance_valid(_locked) or not _can_lock(_locked, origin, lock_range):
		if _scan_in > 0 and not is_instance_valid(_locked) and not _free_fire():
			if _mount:
				_mount.track(Vector2.ZERO, delta)
			return
		var candidates: Array[Node2D] = []
		var depth := Shell.depth_mm(ammo, _depth_bonus)
		var blocked: bool = _weapon_id != "howitzer" and ammo.id != "guided" and depth <= Cover.THICKNESS
		for enemy: Node2D in get_tree().get_nodes_in_group("enemy"):
			if not _can_lock(enemy, origin, lock_range):
				continue
			if blocked and Cover.intercept(get_tree(), origin, enemy.global_position, depth, false, ammo.id in ["he","rocket"]) != Vector2.INF:
				continue
			candidates.append(enemy)
		var choice := _choose_target(origin, candidates)
		if not is_instance_valid(_locked) or not candidates.has(_locked) or not ready or ammo.id == "guided":
			_locked = choice
		elif choice and _weapon_id == "breacher" and origin.distance_to(_locked.global_position) > _range_px:
			_locked = choice
		_scan_in = 0.14 if choice else 0.06
	if not is_instance_valid(_locked) and not _free_fire():
		if _mount:
			_mount.track(Vector2.ZERO, delta)
		return
	var handler := WeaponUpgradeHandler.instance
	var velocity: float = shell_speed
	var lead := 0.65
	if handler:
		velocity *= handler.get_bullet_speed_modifier()
		lead = minf(1.0, lead + handler.get_target_computer_accuracy_bonus())
	var aim := Vector2.RIGHT * _range_px
	var close_enough := true
	if _locked:
		aim = _locked.global_position - origin
		close_enough = aim.length() <= _range_px
		if _locked is CharacterBody2D and ammo.id != "guided":
			aim += _locked.velocity * _flight_time(aim.length(), velocity) * lead
	var direction := aim.normalized() if not aim.is_zero_approx() else Vector2.RIGHT
	if handler and _free_fire():
		# 乱射每轮只抽一个方向，扫射/风车则连续旋转。
		if GameManager.current_upgrades.get("chaos_fire",{}).get("level",0) > 0:
			if _held_direction == Vector2.ZERO:
				_held_direction = handler.get_fire_direction_modifier(direction,origin)
			direction = _held_direction
		else:
			direction = handler.get_fire_direction_modifier(direction,origin)
	var windmill: bool = GameManager.current_upgrades.get("windmill",{}).get("level",0) > 0
	if _mount and not _mount.track(direction,delta,windmill):
		# 炮射导弹允许朝快速目标提前出膛，出膛方向仍严格沿真实炮管。
		if ammo.id != "guided" or not _locked or not ExternalMissile.swift(_locked) or _turn_cost(direction) > 0.16:
			return
	if not ready or not close_enough:
		return
	if _mount:
		direction = Vector2.from_angle(_mount.global_rotation)
		_mount.kick()
	_fire(origin, direction, clampf(aim.length(), 1.0, _range_px), velocity)
	_held_direction = Vector2.ZERO
	_scan_in = 0.0
	_timer.start()


func _can_lock(enemy: Node2D, origin: Vector2, reach: float) -> bool:
	if not is_instance_valid(enemy) or enemy.is_queued_for_deletion() or enemy.global_position.distance_squared_to(origin)>reach*reach:
		return false
	var hp := enemy.get_node_or_null("HealthComponent")
	return hp and hp.current_health > 0.0


func _turn_cost(line: Vector2) -> float:
	return absf(angle_difference(_mount.global_rotation,line.angle())) / PI if _mount else 0.0


func _free_fire() -> bool:
	for id: String in ["sweep_fire", "windmill", "chaos_fire"]:
		if GameManager.current_upgrades.get(id, {}).get("level", 0) > 0:
			return true
	return false


func _update_timer_interval() -> void:
	var modifier: float = _reload_bonus + float(GameManager.get_meta("research_bonuses", {}).get("reload",0.0))
	if WeaponUpgradeHandler.instance:
		modifier += WeaponUpgradeHandler.instance.get_fire_rate_modifier()
	if _charge_bonus > 0.0 and _player:
		var motion := _player.get_node_or_null("VelocityComponent")
		if motion and roundi(absf(motion.current_speed) * 3.6 / GlobalFomulaManager.METERS_TO_PIXELS) >= 12:
			modifier += _charge_bonus
	var interval: float = 60.0 / maxf(fire_rate_per_minute * (1.0 + modifier), 1.0)
	if is_equal_approx(_timer.wait_time, interval):
		return
	# 加速、减速和强化只影响剩余的装填进度。
	if not _timer.is_stopped():
		_timer.start(maxf(interval * _timer.time_left / _timer.wait_time, 0.00001))
	_timer.wait_time = interval


func _fire(origin: Vector2, direction: Vector2, distance: float, velocity: float) -> void:
	var handler := WeaponUpgradeHandler.instance
	var extra := 0
	var damage := _base_damage
	if handler:
		extra = handler.on_weapon_fire()
		damage = handler.get_damage_modifier(damage)
	if _feedback:
		_feedback.fire(origin, direction, _mount.muzzle() if _mount else Vector2.INF)
	_fire_salvo(origin, direction, distance, velocity, damage)
	if handler and handler.check_multi_feed():
		_fire_salvo(origin, direction, distance, velocity, damage)
	for i in extra:
		_fire_salvo(origin, Vector2.from_angle(randf() * TAU), distance, velocity, damage)


func _fire_salvo(origin: Vector2, direction: Vector2, distance: float, velocity: float, damage: float) -> void:
	var handler := WeaponUpgradeHandler.instance
	var count := 1
	var step := deg_to_rad(5.0 if _weapon_id == "tank_gun" else 16.0)
	if handler:
		count = maxi(handler.get_spread_modifier(1), 1)
		step *= handler.get_spread_angle_modifier()
		damage *= handler.get_spread_damage_ratio()
	var radial: bool = GameManager.current_upgrades.get("windmill", {}).get("level", 0) > 0
	for i in count:
		var angle := i * TAU / count if radial else (i - (count - 1) * 0.5) * step
		_launch(origin, direction.rotated(angle), distance, velocity, damage)


func _flight_time(distance: float, velocity: float) -> float:
	return distance / velocity


func _choose_target(_origin: Vector2, candidates: Array[Node2D]) -> Node2D:
	return null if candidates.is_empty() else candidates[0]


func _launch(_origin: Vector2, _direction: Vector2, _distance: float, _velocity: float, _damage: float) -> void:
	pass
