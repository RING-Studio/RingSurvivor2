extends Control
## 试泵任务专用。和车辆仪表同属战斗画布，结算时随画布一起隐藏。

const GOLD: Color = Color("ffcc81")
const MINT: Color = Color("95ded8")
const PAPER: Color = Color("fff0d6")
const INK: Color = Color("19212cf2")
const TRACK: Color = Color("48515a")
const SEGMENTS: int = 19

var player: Node
var experience: Node
var _hp: HealthComponent


func _ready() -> void:
	name = "PatrolStatus"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	position = Vector2(32, 32)
	size = Vector2(348, 158)
	get_node("../MarginContainer/InfoBar").hide()
	_hp = player.get_node("HealthComponent")
	# 同帧多次变化只绘制一次。直接读取耐久组件，避免全局整数信号截断小数。
	GameEvents.health_changed.connect(queue_redraw.unbind(2))
	GameEvents.experience_updated.connect(queue_redraw.unbind(2))
	GameEvents.level_up.connect(queue_redraw.unbind(1))
	player.ram_impact.connect(queue_redraw.unbind(4))


func _draw() -> void:
	if not is_instance_valid(_hp) or GameManager.mission_resolved:
		return
	var font: Font = get_theme_default_font()
	var frame: PackedVector2Array = PackedVector2Array([
		Vector2.ZERO, Vector2(326, 0), Vector2(348, 22), Vector2(348, 158), Vector2(0, 158)])
	draw_colored_polygon(frame, INK)
	draw_polyline(frame, Color("a97c4f"), 2, true)
	draw_rect(Rect2(0, 0, 5, 158), GOLD)

	var health: float = clampf(_hp.get_health_percent(), 0.0, 1.0)
	var tint: Color = Color("ff865d") if health <= 0.30 else GOLD
	var current: float = maxf(0.1, _hp.current_health) if _hp.current_health > 0.0 else 0.0
	var hp_text: String = ("%.1f" % current).trim_suffix(".0") + " / %d" % roundi(_hp.max_health)
	draw_string(font, Vector2(21, 35), "车体耐久", HORIZONTAL_ALIGNMENT_LEFT, -1, 23, tint)
	draw_string(font, Vector2(142, 36), hp_text, HORIZONTAL_ALIGNMENT_RIGHT, 184, 27, PAPER)
	for i: int in SEGMENTS:
		var segment: Rect2 = Rect2(21 + i * 16.2, 49, 13, 11)
		draw_rect(segment, TRACK)
		segment.size.x *= clampf(health * SEGMENTS - i, 0.0, 1.0)
		if segment.size.x > 0.0:
			draw_rect(segment, tint)

	var xp: float = experience.current_experience
	var target: float = maxf(1.0, experience.target_experience)
	var level: String = "转换器  %d 级" % experience.current_level
	draw_string(font, Vector2(21, 90), level, HORIZONTAL_ALIGNMENT_LEFT, -1, 21, MINT)
	draw_string(font, Vector2(170, 90), "经验  %d / %d" % [xp, target], HORIZONTAL_ALIGNMENT_RIGHT, 156, 21, PAPER)
	draw_rect(Rect2(21, 101, 305, 6), TRACK)
	draw_rect(Rect2(21, 101, 305 * clampf(xp / target, 0.0, 1.0), 6), MINT)

	for x: float in [22.0, 33.0]:
		draw_polyline(PackedVector2Array([Vector2(x, 126), Vector2(x + 8, 134), Vector2(x, 142)]), GOLD, 3, true)
	draw_string(font, Vector2(55, 142), "撞击击杀", HORIZONTAL_ALIGNMENT_LEFT, -1, 21, PAPER)
	draw_string(font, Vector2(184, 143), str(player.ram_kills), HORIZONTAL_ALIGNMENT_RIGHT, 142, 25, GOLD)
