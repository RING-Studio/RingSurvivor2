extends Node2D
class_name ExternalMissile
## 炮射与外挂共用追踪和表现。外挂不经过主炮的射速、弹种或命中触发器。
signal detonated(point: Vector2)
const OrdnanceFX = preload("res://scenes/effects/ordnance_fx.gd")
const Wake = preload("res://scenes/ability/external_missile_ability/wake.gd")
const CONTACT := 12.0
const RELOCK_RADIUS := 180.0
const MAX_TURN := 12.0
const MainGunHit = preload("res://scenes/ability/main_gun_hit.gd")
@export var speed_pixels_per_second: float = 360.0
var target: Node2D
var explosion_radius_px := 48.0
var base_damage := 30.0
var ammo: Dictionary
var depth_bonus := 0
var _life := 2.4
var _speed := 105.0
var _search := 0.0
var _previous := Vector2.ZERO
var _drift := Vector2.ZERO
var _wake: Node2D
var _spent := false


func _ready() -> void:
	z_index = 2
	# 锁定圈、尾迹和爆心都在本帧世界坐标。急转时不能再对弹体插值一帧。
	physics_interpolation_mode = PHYSICS_INTERPOLATION_MODE_OFF
	if DisplayServer.get_name() != "headless":
		_wake = Wake.new()
		# 跟随弹体取样，爆炸后尾烟留在原地自行消散。
		get_parent().add_child(_wake)
		_wake.top_level = true
		_wake.global_position = global_position


func setup(target_node: Node2D, damage: float, radius_px: float) -> void:
	_lock(target_node)
	base_damage = damage
	explosion_radius_px = radius_px
	if is_instance_valid(target):
		global_rotation = (target.global_position - global_position).angle()


static func alive(enemy: Node2D) -> bool:
	if not is_instance_valid(enemy) or enemy.is_queued_for_deletion():
		return false
	var hp := enemy.get_node_or_null("HealthComponent")
	return hp and hp.current_health > 0.0


static func swift(enemy: Node2D) -> bool:
	return enemy.is_in_group("fast_runner") or (enemy is CharacterBody2D and enemy.velocity.length_squared() >= 210.0*210.0)


func _lock(enemy: Node2D) -> void:
	target = enemy
	_drift = Vector2.ZERO
	if target:
		_previous = target.global_position


func _relock() -> void:
	var best := INF
	var replacement: Node2D
	var forward := Vector2.from_angle(global_rotation)
	for enemy: Node2D in get_tree().get_nodes_in_group("enemy"):
		var offset := enemy.global_position - global_position
		if offset.length_squared() > RELOCK_RADIUS * RELOCK_RADIUS or not alive(enemy):
			continue
		# 优先收附近和前方的目标，避免隔着整个屏幕追另一群。
		var cost := offset.length() + (1.0 - forward.dot(offset.normalized())) * 44.0
		if swift(enemy):
			cost -= 130.0
		if cost < best:
			best = cost
			replacement = enemy
	_lock(replacement)


func _physics_process(delta: float) -> void:
	if _spent or delta <= 0.0:
		return
	_life -= delta
	_search -= delta
	if is_instance_valid(target) and (not alive(target) or global_position.distance_squared_to(target.global_position) > 500.0 * 500.0):
		target = null
	if not is_instance_valid(target) and _search <= 0.0:
		_relock()
		_search = 0.12
	var goal := speed_pixels_per_second
	if is_instance_valid(target):
		var offset := target.global_position - global_position
		var distance := offset.length()
		if distance <= CONTACT:
			_explode()
			return
		# 虫群按渲染帧移动，弹体按物理帧更新。优先读虫体速度，避免低帧率时
		# 把两帧的冲锋距离误判成传送。脚本移动的靶子才从坐标差估算。
		var shift := target.global_position - _previous
		var motion := shift / delta
		if target is CharacterBody2D and not target.velocity.is_zero_approx():
			motion = target.velocity
		_previous = target.global_position
		if shift.length_squared() > 32.0 * 32.0 or motion.length_squared() > 450.0 * 450.0:
			_drift = Vector2.ZERO
		else:
			var response := 38.0 if motion.dot(_drift) < 0.0 else 22.0
			_drift = _drift.lerp(motion, 1.0 - exp(-delta * response))
		# 飞掠虫钻进茂草后比常规弹体还快。短时加速只在跟上冲刺时生效。
		var dash := smoothstep(200,325,_drift.length())
		goal = lerpf(goal,maxf(520.0,goal),dash)
		var lead := minf(0.31, distance / maxf(1.0, goal)) * smoothstep(CONTACT, lerpf(64.0,29.0,dash), distance)
		var aim := (offset + _drift * lead).angle()
		global_rotation = rotate_toward(global_rotation, aim, delta * lerpf(8.0,MAX_TURN,dash))
		# 错身或换到背后目标时减速掉头，重新对准之后再加速。
		var facing := Vector2.from_angle(global_rotation).dot(Vector2.from_angle(aim))
		var cornering := lerpf(52.0, goal, smoothstep(-0.2, 0.96, facing))
		goal = minf(goal, cornering)
		if facing < 0.8:
			goal = minf(goal, distance * 4.0)
	var acceleration := 1680.0 if goal > speed_pixels_per_second else 960.0
	_speed = move_toward(_speed, goal, (acceleration if goal > _speed else 3200.0) * delta)
	var end := global_position + Vector2.from_angle(global_rotation) * _speed * delta
	if is_instance_valid(target):
		# 一帧可以越过整只虫，检查飞过的这一段，不能只测帧尾。
		var nearest := Geometry2D.get_closest_point_to_segment(target.global_position, global_position, end)
		if nearest.distance_squared_to(target.global_position) <= CONTACT * CONTACT:
			global_position = nearest
			_explode()
			return
	global_position = end
	if _wake:
		_wake.sample(global_position - Vector2.from_angle(global_rotation) * 6.0)
		queue_redraw()
	if _life <= 0.0:
		_explode()


func _draw() -> void:
	if is_instance_valid(target):
		var center := to_local(target.global_position)
		for i in 4:
			var a := i * PI * 0.5 + _life * 1.2
			draw_arc(center, 13.0, a, a + 0.68, 6, Color("472e23af"), 2.5, true)
			draw_arc(center, 13.0, a, a + 0.68, 6, Color("ffe680"), 1.1, true)
	var flare := 15.0 + 1.8 * sin(_life * 79.0)
	draw_colored_polygon(PackedVector2Array([Vector2(-5,-2.1),Vector2(-flare,0),Vector2(-5,2.1)]),Color("ff7528cf"))
	draw_line(Vector2(-flare+4,0),Vector2(-5,0), Color("fff9bf"), 1.7, true)
	draw_colored_polygon(PackedVector2Array([Vector2(-6,-3.6),Vector2(-1,0),Vector2(-6,3.6)]),Color("243842"))
	draw_colored_polygon(PackedVector2Array([Vector2(-5,-1.7),Vector2(3,-1.7),Vector2(7,0),Vector2(3,1.7),Vector2(-5,1.7)]),Color("26343f"))
	draw_line(Vector2(-4,0),Vector2(3,0),Color("e3efea"),2.1,true)
	draw_colored_polygon(PackedVector2Array([Vector2(2,-1.1),Vector2(6,0),Vector2(2,1.1)]),Color("ff6b24"))


func _explode() -> void:
	if _spent:
		return
	_spent = true
	detonated.emit(global_position)
	OrdnanceFX.blast(get_tree(), global_position, explosion_radius_px, "missile")
	var hit := false
	for enemy: Node2D in get_tree().get_nodes_in_group("enemy"):
		if global_position.distance_squared_to(enemy.global_position) > explosion_radius_px * explosion_radius_px:
			continue
		var hurtbox := enemy.get_node_or_null("HurtboxComponent") as HurtboxComponent
		if not hurtbox or not alive(enemy):
			continue
		hit = true
		if ammo.is_empty():
			_accessory_hit(enemy,hurtbox)
		else:
			MainGunHit.apply(hurtbox,base_damage,depth_bonus,false,0.0,2.0,ammo)
	if not hit and not ammo.is_empty() and WeaponUpgradeHandler.instance:
		WeaponUpgradeHandler.instance.on_weapon_miss()
	queue_free()


func _upgrade(id: String) -> float:
	return UpgradeEffectManager.get_effect(id, GameManager.current_upgrades.get(id,{}).get("level",0))


func _accessory_hit(enemy: Node2D, hurtbox: HurtboxComponent) -> void:
	var damage := base_damage * (1.0 + _upgrade("damage_bonus")) * (1.0 + _upgrade("missile_damage"))
	var critical: bool = randf() < GameManager.get_global_crit_rate()
	if critical:
		damage *= 2.0 + _upgrade("crit_damage")
	var coverage := 0.0
	if "armorCoverage" in enemy:
		coverage = enemy.armorCoverage
	elif "armor_coverage" in enemy:
		coverage = enemy.armor_coverage
	if coverage > 1.0:
		coverage *= 0.01
	var thickness: int = int(enemy.armor_thickness) if "armor_thickness" in enemy else 0
	var reduction: float = enemy.hardAttackDamageReductionPercent if "hardAttackDamageReductionPercent" in enemy else 0.0
	var amount := GlobalFomulaManager.calculate_damage(damage,0.8,0.5,250,thickness,coverage,reduction)
	hurtbox.apply_damage(amount,"accessory",critical)
