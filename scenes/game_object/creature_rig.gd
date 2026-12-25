extends RefCounted
## 用图集原始像素坐标标记甲壳、附肢和关节。所有实例共享三角网格，落脚锚点等状态由各实例持有。
enum { SCARAB, SPORE, CHARGER, TICK, HULK, ACID, NEEDLE }

class Limb:
	var joint: Vector2
	var knee: Vector2
	var toe: Vector2
	var ratio: float
	var arch: float
	var thigh_bind: Transform2D
	var shin_bind: Transform2D
	var upper: ArrayMesh
	var lower: ArrayMesh
	var side: float
	var phase: float

var torso: ArrayMesh
var legs: Array[Limb] = []
var jaws: Array[Limb] = []
var head: Limb
var tail: Limb
var sheet: Texture2D
var center: Vector2
var unit := 1.0
static var shadow: ArrayMesh
static var scuff: ArrayMesh


func _init(kind: int, sprite: AtlasTexture) -> void:
	if shadow == null:
		_build_marks()
	sheet = sprite.atlas
	center = sprite.region.get_center()
	match kind:
		SCARAB: _scarab()
		SPORE: _spore()
		CHARGER: _charger()
		TICK: _tick()
		HULK: _hulk()
		ACID: _acid()
		NEEDLE:
			unit = 3.0
			_needle()


# 全场共用的软影和爪痕。每次落足只提交一批三角形，斜向的碎砂随印痕一起淡去。
static func _build_marks() -> void:
	var points := PackedVector2Array()
	var colors := PackedColorArray()
	for i in 20:
		var a := Vector2.from_angle(TAU*i/20.0)
		var b := Vector2.from_angle(TAU*(i+1)/20.0)
		points.append_array([Vector2.ZERO,a*102,b*102,a*102,a*139,b*102,b*102,a*139,b*139])
		for alpha: float in [0.37,0.26,0.26,0.26,0.0,0.26,0.26,0.0,0.0]:
			colors.append(Color(Color("311a15"),alpha))
	shadow = _triangles(points,colors)
	points.clear()
	colors.clear()
	# 砂粒的边缘逐渐透明，缩到战斗视角时仍能看清浅色跳砂和深色落点。
	for stamp in [
		[Vector2.ZERO,Vector2(1.8,0.72),Color("48271bc7")],
		[Vector2(0.4,1),Vector2(1.2,0.46),Color("49291c92")],
		[Vector2(2.6,-0.2),Vector2(2.3,1.8),Color("ffd799a0")],
		[Vector2(3.4,-0.85),Vector2(0.7,0.85),Color("fff2cfff")],
		[Vector2(4.2,1.3),Vector2(0.64,0.72),Color("fff1c2e1")],
		[Vector2(5.1,0.2),Vector2(0.38,0.45),Color("ffdda9d4")]]:
		var at: Vector2 = stamp[0]
		var radius: Vector2 = stamp[1]
		var color: Color = stamp[2]
		var edge := Color(color,color.a*0.35 if radius.x < 1.0 else 0.0)
		for i in 8:
			points.append_array([at,at+Vector2.from_angle(TAU*i/8)*radius,at+Vector2.from_angle(TAU*(i+1)/8)*radius])
			colors.append_array([color,edge,edge])
	scuff = _triangles(points,colors)


static func _triangles(points: PackedVector2Array, colors: PackedColorArray) -> ArrayMesh:
	var data := []
	data.resize(Mesh.ARRAY_MAX)
	data[Mesh.ARRAY_VERTEX] = points
	data[Mesh.ARRAY_COLOR] = colors
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,data)
	return mesh


func _vertices(coordinates: Array) -> PackedVector2Array:
	var result := PackedVector2Array()
	for i in range(0, coordinates.size(), 2):
		result.append(Vector2(coordinates[i], coordinates[i+1]))
	return result


func _mesh(points: PackedVector2Array) -> ArrayMesh:
	var uv := PackedVector2Array()
	var vertices := PackedVector2Array()
	for p in points:
		uv.append(p / sheet.get_size())
		vertices.append((p - center)/unit)
	var indices := Geometry2D.triangulate_polygon(points)
	assert(not indices.is_empty(), "甲壳切片轮廓无法三角化 %s" % [points])
	var data := []
	data.resize(Mesh.ARRAY_MAX)
	data[Mesh.ARRAY_VERTEX] = vertices
	data[Mesh.ARRAY_TEX_UV] = uv
	data[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,data)
	return mesh


func _hinge(x: float, y: float, points: Array) -> Limb:
	var limb := Limb.new()
	limb.joint = (Vector2(x,y) - center)/unit
	limb.side = signf(limb.joint.y)
	limb.upper = _mesh(_vertices(points))
	return limb


func _leg(x: float, y: float, kx: float, ky: float, tx: float, ty: float, step: int, points: Array) -> void:
	# 按膝盖分出两段刚性骨节，关节处留搭接量。
	var limb := Limb.new()
	var pivot := Vector2(x,y)
	var knee := Vector2(kx,ky)
	limb.joint = (pivot - center)/unit
	limb.knee = (knee - center)/unit
	limb.side = signf(limb.joint.y)
	limb.phase = step * 0.5
	limb.toe = (Vector2(tx,ty) - center)/unit
	# 记录静止时膝盖在髋至爪尖连线上的投影和外拱量，抬爪时沿此方向折腿。
	var axis_to_toe := limb.toe - limb.joint
	var thigh := limb.knee - limb.joint
	var shin := limb.toe - limb.knee
	limb.ratio = thigh.dot(axis_to_toe) / axis_to_toe.length_squared()
	limb.arch = thigh.dot(axis_to_toe.orthogonal().normalized())
	limb.thigh_bind = Transform2D(thigh,thigh.orthogonal().normalized(),limb.joint).affine_inverse()
	limb.shin_bind = Transform2D(shin,shin.orthogonal().normalized(),limb.knee).affine_inverse()
	var outline := _vertices(points)
	# 沿腿的整体朝向切片，避免回钩的爪尖被切到大腿上。
	var axis := axis_to_toe.normalized()
	var cross_axis := axis.orthogonal() * 1200.0
	var overlap := pivot.distance_to(knee) * 0.20
	for sign_side: int in [-1,1]:
		var edge := knee - axis * overlap * sign_side
		var end := knee + axis * 1200.0 * sign_side
		var mask := PackedVector2Array([edge-cross_axis,end-cross_axis,end+cross_axis,edge+cross_axis])
		var segment := Geometry2D.intersect_polygons(outline,mask)
		assert(segment.size() == 1, "肢节轮廓不连续 %s" % pivot)
		if sign_side < 0:
			limb.upper = _mesh(segment.front())
		else:
			limb.lower = _mesh(segment.front())
	legs.append(limb)


func _scarab() -> void:
	torso = _mesh(_vertices([120,178,151,149,174,136,211,126,269,120,341,140,396,171,395,276,317,305,272,315,202,310,149,287,124,262]))
	head = _hinge(143,218,[61,204,111,171,133,163,157,185,158,248,139,272,95,261,67,248])
	_leg(185,138,164,95,109,111,0,[88,67,199,66,207,132,159,153,150,120,90,124])
	_leg(238,125,252,85,290,71,1,[213,50,304,49,304,91,263,93,253,137,219,140])
	_leg(305,131,335,105,381,124,0,[279,134,286,98,354,73,401,129,350,132,322,121,312,143])
	_leg(185,298,161,335,109,327,1,[92,312,153,305,162,278,207,291,197,364,89,365])
	_leg(238,307,255,353,290,363,0,[218,293,254,301,270,332,301,337,302,379,221,379])
	_leg(305,302,337,324,381,313,1,[279,309,312,299,335,306,399,291,399,360,286,346])
	jaws.append(_hinge(105,183,[32,152,108,144,128,177,94,201,75,188,34,202]))
	jaws.append(_hinge(104,253,[37,232,76,243,90,236,125,263,102,300,38,284]))


func _spore() -> void:
	torso = _mesh(_vertices([529,212,530,167,490,122,600,34,738,24,851,85,855,218,803,251,749,276,710,293,643,291,595,280,561,261,527,257]))
	_leg(594,275,568,298,544,349,0,[534,293,581,267,605,269,632,289,605,311,555,362,522,353])
	_leg(678,284,646,322,618,381,1,[601,381,615,314,645,284,693,277,705,307,660,349,622,396])
	_leg(737,266,768,299,754,356,0,[708,281,739,257,773,260,794,323,754,367,727,354,732,302])
	_leg(792,238,807,260,808,293,1,[772,241,801,214,837,231,827,306,798,302,787,269])
	jaws.append(_hinge(551,180,[462,170,515,134,564,164,563,200,511,205,461,226]))
	jaws.append(_hinge(544,253,[458,218,501,240,535,228,570,260,544,301,481,281]))


func _charger() -> void:
	torso = _mesh(_vertices([1021,183,1045,179,1094,141,1132,126,1184,116,1249,140,1307,178,1319,268,1247,298,1165,307,1093,287,1052,258,1013,257]))
	head = _hinge(1051,217,[875,118,1015,120,1016,155,1045,174,1068,211,1055,258,1013,286,973,310,883,293])
	_leg(1108,136,1111,101,1041,114,0,[1022,69,1141,63,1150,127,1082,155,1077,114,1024,130])
	_leg(1170,121,1190,90,1245,76,1,[1143,130,1153,80,1252,45,1255,86,1210,96,1183,133])
	_leg(1233,135,1270,121,1301,142,0,[1208,125,1250,91,1316,105,1313,160,1268,145,1256,154])
	_leg(1100,291,1072,337,1018,331,1,[1000,309,1061,312,1081,282,1117,290,1114,361,1009,372])
	_leg(1162,302,1181,339,1231,357,0,[1138,297,1172,299,1220,334,1244,378,1144,383])
	_leg(1229,298,1261,304,1300,291,1,[1203,298,1240,282,1273,293,1313,269,1316,334,1213,331])


func _tick() -> void:
	torso = _mesh(_vertices([1370,177,1443,187,1482,147,1556,106,1596,56,1736,86,1742,353,1578,342,1522,305,1485,278,1469,268,1362,278]))
	_leg(1478,171,1462,126,1418,130,0,[1400,94,1470,92,1495,142,1489,175,1455,184,1445,148,1400,147])
	_leg(1512,134,1517,99,1488,89,1,[1475,72,1540,70,1547,124,1496,159,1488,113,1469,116])
	_leg(1479,267,1452,300,1406,313,1,[1390,291,1438,280,1460,248,1494,265,1456,320,1397,332])
	_leg(1504,296,1495,332,1471,346,0,[1457,340,1486,279,1518,295,1524,338,1461,370])
	_leg(1547,325,1560,351,1587,361,1,[1527,311,1551,309,1609,361,1605,380,1542,370])


func _hulk() -> void:
	torso = _mesh(_vertices([113,594,139,585,166,571,205,541,213,475,298,475,305,545,352,575,367,701,313,739,297,782,204,778,150,719,113,712]))
	head = _hinge(138,650,[21,593,139,585,152,609,146,698,126,713,15,706])
	_leg(181,562,138,536,105,567,0,[69,590,99,483,174,475,208,527,201,542,171,560,153,549,136,580,115,590])
	_leg(313,566,345,526,374,563,1,[303,549,306,514,320,481,362,481,408,558,395,601,340,575])
	_leg(166,724,128,779,124,812,1,[64,825,103,739,149,702,207,727,194,858,69,859])
	_leg(318,727,352,772,363,813,0,[294,738,332,691,399,732,415,850,310,851])


func _acid() -> void:
	torso = _mesh(_vertices([456,559,601,490,654,523,667,573,762,596,790,643,737,693,685,732,603,810,585,753,526,733,456,738]))
	_leg(561,729,566,764,543,789,0,[524,731,565,715,601,736,573,808,511,802])
	_leg(679,566,695,546,735,553,1,[646,522,735,516,750,568,706,590,654,576])
	_leg(723,690,734,731,712,788,1,[675,730,701,688,754,664,786,725,763,811,668,820])
	tail = _hinge(755,651,[733,618,790,600,741,524,806,515,863,566,862,688,811,706,738,681])


func _needle() -> void:
	torso = _mesh(_vertices([78,467,405,452,470,348,636,352,665,396,715,381,752,356,841,333,1006,258,1028,317,1103,326,1258,271,1420,487,1404,605,1250,725,1103,684,1029,701,993,746,860,682,768,670,713,636,665,617,643,663,463,666,414,583,77,538]))
	_leg(681,401,648,288,424,198,0,[399,137,513,119,704,253,714,408,668,417,579,311,477,217,389,235])
	_leg(794,353,789,267,982,107,1,[747,350,731,236,913,72,1027,82,1000,131,837,285,831,364])
	_leg(1066,329,1114,251,1343,193,0,[1012,331,1094,194,1236,120,1379,148,1351,224,1240,211,1096,344])
	_leg(681,607,641,707,422,803,1,[396,780,465,787,566,683,655,602,728,610,673,741,505,871,378,843])
	_leg(794,662,784,743,983,901,0,[742,661,823,656,848,714,943,854,1010,893,991,935,873,910,738,753])
	_leg(1066,684,1107,768,1348,810,1,[1019,677,1087,671,1152,714,1273,789,1386,778,1349,870,1239,884,1051,788])
