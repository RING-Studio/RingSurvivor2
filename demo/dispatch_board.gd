extends Control
## 营地热点和出击任务牌都使用原生按钮捕获鼠标、键盘输入。插画上的标记另外绘制。
signal activate(id: String)

const FACE = preload("res://Assets/Fonts/ChillRoundM.ttf")
const YARD = preload("res://demo/art/service_yard.png")
const ROUTES = preload("res://demo/art/dispatch_routes.png")
const Mount = preload("res://demo/mount.gd")
const Ammo = preload("res://demo/ammunition.gd")
const Research = preload("res://demo/research.gd")
const SKY := Color("8fe1d7")
const GOLD := Color("ffc371")
const PAPER := Color("fff0d4")
const INK := Color("0c1c25")
const SLATE := Color("19323e")
const WEAK := Color("b3c8c7")
const OUTLINE := Color("45646d")
const BOUNDS := Rect2(0,0,1920,1080)
const IDS := ["drive","fire","patrol"]
const NAMES := ["桥头试车","靶场来客","十分钟的水"]
const TAGS := ["驾驶引导","战斗引导","剧情巡逻"]
const NOTES := [
	"沿旗门驶上公路桥，在指定位置刹停。",
	"换弹、闪避，叠加穿深击破铁背巨甲。",
	"守住试泵现场，撑过最后三轮虫潮。"
]
const PLACES := {
	"missions": [Vector2(434,464), "出击"],
	"research": [Vector2(1004,250), "科技树"],
	"prepare": [Vector2(1512,369), "车辆改装"]
}
var fields := {}
var selected := ""
var order: Array = []
var mission_page: bool
var done: Array[bool] = []
var ready_for_tech := false
var inventory: Dictionary
var header := ""
var details := ""
var elapsed := 0.0
var last_draw := 0.0
var tech_count := 0


func open(cfg: ConfigFile, kit, missions: bool, focus_id := "") -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mission_page = missions
	inventory = Research.wallet(cfg)
	for id in IDS:
		done.append(cfg.get_value("patrol","clear",false) if id == "patrol" else cfg.get_value("training", id, false))
	for id in Research.TECH:
		if Research.available(cfg,id):
			ready_for_tech = true
	for level in Research.levels(cfg).values():
		tech_count += level
	var model: String = JsonManager.get_category_by_id("车辆类型",kit.HULLS[kit.hull]).Name
	var weapon: String = JsonManager.get_category_by_id("主武器类型",kit.GUNS[kit.gun]).Name
	header = "%s  /  %s  ·  %s" % [model,weapon,Ammo.CODES[kit.shell]]
	var stats: Dictionary = kit.stats()
	details = "耐久 %d     装甲 %d mm     配件 %d / 4" % [stats.hp,stats.armor_mm,4-kit.slots.count("")]
	if kit.amphibious:
		details += "     两栖化"
	if mission_page:
		for i in 3:
			_button(IDS[i], Rect2(76 + i*598,161,572,707), NAMES[i])
		_button("prepare",Rect2(1286,937,242,79),"车辆改装")
		_button("camp",Rect2(1550,937,300,79),"返回营地")
		if focus_id.is_empty():
			focus_id = IDS[done.find(false)] if done.has(false) else "patrol"
	else:
		for id in PLACES:
			var p: Vector2 = PLACES[id][0]
			_button(id,Rect2(p-Vector2(128,74),Vector2(256,214)),PLACES[id][1])
		_button("settings",Rect2(1330,941,211,77),"设置")
		_button("title",Rect2(1560,941,291,77),"返回标题")
	var rig := Node2D.new()
	rig.position = Vector2(185,977)
	rig.scale = Vector2.ONE * (1.58 if kit.gun == 1 else 2.18)
	add_child(rig)
	var body := Sprite2D.new()
	rig.add_child(body)
	var mount := Mount.new()
	rig.add_child(mount)
	mount.assemble(body,kit.hull,kit.gun,false)
	fields.get(focus_id,fields[order.front()]).grab_focus()
	queue_redraw()


func _button(id: String, rect: Rect2, label: String) -> void:
	var b := Button.new()
	b.name = id
	b.accessibility_name = label
	b.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	b.position = rect.position
	b.size = rect.size
	for state in ["normal","hover","focus","pressed","disabled","hover_pressed"]:
		b.add_theme_stylebox_override(state,StyleBoxEmpty.new())
	add_child(b)
	fields[id] = b
	order.append(id)
	b.mouse_entered.connect(b.grab_focus)
	b.focus_entered.connect(_select.bind(id))
	b.pressed.connect(func(): activate.emit(id))


func _select(id: String) -> void:
	selected = id
	queue_redraw()


func move_selection(step: int) -> void:
	var index := posmod(order.find(selected)+step,order.size())
	fields[order[index]].grab_focus()


func _process(delta: float) -> void:
	# 营地飘尘使用固定相位，不消耗战斗随机数。
	elapsed += delta
	if not mission_page and elapsed-last_draw > 1.0/30.0:
		last_draw = elapsed
		queue_redraw()


func _txt(s: String, x: float, y: float, pts: int, tint: Color, w := -1.0, align := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	draw_string(FACE,Vector2(x,y),s,align,w,pts,tint)


func _plate(x: float,y: float,w: float,h: float,c: Color,cut := 12.0) -> void:
	draw_colored_polygon(PackedVector2Array([Vector2(x+cut,y),Vector2(x+w,y),Vector2(x+w,y+h-cut),Vector2(x+w-cut,y+h),Vector2(x,y+h),Vector2(x,y+cut)]),c)


func _hex(p: Vector2, radius: float, fill: Color) -> void:
	var points := PackedVector2Array()
	for i in 6:
		points.append(p+Vector2.from_angle(PI*i/3.0)*radius)
	draw_colored_polygon(points,fill)
	points.append(points[0])
	draw_polyline(points,fill,1.0,true)


func _shape(p: Vector2, coords: Array, color: Color) -> void:
	var points := PackedVector2Array()
	for i in range(0,coords.size(),2):
		points.append(p+Vector2(coords[i],coords[i+1]))
	draw_colored_polygon(points,color)
	points.append(points[0])
	draw_polyline(points,color,1.0,true)


func _icon(id: String, p: Vector2, c: Color, base: Color) -> void:
	match id:
		"missions":
			# 车队沿旧公路出发，旗标和双箭头。
			draw_line(p+Vector2(-24,26),p+Vector2(-24,-26),c,5,true)
			_shape(p,[-23,-26,22,-26,11,-13,22,0,-23,0],c)
			for dx in [0,16]:
				draw_polyline(PackedVector2Array([p+Vector2(-8+dx,8),p+Vector2(1+dx,17),p+Vector2(-8+dx,26)]),c,5,true)
		"research":
			# 烧瓶中三组气泡与液面。
			_shape(p,[-10,-24,10,-24,10,-6,26,21,23,25,-23,25,-26,21,-10,-6],c)
			_shape(p,[-5,-19,5,-19,5,-5,18,17,-18,17,-5,-5],base)
			draw_line(p+Vector2(-15,-24),p+Vector2(15,-24),c,5,true)
			_shape(p,[-13,8,0,10,12,5,20,20,-20,20],c)
			draw_circle(p+Vector2(-3,3),3,c)
			draw_circle(p+Vector2(2,-5),2,c)
		"prepare":
			# 开口扳手和螺母。
			draw_line(p+Vector2(-19,20),p+Vector2(12,-11),c,14,true)
			draw_circle(p+Vector2(-19,20),8,c)
			draw_circle(p+Vector2(-19,20),3,base)
			draw_circle(p+Vector2(12,-11),15,c)
			_shape(p,[17,-28,7,-17,9,-9,17,-7,30,-20,30,-30],base)
			_hex(p+Vector2(-15,-15),11,c)
			_hex(p+Vector2(-15,-15),5,base)


func _hotspot(id: String) -> void:
	var p: Vector2 = PLACES[id][0]
	var active := selected == id
	var c := GOLD if active else PAPER
	var fill := GOLD if active else INK
	var fg := INK if active else PAPER
	var pulse := (sin(elapsed*3.2)+1.0)*0.5
	var foot := p+Vector2(0,163)
	draw_line(p+Vector2(0,33),foot,INK,6,true)
	draw_line(p+Vector2(0,33),foot,c,3,true)
	draw_circle(foot,10,INK)
	draw_circle(foot,6,c)
	if active:
		draw_arc(foot,13+pulse*8,0,TAU,24,Color(c,0.85-pulse*0.52),2.5,true)
		_hex(p,83+4*pulse,Color(INK,0.48))
	_hex(p,74,INK)
	_hex(p,70,c)
	_hex(p,66,INK)
	_hex(p,59,fill)
	_icon(id,p,fg,fill)
	var w: int = [174,210,230][order.find(id)]
	_plate(p.x-w/2.0-3,p.y+69,w+6,64,INK)
	_plate(p.x-w/2.0,p.y+72,w,58,fill)
	_txt(PLACES[id][1],p.x-w/2.0,p.y+113,32,fg,w,HORIZONTAL_ALIGNMENT_CENTER)
	if id == "research" and ready_for_tech:
		draw_circle(p+Vector2(51,-50),18,INK)
		draw_circle(p+Vector2(51,-50),15,SKY)
		_txt("↑",p.x+34,p.y-42,24,INK,34,HORIZONTAL_ALIGNMENT_CENTER)


func _camp() -> void:
	draw_texture_rect(YARD,BOUNDS,false)
	for i in 27:
		var age := fmod(elapsed*0.062+float(i)*0.381966,1.0)
		var x := fmod(float(i*893)+age*322.0,1920.0)
		var y := 705.0-float((i*317)%465)-age*162.0
		draw_circle(Vector2(x,y),1.6+float(i%3)*0.5,Color(1,0.91,0.65,0.62*sin(age*PI)),true,-1,true)
	_plate(-20,-20,629,165,Color("091b25ef"),27)
	draw_rect(Rect2(0,142,542,3),GOLD)
	_txt("前线营地",63,90,58,PAPER)
	_txt("水源镇   /   驻地",340,87,25,SKY)
	_plate(1000,-20,950,126,Color("091b25ed"),24)
	_txt("营地库存",1050,61,24,SKY)
	var x := 1217.0
	for id: String in ["pollution_energy","scarab_chitin","scrap_metal"]:
		draw_line(Vector2(x-20,30),Vector2(x-20,70),OUTLINE,2)
		_txt({"pollution_energy":"污染能量","scarab_chitin":"甲壳","scrap_metal":"废金属"}[id],x,61,23,PAPER)
		_txt(str(inventory[id]),x+99,63,28,GOLD,101,HORIZONTAL_ALIGNMENT_RIGHT)
		x += 233
	for id in PLACES:
		_hotspot(id)
	var focused := {
		"missions":["选择关卡    /    已完成 %d 关" % done.count(true),"先练驾驶和战斗，或直接参加试泵巡逻。"],
		"research":["科技树    /    已研究 %d 级" % tech_count,"改进全车队。基础科技每项 20 能量起。"],
		"prepare":["车辆改装    /    出击图纸","更换底盘、主炮与弹药，装上四件随车配件。"],
		"settings":["音量与显示","调整音量或切换全屏。"],
		"title":["返回标题","图纸、训练进度和研究成果会保留。"]
	}
	var guide: Array = focused.get(selected,focused.missions)
	_footer(guide[0],guide[1])
	_action("settings","设置")
	_action("title","返回标题    Esc")


func _action(id: String, label: String) -> void:
	var b: Button = fields[id]
	var pos := b.position
	var active := selected == id
	_plate(pos.x,pos.y,b.size.x,b.size.y,GOLD if active else Color("25434e"))
	_txt(label,pos.x,pos.y+49,26,INK if active else PAPER,b.size.x,HORIZONTAL_ALIGNMENT_CENTER)


func _footer(heading: String, hint: String) -> void:
	draw_rect(Rect2(0,886,1920,194),Color("0b1c25f9"))
	draw_rect(Rect2(0,886,1920,3),OUTLINE)
	draw_rect(Rect2(56,886,162,4),GOLD)
	_txt(header,312,965,29,PAPER)
	_txt(details,312,1016,22,SKY)
	draw_line(Vector2(732,931),Vector2(732,1030),OUTLINE,2)
	_txt(heading,774,964,27,GOLD)
	_txt(hint,774,1014,21,WEAK)


static func artwork(index: int) -> Rect2:
	var side := floorf(ROUTES.get_width()/3.0)
	return Rect2(index*side+3,52,side-6,(side-6)*429.0/566)


func _routes() -> void:
	draw_rect(BOUNDS,INK)
	for x in range(0,1920,48):
		draw_line(Vector2(x,0),Vector2(x,890),Color("19323e80"),1)
	for y in range(0,890,48):
		draw_line(Vector2(0,y),Vector2(1920,y),Color("19323e80"),1)
	draw_rect(Rect2(0,0,1920,133),Color("142d38"))
	draw_rect(Rect2(0,132,1920,2),OUTLINE)
	_txt("选择关卡",74,90,54,PAPER)
	_txt("水源镇    /    出击任务",367,86,26,SKY)
	_txt("已完成   %d  /  3" % done.count(true),1480,86,27,GOLD,361,HORIZONTAL_ALIGNMENT_RIGHT)
	for i in 3:
		var id: String = IDS[i]
		var active := selected == id
		var outline := GOLD if active else OUTLINE
		var x: float = fields[id].position.x
		var y := 161.0 if active else 174.0
		draw_rect(Rect2(x,y,572,694),SLATE if active else Color("112731"))
		draw_texture_rect_region(ROUTES,Rect2(x+3,y+3,566,429),artwork(i))
		if not active:
			draw_rect(Rect2(x+3,y+3,566,429),Color("0b172830"))
		draw_rect(Rect2(x+3,y+3,212,54),GOLD if active else INK)
		_txt("0%d    %s" % [i+1,TAGS[i]],x+22,y+40,26,INK if active else PAPER)
		if done[i]:
			_plate(x+428,y+15,127,49,SKY)
			_txt("已完成",x+428,y+49,23,INK,127,HORIZONTAL_ALIGNMENT_CENTER)
		_txt(NAMES[i],x+30,y+506,45,PAPER)
		_txt("10 分钟" if i==2 else "约 1 分钟",x+392,y+500,23,SKY,147,HORIZONTAL_ALIGNMENT_RIGHT)
		_txt(NOTES[i],x+31,y+560,25,WEAK)
		draw_line(Vector2(x+31,y+594),Vector2(x+541,y+594),OUTLINE,2)
		var reward := "首通   +%d 污染能量" % Research.LESSON_REWARD if not done[i] else "可重复练习"
		if i==2:
			reward = "通关   +200 污染能量"
		_txt(reward,x+31,y+654,23,SKY)
		var fg := INK if active else PAPER
		_plate(x+353,y+613,187,60,GOLD if active else Color("2b4854"))
		_txt("进入关卡",x+358,y+654,25,fg,147,HORIZONTAL_ALIGNMENT_CENTER)
		draw_colored_polygon(PackedVector2Array([Vector2(x+506,y+634),Vector2(x+518,y+644),Vector2(x+506,y+654)]),fg)
		draw_rect(Rect2(x,y,572,694),outline,false,5 if active else 2)
	_footer("沿用当前出击图纸","点击关卡，或用方向键选择、回车出击。")
	_action("prepare","车辆改装")
	_action("camp","返回营地    Esc")


func _draw() -> void:
	if fields.is_empty():
		return
	if mission_page:
		_routes()
	else:
		_camp()
