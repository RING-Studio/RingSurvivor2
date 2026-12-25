extends SceneTree
## 使用 ../qa/ 下的空 APPDATA，--headless --fixed-fps 60 --script res://tests/workshop.gd
## 从工坊按钮装车，读取正式巡逻关卡的控制器、升级池和下次出击图纸。
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _process(_delta: float) -> bool:
	if Engine.get_process_frames() > 300:
		push_error("工坊测试未能完成场景切换")
		quit(3)
	return false


func _check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)


func _catalog(kit) -> void:
	var entries := root.get_node("AbilityUpgradeData")
	var ids := {}
	for section in kit.PARTS.size():
		for id in kit.PARTS[section]:
			_check(not ids.has(id) and kit.category(id) == section, "配件分类或重复 " + id)
			ids[id] = true
			var entry: Dictionary = entries.get_entry(id)
			_check(entry.upgrade_type == "accessory" and entries.get_icon(id) != null, "配件元数据 " + id)
			var cap: int = kit.max_level(id)
			_check(cap == mini(3, entry.max_level) and cap > 0, "预升级上限 " + id)
			var base: int = kit.price(id, 1)
			_check(base in [100, 200, 400, 600], "初始价格 " + id)
			for rank in range(1, cap + 1):
				_check(kit.price(id, rank) == base + (rank - 1) * base / 2, "预升级价格 " + id)
	_check(ids.size() == 41 and ids.has("external_missile") and not kit.GUNS.has("missile"), "试玩配件范围")
	for i in 4:
		kit.preset(i)
		var plan: Dictionary = kit.as_config()
		kit.restore(plan)
		_check(kit.gun == i and kit.total() <= kit.BUDGET and kit.as_config() == plan, "预设 %d" % i)
		plan["弹种"] = "ap"
		kit.restore(plan)
		if i == 3:
			plan["弹种"] = "heat"
		_check(kit.as_config() == plan, "旧 AP 图纸仅为破障炮迁移弹种 %d" % i)
		kit.restore(plan)
		_check(kit.as_config() == plan, "图纸重新保存后弹种保持 %d" % i)
	kit.preset(2)
	var locked: Dictionary = kit.as_config()
	locked["弹种"] = "heat"
	kit.restore(locked)
	_check(kit.shell == "he", "榴弹炮不能经旧图纸提前装填 HEAT")
	kit.restore({"车辆类型": "tank", "主武器类型": "missile", "装甲类型": "light_material",
		"配件": ["mine", "mine", "retired_module", 123, "spall_liner", "breach_equip", "era_block", "smoke_grenade"],
		"配件等级": {"mine": 99, "spall_liner": 2, "breach_equip": -5, "era_block": "bad"}})
	_check(kit.hull == 3 and kit.gun == 0 and kit.armor == 1, "不兼容的炮甲")
	_check(kit.slots == ["mine", "spall_liner", "breach_equip", "era_block"] and kit.levels == [3, 1, 1, 1], "旧图纸去重、限位及等级修正")
	kit.slots = ["auto_turret", "emp_pulse", "", ""]
	_check(not kit.deploy(), "超预算出击")
	kit.restore(kit.as_config())
	_check(kit.total() <= kit.BUDGET and kit.hull == 1, "超预算图纸回退")


func _build(shop: Node) -> void:
	shop.fields.preset3.pressed.emit()
	_check(shop.fields.armor0.disabled, "坦克不可装轻型材料")
	shop.fields.hull0.pressed.emit()
	_check(shop.kit.gun == 0 and shop.kit.as_config()["装甲类型"] == null, "公务车切换炮甲")
	for i in 3:
		_check(shop.fields["gun%d" % (i+1)].disabled and shop.fields["armor%d" % i].disabled, "公务车禁用炮甲")
	for field in ["preset3", "slot0", "plus", "apply", "slot1", "plus", "apply", "slot2", "tab0"]:
		shop.fields[field].pressed.emit()
	_check(shop.fields.breach_equip.disabled and shop.fields.mobility_servos.disabled, "同车配件去重")
	for field in ["tab2", "mine", "plus", "apply", "slot3", "tab2", "auto_turret"]:
		shop.fields[field].pressed.emit()
	_check(shop.fields.apply.disabled, "工坊应拒绝超预算装配")
	for field in ["tab1", "addon_armor", "apply"]:
		shop.fields[field].pressed.emit()
	_check(shop.kit.total() == 650 and not shop.fields.launch.disabled, "实际配件价格")
	_check(not shop.fields.has("round_ap") and shop.fields.has("round_heat") and shop.fields.round_rocket.disabled, "破障炮移除 AP，火箭增程弹仍锁定")
	if shop.fields.has("round_heat"):
		_check(not shop.fields.round_heat.disabled and "破甲弹头" in shop.fields.round_heat.text, "工坊初始可选 HEAT 破甲弹头")
		shop.fields.round_heat.pressed.emit()
		_check(shop.kit.shell == "heat", "工坊选择 HEAT")


func _pool(manager: Node) -> Array:
	var ids := []
	for pool in manager.active_pools.values():
		for item in pool.items:
			ids.append(item.item)
	return ids


func _run() -> void:
	var qa := ProjectSettings.globalize_path("res://").path_join("../qa").simplify_path()
	if not OS.get_user_data_dir().replace("\\", "/").begins_with(qa + "/") or FileAccess.file_exists("user://water_demo.cfg"):
		push_error("需要 qa 下的空存档目录")
		quit(2)
		return
	seed(211)
	var gm := root.get_node("GameManager")
	_catalog(load("res://demo/loadout.gd").new())
	gm.set_meta("water_page", "prepare")
	change_scene_to_file("res://demo/demo.tscn")
	await scene_changed
	var shop: Node = current_scene.sheet
	_build(shop)
	var plan: Dictionary = shop.kit.as_config()
	var stats: Dictionary = shop.kit.stats()
	shop.fields.launch.pressed.emit()
	_check(current_scene.page == "missions" and current_scene.sheet.fields.size() == 5, "保存并选关")
	current_scene.sheet.fields.patrol.pressed.emit()
	for tick in 12: await process_frame
	_check(current_scene.page == "story", "第三关试泵开场")
	var key := InputEventKey.new()
	key.keycode = KEY_ESCAPE
	key.pressed = true
	Input.parse_input_event(key)
	await scene_changed
	for i in 6:
		await process_frame
	var player := current_scene.get_node("Entities/Player")
	var manager := current_scene.get_node("UpgradeManager")
	_check(gm.get_vehicle_config(3) == plan and gm.current_vehicle == 3, "部署图纸")
	_check(player.breach_equip_level == 2 and player.mobility_servos_level == 2, "带入破障、转向等级")
	_check(player.health_component.max_health == stats.hp and roundi(rad_to_deg(player.rotation_speed)) == stats.turn, "工坊预览与实际属性")
	_check(player._impact.armor_mm == stats.armor_mm and player._impact.mass_kg == stats.mass_kg, "工坊与碰撞组件的甲厚、车重")
	_check(player.abilities.get_node("HowitzerAbilityController")._weapon_id == "breacher", "主炮控制器")
	var mine: Node = player.abilities.get_node("MineAbilityController")
	_check(mine._get_base_damage() == 10, "地雷二级伤害")
	var objectives: Array[String] = []
	var free: Dictionary = gm._build_settlement("defeat",objectives)
	_check(free.total_upgrade_energy_raw == 0, "配给的四件预升级配件不可回收为研究经费")
	var ammo = load("res://demo/ammunition.gd")
	for gun in 4:
		_check(ammo.allowed(gun,1).size() == 2 and ammo.allowed(gun,4).size() == 2 and ammo.allowed(gun,5).size() == 3 and ammo.allowed(gun,10) == ammo.BOX[gun], "阶段补给 " + str(gun))
	_check(ammo.allowed(3,1) == ["he","heat"] and ammo.allowed(3,5) == ["he","heat","rocket"], "破障炮弹药顺序")
	_check(ammo.rank_for(2,"heat")==10 and ammo.rank_for(3,"heat")==1, "两门炮的 HEAT 独立解锁")
	_check(not ammo.equip("rocket",4) and not ammo.equip("ap",10) and ammo.active() == "heat", "破障炮拒绝未解锁弹药和 AP")
	ammo.cycle(1)
	_check(ammo.active()=="he", "破障炮一级从 HEAT 切回 HE")
	ammo.cycle(1)
	_check(ammo.active()=="heat", "破障炮一级从 HE 切换 HEAT")
	var pool := _pool(manager)
	_check("mine_multi_deploy" in pool and "mine_anti_tank" not in pool, "地雷二级衍生")
	for id in pool:
		_check("missile" not in id or id == "external_missile", "未装配却出现导弹衍生 " + id)
	for level in range(2, 10):
		manager.experience_manager.current_level = level
		var cards: Array = manager.pick_upgrades()
		var parent: String = cards[0].get("exclusive_for", "")
		var linked: bool = parent == "breacher" if level % 2 == 0 else (cards[0].id in plan["配件"] or parent in plan["配件"])
		_check(cards.size() == 3 and linked, "第 %d 级首选强化与配装不匹配" % level)
	manager.apply_upgrade("mine")
	_check(mine._get_base_damage() == 15 and "mine_anti_tank" in _pool(manager), "首次强化带入地雷并解锁三级衍生")
	gm.session_player_died = true
	gm._combat_seconds = 546.0
	var lost: Dictionary = gm._build_settlement("defeat",objectives)
	_check(is_equal_approx(lost.keep_ratio,0.42) and lost.upgrade_details.size() == 1 and lost.upgrade_details[0].level == 1, "末段阵亡回收和免费等级扣除")
	gm.session_player_died = false
	current_scene.get_node("Dispatch")._leave("prepare")
	await scene_changed
	_check(current_scene.sheet.kit.as_config() == plan and plan["配件等级"].mine == 2, "再出击仅保留局外等级")
	unload_current_scene()
	for i in 8:
		await process_frame
	print("WORKSHOP ", "PASS" if failures == 0 else "FAIL %d" % failures)
	quit(mini(failures, 1))
