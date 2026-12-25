extends SceneTree
## 用 ../qa/ 的空 APPDATA 运行 --fixed-fps 60 --script res://tests/creature_motion.gd
## 图形模式追加 -- capture，可逐帧检查静立、交替步态、蓄力与后坐的原画接缝。
const KINDS := ["sand_scarab","spore_caster","charger_enemy","bomber_enemy","tank_enemy","spitter_enemy","needle_lancer"]
const STEP := 1.0 / 60.0
const ZOOM := 14.5
var failures := 0
var actors: Array[CharacterBody2D] = []
var shots := false


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, description: String) -> void:
	if not ok:
		push_error(description)
		failures += 1


func _capture(label: String) -> void:
	if shots:
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("user://" + label + ".png")


func _run() -> void:
	if not OS.get_user_data_dir().replace("\\","/").contains("/qa/"):
		push_error("仅在 qa 下的独立存档运行")
		quit(2)
		return
	shots = OS.get_cmdline_user_args().has("capture")
	var field := Node2D.new()
	root.add_child(field)
	current_scene = field
	root.canvas_transform = Transform2D(0.0,Vector2.ONE*ZOOM,0.0,Vector2.ZERO)
	var backdrop := ColorRect.new()
	backdrop.position = Vector2(-120,-120)
	backdrop.size = Vector2(1920,1080)
	backdrop.color = Color("ca9055")
	field.add_child(backdrop)
	for i in KINDS.size():
		var scene: PackedScene = load("res://scenes/game_object/%s/%s.tscn" % [KINDS[i],KINDS[i]])
		var actor: CharacterBody2D = scene.instantiate()
		actor.position = Vector2(240+(i%4)*480+(120 if i>=4 else 0), 270 if i<4 else 800)/ZOOM
		field.add_child(actor)
		actor.set_process(false)
		actors.append(actor)
		var motion: Node2D = actor.motion
		_check(motion.rig.torso != null and motion.rig.legs.size() >= 3,"身体和关节 " + KINDS[i])
		for leg in motion.rig.legs:
			_check(leg.upper and leg.lower,"双关节 " + KINDS[i])
		_check(actor.get_node("DeathComponent").sprite.texture == actor.visuals.get_node("Sprite2D").texture,"保留死亡素材")
		motion.step(STEP,Vector2.LEFT)
		_check(is_zero_approx(actor.visuals.rotation),"图集朝左")
	for i in 5:
		await process_frame
	await _capture("idle")
	for frame in 40:
		for actor in actors:
			actor.global_position.x -= 1.0
			actor.motion.step(STEP,Vector2.LEFT)
		root.canvas_transform.origin.x += ZOOM
		if frame in [12,19]:
			await _capture("step%d" % frame)
	for actor in actors:
		_check(actor.motion.stride_weight > 0.99,"移动时摆腿")
		for j in 10:
			actor.motion.step(STEP,Vector2.LEFT,(j+1.0)*0.1)
		_check(is_zero_approx(actor.motion.stride_weight),"停止后足部制动")
	await _capture("windup")
	for actor in actors:
		actor.motion.release()
		actor.motion.step(STEP,Vector2.LEFT)
		_check(actor.motion.recoil > 0.8 and is_zero_approx(actor.motion.tension),"发射回弹")
	await _capture("fired")
	var bait := Node2D.new()
	bait.position = actors[0].position + Vector2.LEFT*20.0
	bait.add_to_group("player")
	field.add_child(bait)
	var scarab = actors[0].motion
	for j in 26:
		scarab.step(STEP,Vector2.LEFT)
		if j > 5 and sin(scarab._age*19.0) > 0.97:
			await _capture("bite")
	_check(scarab._bite > 0.99,"近车时张合口器")
	bait.free()
	for actor in actors:
		var body: Node2D = actor.get_node("CollisionShape2D")
		var position_before := body.global_position
		var muzzle_before: Vector2 = actor.visuals.global_position
		actor.health_component.damage(1.0)
		actor.motion.step(STEP,Vector2.RIGHT)
		_check(actor.motion.impact>0.0 and absf(actor.visuals.rotation) < 0.2,"受击反馈、不可瞬时掉头")
		for j in 80:
			actor.motion.step(STEP,Vector2.RIGHT)
		_check(is_zero_approx(actor.motion.impact) and is_zero_approx(actor.motion.recoil),"冲量衰减")
		_check(absf(angle_difference(actor.visuals.rotation,PI)) < 0.01,"转向新目标")
		_check(body.global_position == position_before and actor.visuals.global_position == muzzle_before,"碰撞与投射物起点固定")
		actor.global_position.y += 500
		actor.motion.step(STEP,Vector2.LEFT)
		_check(is_zero_approx(actor.visuals.rotation) and is_zero_approx(actor.motion.stride_weight),"重定位不产生假步幅")
		seed(1015000)
		var expected := randi()
		seed(1015000)
		_check_stride(actor,Vector2.LEFT)
		_check_stride(actor,Vector2.RIGHT)
		actor.scale = Vector2.ONE*1.5
		_check_stride(actor,Vector2.UP)
		_check(randi() == expected, "步态不消耗战斗随机数")
	unload_current_scene()
	for i in 4:
		await process_frame
	print("CREATURE MOTION ", "PASS" if failures == 0 else "FAIL")
	quit(mini(failures,1))


func _check_stride(actor: CharacterBody2D, travel: Vector2) -> void:
	var motion = actor.motion
	actor.global_position = Vector2(9400,5100)
	motion.step(STEP,Vector2.LEFT)
	var consecutive := 0
	var previous := {}
	var groups := 0
	for frame in 48:
		actor.global_position += travel*actor.scale.x
		motion.step(STEP,Vector2.LEFT)
		if frame < 10:
			continue
		for i in motion._feet.size():
			var foot = motion._feet[i]
			if not foot.planted:
				previous.erase(i)
				continue
			var leg = motion.rig.legs[i]
			var error: float = motion.to_global(foot.tip).distance_to(foot.anchor)
			_check(error < 0.01, "支撑足打滑 %s %.4f" % [actor.name,error])
			if previous.has(i):
				_check(previous[i] == foot.anchor,"着地期间锚点不随躯干移动")
				consecutive += 1
			previous[i] = foot.anchor
			groups |= 1 << int(leg.phase*2)
	_check(groups == 3 and consecutive > 10,"两组足交替着地 " + actor.name)
	_check(motion._prints[0].age < 0.4 or motion._prints[1].age < 0.4,"留下短暂的足迹")
	actor.global_position.x += 500.0
	motion.step(STEP,Vector2.LEFT)
	_check(motion._prints[0].age >= 1.0 and motion._prints[1].age >= 1.0,"调位清除旧足迹")
	for foot in motion._feet:
		_check(not foot.planted and is_zero_approx(foot.lift),"调位清空旧落脚点")
