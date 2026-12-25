extends Control
## 青色折线指向当前这批增援留出的空当。场上已有的敌人仍会自由追击。

const MINT: Color = Color("8cf0d5")
const AMBER: Color = Color("ffb468")
const RED: Color = Color("ff8158")
const SECTORS: int = 16
const INK: Color = Color("21232bf0")
var manager: Node
var player: Node2D
var _lead: float
var _scan_at: float = 0.0
var _threats := PackedInt32Array()


func _ready() -> void:
	name = "SwarmGuide"
	_threats.resize(SECTORS)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _process(_delta: float) -> void:
	if not is_instance_valid(player) or manager.arena_time_manager.objectives.is_finished():
		queue_free()
		return
	var start: float = manager.SWARM_START + (manager.swarm_wave - 1) * manager.SWARM_PERIOD
	var elapsed: float = manager.arena_time_manager.get_time_elapsed()
	_lead = start - elapsed
	visible = _lead > -manager.SWARM_DURATION[manager.swarm_wave - 1]
	if visible:
		if elapsed >= _scan_at:
			_scan_at = elapsed + 0.12
			_scan_threats()
		queue_redraw()


func _scan_threats() -> void:
	# 只为画面外的成群敌人预警，不给每只虫画一根箭头。
	var screen := Rect2(Vector2.ZERO, size)
	var center: Vector2 = player.get_global_transform_with_canvas().origin
	_threats.fill(0)
	for enemy: Node2D in manager.tracked_enemies:
		if not is_instance_valid(enemy):
			continue
		var point: Vector2 = enemy.get_global_transform_with_canvas().origin
		if screen.has_point(point):
			continue
		var sector := roundi((point - center).angle() * SECTORS / TAU)
		_threats[posmod(sector, SECTORS)] += 1


func _draw_threats(center: Vector2) -> void:
	for i: int in SECTORS:
		var count: int = _threats[i]
		if count < 3:
			continue
		var ray := Vector2.from_angle(TAU * i / SECTORS)
		var edge := Vector2(size.x if ray.x > 0 else 0.0, size.y if ray.y > 0 else 0.0)
		var dx := absf(edge.x - center.x) / maxf(0.001, absf(ray.x))
		var dy := absf(edge.y - center.y) / maxf(0.001, absf(ray.y))
		var normal := Vector2(signf(ray.x), 0) if dx < dy else Vector2(0, signf(ray.y))
		var pos := center + ray * minf(dx, dy) - normal * 5.0
		var accent := RED if count >= 6 else AMBER
		var half := normal.orthogonal() * minf(55.0, count * 6.0)
		draw_line(pos - half, pos + half, INK, 10.0)
		draw_line(pos - half, pos + half, accent, 5.0)
		var wing := normal.orthogonal() * 13.0
		var points := PackedVector2Array([pos + wing, pos - normal * 13.0, pos - wing])
		draw_polyline(points, INK, 9.0, true)
		draw_polyline(points, accent, 4.5, true)


func _draw() -> void:
	if not is_instance_valid(player):
		return
	var center: Vector2 = player.get_global_transform_with_canvas().origin
	_draw_threats(center)
	var gap: Vector2 = manager.swarm_gap
	var left: float = size.x * 0.5 - 144.0
	var font: Font = get_theme_default_font()
	var label := "虫潮  %d / 3" % manager.swarm_wave
	var state := "%d 秒后合围" % ceili(_lead) if _lead > 0 else "%d 只追击" % manager.random_enemy_count
	var tint := AMBER if _lead > 0 else RED
	draw_rect(Rect2(left, 71, 288, 47), INK)
	draw_string(font, Vector2(left, 101), label, HORIZONTAL_ALIGNMENT_CENTER, 144, 23, tint)
	draw_line(Vector2(left + 144, 80), Vector2(left + 144, 104), Color("776450"), 2)
	draw_string(font, Vector2(left + 144, 101), state, HORIZONTAL_ALIGNMENT_CENTER, 144, 23, Color("fff0d6"))
	for i: int in 3:
		var color: Color = tint if i < manager.swarm_wave else Color("60554d")
		draw_rect(Rect2(left + i * 97.0, 113, 94, 5), color)

	var side: Vector2 = gap.orthogonal()
	for radius: float in [104.0, 122.0]:
		var tip: Vector2 = center + gap * radius
		var tail: Vector2 = tip - gap * 10.0
		var points: PackedVector2Array = PackedVector2Array([tail + side * 14.0, tip, tail - side * 14.0])
		draw_polyline(points, INK, 10.0, true)
		draw_polyline(points, MINT, 5.0, true)
