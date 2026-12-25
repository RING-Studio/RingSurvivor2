extends Control
## 直接显示主炮装填计时和装甲判定，不在界面重复模拟射击。
const INK := Color("19212cf2")
const GOLD := Color("ffcc81")
const TEAL := Color("95ded8")
const PAPER := Color("fff0d6")
const Ammo = preload("res://demo/ammunition.gd")
var _mount: Node
var _aligned := true
var _round := ""
var car: Node
var timer: Timer
var label: String
var parts := []
var _last := ""
var _tint: Color
var _until := 0
var _progress := -1


func _ready() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(PRESET_BOTTOM_RIGHT)
	position -= Vector2(380,134)
	size = Vector2(348,102)
	car.armor_struck.connect(_struck)
	_mount = car.get_node("Visuals/Mount")
	_round = Ammo.active()
	var setup := GameManager.get_vehicle_config(GameManager.current_vehicle)
	var gun: String = JsonManager.get_category_by_id("主武器类型",setup["主武器类型"]).Name
	var chassis: String = JsonManager.get_category_by_id("车辆类型",setup["车辆类型"]).Name
	label = chassis + "   /   " + gun
	for id in GameManager.get_brought_in_accessories():
		parts.append([id, AbilityUpgradeData.get_icon(id)])
	timer = car.abilities.get_child(0).get_node_or_null("Timer")
	GameEvents.ability_upgrade_added.connect(queue_redraw.unbind(2))


func _struck(pierced: bool, depth: int, _amount: float) -> void:
	_tint = Color("ff9668") if pierced else TEAL
	_last = ("击穿" if pierced else "未穿") + "    来袭穿深 %d mm" % depth
	_until = GameManager.combat_time_msec + 1150
	queue_redraw()


func _process(_delta: float) -> void:
	if not is_instance_valid(timer):
		return
	var progress := roundi(305.0 * (1.0 - timer.time_left / timer.wait_time))
	var ammo: String = GameManager.get_meta("shell_id",_round)
	if progress != _progress or _aligned != _mount.is_aligned or ammo != _round:
		_progress = progress
		_aligned = _mount.is_aligned
		_round = ammo
		queue_redraw()
	if _last != "" and GameManager.combat_time_msec >= _until:
		_last = ""
		queue_redraw()


func _draw() -> void:
	var font := get_theme_default_font()
	draw_rect(Rect2(0,0,348,102), INK)
	draw_rect(Rect2(343,0,5,102), TEAL)
	draw_string(font,Vector2(18,31),label,HORIZONTAL_ALIGNMENT_LEFT,-1,23,PAPER)
	draw_string(font,Vector2(253,31),("就绪" if _progress == 305 else "装填") if _aligned else "转炮",HORIZONTAL_ALIGNMENT_RIGHT,70,20,TEAL if _aligned else GOLD)
	draw_rect(Rect2(0,-43,348,41),INK)
	draw_string(font,Vector2(18,-14),Ammo.name_for(Ammo.active_gun(),_round),HORIZONTAL_ALIGNMENT_LEFT,-1,22,GOLD)
	draw_string(font,Vector2(210,-14),"Q   换弹",HORIZONTAL_ALIGNMENT_RIGHT,113,20,PAPER)
	draw_rect(Rect2(19,41,305,5),Color("48515a"))
	draw_rect(Rect2(19,41,maxi(0,_progress),5),TEAL)
	for i in parts.size():
		var part: Array = parts[i]
		if part[1]:
			draw_texture_rect(part[1],Rect2(19+i*59,54,39,39),false)
		draw_string(font,Vector2(59+i*59,86),str(GameManager.current_upgrades.get(part[0],{}).get("level",1)),HORIZONTAL_ALIGNMENT_LEFT,-1,19,GOLD)
	draw_string(font,Vector2(244,81),"Esc 详情",HORIZONTAL_ALIGNMENT_RIGHT,83,19,PAPER)
	if _last != "":
		draw_rect(Rect2(51,-88,297,42), INK)
		draw_string(font,Vector2(55,-59),_last,HORIZONTAL_ALIGNMENT_CENTER,288,21,_tint)
