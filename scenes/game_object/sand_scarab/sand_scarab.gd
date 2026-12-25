extends CharacterBody2D
class_name SandScarab
## 沙漠圣甲虫 — 常见的沙漠污染生物，外壳坚硬，以群体围攻为主要手段

@onready var visuals = $Visuals
@onready var velocity_component = $VelocityComponent
@onready var health_component = $HealthComponent
const Motion = preload("res://scenes/game_object/creature_motion.gd")
@onready var motion := Motion.new()

@export var armor_thickness: float = 1.0  # 薄甲
@export var armorCoverage: float = 0.1  # 低覆甲率
@export var base_damage: int = 1
@export var base_damage_modifier_ratio: float = 1.0
@export var soft_attack_multiplier_percent: float = 1.0
@export var hardAttackMultiplierPercent: int = 1
@export var hard_attack_depth_mm: int = 0

enum EnemyRank { NORMAL = 0, ELITE = 1, BOSS = 2 }
@export var enemy_rank: int = EnemyRank.NORMAL
var intercept := false
var _dash_side := 0.0
var _dash_clock := 0.0


func _ready():
	motion.attach(self,Motion.Rig.SCARAB)
	$HurtboxComponent.hit.connect(on_hit)
	velocity_component.max_speed = 75
	velocity_component.acceleration = 20.0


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


func become_runner() -> void:
	add_to_group("fast_runner")
	_dash_side = 1.0 if sin(global_position.y)>0.0 else -1.0
	visuals.modulate = Color(0.96,0.79,1.65)
	velocity_component.max_speed = 134


func _sprint(delta: float) -> void:
	var car := get_tree().get_first_node_in_group("player") as CharacterBody2D
	if not car: return
	var offset := car.global_position-global_position
	_dash_clock -= delta
	if _dash_clock <= 0 and offset.length() < 265:
		_dash_side *= -1.0
		_dash_clock = 1.85
	# 先向一侧急切，接着直扑，间歇时普通炮也有反打窗口。
	var dashing := _dash_clock > 1.05
	velocity_component.max_speed = 320 if dashing else 134
	var steer := _dash_side*smoothstep(1.18,1.56,_dash_clock)*1.05
	velocity_component.accelerate_in_direction(offset.normalized().rotated(steer))
	if DisplayServer.get_name() != "headless":
		queue_redraw()


func _draw() -> void:
	if _dash_side == 0.0: return
	var d := -velocity.normalized()
	for side in [-1,1]:
		var p: Vector2 = d.orthogonal()*side*8
		var reach := 35.0 if _dash_clock>1.05 else 13.0
		draw_line(p,p+d*reach,Color("9e69ffbc"),3.0,true)
		draw_line(p,p+d*reach*0.65,Color("f8d9ff"),1.5,true)


func _process(delta: float):
	if _dash_side != 0.0 and not get_tree().has_group("decoy"):
		_sprint(delta)
	elif intercept and get_tree().get_node_count_in_group("decoy") == 0:
		var car := get_tree().get_first_node_in_group("player") as CharacterBody2D
		if car:
			var offset := car.global_position - global_position
			var lead := minf(1.3, offset.length() / 160.0)
			velocity_component.accelerate_in_direction((offset + car.velocity * lead).normalized())
	else:
		if _dash_side != 0.0:
			velocity_component.max_speed = 134
			_dash_clock = 0.0
			queue_redraw()
		velocity_component.accelerate_to_player()
	velocity_component.move(self)

	motion.step(delta,velocity_component.velocity)


func on_hit():
	var audio = get_node_or_null("HitRandomAudioPlayerComponent")
	if audio:
		audio.play_random()
