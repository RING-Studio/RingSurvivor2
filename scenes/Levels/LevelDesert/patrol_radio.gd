extends Control
## 文字电台。跟随目标时钟，选卡和暂停不会吞掉台词。
const TRANSMISSIONS = [
	[0.7, "军需官", "开泵了。十分钟，我抄表，你顾着开车。"],
	[12.0, "机械师", "按 M 看地图。房后有虫？三发榴弹拆墙。"],
	[56.0, "机械师", "草里虫子跑得快。黄绿毒池会腐蚀车体。"],
	[120.0, "机械师", "把虫子领进松沙，自己上公路。"],
	[132.0, "机械师", "针脊虫！红线一停，横着跑或躲到石头后。"],
	[210.0, "机械师", "紫尾飞掠虫会斜冲，导弹能追上它。"],
	[300.0, "军需官", "半程了。镇口的水表一格没走。"],
	[450.0, "机械师", "怪了。记录仪怎么在打第二张单子？"],
	[531.0, "机械师", "虫潮要来了！看青色箭头，找空当冲出去。"],
	[540.0, "机械师", "再撑一分钟。让它把这张纸吐完。"],
]
const DURATION: float = 6.5
var clock: ObjectiveManager
var _next: int = 0
var _last: Array = []


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	offset_top = -116
	offset_bottom = -38
	offset_left = -364
	offset_right = 364
	hide()


func _process(_delta: float) -> void:
	var elapsed: float = clock.get_time_elapsed()
	while _next < TRANSMISSIONS.size() and elapsed >= TRANSMISSIONS[_next][0]:
		if TRANSMISSIONS[_next][0] in [12.0,56.0,132.0,210.0] and not GameManager.get_meta("workshop_demo",false):
			_next += 1
			continue
		_last = TRANSMISSIONS[_next]
		_next += 1
	if _last.is_empty():
		return
	var age: float = elapsed - _last[0]
	if age >= DURATION or clock.is_finished():
		hide()
		_last = []
		if _next == TRANSMISSIONS.size():
			set_process(false)
		return
	show()
	modulate.a = minf(clampf(age / 0.25, 0.0, 1.0), clampf((DURATION - age) / 0.5, 0.0, 1.0))
	queue_redraw()


func _draw() -> void:
	if _last.is_empty():
		return
	var font: Font = get_theme_default_font()
	var accent: Color = Color("ffca75") if _last[1] == "军需官" else Color("87d8cf")
	draw_rect(Rect2(Vector2.ZERO, size), Color("211d24ef"))
	draw_rect(Rect2(0, 0, 5, size.y), accent)
	var progress: float = (clock.get_time_elapsed() - _last[0]) / DURATION
	draw_rect(Rect2(0, size.y - 3, size.x * (1.0 - progress), 3), accent)
	for i in 4:
		draw_rect(Rect2(23 + i * 6, 50 - i * 5, 4, 6 + i * 5), accent)
	draw_string(font, Vector2(60, 48), _last[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 22, accent)
	draw_line(Vector2(148, 21), Vector2(148, 56), Color("776450"), 2)
	draw_string(font, Vector2(174, 48), _last[2], HORIZONTAL_ALIGNMENT_LEFT, -1, 25, Color("fff4da"))
