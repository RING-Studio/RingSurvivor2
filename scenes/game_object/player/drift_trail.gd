extends Node2D
## 接地点按实际走过的距离压印。世界坐标留在地面，车轮上可见的胎纹则跟车旋转。
const Motion = preload("res://scenes/component/velocity_component.gd")
const TRACK_LIFETIME := 1.65
const DUST_LIFETIME := 0.54
const WATER_LIFETIME := 0.77
const MAX_MARKS := 360
# demo/art/chassis.png 按 mount.assemble 缩成 86 宽后的轴位、半轮距和胎宽。
const AXLES := {
	"improved_sedan": [-23.0, 24.0],
	"wheeled_vehicle": [-21.0, -2.0, 18.0],
	"armored_car": [-28.0, 27.0],
	"tank": [-30.0, 30.0],
}
const GAUGE := {
	"improved_sedan": Vector2(18.8, 6.0),
	"wheeled_vehicle": Vector2(16.2, 6.6),
	"armored_car": Vector2(21.2, 9.0),
	"tank": Vector2(19.6, 8.8),
}

class Contact:
	var local: Vector2
	var previous: Vector2
	var remainder := 0.0
	var roll := 0.0

class Mark:
	var start: Vector2
	var end: Vector2
	var normal: Vector2
	var spray: Vector2
	var variation: float
	var terrain: String
	var strength: float
	var skid: bool
	var age := 0.0

@onready var _vehicle: CharacterBody2D = get_parent() as CharacterBody2D
@onready var _motion: Motion = $"../VelocityComponent"
var _marks: Array[Mark] = []
var _wheels: Array[Contact] = []
var _hull: String
var _tracked: bool
var _width: float
var _spacing: float
var _dust := GradientTexture2D.new()
var _gear: Node2D


func _ready() -> void:
	_dust.width = 32
	_dust.height = 32
	_dust.fill = GradientTexture2D.FILL_RADIAL
	_dust.fill_from = Vector2(0.5, 0.5)
	_dust.fill_to = Vector2(1.0, 0.5)
	_dust.gradient = Gradient.new()
	_dust.gradient.colors = PackedColorArray([Color.WHITE, Color("ffffff00")])
	var config := GameManager.get_vehicle_config(GameManager.current_vehicle)
	_hull = config.get("车辆类型", "improved_sedan")
	if not AXLES.has(_hull):
		_hull = "improved_sedan"
	_tracked = _hull in ["armored_car", "tank"]
	var gauge: Vector2 = GAUGE[_hull]
	var unit := _vehicle.global_transform.y.length()
	_width = gauge.y * unit
	_spacing = (9.0 if _tracked else 10.5) * unit
	for x: float in AXLES[_hull]:
		for side in [-1.0, 1.0]:
			var contact := Contact.new()
			contact.local = Vector2(x, gauge.x * side)
			contact.previous = _vehicle.to_global(contact.local)
			_wheels.append(contact)
	if GameManager.get_meta("workshop_demo", false):
		_gear = Node2D.new()
		_gear.name = "RunningGear"
		_gear.draw.connect(_draw_gear)
		_vehicle.get_node("Visuals").add_child(_gear)


func _physics_process(delta: float) -> void:
	var redraw := not _marks.is_empty()
	for mark in _marks:
		mark.age += delta
	while not _marks.is_empty() and _marks[0].age >= TRACK_LIFETIME:
		_marks.pop_front()
	var forward := _vehicle.global_transform.x.normalized()
	var moved := false
	for wheel in _wheels:
		var point := _vehicle.to_global(wheel.local)
		var travel := point - wheel.previous
		wheel.previous = point
		var length := travel.length()
		# 暂停、顶墙时不空转。重置点位或跳帧超出采样预算时断开。
		if length < 0.001:
			continue
		if length > _spacing * 6.0:
			wheel.remainder = 0.0
			continue
		var longitudinal := travel.dot(forward)
		wheel.roll += longitudinal / _vehicle.global_transform.x.length()
		var direction := travel / length
		var next := _spacing - wheel.remainder
		while next <= length:
			var end := point - direction * (length - next)
			_stamp(wheel, end, direction, travel / delta, longitudinal)
			next += _spacing
		wheel.remainder = length - next + _spacing
		moved = true
	if redraw or moved:
		queue_redraw()
	if moved and _gear:
		_gear.queue_redraw()


func _surface(point: Vector2) -> String:
	# 车身与水道相交时，另一侧车轮仍可能在桥板上。
	if _motion.terrain_zones.is_empty():
		return _vehicle.current_terrain
	for i in range(_motion.terrain_zones.size() - 1, -1, -1):
		var zone := _motion.terrain_zones[i]
		if zone.terrain_name == "river":
			var shore := zone.get_child(0) as CollisionPolygon2D if zone.get_child_count() > 0 else null
			if shore and not Geometry2D.is_point_in_polygon(shore.to_local(point), shore.polygon):
				continue
		elif zone.terrain_name == "hard_ground":
			var deck := zone.get_node_or_null("CollisionShape2D") as CollisionShape2D
			if deck and deck.shape is RectangleShape2D and not deck.shape.get_rect().has_point(deck.to_local(point)):
				continue
		return zone.terrain_name
	return "default"


func _stamp(wheel: Contact, point: Vector2, direction: Vector2, speed: Vector2, longitudinal: float) -> void:
	var mark := Mark.new()
	mark.start = point - direction * _spacing
	mark.end = point
	var outward := _vehicle.global_transform.y.normalized() * signf(wheel.local.y)
	mark.normal = direction.orthogonal()
	if mark.normal.dot(outward) < 0.0:
		mark.normal *= -1.0
	mark.terrain = _surface(point)
	var lateral := speed.dot(outward)
	mark.skid = _motion.is_drifting or (_tracked and absf(direction.dot(outward)) > 0.42)
	var trailing := wheel.local.x * longitudinal <= 0.0 and absf(wheel.local.x) > 5.0
	mark.strength = 1.0 if trailing else (0.62 if mark.skid else 0.30)
	if mark.terrain == "river" or (trailing and (mark.terrain != "hard_ground" or mark.skid)):
		# 依据压印位置打散飞沫，不消耗战斗随机数。
		mark.variation = sin(point.dot(Vector2(1.91, 4.37)))
		var kick := clampf(speed.length() * 0.34, 3.0, 36.0)
		mark.spray = (outward * (1.05 + 0.37 * mark.variation) - direction * 0.55) * kick - outward * lateral * 0.54
	_marks.append(mark)
	if _marks.size() > MAX_MARKS:
		_marks.pop_front()


func _draw() -> void:
	for mark in _marks:
		if mark.terrain == "river":
			if mark.age < WATER_LIFETIME:
				_draw_wake(mark)
			continue
		var fade := (1.0 - mark.age / TRACK_LIFETIME) * mark.strength
		var hard := mark.terrain == "hard_ground"
		var depth := 0.22 if hard else (0.68 if mark.terrain == "soft_sand" else 0.51)
		if mark.skid:
			depth = 0.88
		var ink := Color("201f22") if hard else Color("532e20")
		var shoulder := mark.normal * _width * 0.5
		draw_line(mark.start, mark.end, Color(ink, fade * depth * 0.76), _width, true)
		if mark.strength > 0.5:
			var offset := (mark.end - mark.start) * (0.0 if _tracked else 0.29)
			draw_line(mark.end - shoulder, mark.end + shoulder - offset,
				Color(ink, fade * depth), _width * (0.35 if _tracked else 0.27), true)
			if not hard:
				draw_line(mark.start + shoulder, mark.end + shoulder, Color(1,0.85,0.58,fade*0.36), 0.58, true)
	for i in range(_marks.size() - 1, -1, -1):
		var mark := _marks[i]
		if mark.age >= DUST_LIFETIME:
			break
		if not mark.spray.is_zero_approx() and mark.terrain != "river":
			_draw_dust(mark)


func _draw_dust(mark: Mark) -> void:
	var t := mark.age / DUST_LIFETIME
	var power := minf(mark.spray.length() / 16.0, 1.0)
	var center := mark.end + mark.spray * mark.age * (1.0 - t * 0.38)
	var radius := (2.1 + 11.0 * t) * (1.26 if mark.skid else 1.0) * (1.0 + 0.23 * mark.variation)
	var tint := Color("ffe1aa") if mark.terrain != "hard_ground" else Color("e1e2df")
	tint.a = power * (1.0 - t) * (0.85 if mark.skid else 0.49)
	draw_texture_rect(_dust, Rect2(center - Vector2.ONE * radius, Vector2.ONE * radius * 2.0), false, tint)
	var fleck := center + mark.normal * mark.variation * radius
	draw_circle(fleck, 0.6, Color(0.43, 0.27, 0.15, tint.a * 1.4), true, -1.0, true)


func _draw_wake(mark: Mark) -> void:
	var t := mark.age / WATER_LIFETIME
	var spread := mark.normal * (0.4 + t * 11.0 + mark.variation * 1.25)
	var crest := mark.end + spread
	var fade := (1.0 - t) * sqrt(mark.strength)
	draw_line(mark.start + spread * 0.48, mark.end + spread * 0.48, Color(0.04, 0.28, 0.32, fade * 0.46), _width * 1.8, true)
	draw_line(mark.start + spread, crest, Color(0.55, 0.92, 0.88, fade * 0.72), _width * 1.36, true)
	if mark.variation > -0.7:
		draw_line(mark.start + spread * 1.26, crest + spread * 0.13, Color(0.90, 1, 0.95, fade), 1.3, true)
	if t < 0.55:
		var spray := mark.end + mark.spray * mark.age * 1.75 + Vector2.UP * sin(t * TAU) * 3.0
		draw_circle(spray, 1.08 - t, Color(0.88, 1, 0.96, fade), true, -1.0, true)


func _draw_gear() -> void:
	# 左右履带用各自的有符号纵向位移，支点转向时一进一退。
	for wheel in _wheels:
		if _tracked and wheel.local.x > 0.0:
			continue
		var span := 28.0 if _tracked else 5.6
		var pitch := 4.4 if _tracked else 3.9
		var x := -span + fposmod(wheel.roll, pitch)
		var height := 2.9 if _tracked else 2.0
		while x < span:
			var center := Vector2(x if _tracked else wheel.local.x + x, wheel.local.y)
			_gear.draw_line(center - Vector2.DOWN * height, center + Vector2.DOWN * height, Color("191718ba"), 1.3, true)
			center.x += 0.96
			_gear.draw_line(center - Vector2.DOWN * height, center + Vector2.DOWN * height, Color("ffdd9580"), 0.8, true)
			x += pitch
