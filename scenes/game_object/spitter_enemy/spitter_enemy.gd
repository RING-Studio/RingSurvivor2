extends CharacterBody2D
class_name AcidSpitter
## 酸液射手 — 沙漠中的变异蜥蜴，能从口腔喷射腐蚀性酸液，保持距离作战

@onready var visuals = $Visuals
@onready var velocity_component = $VelocityComponent
@onready var health_component = $HealthComponent
const Motion = preload("res://scenes/game_object/creature_motion.gd")
@onready var motion := Motion.new()

@export var armor_thickness: float = 3.0
@export var armorCoverage: float = 0.3
@export var base_damage: int = 2
@export var base_damage_modifier_ratio: float = 1.0
@export var soft_attack_multiplier_percent: float = 1.0
@export var hardAttackMultiplierPercent: int = 1
@export var hard_attack_depth_mm: int = 0
@export var is_aiming_player: bool = false

enum EnemyRank { NORMAL = 0, ELITE = 1, BOSS = 2 }
@export var enemy_rank: int = EnemyRank.NORMAL

# 行为参数
const PREFERRED_DIST: float = 200.0  # 理想射击距离
const MIN_DIST: float = 100.0  # 低于此距离后退
const MAX_DIST: float = 250.0  # 高于此距离接近
const FIRE_INTERVAL: float = 2.0  # 射击间隔
const PROJECTILE_SPEED: float = 150.0  # 弹丸速度
const PROJECTILE_LIFETIME: float = 3.0  # 弹丸存活时间

enum State { APPROACH, ATTACK, RETREAT }
var _state: int = State.APPROACH
var _aiming_disabled_until_msec: int = 0
var _fire_timer: float = FIRE_INTERVAL

var SpitterProjectileScene: PackedScene = preload("res://scenes/game_object/spitter_enemy/spitter_projectile.tscn")


func _ready():
	motion.attach(self,Motion.Rig.NEEDLE if is_in_group("needle_lancer") else Motion.Rig.ACID)
	$HurtboxComponent.hit.connect(on_hit)
	velocity_component.max_speed = 55
	velocity_component.acceleration = 15.0
	add_to_group("ranged_enemy")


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


func _process(delta: float):
	var player: Node2D = get_tree().get_first_node_in_group("player") as Node2D
	if player == null:
		velocity_component.decelerate()
		velocity_component.move(self)
		return

	var dist: float = global_position.distance_to(player.global_position)

	# 更新瞄准状态
	is_aiming_player = dist <= MAX_DIST and GameManager.combat_time_msec >= _aiming_disabled_until_msec

	# 决定行为状态
	if dist > MAX_DIST:
		_state = State.APPROACH
	elif dist < MIN_DIST:
		_state = State.RETREAT
	else:
		_state = State.ATTACK

	match _state:
		State.APPROACH:
			velocity_component.accelerate_to_player()
		State.RETREAT:
			var away_dir: Vector2 = (global_position - player.global_position).normalized()
			velocity_component.accelerate_in_direction(away_dir)
		State.ATTACK:
			velocity_component.decelerate()

	velocity_component.move(self)

	var focus: Vector2 = player.global_position - visuals.global_position
	if hard_attack_depth_mm > 300 and is_aiming_player:
		focus += (player.velocity * focus.length() / PROJECTILE_SPEED).limit_length(105.0)
	motion.step(delta,focus,1.0-_fire_timer/0.58 if is_aiming_player else 0.0)

	# 射击逻辑
	if is_aiming_player:
		_fire_timer -= delta
		if _fire_timer <= 0:
			_fire_timer = FIRE_INTERVAL
			_fire_projectile(player)


func _fire_projectile(target: Node2D):
	motion.release()
	var offset: Vector2 = target.global_position - visuals.global_position
	# 精英会提前瞄准匀速直行的车辆，变向即可躲避。
	if hard_attack_depth_mm > 300:
		offset += (target.velocity * offset.length() / PROJECTILE_SPEED).limit_length(105.0)
	var direction: Vector2 = offset.normalized()
	var projectile: Node2D = SpitterProjectileScene.instantiate()
	projectile.setup(direction, PROJECTILE_SPEED, float(base_damage), PROJECTILE_LIFETIME, hard_attack_depth_mm)

	var entities_layer: Node = get_tree().get_first_node_in_group("entities_layer")
	if entities_layer:
		entities_layer.add_child(projectile)
		projectile.global_position = visuals.global_position


func disable_aiming(duration_seconds: float) -> void:
	is_aiming_player = false
	_aiming_disabled_until_msec = max(
		_aiming_disabled_until_msec,
		GameManager.combat_time_msec + int(duration_seconds * 1000.0)
	)


func on_hit():
	var audio = get_node_or_null("HitRandomAudioPlayerComponent")
	if audio:
		audio.play_random()
