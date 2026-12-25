extends TerrainZone
## 并非污染淤泥。草地和毒区的底盘速度与普通沙地相同，前者加快敌人，后者每秒造成一次环境伤害。
const GROUND := preload("res://scenes/Levels/LevelDesert/patrol_patch.gdshader")
const GRAIN := preload("res://Assets/environment/wind_sand.png")
const TOXIC_DAMAGE := 6.0
var radius := 160.0
var outline := PackedVector2Array()
var _exposure := 0.0
var _vehicle: Node


func _ready() -> void:
	super()
	add_to_group("patrol_patch")
	set_physics_process(false)
	var phase := fposmod(position.x * .37 + position.y * .058, TAU)
	var poison := terrain_name == "toxic"
	z_index = -7
	speed_multiplier = 1.0
	grip_multiplier = 1.0
	affects_enemies = not poison
	enemy_speed_multiplier = 1.3 if not poison else 1.0
	collision_layer = 0
	collision_mask = 2 if poison else (2 | 8)
	# 多边形与着色器共用三组起伏。半径是外接圆，便于地图分区和避让道路。
	for i in 48:
		var a := TAU * i / 48.0
		var edge := 0.83 + 0.09 * sin(a*3.0 + phase) + 0.05 * cos(a*5.0 - phase) + 0.03 * sin(a*9.0)
		outline.append(Vector2.from_angle(a) * radius * edge)
	var shape := CollisionPolygon2D.new()
	shape.polygon = outline
	add_child(shape)
	if DisplayServer.get_name() == "headless":
		return
	var skin := ShaderMaterial.new()
	skin.shader = GROUND
	skin.set_shader_parameter("grain", GRAIN)
	skin.set_shader_parameter("radius", radius)
	skin.set_shader_parameter("phase", phase)
	skin.set_shader_parameter("poison", poison)
	material = skin
	if poison:
		var signs := Node2D.new()
		signs.z_index = 2
		add_child(signs)
		signs.draw.connect(_warning_signs.bind(signs))


func _draw() -> void:
	var half := Vector2.ONE * (radius + 12.0)
	draw_rect(Rect2(-half,half*2.0), Color.WHITE)


func _warning_signs(canvas: Node2D) -> void:
	# 两侧的旧毒物警示桩，翻越边缘之前可见。
	for i in [3, 27]:
		var at := outline[i] + outline[i].normalized() * 3.0
		canvas.draw_set_transform(at, -global_rotation + 0.12)
		canvas.draw_line(Vector2(-1,1), Vector2(6,8),Color("30201190"),4.0)
		canvas.draw_line(Vector2.ZERO,Vector2(0,8),Color("533826"),3.0)
		var board := PackedVector2Array([Vector2(0,-8),Vector2(8,0),Vector2(0,8),Vector2(-8,0)])
		canvas.draw_colored_polygon(board, Color("382e26"))
		canvas.draw_colored_polygon(PackedVector2Array([Vector2(0,-6.6),Vector2(6.6,0),Vector2(0,6.6),Vector2(-6.6,0)]), Color("ffd369"))
		canvas.draw_circle(Vector2(0,-0.65),2.65,Color("382e26"))
		canvas.draw_rect(Rect2(-1.5,0.5,3,2.5),Color("382e26"))
		for side in [-1,1]:
			canvas.draw_circle(Vector2(side*1.1,-0.8),.75,Color("ffe782"))


func _on_body_entered(body: Node) -> void:
	super(body)
	if terrain_name == "toxic" and body.is_in_group("player"):
		_vehicle = body
		_exposure = 0.0
		set_physics_process(true)


func _on_body_exited(body: Node) -> void:
	super(body)
	if body == _vehicle:
		_vehicle = null
		_exposure = 0.0
		set_physics_process(false)


func _physics_process(delta: float) -> void:
	if not is_instance_valid(_vehicle):
		set_physics_process(false)
		return
	_exposure += delta
	if _exposure >= 1.0:
		_exposure -= 1.0
		_vehicle.health_component.damage(TOXIC_DAMAGE,{"damage_source":"toxic"})
