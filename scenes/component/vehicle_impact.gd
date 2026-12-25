extends RefCounted
## 车头沿局部 +X。仅在车和敌人开始接触时计算一次，数值均为世界坐标。

const MIN_SPEED: float = 40.0
const REFERENCE_SPEED: float = 90.0

# 营地出击使用更强的地面阻力。数值为标准地表上保留的沙地极速比例。
const SURFACE_SPEED := {"hard_ground": 1.1, "soft_sand": 0.75, "contaminated": 0.8, "river": 0.58}
const PATROL_SPEED := {
	"improved_sedan": {"soft_sand": 0.64, "contaminated": 0.60, "river": 0.30},
	"wheeled_vehicle": {"soft_sand": 0.48, "contaminated": 0.43, "river": 0.26},
	"armored_car": {"soft_sand": 0.80, "contaminated": 0.72, "river": 0.40},
	"tank": {"soft_sand": 1.00, "contaminated": 0.85, "river": 0.48},
}
const AMPHIBIOUS_RELIEF := 0.65

# 地形响应乘在地表相对平地的增减幅上。负载系数来自装甲数据，
# 车库、驾驶和冲撞都使用同一份底盘参数，改装时不往当前数值上累加。
const PRESETS: Dictionary = {
	"improved_sedan": {
		"speed": 90, "forward_acceleration": 90.0, "brake_deceleration": 160.0,
		"natural_deceleration": 45.0, "reverse_speed_ratio": 0.40,
		"grip_factor": 7.0, "rotation_speed_base": 1.35, "pivot_turn": false,
		"road_gain": 1.0, "sand_drag": 1.0, "mud_drag": 1.0, "slip": 1.0,
	},
	"wheeled_vehicle": {
		"speed": 100, "forward_acceleration": 80.0, "brake_deceleration": 145.0,
		"natural_deceleration": 34.0, "reverse_speed_ratio": 0.36,
		"grip_factor": 6.0, "rotation_speed_base": 1.12, "pivot_turn": false,
		"road_gain": 4.2, "sand_drag": 1.4, "mud_drag": 1.5, "slip": 1.15,
	},
	"armored_car": {
		"speed": 93, "forward_acceleration": 69.0, "brake_deceleration": 135.0,
		"natural_deceleration": 50.0, "reverse_speed_ratio": 0.32,
		"grip_factor": 8.0, "rotation_speed_base": 1.03, "pivot_turn": false,
		"road_gain": 0.6, "sand_drag": 0.4, "mud_drag": 0.6, "slip": 0.4,
	},
	"tank": {
		"speed": 72, "forward_acceleration": 46.0, "brake_deceleration": 124.0,
		"natural_deceleration": 64.0, "reverse_speed_ratio": 0.30,
		"grip_factor": 10.0, "rotation_speed_base": 0.92, "pivot_turn": true,
		"road_gain": 0.0, "sand_drag": 0.0, "mud_drag": 0.25, "slip": 0.1,
	},
}

var mass_kg: float = 2000.0
var base_damage: float = 0.0
var armor_mm: float = 0.0
var coverage: float = 0.0


class Hit:
	var frontal: bool
	var damage: float
	var recoil_damage: float
	var speed_loss: float
	var deflection: float
	var push: Vector2
	var point: Vector2


static func profile(chassis_id: String, armor_id: Variant, workshop := false, amphibious := false) -> Dictionary:
	var chassis: Dictionary = JsonManager.get_category_by_id("车辆类型", chassis_id)
	var armor: Dictionary = JsonManager.get_category_by_id("装甲类型", armor_id)
	var key: String = chassis.get("PhysicsPreset", chassis_id)
	var data: Dictionary = PRESETS.get(key, PRESETS.improved_sedan).duplicate()
	var weight: float = maxf(0.1, armor.get("Weight", 1.0))
	data.mass_kg = float(chassis.get("WeightKg", 2000)) * weight
	data.base_damage = float(chassis.get("CollisionDamage", 0.0))
	data.armor_mm = roundi(float(chassis.get("ArmorThickness", 0.0)) * float(armor.get("ArmorThickness", 1.0)))
	data.coverage = clampf(chassis.get("ArmorCoverage", 0.0), 0.0, 1.0) if data.armor_mm > 0 else 0.0
	data.speed = roundi(data.speed * pow(weight, -0.45))
	if workshop:
		data.patrol_speed = PATROL_SPEED.get(key, PATROL_SPEED.improved_sedan)
	data.amphibious = workshop and amphibious
	data.road_speed = data.speed * terrain_factor(data, "hard_ground", SURFACE_SPEED.hard_ground)
	data.sand_speed = data.speed * terrain_factor(data, "soft_sand", SURFACE_SPEED.soft_sand)
	data.mud_speed = data.speed * terrain_factor(data, "contaminated", SURFACE_SPEED.contaminated)
	data.river_speed = data.speed * terrain_factor(data, "river", SURFACE_SPEED.river)
	data.forward_acceleration /= weight
	data.brake_deceleration /= sqrt(weight)
	data.rotation_speed_base /= sqrt(weight)
	return data


static func terrain_factor(data: Dictionary, terrain: String, multiplier: float, suspension := false) -> float:
	var response: float = 1.0
	if data.has("patrol_speed") and data.patrol_speed.has(terrain):
		response = (1.0 - data.patrol_speed[terrain]) / (1.0 - SURFACE_SPEED[terrain])
	else:
		match terrain:
			"hard_ground": response = data.get("road_gain", 1.0)
			"soft_sand": response = data.get("sand_drag", 1.0)
			"contaminated": response = data.get("mud_drag", 1.0)
	var result := maxf(0.0, 1.0 + (multiplier - 1.0) * response)
	if result < 1.0:
		# 悬挂只减半剩下的损速，不能让两栖车涉水快于硬地。
		if terrain == "river" and data.get("amphibious", false):
			result = lerpf(result, 1.0, AMPHIBIOUS_RELIEF)
		if suspension:
			result = lerpf(result, 1.0, 0.5)
	return result


func configure(data: Dictionary) -> void:
	mass_kg = data.mass_kg
	base_damage = data.base_damage
	armor_mm = data.armor_mm
	coverage = data.coverage


func evaluate(car: CharacterBody2D, target: CharacterBody2D, hp: float, breach_level: int, drifting: bool) -> Hit:
	var speed: float = car.velocity.length()
	var front: Vector2 = Vector2.from_angle(car.global_rotation)
	if speed <= MIN_SPEED or car.velocity.dot(front) <= 0.0:
		return null
	# 角色原点在足下，必须用碰撞形状中心，否则上下擦边判定不对称。
	var bumper: CollisionShape2D = car.get_node("CollisionArea2D/CollisionShape2D")
	var shape: RectangleShape2D = bumper.shape as RectangleShape2D
	var body: CollisionShape2D = target.get_node_or_null("CollisionShape2D")
	var center: Vector2 = body.global_position if body else target.global_position
	var offset: Vector2 = center - bumper.global_position
	var normal: Vector2 = offset.normalized()
	var approach: float = (car.velocity - target.velocity).dot(normal)
	if approach <= 0.0 or normal.dot(front) <= 0.0 or normal.dot(car.velocity) <= 0.0:
		return null
	var half_size: Vector2 = shape.size * bumper.global_scale.abs() * 0.5
	var along: float = offset.dot(front)
	var lateral: float = front.cross(offset)
	var hit: Hit = Hit.new()
	hit.frontal = along >= half_size.x * 0.80 and absf(lateral) <= half_size.y
	hit.point = bumper.global_position + front * minf(along, half_size.x) + front.orthogonal() * clampf(lateral, -half_size.y, half_size.y)

	var boss: bool = target.get("enemy_rank") == 2
	var fixed: bool = boss or target.get("knockback_resist") == true
	var plating: float = float(target.get("armor_thickness")) if target.get("armor_thickness") != null else 0.0
	var target_mass: float = 480.0 + 290.0 * maxf(plating - 1.0, 0.0)
	if target.get("enemy_rank") == 1:
		target_mass *= 2.4
	if fixed:
		target_mass = 66000.0 if boss else 16000.0

	# 伤害取速度平方。质量差只以四次方根放大伤害，反作用则保留质量比。
	var energy: float = clampf((speed * speed - MIN_SPEED * MIN_SPEED) / (REFERENCE_SPEED * REFERENCE_SPEED - MIN_SPEED * MIN_SPEED), 0.0, 2.5)
	var strength: float = clampf(approach / speed, 0.0, 1.25)
	var mass_factor: float = pow(mass_kg / 2000.0, 0.25)
	var power: float = (14.0 * mass_factor + base_damage) * energy
	var breach: float = UpgradeEffectManager.get_effect("breach_equip", breach_level)
	if breach_level > 0:
		power += speed * hp * breach * 0.01 * smoothstep(MIN_SPEED, 65.0, speed)
		if drifting:
			power *= 1.5
	var resistance: float = 1.0 + (maxf(plating - 1.0, 0.0) / (8.0 + armor_mm * 0.12 + breach * 4.0))
	if boss:
		resistance *= 2.0
	hit.damage = roundf(power * strength * (1.0 if hit.frontal else 0.22) / resistance)
	if hit.damage < 1.0:
		return null

	var load_ratio: float = target_mass / (target_mass + mass_kg)
	var protection: float = 1.0 + armor_mm / 100.0 + (breach if hit.frontal else 0.0)
	hit.speed_loss = (0.08 + 0.68 * load_ratio) * (1.0 if hit.frontal else 0.45) / protection
	hit.deflection = -signf(lateral) * hit.speed_loss * (0.10 if hit.frontal else 0.34)
	if fixed:
		hit.recoil_damage = roundf((7.0 if boss else 4.0) * load_ratio * minf(energy, 1.5) / protection)
	else:
		# 从车头中心分向两侧，避免把怪物推在正前方形成连续多次撞伤。
		var side: float = -1.0 if lateral < 0.0 else 1.0
		var outward: Vector2 = (normal + front.orthogonal() * side * 0.9).normalized()
		hit.push = outward * minf(340.0, 3.4 * speed * (1.0 - load_ratio) * (1.0 + 0.25 * breach))
	return hit
