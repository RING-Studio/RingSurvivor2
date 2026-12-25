extends Node
## godot --headless --fixed-fps 30 res://tests/machine_gun.tscn
## 以 --fixed-fps 60 重跑，同一只近身甲虫应同样受到十次伤害。
## 图形模式附加 -- --capture 可在 user:// 中保存开火帧和命中帧。

var _failed: bool = false
var _hits: int = 0


func _ready() -> void:
	GameManager.current_mission_id = "recon_patrol"
	var level: Node = load("res://scenes/Levels/LevelDesert/LevelDesert.tscn").instantiate()
	level.get_node("EnemyManager").process_mode = Node.PROCESS_MODE_DISABLED
	add_child(level)
	await _frames(10)
	var player: Node2D = level.get_node("Entities/Player")
	var gun: MachineGunAbilityController = player.get_node_or_null("Abilities/MachineGunAbilityController")
	if not gun:
		push_error("未找到初始配装机炮")
		get_tree().quit(1)
		return
	var timer: Timer = gun.get_node("Timer")
	var handler: WeaponUpgradeHandler = WeaponUpgradeHandler.instance
	_check(level.get_node("UpgradeManager").upgrade_screen_scene != null, "升级界面应可实例化")
	var lost_target: Node2D = Node2D.new()
	handler._apply_bleed_stacks(lost_target, 1)
	lost_target.free()
	handler._process_bleed_ticks(1.1)
	_check(handler._bleed_stacks.is_empty(), "敌人死亡后清掉残留流血效果")
	var stamp: int = GameManager.combat_time_msec
	get_tree().paused = true
	await _frames(8)
	_check(GameManager.combat_time_msec == stamp, "暂停时战斗时钟冻结")
	get_tree().paused = false
	timer.stop()
	_check(is_equal_approx(timer.wait_time, 0.2), "初始射速 300 发/分")
	_check_salvo(gun, {"windmill": 1}, 3)
	_check_salvo(gun, {"spread_shot": 2}, 3)
	_check_salvo(gun, {"windmill": 1, "windmill_spread": 2, "spread_shot": 3}, 8)

	_levels({"crit_rate": 2, "crit_conversion": 1, "damage_bonus": 2})
	var global_rate: float = GameManager.get_global_crit_rate()
	var rate: float = handler.get_crit_rate_modifier(global_rate)
	_check(is_equal_approx(rate, 0.06), "两级暴击只加一次")
	_check(is_equal_approx(handler.get_crit_damage_modifier(2.0, rate - global_rate), 2.06), "暴击转换")
	_check(is_equal_approx(gun._compute_bullet_damage(), GameManager.get_player_base_damage() * 1.10), "全局伤害")

	_levels({"chain_fire": 1, "burst_fire": 1})
	handler.chain_fire_timer.stop()
	handler.burst_fire_timer.stop()
	handler.on_weapon_fire()
	handler.on_weapon_critical(null)
	await _frames(3)
	_check(is_equal_approx(timer.wait_time, 0.2 / 1.02), "连射和爆射逐层加速")
	handler._on_chain_fire_timeout()
	handler._on_burst_fire_timeout()
	await _frames(3)
	_check(is_equal_approx(timer.wait_time, 0.2 / 0.95), "叠层消退后恢复")
	_levels({})
	handler.apply_temporary_fire_rate_bonus(0.25, 0.15)
	await _frames(3)
	_check(is_equal_approx(timer.wait_time, 0.16), "临时射速")
	await _frames(15)
	_check(is_equal_approx(timer.wait_time, 0.2), "临时射速到期")
	timer.start()
	await _frames(6)
	var progress: float = timer.time_left / timer.wait_time
	_levels({"rapid_fire": 1})
	_check(progress > 0.0 and progress < 1.0 and is_equal_approx(timer.time_left / timer.wait_time, progress),
		"装填中途加速时保留已完成的比例")
	timer.stop()
	_levels({})

	# 甲虫受击圆心上移 5px。16.67px 落在旧 30 FPS 的第 0、1 帧之间，两端都不重叠。
	var target: SandScarab = load("res://scenes/game_object/sand_scarab/sand_scarab.tscn").instantiate()
	target.position = player.global_position + Vector2(1000.0 / 60.0, 5.0)
	target.collision_layer = 0
	target.collision_mask = 0
	level.add_child(target)
	target.set_process(false)
	var hp: HealthComponent = target.get_node("HealthComponent")
	hp.max_health = 5000
	hp.current_health = hp.max_health
	hp.health_decreased.connect(func(): _hits += 1)
	timer.start()
	await _frames(125)
	timer.stop()
	_check(_hits == 10, "连续射击 2 秒命中 10 次，实测 %d" % _hits)
	var per_hit: int = GlobalFomulaManager.calculate_damage(GameManager.get_player_base_damage(),
		GameManager.get_player_hard_attack_multiplier_percent(), GameManager.get_player_soft_attack_multiplier_percent(),
		GameManager.get_player_hard_attack_depth_mm(), int(target.armor_thickness), target.armorCoverage,
		0.0)  # 沙漠圣甲虫没有硬攻伤害减免。
	_check(is_equal_approx(hp.max_health - hp.current_health, per_hit * 10.0), "每次命中恰好一次实际伤害")
	var close_hits: int = _hits
	if OS.get_cmdline_user_args().has("--capture") and DisplayServer.get_name() != "headless":
		target.position = player.global_position + Vector2(120.0, 5.0)
		await _frames(4)
		gun._fire_shot(player.global_position, Vector2.RIGHT)
		_check(gun._feedback != null and gun._feedback._flash_left > 0.0, "发射后显示炮口闪焰")
		await _capture("muzzle")
		for i: int in range(20):
			await get_tree().physics_frame
			if _hits > close_hits:
				break
		_check(_hits == close_hits + 1 and gun._feedback != null and not gun._feedback._sparks.is_empty(),
			"可见目标命中后显示火星")
		await _capture("impact")
	level.queue_free()
	await _frames(4)
	print("[machine_gun] ", "FAIL" if _failed else "PASS", " close_hits=", close_hits)
	get_tree().quit(1 if _failed else 0)


func _levels(levels: Dictionary) -> void:
	GameManager.current_upgrades.clear()
	for id: String in levels:
		GameManager.current_upgrades[id] = {"level": levels[id]}
	GameEvents.emit_ability_upgrade_added("crit_rate", GameManager.current_upgrades)


func _check_salvo(gun: MachineGunAbilityController, levels: Dictionary, expected: int) -> void:
	_levels(levels)
	gun._fire_shot(Vector2.ZERO, Vector2.RIGHT)
	var count: int = 0
	for bullet: Node in get_tree().get_first_node_in_group("foreground_layer").get_children():
		if bullet is MachineGunAbility:
			count += 1
			bullet.free()
	_check(count == expected, "%s 应有 %d 条弹道，实测 %d" % [levels, expected, count])


func _frames(count: int) -> void:
	for i: int in range(count):
		await get_tree().physics_frame


func _capture(label: String) -> void:
	await RenderingServer.frame_post_draw
	var error: Error = get_viewport().get_texture().get_image().save_png("user://gun_%s.png" % label)
	_check(error == OK, "截图写入 %s" % label)


func _check(ok: bool, message: String) -> void:
	if not ok:
		_failed = true
		push_error(message)
