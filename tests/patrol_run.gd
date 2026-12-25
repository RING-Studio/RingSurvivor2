extends SceneTree
## 实战回放。只发送驾驶按键、从当前三张牌中选择，通过游戏自身判断胜负。
## --headless --fixed-fps 60 --script res://tests/patrol_run.gd -- loop 1702
## 用独立的 ../qa/ 下的空目录作 APPDATA。图形模式追加 capture 可保存实机帧。

const PRIORITY = ["split_shot", "ricochet", "scatter_shot", "chain_fire", "rapid_fire", "damage_bonus", "repair_kit", "health", "mg_overload", "penetration", "crit_rate", "crit_damage"]
var frame: int = 0
var kills: int = 0
var hits: int = 0
var shots: int = 0
var vials: int = 0
var pickups: int = 0
var spawned: int = 0
var first_kill: int = -1
var first_shot: int = -1
var first_hit: int = -1
var hp: float = 100.0
var route: String
var player: Node2D
var selected: Array[String] = []
var use_keys: bool = false
var leftmost: bool = false
var last_card: int = 0
var paused_frames: int = 0
var use_repair: bool = true
var impacts: int = 0
var rams: int = 0
var ram_damage: float = 0.0
var road_goal := Vector2.INF
var hard_ticks := 0

func _record_impact(_target: Node2D, damage: float, killed: bool, _frontal: bool) -> void:
	impacts += 1
	ram_damage += damage
	if killed:
		rams += 1

func _initialize() -> void:
	_run.call_deferred()

func _on_kill() -> void:
	if first_kill < 0:
		first_kill = frame
	kills += 1

func _observe(node: Node) -> void:
	if node.is_in_group("enemy") and node.has_node("HealthComponent"):
		spawned += 1
		var hc: Node = node.get_node("HealthComponent")
		hc.died.connect(_on_kill)
		hc.health_decreased.connect(_record_hit)
	elif node.scene_file_path.get_file() in ["machine_gun_ability.tscn","tank_shell.tscn","howitzer_shell.tscn"]:
		if first_shot < 0:
			first_shot = frame
		shots += 1
	elif node.scene_file_path.ends_with("/experience_vial.tscn"):
		vials += 1

func _record_hit() -> void:
	hits += 1

func _read_health() -> void:
	hp = player.health_component.current_health
	if first_hit < 0 and hp < player.health_component.max_health:
		first_hit = frame

var _driver = preload("driver_assist.gd").new()


func _drive() -> void:
	if use_repair and kills >= 60 and hp < 55 and not current_scene.patrol_repaired:
		var press = InputEventKey.new()
		press.keycode = KEY_SPACE
		press.pressed = true
		Input.parse_input_event(press)
		var release = press.duplicate()
		release.pressed = false
		Input.parse_input_event(release)
	var turn: float = 0.0
	var forward: bool = frame >= 100
	match route:
		"park":
			forward = false
		"loop":
			turn = 1.0 if frame % 360 >= 200 else 0.0
		"circle":
			turn = 1.0
		"tour", "evade", "charge", "guide", "outward", "kite":
			var to_center: Vector2 = Vector2(9600, 5400) - player.global_position
			var heading: Vector2 = Vector2.RIGHT.rotated(player.rotation)
			var aim: Vector2 = heading + heading.orthogonal() * 0.13
			if to_center.length() > 1350:
				aim = to_center.normalized()
			if route == "charge" and to_center.length() < 1350.0:
				var best: float = 270.0
				for enemy in get_nodes_in_group("enemy"):
					var target: Vector2 = enemy.global_position - player.global_position
					var arc: float = absf(heading.angle_to(target))
					if target.length() + 100.0 * arc < best and arc < 0.68:
						best = target.length() + 100.0 * arc
						aim = target.normalized()
			if route in ["outward", "kite"]:
				# 复现观战局，先贴群绕圈收经验，后半程改大弯，虫潮跟箭头。
				aim = heading.rotated(0.65 if frame < 60 * 340 else 0.12)
			if route in ["guide","outward"]:
				var manager: Node = current_scene.get_node("EnemyManager")
				if manager.swarm_wave > 0:
					aim = manager.swarm_gap
			if route == "evade":
				for enemy in get_nodes_in_group("enemy"):
					var relative: Vector2 = enemy.global_position - player.global_position
					if relative.length() < 165.0 and relative.dot(heading) > 0:
						aim -= relative.normalized() * (1.0 - relative.length() / 165.0) * 1.45
			if route == "kite" and frame >= 60 * 525:
				# 虫潮前就近选一条旧公路，沿长边突围。只打方向，不挪动角色。
				var terrain := current_scene.get_node("Regions/TerrainZones") as Node2D
				var pos := terrain.to_local(player.global_position)
				if road_goal == Vector2.INF:
					road_goal = Vector2(roundf((pos.x + 160.0) / 2100.0) * 2100.0 - 160.0,
						-4600.0 if pos.y >= 0 else 4600.0)
				if absf(pos.y - road_goal.y) < 220.0:
					road_goal.y *= -1.0
				var look := Vector2(road_goal.x, pos.y + signf(road_goal.y - pos.y) * 180.0)
				aim = terrain.to_global(look) - player.global_position
				if player.current_terrain == "hard_ground":
					hard_ticks += 1
			if OS.get_cmdline_user_args().has("hunt") and frame < 540*60:
				# 看见橙线就向侧方靠近射手，等它射完再对正。只根据画面可见信息决策。
				var nearest := 266.0
				for enemy in get_nodes_in_group("needle_lancer"):
					var offset: Vector2 = enemy.global_position - player.global_position
					if offset.length() >= nearest:
						continue
					nearest = offset.length()
					aim = offset.rotated(0.85*signf(offset.angle_to(heading))) if enemy.is_aiming_player else offset
			var error: float = heading.angle_to(aim)
			turn = signf(error) if absf(error) > 0.17 else 0.0
			if route in ["outward", "kite"] and frame >= 60 * 340 and frame < 60 * (525 if route == "kite" else 540):
				turn = 0.34
	if OS.get_cmdline_user_args().has("dodge"):
		_driver.drive(player,forward,turn)
	else:
		_driver.pedals(float(forward),turn)

func _choose(manager: Node) -> void:
	for screen in manager.get_children():
		if not screen.has_method("on_upgrade_selected") or screen.get_instance_id() == last_card:
			continue
		last_card = screen.get_instance_id()
		if OS.get_cmdline_user_args().has("advanced") and screen._ammo_level in [5,10]:
			var ammo = load("res://demo/ammunition.gd")
			screen._choose_ammo(ammo.allowed(ammo.active_gun(),screen._ammo_level).back())
			print("AMMO ", screen._ammo_level, " ", ammo.active())
		var ids: Array[String] = []
		for entry in screen.current_upgrades:
			ids.append(entry.id)
		var pick: String = ids[0]
		var priorities := PRIORITY.duplicate()
		if OS.get_cmdline_user_args().has("sustain"):
			priorities = ["med_spray","scrap_collector","med_tick_rate","gas_turbine","christie_suspension","repair_kit","nano_armor","fuel_injector_module"] + priorities
		for id in priorities:
			if id in ids:
				pick = id
				break
		if leftmost:
			pick = ids[0]
		selected.append(pick)
		print("PICK ", snappedf(frame / 60.0, 0.1), " ", pick, " ", ids)
		if use_keys:
			var event: InputEventKey = InputEventKey.new()
			event.keycode = [KEY_1, KEY_2, KEY_3][ids.find(pick)]
			event.pressed = true
			Input.parse_input_event(event)
			var release: InputEventKey = event.duplicate()
			release.pressed = false
			Input.parse_input_event(release)
		else:
			screen.on_upgrade_selected(pick)
		break

func _run() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var qa: String = ProjectSettings.globalize_path("res://").path_join("../qa").simplify_path()
	var data: String = OS.get_user_data_dir().replace("\\", "/").simplify_path()
	if args.size() < 2 or not data.begins_with(qa + "/") or FileAccess.file_exists("user://autosave.json") or FileAccess.file_exists("user://game.save"):
		push_error("需要 route seed 和空的 qa 用户目录")
		quit(2)
		return
	route = args[0]
	leftmost = args.has("leftmost")
	use_repair = not args.has("no_repair")
	use_keys = args.has("keys")
	var gm: Node = root.get_node("GameManager")
	seed(int(args[1]))
	var demo := false
	for i in 4:
		if args.has("kit%d" % i):
			var kit = load("res://demo/loadout.gd").new()
			kit.preset(i)
			if args.has("fieldgun"):
				kit.select_hull(1)
				kit.select_gun(1)
				kit.shell = "he"
				kit.slots = ["mine", "fuel_injector_module", "nano_armor", "external_missile"]
			if args.has("plated"):
				kit.slots[3] = "addon_armor"
				kit.levels = [3,1,1,3]
			if args.has("pod"):
				kit.slots[3] = "external_missile"
			if args.has("fieldkit"):
				kit.slots[2] = "repair_kit"
			if args.has("sustain"):
				kit.slots = ["med_spray", "scrap_collector", "christie_suspension", "repair_kit"]
				kit.levels = [2,2,1,1]
			if args.has("amphibious"):
				kit.amphibious = true
			if not kit.deploy():
				quit(3)
				return
			demo = true
	if args.has("breach"):
		gm.unlocked_parts["配件"].append("breach_equip")
		gm.equip_part(0, "配件", "breach_equip")
		gm.set_accessory_level(0, "breach_equip", 1)
	if not gm.select_mission("recon_patrol") or gm.debug_mode:
		quit(3)
		return
	print("RUN ", args, " ", gm.get_vehicle_config(gm.current_vehicle), " ", gm.pollution, " ", data)
	change_scene_to_file("res://demo/patrol.tscn" if demo else "res://scenes/Levels/LevelDesert/LevelDesert.tscn")
	await scene_changed
	player = current_scene.get_node("Entities/Player")
	hp = gm.get_player_max_health()
	player.ram_impact.connect(_record_impact)
	player.armor_struck.connect(func(_pierced,depth,amount):
		if depth == 360:
			print("LANCER ",frame/60," ",amount))
	var enemies_mgr: Node = current_scene.get_node("EnemyManager")
	var xp: Node = current_scene.get_node("ExperienceManager")
	var manager: Node = current_scene.get_node("UpgradeManager")
	if not manager.upgrade_screen_scene:
		push_error("缺少升级界面")
		quit(6)
		return
	player.health_component.health_changed.connect(_read_health)
	root.get_node("GameEvents").experience_vial_collected.connect(func(_n): pickups += 1)
	node_added.connect(_observe)
	print("STAT sec hp kills level active visible close speed drift spawned shots hits drops pickup x y impacts rams ram_damage wave swarm")
	while frame <= 36120 and not gm.mission_resolved:
		await physics_frame
		if gm.mission_resolved:
			break
		if paused:
			paused_frames += 1
			if paused_frames > 300:
				push_error("升级界面卡住")
				quit(4)
				return
			if args.has("capture") and paused_frames == 54 and selected.size() < 2:
				await RenderingServer.frame_post_draw
				root.get_texture().get_image().save_png("user://cards_%s.png" % selected.size())
			if paused_frames >= 55:
				_choose(manager)
			continue
		paused_frames = 0
		if frame % 12 == 0:
			_drive()
		if frame % 60 == 0:
			var visible: int = 0
			var close: int = 0
			var enemies: Array = get_nodes_in_group("enemy")
			var half: Vector2 = Vector2(960, 540) / current_scene.get_node("GameCamera").zoom
			for enemy in enemies:
				var d: Vector2 = (enemy.global_position - player.global_position).abs()
				if d.x <= half.x and d.y <= half.y:
					visible += 1
				if d.length() < 80:
					close += 1
			if frame == 120:
				print("CAMERA ", current_scene.get_node("GameCamera").zoom)
			print("STAT ", frame / 60, " ", hp, " ", kills, " ", xp.current_level, " ", enemies.size(), " ", visible, " ", close, " ", int(player.velocity.length()), " ", int(player.is_drifting()), " ", spawned, " ", shots, " ", hits, " ", vials, " ", pickups, " ", int(player.position.x), " ", int(player.position.y), " ", impacts, " ", rams, " ", roundi(ram_damage), " ", enemies_mgr.swarm_wave, " ", enemies_mgr.swarm_spawned)
		if args.has("capture") and (frame in [210, 640, 1860, 7400, 18120, 32280, 32520, 33780, 35040, 35700] or (frame < 3000 and frame % 8 == 0 and first_shot >= 0 and frame - first_shot < 100)):
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png("user://patrol_%05d.png" % frame)
		frame += 1
	print("RESULT ", route, " ", args[1], " t=", snappedf(current_scene.objective_manager.get_time_elapsed(), 0.01), " hp=", hp, " kills=", kills, " lv=", xp.current_level, " spawns=", spawned, " shots=", shots, " hits=", hits, " vials=", vials, " pickups=", pickups, " first_shot=", first_shot, " first_kill=", first_kill, " first_dmg=", first_hit, " impacts=", impacts, " rams=", rams, " ram_damage=", roundi(ram_damage), " swarm=", enemies_mgr.swarm_spawned, " returned=", enemies_mgr.swarm_returned, " repair=", current_scene.repair_amount, " result=", gm._last_settlement.get("result", "missing"))
	if args.has("capture"):
		await create_timer(1.5).timeout
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("user://settled.png")
	print("REVERSES ",_driver.reversals)
	var strike := get_first_node_in_group("patrol_strike")
	if strike:
		print("STRIKES ",strike.impacts," hit=",strike.hits," kills=",strike.kills)
	if route == "kite":
		print("KITE hard_ground_seconds=", hard_ticks / 5.0)
	var resolved: bool = gm.mission_resolved
	if selected.size() != xp.current_level - 1 or kills != current_scene.patrol_kills:
		push_error("选卡或击杀计数与实战结果不符")
		resolved = false
	unload_current_scene()
	await process_frame
	# 加速运行时给音频线程机会回收结算音效。
	OS.delay_msec(200)
	await process_frame
	quit(0 if resolved else 5)
