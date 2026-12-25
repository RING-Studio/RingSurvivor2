extends Node

@export var max_speed: int = 40
@export var acceleration: float = 5

var velocity: Vector2 = Vector2.ZERO
## 外力只影响本次位移，不写回敌人下一帧的追击目标速度。
var _push_velocity: Vector2 = Vector2.ZERO
var _slow_expiry: Dictionary[float, int] = {}
var _decoy_attack_at: int = 0

# ========== 车辆物理参数（玩家专用，敌人不使用） ==========
const DRIFT_MIN_ANGLE: float = 15.0
const DRIFT_MIN_SPEED_RATIO: float = 0.4

## 当前标量速度（正=前进，负=倒车）
var current_speed: float = 0.0
## 前进加速度（px/s²）
var forward_acceleration: float = 80.0
## 刹车减速度（px/s²）
var brake_deceleration: float = 150.0
## 自然减速（摩擦，px/s²）
var natural_deceleration: float = 40.0
## 倒车最大速度比例
var reverse_speed_ratio: float = 0.35
## 抓地力系数（越高越跟手，越低越漂移）
var grip_factor: float = 6.0
## 实际移动方向角度（弧度）
var _move_direction_angle: float = 0.0
## 是否使用车辆物理（玩家 true，敌人 false）
var use_vehicle_physics: bool = false
## 漂移角度（度）
var drift_angle: float = 0.0
## 是否正在漂移
var is_drifting: bool = false
var steering: float = 0.0
var _reverse_delay: float = 0.0

## 地形修正
var terrain_zones: Array[TerrainZone] = []
var terrain_speed_multiplier: float = 1.0
var terrain_grip_multiplier: float = 1.0
var immersion_drag := 0.0


func accelerate_to_player():
	var owner_node2d: Node2D = owner as Node2D
	if owner_node2d == null:
		return
	var player: Node2D = get_tree().get_first_node_in_group("player") as Node2D
	if player == null:
		return
	var target: Node2D = player
	if get_tree().get_node_count_in_group("decoy") > 0:
		var pos: Vector2 = owner_node2d.global_position
		var nearest: float = minf(100.0 * 100.0, pos.distance_squared_to(player.global_position))
		for decoy: Node2D in get_tree().get_nodes_in_group("decoy"):
			var distance: float = pos.distance_squared_to(decoy.global_position)
			if distance < nearest and not decoy.is_queued_for_deletion():
				target = decoy
				nearest = distance
		if target != player and nearest < 16.0 * 16.0 and GameManager.combat_time_msec >= _decoy_attack_at:
			if target.has_method("take_damage") and "base_damage" in owner_node2d:
				target.take_damage(owner_node2d.base_damage)
				_decoy_attack_at = GameManager.combat_time_msec + 500
	var direction: Vector2 = (target.global_position - owner_node2d.global_position).normalized()
	accelerate_in_direction(direction)


func apply_slow(amount: float, seconds: float) -> void:
	# 各强度独立过期。同强度的下一次命中刷新持续时间，不叠乘、不覆写 AI 设定的速度。
	if use_vehicle_physics or amount <= 0.0 or seconds <= 0.0:
		return
	var strength: float = minf(amount, 1.0)
	var expiry: int = GameManager.combat_time_msec + roundi(seconds * 1000.0)
	_slow_expiry[strength] = maxi(expiry, _slow_expiry.get(strength, 0))


func accelerate_in_direction(direction: Vector2):
	var desired_velocity: Vector2 = direction * max_speed * terrain_speed_multiplier
	if not _slow_expiry.is_empty():
		var strongest: float = 0.0
		for strength: float in _slow_expiry.keys():
			if GameManager.combat_time_msec >= _slow_expiry[strength]:
				_slow_expiry.erase(strength)
			else:
				strongest = maxf(strongest, strength)
		desired_velocity *= 1.0 - strongest
	velocity = velocity.lerp(desired_velocity, 1 - exp(-acceleration * get_process_delta_time()))


func decelerate():
	accelerate_in_direction(Vector2.ZERO)


func push(impulse: Vector2) -> void:
	_push_velocity = (_push_velocity + impulse).limit_length(340.0)


func move(character_body: CharacterBody2D):
	character_body.velocity = velocity + _push_velocity
	var collided: bool = character_body.move_and_slide()
	if _push_velocity.is_zero_approx():
		velocity = character_body.velocity
		return
	# 敌人仍通过 move_and_slide 移动。碰到墙或其它敌人时只保留切向外力。
	if collided:
		for i: int in character_body.get_slide_collision_count():
			var normal: Vector2 = character_body.get_slide_collision(i).get_normal()
			if _push_velocity.dot(normal) < 0.0:
				_push_velocity = _push_velocity.slide(normal)
	_push_velocity *= exp(-7.0 * get_process_delta_time())
	if _push_velocity.length_squared() < 1.0:
		_push_velocity = Vector2.ZERO


# ========== 车辆物理移动（仅玩家使用） ==========

func steer(delta: float, target: float) -> float:
	# 键盘轻点也能微调，松手与反打时优先回正。
	var rate: float = 15.0 if target * steering < 0.0 else (12.0 if is_zero_approx(target) else 8.0)
	steering = move_toward(steering, target, rate * delta)
	return steering


func vehicle_update(delta: float, throttle: float, facing_angle: float, brake: bool = false) -> void:
	var effective_max_speed: float = float(max_speed) * terrain_speed_multiplier
	var max_forward: float = effective_max_speed
	var max_reverse: float = -effective_max_speed * reverse_speed_ratio

	# W+S 只制动，S 从前进刹停后短暂保留空挡，从静止直接倒车没有等待。
	_reverse_delay = maxf(0.0, _reverse_delay - delta)
	if brake:
		current_speed = move_toward(current_speed, 0.0, brake_deceleration * delta)
		_reverse_delay = 0.0
	elif throttle > 0.01:
		var rate: float = brake_deceleration if current_speed < 0.0 else forward_acceleration
		current_speed = move_toward(current_speed, max_forward * throttle, rate * delta)
		_reverse_delay = 0.0
	elif throttle < -0.01:
		if current_speed > 0.0:
			current_speed = move_toward(current_speed, 0.0, brake_deceleration * delta)
			_reverse_delay = 0.14
		elif _reverse_delay <= 0.0:
			current_speed = move_toward(current_speed, max_reverse * absf(throttle), forward_acceleration * 0.6 * delta)
	else:
		_reverse_delay = 0.0
		current_speed = move_toward(current_speed, 0.0, natural_deceleration * delta)

	# 从公路高速冲入窄河时也要克服水阻。只消除超出涉水上限的惯性，松油和倒车同样生效。
	if immersion_drag > 0.0:
		current_speed = move_toward(current_speed, clampf(current_speed, max_reverse, max_forward), immersion_drag * delta)

	# 松软地表高速过弯时侧向抓地力进一步衰减，满速松沙保留低速的 1/3。
	# 普通沙地和硬地不衰减，驶出松沙后轮胎可重新抓地。
	var loose_surface: float = clampf((1.0 - terrain_grip_multiplier) / 0.3, 0.0, 1.0)
	var effective_grip: float = grip_factor * terrain_grip_multiplier
	effective_grip *= lerpf(1.0, 1.0 / 3.0, loose_surface * get_speed_ratio())
	if abs(current_speed) < 5.0:
		# 极低速时直接跟随车头
		_move_direction_angle = facing_angle
	else:
		var angle_diff: float = wrapf(facing_angle - _move_direction_angle, -PI, PI)
		if absf(steering) < 0.1 or steering * angle_diff < 0.0:
			effective_grip *= 1.0 + loose_surface * 0.9
		_move_direction_angle += angle_diff * (1.0 - exp(-effective_grip * delta))
		# 限制前轮与轨迹的夹角，满级转向强化在淤泥上也能收回车尾。
		var slip: float = wrapf(_move_direction_angle - facing_angle, -PI, PI)
		_move_direction_angle = facing_angle + clampf(slip, -PI / 4.0, PI / 4.0)
		_move_direction_angle = wrapf(_move_direction_angle, -PI, PI)

	# 漂移判定
	drift_angle = rad_to_deg(absf(wrapf(facing_angle - _move_direction_angle, -PI, PI)))
	is_drifting = drift_angle > DRIFT_MIN_ANGLE and current_speed > max_forward * DRIFT_MIN_SPEED_RATIO

	# 合成速度矢量
	velocity = Vector2.RIGHT.rotated(_move_direction_angle) * current_speed


func absorb_impact(speed_loss: float, deflection: float) -> void:
	current_speed *= 1.0 - clampf(speed_loss, 0.0, 0.85)
	_move_direction_angle += deflection
	velocity = Vector2.from_angle(_move_direction_angle) * current_speed
	if get_speed_ratio() <= DRIFT_MIN_SPEED_RATIO:
		is_drifting = false


func vehicle_move(character_body: CharacterBody2D) -> void:
	character_body.velocity = velocity
	var collided: bool = character_body.move_and_slide()
	velocity = character_body.velocity
	# 初始倒车的第一帧速度可能不足 1 px/s。仅在实际碰撞后投影，避免低速起步被清零。
	if collided:
		# FLOATING 正面撞墙时仍可能保留输入速度。去掉朝墙分量，保留沿墙滑动与倒车。
		for i: int in character_body.get_slide_collision_count():
			var normal: Vector2 = character_body.get_slide_collision(i).get_normal()
			if velocity.dot(normal) < 0.0:
				velocity = velocity.slide(normal)
		character_body.velocity = velocity
		current_speed = velocity.dot(Vector2.RIGHT.rotated(_move_direction_angle))
		if get_speed_ratio() <= DRIFT_MIN_SPEED_RATIO:
			is_drifting = false


func get_speed_ratio() -> float:
	"""当前速度占最大速度的比例 (0~1)"""
	var effective_max: float = float(max_speed) * terrain_speed_multiplier
	if effective_max <= 0:
		return 0.0
	return clampf(absf(current_speed) / effective_max, 0.0, 1.0)
