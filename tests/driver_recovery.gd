extends SceneTree
## 首局轮车顶岩复现。正对路障启动，再从远处加速冲向同一块石头。
var failed := false

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var kit = load("res://demo/loadout.gd").new()
	kit.preset(0)
	kit.select_gun(1)
	kit.slots[3]="external_missile"
	kit.deploy()
	change_scene_to_file("res://demo/patrol.tscn")
	await scene_changed
	current_scene.get_node("EnemyManager").process_mode=Node.PROCESS_MODE_DISABLED
	var car: CharacterBody2D = current_scene.get_node("Entities/Player")
	car.get_node("Abilities").process_mode=Node.PROCESS_MODE_DISABLED
	for i in 12: await physics_frame
	var obstacle := load("res://scenes/Levels/LevelDesert/patrol_cover.gd").new() as Node2D
	obstacle.position = Vector2(9600,5400)
	obstacle.radius = 28
	current_scene.add_child(obstacle)
	for distance in [43,230]:
		var driver = load("res://tests/driver_assist.gd").new()
		car.global_position = obstacle.position - Vector2(distance,0)
		car.rotation=0
		car.velocity=Vector2.ZERO
		car.velocity_component.current_speed = 0
		car.velocity_component._move_direction_angle = 0
		var back := 0.0
		var stopped := 0
		for i in 420:
			if i % 9 == 0:
				driver.drive(car,true,0.0,0.15)
			await physics_frame
			if Input.is_action_pressed("up") and Input.is_action_pressed("down"):
				failed = true
			back=maxf(back,obstacle.position.x-distance-car.position.x)
			if i>48 and car.velocity.length()<2.0: stopped+=1
		driver.pedals(0,0)
		var cleared := obstacle.position.distance_to(car.position)
		print("START ",distance," back=",back," clearance=",cleared," stopped=",stopped," reversals=",driver.reversals)
		if cleared<140.0 or (distance==43 and back < 18) or (distance==230 and driver.reversals>0):
			failed=true
	unload_current_scene()
	await process_frame
	print("DRIVER ", "FAIL" if failed else "PASS")
	quit(int(failed))
