extends AudioStreamPlayer
## 低音量的四缸引擎底声。声源整周期循环，不占用关卡的随机数序列。
const RATE = 22050
var motion: Node
var _revs: float = 0.0


func _ready() -> void:
	if AudioServer.get_driver_name() == "Dummy":
		set_process(false)
		return
	var pcm = PackedByteArray()
	pcm.resize(RATE * 2)
	var random = RandomNumberGenerator.new()
	random.seed = 725
	var hiss = 0.0
	for i in RATE:
		var t: float = i * TAU / RATE
		hiss = lerpf(hiss, random.randf_range(-1, 1), 0.12)
		var phase = 44 * t + 0.19 * sin(11 * t) + 0.15 * sin(2 * t)
		var sample = 0.45 * sin(phase) + 0.28 * sin(phase * 2) + 0.14 * sin(phase * 3)
		sample = sample * (0.80 + 0.12 * sin(22 * t)) + 0.28 * hiss
		pcm.encode_s16(i * 2, roundi(sample * 30500))
	var wav = AudioStreamWAV.new()
	wav.mix_rate = RATE
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.data = pcm
	wav.loop_end = RATE
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	stream = wav
	bus = &"Sound"
	volume_db = -31
	play()


func _process(delta: float) -> void:
	if not is_instance_valid(motion):
		stop()
		set_process(false)
		return
	var speed: float = motion.get_speed_ratio()
	var throttle: float = absf(Input.get_action_strength("up") - Input.get_action_strength("down"))
	_revs = lerpf(_revs, 0.72 * speed + 0.28 * throttle, 1.0 - exp(-5.0 * delta))
	pitch_scale = 0.76 + _revs * 1.31
	volume_db = -31 + _revs * 6 + (1 if motion.is_drifting else 0)
