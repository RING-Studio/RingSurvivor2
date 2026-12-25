extends "res://scenes/Levels/LevelDesert/patrol_cover.gd"
## 四种旧公路设施共用岩石的碰撞、遮线和穿透判断。图集每格保留了投影。
const ROOFS := preload("res://demo/art/ruins.png")
const MAX_INTEGRITY := 3
var variant := 0


func _init() -> void:
	is_building = true
	integrity = MAX_INTEGRITY


func _ready() -> void:
	super()
	texture_filter = TEXTURE_FILTER_LINEAR_WITH_MIPMAPS


func _draw_cover() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(position)
	# 地基外沿和散落的砖块跟随建筑一起移除。
	for i in 28:
		var at := Vector2.from_angle(rng.randf_range(0,TAU)) * radius * rng.randf_range(1.0,1.45)
		var size := Vector2(rng.randf_range(0.8,3.8), rng.randf_range(0.5,1.8))
		draw_rect(Rect2(at, size), Color("573a2c9b"))
		draw_rect(Rect2(at-Vector2(0.5,0.65), size),Color("986541").lerp(Color("ecc083"),rng.randf()))
	var cell := ROOFS.get_size() * 0.5
	var source := Rect2(Vector2(variant % 2, variant / 2) * cell, cell)
	var half := Vector2.ONE * radius * 1.17
	var shade := Color.WHITE.lerp(Color("9e8771"), (MAX_INTEGRITY - integrity) * 0.45)
	draw_texture_rect_region(ROOFS, Rect2(-half,half*2), source, shade)
	if integrity == MAX_INTEGRITY:
		return
	# 墙面开裂、焦痕及剩余抗爆格。保持水平，不随倾斜公路一起旋转。
	for i in MAX_INTEGRITY - integrity:
		var origin := Vector2(-0.26,0.24) if i == 0 else Vector2(0.32,-0.36)
		origin *= radius
		for layer in range(4,0,-1):
			draw_circle(origin, layer*2.1, Color("1d150f48"))
		for j in 5:
			var step := Vector2.from_angle(j*TAU/5.0 + rng.randf()*0.3) * radius * 0.155
			var crack := PackedVector2Array([origin,origin+step,origin+step*2.0+step.orthogonal()*0.45,origin+step*3.6])
			draw_polyline(crack, Color("281d1af1"),1.25,true)
	draw_set_transform(Vector2(0,-radius-6),-global_rotation)
	draw_rect(Rect2(-13,-2.5,26,5), Color("322922d9"))
	for i in MAX_INTEGRITY:
		draw_rect(Rect2(-11+i*8,-1,6,2), Color("ffc55b") if i < integrity else Color("80594a"))
	draw_set_transform(Vector2.ZERO,0)
