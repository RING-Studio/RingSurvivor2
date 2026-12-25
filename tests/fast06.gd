extends SceneTree
## 同时在场的近靶和远端飞掠虫，验证两路导弹实际追谁。
var failed := false


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	if not ok:
		push_error(label)
		failed = true
	else:
		print("PASS ",label)


func _run() -> void:
	var qa := ProjectSettings.globalize_path("res://").path_join("../qa").simplify_path()
	var data := OS.get_user_data_dir().replace("\\","/").simplify_path()
	if not data.begins_with(qa+"/") or FileAccess.file_exists("user://autosave.json") or FileAccess.file_exists("user://game.save"):
		quit(2)
		return
	seed(221)
	var kit = load("res://demo/loadout.gd").new()
	kit.preset(0)
	kit.select_gun(1)
	kit.slots = ["external_missile","","",""]
	if not kit.deploy() or not root.get_node("GameManager").select_mission("recon_patrol"):
		quit(3)
		return
	change_scene_to_file("res://demo/patrol.tscn")
	await scene_changed
	var mgr := current_scene.get_node("EnemyManager")
	mgr.timer.stop()
	var car := current_scene.get_node("Entities/Player")
	for i in 10: await physics_frame
	var gun := car.get_node("Abilities/TankGunAbilityController")
	var rack := car.get_node("Abilities/ExternalMissileAbilityController")
	gun.set_physics_process(false)
	for i in 100: await physics_frame
	var add := func(d: Vector2):
		var bug: Node2D = mgr.sand_scarab_scene.instantiate()
		current_scene.get_node("Entities").add_child(bug)
		bug.global_position = car.global_position+d
		mgr.initialize_enemy_properties(bug)
		bug.set_process(false)
		return bug
	mgr._update_patrol(209.0)
	var near: Node2D = add.call(Vector2(52,0))
	_check(not has_group("fast_runner"),"前 210 秒不投放飞掠虫")
	mgr._update_patrol(210.0)
	var fast: Node2D = add.call(Vector2(129,-52))
	var third: Node2D = add.call(Vector2(240,0))
	_check(fast.is_in_group("fast_runner") and not third.is_in_group("fast_runner"),"替换一只普通虫，有在场上限")
	var candidates: Array[Node2D] = [near,fast]
	_check(gun._choose_target(car.global_position,candidates)==near,"普通弹优先近靶")
	_check(load("res://demo/ammunition.gd").equip("guided",10),"换炮射导弹")
	gun._on_upgrade_added("",root.get_node("GameManager").current_upgrades)
	_check(gun._choose_target(car.global_position,candidates)==fast,"炮射导弹转向高速虫")
	var layer := get_first_node_in_group("foreground_layer")
	rack._on_timeout()
	var missile := layer.get_child(-1)
	_check("target" in missile and missile.target==fast,"外挂导弹优先高速虫")
	if "target" in missile: missile.queue_free()
	near.queue_free()
	third.queue_free()
	await physics_frame
	fast.set_process(true)
	var peak := 0.0
	for i in 13:
		await physics_frame
		peak = maxf(peak,fast.velocity.length())
	_check(peak>290,"飞掠实测速率 %.1f" % peak)
	gun.get_node("Timer").stop()
	gun.set_physics_process(true)
	var fired := false
	for i in 80:
		await physics_frame
		if not gun.get_node("Timer").is_stopped(): fired=true
		if not is_instance_valid(fast): break
	_check(fired and not is_instance_valid(fast) and current_scene.patrol_kills==1,"真实炮塔追击飞掠虫并击杀")
	unload_current_scene()
	for i in 12: await process_frame
	print("FAST ", "FAIL" if failed else "PASS")
	quit(1 if failed else 0)
