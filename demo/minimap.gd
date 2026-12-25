extends Control
## 固定北向。地形沿用场景的轮廓，动态标记只读实时对象，不另开第二台摄像机。
const GOLD := Color("ffd28a")
const MINT := Color("94f4e6")
const PALE := Color("f4f1df")
const RED := Color("ff7755")
const COLORS := {"soft_sand":Color("80603d"),"grass":Color("41795a"),"hard_ground":Color("949fa0"),
	"river":Color("3684a4"),"toxic":Color("b1ca46"),"contaminated":Color("866086")}
const LEGEND := ["公路","河道","草地","毒区","松沙","废墟","敌群","炮击"]
const SWATCH := [Color("b8c5c6"),Color("5cb9da"),Color("70b875"),Color("c7ec53"),Color("ab8050"),GOLD,RED,Color("ffad4e")]
var car: Node2D
var level: Node
var strike: Node
var expanded := false
var _refresh := 0.0
var _layers: Array[Dictionary] = []
var _scale := 0.0
var _view := Control.new()
var _origin := Vector2.ZERO
var _clock := 0.0


func _ready() -> void:
	name = "Minimap"
	mouse_filter = MOUSE_FILTER_IGNORE
	_view.mouse_filter = MOUSE_FILTER_IGNORE
	_view.clip_contents = true
	_view.draw.connect(_chart)
	add_child(_view)
	_layout()
	if DisplayServer.get_name() != "headless":
		_index(level.get_node("Regions"))
		_layers.sort_custom(func(a,b):return a.order<b.order)
	else:
		set_process(false)


func _layout() -> void:
	size = Vector2(532,412) if expanded else Vector2(288,226)
	position = Vector2(1888-size.x,150)
	_view.position = Vector2(5,36)
	_view.size = size - Vector2(10, 109 if expanded else 41)
	_scale = _view.size.x / (3040.0 if expanded else 1620.0)
	queue_redraw()
	_view.queue_redraw()


func _unhandled_key_input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed and not e.echo and e.keycode==KEY_M and not get_tree().paused:
		expanded = not expanded
		_layout()
		get_viewport().set_input_as_handled()


func _index(n: Node) -> void:
	# 关卡加载后缓存静态碰撞轮廓，房屋和岩石另按存活状态绘制。
	if n is TerrainZone and COLORS.has(n.terrain_name):
		var id: String = n.terrain_name
		for shape in n.get_children():
			var poly := PackedVector2Array()
			if shape is CollisionPolygon2D:
				poly = shape.global_transform * shape.polygon
			elif shape is CollisionShape2D and shape.shape is CircleShape2D:
				for i in 24:
					poly.append(shape.to_global(Vector2.from_angle(i*TAU/24) * shape.shape.radius))
			elif shape is CollisionShape2D and shape.shape is RectangleShape2D:
				var r: Rect2 = shape.shape.get_rect()
				poly = shape.global_transform * PackedVector2Array([r.position,Vector2(r.end.x,r.position.y),r.end,Vector2(r.position.x,r.end.y)])
			if poly.size()<3: continue
			var bounds := Rect2(poly[0],Vector2.ZERO)
			for p in poly: bounds = bounds.expand(p)
			_layers.append({"id":id,"poly":poly,"bounds":bounds,"order":int(id=="river")+2*int(id=="hard_ground")})
		return
	for child in n.get_children():
		_index(child)


func _process(delta: float) -> void:
	_clock += delta
	_refresh -= delta
	if _refresh > 0.0: return
	_refresh = 0.10
	if is_instance_valid(car):
		_view.queue_redraw()
	else:
		hide()


func _draw() -> void:
	var font := get_theme_default_font()
	draw_rect(Rect2(Vector2.ZERO,size),Color("14232df6"))
	draw_rect(Rect2(Vector2.ZERO,size),Color("b79262"),false,1.5)
	draw_rect(Rect2(0,0,5,36),GOLD)
	draw_string(font,Vector2(16,25),"周边地形" if not expanded else "战术地图    /    北向",HORIZONTAL_ALIGNMENT_LEFT,-1,20,PALE)
	draw_string(font,Vector2(size.x-130,25),"M  收起" if expanded else "M  展开",HORIZONTAL_ALIGNMENT_RIGHT,114,19,MINT)
	if expanded:
		for i in LEGEND.size():
			var p := Vector2(20+(i%4)*130,size.y-46+30*floori(i/4.0))
			draw_rect(Rect2(p-Vector2(0,12),Vector2(13,13)),SWATCH[i])
			draw_string(font,p+Vector2(23,0),LEGEND[i],HORIZONTAL_ALIGNMENT_LEFT,-1,20,PALE)


func project(point: Vector2) -> Vector2:
	return _view.size * 0.5 + (point-_origin)*_scale


func _chart() -> void:
	if not is_instance_valid(car): return
	_origin = car.global_position
	var c := _view
	var middle := c.size * 0.5
	var world := Rect2(_origin-middle/_scale,c.size/_scale)
	c.draw_rect(Rect2(Vector2.ZERO,c.size),Color("091924"))
	c.draw_rect(Rect2(project(Vector2.ZERO),Vector2(19200,10800)*_scale), Color("423f35"))
	var xf := Transform2D(0.0,Vector2.ONE*_scale,0.0,project(Vector2.ZERO))
	for entry in _layers:
		if not world.intersects(entry.bounds): continue
		var pts: PackedVector2Array = xf * entry.poly
		c.draw_colored_polygon(pts, COLORS[entry.id])
		if entry.id=="hard_ground":
			c.draw_dashed_line(pts[0].lerp(pts[1],0.5),pts[2].lerp(pts[3],0.5),Color("ffecb6"),1,6)
		if entry.id=="toxic":
			var p := project(entry.bounds.get_center())
			for i in 3:
				c.draw_arc(p,5.0,i*TAU/3,i*TAU/3+1.2,6,Color("39411a"),4.5,true)
	for axis in 2:
		var unit := Vector2.RIGHT if axis==0 else Vector2.DOWN
		var start := ceilf(world.position[axis]/400.0)*400.0
		while start<world.end[axis]:
			var p := unit*project(unit*start)[axis]
			c.draw_line(p,p+c.size*(Vector2.ONE-unit),Color("ecf1d419"))
			start+=400.0
	for rock in get_tree().get_nodes_in_group("patrol_cover"):
		if not world.has_point(rock.global_position): continue
		var p := project(rock.global_position)
		if rock.is_in_group("patrol_building"):
			c.draw_rect(Rect2(p-Vector2(5,5),Vector2(10,10)),Color("32221e"))
			c.draw_rect(Rect2(p-Vector2(4,4),Vector2(8,8)),GOLD,false,2)
		else:
			c.draw_circle(p,3.6,Color("292521"))
			c.draw_circle(p,2.3,Color("af9980"))
	# 白框为实际屏幕范围。箭头尖端指车头，不随炮塔旋转。
	var camera: Camera2D = level.get_node("GameCamera")
	var visible_size := camera.get_viewport_rect().size / camera.zoom * _scale
	c.draw_rect(Rect2(project(camera.get_screen_center_position())-visible_size/2,visible_size),Color("f9f2d75e"),false,1.3)
	for bug in get_tree().get_nodes_in_group("enemy"):
		if not world.has_point(bug.global_position) or bug.is_queued_for_deletion(): continue
		var p := project(bug.global_position)
		var special: bool = bug.is_in_group("needle_lancer") or bug.is_in_group("fast_runner") or bug.is_in_group("range_heavy")
		c.draw_circle(p,5 if special else 3.7,Color("51291d"),true,-1,true)
		c.draw_circle(p,3.6 if special else 2.5,Color("ffbc61") if special else RED,true,-1,true)
	if strike and strike.active:
		var p := project(strike.center)
		c.draw_circle(p,strike.radius*_scale,Color("ff40249f"))
		c.draw_circle(p,strike.radius*_scale,Color("ffb44c"),false,2.8,true)
	if "waypoint" in level and level.waypoint.is_finite():
		var p := project(level.waypoint).clamp(Vector2(10,10),c.size-Vector2(10,10))
		c.draw_circle(p,8+sin(_clock*6),MINT,false,2,true)
		c.draw_circle(p,3,MINT)
	var manager := level.get_node("EnemyManager")
	if manager.swarm_active:
		var d: Vector2 = manager.swarm_gap
		c.draw_line(middle,middle+d*68,Color("8dfce7"),3,true)
		for side in [-1,1]:
			c.draw_line(middle+d*68,middle+d*54+d.orthogonal()*side*9,MINT,3,true)
	c.draw_string(get_theme_default_font(),Vector2(c.size.x-23,23),"N",HORIZONTAL_ALIGNMENT_LEFT,-1,18,PALE)
	c.draw_circle(middle,13,Color("0a202be0"),true,-1,true)
	c.draw_set_transform(middle,car.global_rotation)
	c.draw_colored_polygon(PackedVector2Array([Vector2(13,0),Vector2(-8,-8),Vector2(-4,0),Vector2(-8,8)]),MINT)
