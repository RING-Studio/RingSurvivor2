extends RefCounted
## 供观战和回归共用的方向键助手。只读场上已出现的障碍和预警，绝不移动节点。
var reversals := 0
var _last := Vector2.INF
var _blocked := 0.0
var _reverse := 0.0
var _escape := 0.0
var _side := 0.0
var _hold := 0.0
var _start := Vector2.ZERO
var _was_driving := false


static func pedals(throttle: float, turn: float) -> void:
	for key in ["up","down","left","right"]:
		var strength: float = {"up":throttle,"down":-throttle,"left":-turn,"right":turn}[key]
		if strength > 0.01:
			Input.action_press(key, minf(strength, 1.0))
		else:
			Input.action_release(key)


func drive(car: CharacterBody2D, forward: bool, turn: float, seconds := 0.2) -> void:
	if not forward:
		_was_driving = false
		pedals(0,0)
		return
	var pos := car.global_position
	var heading := Vector2.from_angle(car.global_rotation)
	var moved := pos.distance_to(_last)
	_last = pos
	if not _was_driving or moved > 160.0:
		_blocked = 0.0
		_reverse = 0.0
		_escape = 0.0
		_hold = 0.0
		_was_driving = true
	elif moved < 6.0 * seconds and _reverse <= 0.0:
		_blocked += seconds
	else:
		_blocked = 0.0
	_hold = maxf(0.0,_hold-seconds)
	var front := maxf(112.0, car.velocity.length()*1.75)
	var nearest := INF
	var avoid := 0.0
	var rear_blocked := false
	# 选车体扫过的走廊。切向绕开时暂时保持方向，避免在石块正中左右反跳。
	for rock: Node2D in car.get_tree().get_nodes_in_group("patrol_cover"):
		var offset := rock.global_position-pos
		var margin: float = rock.radius+24.0
		if offset.length_squared() > (front+margin)*(front+margin): continue
		var ahead := heading.dot(offset)
		var side := heading.cross(offset)
		if absf(side) > margin: continue
		if ahead < -4:
			if -ahead < margin+15.0: rear_blocked = true
		elif ahead-margin < nearest:
			nearest = ahead-margin
			avoid = -1.0 if side > 0.0 else 1.0
	if _reverse > 0.0:
		_reverse -= seconds
		if rear_blocked or pos.distance_to(_start) >= 54.0 or _reverse <= 0.0:
			_reverse = 0.0
			_escape = 0.95
			_blocked = 0.0
		else:
			# 轮式倒车反打方向，履带差速则保持转向。
			pedals(-1.0,_side if car._pivot_turn else -_side)
			return
	if _blocked >= 0.6 and not rear_blocked:
		_side = avoid if avoid else (-_side if _side else 1.0)
		_start = pos
		_reverse = 1.55
		reversals += 1
		_blocked = 0.0
		pedals(-1.0,0.0)
		return
	if _escape > 0:
		_escape -= seconds
		pedals(1.0,_side)
		return
	# 大片毒区先绕外缘；已经入池就沿外向切出。实体障碍优先。
	if nearest >= front:
		for patch in car.get_tree().get_nodes_in_group("patrol_patch"):
			if patch.terrain_name != "toxic": continue
			var offset: Vector2 = patch.global_position-pos
			var distance := offset.length()
			if distance > front+patch.radius: continue
			if distance < patch.radius:
				var out := heading.angle_to(-offset)
				turn = signf(out) if absf(out)>0.65 else 0.0
				break
			if heading.dot(offset)>0.0 and absf(heading.cross(offset))<patch.radius+15.0:
				turn = -1.0 if heading.cross(offset)>0 else 1.0
				break
	var strike := car.get_tree().get_first_node_in_group("patrol_strike")
	if strike and strike.active:
		var radial: Vector2 = pos-strike.center
		if radial.length() < strike.radius + 45:
			var angle := heading.angle_to(radial)
			turn = 0.0 if absf(angle)<0.3 else signf(angle)
	if avoid != 0.0 and nearest < front:
		if _hold <= 0.0:
			_side = avoid
		_hold = 0.44
		turn = _side
	elif _hold > 0.0:
		turn = _side
	pedals(1.0,turn)
