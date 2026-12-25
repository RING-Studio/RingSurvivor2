extends Control
## 每条路线先研究中间的基础技术，左右两个分支都可保留。
const Research = preload("res://demo/research.gd")
const TYPE = preload("res://Assets/Fonts/ChillRoundM.ttf")
const GOLD := Color("ffc371")
const PAPER := Color("fff0cb")
const TEAL := Color("87dfcd")
const INK := Color("0a1a23")
const SUB := Color("b4caca")
const LINE := Color("41606a")
const DIM := Color("789498")
const ALERT := Color("ffa584")
const SPACING := 612
const STOCK := {"pollution_energy": "污染能量", "scarab_chitin": "甲虫甲壳", "scrap_metal": "废金属"}
signal back
signal changed

var config: ConfigFile
var fields := {}
var selected := "traverse"
var _audio := AudioStreamPlayer.new()
var _notice := ""


func open(cfg: ConfigFile) -> void:
	config = cfg
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(_audio)
	_audio.stream = preload("res://Assets/audio/click2.ogg")
	_audio.volume_db = -12
	for i in Research.BRANCHES.size():
		var branch: Array = Research.BRANCHES[i]
		var x := 55 + i * SPACING
		var parent := _button(branch[1], Rect2(x, 224, 584, 164))
		var left := _button(branch[2], Rect2(x, 460, 282, 254))
		var right := _button(branch[3], Rect2(x + 302, 460, 282, 254))
		left.focus_neighbor_top = left.get_path_to(parent)
		right.focus_neighbor_top = right.get_path_to(parent)
		parent.focus_neighbor_bottom = parent.get_path_to(left)
		for node in [parent, left, right]:
			node.focus_entered.connect(_select.bind(node.name))
			node.pressed.connect(_select.bind(node.name))
			node.gui_input.connect(_card_input)
	var leave := _button("leave", Rect2(55, 970, 275, 77))
	leave.pressed.connect(func(): back.emit())
	var buy := _button("buy", Rect2(1450, 963, 413, 90))
	buy.pressed.connect(_purchase)
	for id in Research.TECH:
		if Research.available(config, id):
			selected = id
			break
	fields[selected].grab_focus()
	_sync()


func _button(id: String, rect: Rect2) -> Button:
	var b := Button.new()
	b.name = id
	add_child(b)
	fields[id] = b
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	for style in ["normal", "disabled", "hover", "pressed", "hover_pressed", "focus"]:
		var box := StyleBoxFlat.new()
		box.set_content_margin_all(0)
		box.bg_color = Color.TRANSPARENT
		if style in ["hover", "pressed", "hover_pressed"]:
			box.bg_color = Color(0.75, 0.95, 1.0, 0.07)
			box.border_color = TEAL
			box.set_border_width_all(2)
		if style == "focus":
			box.border_color = TEAL
			box.set_border_width_all(2)
			box.set_expand_margin_all(4)
		b.add_theme_stylebox_override(style, box)
	b.position = rect.position
	b.size = rect.size
	return b


func _card_input(event: InputEvent) -> void:
	if event is InputEventKey and event.keycode in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE]:
		accept_event()
		if event.pressed and not event.echo and not fields.buy.disabled:
			fields.buy.grab_focus()


func _select(id: String) -> void:
	if selected != id:
		_notice = ""
	selected = id
	_sync()


func _sync() -> void:
	var can_buy := Research.available(config, selected)
	fields.buy.disabled = not can_buy
	fields.buy.focus_mode = FOCUS_ALL if can_buy else FOCUS_NONE
	fields.buy.mouse_default_cursor_shape = CURSOR_POINTING_HAND if can_buy else CURSOR_FORBIDDEN
	queue_redraw()


func _purchase() -> void:
	if Research.purchase(config, selected):
		_audio.play()
		_notice = "已研究「%s」    下次出击生效" % Research.TECH[selected].name
		changed.emit()
	fields[selected].grab_focus()
	_sync()


func _text(value: String, x: float, baseline: float, pts: int, color := PAPER, width := -1.0, align := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	draw_string(TYPE, Vector2(x, baseline), value, align, width, pts, color)


func _amount(id: String, rank: int) -> String:
	var value: float = Research.TECH[id].step * rank
	if id == "depth":
		return "+%d mm" % roundi(value)
	if id == "health":
		return "+%d" % roundi(value)
	return "+%d%%" % roundi(value * 100.0)


func _cost(id: String, rank: int, stock: Dictionary, missing := false) -> String:
	var cost := Research.price(id, rank)
	var parts := PackedStringArray()
	for key in cost:
		var amount: int = cost[key] - (stock[key] if missing else 0)
		if amount > 0:
			parts.append("%s %d" % [STOCK[key], amount])
	return "    /    ".join(parts)


func _card(id: String, ranks: Dictionary) -> void:
	var area: Rect2 = fields[id].get_rect()
	var x := area.position.x
	var y := area.position.y
	var entry: Dictionary = Research.TECH[id]
	var level: int = ranks.get(id, 0)
	var parent: String = entry.get("parent", "")
	var root := parent == ""
	var locked: bool = not root and level < Research.LIMIT and ranks.get(parent, 0) <= level
	var done := level == Research.LIMIT
	var active := selected == id
	var ready_now := Research.available(config, id)
	var edge := TEAL if done else (GOLD if ready_now else LINE)
	var tint := DIM if locked else PAPER
	var fill := Color("11232d") if locked else Color("1a3440")
	draw_rect(area, Color("244551") if active else fill)
	draw_rect(area, GOLD if active else edge, false, 3 if active else 1)
	var side := 106.0 if root else 74.0
	var icon: Texture2D = AbilityUpgradeData.get_icon(entry.icon)
	if icon:
		draw_texture_rect(icon, Rect2(x+21,y+(29 if root else 19),side,side), false, Color(1,1,1,0.47 if locked else 1.0))
	var label := "已完成" if done else ("待解锁" if locked else ("可研究" if ready_now else "待补给"))
	var status_color := DIM if locked else (edge if ready_now or done else SUB)
	_text(label, x+area.size.x-122, y+46, 23, status_color, 100, HORIZONTAL_ALIGNMENT_RIGHT)
	for n in Research.LIMIT:
		var color := TEAL if n < level else Color("43616a")
		draw_rect(Rect2(x+area.size.x-110+n*46, y+64, 40, 7), color)
	var left := x + (150 if root else 21)
	var line := y + (55 if root else 131)
	_text(entry.name, left, line, 32 if root else 29, tint)
	_text(entry.stat + "  " + _amount(id, mini(level+1, Research.LIMIT)), left, line+40, 25, TEAL if done else tint)
	var footer := "已达到最高等级" if done else ("需 %s %d 级" % [Research.TECH[parent].name, level+1] if locked else "研究至 %d 级    /    %d 能量" % [level+1, Research.price(id,level).pollution_energy])
	if not root:
		draw_line(Vector2(x+21,y+189), Vector2(x+261,y+189), Color("36515a"), 1)
	_text(footer, left, line + (77 if root else 92), 21, DIM if locked else SUB)


func _draw() -> void:
	if not config:
		return
	var stock := Research.wallet(config)
	var ranks := Research.levels(config)
	draw_rect(Rect2(0,0,1920,1080), INK)
	draw_rect(Rect2(0,0,1920,130), Color("102530"))
	draw_rect(Rect2(0,130,1920,3), Color("ad8155"))
	for i in 8:
		draw_line(Vector2(60+i*16,122), Vector2(82+i*16,99), GOLD, 7)
	_text("科技树", 55, 82, 53)
	_text("营地研究所    /    全车共享", 276, 81, 26, TEAL)
	for i in STOCK.size():
		var x := 1010 + 292 * i
		var key: String = STOCK.keys()[i]
		draw_line(Vector2(x,37), Vector2(x,94), LINE, 2)
		_text(STOCK[key], x+24, 76, 25, SUB)
		_text(str(stock[key]), x+117, 81, 35, GOLD, 137, HORIZONTAL_ALIGNMENT_RIGHT)
	for i in Research.BRANCHES.size():
		var branch: Array = Research.BRANCHES[i]
		var x := 55 + i * SPACING
		_text("0%d    %s" % [i+1, branch[0]], x, 195, 29, TEAL)
		draw_line(Vector2(x+198,185), Vector2(x+584,185), LINE, 1)
		var color := TEAL if ranks.has(branch[1]) else LINE
		draw_line(Vector2(x+292,388), Vector2(x+292,424), color, 3)
		for offset in [141,443]:
			draw_polyline(PackedVector2Array([Vector2(x+292,424), Vector2(x+offset,424), Vector2(x+offset,460)]), color, 3)
		draw_circle(Vector2(x+292,424), 6, color)
		for id in branch.slice(1):
			_card(id, ranks)
	_detail(stock, ranks)


func _detail(stock: Dictionary, ranks: Dictionary) -> void:
	var entry: Dictionary = Research.TECH[selected]
	var level: int = ranks.get(selected, 0)
	var done := level >= Research.LIMIT
	var parent: String = entry.get("parent","")
	var locked: bool = not done and parent != "" and ranks.get(parent,0) <= level
	var missing := _cost(selected, level, stock, true)
	draw_rect(Rect2(55,753,1808,154), Color("132f39"))
	draw_rect(Rect2(55,753,6,154), GOLD)
	_text(entry.name, 90, 812, 34, GOLD)
	var effect: String = "当前%s %s" % [entry.stat, _amount(selected, level)]
	if not done:
		effect += "    →    " + _amount(selected, level+1)
	_text(effect, 294, 810, 26, TEAL)
	_text(entry.desc, 90, 869, 26, PAPER)
	draw_line(Vector2(1050,780), Vector2(1050,877), LINE, 2)
	_text("已完成全部等级" if done else "研究消耗    " + _cost(selected, level, stock), 1084, 812, 26)
	var detail := "已生效" if done else "前置条件已满足"
	if locked:
		detail = "先研究 %s %d 级" % [Research.TECH[parent].name, level+1]
	elif missing != "":
		detail = "还缺    " + missing
	_text(detail, 1084, 869, 25, ALERT if locked or missing != "" else TEAL)
	draw_rect(Rect2(0,939,1920,141), Color("112731"))
	draw_rect(Rect2(0,939,1920,2), LINE)
	draw_rect(fields.leave.get_rect(), Color("1b3541"))
	draw_rect(fields.leave.get_rect(), LINE, false, 2)
	_text("返回营地    Esc", 55, 1019, 27, PAPER, 275, HORIZONTAL_ALIGNMENT_CENTER)
	_text(_notice if _notice else "结算时回收升级能量。甲虫有几率掉落甲壳，锈壳重甲有几率掉落废金属。", 374, 998, 25, TEAL if _notice else PAPER)
	_text("点击或用方向键选择节点    /    回车选中研究按钮    /    研发成果永久保留", 374, 1040, 22, SUB)
	var enabled: bool = not fields.buy.disabled
	draw_rect(fields.buy.get_rect(), GOLD if enabled else Color("203741"))
	var label := "研究至 %d 级" % (level+1) if enabled else ("已完成" if done else ("缺少前置研究" if locked else "库存不足"))
	_text(label, 1450, 1019, 31, INK if enabled else DIM, 413, HORIZONTAL_ALIGNMENT_CENTER)
