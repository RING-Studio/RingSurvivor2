extends Node2D

## 每门机炮只用一个画布和两路短音。多弹道共享炮口，命中只保留最近的可见火星。
const FX = preload("res://scenes/effects/ordnance_fx.gd")
const FLASH_TIME: float = 0.075
const SPARK_TIME: float = 0.17
const MAX_SPARKS: int = 12
const SAMPLE_RATE: int = 22050

class Spark:
	var point: Vector2
	var angle: float
	var critical: bool
	var killed: bool
	var pierced: bool
	var tint: Color
	var age: float = 0.0

var _sparks: Array[Spark] = []
var _flash_left: float = 0.0
var _muzzle: Vector2
var _direction: Vector2
var _shot: AudioStreamPlayer
var _hit: AudioStreamPlayer
var _blast: AudioStreamPlayer
var caliber: float = 1.0


func _ready() -> void:
	top_level = true
	global_transform = Transform2D.IDENTITY
	z_index = 2
	if AudioServer.get_driver_name() != "Dummy":
		_shot = _make_voice(true)
		_hit = _make_voice(false)
		if caliber > 1.0:
			_shot.pitch_scale = 1.0 / caliber
			_shot.volume_db = -6.0
			_blast = _make_voice(true)
			_blast.pitch_scale = 0.36
			_blast.volume_db = -5.0


func blast(point: Vector2) -> void:
	if _blast and get_viewport_rect().has_point(get_canvas_transform() * point):
		_blast.play()


func fire(origin: Vector2, direction: Vector2, tip := Vector2.INF) -> void:
	# 同一轮取第一条真实弹道，风车和乱射也不再额外抽取方向。
	if _flash_left > 0.0:
		return
	_muzzle = tip if tip.is_finite() else origin + direction * (17.0 if caliber > 1.0 else 12.0)
	_direction = direction
	_flash_left = FLASH_TIME * caliber
	if _shot:
		_shot.play()
	queue_redraw()


func impact(point: Vector2, direction: Vector2, critical: bool, killed: bool, pierced: bool, kind: String) -> void:
	if not get_viewport_rect().has_point(get_canvas_transform() * point):
		return
	var spark: Spark = Spark.new()
	spark.point = point
	spark.angle = direction.angle()
	spark.critical = critical
	spark.killed = killed
	spark.pierced = pierced
	spark.tint = FX.tint(kind) if pierced else Color("ff854b")
	if _sparks.size() >= MAX_SPARKS:
		_sparks.pop_front()
	_sparks.append(spark)
	# 死亡组件另有碎裂声；普通命中不抢占前一声，暴击提高音调。
	if _hit and not killed and not _hit.playing:
		_hit.pitch_scale = 1.32 if critical else (1.0 if pierced else .72)
		_hit.play()
	queue_redraw()


func _process(delta: float) -> void:
	if _flash_left <= 0.0 and _sparks.is_empty():
		return
	_flash_left -= delta
	for spark: Spark in _sparks:
		spark.age += delta
	while not _sparks.is_empty() and _sparks[0].age >= SPARK_TIME:
		_sparks.pop_front()
	queue_redraw()


func _draw() -> void:
	if _flash_left > .001:
		# 在炮口局部空间绘制。万像素地图上用世界坐标计算小三角面积会丢精度。
		draw_set_transform(_muzzle, _direction.angle(), Vector2.ONE * caliber)
		# 先闪亮再收束，避免 30 FPS 下首个渲染帧的火焰已经缩成一个点。
		var elapsed := 1.0 - _flash_left / (FLASH_TIME * caliber)
		_draw_muzzle(1.0 - elapsed * elapsed)
	for spark in _sparks:
		draw_set_transform(spark.point, spark.angle)
		_draw_spark(spark)


func _draw_muzzle(fade: float) -> void:
	var length := 4.0 + 10.0 * fade
	var center := Vector2(length * .38, 0.0)
	draw_circle(center, 6.5 * fade, Color(1.0, .55, .12, .44 * fade))
	if caliber > 1.0:
		for side: float in [-1.0, 1.0]:
			# 制退器两侧喷出的火焰更短，烟尘在火光退去后继续扩散。
			var jet := Vector2(2.0, side * (8.0 - 2.0 * fade))
			var dust := Color(.42, .31, .21, .62 * fade * (1.0 - fade))
			for i in 4:
				var puff := jet * (.27 + .17 * i) + Vector2(sin(i * 4.0 + side), .22 * i)
				draw_circle(puff, 3.25 - 1.66 * fade, dust)
			FX.Streak.render(self, jet, Vector2.ZERO, 2.2 * fade, Color(1.0, .76, .21, fade))
	var side := Vector2.DOWN * 2.9 * fade
	var tip := Vector2.RIGHT * length
	draw_colored_polygon(PackedVector2Array([
		Vector2.ZERO, center - 1.5 * side, center * 1.3 - .36 * side, tip,
		center * 1.5 + .28 * side, center + 1.35 * side]), Color(1.0, .41, .08, fade))
	FX.Streak.render(self, tip, Vector2.ZERO, 2.2 * fade, Color(FX.HOT, fade))
	draw_circle(center, 1.8 * fade, Color(FX.HOT, fade))


func _draw_spark(spark: Spark) -> void:
	var t := spark.age / SPARK_TIME
	var fade := 1.0 - t
	var fan := 0.0 if spark.pierced else PI
	var color := Color("ffce26") if spark.critical else spark.tint
	var size := (1.0 + .38 * (caliber - 1.0)) * (1.3 if spark.killed else 1.0)
	if t < .48:
		var flash := 1.0 - t / .48
		draw_circle(Vector2.ZERO, 5.5 * size * flash, Color(color, flash * .44))
		draw_circle(Vector2.ZERO, 2.5 * size * flash, FX.HOT)
	if spark.pierced:
		FX.Streak.render(self, Vector2(-3.0,0), Vector2(11.0 * size,0), 1.1, Color(color, fade))
	else:
		draw_arc(Vector2.ZERO, 5.0 + t * 3.0, 2.18, 4.1, 10, Color(color, fade), 1.65, true)
	var count := 8 if spark.killed or spark.critical else 5
	for i in count:
		# 击穿沿弹道射出，未穿从甲面反溅。轻重炮使用相同视觉语义。
		var ray := Vector2.from_angle(fan + (i - (count - 1) * .5) * 2.65 / count)
		var reach := (11.0 + sin(i * 4.8 + spark.angle) * 4.5) * size
		var tip := ray * reach * (1.0 - fade * fade)
		var tail := tip - ray * reach * .41 * fade
		FX.Streak.render(self, tail, tip, 1.15, Color(color, fade))
		draw_circle(tip, 1.0 * fade, Color(FX.HOT, fade))


func _make_voice(shot: bool) -> AudioStreamPlayer:
	# 初始化时合成一次。开火的低频下滑与命中的短促金属声共用独立噪声源。
	var noise: RandomNumberGenerator = RandomNumberGenerator.new()
	noise.seed = 1702
	var pcm: PackedByteArray = PackedByteArray()
	var samples: int = int(SAMPLE_RATE * (0.14 if shot else 0.075))
	pcm.resize(samples * 2)
	for i: int in range(samples):
		var t: float = float(i) / SAMPLE_RATE
		var phase: float = 92.0 * t + 2.0 * (1.0 - exp(-90.0 * t)) if shot else 1380.0 * t
		var tone: float = sin(TAU * phase) * (0.52 if shot else 0.25)
		var crack: float = noise.randf_range(-0.48, 0.48) * exp(-38.0 * t)
		var envelope: float = minf(1.0, t * 1500.0) * exp((-36.0 if shot else -75.0) * t)
		pcm.encode_s16(i * 2, int((tone + crack) * envelope * 32767.0))
	var sound: AudioStreamWAV = AudioStreamWAV.new()
	sound.format = AudioStreamWAV.FORMAT_16_BITS
	sound.mix_rate = SAMPLE_RATE
	sound.data = pcm
	var voice: AudioStreamPlayer = AudioStreamPlayer.new()
	voice.stream = sound
	voice.bus = &"Sound"
	voice.volume_db = -10.0 if shot else -13.0
	add_child(voice)
	return voice
