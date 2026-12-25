extends "res://scenes/ability/cannon_controller.gd"
class_name TankGunAbilityController

var penetration_capacity: int = 2
const Missile = preload("res://scenes/ability/external_missile_ability/missile.tscn")


func _recalculate_all_attributes(upgrades: Dictionary) -> void:
	_depth_bonus = int(_effect(upgrades, "tank_gun_depth"))
	penetration_capacity = 2 + int(ammo.pierce) + int(_effect(upgrades, "tank_gun_penetration"))
	if WeaponUpgradeHandler.instance:
		penetration_capacity = WeaponUpgradeHandler.instance.get_penetration_modifier(penetration_capacity)


func _choose_target(origin: Vector2, candidates: Array[Node2D]) -> Node2D:
	# 兼顾穿甲、贯穿与自保。远处的一只重甲不能一直吸走炮口。
	var best: Node2D
	var score := INF
	for enemy in candidates:
		var line := origin.direction_to(enemy.global_position)
		var cost := origin.distance_to(enemy.global_position) + 152.0 * _turn_cost(line)
		if ammo.id == "guided" and ExternalMissile.swift(enemy):
			cost -= _range_px + 180.0
		if "armor_thickness" in enemy and enemy.armor_thickness > 20:
			cost -= 115.0
		var through := 0
		for other in candidates:
			if other == enemy:
				continue
			var offset := other.global_position - origin
			if offset.dot(line) > 0 and absf(offset.cross(line)) < 12.0:
				through += 1
				if through >= penetration_capacity:
					break
		if ammo.id in ["ap","apfsds"]:
			cost -= 57.0 * through
		if line.dot(_player.velocity) > 30.0:
			cost -= 45.0
		if cost < score:
			score = cost
			best = enemy
	return best


func _launch(origin: Vector2, direction: Vector2, _distance: float, velocity: float, damage: float) -> void:
	if ammo.id == "guided":
		var missile = Missile.instantiate()
		var layer := get_tree().get_first_node_in_group("foreground_layer") as Node2D
		missile.position = layer.to_local(_mount.muzzle() if _mount else origin)
		missile.speed_pixels_per_second = velocity
		missile.ammo = ammo
		missile.depth_bonus = _depth_bonus
		layer.add_child(missile)
		missile.setup(_locked, damage, ammo.radius * GlobalFomulaManager.METERS_TO_PIXELS)
		missile.global_rotation = direction.angle()
		if _feedback:
			missile.detonated.connect(_feedback.blast)
		return
	var shell := shell_scene.instantiate() as TankGunShell
	shell.position = origin
	shell.ammo = ammo
	shell.speed_pixels_per_second = velocity
	if WeaponUpgradeHandler.instance:
		shell.lifetime_seconds *= WeaponUpgradeHandler.instance.get_bullet_lifetime_modifier()
	if _feedback:
		shell.struck.connect(_feedback.impact)
		shell.detonated.connect(_feedback.blast)
	shell.setup(direction, damage, penetration_capacity, _depth_bonus)
	get_tree().get_first_node_in_group("foreground_layer").add_child(shell)
