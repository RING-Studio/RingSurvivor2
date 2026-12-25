extends Control
## 与行驶物理共用速度、地形与漂移判定。只在显示内容变化时重绘。

const Motion = preload("res://scenes/component/velocity_component.gd")
const SURFACES: Dictionary = {
	"default": ["沙地", Color("ffcc81")],
	"hard_ground": ["硬地", Color("95ded8")],
	"river": ["涉水", Color("83e2ef")],
	"grass": ["茂密草地", Color("a2e882")],
	"toxic": ["毒区", Color("ff9676")],
	"soft_sand": ["松软沙丘", Color("ffac56")],
	"contaminated": ["污染淤泥", Color("c2ed79")],
}
const INK: Color = Color("201c23")
const PAPER: Color = Color("fff0d6")
const SEGMENTS: int = 19

var _player: Node
var _motion: Motion
var _speed: int = -1
var _gear: String
var _terrain: String
var _status: String
var _bars: int
var _drifting: bool
var _ram_bonus: bool


func _ready() -> void:
	_player = get_tree().get_first_node_in_group("player")
	if _player:
		_motion = _player.get_node_or_null("VelocityComponent") as Motion
	visible = _motion != null and _motion.use_vehicle_physics
	set_process(visible)


func _process(_delta: float) -> void:
	if not is_instance_valid(_motion):
		hide()
		set_process(false)
		return
	var speed: int = roundi(absf(_motion.current_speed) * 3.6 / GlobalFomulaManager.METERS_TO_PIXELS)
	var gear: String = "N" if speed == 0 else ("R" if _motion.current_speed < 0 else "D")
	var bars: int = roundi(_motion.get_speed_ratio() * SEGMENTS)
	var terrain: String = _player.current_terrain
	var status: String = "标准抓地"
	if terrain == "grass":
		status = "虫群加速"
	elif terrain == "toxic":
		status = "每秒损伤 6"
	elif terrain == "contaminated":
		status = "持续损伤"
	elif terrain != "default":
		status = "极速 %+.1f%%" % ((_motion.terrain_speed_multiplier - 1.0) * 100.0)
		status = status.replace(".0%", "%")
	var ram_bonus: bool = _player.breach_equip_level > 0
	if (speed == _speed and gear == _gear and bars == _bars and terrain == _terrain
			and status == _status and _motion.is_drifting == _drifting and ram_bonus == _ram_bonus):
		return
	_speed = speed
	_gear = gear
	_bars = bars
	_terrain = terrain
	_status = status
	_drifting = _motion.is_drifting
	_ram_bonus = ram_bonus
	queue_redraw()


func _draw() -> void:
	if _speed < 0:
		return
	var font: Font = get_theme_default_font()
	var surface: Array = SURFACES.get(_terrain, SURFACES.default)
	var accent: Color = surface[1]
	var frame: PackedVector2Array = PackedVector2Array([
		Vector2(0, 0), Vector2(326, 0), Vector2(348, 22), Vector2(348, 102),
		Vector2(0, 102), Vector2(0, 0)])
	draw_colored_polygon(frame, Color("211d24ef"))
	draw_polyline(frame, Color("a97c4f"), 2, true)
	draw_rect(Rect2(0, 0, 5, 102), accent)
	draw_rect(Rect2(20, 20, 36, 38), accent)
	draw_string(font, Vector2(20, 49), _gear, HORIZONTAL_ALIGNMENT_CENTER, 36, 27, INK)
	draw_string(font, Vector2(62, 57), str(_speed), HORIZONTAL_ALIGNMENT_RIGHT, 78, 48, PAPER)
	draw_string(font, Vector2(149, 54), "km/h", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, PAPER)
	draw_line(Vector2(209, 16), Vector2(209, 64), Color("746151"), 2)
	var label: String = "两栖涉水" if _terrain == "river" and _player._chassis.get("amphibious", false) else surface[0]
	draw_string(font, Vector2(226, 34), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 21, accent)
	draw_string(font, Vector2(226, 61), _status, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, PAPER)
	for i: int in SEGMENTS:
		draw_rect(Rect2(21 + i * 16.2, 78, 13, 8), accent if i < _bars else Color("51474a"))
	if _drifting:
		draw_rect(Rect2(0, -41, 144, 36), Color("ffae4d"))
		draw_string(font, Vector2(0, -15), "漂移  ×1.5" if _ram_bonus else "漂移中", HORIZONTAL_ALIGNMENT_CENTER, 144, 21, INK)
