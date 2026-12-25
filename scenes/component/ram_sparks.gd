extends Node2D
## 撞击瞬间从接触点向两侧溅开。与机炮共用世界坐标，不消耗战斗随机数。

const LIFETIME: float = 0.18
var _age: float = 0.0
var _frontal: bool


func flash(point: Vector2, angle: float, frontal: bool) -> void:
	top_level = true
	global_transform = Transform2D(angle, point)
	z_index = 3
	_frontal = frontal


func _process(delta: float) -> void:
	_age += delta
	if _age >= LIFETIME:
		queue_free()
	else:
		queue_redraw()


func _draw() -> void:
	var t: float = _age / LIFETIME
	if t < 0.35:
		draw_circle(Vector2.ZERO, (1.0 - 2.0 * t) * 5.0, Color("fff3b0"))
	var spokes: int = 8 if _frontal else 4
	for i: int in spokes:
		var side: float = -1.0 if i % 2 == 0 else 1.0
		var direction: Vector2 = Vector2.from_angle(side * (1.0 + 0.22 * i))
		var distance: float = (12.0 + (i * 7) % 11) * (1.0 - (1.0 - t) * (1.0 - t))
		var tip: Vector2 = direction * distance
		draw_line(tip - direction * (1.0 - t) * 6.0, tip, Color(1.0, 0.65, 0.24, 1.0 - t), 1.1, true)
