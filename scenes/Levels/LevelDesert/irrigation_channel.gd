extends TerrainZone
## 每段水面从一处旧公路延伸到下一处，桥下无涉水区域。水岸轮廓和碰撞共用采样点。
const ROAD_HALF := 71.0
const LENGTH := 2100.0
const WIDTH := 49.0
const STEPS := 64
var phase := 0.0


func _point(u: float, v: float) -> Vector2:
	var bend := sin(u * PI) * (sin(phase + u * TAU * 2.0) * 40.0 + sin(phase * 2.0 + u * TAU * 4.0) * 11.0)
	var width := WIDTH + sin(u * TAU * 5.0) * 6.0 + cos(u * TAU * 13.0) * 1.7
	return Vector2(lerpf(ROAD_HALF, LENGTH - ROAD_HALF, u), bend + width * v)


func _edge(offset: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	for i in STEPS + 1:
		points.append(_point(float(i) / STEPS, offset))
	return points


func _strip(half: float) -> PackedVector2Array:
	var points := _edge(-half)
	var lower := _edge(half)
	lower.reverse()
	points.append_array(lower)
	return points


func _ready() -> void:
	super()
	add_to_group("patrol_river")
	z_index = -6
	collision_layer = 0
	collision_mask = 2 | 8
	terrain_name = "river"
	speed_multiplier = preload("res://scenes/component/vehicle_impact.gd").SURFACE_SPEED.river
	grip_multiplier = 0.77
	affects_enemies = true
	enemy_speed_multiplier = 0.67
	var shape := CollisionPolygon2D.new()
	shape.polygon = _strip(1.0)
	add_child(shape)


func _draw() -> void:
	# 水道、卵石滩和浅水区。明暗交界随宽度变化，公路桥保持硬地抓地。
	draw_colored_polygon(_strip(1.29), Color("98653874"))
	draw_colored_polygon(_strip(1.19), Color("9f724cca"))
	draw_colored_polygon(_strip(1.08), Color("76654d"))
	draw_colored_polygon(_strip(1.0), Color("88a992"))
	draw_colored_polygon(_strip(0.87), Color("599a91"))
	draw_colored_polygon(_strip(0.72), Color("388083"))
	draw_colored_polygon(_strip(0.49), Color("32787f"))
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(position)
	for side in [-1.0,1.0]:
		draw_polyline(_edge(side * 1.16), Color("eac08889"), 2.0, true)
		draw_polyline(_edge(side * 0.96), Color("e0f6dc87"), 1.3, true)
		for i in 160:
			var point := _point(rng.randf(), side * rng.randf_range(0.88, 1.25))
			var extent := rng.randf_range(0.5, 2.7)
			draw_circle(point + Vector2(0.7, 1.1), extent, Color("4239329c"))
			draw_circle(point, extent, Color("a78667"))
			draw_circle(point - Vector2(0.3, 0.4), extent * 0.56, Color("d7bb8b"))
	for i in 400:
		var u := rng.randf()
		var v := rng.randf_range(-0.98,0.98)
		var p := _point(u, v)
		var length := rng.randf_range(0.001,0.011)
		var color := Color("a9e3d753") if i % 2 else Color("1c586650")
		draw_line(p, _point(minf(1.0, u + length), v), color, rng.randf_range(0.5,1.2), true)
		if i % 9 == 0:
			draw_line(p + Vector2(-2.0, 2.0), p + Vector2(4.0,2.0),Color("d6faf0a6"),0.8,true)
	_bridge()


func _bridge() -> void:
	draw_rect(Rect2(-73,-66,152,143), Color("322a279c"))
	draw_rect(Rect2(-73,-69,146,138), Color("503c33"))
	for i in 17:
		var y := -68 + i * 8
		var tint := Color("896549").lerp(Color("b18a63"), float((i * 7) % 11)/11.0)
		draw_rect(Rect2(-70,y,140,7), tint)
		draw_line(Vector2(-70,y), Vector2(70,y), Color("d4ad79"), 0.8)
		draw_line(Vector2(-67,y+5), Vector2(68,y+4), Color("5e473e45"), 1.0)
		draw_line(Vector2((i*27)%68-34,y), Vector2((i*27)%68-34,y+7), Color("644835"), 0.75)
	for side: int in [-1,1]:
		var x := 65.0 * side
		draw_line(Vector2(x,-70),Vector2(x,70),Color("393539"),5)
		draw_line(Vector2(x,-69),Vector2(x,69),Color("8e8a75"),2.0)
		draw_line(Vector2(x*0.43,-68),Vector2(x*0.43,68),Color("4c3c3864"),10.0)
		for y in range(-64,65,16):
			draw_circle(Vector2(x,y), 2.8, Color("473b36"))
			draw_circle(Vector2(x-0.4,y-0.6), 1.9, Color("e7ae4c"))
		for y in [-70.0,70.0]:
			draw_rect(Rect2(x-5, y-4, 10, 8), Color("302f32"))
			draw_line(Vector2(x-4,y+2),Vector2(x+2,y-3),Color("ffb455"),2.5,true)
