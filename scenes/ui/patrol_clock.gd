extends Control
## 试泵共用目标时钟。仪表显示经过时长、击杀进度和 60 击杀提供的一次抢修。
const INK = Color("19212cf2")
const GOLD = Color("ffcc81")
const MINT = Color("95ded8")
const PAPER = Color("fff0d6")
var level: Node
var _second: int = -1
var _kills: int = -1
var _repaired: bool = false
var _repaired_at: float
var _confirm: bool = false
var _low: bool = false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _process(_delta: float) -> void:
	if GameManager.mission_resolved:
		hide()
		return
	var elapsed: float = level.objective_manager.get_time_elapsed()
	var second = mini(600, int(elapsed))
	var low: bool = is_instance_valid(level._player_health_component) and level._player_health_component.get_health_percent() < 0.55
	if not _repaired and level.patrol_repaired:
		_repaired_at = elapsed
	var confirm: bool = level.patrol_repaired and elapsed - _repaired_at < 1.8
	if second == _second and level.patrol_kills == _kills and _repaired == level.patrol_repaired and _confirm == confirm and low == _low:
		return
	_second = second
	_kills = level.patrol_kills
	_repaired = level.patrol_repaired
	_confirm = confirm
	_low = low
	queue_redraw()


func _draw() -> void:
	var font: Font = get_theme_default_font()
	var middle: float = size.x * 0.5
	var tint: Color = MINT if _second >= 540 else GOLD
	var origin: Vector2 = Vector2(size.x - 380, 32)
	draw_rect(Rect2(middle - 144, 0, 288, 63), INK)
	draw_string(font, Vector2(middle - 144, 45), "试泵   %02d:%02d   /   10:00" % [_second / 60, _second % 60], HORIZONTAL_ALIGNMENT_CENTER, 288, 26, PAPER)
	draw_rect(Rect2(middle - 144, 60, 288, 4), Color("4d4d46"))
	draw_rect(Rect2(middle - 144, 60, 288.0 * _second / 600.0, 4), tint)
	for i in 9:
		draw_rect(Rect2(middle - 116 + i * 28.8, 60, 2, 4), INK)
	draw_set_transform(origin)
	var border: PackedVector2Array = PackedVector2Array([Vector2(0, 22), Vector2(22, 0), Vector2(348, 0), Vector2(348, 105), Vector2(0, 105), Vector2(0, 22)])
	draw_colored_polygon(border, INK)
	draw_polyline(border, Color("a97c4f"), 2, true)
	var ready: bool = _kills >= level.PATROL_TARGET and not _repaired
	var accent: Color = (Color("ff926f") if _low else MINT) if ready else GOLD
	draw_rect(Rect2(343, 0, 5, 105), accent)
	draw_string(font, Vector2(25, 40), "巡逻击杀", HORIZONTAL_ALIGNMENT_LEFT, -1, 24, GOLD)
	draw_string(font, Vector2(152, 40), str(_kills), HORIZONTAL_ALIGNMENT_RIGHT, 170, 29, PAPER)
	var caption: String = "击杀 %d 只可抢修一次" % level.PATROL_TARGET
	if ready:
		caption = "空格   抢修  +%d   /   仅一次" % level.FIELD_REPAIR
	elif _repaired:
		caption = "车体耐久  +%d" % level.repair_amount if _confirm else "抢修已使用"
	draw_string(font, Vector2(25, 82), caption, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, MINT if _confirm else accent)
