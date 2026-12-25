extends Node2D


func _ready():
	pass


func start(text: String, color: Color = Color(1, 1, 1, 1)):
	$Label.text = text
	$Label.modulate = color
	
	# 在 3.5 倍的战斗镜头中保持屏幕字号，避免连射时遮住整辆车。
	var camera: Camera2D = get_viewport().get_camera_2d()
	var unit: Vector2 = Vector2.ONE / camera.zoom if camera else Vector2.ONE
	scale = Vector2.ZERO
	
	var tween = create_tween()
	tween.set_parallel()
	
	tween.tween_property(self, "global_position", global_position + (Vector2.UP * 16), .3)\
	.set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tween.chain()
	
	tween.tween_property(self, "global_position", global_position + (Vector2.UP * 48), .5)\
	.set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_CUBIC)
	tween.tween_property(self, "scale", Vector2.ZERO, .5)\
	.set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_CUBIC)
	tween.chain()
	
	tween.tween_callback(queue_free)
	
	var scale_tween = create_tween()
	scale_tween.tween_property(self, "scale", unit * 1.25, .15)\
	.set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	scale_tween.tween_property(self, "scale", unit, .15)\
	.set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_CUBIC)
