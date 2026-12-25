extends Node
## godot --headless --fixed-fps 60 res://tests/upgrade_values.tscn

const Card = preload("res://scenes/ui/ability_upgrade_card.gd")

var _card = Card.new()
var _failed: bool = false
var _cases: int = 0
var _cooldowns: int = 0


func _ready() -> void:
	var saved: Dictionary = GameManager.current_upgrades
	GameManager.current_upgrades = {}
	_check_all_levels()
	_check_display()
	_check_cooldowns()
	GameManager.current_upgrades = saved
	_card.free()
	await _check_draft()
	if not _failed:
		print("[upgrade_values] PASS %d cards, %d previews, %d cooldown checks" % [
			AbilityUpgradeData.entries.size(), _cases, _cooldowns
		])
	get_tree().quit(1 if _failed else 0)


func _check_all_levels() -> void:
	var highlighted: RegEx = RegEx.create_from_string("\\[color=#[0-9a-fA-F]+\\]([^\\[]+)\\[/color\\]")
	for entry: Dictionary in AbilityUpgradeData.entries:
		var id: String = entry.id
		var max_level: int = entry.max_level
		# 无等级上限的强化抽查前十级。
		if max_level < 0:
			max_level = 10
		for level: int in range(1, max_level + 1):
			var text: String = _card._process_description_placeholders(entry.description, id, level)
			var tokens: Array[RegExMatch] = highlighted.search_all(text)
			var label: String = "%s lv%d %s" % [id, level, text]
			_check(tokens.size() == entry.description.count("{") and not text.contains("{"), label)
			for token: RegExMatch in tokens:
				var value: String = token.get_string(1).trim_suffix("%")
				_check(value.is_valid_float() and is_finite(float(value)) and float(value) > 0.0, label)
			_cases += 1


func _check_display() -> void:
	_expect("mobility_servos", 1, ["转向响应 +12%", "倒车速度 +8%"])
	_expect("mobility_servos", 5, ["转向响应 +60%", "倒车速度 +40%"])
	_expect("long_barrel", 3, ["穿透 +3", "伤害 -15%", "射速 +30%"])
	_expect("extra_ammo_rack", 2, ["耐久 -10", "装填速度 +20%", "射速 +20%"])
	_expect("sap_round", 2, ["伤害 +20%", "暴击伤害 +60%"])
	_expect("tandem_heat", 2, ["穿透 +2", "穿甲倍率 +40%"])
	_expect("mg_programmed", 3, ["伤害 +60%", "射速 +30%"])
	_expect("mine", 1, ["3米", "5点伤害", "3秒", "部署上限：15"])
	_expect("mine_range", 1, ["1.5米"])
	_expect("shock_core", 1, ["0.4秒"])
	_expect("uav_bomb_rate", 1, ["0.15秒"])
	_expect("heat_sink", 1, ["-5", "+0.5%"])
	_expect("breach_equip", 1, ["×0.5%"])
	_expect("repair_kit", 9, ["每4秒"])
	_expect("fire_suppression", 2, ["+10*N%"])
	_expect("overdrive_trigger", 1, ["射速 +7%", "伤害 +7%"])
	_expect("shield_emitter", 2, ["50点伤害", "持续：8秒", "冷却：45秒"])
	_expect("med_spray", 1, ["每秒回复2点", "持续 4 秒", "范围：2米", "冷却：26秒"])
	_expect("jammer_radius", 1, ["+0.5米"])
	_expect("jammer_field", 1, ["范围：3米", "持续：3.5秒"])
	GameManager.current_upgrades = {"jammer_radius": {"level": 2}, "mine_range": {"level": 1}}
	_expect("jammer_field", 2, ["范围：4米"])
	_expect("mine", 2, ["4.5米", "10点伤害"])
	GameManager.current_upgrades = {}


func _expect(id: String, level: int, snippets: Array) -> void:
	var entry: Dictionary = AbilityUpgradeData.get_entry(id)
	var text: String = _card._process_description_placeholders(entry.description, id, level)
	var plain: String = RegEx.create_from_string("\\[[^\\]]+\\]").sub(text, "", true)
	for snippet: String in snippets:
		_check(plain.contains(snippet), "%s lv%d expected '%s' got '%s'" % [id, level, snippet, plain])


func _check_cooldowns() -> void:
	# 仅实例化控制器，不进入场景树，不触发武器、计时器或刷怪。
	for id: String in Card.BASE_COOLDOWN_SECONDS:
		var path: String = "res://scenes/ability/%s_ability_controller/%s_ability_controller.tscn" % [id, id]
		var controller: Node = load(path).instantiate()
		var entry: Dictionary = AbilityUpgradeData.get_entry(id)
		for level: int in [1, entry.max_level]:
			GameManager.current_upgrades = {id: {"level": level}}
			if level > 1:
				for modifier: String in ["cooling_device", "flare_cooldown", "laser_overheat_cut", "fuel_efficiency"]:
					GameManager.current_upgrades[modifier] = {"level": 1}
			var expected: float = controller._get_cooldown_seconds()
			_expect(id, level, ["冷却：%s秒" % String.num(expected, 2).trim_suffix(".0")])
			_cooldowns += 1
		controller.free()


func _check(ok: bool, message: String) -> void:
	if not ok:
		push_error(message)
		_failed = true


func _check_draft() -> void:
	GameManager.current_mission_id = "recon_patrol"
	var level: Node = load("res://scenes/Levels/LevelDesert/LevelDesert.tscn").instantiate()
	level.get_node("EnemyManager").process_mode = Node.PROCESS_MODE_DISABLED
	add_child(level)
	await get_tree().process_frame
	var draft: Node = level.get_node("UpgradeManager")
	var xp: Node = level.get_node("ExperienceManager")
	var seen_direction: bool = false
	seed(92)
	for lv in range(2, 6):
		xp.current_level = lv
		for _round in 50:
			var ids: Array = []
			for option: Dictionary in draft.pick_upgrades():
				_check(not ids.has(option.id), "同一次升级出现重复选择")
				ids.append(option.id)
				if option.prefix == "fire_direction":
					_check(lv >= 5, "首巡不应提前替换自动瞄准")
					seen_direction = true
			_check(ids.size() == 3, "缺少升级选项")
	_check(seen_direction, "5 级应恢复可选瞄准流派")
	xp.current_level = 1
	_check(xp.target_experience == 3, "首巡经验需求")
	GameManager.roll_points = 1
	xp.increment_experience(3)
	var screen: Node = draft.get_child(draft.get_child_count() - 1)
	await get_tree().create_timer(0.9).timeout
	_key(KEY_R)
	await get_tree().create_timer(0.8).timeout
	_check(screen.card_container.get_child_count() == 3 and GameManager.roll_points == 0, "刷新一次扣一点并替换三张卡")
	# 实际界面上选第三张，动画结束前补按第二张不得连选。
	var expected: String = screen.current_upgrades[2].id
	_key(KEY_3)
	_key(KEY_2)
	await get_tree().create_timer(1.0).timeout
	_check(GameManager.current_upgrades.get(expected, {}).get("level", 0) == 1 and GameManager.roll_points == 1, "键盘选择只生效一次")
	_check(not get_tree().paused, "选卡后恢复战斗")
	# 破障开局再选同一配件应从带入等级升级，且只能有一个局内条目。
	GameManager.unlocked_parts["配件"].append("breach_equip")
	GameManager.equip_part(0, "配件", "breach_equip")
	GameManager.set_accessory_level(0, "breach_equip", 1)
	draft.start_session()
	draft.apply_upgrade("breach_equip")
	var car = level.get_node("Entities/Player")
	_check(car.breach_equip_level == 2 and draft.session_equipped_accessories.count("breach_equip") == 1, "带入破障升二级")
	var hc: Node = car.health_component
	hc.current_health = 50
	level.patrol_kills = 59
	_key(KEY_SPACE)
	await get_tree().process_frame
	_check(hc.current_health == 50 and not level.patrol_repaired, "未达标不可用")
	level.patrol_kills = 60
	get_tree().paused = true
	_key(KEY_SPACE)
	await get_tree().process_frame
	_check(hc.current_health == 50 and not level.patrol_repaired, "暂停不消耗抢修")
	get_tree().paused = false
	_key(KEY_SPACE)
	await get_tree().process_frame
	_key(KEY_SPACE)
	await get_tree().process_frame
	_check(hc.current_health == 75 and level.patrol_repaired, "60 击杀后的 25 点抢修仅一次")
	level.queue_free()
	await get_tree().process_frame
	OS.delay_msec(120)


func _key(code: Key) -> void:
	var event: InputEventKey = InputEventKey.new()
	event.keycode = code
	event.pressed = true
	Input.parse_input_event(event)
	var release: InputEventKey = event.duplicate()
	release.pressed = false
	Input.parse_input_event(release)
