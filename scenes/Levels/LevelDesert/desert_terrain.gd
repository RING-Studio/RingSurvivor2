extends Node2D
## 以出生点为原点。旧公路之间散布可减速追兵的沙丘，重试同一任务时路线保持一致。
const ROAD: PackedScene = preload("res://scenes/terrain/hard_ground.tscn")
const DUNE: PackedScene = preload("res://scenes/terrain/soft_sand.tscn")
const ROAD_INTERVAL: float = 2100.0
const Rock = preload("res://scenes/Levels/LevelDesert/patrol_cover.gd")
const Channel = preload("res://scenes/Levels/LevelDesert/irrigation_channel.gd")
const RIVER_PITCH := 2160.0
const RIVER_OFFSET := 188.0
const Patch = preload("res://scenes/Levels/LevelDesert/patrol_patch.gd")
const Ruin = preload("res://scenes/Levels/LevelDesert/abandoned_building.gd")
const CELL := 256.0
var _cells: Dictionary = {}


func _ready() -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 1702
	for lane: int in range(-5, 6):
		var x: float = lane * ROAD_INTERVAL - 160.0
		# 保证公路两端在地图外。
		_place(ROAD, Vector2(x, -x * tan(rotation)))
		for row: int in range(-8, 9):
			var offset: float = rng.randf_range(440.0, 1660.0)
			var pos: Vector2 = Vector2(x + offset, row * 980.0 + rng.randf_range(-190.0, 190.0))
			if lane == 0 and row == 0:
				pos = Vector2(390, -130)
			if Rect2(-265, -265, 19730, 11330).has_point(to_global(pos)):
				_place(DUNE, pos)
	if GameManager.get_meta("workshop_demo", false) and GameManager.current_mission_id == "recon_patrol":
		_make_crossings(rng)
		_make_outposts(rng)
	_index_ground()


func _make_crossings(rng: RandomNumberGenerator) -> void:
	var field := Rect2(50,50,19100,10700)
	for lane in range(-6, 6):
		var road := lane * ROAD_INTERVAL - 160.0
		for row in range(-4, 5):
			var pos := Vector2(road, row * RIVER_PITCH + RIVER_OFFSET)
			if not field.grow(1300.0).has_point(to_global(pos + Vector2(1050,0))):
				continue
			var channel := Channel.new()
			channel.position = pos
			channel.phase = rng.randf_range(0,TAU)
			add_child(channel)
		# 岩块之间留出回转空间。避开主路、桥头、水道和出生点前方的第一条火线。
		for row in range(-15,16):
			for column in 4:
				var x := road + 248.0 + column * 510.0 + rng.randf_range(-94.0,94.0)
				var y := row * 560.0 + rng.randf_range(-135.0,135.0)
				var pos := Vector2(x,y)
				if lane == 0 and row == 0 and column == 0:
					pos = Vector2(148, -181)
				if pos.length() < 195.0 or not field.has_point(to_global(pos)):
					continue
				var offset := wrapf(pos.y - RIVER_OFFSET, -RIVER_PITCH / 2, RIVER_PITCH / 2)
				if absf(offset) < 155.0:
					continue
				var rock := Rock.new()
				rock.position = pos
				rock.radius = rng.randf_range(17.0,28.0)
				add_child(rock)


func _place(prefab: PackedScene, pos: Vector2) -> void:
	var patch: TerrainZone = prefab.instantiate()
	patch.position = pos
	add_child(patch)


func _make_outposts(rng: RandomNumberGenerator) -> void:
	# 村落避开路肩、沙丘、河岸与出生地。建筑拆除后原址必定是平地。
	var occupied := PackedVector3Array()
	var obstacles := PackedVector3Array()
	for zone in get_children():
		if zone is TerrainZone and zone.terrain_name == "soft_sand":
			var shape: CircleShape2D = zone.get_child(0).shape
			occupied.append(Vector3(zone.position.x,zone.position.y,shape.radius))
		elif zone is Rock:
			obstacles.append(Vector3(zone.position.x,zone.position.y,zone.radius))
	for lane in range(-6,7):
		for row in range(-5,5):
			var origin := Vector2(ROAD_INTERVAL*lane-160.0,RIVER_PITCH*row+RIVER_OFFSET)
			if not Rect2(-530,-750,20260,12300).has_point(to_global(origin)):
				continue
			for side in [-1,1]:
				var center := origin + Vector2(side*176.0, side*rng.randf_range(400.0,775.0))
				if lane == 0 and row == 0 and side < 0:
					center = Vector2(-323,12)
				for slot in rng.randi_range(2,3):
					var pos := center + Vector2(0, [0,-1,1][slot] * 135.0)
					pos += Vector2(rng.randf_range(-27.0,27.0),rng.randf_range(-17.0,17.0))
					var radius := rng.randf_range(29.0,39.0)
					if not _fits(pos,radius,occupied) or not _clear(pos,radius+40.0,obstacles):
						continue
					var house := Ruin.new()
					house.position = pos
					house.radius = radius
					house.variant = rng.randi_range(0,3)
					add_child(house)
					occupied.append(Vector3(pos.x,pos.y,radius))
	# 河两岸有茂草，工业区外侧散落毒池。石头可以露出地表，房屋不与危险区重叠。
	for lane in range(-6,6):
		for row in range(-5,5):
			var origin := Vector2(ROAD_INTERVAL*lane-160.0,RIVER_PITCH*row+RIVER_OFFSET)
			if not Rect2(-1400,-1400,22000,13600).has_point(to_global(origin+Vector2(1050,1080))):
				continue
			for slot in 9:
				var poison := slot % 3 == 2
				var radius := rng.randf_range(106.0,151.0) if poison else rng.randf_range(148.0,227.0)
				for attempt in 10:
					var pos := origin + Vector2(rng.randf_range(278,1822),rng.randf_range(280,1880))
					if not _fits(pos,radius,occupied):
						continue
					var patch := Patch.new()
					patch.position = pos
					patch.radius = radius
					patch.terrain_name = "toxic" if poison else "grass"
					add_child(patch)
					occupied.append(Vector3(pos.x,pos.y,radius))
					break


func _fits(pos: Vector2, radius: float, occupied: PackedVector3Array) -> bool:
	if not Rect2(35,35,19130,10730).has_point(to_global(pos)) or pos.length() < radius + 175:
		return false
	if absf(wrapf(pos.y-RIVER_OFFSET, -RIVER_PITCH*.5, RIVER_PITCH*.5)) < 112+radius:
		return false
	if absf(wrapf(pos.x+160, -ROAD_INTERVAL*.5, ROAD_INTERVAL*.5)) < Channel.ROAD_HALF+radius+15:
		return false
	return _clear(pos,radius+20,occupied)


func _clear(pos: Vector2, radius: float, occupied: PackedVector3Array) -> bool:
	for other in occupied:
		var r := radius + other.z
		if pos.distance_squared_to(Vector2(other.x,other.y)) < r*r:
			return false
	return true


func _index_ground() -> void:
	# 给小地图和试驾程序复用物理轮廓，按格索引，查询时不遍历整张图。
	for zone in get_children():
		if not zone is TerrainZone:
			continue
		var shape := zone.get_child(0)
		var bounds: Rect2
		if shape is CollisionPolygon2D:
			bounds = Rect2(shape.polygon[0],Vector2.ZERO)
			for point in shape.polygon:
				bounds = bounds.expand(point)
		else:
			bounds = shape.shape.get_rect()
		bounds.position += zone.position
		var first := Vector2i((bounds.position/CELL).floor())
		var last := Vector2i((bounds.end/CELL).floor())
		for x in range(first.x,last.x+1):
			for y in range(first.y,last.y+1):
				var entries: Array = _cells.get_or_add(Vector2i(x,y),[])
				entries.push_front(zone)


func surface_at(world_pos: Vector2) -> String:
	var pos := to_local(world_pos)
	var entries: Array = _cells.get(Vector2i((pos/CELL).floor()),[])
	for zone: TerrainZone in entries:
		var shape := zone.get_child(0)
		var p := pos - zone.position
		if shape is CollisionPolygon2D:
			if Geometry2D.is_point_in_polygon(p,shape.polygon):
				return zone.terrain_name
		elif shape.shape is CircleShape2D:
			if p.length_squared() <= shape.shape.radius * shape.shape.radius:
				return zone.terrain_name
		elif shape.shape.get_rect().has_point(p):
			return zone.terrain_name
	return "default"
