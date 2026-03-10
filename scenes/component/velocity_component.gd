extends Node

@export var max_speed: int = 40
@export var acceleration: float = 5

var velocity: Vector2 = Vector2.ZERO

# ========== 车辆物理参数（玩家专用，敌人不使用） ==========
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

## 地形修正
var terrain_speed_multiplier: float = 1.0
var terrain_grip_multiplier: float = 1.0


func accelerate_to_player():
	var owner_node2d: Node2D = owner as Node2D
	if owner_node2d == null:
		return
	var player: Node2D = get_tree().get_first_node_in_group("player") as Node2D
	if player == null:
		return
	var direction: Vector2 = (player.global_position - owner_node2d.global_position).normalized()
	accelerate_in_direction(direction)


func accelerate_in_direction(direction: Vector2):
	var desired_velocity: Vector2 = direction * max_speed
	velocity = velocity.lerp(desired_velocity, 1 - exp(-acceleration * get_process_delta_time()))


func decelerate():
	accelerate_in_direction(Vector2.ZERO)


func move(character_body: CharacterBody2D):
	character_body.velocity = velocity
	character_body.move_and_slide()
	velocity = character_body.velocity


# ========== 车辆物理移动（仅玩家使用） ==========

func vehicle_update(delta: float, throttle: float, facing_angle: float) -> void:
	"""车辆物理更新。throttle: +1=全力前进, -1=全力刹车/倒车, 0=无输入"""
	var effective_max_speed: float = float(max_speed) * terrain_speed_multiplier
	var max_forward: float = effective_max_speed
	var max_reverse: float = -effective_max_speed * reverse_speed_ratio

	# 加速/减速/倒车
	if throttle > 0.01:
		# 前进加速
		current_speed = move_toward(current_speed, max_forward * throttle, forward_acceleration * delta)
	elif throttle < -0.01:
		if current_speed > 5.0:
			# 正在前进中按S → 刹车
			current_speed = move_toward(current_speed, 0.0, brake_deceleration * delta)
		else:
			# 速度接近0或已在倒车 → 倒车加速
			current_speed = move_toward(current_speed, max_reverse, forward_acceleration * 0.6 * delta)
	else:
		# 无输入 → 自然减速（向0靠近）
		current_speed = move_toward(current_speed, 0.0, natural_deceleration * delta)

	# 惯性转向：实际移动方向渐进跟随车头方向
	var effective_grip: float = grip_factor * terrain_grip_multiplier
	if abs(current_speed) < 5.0:
		# 极低速时直接跟随车头
		_move_direction_angle = facing_angle
	else:
		var angle_diff: float = wrapf(facing_angle - _move_direction_angle, -PI, PI)
		_move_direction_angle += angle_diff * clampf(effective_grip * delta, 0.0, 1.0)
		_move_direction_angle = wrapf(_move_direction_angle, -PI, PI)

	# 漂移判定
	drift_angle = rad_to_deg(absf(wrapf(facing_angle - _move_direction_angle, -PI, PI)))
	is_drifting = drift_angle > 15.0 and absf(current_speed) > max_forward * 0.4

	# 合成速度矢量
	velocity = Vector2.RIGHT.rotated(_move_direction_angle) * current_speed


func vehicle_move(character_body: CharacterBody2D) -> void:
	character_body.velocity = velocity
	character_body.move_and_slide()
	velocity = character_body.velocity
	# 碰撞后同步 current_speed：投影到移动方向上保留符号
	if velocity.length_squared() < 1.0:
		current_speed = move_toward(current_speed, 0.0, brake_deceleration * get_process_delta_time())
	else:
		var projected: float = velocity.dot(Vector2.RIGHT.rotated(_move_direction_angle))
		current_speed = projected


func get_speed_ratio() -> float:
	"""当前速度占最大速度的比例 (0~1)"""
	var effective_max: float = float(max_speed) * terrain_speed_multiplier
	if effective_max <= 0:
		return 0.0
	return clampf(absf(current_speed) / effective_max, 0.0, 1.0)
