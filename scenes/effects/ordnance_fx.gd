extends RefCounted
## 坐标、穿透标记和半径都来自已经结算的弹道。特效不参与命中，也不抽战斗随机数。
const BLAST = preload("res://scenes/effects/ordnance_blast.gdshader")
const HOT := Color("fff9d9")
const BLAST_LIMIT := 12
const TRAIL_LIMIT := 40
const LIGHT_LENGTH := 46.0
const HEAVY_LENGTH := 94.0


static func tint(kind: String) -> Color:
	match kind:
		"ap": return Color("57e6eb")
		"apfsds": return Color("be97ff")
		"rocket": return Color("ff5223")
		"sap": return Color("f8c342")
		"heat": return Color("ff756a")
		"missile": return Color("ffba44")
	return Color("ff8a24")


static func _layer(tree: SceneTree, point: Vector2, reach: float) -> Node2D:
	if DisplayServer.get_name() == "headless":
		return null
	var layer := tree.get_first_node_in_group("foreground_layer") as Node2D
	if not layer:
		return null
	var view := layer.get_canvas_transform()
	if not layer.get_viewport_rect().grow(reach * view.x.length()).has_point(view * point):
		return null
	return layer


## 结算仍从车体中心开始，只有视觉轨迹从炮口起。乱射和分裂保留自己的起点。
static func muzzle(tree: SceneTree, origin: Vector2, direction: Vector2) -> Vector2:
	if DisplayServer.get_name() == "headless":
		return origin
	var player := tree.get_first_node_in_group("player") as Node2D
	if not player or not player.global_position.is_equal_approx(origin):
		return origin
	var mount := player.get_node_or_null("Visuals/Mount") as Node2D
	if not mount or direction.dot(Vector2.from_angle(mount.global_rotation)) < .95:
		return origin
	return mount.muzzle()


static func blast(tree: SceneTree, center: Vector2, radius: float, kind := "he") -> void:
	var layer := _layer(tree, center, radius)
	if not layer or radius <= 0.0 or tree.get_node_count_in_group("ordnance_blast") >= BLAST_LIMIT:
		return
	var burst := Burst.new()
	burst.position = layer.to_local(center)
	burst.radius = radius
	burst.duration = clampf(radius * .009, .21, .58)
	burst.z_index = 1
	burst.phase = fposmod(center.x * .17 + center.y * .073, TAU)
	var plume := ShaderMaterial.new()
	plume.shader = BLAST
	plume.set_shader_parameter("accent", tint(kind))
	plume.set_shader_parameter("variation", burst.phase * 7.0)
	burst.plume = plume
	burst.add_to_group("ordnance_blast")
	layer.add_child(burst)


## 尾端渐隐，火花头部收尖。长径和方向均来自真实的前后位置。
class Streak:
	static func render(canvas: Node2D, tail: Vector2, tip: Vector2, half_width: float, color: Color) -> void:
		var axis := tip - tail
		if axis.length_squared() < .025 or half_width < .04:
			return
		var shoulder := tip - .16 * axis
		var wing := axis.orthogonal().normalized() * half_width
		var dim := Color(color, .08 * color.a)
		canvas.draw_polygon(PackedVector2Array([tail, shoulder - wing, tip, shoulder + wing]),
			PackedColorArray([dim, color, Color(HOT, color.a), color]))


class Burst extends Node2D:
	var plume: ShaderMaterial
	var radius: float
	var duration: float
	var phase: float
	var age := 0.0

	func _ready() -> void:
		var fire := Polygon2D.new()
		fire.polygon = PackedVector2Array([
			Vector2(-1,-1), Vector2(1,-1), Vector2(1,1), Vector2(-1,1)])
		fire.scale = Vector2.ONE * radius
		fire.material = plume
		fire.show_behind_parent = true
		add_child(fire)

	func _process(delta: float) -> void:
		age += delta / duration
		if age >= 1.0:
			queue_free()
			return
		plume.set_shader_parameter("age", age)
		queue_redraw()

	func _draw() -> void:
		var fade := 1.0 - age
		var reach := radius * (1.0 - pow(fade, 4.0))
		var count := 15 if radius >= 30.0 else 7
		for i in count:
			var ray := Vector2.from_angle(phase + i * 2.4)
			var tip := ray * reach * (.73 + .24 * sin(i * 23.0 + phase))
			tip.y += age * age * 5.0
			var length := minf(reach * .47, radius * fade * fade * (.26 + .16 * sin(phase + i * 41.0)))
			var width := 1.14 if i % 3 == 0 else .74
			Streak.render(self, tip - ray * length, tip, width, Color("ffdc7c", fade))
			if i % 3 == 0:
				draw_circle(tip, 1.45 * fade, Color(HOT, fade))


## 碰撞时弹体会立即释放，短暂保留最后一段。避免低帧率下近距离开火只剩命中数字。
static func afterimage(tree: SceneTree, start: Vector2, end: Vector2, forward: Vector2, kind: String, heavy: bool) -> void:
	if (end - start).dot(forward) < 2.0 or tree.get_node_count_in_group("ordnance_trail") >= TRAIL_LIMIT:
		return
	var length := start.distance_to(end)
	var layer := _layer(tree, end, minf(length, 100.0))
	if not layer:
		return
	var tail := Wake.new()
	tail.position = layer.to_local(end)
	tail.rotation = (end - start).angle()
	tail.draw.connect(draw_tracer.bind(tail, length, kind, heavy))
	tail.heavy = heavy
	tail.z_index = 2
	tail.add_to_group("ordnance_trail")
	layer.add_child(tail)


class Wake extends Node2D:
	var heavy: bool

	func _process(delta: float) -> void:
		self_modulate.a = maxf(0.0, self_modulate.a - delta / (.115 if heavy else .080))
		if self_modulate.a <= 0.0:
			queue_free()


## 弹头中心在 +X 轴原点，尾迹不会反向穿过炮口或上一处弹射点。
static func straight_round(canvas: Node2D, start: Vector2, kind: String, heavy: bool) -> void:
	var tail := canvas.to_local(start)
	if tail.x >= 0.0:
		return
	canvas.draw_set_transform(Vector2.ZERO, (-tail).angle())
	draw_tracer(canvas, tail.length(), kind, heavy)


static func draw_tracer(canvas: Node2D, distance: float, kind: String, heavy: bool) -> void:
	if distance < .2:
		return
	var color := tint(kind)
	var length := minf(distance, HEAVY_LENGTH if heavy else LIGHT_LENGTH)
	var width := 2.45 if heavy else 1.38
	if kind == "apfsds":
		width *= .78
	var base := Vector2.LEFT * length
	Streak.render(canvas, base, Vector2.ZERO, width * 1.68, Color(color.darkened(.53), .55))
	Streak.render(canvas, base * .92, Vector2.ZERO, width, color)
	Streak.render(canvas, base * .71, Vector2.ZERO, width * .55, HOT)
	if kind == "he" or kind == "rocket":
		canvas.draw_circle(Vector2.ZERO, width * 1.55, color.darkened(.41))
		canvas.draw_circle(Vector2.ZERO, width, HOT)
	elif kind == "apfsds":
		Streak.render(canvas, base * .98, base * .76, width * .58, color)
		Streak.render(canvas, base * .32, Vector2.ZERO, width, Color.WHITE)
	else:
		canvas.draw_circle(Vector2.ZERO, width * .9, HOT)
