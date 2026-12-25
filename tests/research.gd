extends SceneTree
## 仅在新建的 ../qa/ 用户目录运行 --headless --fixed-fps 60 --script res://tests/research.gd
var research = load("res://demo/research.gd")
var failed := false
var notifications := 0


func _initialize() -> void:
	_run.call_deferred()


func _process(_delta: float) -> bool:
	if Engine.get_process_frames() > 260:
		push_error("研究测试超时")
		quit(3)
	return false


func _check(ok: bool, what: String) -> void:
	if not ok:
		failed = true
		push_error(what)


func _ledger(cfg: ConfigFile) -> void:
	var loss := {"result": "defeat", "total_upgrade_energy_raw": 130, "total_upgrade_energy_final": 25,
		"final_materials": {"scarab_chitin": 1}, "raw_materials": {"scarab_chitin": 9},
		"victory_bonus_pe": 100, "total_obj_materials": {"scrap_metal": 1}}
	_check(research.wallet(cfg).pollution_energy == 0 and research.bonuses(cfg).health == 0, "首次进入无免费研究点")
	_check(not research.purchase(cfg, "health"), "余额不足")
	_check(research.settle(cfg, loss) == {"pollution_energy":25, "scarab_chitin":1}, "按战败实得带出")
	_check(research.settle(cfg, loss).is_empty() and research.wallet(cfg).pollution_energy == 25, "同场结果重复入库")
	_check(research.purchase(cfg, "turn") and research.wallet(cfg).pollution_energy == 5, "首项扣费")
	var victory := {"result":"victory", "total_upgrade_energy_final":140, "final_materials":{"scarab_chitin":21},
		"victory_bonus_pe":10, "victory_bonus_materials":{"scrap_metal":1}, "total_obj_pe":25,
		"total_obj_materials":{"scarab_chitin":2, "bio_sample":1}}
	research.settle(cfg, victory)
	var balance: Dictionary = research.wallet(cfg)
	_check(balance == {"pollution_energy":180, "scarab_chitin":24, "scrap_metal":1, "bio_sample":1}, "材料、通关和次要目标奖励入库")
	_check(not research.purchase(cfg, "depth") and not research.purchase(cfg, "bad_id") and research.wallet(cfg)==balance, "前置和无效项目不扣费")
	_check(research.purchase(cfg, "accel") and not research.purchase(cfg, "accel"), "子项等级不能超过基础研究")
	_check(research.wallet(cfg).scarab_chitin == 19 and research.wallet(cfg).pollution_energy == 125, "同时扣除甲壳和污染能量")
	_check(cfg.save("user://research_test.cfg") == OK, "写盘")
	var persisted := ConfigFile.new()
	_check(persisted.load("user://research_test.cfg")==OK and research.levels(persisted)==research.levels(cfg)
		and research.wallet(cfg)==research.wallet(persisted), "库存和研究进度读回")
	research.settle(cfg, {"result":"victory", "total_upgrade_energy_final":3000, "final_materials":{"scarab_chitin":400}})
	_check(research.purchase(cfg,"turn") and research.purchase(cfg,"accel"), "购买二级技术")
	_check(research.wallet(cfg).scrap_metal==0, "消耗废金属")
	_check(research.purchase(cfg, "reverse") and not research.purchase(cfg, "reverse"), "材料不够时无法研发")
	_check(not research.purchase(cfg, "turn"), "达到最高等级")


func _snapshot(label: String) -> void:
	if OS.get_cmdline_user_args().has("capture"):
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("user://research_" + label + ".png")


func _press(code: Key) -> void:
	for state: bool in [true, false]:
		var key := InputEventKey.new()
		key.keycode = code
		key.pressed = state
		Input.parse_input_event(key)
		await process_frame
	await process_frame


func _run() -> void:
	if not OS.get_user_data_dir().replace("\\","/").contains("/qa/") or FileAccess.file_exists("user://water_demo.cfg"):
		quit(2)
		return
	var cfg := ConfigFile.new()
	_ledger(cfg)
	var menu = load("res://demo/research_ui.gd").new()
	root.add_child(menu)
	menu.changed.connect(func(): notifications += 1)
	menu.open(cfg)
	await process_frame
	menu.fields.depth.grab_focus()
	await _snapshot("locked")
	_check(menu.fields.buy.disabled, "界面锁定未满足的前置")
	menu.fields.traverse.grab_focus()
	_check(not menu.fields.buy.disabled, "界面启用可购买项目")
	menu.fields.buy.pressed.emit()
	_check(notifications==1 and research.levels(cfg).traverse==1, "点击提交并请求一次存档")
	menu.fields.depth.grab_focus()
	_check(not menu.fields.buy.disabled, "购买后分支开放")
	await _snapshot("branch")
	await _press(KEY_UP)
	_check(menu.selected=="traverse", "键盘到上级")
	await _press(KEY_ENTER)
	_check(menu.fields.buy.has_focus() and notifications==1, "首次回车选中购买按钮")
	await _press(KEY_ENTER)
	_check(notifications==2 and research.levels(cfg).traverse==2 and menu.fields.buy.disabled, "再次回车确认购买")
	menu.queue_free()
	await process_frame
	OS.delay_msec(220)
	await process_frame
	research.settle(cfg, {"result":"victory", "final_materials":{"scrap_metal":10}})
	for branch in research.BRANCHES:
		for id in branch.slice(1):
			for rank in 2:
				research.purchase(cfg, id)
			_check(research.levels(cfg).get(id)==2 and not research.available(cfg,id), "可点满 " + id)
	_check(research.bonuses(cfg).depth==10 and research.bonuses(cfg).health==16, "满级增益")
	if OS.get_cmdline_user_args().has("ui"):
		_finish()
		return
	var gm := root.get_node("GameManager")
	var kit = load("res://demo/loadout.gd").new()
	kit.preset(0)
	kit.bonuses = research.bonuses(cfg)
	var preview: Dictionary = kit.stats()
	_check(kit.deploy(), "科技图纸出击")
	change_scene_to_file("res://demo/patrol.tscn")
	await scene_changed
	for i in 8:
		await physics_frame
	var car := current_scene.get_node("Entities/Player")
	var base: Dictionary = gm.get_vehicle_profile()
	var motion = car.velocity_component
	var mount := car.get_node("Visuals/Mount")
	var gun := car.get_node("Abilities/MachineGunAbilityController")
	var shells = load("res://scenes/ability/shell_profile.gd")
	var traverse: float = load("res://demo/mount.gd").traverse_deg(kit.hull, kit.gun, kit.armor)
	_check(is_equal_approx(rad_to_deg(mount.traverse_speed), traverse * 1.10), "炮塔回转速度增益")
	_check(is_equal_approx(gun.get_node("Timer").wait_time, 60.0 / (300.0 * 1.08)), "机炮装填速度增益")
	_check(shells.depth_mm(gun.ammo) == 30, "穿深研究与实弹一致")
	_check(preview.hp == 166 and car.health_component.max_health == preview.hp and roundi(rad_to_deg(car.rotation_speed)) == preview.turn, "耐久与转向预览落地")
	_check(is_equal_approx(motion.forward_acceleration, base.forward_acceleration * 1.16), "起步增益")
	_check(is_equal_approx(motion.brake_deceleration, base.brake_deceleration * 1.24), "制动力增益")
	_check(is_equal_approx(motion.reverse_speed_ratio, base.reverse_speed_ratio * 1.20), "倒车增益")
	current_scene._on_first_upgrade(2)
	_check(is_equal_approx(car.get_node("PickupArea2D/CollisionShape2D").scale.x, 1.16), "首次升级保留拾取加成")
	car.on_ability_upgrade_added("",gm.current_upgrades)
	_check(car.health_component.max_health == 166, "局内升级时不重复叠加研究")
	unload_current_scene()
	for i in 6:
		await process_frame
	gm.init_game()
	_check(not gm.has_meta("research_bonuses"), "下局初始化时清空上一局临时增益")
	_finish()


func _finish() -> void:
	print("RESEARCH ", "FAIL" if failed else "PASS")
	quit(1 if failed else 0)
