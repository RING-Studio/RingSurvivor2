extends Control
## 目标箭头使用相机本帧的实际变换。绕远或错过旗门时也会一直指回目标。
const INK := Color("13212afa")
const GOLD := Color("ffca7d")
const TEAL := Color("8fe2d6")
const RED := Color("ff9763")
const CREAM := Color("fff1d7")
const DIM := Color("b2c5c8")
const TRACK := Color("49616a")
var lesson: Node
var _phase := -1
var _since := 0.0
var _clock := 0.0
var _sound: AudioStreamPlayer


func _ready() -> void:
	name = "TrainingGuide"
	mouse_filter = MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_sound = AudioStreamPlayer.new()
	_sound.stream = preload("res://Assets/audio/click2.ogg")
	_sound.volume_db = -14
	add_child(_sound)


func _process(delta: float) -> void:
	_clock += delta
	_since += delta
	if _phase != lesson.phase:
		if _phase >= 0 and AudioServer.get_driver_name() != "Dummy":
			_sound.play()
		_phase = lesson.phase
		_since = 0.0
	queue_redraw()


func _text(s: String, x: float, y: float, pts: int, color: Color, width := -1.0, align := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	draw_string(get_theme_default_font(),Vector2(x,y),s,align,width,pts,color)


func _draw() -> void:
	if _phase < 0 or not is_instance_valid(lesson) or not is_instance_valid(lesson.car):
		return
	var hint: Array = lesson.briefing()
	var steps: int = lesson.step_count()
	var complete := _phase >= steps
	var accent := TEAL if complete else GOLD
	var right: String = hint[3]
	var title := "桥头试车" if lesson.driving else "靶场来客"
	var progress := mini(_phase + 1,steps)
	# 画面上端为进度和目标，视野中部留给操作。
	draw_rect(Rect2(621,31,678,99),INK)
	draw_rect(Rect2(621,31,5,99),accent)
	_text("%s    /    %02d" % [title,progress],651,77,25,accent)
	draw_line(Vector2(860,49),Vector2(860,85),TRACK,2)
	_text(hint[0],889,78,30,CREAM)
	var pitch := 625.0 / steps
	for i in steps:
		var x := 651+i*pitch
		draw_rect(Rect2(x,101,pitch-10,7),TEAL if i < _phase else TRACK)
		if i == _phase:
			draw_rect(Rect2(x,101,(pitch-10)*minf(_since*3,1.0),7),GOLD)
	if is_instance_valid(lesson.ironback):
		_armor_panel()
	draw_rect(Rect2(1578,31,310,99),INK)
	draw_rect(Rect2(1883,31,5,99),TEAL)
	_text("训练记录   /   %02d:%02d" % [int(_clock)/60,int(_clock)%60],1603,66,21,DIM)
	_text(right,1602,109,29,TEAL)
	var speaker := "机械师" if lesson.driving or _phase == 1 else "军需官"
	draw_rect(Rect2(463,915,994,133),INK)
	draw_rect(Rect2(463,915,5,133),TEAL)
	for i in 6:
		var height := 9 + absf(sin(i*3.9+_since*5))*minf(18.0,maxf(0.0,36.0-_since*6.0))
		draw_rect(Rect2(495+i*7,982-height*0.5,4,height),TEAL)
	_text(speaker,550,990,26,TEAL)
	draw_line(Vector2(661,942),Vector2(661,1021),TRACK,2)
	_text(hint[1],690,972,30,CREAM)
	_text(hint[2],690,1018,24,GOLD)
	if lesson.waypoint != Vector2.INF and not complete:
		_marker()


func _armor_panel() -> void:
	var boss: Node = lesson.ironback
	var hp: Node = boss.health_component
	var thickness := int(boss.armor_thickness)
	var depth: int = lesson.gun_depth()
	var color := TEAL if depth > thickness else RED
	draw_rect(Rect2(621,138,678,76),INK)
	draw_rect(Rect2(621,138,5,76),color)
	_text("巨甲   %d / %d" % [ceili(hp.current_health),hp.max_health],651,178,23,CREAM)
	_text("穿深  %d mm" % depth,866,178,23,color)
	_text(">" if depth > thickness else ("=" if depth == thickness else "<"),1049,178,27,color)
	_text("甲厚  %d mm" % thickness,1108,178,23,DIM)
	draw_rect(Rect2(651,192,615,6),TRACK)
	draw_rect(Rect2(651,192,615*hp.get_health_percent(),6),RED)


func _marker() -> void:
	var screen: Transform2D = lesson.car.get_canvas_transform()
	var real: Vector2 = screen * lesson.waypoint
	var origin: Vector2 = screen * lesson.car.global_position
	var axis := origin.direction_to(real)
	var far := not Rect2(103,248,1714,571).has_point(real)
	var color := TEAL if lesson.driving or _phase == 3 else RED
	var pulse := sin(_clock*4.5)
	var large := is_instance_valid(lesson.ironback)
	var at := real
	var radar: Control = lesson.get_node_or_null("CanvasLayer/Minimap")
	var chart := radar.get_rect() if radar else Rect2()
	# 地图展开时，目标可能在图层下方。让方向箭头沿同一方位停在图边。
	var under_map := radar != null and chart.grow(38).has_point(real)
	if under_map:
		far = true
	if far:
		# 沿真实目标向量裁到提示框内，斜向目标不会贴着屏幕角落滑动。
		var half := Vector2(804,273)
		at = origin + axis / maxf(absf(axis.x)/half.x, absf(axis.y)/half.y)
		at = at.clamp(Vector2(112,249),Vector2(1808,819))
		if radar and axis.x > 0 and (under_map or chart.grow(38).has_point(at)):
			at = origin + axis * ((chart.position.x - 42 - origin.x) / axis.x)
		var tip := at + axis*(22+3*pulse)
		var side := axis.orthogonal()*14.0
		var pts := PackedVector2Array([at-side,tip,at+side])
		draw_polyline(pts,INK,13.0,true)
		draw_polyline(pts,color,7.0,true)
	else:
		if lesson.driving:
			var radius: float = lesson.gate_radius()*screen.x.length()
			draw_arc(at,radius,0,TAU,80,Color("13242d66"),6,true)
			draw_arc(at,radius,0,TAU,80,Color("8cebd499"),3,true)
			if lesson.park_progress > 0:
				draw_arc(at,radius,-PI/2,-PI/2+TAU*lesson.park_progress,80,TEAL,8,true)
		else:
			var ring := (96.0 if large else 35.0)+pulse*2.0
			for i in 4:
				var start := PI/2*i+0.3
				draw_arc(at,ring,start,start+0.93,10,INK,6,true)
				draw_arc(at,ring,start,start+0.93,10,color,3,true)
	var dist := maxf(0.0,lesson.waypoint.distance_to(lesson.car.global_position)/GlobalFomulaManager.METERS_TO_PIXELS)
	var label: String = lesson.marker + "   " + ("%.1f m" % dist)
	var offset := 134 if large else 91
	var pos := at + Vector2(0,(-65 if far else -offset)+pulse*3)
	if pos.distance_to(origin) < 110 or (large and pos.y < 247 and not far):
		pos = at + Vector2(0,offset+18)
	pos = pos.clamp(Vector2(110,247 if large else 221),Vector2(1810,871))
	if radar and chart.intersects(Rect2(pos-Vector2(111,30),Vector2(222,60))):
		pos.x = chart.position.x - 111
	draw_rect(Rect2(pos-Vector2(101,24),Vector2(202,48)),INK)
	draw_rect(Rect2(pos-Vector2(101,24),Vector2(4,48)),color)
	_text(label,pos.x-101,pos.y+8,23,color,202,HORIZONTAL_ALIGNMENT_CENTER)
