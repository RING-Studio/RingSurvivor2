extends "res://scenes/ability/cannon_controller.gd"
class_name HowitzerAbilityController

const INDIRECT_RADIUS_M := 3.5
var explosion_radius_m: float = INDIRECT_RADIUS_M
var direct: bool = false


func _recalculate_all_attributes(upgrades: Dictionary) -> void:
	direct = _weapon_id == "breacher"
	if direct:
		_charge_bonus = _effect(upgrades, "breacher_ram")
		_depth_bonus = int(_effect(upgrades, "breacher_liner"))
		explosion_radius_m = ammo.radius + _effect(upgrades, "breacher_radius")
	else:
		_reload_bonus = _effect(upgrades, "howitzer_reload")
		explosion_radius_m = ammo.radius + _effect(upgrades, "howitzer_radius")


func _choose_target(origin: Vector2, candidates: Array[Node2D]) -> Node2D:
	# 破障弹优先处理近身威胁。曲射弹飞越前排，优先砸向最密的一团。
	var best: Node2D
	var score := -INF
	var radius := explosion_radius_m * GlobalFomulaManager.METERS_TO_PIXELS
	# 在预计落弹时刻统计聚集度，给即将与本车相交的虫群更高优先级。
	# 发射后不再更新目标，改变方向仍能使炮弹落空。
	var forecasts := PackedVector2Array()
	if not direct:
		for other in candidates:
			var t := _flight_time(origin.distance_to(other.global_position), shell_speed)
			forecasts.append(other.global_position + other.velocity * t if other is CharacterBody2D else other.global_position)
	for enemy in candidates:
		var point := enemy.global_position
		var weight := -point.distance_squared_to(origin) / (_range_px * _range_px)
		weight -= _turn_cost(point-origin) * (1.5 if direct else 0.8)
		if direct and point.distance_squared_to(origin) > _range_px * _range_px:
			weight -= 2.0
		if not direct and ammo.id != "he" and "armor_thickness" in enemy and enemy.armor_thickness > 20:
			weight += 2.5
		if not direct:
			var time := _flight_time(origin.distance_to(point), shell_speed)
			if enemy is CharacterBody2D:
				point += enemy.velocity * time * 0.65
			for forecast in forecasts:
				if point.distance_squared_to(forecast) <= radius * radius:
					weight += 1.0
			var separation := point.distance_to(origin + _player.velocity * time)
			weight += 1.4 * clampf(1.0 - separation / 130.0, 0.0, 1.0)
		if weight > score:
			score = weight
			best = enemy
	return best


func _flight_time(distance: float, velocity: float) -> float:
	return maxf(0.06, distance / velocity) if direct else 0.32 + distance / velocity


func _launch(origin: Vector2, direction: Vector2, distance: float, velocity: float, damage: float) -> void:
	var shell := shell_scene.instantiate() as HowitzerShell
	shell.position = origin
	shell.ammo = ammo
	if direct:
		var obstruction := Cover.intercept(get_tree(),origin,origin + direction * distance,Shell.depth_mm(ammo,_depth_bonus))
		if obstruction != Vector2.INF:
			distance = origin.distance_to(obstruction)
	shell.setup(direction * distance, _flight_time(distance, velocity),
		explosion_radius_m * GlobalFomulaManager.METERS_TO_PIXELS, damage, direct, _depth_bonus)
	if _feedback:
		shell.detonated.connect(_feedback.blast)
	get_tree().get_first_node_in_group("foreground_layer").add_child(shell)
