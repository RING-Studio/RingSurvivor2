extends Node2D
## 只有显示层随关节偏移。碰撞体、弹道起点和 AI 始终读取原坐标。
const Rig = preload("res://scenes/game_object/creature_rig.gd")
const TURN_RATE := [8.0,5.5,5.0,9.0,2.9,6.5,8.0]
const STRIDE := [16.0,17.0,20.0,14.0,23.0,18.0,16.0]
const CONTACT := [0.30,0.33,0.27,0.27,0.29,0.28,0.35]
const LIFT := [27.0,21.0,22.0,16.0,19.0,21.0,31.0]
const CHITIN := Color("ffe7b6")
static var _rigs := {}
var rig: Rig
var species: int
var _host: CharacterBody2D
var _visuals: Node2D
var _first := true
var _previous := Vector2.ZERO
var _age := 0.0
var phase := 0.0
var stride_weight := 0.0
var tension := 0.0
var recoil := 0.0
var impact := 0.0
var sprint := false
var dazed := false
var _hit_dir := Vector2.RIGHT
var _drift := 0.0
var _bite := 0.0
var _turn := 0.0
var _brake := 0.0
var _speed := 0.0
var _velocity: Node
var _stamp_indices: Array[int] = [-1,-1]
var _feet: Array[Foot] = []
var _prints: Array[Print] = [Print.new(),Print.new()]

# 一只虫有两组交替支撑的足。地面锚点采用世界坐标，摆腿采用身体局部坐标。
class Foot:
	var planted := false
	var anchor: Vector2
	var tip: Vector2
	var lift := 0.0

class Print:
	var origin: Vector2
	var spray: Vector2
	var age := 1.0
	var wet := false
	var hard := false


func attach(enemy: CharacterBody2D, kind: int) -> void:
	species = kind
	_host = enemy
	_visuals = enemy.get_node("Visuals")
	var sprite: Sprite2D = _visuals.get_node("Sprite2D")
	if not _rigs.has(kind):
		_rigs[kind] = Rig.new(kind,sprite.texture)
	rig = _rigs[kind]
	_velocity = enemy.get_node("VelocityComponent")
	for leg in rig.legs:
		var foot := Foot.new()
		foot.tip = leg.toe
		_feet.append(foot)
		# 取两侧的后足交替留下痕迹。侧视素材只有一侧时沿用该组的第一只足。
		var group := int(leg.phase*2)
		if _stamp_indices[group] < 0 or leg.side == group*2-1:
			_stamp_indices[group] = _feet.size()-1
	scale = sprite.scale * rig.unit
	texture_filter = sprite.texture_filter
	sprite.hide()
	name = "Motion"
	_visuals.add_child(self)
	enemy.get_node("HealthComponent").health_decreased.connect(_react)


func _react() -> void:
	impact = 1.0
	var vehicle := get_tree().get_first_node_in_group("player") as Node2D
	if vehicle:
		_hit_dir = vehicle.global_position.direction_to(_host.global_position)


func release() -> void:
	recoil = 1.0


func step(delta: float, target: Vector2, windup := 0.0) -> void:
	var previous_angle := _visuals.rotation
	var offset := _host.global_position - _previous
	_previous = _host.global_position
	var reset := _first or offset.length_squared() > 80.0 * 80.0
	tension = clampf(windup,0.0,1.0)
	if target.length_squared() > 0.001:
		var angle := (-target).angle()
		if reset:
			_visuals.rotation = angle
		else:
			var speed: float = TURN_RATE[species]
			if tension > 0.0 or sprint:
				speed = maxf(speed,10.0)
			_visuals.rotation = rotate_toward(_visuals.rotation, angle, speed * delta)
	if reset:
		_first = false
		phase = fposmod(_previous.x * 0.29 + _previous.y * 0.17,TAU)
		_age = phase
		offset = Vector2.ZERO
		_turn = 0.0
		_brake = 0.0
		_speed = 0.0
		_bite = 0.0
		stride_weight = 0.0
		for foot in _feet:
			foot.lift = 0.0
		for mark in _prints:
			mark.age = 1.0
	var rotation_step := 0.0 if reset else angle_difference(previous_angle,_visuals.rotation)
	var distance := offset.length() / _host.global_scale.x
	var advance := distance + absf(rotation_step) * 7.0
	var rate := advance / maxf(0.001,delta)
	stride_weight = move_toward(stride_weight,minf(rate / 28.0,1.0),delta * 9.0)
	_age += delta
	# 倒车和侧移时步频仍连续，足尖按实际运动方向寻找下一个支点。
	phase = fposmod(phase + TAU * minf(7.0 * delta, advance / STRIDE[species]),TAU)
	_turn = lerpf(_turn,clampf(rotation_step / maxf(0.001,delta * 4.0),-1.0,1.0),1.0-exp(-17.0*delta))
	var speed_now := distance / maxf(0.001,delta)
	_brake = maxf(_brake - delta*5.0,clampf((_speed-speed_now)/45.0,0.0,1.0))
	_speed = lerpf(_speed,speed_now,1.0-exp(-13.0*delta))
	_drift = sin(phase)*stride_weight
	_advance_feet(delta,offset,rotation_step,advance)
	recoil = maxf(0.0,recoil-4.6*delta)
	impact = maxf(0.0,impact-6.8*delta)
	if species == Rig.SCARAB:
		var player := get_tree().get_first_node_in_group("player") as Node2D
		var close: bool = player and player.global_position.distance_squared_to(_previous) < 34.0*34.0
		_bite = move_toward(_bite,1.0 if close else 0.0,delta*12.0)
	queue_redraw()


func _advance_feet(delta: float, offset: Vector2, turn: float, advance: float) -> void:
	for mark in _prints:
		mark.age += delta
	var local := global_transform.affine_inverse()
	var shift := local.basis_xform(offset)
	var support: float = 0.14 if sprint else CONTACT[species]
	var half_step: float = STRIDE[species] * support * 0.5 / scale.x
	for i in rig.legs.size():
		var leg := rig.legs[i]
		var foot := _feet[i]
		var beat := fposmod(phase / TAU + leg.phase,1.0)
		var stance := clampf(49.0-absf(leg.toe.y-leg.joint.y),17.0,24.0 if species == Rig.HULK else 43.0)
		var spread := leg.side * (stance*stride_weight + 10.0*tension)
		var rest := leg.toe + Vector2((leg.joint.x-leg.toe.x)*stride_weight*0.22,spread)
		if advance < 0.001:
			foot.planted = false
			foot.lift = move_toward(foot.lift,0.0,delta * 12.0)
			foot.tip = foot.tip.move_toward(rest,delta*890.0) if stride_weight > 0.0 else rest
			continue
		# 原地转弯时，外侧足迈步，内侧足反向撑地。
		var direction := (shift + turn * Vector2(-rest.y,rest.x)).normalized()
		var reach := direction * half_step * stride_weight
		if beat < support:
			if not foot.planted:
				foot.anchor = global_transform * (rest + reach * (1.0 - 2.0*beat/support))
				foot.planted = true
				var group := int(leg.phase*2)
				if i == _stamp_indices[group] and stride_weight > 0.55:
					_stamp(_prints[group],foot.anchor,offset,leg.side)
			foot.lift = 0.0
			# 冲撞和击飞可以超过腿长；此时允许拖爪，绝不拉长至画外。
			var pinned := local * foot.anchor
			foot.tip = rest + (pinned-rest).limit_length(half_step*1.4)
		else:
			foot.planted = false
			var progress := (beat-support)/(1.0-support)
			foot.lift = sin(progress*PI)*stride_weight
			var sweep := smoothstep(0.10,0.91,progress)*2.0-1.0
			foot.tip = rest + reach*sweep - Vector2(0,leg.side*LIFT[species]*foot.lift)


func _stamp(mark: Print, at: Vector2, offset: Vector2, side: float) -> void:
	var terrain: String = "" if _velocity.terrain_zones.is_empty() else _velocity.terrain_zones.back().terrain_name
	mark.wet = terrain == "river"
	mark.hard = terrain == "hard_ground"
	mark.origin = at
	mark.age = 0.0
	var sideways := Vector2(0,side).rotated(_visuals.rotation)
	mark.spray = (sideways*0.7 - offset.normalized()).normalized()


func _draw_prints() -> void:
	draw_set_transform_matrix(global_transform.affine_inverse())
	for mark in _prints:
		var heavy := species == Rig.HULK or sprint
		var t := mark.age / (0.34 if heavy else 0.22)
		if t >= 1.0:
			continue
		var size := (1.6 if heavy else 1.07) * _host.global_scale.x
		var ray := mark.spray * size
		var fade := 1.0-t
		if mark.hard:
			draw_line(mark.origin-ray,mark.origin+ray*1.4,Color(Color("e2c7a1"),0.33*fade),1.0*size)
		else:
			var color := Color(0.69,1.16,1.7,fade) if mark.wet else Color(1,1,1,fade)
			var shape := Transform2D(ray*(0.85+t*0.65),ray.orthogonal()*(1.0+t),mark.origin)
			draw_mesh(Rig.scuff,null,shape,color)


func _hinge(pivot: Vector2, angle: float) -> Transform2D:
	var spin := Transform2D(angle,Vector2.ZERO)
	spin.origin = pivot - spin * pivot
	return spin


func _draw() -> void:
	if not rig:
		return
	var kick := recoil * recoil
	var hit := impact * impact
	var shove := _hit_dir.rotated(-_visuals.rotation) * hit * (10.0 if species == Rig.HULK else 29.0)
	var snap := _bite * smoothstep(0.18,0.87,sin(_age*19.0))
	var heavy := species == Rig.HULK
	var push := (sin(phase*2.0-0.6) - 0.24*sin(phase*4.0)) * stride_weight
	var tilt := _drift * (0.092 if heavy else 0.074) - _turn*0.15
	if dazed:
		tilt += sin(_age*21.0) * 0.08
	# 瞄准时口器回到预警线，紧急制动时头甲继续前冲，身躯随支撑足左右移重。
	var mobility := 1.0 - maxf(tension,kick)
	tilt *= mobility
	var center := Vector2(kick*36.0+tension*20.0 - _brake*13.0 - snap*15.0,_drift*(14.0 if heavy else 11.0)*mobility) + shove
	center.x += push*(11.0 if heavy else 7.0)
	var body := Transform2D(tilt,center)
	_draw_prints()
	var tint := Color.WHITE.lerp(Color(2.35,1.65,1.45),hit)
	if dazed:
		tint *= Color("938d98")
	elif species in [Rig.CHARGER,Rig.TICK]:
		tint = tint.lerp(Color(1.8,0.45,0.28),tension)
	var shadow_pos := Vector2(1.4,2.0).rotated(-_visuals.rotation) / scale
	draw_set_transform(Vector2.ZERO)
	draw_mesh(Rig.shadow,null,Transform2D(0.0,Vector2(1.25,0.8),0.0,shadow_pos))
	if sprint:
		for side in [-1,1]:
			var origin := Vector2(124,side*72)
			draw_line(origin,origin+Vector2(182+42*sin(phase),side*41),Color("ffd59caa"),15.0,true)
			draw_line(origin,origin+Vector2(257,side*16),Color("fff4c288"),5.0,true)
	for i in rig.legs.size():
		var leg := rig.legs[i]
		var foot := _feet[i]
		var hub := body * leg.joint
		var toe := foot.tip
		if heavy:
			draw_circle(hub,20,Color("291d1d"),true,-1.0,true)
			draw_circle(hub,15,Color("493938"),true,-1.0,true)
			if leg.side < 0.0:
				# 侧面可见的厚甲足板由活塞推出去，拱起时整块装甲仍保持刚性。
				var plate := _hinge(leg.toe,tilt*0.5 + signf(leg.arch)*foot.lift*0.28)
				plate.origin += toe-leg.toe
				var piston := plate * leg.knee.lerp(leg.joint,0.40)
				draw_line(hub,piston,Color("211b1c")*tint,34.0,true)
				draw_line(hub,piston,Color("5c4d4d")*tint,20.0,true)
				draw_line(hub,piston,Color("8d7465")*tint,5.0,true)
				draw_mesh(leg.lower,rig.sheet,plate,tint)
				draw_mesh(leg.upper,rig.sheet,plate,tint)
				continue
		var arch := leg.arch + signf(leg.arch) * foot.lift * 18.0
		var knee := hub.lerp(toe,leg.ratio) + (toe-hub).orthogonal().normalized()*arch
		var upper := knee - hub
		var lower := toe - knee
		var thigh := Transform2D(upper,upper.orthogonal().normalized(),hub)*leg.thigh_bind
		var shin := Transform2D(lower,lower.orthogonal().normalized(),knee)*leg.shin_bind
		draw_mesh(leg.lower,rig.sheet,shin,tint)
		draw_mesh(leg.upper,rig.sheet,thigh,tint)
	if rig.tail:
		var swish := sin(phase-0.65)*stride_weight*0.25 + sin(_age*3.0)*0.064
		draw_mesh(rig.tail.upper,rig.sheet,body*_hinge(rig.tail.joint,swish),tint)
	var skull := body
	if rig.head:
		skull = body * _hinge(rig.head.joint,(_turn*0.24 - _drift*0.065)*mobility)
		skull.origin.x += -snap*18.0 - _brake*7.0 + tension*10.0 - push*4.0
	for jaw: Rig.Limb in rig.jaws:
		var open := sin(_age*5.5)*0.07 + (tension-kick)*0.27
		open += _bite * 0.32 - snap * 0.62
		draw_mesh(jaw.upper,rig.sheet,skull*_hinge(jaw.joint,-jaw.side*open),tint)
	draw_mesh(rig.torso,rig.sheet,body,tint)
	if rig.head:
		draw_mesh(rig.head.upper,rig.sheet,skull,tint)
	draw_set_transform_matrix(skull)
	_signals(kick)
	if hit > 0.0:
		var axis := -_hit_dir.rotated(-_visuals.rotation)
		for i in 3:
			var ray := axis.rotated(0.9*(i-1))
			var point := ray * (264.0-137.0*hit)
			draw_line(point,point+ray*68.0*hit,Color(1,0.9,0.60,impact),18.0,true)


func _signals(kick: float) -> void:
	if species == Rig.HULK:
		var pulse := 0.36 + 0.24 * sin(phase*2)
		for x in [-125,-110]:
			draw_line(Vector2(x,-14),Vector2(x,15),Color(1,0.70,0.26,pulse),10.0)
	if dazed:
		for i in 3:
			var pos := Vector2.from_angle(_age*6.0+i*TAU/3.0)*137.0
			draw_circle(pos,13,Color("673619"))
			draw_circle(pos,9,CHITIN)
	if tension <= 0.0 and kick <= 0.0:
		return
	var charge := maxf(tension,kick)
	match species:
		Rig.SPORE, Rig.ACID, Rig.NEEDLE:
			var color := Color("efbcff") if species == Rig.SPORE else Color("ebff63")
			if species == Rig.NEEDLE:
				color = Color("ffc058")
			var mouth := Vector2((-240.0 if species == Rig.NEEDLE else -169.0)-kick*34.0,0)
			for layer in 4:
				draw_circle(mouth,12+charge*(53-13*layer),Color(color,charge*(0.12+0.10*layer)),true,-1.0,true)
			draw_circle(mouth,4+9*charge,Color(Color.WHITE,charge),true,-1.0,true)
			for i in 4:
				var p := Vector2.from_angle(_age*5.0+i*TAU/4.0)
				var r := 102.0-67.0*tension+20.0*kick
				draw_line(mouth+p*r,mouth+p*(r+23.0),Color(color,charge),8,true)
		Rig.CHARGER:
			var at := Vector2(-171,-4)
			var ray := Vector2(45,76) * charge
			draw_line(at-ray,at+ray,Color(CHITIN,charge),7,true)
			draw_line(at-ray.orthogonal()*0.56,at+ray.orthogonal()*0.56,Color(CHITIN,charge),10,true)
			draw_circle(at,34.0*charge,Color(CHITIN,charge*0.38),true,-1.0,true)
			draw_circle(at,14.0*charge,Color(Color.WHITE,charge),true,-1.0,true)
		Rig.TICK:
			for pos: Vector2 in [Vector2(55,-24),Vector2(115,31),Vector2(115,-82)]:
				draw_circle(pos,23+tension*27,Color(1,0.83,0.24,tension*0.60))
				draw_circle(pos,9+tension*15,Color(1,1,0.84,tension))
