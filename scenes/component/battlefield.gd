extends ColorRect
## 与地图共用边界，避免玩家驶出镜头后停刷、无法返回。
func _ready() -> void:
	var walls: StaticBody2D = StaticBody2D.new()
	# 只拦截玩家，精英波从边缘外出现时仍可进场。
	walls.collision_layer = 32
	walls.collision_mask = 0
	add_child(walls)
	var corners: PackedVector2Array = PackedVector2Array([Vector2.ZERO,
		Vector2(size.x, 0), size, Vector2(0, size.y), Vector2.ZERO])
	for i: int in range(4):
		var edge: SegmentShape2D = SegmentShape2D.new()
		edge.a = corners[i]
		edge.b = corners[i + 1]
		var collider: CollisionShape2D = CollisionShape2D.new()
		collider.shape = edge
		walls.add_child(collider)
	# 内侧黄黑条纹提前提示边界。
	var stripe: Line2D = Line2D.new()
	stripe.points = corners
	stripe.width = 16.0
	stripe.default_color = Color("442b25")
	add_child(stripe)
	var dashes: Line2D = Line2D.new()
	var pattern: GradientTexture2D = GradientTexture2D.new()
	pattern.width = 32
	pattern.height = 16
	pattern.fill_to = Vector2.RIGHT
	pattern.gradient = Gradient.new()
	pattern.gradient.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CONSTANT
	pattern.gradient.colors = PackedColorArray([Color("edbb60"), Color.TRANSPARENT])
	pattern.gradient.offsets = PackedFloat32Array([0.0, 0.5])
	dashes.points = corners
	dashes.width = 12.0
	dashes.texture = pattern
	dashes.texture_mode = Line2D.LINE_TEXTURE_TILE
	dashes.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	add_child(dashes)
