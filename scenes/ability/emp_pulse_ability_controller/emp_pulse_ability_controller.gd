extends Node
class_name EmpPulseAbilityController

const AoECircleEffect = preload("res://scenes/effects/aoe_circle_effect.gd")

@export var base_cooldown_seconds: float = 25.0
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
	if upgrade_id in ["emp_pulse", "cooling_device", "emp_duration", "emp_radius"]:
		_update_timer()

func _get_cooldown_seconds() -> float:
	var lvl = GameManager.current_upgrades.get("emp_pulse", {}).get("level", 0)
	if lvl <= 0:
		return INF
	var base: float = base_cooldown_seconds
	var cd_lvl = GameManager.current_upgrades.get("cooling_device", {}).get("level", 0)
	var cooling_device_bonus: float = 0.0
	if cd_lvl > 0:
		cooling_device_bonus += UpgradeEffectManager.get_effect("cooling_device", cd_lvl)
	return max(base / (1.0 + cooling_device_bonus), 0.5)

func _get_duration_seconds() -> float:
	var lvl = GameManager.current_upgrades.get("emp_pulse", {}).get("level", 0)
	var duration = UpgradeEffectManager.get_effect("emp_pulse", max(lvl, 1))
	var bonus_lvl = GameManager.current_upgrades.get("emp_duration", {}).get("level", 0)
	if bonus_lvl > 0:
		duration += UpgradeEffectManager.get_effect("emp_duration", bonus_lvl)
	return duration

func _get_radius_pixels() -> float:
	var bonus_lvl = GameManager.current_upgrades.get("emp_radius", {}).get("level", 0)
	var radius_m = base_radius_m + UpgradeEffectManager.get_effect("emp_radius", bonus_lvl)
	return radius_m * GlobalFomulaManager.METERS_TO_PIXELS

func _update_timer() -> void:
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

func _on_cooldown() -> void:
	var player = get_tree().get_first_node_in_group("player") as Node2D
	if player == null:
		return
	
	var center: Vector2 = player.global_position
	var radius_px: float = _get_radius_pixels()
	var duration: float = _get_duration_seconds()
	
	# Visual: AoECircleEffect blue alpha=48, duration 0.3s
	var layer = get_tree().get_first_node_in_group("foreground_layer")
	if layer:
		var fx = AoECircleEffect.new()
		fx.global_position = center
		fx.setup(radius_px, Color(0.2, 0.4, 1.0, 48.0 / 255.0), 0.3)
		layer.add_child(fx)

	for enemy in HurtboxComponent.targets_in_radius(get_tree(), player.global_position, radius_px, &"ranged_enemy"):
		if enemy.has_method("disable_aiming"):
			enemy.disable_aiming(duration)
