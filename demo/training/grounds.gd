extends Node2D
## 训练场复用正式关卡的地形与抓地力。彩旗、锥桶和停车线都是软标识，允许回头补过。

const ROAD := preload("res://scenes/terrain/hard_ground.tscn")
const CANAL := preload("res://scenes/Levels/LevelDesert/irrigation_channel.gd")
const DUNE := preload("res://scenes/terrain/soft_sand.tscn")
const GOLD := Color("ffc65e")
const TEAL := Color("86ebd8")
const DARK := Color("183036")
const IVORY := Color("ffe9b0")
const COURSE := [Vector2(375,0), Vector2(792,-285), Vector2(1134,-676), Vector2(1406,-987), Vector2(1810,-987)]
const DRIVE_RADIUS := [87.0,89.0,68.0,100.0,93.0]
const BRIDGE := 2
const ROAD_ANGLE := 0.72
var driving := false
var current := 0


func _ready() -> void:
	z_index = -3
	z_as_relative = false
	driving = GameManager.get_meta("training_id", "drive") == "drive"
	if driving:
		# 公路与木桥共用切线，路肩之外的河水会实际减速。
		var crossing := Node2D.new()
		crossing.position = COURSE[BRIDGE]
		crossing.rotation = ROAD_ANGLE
		crossing.z_as_relative = false
		add_child(crossing)
		crossing.add_child(ROAD.instantiate())
		for col in [-1,0]:
			var water := CANAL.new()
			water.position = Vector2(CANAL.LENGTH * col,0)
			water.phase = col * 0.91
			crossing.add_child(water)
		_dune(Vector2(436,-426))
		_dune(Vector2(1230,-126))
	else:
		_dune(Vector2(-50,-478))
		_dune(Vector2(455,287))


func _dune(point: Vector2) -> void:
	var hill := DUNE.instantiate()
	hill.position = point
	hill.z_as_relative = false
	add_child(hill)


func _draw() -> void:
	if not driving:
		_draw_range()
		return
	for i in COURSE.size():
		var center: Vector2 = COURSE[i]
		var prev := Vector2.ZERO if i == 0 else Vector2(COURSE[i-1])
		var axis := prev.direction_to(center)
		var path := prev + axis*78.0
		var right := axis.orthogonal()
		var color := TEAL if i == current else IVORY
		if i >= current:
			# 斜纹路标顺着下一道门延伸。远处的门降亮度，避免误认目标。
			for j in range(0, int(prev.distance_to(center)-150), 58):
				var p := path + axis * j
				var shape := PackedVector2Array([p-axis*5.0+right*7.0,p,p-axis*5.0-right*7.0])
				draw_polyline(shape,DARK*Color(1,1,1,0.64 if i == current else 0.28),4.8,true)
				draw_polyline(shape,color*Color(1,1,1,0.94 if i == current else 0.45),2.5,true)
		if i == COURSE.size()-1:
			_parking(center)
		else:
			if i in [1,BRIDGE,3]:
				right = Vector2.from_angle(ROAD_ANGLE)
			for sign_side in [-1,1]:
				var at: Vector2 = center + sign_side * right * 61.0
				_post(at, TEAL if i < current else GOLD)
			draw_dashed_line(center-right*54.0,center+right*54.0,Color("fffcda99"),1.7,7.0,true)
		if i < current:
			draw_polyline(PackedVector2Array([center+Vector2(-10,-1),center+Vector2(-2,6),center+Vector2(10,-7)]),DARK,6,true)
			draw_polyline(PackedVector2Array([center+Vector2(-10,-1),center+Vector2(-2,6),center+Vector2(10,-7)]),TEAL,3,true)


func _post(at: Vector2, color: Color) -> void:
	draw_line(at,at+Vector2(17,6),Color("40242375"),4.5,true)
	draw_circle(at,5.5,Color("403436"),true,-1.0,true)
	draw_circle(at,3.8,color,true,-1.0,true)
	draw_line(at,at+Vector2(0,-11),DARK,2.7,true)
	var tip := at + Vector2(0,-20)
	var flag := PackedVector2Array([tip,tip+Vector2(20,4),tip+Vector2(0,10)])
	draw_colored_polygon(flag,color)
	draw_polyline(PackedVector2Array([flag[0],flag[1],flag[2],flag[0]]),DARK,1.1,true)
	draw_line(tip+Vector2(3,1),tip+Vector2(3,7),IVORY,1.2,true)


func _cone(at: Vector2) -> void:
	draw_circle(at+Vector2(2.5,1),5.4,Color("49272485"))
	draw_rect(Rect2(at-Vector2(4.8,4.8),Vector2(9.6,9.6)),Color("443737"))
	draw_circle(at,4.4,Color("f4703c"))
	draw_circle(at,3.0,IVORY)
	draw_circle(at-Vector2(0.4,0.5),1.9,Color("e15725"))


func _parking(point: Vector2) -> void:
	draw_circle(point,93.0,Color("36353a66"))
	draw_arc(point,93.0,0.0,TAU,72,IVORY,2.0,true)
	for i in range(-3,4):
		var a := point + Vector2(i*21,-59)
		var b := point + Vector2(i*21,59)
		draw_line(a,a+Vector2(9,-9),IVORY,3,true)
		draw_line(b,b+Vector2(-9,9),IVORY,3,true)
	for i in 8:
		_cone(point+Vector2.from_angle(PI/8.0+i*TAU/8.0)*95.0)
	# 停车区中央地标。
	draw_line(point+Vector2(-9,16),point+Vector2(-9,-16),IVORY,5,true)
	draw_arc(point+Vector2(1,-7),9.0,-PI/2,PI/2,16,IVORY,5,true)
	for y in [-16,2]:
		draw_line(point+Vector2(-9,y),point+Vector2(1,y),IVORY,5,true)


func _draw_range() -> void:
	# 在沙地上画靶线，扇形刻度与左右两阵来敌呼应。
	for radius in [115,221,325]:
		draw_arc(Vector2.ZERO,radius,0.0,TAU,112,Color("7642238f"),2.3,true)
		draw_arc(Vector2.ZERO,radius+1.0,0.0,TAU,112,Color("ffe4ac98"),1.2,true)
		for mark in 32:
			var d := Vector2.from_angle(mark*TAU/32.0)
			draw_line(d*(radius-4.0),d*(radius+4.0),Color("ffeec3aa"),1.8,true)
	for heading in 8:
		var axis := Vector2.from_angle(heading*TAU/8.0)
		draw_dashed_line(axis*80.0,axis*330.0,Color("ffedb269"),1.2,6,true)
		_cone(axis*222.0)
		_post(axis*325.0,GOLD)
	for i in 8:
		for side in [-1,1]:
			_cone(Vector2(-52+i*15,side*41))
	for y in [-29.0,29.0]:
		draw_line(Vector2(-54,y),Vector2(54,y),Color("ffedbbab"),2.4,true)
