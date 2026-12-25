extends "res://scenes/game_object/spitter_enemy/spitter_enemy.gd"
## 针脊虫。先用虚线追踪，再亮起固定射线。锁定后变向、打断蓄力或躲到岩后都能避开。
const Cover = preload("res://scenes/Levels/LevelDesert/patrol_cover.gd")
const TRACK := 0.75
const LOCK := 0.55
const RELOAD := 6.5
const RANGE := 264.0
const REACH := 334.0
const DAMAGE := 14.0
const DEPTH := 360
const HIT_RADIUS := 12.5
var _remaining := 0.0
var _flash := 0.0
var _line := Vector2.ZERO
var _locked := Vector2.ZERO
var _last_target := Vector2.ZERO
var shots := 0


func _ready() -> void:
	super()
	velocity_component.max_speed = 69
	_fire_timer = 0.35
	z_index = 1


func disable_aiming(seconds: float) -> void:
	super(seconds)
	_remaining = 0.0
	_locked = Vector2.ZERO
	_fire_timer = maxf(_fire_timer, 0.40)
	queue_redraw()


func _process(delta: float) -> void:
	if health_component.current_health <= 0.0:
		return
	var player := get_tree().get_first_node_in_group("player") as CharacterBody2D
	if not player:
		return
	var dist := global_position.distance_to(player.global_position)
	var toward := global_position.direction_to(player.global_position)
	var origin: Vector2 = visuals.global_position
	var los := Cover.intercept(get_tree(), origin, player.global_position, 0.0, false) == Vector2.INF
	# 如果整只被调往另一个画外入口，取消原来的预瞄。
	if is_aiming_player and (dist > REACH + 25.0 or _last_target.distance_to(origin) > 80):
		disable_aiming(0.45)
	_last_target = origin
	_fire_timer = maxf(0.0, _fire_timer - delta)
	_flash = maxf(0.0, _flash - delta)
	if not is_aiming_player and _fire_timer <= 0 and dist < RANGE and los and GameManager.combat_time_msec >= _aiming_disabled_until_msec:
		is_aiming_player = true
		_remaining = TRACK + LOCK
		_locked = Vector2.ZERO
	if is_aiming_player or _flash > 0.0:
		velocity_component.decelerate()
	elif not los:
		# 横移找射角，不隔着石头蓄力。
		velocity_component.accelerate_in_direction(toward.rotated(1.05))
	elif dist > 222.0:
		velocity_component.accelerate_to_player()
	elif dist < 142.0:
		velocity_component.accelerate_in_direction(-toward)
	else:
		velocity_component.decelerate()
	velocity_component.move(self)
	if is_aiming_player:
		_track(player, delta)
	motion.step(delta,_line if is_aiming_player or _flash > 0.0 else toward,
		1.0-_remaining/(TRACK+LOCK) if is_aiming_player else 0.0)
	queue_redraw()


func _track(player: CharacterBody2D, delta: float) -> void:
	_remaining -= delta
	var origin: Vector2 = visuals.global_position
	if _locked == Vector2.ZERO:
		# 只提前小半个车位。横向高速行驶可让开，迎头冲锋和停在原地风险更大。
		var lead := (player.velocity * 0.12).limit_length(8.0)
		_line = origin.direction_to(player.global_position + lead)
		if _remaining <= LOCK:
			_locked = _line
	if _locked != Vector2.ZERO:
		_line = _locked
	var end := origin + _line * REACH
	# 针刺能击穿车甲，却会撞碎在岩壁上。按射线路径判定，不跟踪已转向的车。
	var cover := Cover.intercept(get_tree(), origin, end, 0.0, _remaining <= 0.0)
	if cover != Vector2.INF:
		end = cover
	_line = end - origin
	if _remaining > 0.0:
		return
	shots += 1
	motion.release()
	is_aiming_player = false
	_fire_timer = RELOAD
	_flash = 0.17
	var closest := Geometry2D.get_closest_point_to_segment(player.global_position, origin, end)
	if closest.distance_squared_to(player.global_position) <= HIT_RADIUS * HIT_RADIUS:
		player.get_node("HealthComponent").damage(DAMAGE, {"depth_mm":DEPTH,"damage_source":"enemy_shot"})


func _draw() -> void:
	var start: Vector2 = visuals.position
	var axis := Vector2.from_angle(visuals.rotation)
	if not is_aiming_player and _flash <= 0:
		return
	var end := start + _line
	if _flash > 0.0:
		draw_line(start, end, Color(1.0,0.25,0.15,_flash*4.0), 6.0, true)
		draw_line(start, end, Color("fff2bf"), 1.8, true)
		return
	var fixed := _remaining <= LOCK
	var color := Color("ff4036") if fixed else Color("ffac68")
	if fixed:
		draw_line(start,end,Color("4b1823bb"),3.8,true)
		draw_line(start,end,color,1.7,true)
	else:
		draw_dashed_line(start,end,Color("612237b9"),2.9,6.0,true)
		draw_dashed_line(start,end,color,1.1,6.0,true)
	var fraction := 1.0 - _remaining / (TRACK + LOCK)
	draw_arc(start,16,-PI*0.5,-PI*0.5+fraction*TAU,34,Color("3f1f2c"),3.5,true)
	draw_arc(start,16,-PI*0.5,-PI*0.5+fraction*TAU,34,color,1.8,true)
	draw_circle(start - axis * 10.0,3.0 if fixed else 1.8,Color("fff3c9"))
