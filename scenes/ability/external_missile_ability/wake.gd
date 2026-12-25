extends Node2D
## 尾迹采用世界坐标，与导弹分开回收。暂停时连同场上的弹体一起冻结。
const LIFE := 0.34
var _path := PackedVector2Array()
var _ages := PackedFloat32Array()


func sample(point: Vector2) -> void:
	_path.append(to_local(point))
	_ages.append(0.0)


func _physics_process(delta: float) -> void:
	for i in _ages.size():
		_ages[i] += delta
	while not _ages.is_empty() and _ages[0] >= LIFE:
		_ages.remove_at(0)
		_path.remove_at(0)
	if _path.is_empty():
		queue_free()
	else:
		queue_redraw()


func _draw() -> void:
	for i in range(1, _path.size()):
		var fade := 1.0 - _ages[i] / LIFE
		var point := _path[i]
		var tint := Color("c6b29e").lerp(Color("fff6da"), fade)
		tint.a = 0.38 * fade
		draw_circle(point, 5.5 - fade * 3.0, tint, true, -1.0, true)
		if fade > 0.54:
			draw_line(_path[i-1], point, Color(1.0,0.57,0.15,(fade - 0.54) * 1.8), 2.0, true)
