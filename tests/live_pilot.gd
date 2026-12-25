extends Node
## 仅对独立观战目录启用。J/L 绕行，H 对准公路，G 直行，K 自动，X 暂停接管。
const Driver = preload("driver_assist.gd")
var driver := Driver.new()
var manual := false
var logbook: FileAccess
var play_id := -1
var drive_after := 0.0
var log_after := 0
var scene_state := ""
var card_id := 0
var choose_at := 0
var chosen := 0
var steer := 1.0
var route_end := Vector2.INF
var next_repair := 0.0
var last_body := ""
var round_no := 0
var held_key: Key = KEY_NONE
var held_frames := 0

var style_key := 0
var ammo := ""
var missiles := [0,0]
var printed_prompt := -1
var last_hunt := 0
var rockets := 0
var next_hunt_log := 0.0


func _ready():
	process_mode=PROCESS_MODE_ALWAYS
	logbook=FileAccess.open("user://patrol.txt",FileAccess.WRITE)
	note(str("LIVE controls ready ",OS.get_user_data_dir()))
	get_tree().physics_frame.connect(pulse)
	get_tree().node_added.connect(fired)

func fired(n):
	if n.scene_file_path.ends_with("/howitzer_ability/howitzer_shell.tscn") and n.ammo.get("id","")=="rocket":
		rockets+=1
		if rockets==1: note("FIRST IN FLIGHT rocket")
	if n.scene_file_path.ends_with("/external_missile_ability/missile.tscn"):
		var kind := 0 if n.ammo.is_empty() else 1
		missiles[kind]+=1
		if missiles[kind]==1: note("FIRST IN FLIGHT "+["external","guided"][kind])

func _input(e):
	if not e is InputEventKey or not e.pressed or e.echo: return
	match e.keycode:
		KEY_X:
			manual=not manual
			driver.pedals(0,0)
			return
		KEY_J: style_key=1
		KEY_L: style_key=2
		KEY_K: style_key=0
		KEY_H: style_key=3
		KEY_G: style_key=4
		_: return
	note(str("STEER ",style_key))

func note(s):
	logbook.store_line(str(Time.get_time_string_from_system(),"  ",s))
	logbook.flush()

func key(code: Key, down: bool):
	var e = InputEventKey.new()
	e.pressed = down
	e.keycode = code
	Input.parse_input_event(e)

func tap(code: Key):
	held_key = code
	held_frames = 2
	key(code,true)

func pulse():
	if manual: return
	var current_scene=get_tree().current_scene
	var root=get_tree().root
	var paused=get_tree().paused
	if held_frames > 0:
		held_frames -= 1
		if held_frames == 0:
			key(held_key,false)
	if not current_scene:
		driver.pedals(0,0)
		return
	var desk = current_scene.get_node_or_null("Dispatch")
	if not desk:
		driver.pedals(0,0)
		return
	var car = current_scene.get_node_or_null("Entities/Player")
	if not car or "waypoint" in current_scene: return
	var t: float = current_scene.objective_manager.get_time_elapsed()
	var gm = root.get_node("GameManager")
	if play_id != current_scene.get_instance_id():
		round_no += 1
		driver=Driver.new()
		play_id = current_scene.get_instance_id()
		drive_after = 0.9
		log_after = 0
		next_repair = 0
		route_end = Vector2.INF
		steer = 1.0
		style_key=0
		missiles=[0,0]
		rockets=0
		last_hunt=0
		next_hunt_log=0.0
		ammo=""
		last_body = gm.get_vehicle_config(gm.current_vehicle)["车辆类型"]
		note(str("START ",round_no," ",gm.get_vehicle_config(gm.current_vehicle)))
	var page: String = desk.page
	var shell = gm.get_meta("shell_id","")
	if shell != ammo:
		ammo=shell
		note(str("SHELL ",ammo," LV ",current_scene.get_node("ExperienceManager").current_level," t=",int(t)))
	if page != scene_state:
		scene_state = page
		note(str("PAGE ",page," ",int(t)))
		if page == "result":
			var blast = get_tree().get_first_node_in_group("patrol_strike")
			if blast: note(str("STRIKES ",blast.impacts," hit=",blast.hits," kills=",blast.kills," reverse=",driver.reversals," rockets=",rockets))
			note(str("END ",round_no," ",gm.get_last_settlement().get("result")," t=",t," hp=",car.health_component.current_health," kills=",current_scene.patrol_kills," ram=",car.ram_kills," armor=",car.armor_hits," pierced=",car.armor_pierced," level=",current_scene.get_node("ExperienceManager").current_level," wave=",current_scene.get_node("EnemyManager").swarm_wave," launched=",missiles))
	if page != "drive" or not DisplayServer.window_is_focused():
		driver.pedals(0,0)
		return
	if paused:
		driver.pedals(0,0)
		for screen in current_scene.get_node("UpgradeManager").get_children():
			if not screen.has_method("on_upgrade_selected"): continue
			if card_id != screen.get_instance_id():
				card_id = screen.get_instance_id()
				choose_at = Time.get_ticks_msec() + 1550
				chosen = 0
			var swap: bool = (last_body=="wheeled_vehicle" and screen._ammo_level==10) or (last_body=="tank" and screen._ammo_level==5)
			if swap:
				if printed_prompt != card_id:
					note(str("WAIT level ",screen._ammo_level," - manual ammunition & selection"))
					printed_prompt=card_id
				return
			if Time.get_ticks_msec() >= choose_at and held_frames == 0:
				var ids = []
				for entry in screen.current_upgrades:
					ids.append(entry.id)
				if ids.size()!=3: continue
				var order = ["breacher_ram","breacher_liner","breacher_radius","breach_equip","med_spray","med_tick_rate","rapid_fire","addon_armor","damage_bonus","repair_kit","mobility_servos"] if last_body=="tank" else ["external_missile","rapid_fire","damage_bonus","missile_damage","missile_warhead","nano_repair_rate","nano_armor","tank_gun_depth","cooling_device","health","repair_kit","mine_multi_deploy","mine_cooldown","mine"]
				for id in order:
					if id in ids:
						chosen = ids.find(id)
						break
				note(str("PICK ",int(t)," ",ids[chosen]))
				tap([KEY_1,KEY_2,KEY_3][chosen])
				choose_at = Time.get_ticks_msec()+2000
		return
	if t < drive_after: return
	drive_after = t + 0.14
	var pos: Vector2 = car.global_position
	var hp: float = car.health_component.current_health
	var h := Vector2.from_angle(car.rotation)
	var to_center := Vector2(9600,5400)-pos
	var enemies = get_tree().get_nodes_in_group("enemy")
	var aim := h.rotated(0.30*steer)
	var tank := last_body=="tank"
	var style := "charge" if tank else "collect"
	if tank:
		var best := 350.0
		for enemy in enemies:
			var d: Vector2 = enemy.global_position-pos
			var a := absf(h.angle_to(d))
			var cost := d.length()+a*118.0
			if a < 0.75 and cost < best:
				best=cost
				aim=d.normalized()
		if to_center.length()>1550.0:
			aim=to_center.normalized()
		# 先斜切预警线，红线消失后回正追击。只在针脊虫的交战距离内抢目标。
		if style_key==0 and t<540.0:
			var nearest := 266.0
			for bug in get_tree().get_nodes_in_group("needle_lancer"):
				var offset: Vector2 = bug.global_position-pos
				if offset.length() >= nearest: continue
				nearest = offset.length()
				var side := 1.0 if offset.angle_to(h)>=0.0 else -1.0
				aim = offset.rotated(side*0.85) if bug.is_aiming_player else offset
				style = "flank" if bug.is_aiming_player else "hunt"
				if last_hunt!=bug.get_instance_id() and t>=next_hunt_log:
					last_hunt=bug.get_instance_id()
					next_hunt_log=t+1.0
					note(str("HUNT ",int(t)," needle distance=",int(nearest)," ",style))
		if t>=540.0 and current_scene.get_node("EnemyManager").swarm_wave>0:
			aim=current_scene.get_node("EnemyManager").swarm_gap
			style="gap"
	elif (t < 520.0 and style_key != 3) or style_key in [1,2,4]:
		var round_time := fmod(t,116.0)
		if round_time < 76.0:
			aim=h.rotated(0.34)
		else:
			style="evade"
			aim=h.rotated(0.08)
		if style_key in [1,2,4]:
			style=["auto","left","right","road","straight"][style_key]
			aim=h.rotated([-0.34,0.34,0.0,0.0][style_key-1])
		if to_center.length()>1350.0: aim=to_center.normalized()
		for enemy in enemies:
			var rel: Vector2=enemy.global_position-pos
			if rel.length()<126.0 and h.dot(rel)>0:
				aim -= rel.normalized() * (1.0-rel.length()/126.0)*1.45
	else:
		style="road"
		var land=current_scene.get_node("Regions/TerrainZones")
		var local: Vector2=land.to_local(pos)
		if route_end==Vector2.INF:
			route_end=Vector2(roundf((local.x+160.0)/2100.0)*2100.0-160.0,-4450 if local.y>=0 else 4450)
		if absf(local.y-route_end.y)<220: route_end.y *= -1
		aim=land.to_global(Vector2(route_end.x,local.y+signf(route_end.y-local.y)*180.0))-pos
	if tank and style_key in [1,2,4] and to_center.length()<1550:
		aim=h.rotated([-0.38,0.38,0.0,0.0][style_key-1])
		style="armor_turn"
	var angle := h.angle_to(aim)
	driver.drive(car,true,signf(angle) if absf(angle)>0.14 else 0.0,0.15)
	if hp<62 and current_scene.patrol_kills>=60 and not current_scene.patrol_repaired and held_frames==0 and t>next_repair:
		note(str("REPAIR ",int(t)," hp=",hp))
		next_repair=t+1.0
		tap(KEY_SPACE)
	if t>=log_after:
		log_after=int(t)+6
		note(str("RUN ",int(t)," ",style," hp=",roundi(hp)," kills=",current_scene.patrol_kills," ram=",car.ram_kills," lv=",current_scene.get_node("ExperienceManager").current_level," enemies=",enemies.size()," speed=",roundi(car.velocity.length()*0.225)," ",car.current_terrain," wave=",current_scene.get_node("EnemyManager").swarm_wave," launched=",missiles," ammo=",ammo," reversals=",driver.reversals))
