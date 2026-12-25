extends Node2D
## 局内与工坊使用同一组图集与座圈坐标。车体朝 +X，炮口用世界方向独立跟踪。
const Kit = preload("res://demo/loadout.gd")
const BODIES = preload("res://demo/art/chassis.png")
const TOWERS = preload("res://demo/art/turrets.png")
const BOUNDS = [Rect2(54,92,651,360), Rect2(806,91,690,347), Rect2(31,550,692,430), Rect2(774,533,741,444)]
const RINGS = [Vector2(-52,-16), Vector2(-62,-7), Vector2(16,-24), Vector2(-6,-10)]
const BARRELS = [Rect2(57,161,441,270), Rect2(614,104,895,344), Rect2(43,575,676,341), Rect2(811,553,586,399)]
const PIVOTS = [Vector2(113,111), Vector2(144,170), Vector2(129,178), Vector2(155,202)]
const WIDTHS = [41, 72, 61, 56]
# 在套筒前端切开炮管，后坐时滑入固定的炮盾下方。坐标相对图集。
const SLEEVES = [332, 1050, 435, 1211]
const RAMP = [0.045, 0.080, 0.105, 0.130]
const STROKE = [2.8, 8.0, 8.5, 7.0]
const RETURN_TIME = [0.095, 0.29, 0.34, 0.42]
var cannon := Sprite2D.new()
var tube := Sprite2D.new()
var _gun := 0
var _rate := 0.0
var _recover := 0.0
var recoil := 0.0
var aim := 0.0
var tracking := false
var is_aligned := true
var traverse_speed := 0.0
var tolerance := 0.0
var _barrel := 0.0
var _windmill_angle := INF


static func traverse_deg(hull: int, gun: int, armor: int) -> float:
	# 基准值为普通履带底盘。工程车用复合甲坦克组合，仍能自由更换炮塔。
	var multiplier: float = [1.36, 1.30, 1.15, 1.0][hull]
	if hull == 3 and armor == 2:
		multiplier = 0.78
	return [374.0, 215.0, 158.0, 120.0][gun] * multiplier


static func region(sheet: Texture2D, rect: Rect2) -> AtlasTexture:
	var part := AtlasTexture.new()
	part.atlas = sheet
	part.region = rect
	part.filter_clip = true
	return part


func assemble(body: Sprite2D, hull: int, gun: int, combat: bool) -> void:
	name = "Mount"
	body.texture = region(BODIES, BOUNDS[hull])
	body.offset = Vector2.ZERO
	body.scale = Vector2.ONE * 86.0 / BOUNDS[hull].size.x
	body.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	position = RINGS[hull] * body.scale
	_gun = gun
	var back: Rect2 = BARRELS[gun]
	var front := back
	back.size.x = SLEEVES[gun] - back.position.x
	front.position.x += back.size.x
	front.size.x -= back.size.x
	for part: Sprite2D in [tube, cannon]:
		var rect := front if part == tube else back
		part.texture = region(TOWERS, rect)
		part.offset = rect.position - BARRELS[gun].position + rect.size * 0.5 - PIVOTS[gun]
		part.scale = Vector2.ONE * WIDTHS[gun] / BARRELS[gun].size.x
		part.texture_filter = body.texture_filter
	add_child(tube)
	add_child(cannon)
	set_process(combat)
	if combat:
		var setup := GameManager.get_vehicle_config(GameManager.current_vehicle)
		var armor := Kit.ARMORS.find(setup.get("装甲类型"))
		var bonus: float = GameManager.get_meta("research_bonuses", {}).get("traverse", 0.0)
		traverse_speed = deg_to_rad(traverse_deg(hull, gun, armor) * (1.0 + bonus))
		tolerance = deg_to_rad([3.0, 2.5, 5.0, 10.0][gun])
		_barrel = (BARRELS[gun].size.x - PIVOTS[gun].x) * cannon.scale.x


func track(direction: Vector2, delta: float, windmill := false) -> bool:
	# 由主炮控制器每个物理帧调用一次。底盘转向也会带着座圈旋转。
	tracking = not direction.is_zero_approx()
	if tracking and windmill:
		_rate = 0.0
		# 风车是连续扫射，直接按旋转增量带动炮管。高阶风车仍受炮塔转速限制。
		var step := traverse_speed * delta
		if is_finite(_windmill_angle):
			rotation += clampf(angle_difference(_windmill_angle,direction.angle()), -step, step)
		_windmill_angle = direction.angle()
		aim = global_rotation
	else:
		_windmill_angle = INF
		if tracking:
			aim = direction.angle()
		_slew(delta)
	is_aligned = not tracking or absf(angle_difference(global_rotation, aim)) <= tolerance
	queue_redraw()
	return is_aligned


func _slew(delta: float) -> void:
	var gap := angle_difference(global_rotation, aim) if tracking else 0.0
	var accel: float = traverse_speed / RAMP[_gun]
	var brake := accel * 1.5
	var goal := signf(gap) * minf(traverse_speed, sqrt(2.0 * brake * absf(gap)))
	# 反转先制动。失去目标后滑停，保留当前朝向。
	var slowing := _rate * goal <= 0.0 or absf(_rate) > absf(goal)
	_rate = move_toward(_rate, goal, (brake if slowing and _rate != 0 else accel) * delta)
	var step := _rate * delta
	if tracking and step * gap >= 0.0 and absf(step) >= absf(gap):
		rotation += gap
		_rate = gap / delta if delta > 0.0 else 0.0
	else:
		rotation += step


func kick() -> void:
	_recover = 1.0
	# 炮口焰仍在击发位置，炮管从下一帧开始后坐。


func muzzle() -> Vector2:
	return to_global(Vector2(_barrel - recoil, 0.0))


func _draw() -> void:
	if not tracking:
		return
	var color := Color("a0fff1df") if is_aligned else Color("ffbb54f0")
	var start := _barrel + 5.0
	draw_line(Vector2(start,0),Vector2(start+10.0,0),Color("152329bb"),4.0,true)
	draw_line(Vector2(start,0),Vector2(start+10.0,0),color,2.0,true)
	if not is_aligned:
		var arc := angle_difference(global_rotation, aim)
		draw_arc(Vector2.ZERO, start+5.0, minf(arc,0.0), maxf(arc,0.0), 24, Color("ffb857aa"), 1.35, true)
		var tip := Vector2.from_angle(arc)
		draw_line(tip * (start+1.0), tip * (start+9.0), color, 2.5, true)


func _process(delta: float) -> void:
	if _recover > 0.0:
		_recover = maxf(0.0, _recover - delta / RETURN_TIME[_gun])
		var rise := minf((1.0 - _recover) * 9.0, 1.0)
		recoil = STROKE[_gun] * rise * smoothstep(0.0, 0.89, _recover)
		tube.position.x = -recoil
		queue_redraw()
