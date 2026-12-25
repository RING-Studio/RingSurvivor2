extends CharacterBody2D
class_name DuneBeetle
## 沙丘甲虫 — 污染变异的大型沙漠甲虫，受到刺激后会高速冲锋

@onready var visuals = $Visuals
@onready var velocity_component = $VelocityComponent
@onready var health_component = $HealthComponent
const Motion = preload("res://scenes/game_object/creature_motion.gd")
@onready var motion := Motion.new()

@export var armor_thickness: float = 2.0
@export var armorCoverage: float = 0.2
@export var base_damage: int = 3
@export var base_damage_modifier_ratio: float = 1.0
@export var soft_attack_multiplier_percent: float = 1.0
@export var hardAttackMultiplierPercent: int = 1
@export var hard_attack_depth_mm: int = 0

enum EnemyRank { NORMAL = 0, ELITE = 1, BOSS = 2 }
@export var enemy_rank: int = EnemyRank.NORMAL

# 冲锋状态机
enum State { CHASE, WINDUP, CHARGE, STUNNED }
var _state: int = State.CHASE

# 冲锋参数
const CHASE_SPEED: int = 50
const CHARGE_SPEED: int = 200
const WINDUP_DURATION: float = 0.5
const CHARGE_DURATION: float = 0.8
const STUN_DURATION: float = 1.0
const CHARGE_TRIGGER_DIST: float = 200.0  # px

var _state_timer: float = 0.0
var _charge_direction: Vector2 = Vector2.ZERO
var _bite_depth_mm: int = 0
var _is_charging: bool = false  # 用于碰撞伤害倍率判断


func _ready():
	motion.attach(self,Motion.Rig.CHARGER)
	$HurtboxComponent.hit.connect(on_hit)
	velocity_component.max_speed = CHASE_SPEED
	velocity_component.acceleration = 15.0


func initialize_enemy(properties: Dictionary = {}):
	if not is_node_ready():
		await ready
	if properties.has("max_health"):
		health_component.max_health = properties["max_health"]
		if properties.has("current_health"):
			health_component.current_health = properties["current_health"]
		else:
			health_component.current_health = health_component.max_health
	if properties.has("armor_thickness"):
		armor_thickness = properties["armor_thickness"]
	if properties.has("armor_coverage"):
		armorCoverage = properties["armor_coverage"]
	if properties.has("base_damage"):
		base_damage = properties["base_damage"]
	if properties.has("base_damage_modifier_ratio"):
		base_damage_modifier_ratio = properties["base_damage_modifier_ratio"]
	if properties.has("soft_attack_multiplier_percent"):
		soft_attack_multiplier_percent = properties["soft_attack_multiplier_percent"]
	if properties.has("hard_attack_multiplier_percent"):
		hardAttackMultiplierPercent = properties["hard_attack_multiplier_percent"]
	if properties.has("hard_attack_depth_mm"):
		hard_attack_depth_mm = properties["hard_attack_depth_mm"]
		_bite_depth_mm = hard_attack_depth_mm


func _process(delta: float):
	_state_timer -= delta

	match _state:
		State.CHASE:
			_process_chase(delta)
		State.WINDUP:
			_process_windup(delta)
		State.CHARGE:
			_process_charge(delta)
		State.STUNNED:
			_process_stunned(delta)

	velocity_component.move(self)

	motion.sprint = _state == State.CHARGE
	motion.dazed = _state == State.STUNNED
	var windup := 1.0 - _state_timer / WINDUP_DURATION if _state == State.WINDUP else 0.0
	motion.step(delta,_charge_direction if _state in [State.WINDUP,State.CHARGE] else velocity_component.velocity,windup)


func _process_chase(_delta: float):
	_is_charging = false
	velocity_component.max_speed = CHASE_SPEED
	velocity_component.accelerate_to_player()

	# 检测是否到达冲锋距离
	var player: Node2D = get_tree().get_first_node_in_group("player") as Node2D
	if player:
		var dist: float = global_position.distance_to(player.global_position)
		if dist <= CHARGE_TRIGGER_DIST:
			_enter_state(State.WINDUP)
			# 起冲前锁死轨迹，玩家可避开或正面对撞。试泵甲虫有少量提前量。
			var offset: Vector2 = player.global_position - global_position
			if _bite_depth_mm > 0:
				offset += (player.velocity * 0.48).limit_length(52.0)
			_charge_direction = offset.normalized()


func _process_windup(_delta: float):
	velocity_component.decelerate()
	queue_redraw()

	if _state_timer <= 0:
		_enter_state(State.CHARGE)


func _process_charge(_delta: float):
	_is_charging = true
	velocity_component.max_speed = 250 if _bite_depth_mm > 0 else CHARGE_SPEED
	velocity_component.accelerate_in_direction(_charge_direction)

	if _state_timer <= 0:
		_enter_state(State.STUNNED)
		_is_charging = false


func _process_stunned(_delta: float):
	velocity_component.decelerate()

	if _state_timer <= 0:
		_enter_state(State.CHASE)


func _draw() -> void:
	if _state != State.WINDUP:
		return
	# 地表减速也会缩短冲锋距离。
	var speed: float = 250.0 if _bite_depth_mm > 0 else CHARGE_SPEED
	var end: Vector2 = _charge_direction * speed * CHARGE_DURATION * velocity_component.terrain_speed_multiplier
	var start: Vector2 = _charge_direction * 11.0
	var side: Vector2 = _charge_direction.orthogonal() * 4.0
	draw_dashed_line(start, end, Color("8b291ba0"), 2.5, 7.0)
	draw_line(start, start.lerp(end, 1.0 - _state_timer / WINDUP_DURATION), Color("ffd18e"), 1.0)
	draw_line(end, end - _charge_direction * 7.0 + side, Color("b74931"), 2.0)
	draw_line(end, end - _charge_direction * 7.0 - side, Color("b74931"), 2.0)


func _enter_state(new_state: int):
	_state = new_state
	queue_redraw()
	hard_attack_depth_mm = 320 if _bite_depth_mm > 0 and new_state == State.CHARGE else _bite_depth_mm
	match new_state:
		State.WINDUP:
			_state_timer = WINDUP_DURATION
		State.CHARGE:
			_state_timer = CHARGE_DURATION
		State.STUNNED:
			_state_timer = STUN_DURATION
		State.CHASE:
			_state_timer = 0.0


func get_contact_damage() -> int:
	if _is_charging:
		return base_damage * 2
	return base_damage


func on_hit():
	var audio = get_node_or_null("HitRandomAudioPlayerComponent")
	if audio:
		audio.play_random()
