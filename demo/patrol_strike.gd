extends Node2D
## 落点只在电台预警时确定一次。暂停、升级和失焦都冻结倒计时。
const FX = preload("res://scenes/effects/ordnance_fx.gd")
const Cover = preload("res://scenes/Levels/LevelDesert/patrol_cover.gd")
const BEEP = preload("res://Assets/audio/click2.ogg")
const IMPACT = preload("res://Assets/audio/impactMining_004.ogg")
var car: CharacterBody2D
var center := Vector2.ZERO
var radius := 86.0
var active := false
var remaining := 0.0
var kills := 0
var hits := 0
var impacts := 0
var _rng := RandomNumberGenerator.new()
var _warning := 3.2
var _sound := AudioStreamPlayer.new()
var _hud := Control.new()
var _after := 0.0
var _caught := 0
var _hit := false


func _ready() -> void:
	add_to_group("patrol_strike")
	_rng.seed = randi()
	remaining = _rng.randf_range(24.0,34.0)
	z_index = 3
	_sound.bus = &"Sound"
	add_child(_sound)
	_hud.position = Vector2(735,78)
	_hud.size = Vector2(450,48)
	_hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud.draw.connect(_draw_alert)
	get_parent().get_node("CanvasLayer").add_child(_hud)


func _play(sample: AudioStream, pitch: float, volume: float) -> void:
	if AudioServer.get_driver_name() == "Dummy": return
	_sound.stream = sample
	_sound.pitch_scale = pitch
	_sound.volume_db = volume
	_sound.play()


func _physics_process(delta: float) -> void:
	if not is_instance_valid(car) or GameManager.mission_resolved: return
	# 虫潮提示会占据时钟下方的第二行。
	if active or _after>0.0 or remaining<=delta:
		_hud.position.y = 128 if get_parent().get_node("EnemyManager").swarm_wave>0 else 78
	var before := remaining
	remaining -= delta
	if active:
		if remaining <= 0.0:
			_impact()
		elif ceili(before) != ceili(remaining):
			_play(BEEP,1.65-0.2*floorf(remaining),-9)
	elif remaining <= 0.0:
		_warn()
	elif _after > 0.0:
		_after -= delta
		_hud.queue_redraw()
		return
	else:
		return
	queue_redraw()
	_hud.queue_redraw()


func _warn() -> void:
	active = true
	radius = _rng.randf_range(80.0,94.0)
	_warning = 4.4 if car.current_terrain=="river" else 3.2
	remaining = _warning
	var offset := Vector2.from_angle(_rng.randf_range(0,TAU))*_rng.randf_range(12.0,42.0)
	center = car.global_position + offset + car.velocity.limit_length(100.0)*0.22
	global_position = center
	_play(BEEP,0.86,-8)


func _impact() -> void:
	active = false
	impacts += 1
	_caught = 0
	remaining = _rng.randf_range(26.0,44.0)
	_after = 1.6
	FX.blast(get_tree(),center,radius,"he")
	_play(IMPACT,0.64,-3)
	Cover.blast(get_tree(),center,radius)
	for enemy in HurtboxComponent.targets_in_radius(get_tree(),center,radius):
		var box: HurtboxComponent = enemy.get_node("HurtboxComponent")
		box.apply_damage(70.0,"artillery")
		if box.health_component.current_health <= 0:
			_caught += 1
	kills += _caught
	_hit = center.distance_squared_to(car.global_position) <= radius*radius
	if _hit:
		hits += 1
		car.health_component.damage(20.0,{"damage_source":"artillery"})


func _draw_alert() -> void:
	if not active and (_after <= 0 or (_caught==0 and not _hit)): return
	var msg := "炮击   %.1f 秒     引虫入圈，及时驶离" % (ceilf(remaining*10)/10.0)
	if not active:
		msg = ("车体中弹" if _hit else "已避开炮击") + "    /    清除 %d 只" % _caught
	var tint := Color("ff905f") if active or _hit else Color("a8f6ce")
	_hud.draw_rect(Rect2(0,0,450,48),Color("201e24f3"))
	_hud.draw_rect(Rect2(0,0,6,48),tint)
	_hud.draw_string(_hud.get_theme_default_font(),Vector2(0,33),msg,HORIZONTAL_ALIGNMENT_CENTER,450,23,tint)


func _draw() -> void:
	if not active: return
	var left := clampf(remaining/_warning,0.0,1.0)
	var tint := Color("ff4528").lerp(Color("ffac50"),left)
	draw_circle(Vector2.ZERO,radius,Color(1,0.17,0.06,0.12+0.07*cos(remaining*12)))
	draw_circle(Vector2.ZERO,radius,Color("5c261aca"),false,3,true)
	draw_circle(Vector2.ZERO,radius,Color("ff7041"),false,1.5,true)
	draw_arc(Vector2.ZERO,radius-4,-PI/2,TAU*left-PI/2,80,Color("ffeb9c"),2.4,true)
	for i in 24:
		var d := Vector2.from_angle(TAU*i/24)
		draw_line(d*(radius+2),d*(radius+(9 if i%6==0 else 4)),tint,1.8,true)
		if i % 6 == 0:
			draw_line(d*6,d*14,tint,1.8,true)
	draw_circle(Vector2.ZERO,8+left*(radius-11),Color(tint,0.8),false,1,true)
	if remaining < 0.33:
		var p := Vector2(50,-300)*pow(remaining/0.33,1.3)
		draw_line(p,p+Vector2(9,-54),tint,4,true)
		draw_line(p,p+Vector2(5,-30),Color("fff8ca"),2.4,true)
