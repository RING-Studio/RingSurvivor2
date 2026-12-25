extends StaticBody2D
## 圆形碰撞轮廓允许车辆和追兵沿两侧滑开。专用图层只给直射武器做扫线检测。
const COVER_LAYER := 1 << 19
const THICKNESS := 100.0
var radius := 22.0
var is_building := false
var integrity := 0
var _spark := Vector2.ZERO
var _life := 0.0
var _pierced := false


static func intercept(tree: SceneTree, from: Vector2, to: Vector2, depth_mm: float, feedback := true, allow_breach := false) -> Vector2:
	if not tree.has_group("patrol_cover") or from.is_equal_approx(to):
		return Vector2.INF
	var ray := PhysicsRayQueryParameters2D.create(from, to, COVER_LAYER)
	ray.hit_from_inside = true
	var hit := tree.root.world_2d.direct_space_state.intersect_ray(ray)
	if hit.is_empty():
		return Vector2.INF
	# 瞄准阶段允许 HE 锁定墙后的虫子，飞行阶段依然由建筑先接弹。
	if allow_breach and hit.collider.is_building:
		return Vector2.INF
	var pierced := depth_mm > THICKNESS
	if feedback and DisplayServer.get_name() != "headless" and hit.position != from:
		hit.collider.mark_impact(hit.position, pierced)
	return Vector2.INF if pierced else hit.position


static func blast(tree: SceneTree, center: Vector2, reach: float) -> void:
	# 一次爆炸每栋只扣一格，石头、穿甲弹和装甲判定不参与耐久结算。
	for house: StaticBody2D in tree.get_nodes_in_group("patrol_building"):
		var total: float = reach + house.radius
		if house.global_position.distance_squared_to(center) > total * total:
			continue
		house.integrity -= 1
		if house.integrity <= 0:
			house.remove_from_group("patrol_building")
			house.remove_from_group("patrol_cover")
			house.queue_free()
		else:
			house.mark_impact(house.global_position + house.global_position.direction_to(center) * house.radius, false)


func _ready() -> void:
	add_to_group("patrol_cover")
	collision_layer = 1 | COVER_LAYER
	if is_building:
		add_to_group("patrol_building")
	collision_mask = 0
	z_index = -2
	var shape := CollisionShape2D.new()
	var disc := CircleShape2D.new()
	disc.radius = radius
	shape.shape = disc
	add_child(shape)
	set_process(false)


func mark_impact(point: Vector2, pierced: bool) -> void:
	_spark = to_local(point)
	_pierced = pierced
	_life = 0.14
	set_process(true)
	queue_redraw()


func _process(delta: float) -> void:
	_life = maxf(0.0, _life - delta)
	set_process(_life > 0.0)
	queue_redraw()


func _draw() -> void:
	_draw_cover()
	if _life > 0.0:
		var color := Color("89fff7") if _pierced else Color("ffb856")
		color.a = _life / 0.14
		var d := _spark.normalized()
		for i in range(-2, 3):
			draw_line(_spark, _spark + d.rotated(i * 0.56) * (5.0 + 42.0 * _life), color, 1.4, true)


func _draw_cover() -> void:
	# 各层采用固定的局部种子，不推进战斗掉落和升级抽签的随机数。
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(position)
	for i in 17:
		var tip := Vector2.from_angle(rng.randf_range(0, TAU)) * radius * rng.randf_range(1.0, 1.40)
		var r := rng.randf_range(0.5, 2.0)
		draw_circle(tip + Vector2(1, 1), r * 1.1, Color("45251b83"))
		draw_circle(tip, r, Color("b18257"))
		draw_circle(tip - Vector2(0.3, 0.5), r * 0.52, Color("d8af7d"))
	_block(rng, Vector2.ZERO, radius)
	_block(rng, Vector2(-0.7, 0.49) * radius, radius * 0.4)
	_block(rng, Vector2(0.48, -0.74) * radius, radius * 0.29)


func _block(rng: RandomNumberGenerator, center: Vector2, size: float) -> void:
	var base := PackedVector2Array()
	var cap := PackedVector2Array()
	var shadow := PackedVector2Array()
	var light := Vector2(-0.72, -0.70)
	var step := TAU / 10.0
	for i in 10:
		var delta := Vector2.from_angle(step * (i + rng.randf_range(-0.27, 0.27))) * size
		base.append(center + delta * rng.randf_range(0.95, 1.12))
		shadow.append(base[i] - light * size * 0.28)
		cap.append(center + light * size * 0.10 + delta * rng.randf_range(0.54, 0.69))
	draw_colored_polygon(shadow, Color("48281877"))
	draw_colored_polygon(base, Color("4c3830"))
	for i in 10:
		var k := (i + 1) % 10
		var shade := clampf(0.48 + light.dot((base[i] - center).normalized()) * 0.44 + rng.randf_range(-0.1, 0.1), 0, 1)
		var stone := Color("463733").lerp(Color("d8ad77"), shade)
		draw_colored_polygon(PackedVector2Array([base[i],base[k],cap[i]]), stone)
		draw_colored_polygon(PackedVector2Array([base[k],cap[k],cap[i]]), stone.darkened(0.04))
		draw_line(base[i], cap[i], stone.lightened(0.13), 0.6, true)
	draw_colored_polygon(cap, Color("a68163"))
	for i in 10:
		var k := (i + 1) % 10
		var middle := center + light * size * 0.30
		draw_colored_polygon(PackedVector2Array([cap[i],cap[k],middle]), Color("917059").lerp(Color("cda378"), rng.randf()))
		draw_line(cap[i], cap[k], Color("e7bd86a0"), 0.85, true)
	for i in [0,4,7]:
		var crack := cap[i].lerp(center, 0.45)
		draw_polyline(PackedVector2Array([base[i],cap[i],crack,crack.lerp(cap[i+1],0.46)]),Color("51352bba"),0.85,true)
