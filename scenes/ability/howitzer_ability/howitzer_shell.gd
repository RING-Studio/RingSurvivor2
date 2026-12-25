extends Node2D
class_name HowitzerShell

## 弹体只负责表现飞行，发射瞬间锁死落点。穿过前排、目标被撞开或
## 提前死亡都不会改变爆心。破障弹共用爆炸结算，但走高速直射轨迹。
signal detonated(point: Vector2)
const MainGunHit = preload("res://scenes/ability/main_gun_hit.gd")
const FX = preload("res://scenes/effects/ordnance_fx.gd")
const Cover = preload("res://scenes/Levels/LevelDesert/patrol_cover.gd")

var explosion_radius_px: float
var ammo: Dictionary
var base_damage: float
var direct: bool
var _depth_bonus: int
var _offset: Vector2
var _flight: float
var _age: float = 0.0
var _muzzle: Vector2


func setup(offset: Vector2, seconds: float, radius_px: float, damage: float, direct_fire: bool, bonus: int) -> void:
	_offset = offset
	_flight = seconds
	explosion_radius_px = radius_px
	base_damage = damage
	direct = direct_fire
	_depth_bonus = bonus
	z_index = 2


func _ready() -> void:
	_muzzle = FX.muzzle(get_tree(), global_position, _offset.normalized()) - global_position


func _physics_process(delta: float) -> void:
	_age += delta
	if _age >= _flight:
		_explode()
		queue_free()
	else:
		queue_redraw()


func _explode() -> void:
	var center := global_position + _offset
	detonated.emit(center)
	var kind: String = ammo.get("id", "he")
	if direct and _offset != Vector2.ZERO:
		FX.afterimage(get_tree(), global_position + _muzzle, center, _offset.normalized(), kind, true)
	FX.blast(get_tree(), center, explosion_radius_px, kind)
	if kind in ["he","rocket"]:
		Cover.blast(get_tree(), center, explosion_radius_px)
	var hit_any := false
	for enemy: Node2D in get_tree().get_nodes_in_group("enemy"):
		if enemy.global_position.distance_squared_to(center) > explosion_radius_px * explosion_radius_px:
			continue
		var hurtbox := enemy.get_node_or_null("HurtboxComponent") as HurtboxComponent
		if hurtbox and not MainGunHit.apply(hurtbox, base_damage, _depth_bonus, false, 0.0, 2.0, ammo).is_empty():
			hit_any = true
	if not hit_any and WeaponUpgradeHandler.instance:
		WeaponUpgradeHandler.instance.on_weapon_miss()


func _flight_position(t: float) -> Vector2:
	var height := 0.0 if direct else 4.0 * t * (1.0 - t) * (42.0 + 0.15 * _offset.length())
	return _muzzle.lerp(_offset, t) + Vector2.UP * height


func _draw() -> void:
	if _flight <= 0.0 or _age >= _flight or _offset == Vector2.ZERO:
		return
	var kind: String = ammo.get("id", "he")
	var tint := FX.tint(kind)
	var t := _age / _flight
	var head := _flight_position(t)
	if direct:
		if (_offset - _muzzle).dot(_offset) <= 0.0:
			return
		draw_set_transform(head, (_offset - _muzzle).angle())
		FX.draw_tracer(self, head.distance_to(_muzzle), kind, true)
		if kind == "rocket":
			FX.Streak.render(self, Vector2(-22,0), Vector2(-4,0), 3.2, Color("ff602be0"))
			FX.Streak.render(self, Vector2(-14,0), Vector2(-4,0), 1.9, FX.HOT)
		return

	_draw_reticle(t, tint)
	var altitude := 4.0 * t * (1.0 - t)
	draw_set_transform(_muzzle.lerp(_offset, t), 0.0, Vector2(1.0, .64))
	draw_circle(Vector2.ZERO, 4.8 + 2.0 * altitude, Color(.2, .12, .07, .52 - .31 * altitude))
	draw_set_transform(Vector2.ZERO, 0.0)
	# 按飞行时间采样短弧，下降时弹尾仍沿来路，不穿过弹道顶点。
	var last := head
	for i in 9:
		var sample := t - .018 * (i + 1)
		var tail := _flight_position(maxf(sample, 0.0))
		var fade := 1.0 - i / 9.0
		draw_line(tail, last, Color(tint.darkened(.5), .66 * fade), 4.3 * fade, true)
		draw_line(tail, last, Color(FX.HOT, fade), 2.0 * fade, true)
		if sample <= 0.0:
			break
		last = tail
	# 弹体沿抛物线切线俯仰，顶点略放大。
	var angle := (head - _flight_position(t - .004)).angle()
	draw_set_transform(head, angle, Vector2.ONE * (1.0 + altitude * .35))
	draw_colored_polygon(PackedVector2Array([Vector2(-3,-2.6),Vector2(2,-2.6),Vector2(5,0),
		Vector2(2,2.6),Vector2(-3,2.6)]), Color("3d3029"))
	draw_circle(Vector2.RIGHT * 1.7, 2.25, tint)
	draw_circle(Vector2(2.45,-.38), 1.25, FX.HOT)
	draw_line(Vector2(-2,-2.1), Vector2(-2,2.1), tint, 1.4, true)


func _draw_reticle(t: float, tint: Color) -> void:
	var ink := Color("3f281bd0")
	for i in 4:
		var angle := i * PI * .5
		var ray := Vector2.from_angle(angle)
		var mark := _offset + ray * explosion_radius_px
		draw_arc(_offset, explosion_radius_px, angle - .48, angle + .48, 13, ink, 1.65, true)
		draw_arc(_offset, explosion_radius_px, angle - .48, angle + .48, 13, tint, .9, true)
		draw_line(mark - ray * 3.4, mark + ray * 2.0, FX.HOT, 1.25, true)
	var closing := 3.0 + (1.0 - t) * 10.0
	draw_arc(_offset, closing, 0.0, TAU, 22, ink, 2.1, true)
	draw_arc(_offset, closing, -PI * .5, TAU * t - PI * .5, 22, FX.HOT, 1.15, true)
	draw_circle(_offset, 1.3, FX.HOT)
