extends SceneTree
## 训练关上车后只发输入。独立执行会覆盖四套预设和无配件公务车。
## godot --headless --fixed-fps 60 --script res://tests/training.gd -- [capture] [kit0|kit1|kit2|kit3|kit4|kit5] [drive|fire] [stress]

func _initialize() -> void:
	_run.call_deferred()


static func _key(tree: SceneTree,code: Key) -> void:
	for pressed in [true,false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.pressed = pressed
		Input.parse_input_event(event)
		await tree.process_frame


static func _snap(tree: SceneTree,path: String) -> void:
	await RenderingServer.frame_post_draw
	tree.root.get_texture().get_image().save_png("user://" + path + ".png")


static func _check_map(tree: SceneTree,level: Node,capture: bool,label: String) -> bool:
	var map: Control = level.get_node_or_null("CanvasLayer/Minimap")
	if not map or not map.is_visible_in_tree() or map.expanded or map.strike:
		return false
	await _key(tree,KEY_M)
	if not map.expanded:
		return false
	for region in [Rect2(621,31,678,183),Rect2(1578,31,310,99),Rect2(463,915,994,133)]:
		if map.get_rect().intersects(region):
			return false
	if capture:
		await _snap(tree,"lesson_"+label+"_map")
	await _key(tree,KEY_M)
	return not map.expanded


static func _steer(level: Node,charge := false) -> void:
	var throttle := false
	var brake := false
	var turn := 0.0
	if level.waypoint != Vector2.INF and (level.driving or level.phase >= 2 or level.objective_manager.get_time_elapsed()>10):
		var car: CharacterBody2D = level.car
		var target: Vector2 = level.waypoint - car.global_position
		var error := angle_difference(car.rotation,target.angle())
		var speed := car.velocity.length()
		turn = signf(error) if absf(error) > 0.075 else 0.0
		throttle = absf(error)<0.45 or speed<48.0
		var park: bool = level.driving and level.phase == 4 and target.length() < 72
		var standoff: bool = not level.driving and level.phase == level.ARMOR_PHASE and target.length() < 135 and not charge
		if park or standoff:
			brake = true
			throttle = true
			turn = 0
	for action: String in ["up","down","left","right"]:
		var active := (action=="up" and throttle) or (action=="down" and brake) or (action=="left" and turn<0) or (action=="right" and turn>0)
		if active:
			Input.action_press(action)
		else:
			Input.action_release(action)


static func play(tree: SceneTree,capture := false,stress := false) -> bool:
	var game: Node = tree.root.get_node("GameManager")
	var level: Node = tree.current_scene
	var label := "drive" if level.driving else "fire"
	var prev := -1
	var paused_frames := 0
	var shown := {}
	var bridge := false
	var departure := 0
	var bounced := false
	var pierced := false
	var expect_heat: bool = level.Ammo.active_gun() == 3
	var armor_id := "heat" if expect_heat else "ap"
	var code := "HEAT" if expect_heat else "AP"
	var armor_depth := 0
	var next_core := 0.0
	for frame in 60 * 120:
		await tree.physics_frame
		if game.mission_resolved:
			break
		if tree.get_first_node_in_group("patrol_strike"):
			push_error("训练关不应有场外炮击")
			return false
		if tree.paused:
			if level.get_node("Dispatch").page == "pause":
				print("TRAINING OS FOCUS PAUSE")
				await _key(tree,KEY_ESCAPE)
				continue
			paused_frames += 1
			if paused_frames == 54:
				if capture:
					await _snap(tree,"lesson_upgrade")
				await _key(tree,KEY_1)
			elif paused_frames > 250:
				push_error("Unexpected pause " + level.get_node("Dispatch").page)
				return false
			continue
		paused_frames = 0
		if level.phase != prev:
			print("TRAINING ",label," step ",level.phase," t=",snappedf(level.objective_manager.get_time_elapsed(),0.01)," location=",level.car.position," kills=",level.patrol_kills," level=",level.get_node("ExperienceManager").current_level)
			prev = level.phase
		if level.driving and level.phase == 2 and level.car.current_terrain == "hard_ground":
			bridge = true
		var check_map: bool = (level.phase == 1 if level.driving else level.phase == level.ARMOR_PHASE)
		if check_map and not shown.has("map") and level._elapsed > 0.5:
			shown["map"] = true
			if not await _check_map(tree,level,capture,label):
				push_error("训练关小地图缺失、开合失败或遮挡教学面板")
				return false
		if capture and level._elapsed >= (1.8 if prev == 0 else 0.75) and not shown.has(prev):
			shown[prev] = true
			await _snap(tree,"lesson_%s_%d" % [label,prev])
		if capture and level.phase == 4 and not shown.has("detail") and (level.park_progress > 0.05 or (not level.driving and level._elapsed > 2.85)):
			shown["detail"] = true
			await _snap(tree,"lesson_"+label+"_detail")
		if not level.driving and level.phase == 1 and level._elapsed >= 0.9 and not level.switched:
			if not code in level.briefing()[2]:
				push_error("换弹教学未显示 " + code)
				return false
			await _key(tree,KEY_Q)
		if not level.driving and level.phase == level.ARMOR_PHASE and is_instance_valid(level.ironback):
			var boss: Node = level.ironback
			var tag: String = boss.get_node("HurtboxComponent")._last_armor_tag
			if not bounced:
				if level.Ammo.active() != "he":
					await _key(tree,KEY_Q)
				elif tag == "未穿" and level._elapsed > 1.5:
					bounced = true
					var he_depth: int = level.gun_depth()
					print("IRONBACK HE ",he_depth," mm ",tag," HP ",boss.health_component.current_health)
					if capture:
						await _snap(tree,"lesson_fire_armor")
					await _key(tree,KEY_E)
					if level.cores != 0:
						return false
					if not code in level.briefing()[2]:
						push_error("铁背巨甲换弹引导未显示 " + code)
						return false
					await _key(tree,KEY_Q)
					if level.Ammo.active() != armor_id:
						push_error("预期切换到 " + code)
						return false
					armor_depth = level.gun_depth()
					if expect_heat and (armor_depth < 230 or not "破甲芯" in level.briefing()[3]):
						push_error("破障炮破甲弹头穿深或靶场训练提示错误")
						return false
					print("IRONBACK ",code," ",armor_depth," mm before training")
					next_core = level._elapsed + 0.85
			elif level._elapsed >= next_core and level.gun_depth() <= boss.armor_thickness:
				await _key(tree,KEY_E)
				var upgraded: int = armor_depth + level.cores * level.CORE_DEPTH
				if stress and level.cores == 1:
					await _key(tree,KEY_ESCAPE)
					await _key(tree,KEY_E)
					await _key(tree,KEY_Q)
					await _key(tree,KEY_ESCAPE)
					if level.gun_depth() >= armor_depth or level.cores != 1:
						return false
					await _key(tree,KEY_Q)
				print("IRONBACK ",code," ",level.gun_depth()," mm stack ",level.cores)
				if level.gun_depth() != upgraded:
					return false
				next_core = level._elapsed + 0.65
			elif not pierced and tag == "击穿":
				pierced = true
				print("IRONBACK ",code," ",level.gun_depth()," mm ",tag," HP ",boss.health_component.current_health)
				if capture:
					await _snap(tree,"lesson_fire_pierce")
		if stress and frame == 30:
			await _key(tree,KEY_ESCAPE)
			if level.get_node("Dispatch").page != "pause":
				return false
			await _key(tree,KEY_Q)
			await _key(tree,KEY_ESCAPE)
		# 驾驶初段故意偏离旗门，火力关先从靶场撤离，之后按屏幕提示折返。
		if stress and frame < 420:
			Input.action_press("up")
			if frame < 105:
				Input.action_press("right")
			else:
				Input.action_release("right")
		elif stress and not level.driving and level.phase==3 and departure < 200:
			departure += 1
			Input.action_press("up")
			Input.action_press("left")
		elif frame % 5 == 0:
			_steer(level,stress)
	for action: String in ["up","down","left","right"]:
		Input.action_release(action)
	await tree.process_frame
	if capture:
		await _snap(tree,"lesson_"+label+"_result")
	if not game.mission_resolved or not tree.paused or not level.objective_manager.is_completed("training") or level.get_node("Dispatch").page != "training_result":
		push_error("训练未完成 " + label + " step=" + str(level.phase))
		return false
	if level.get_node("EnemyManager").patrol_spawns != 0 or level.get_node_or_null("CanvasLayer/PatrolRadio"):
		push_error("训练不能进入试泵剧情")
		return false
	if level.driving:
		return bridge and level.park_progress >= 1.0 and level.patrol_kills == 0
	if not bounced or not pierced or level.gun_depth() != armor_depth or level.training_depth() != 0:
		push_error("靶场未观测到未穿、击穿或未卸下训练弹芯")
		return false
	return level.switched and level.patrol_kills == level.FIRE_COUNT and level.get_node("ExperienceManager").current_level >= 2


func _run() -> void:
	var data := OS.get_user_data_dir().replace("\\","/")
	if not data.contains("/qa/") or FileAccess.file_exists("user://water_demo.cfg"):
		push_error("请使用 qa 下的隔离空目录")
		quit(2)
		return
	var args := OS.get_cmdline_user_args()
	var count := 0
	var kits := [0,1,2,3,4,5]
	for i in 6:
		if args.has("kit%d" % i):
			kits = [i]
	for i in kits:
		for id in ["drive","fire"]:
			if not args.has(id) and (args.has("drive") or args.has("fire")):
				continue
			var kit = load("res://demo/loadout.gd").new()
			kit.preset(i%4)
			if i == 4:
				kit.select_hull(0)
				kit.slots.fill("")
			elif i == 5:
				kit.select_hull(1)
				kit.select_gun(1)
				kit.slots = ["mine","external_missile","nano_armor","mobility_servos"]
				kit.shell = "he"
			if not kit.deploy():
				quit(3)
				return
			print("BEGIN ",id," kit",i)
			root.get_node("GameManager").set_meta("training_id",id)
			seed(614+i)
			change_scene_to_file("res://demo/training.tscn")
			await scene_changed
			if not await play(self,args.has("capture"),args.has("stress")):
				quit(4)
				return
			count += 1
			unload_current_scene()
			paused = false
			for wait in 8:
				await process_frame
	OS.delay_msec(350)
	for wait in 4:
		await process_frame
	print("TRAINING PASS ",count)
	quit()
