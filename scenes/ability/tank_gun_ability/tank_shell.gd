extends Node2D
class_name TankGunShell

## 1500 px/s 的炮弹每个物理步会跨过 25 px。逐段扫过整条轨迹，
## 按实际接触顺序结算，贯穿多个紧挨着的目标也只消耗一次弹药。
signal struck(point: Vector2, heading: Vector2, critical: bool, killed: bool, pierced: bool, kind: String)
signal detonated(point: Vector2)

const MainGunHit = preload("res://scenes/ability/main_gun_hit.gd")
const Shell = preload("res://scenes/ability/shell_profile.gd")
const Cover = preload("res://scenes/Levels/LevelDesert/patrol_cover.gd")
const Blast = preload("res://scenes/ability/howitzer_ability/howitzer_shell.tscn")
const FX = preload("res://scenes/effects/ordnance_fx.gd")

var ammo: Dictionary
var direction: Vector2 = Vector2.RIGHT
var speed_pixels_per_second: float = 1500.0
var lifetime_seconds: float = 0.48
var base_damage: float
var depth_bonus_mm: int
var _hits_remaining: int
var _excluded: Array[RID] = []
var _has_hit: bool = false
var _start: Vector2


func _ready() -> void:
	_start = FX.muzzle(get_tree(), global_position, direction)
	# 高速弹一帧跨过一只敌人，插值会让击穿火星抢在弹头前一帧出现。
	physics_interpolation_mode = PHYSICS_INTERPOLATION_MODE_OFF
	z_index = 2


func setup(dir: Vector2, dmg: float, pen_capacity: int, depth_bonus: int = 0) -> void:
	direction = dir.normalized()
	rotation = direction.angle()
	base_damage = dmg
	depth_bonus_mm = depth_bonus
	_hits_remaining = maxi(1, pen_capacity + 1)


func _physics_process(delta: float) -> void:
	var end := global_position + direction * speed_pixels_per_second * delta
	var impact := Cover.intercept(get_tree(),global_position,end,Shell.depth_mm(ammo,depth_bonus_mm))
	if impact != Vector2.INF:
		end = impact
	var query := PhysicsRayQueryParameters2D.create(global_position, end, 4)
	query.collide_with_bodies = false
	query.collide_with_areas = true
	query.hit_from_inside = true
	var space := get_world_2d().direct_space_state
	while _hits_remaining > 0:
		query.exclude = _excluded
		var hit := space.intersect_ray(query)
		if hit.is_empty():
			break
		_excluded.append(hit.rid)
		var hurtbox := hit.collider as HurtboxComponent
		if not hurtbox:
			continue
		if ammo.get("id") == "he" and hurtbox.get_parent().is_in_group("enemy"):
			_explode(hit.position)
			return
		var result: Dictionary = MainGunHit.apply(hurtbox, base_damage, depth_bonus_mm, _hits_remaining > 1, 0.0, 2.0, ammo)
		if result.is_empty():
			continue
		_has_hit = true
		_hits_remaining = _hits_remaining - 1 if result.pierced else 0
		struck.emit(hit.position, direction, result.critical, result.killed, result.pierced, ammo.get("id", "ap"))
		if _hits_remaining == 0:
			end = hit.position
	if _start.distance_squared_to(global_position) < FX.HEAVY_LENGTH * FX.HEAVY_LENGTH:
		queue_redraw()
	global_position = end
	if impact != Vector2.INF:
		if ammo.get("id") == "he":
			_explode(impact)
			return
		_hits_remaining = 0
	lifetime_seconds -= delta
	if lifetime_seconds <= 0.0 or _hits_remaining == 0:
		if not _has_hit and WeaponUpgradeHandler.instance:
			WeaponUpgradeHandler.instance.on_weapon_miss()
		_finish(end)


func _finish(point: Vector2) -> void:
	FX.afterimage(get_tree(), _start, point, direction, ammo.get("id", "ap"), true)
	queue_free()


func _explode(point: Vector2) -> void:
	var burst := Blast.instantiate() as HowitzerShell
	burst.position = point
	burst.ammo = ammo
	burst.setup(Vector2.ZERO, 0.01, ammo.radius * GlobalFomulaManager.METERS_TO_PIXELS, base_damage, true, depth_bonus_mm)
	get_parent().add_child(burst)
	detonated.emit(point)
	_finish(point)


func _draw() -> void:
	FX.straight_round(self, _start, ammo.get("id", "ap"), true)
