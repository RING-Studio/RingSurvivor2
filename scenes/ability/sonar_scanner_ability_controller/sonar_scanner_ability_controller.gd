extends Node
class_name SonarScannerAbilityController

const AoECircleEffect = preload("res://scenes/effects/aoe_circle_effect.gd")

@export var base_cooldown_seconds: float = 18.0
@export var base_radius_m: float = 3.0

var _cooldown_timer: Timer

func _ready():
	_cooldown_timer = Timer.new()
	_cooldown_timer.one_shot = false
	_cooldown_timer.autostart = false
	_cooldown_timer.timeout.connect(_on_cooldown)
	add_child(_cooldown_timer)
	
	GameEvents.ability_upgrade_added.connect(_on_upgrade_added)
	_update_timer()

func _on_upgrade_added(upgrade_id: String, _current: Dictionary):
	if upgrade_id in ["sonar_scanner", "cooling_device", "sonar_range", "sonar_expose_bonus"]:
		_update_timer()

func _get_cooldown_seconds() -> float:
	var lvl = GameManager.current_upgrades.get("sonar_scanner", {}).get("level", 0)
	if lvl <= 0:
		return INF
	var base: float = base_cooldown_seconds
	var cd_lvl = GameManager.current_upgrades.get("cooling_device", {}).get("level", 0)
	var speed_bonus: float = 0.0
	if cd_lvl > 0:
		speed_bonus += UpgradeEffectManager.get_effect("cooling_device", cd_lvl)
	return max(base / (1.0 + speed_bonus), 0.5)

func _get_radius_pixels() -> float:
	var bonus_lvl = GameManager.current_upgrades.get("sonar_range", {}).get("level", 0)
	var radius_m = base_radius_m + UpgradeEffectManager.get_effect("sonar_range", bonus_lvl)
	return radius_m * GlobalFomulaManager.METERS_TO_PIXELS

func _get_duration_seconds() -> float:
	var lvl = GameManager.current_upgrades.get("sonar_scanner", {}).get("level", 0)
	return 4.0 + 0.5 * float(max(lvl, 1))

func _get_damage_bonus() -> float:
	var lvl = GameManager.current_upgrades.get("sonar_scanner", {}).get("level", 0)
	var bonus = 0.10 + 0.03 * float(max(lvl, 1))
	var extra_lvl = GameManager.current_upgrades.get("sonar_expose_bonus", {}).get("level", 0)
	if extra_lvl > 0:
		bonus += UpgradeEffectManager.get_effect("sonar_expose_bonus", extra_lvl)
	return bonus

func _update_timer():
	var interval: float = _get_cooldown_seconds()
	if _cooldown_timer == null:
		return
	if is_inf(interval):
		if not _cooldown_timer.is_stopped():
			_cooldown_timer.stop()
		return
	_cooldown_timer.wait_time = interval
	if _cooldown_timer.is_stopped():
		_cooldown_timer.start()

func _on_cooldown():
	var player = get_tree().get_first_node_in_group("player") as Node2D
	if player == null:
		return
	
	var radius_px: float = _get_radius_pixels()
	var duration: float = _get_duration_seconds()
	var bonus: float = _get_damage_bonus()
	
	var layer = get_tree().get_first_node_in_group("foreground_layer")
	if layer:
		var fx = AoECircleEffect.new()
		fx.global_position = player.global_position
		fx.setup(radius_px, Color(0.2, 0.9, 0.5, 36.0 / 255.0), 0.3)
		layer.add_child(fx)
	
	var until = GameManager.combat_time_msec + int(duration * 1000.0)
	for enemy in HurtboxComponent.targets_in_radius(get_tree(), player.global_position, radius_px):
		enemy.set_meta("sonar_marked_until_msec", until)
		enemy.set_meta("sonar_marked_bonus", bonus)
