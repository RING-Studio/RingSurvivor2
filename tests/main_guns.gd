extends Node
## --headless --fixed-fps 60 res://tests/main_guns.tscn
## 用真实装配入口和首巡关卡验证弹道。去掉刷怪，固定靶位，保留装填、护甲和物理时钟。
const Loadout = preload("res://demo/loadout.gd")
const Scene = preload("res://scenes/Levels/LevelDesert/LevelDesert.tscn")
const Tank = preload("res://scenes/game_object/tank_enemy/tank_enemy.tscn")
const HEADS := ["mg", "tank_gun", "howitzer", "breacher"]

var _failed := false
var _level: Node
var _player: Node2D
var _draft: Node
var _gun: Node
var _seeded_drafts := 0


func _ready() -> void:
	seed(7088)
	for index in 4:
		var kit := Loadout.new()
		kit.preset(index)
		_check(kit.deploy(), "出击失败 %d" % index)
		_level = Scene.instantiate()
		_level.get_node("EnemyManager").process_mode = Node.PROCESS_MODE_DISABLED
		add_child(_level)
		await _frames(8)
		_player = _level.get_node("Entities/Player")
		_draft = _level.get_node("UpgradeManager")
		_gun = _player.get_node("Abilities/" + ["MachineGun", "TankGun", "Howitzer", "Howitzer"][index] + "AbilityController")
		_check_draft(HEADS[index])
		match index:
			0: await _machine_gun()
			1: await _tank_gun()
			2: await _howitzer()
			3: await _breacher()
		_level.queue_free()
		await _frames(5)
	print("[main_guns] ", "FAIL" if _failed else "PASS", " drafts=", _seeded_drafts)
	get_tree().quit(1 if _failed else 0)


func _check_draft(head: String) -> void:
	var parts := GameManager.get_brought_in_accessories()
	for grade in _draft.active_pools.values():
		for choice in grade.items:
			var entry: Dictionary = _draft.upgrade_database[choice.item]
			_check(entry.exclusive_for not in HEADS or entry.exclusive_for == head, "混入其他主炮 " + entry.id)
			_check(entry.exclusive_for != "external_missile" or "external_missile" in parts, "未装配时不抽导弹衍生")
			if entry.exclusive_for == head:
				_check(AbilityUpgradeData.get_icon(entry.id) != null, "专属图标 " + entry.id)
			if head in ["howitzer", "breacher"]:
				_check(entry.id not in ["penetration", "shock_fragment", "long_barrel", "tandem_heat"], "定点爆破不抽弹体穿透")
	for _i in 80:
		var lv := 2 + _i % 20
		_draft.experience_manager.current_level = lv
		var ids: Array[String] = []
		var linked := false
		for entry in _draft.pick_upgrades():
			_check(entry.id not in ids, "同一组抽卡重复 " + entry.id)
			ids.append(entry.id)
			linked = linked or entry.exclusive_for == head or entry.id in parts or entry.exclusive_for in parts
		_check(ids.size() == 3 and linked, "每轮必有一项匹配当前配装 " + str(ids))
		var first: Dictionary = _draft.upgrade_database[ids[0]]
		_check((first.exclusive_for == head) == (lv % 2 == 0), "主炮和配件轮流优先")
		_seeded_drafts += 1


func _machine_gun() -> void:
	var heavy := _target(70, 0, 45, 0.8)
	await _frames(18)
	_check(_loss(heavy) == 1, "20mm机炮对45mm重甲只伤未覆甲区 %s" % _loss(heavy))
	_check(heavy.get_node("HurtboxComponent")._last_armor_tag == "未穿", "显示未穿")
	_draft.apply_upgrade("mg_heavy_round")
	_check(_gun.base_damage == 5 and _gun.get_node("Timer").wait_time > 0.2, "机炮重弹伤害上升、射速降低")
	_gun.get_node("Timer").stop()
	await _accessories(heavy)


func _accessories(enemy: Node2D) -> void:
	enemy.position = _player.global_position + Vector2(33, 0)
	var handler := WeaponUpgradeHandler.instance
	_draft.apply_upgrade("scrap_collector")
	var hp := _player.get_node("HealthComponent")
	hp.current_health = 40.0
	for i in 200:
		handler.on_enemy_killed(null)
	_check(hp.current_health == 42.0, "废料回收器同一波最多触发一次")
	_draft.apply_upgrade("shock_core")
	handler.on_weapon_hit(enemy)
	var motion := enemy.get_node("VelocityComponent")
	_check(motion._slow_expiry.has(0.5), "震荡芯体让敌人减速")
	await _frames(4)
	for id in ["thunder_coil", "sonar_scanner", "overwatch_uav"]:
		_draft.apply_upgrade(id)
	await get_tree().process_frame
	var loss := _loss(enemy)
	_player.get_node("Abilities/ThunderCoilAbilityController")._on_cooldown()
	_player.get_node("Abilities/SonarScannerAbilityController")._on_cooldown()
	await _frames(4)
	_check(_loss(enemy) > loss, "线圈命中近处目标")
	_check(enemy.has_meta("sonar_marked_until_msec"), "声呐能标记附近敌人")
	loss = _loss(enemy)
	await get_tree().process_frame
	_player.get_node("Abilities/OverwatchUavAbilityController")._apply_bomb(enemy.global_position)
	await _frames(4)
	_check(_loss(enemy) > loss, "无人机投弹命中爆心目标")


func _tank_gun() -> void:
	var targets := [_target(52), _target(93), _target(162, 0, 45, 0.8), _target(213)]
	await _frames(20)
	_check(_loss(targets[0]) == 24 and _loss(targets[1]) == 24, "高速炮弹穿越前两靶")
	_check(_loss(targets[2]) == 14 and _loss(targets[3]) == 0, "击穿第三靶后停止")
	_check(targets[2].get_node("HurtboxComponent")._last_armor_tag == "击穿", "显示击穿")
	_draft.apply_upgrade("tank_gun_penetration")
	_draft.apply_upgrade("tank_gun_depth")
	await _frames(65)
	_check(_loss(targets[2]) > 28 and _loss(targets[3]) > 0, "穿深增加硬攻，升级后贯穿第四靶")


func _howitzer() -> void:
	var front := _target(52)
	var center := _target(220)
	var side := _target(220, -35)
	var opposite := _target(220, 34)
	await _frames(16)
	_check(_loss(front) == 0 and _loss(center) == 0 and _loss(side) == 0, "曲射穿过前排且延迟落地")
	center.position.y += 120
	await _frames(36)
	_check(_loss(front) == 0 and _loss(center) == 0, "锁定落点不追踪离场目标")
	_check(_loss(side) == 28 and _loss(opposite) == 28, "曲射定点范围伤害")
	var old: float = _gun.get_node("Timer").wait_time
	_draft.apply_upgrade("howitzer_radius")
	_draft.apply_upgrade("howitzer_reload")
	_check(_gun.explosion_radius_m == 4.0 and _gun.get_node("Timer").wait_time < old, "榴弹炮半径和装填")


func _breacher() -> void:
	var rear := _target(158)
	await _frames(35)
	_check(_loss(rear) == 0 and _gun.get_node("Timer").is_stopped(), "破障炮射程外保留装填")
	var armor := _target(63, 0, 100, 0.8)
	var flank := _target(63, 37)
	await _frames(18)
	_check(_loss(rear) == 0 and _loss(flank) == 49 and _loss(armor) == 9, "近身高威力范围伤害随覆甲衰减")
	_draft.apply_upgrade("breacher_liner")
	_draft.apply_upgrade("breacher_radius")
	_draft.apply_upgrade("breacher_ram")
	var old: float = _gun.get_node("Timer").wait_time
	_check(is_equal_approx(old, 60.0 / 22.0), "破障炮需要较长的装填窗口")
	_player.velocity_component.current_speed = 60.0
	_gun._update_timer_interval()
	_check(_gun.explosion_radius_m == 3.5 and _gun.get_node("Timer").wait_time < old, "破片套和冲锋装填")
	_player.velocity_component.current_speed = 0.0
	await _frames(165)
	_check(armor.get_node("HurtboxComponent")._last_armor_tag == "击穿" and _loss(armor) > 30, "聚能衬层改变击穿结果")


func _target(x: float, y: float = 0, thickness: int = 0, cover: float = 0.0) -> Node2D:
	var enemy := Tank.instantiate()
	enemy.position = _player.global_position + Vector2(x, y)
	enemy.collision_layer = 0
	enemy.collision_mask = 0
	_level.add_child(enemy)
	enemy.set_process(false)
	enemy.initialize_enemy({"armor_thickness": thickness, "armor_coverage": cover, "max_health": 5000})
	return enemy


func _loss(enemy: Node2D) -> int:
	return int(5000.0 - enemy.get_node("HealthComponent").current_health)


func _frames(count: int) -> void:
	for i in count:
		await get_tree().physics_frame


func _check(ok: bool, message: String) -> void:
	if not ok:
		push_error(message)
		_failed = true
