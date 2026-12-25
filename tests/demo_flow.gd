extends SceneTree
## 可作为外部脚本验收发行包。仅发输入并读取场景，不调整生命、计时、掉落或伤害。
## --fixed-fps 60 --script <绝对路径>/tests/demo_flow.gd -- [capture] [lessons|icons|short] [park|charge|outward] [breach|fieldgun|artillery]
var args = OS.get_cmdline_user_args()
var frames = 0
var player: Node2D
var gm: Node
var last_card: int = 0
var result: String
var route: String
var screenshot: bool
var last_pick = 0
var needle_rendered := false
var river_rendered := false

func _initialize() -> void:
	_run.call_deferred()


func _key(code: Key) -> void:
	for state: bool in [true, false]:
		var event = InputEventKey.new()
		event.pressed = state
		event.keycode = code
		Input.parse_input_event(event)
		await process_frame
	await process_frame


func _wait(n: int) -> void:
	for i in n:
		await process_frame


func _snap(label: String) -> void:
	if screenshot:
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("user://" + label + ".png")
		await process_frame


func _expect(where: String) -> bool:
	var node: Node = current_scene.get_node_or_null("Dispatch") if current_scene else null
	if not node:
		node = current_scene
	if node and node.get("page") == where:
		print("PAGE ", where)
		return true
	push_error("Expected " + where + " but found " + str(node.get("page") if node else "null"))
	quit(9)
	return false


var _driver = preload("driver_assist.gd").new()


func _drive() -> void:
	var steer: float = 0
	var forward: bool = frames >= 100 and route != "park"
	if route == "loop":
		steer = 1.0 if frames % 360 >= 200 else 0.0
	elif route in ["evade", "charge"]:
		var center = Vector2(9600, 5400) - player.global_position
		var heading = Vector2.RIGHT.rotated(player.rotation)
		var aim = heading + heading.orthogonal() * 0.13
		if center.length() > 1350:
			aim = center.normalized()
		var closest := 270.0
		for enemy in get_nodes_in_group("enemy"):
			var relative: Vector2 = enemy.global_position - player.global_position
			if route == "charge":
				var arc: float = absf(heading.angle_to(relative))
				var cost := relative.length() + 100.0 * arc
				if center.length() < 1350.0 and arc < 0.68 and cost < closest:
					aim = relative.normalized()
					closest = cost
			elif relative.length() < 165.0 and relative.dot(heading) > 0:
				aim -= relative.normalized() * (1.0 - relative.length() / 165.0) * 1.45
		var error: float = heading.angle_to(aim)
		steer = signf(error) if absf(error) > 0.17 else 0.0
		if args.has("outward"):
			steer = 1.0 if frames < 340 * 60 else 0.34
			var manager = current_scene.get_node("EnemyManager")
			if manager.swarm_wave > 0:
				error = heading.angle_to(manager.swarm_gap)
				steer = signf(error) if absf(error) > 0.17 else 0.0
	_driver.drive(player,forward,steer)


func _run() -> void:
	var data: String = OS.get_user_data_dir().replace("\\", "/")
	if not data.contains("/qa/") or FileAccess.file_exists("user://water_demo.cfg"):
		push_error("请使用 qa 下空存档路径。")
		quit(2)
		return
	screenshot = args.has("capture")
	route = "park" if args.has("park") else ("loop" if args.has("loop") else "evade")
	if args.has("charge"):
		route = "charge"
	gm = root.get_node("GameManager")
	change_scene_to_file("res://demo/demo.tscn")
	await scene_changed
	await _wait(12)
	if not _expect("title"): return
	await _snap("title")
	await _key(KEY_DOWN)
	await _key(KEY_DOWN)
	# 图形验收时宿主鼠标可能正停在标题按钮上，明确聚焦本步要检查的设置页。
	if screenshot:
		current_scene.buttons[2].grab_focus()
	await _key(KEY_ENTER)
	if not _expect("settings"): return
	await _key(KEY_ENTER)
	if current_scene.config.get_value("audio", "master") != 80:
		quit(7)
		return
	await _key(KEY_ESCAPE)
	await _key(KEY_ENTER)
	await _wait(6)
	if not _expect("camp"): return
	await _snap("camp")
	if args.has("icons"):
		await _icons()
		return
	if args.has("lessons"):
		await _lessons()
		return
	await _key(KEY_DOWN)
	await _key(KEY_ENTER)
	if not _expect("research"): return
	await _snap("research")
	await _key(KEY_ESCAPE)
	if not _expect("camp"): return
	await _key(KEY_DOWN)
	await _key(KEY_DOWN)
	await _key(KEY_ENTER)
	if not _expect("prepare"): return
	await _snap("prepare")
	var workshop: Node = current_scene.sheet
	if screenshot:
		workshop.fields.hull0.grab_focus()
		await _key(KEY_ENTER)
		await _snap("disabled")
		for index in [1, 2]:
			workshop.fields["preset%d" % index].grab_focus()
			await _key(KEY_ENTER)
			await _snap("preset%d" % index)
	if args.has("breach") or args.has("capture"):
		workshop.fields.preset3.grab_focus()
		await _key(KEY_ENTER)
		await _snap("engineer")
		workshop.fields.slot0.grab_focus()
		await _key(KEY_ENTER)
		workshop.fields.plus.grab_focus()
		await _key(KEY_ENTER)
		await _snap("equipment")
		await _key(KEY_ESCAPE)
		if workshop.kit.levels[0] != 1:
			quit(11)
			return
		if not args.has("breach"):
			workshop.fields.preset0.grab_focus()
			await _key(KEY_ENTER)
	if args.has("artillery"):
		workshop.fields.preset2.grab_focus()
		await _key(KEY_ENTER)
	if args.has("fieldgun"):
		for id in ["preset0","gun1","round_he","slot1","tab2","external_missile"]:
			workshop.fields[id].grab_focus()
			await _key(KEY_ENTER)
		await _snap("missile")
		if workshop.fields.apply.disabled:
			quit(16)
			return
		workshop.fields.apply.grab_focus()
		await _key(KEY_ENTER)
		await _snap("fieldgun")
	if args.has("amphibious"):
		workshop.fields.amphibious.grab_focus()
		await _key(KEY_ENTER)
		if not workshop.kit.amphibious:
			push_error("未装上两栖套件")
			quit(28)
			return
		await _snap("amphibious")
	var original: Dictionary = workshop.kit.as_config()
	workshop.fields.save.grab_focus()
	await _key(KEY_ENTER)
	if not _expect("camp"): return
	await _key(KEY_DOWN)
	await _key(KEY_DOWN)
	await _key(KEY_ENTER)
	if not _expect("prepare"): return
	workshop = current_scene.sheet
	if workshop.kit.as_config() != original:
		quit(14)
		return
	workshop.fields.launch.grab_focus()
	await _key(KEY_ENTER)
	if not _expect("missions"): return
	await _snap("missions")
	await _key(KEY_RIGHT)
	await _key(KEY_RIGHT)
	await _snap("patrol_card")
	await _key(KEY_ENTER)
	await _wait(110)
	if not _expect("story"): return
	await _snap("story")
	seed(1702 if route == "loop" else (72 if route == "charge" else 211))
	for arg in args:
		if arg.begins_with("seed="):
			seed(int(arg.get_slice("=",1)))
	await _key(KEY_ESCAPE)
	await _wait(12)
	if not _expect("drive"): return
	player = current_scene.get_node("Entities/Player")
	print("GEAR ", gm.get_vehicle_config(gm.current_vehicle), " breach=", player.breach_equip_level)
	await _key(KEY_M)
	if not current_scene.get_node("CanvasLayer/Minimap").expanded:
		quit(29)
		return
	await _snap("radar")
	await _key(KEY_M)
	if gm.get_vehicle_config(gm.current_vehicle) != original:
		quit(12)
		return
	if int(player.breach_equip_level) != int(args.has("breach")) or gm.debug_mode:
		quit(4)
		return
	await _wait(52)
	var shell: String = gm.get_meta("shell_id")
	await _key(KEY_Q)
	if gm.get_meta("shell_id") == shell:
		quit(15)
		return
	await _key(KEY_ESCAPE)
	if not _expect("pause"): return
	await _snap("pause")
	await _key(KEY_Q)
	if gm.get_meta("shell_id") != shell:
		quit(15)
		return
	var clock: float = current_scene.objective_manager.get_time_elapsed()
	await _wait(24)
	if not paused or clock != current_scene.objective_manager.get_time_elapsed():
		quit(5)
		return
	await _key(KEY_ESCAPE)
	if not _expect("drive"): return
	root.propagate_notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	await _wait(5)
	if not _expect("pause"): return
	var desk: Node = current_scene.get_node("Dispatch")
	if not desk.sheet.is_inside_tree() or not desk.buttons[0].has_focus() or not paused:
		push_error("切出窗口后暂停菜单未进入场景或未聚焦")
		quit(10)
		return
	root.propagate_notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	await _key(KEY_ESCAPE)
	if not _expect("drive"): return
	var manager = current_scene.get_node("UpgradeManager")
	var stopped: int = 0
	frames = roundi(current_scene.objective_manager.get_time_elapsed() * 60.0)
	while frames <= 36100 and not gm.mission_resolved:
		await physics_frame
		if gm.mission_resolved: break
		if paused:
			if current_scene.get_node("Dispatch").page == "pause":
				print("OS FOCUS PAUSE")
				await _key(KEY_ESCAPE)
				if not _expect("drive"): return
				continue
			stopped += 1
			if stopped > 300:
				push_error("升级卡住")
				quit(6)
				return
			if stopped < 55: continue
			for screen in manager.get_children():
				if not screen.has_method("on_upgrade_selected") or last_card == screen.get_instance_id():
					continue
				last_card = screen.get_instance_id()
				if last_pick == 0: await _snap("cards")
				var level: int = current_scene.get_node("ExperienceManager").current_level
				if level in [5,10] and not args.has("basic"):
					var rounds = load("res://demo/ammunition.gd")
					var unlocked = rounds.allowed(rounds.active_gun(),level)
					if screen._ammo_buttons.size() != unlocked.size():
						quit(17)
						return
					for i in unlocked.size():
						if gm.get_meta("shell_id") == unlocked.back(): break
						await _key(KEY_Q)
					if gm.get_meta("shell_id") != unlocked.back():
						quit(18)
						return
					print("AMMO ", level, " ", gm.get_meta("shell_id"))
					await _snap("upgrade%d" % level)
				var ids = []
				for entry in screen.current_upgrades:
					ids.append(entry.id)
				var pick: int = 0
				for id in ["split_shot", "ricochet", "scatter_shot", "chain_fire", "rapid_fire", "damage_bonus", "repair_kit", "health", "mg_overload", "penetration", "crit_rate", "crit_damage"]:
					if id in ids:
						pick = ids.find(id)
						break
				last_pick += 1
				print("PICK ", frames / 60, " ", ids[pick])
				await _key([KEY_1, KEY_2, KEY_3][pick])
			continue
		stopped = 0
		if frames % 12 == 0:
			_drive()
			if current_scene.patrol_kills >= 60 and player.health_component.current_health < 55 and not current_scene.patrol_repaired:
				await _key(KEY_SPACE)
				print("REPAIR ", current_scene.repair_amount)
		if frames in [210, 620, 3700, 18120, 32280, 32520, 33240, 33900, 35040, 35700]:
			await _snap("ride_%d" % frames)
		if screenshot and not river_rendered and player.current_terrain == "river":
			await _snap("river")
			river_rendered = true
		if screenshot and not needle_rendered and frames % 5 == 0:
			for bug in get_nodes_in_group("needle_lancer"):
				if bug.is_aiming_player and bug._locked != Vector2.ZERO:
					await _snap("needle")
					needle_rendered = true
					break
		if (frames == 1200 and args.has("short")) or (args.has("milestone") and last_pick >= 9 and (needle_rendered or frames > 12000)):
			await _key(KEY_ESCAPE)
			await _key(KEY_DOWN)
			await _key(KEY_DOWN)
			await _key(KEY_ENTER)
			await _wait(10)
			if not _expect("camp"): return
			await _key(KEY_ESCAPE)
			if not _expect("title"): return
			unload_current_scene()
			await _wait(8)
			OS.delay_msec(250)
			await _wait(3)
			print("DEMO SHORT PASS")
			quit()
			return
		frames += 1
	for action: String in ["up", "down", "left", "right"]:
		Input.action_release(action)
	await _wait(55)
	if not _expect("result"): return
	result = gm.get_last_settlement().get("result", "unknown")
	var wallet = current_scene.get_node("Dispatch").config.get_value("research","stock")
	print("STOCK ",wallet)
	var account: Dictionary = gm.get_last_settlement()
	var expected: int = account.total_upgrade_energy_final + account.victory_bonus_pe + account.total_obj_pe
	if wallet.pollution_energy != expected or (result == "victory" and account.victory_bonus_pe != 200):
		quit(21)
		return
	print("FINISH ", result, " t=", current_scene.objective_manager.get_time_elapsed(), " kills=", current_scene.patrol_kills, " cards=", last_pick, " wave=", current_scene.get_node("EnemyManager").swarm_wave)
	var gun := get_first_node_in_group("patrol_strike")
	print("STRIKES ",gun.impacts," hit=",gun.hits," kills=",gun.kills," reversals=",_driver.reversals)
	await _snap("result")
	await _key(KEY_ENTER)
	await _wait(40)
	if result == "victory":
		if not _expect("story"): return
		var runner = root.get_node("DialogueRunner")
		var choice = false
		for i in 130:
			if not runner.is_active(): break
			var balloon: Node = runner._balloon
			if balloon.responses_menu.visible:
				await _wait(8)
				await _snap("choice")
				await _key(KEY_DOWN)
				choice = true
			await _key(KEY_ENTER)
			await _wait(5)
		await _wait(12)
		if not choice or not _expect("credits"):
			quit(7)
			return
		await _snap("credits")
		await _key(KEY_ENTER)
		if not _expect("title"): return
		if not current_scene.config.get_value("patrol", "clear", false):
			quit(8)
			return
		await _key(KEY_UP)
		await _key(KEY_ENTER)
		await _wait(10)
		if not _expect("story"): return
		await _key(KEY_ESCAPE)
		await _wait(8)
		if not _expect("credits"): return
	else:
		if not _expect("camp"): return
		if current_scene.config.get_value("workshop","blueprint") != original or current_scene.config.get_value("research","stock") != wallet:
			quit(13)
			return
		await _key(KEY_DOWN)
		await _key(KEY_ENTER)
		if not _expect("research"): return
		var can_buy: bool = not current_scene.sheet.fields.buy.disabled
		if can_buy:
			current_scene.sheet.fields.buy.grab_focus()
			await _key(KEY_ENTER)
			await _snap("research_buy")
		await _key(KEY_ESCAPE)
		await _key(KEY_ENTER)
		if not _expect("missions"): return
		await _key(KEY_RIGHT)
		await _key(KEY_RIGHT)
		await _key(KEY_ENTER)
		await _wait(24)
		if not _expect("story"): return
		await _key(KEY_ESCAPE)
		await _wait(90)
		if not _expect("drive"): return
		if gm.get_vehicle_config(gm.current_vehicle) != original or gm.get_meta("shell_id") != shell:
			quit(19)
			return
		if can_buy and gm.get_meta("research_bonuses").get("traverse",0) <= 0.0:
			quit(20)
			return
		print("REDEPLOY ", gm.get_meta("research_bonuses"))
		await _key(KEY_ESCAPE)
		await _key(KEY_DOWN)
		await _key(KEY_DOWN)
		await _key(KEY_ENTER)
		await _wait(10)
		if not _expect("camp"): return
		await _key(KEY_ESCAPE)
		if not _expect("title"): return
	unload_current_scene()
	await _wait(8)
	OS.delay_msec(250)
	await _wait(3)
	print("DEMO PASS ", result)
	quit()


func _click_at(point: Vector2) -> void:
	var move := InputEventMouseMotion.new()
	move.position = point
	root.push_input(move,true)
	await process_frame
	for state in [true,false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = point
		event.pressed = state
		root.push_input(event,true)
		await process_frame
	await _wait(3)


func _icons() -> void:
	# 点击图标的可见位置，校验交互范围与图案一致。
	for target in [["research",1004,250],["settings",1440,978],["prepare",1512,369],["missions",434,464]]:
		await _click_at(Vector2(target[1],target[2]))
		if not _expect(target[0]): return
		if target[0] != "missions":
			await _key(KEY_ESCAPE)
			if not _expect("camp"): return
	await _click_at(Vector2(969,430))
	await _wait(12)
	if not _expect("drive"): return
	if gm.get_meta("training_id") != "fire":
		quit(40)
		return
	await _key(KEY_ESCAPE)
	await _key(KEY_DOWN)
	await _key(KEY_DOWN)
	await _key(KEY_ENTER)
	await _wait(10)
	if not _expect("camp"): return
	if current_scene.config.has_section("training") or current_scene.config.has_section_key("research","stock"):
		quit(41)
		return
	print("ICONS PASS")
	unload_current_scene()
	await _wait(8)
	OS.delay_msec(260)
	quit()


func _lessons() -> void:
	var pilot = load(get_script().resource_path.get_base_dir().path_join("training.gd"))
	if not pilot:
		quit(34)
		return
	await _key(KEY_ENTER)
	if not _expect("missions"): return
	await _snap("routes")
	await _key(KEY_ESCAPE)
	if not _expect("camp"): return
	await _key(KEY_ENTER)
	if not _expect("missions"): return
	await _key(KEY_ENTER)
	for id in ["drive","fire"]:
		await _wait(15)
		if not _expect("drive"): return
		if gm.get_meta("training_id") != id:
			quit(32)
			return
		await _key(KEY_ESCAPE)
		if not _expect("pause"): return
		await _key(KEY_ESCAPE)
		if not await pilot.play(self,screenshot):
			quit(33)
			return
		if not _expect("training_result"): return
		var cfg = current_scene.get_node("Dispatch").config
		var energy: int = cfg.get_value("research","stock",{}).get("pollution_energy",0)
		print("REWARD ",id," energy=",energy)
		if cfg.get_value("patrol","clear",false) or not cfg.get_value("training",id,false) or energy != (20 if id == "drive" else 40):
			quit(35)
			return
		if id == "drive":
			await _key(KEY_ENTER)
		else:
			await _key(KEY_DOWN)
			await _key(KEY_ENTER)
	await _wait(15)
	if not _expect("research"): return
	current_scene.sheet.fields.buy.grab_focus()
	await _key(KEY_ENTER)
	await _wait(6)
	await _key(KEY_ESCAPE)
	if not _expect("camp"): return
	await _snap("camp_after")
	await _key(KEY_ENTER)
	if not _expect("missions"): return
	await _snap("routes_after")
	if current_scene.sheet.selected != "patrol":
		quit(36)
		return
	await _key(KEY_LEFT)
	await _key(KEY_LEFT)
	await _key(KEY_ENTER)
	await _wait(18)
	if not _expect("drive"): return
	if not await pilot.play(self) or not _expect("training_result"):
		quit(37)
		return
	var cfg = current_scene.get_node("Dispatch").config
	if cfg.get_value("research","stock",{}).get("pollution_energy",0) != 20:
		quit(38)
		return
	await _key(KEY_ESCAPE)
	await _wait(15)
	if not _expect("camp"): return
	await _key(KEY_ENTER)
	await _key(KEY_ENTER)
	await _wait(24)
	if not _expect("story"): return
	await _key(KEY_ESCAPE)
	await _wait(55)
	if not _expect("drive"): return
	if gm.has_meta("training_id") or not current_scene.has_node("CanvasLayer/PatrolRadio") or gm.get_meta("research_bonuses").traverse <= 0.0:
		quit(39)
		return
	unload_current_scene()
	await _wait(10)
	OS.delay_msec(240)
	await _wait(3)
	print("LESSONS PASS")
	quit()
