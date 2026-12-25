extends Node2D

var _radius: float = 60.0
const LIFETIME := 0.42
var _elapsed: float = 0.0


func setup(p_radius: float) -> void:
	_radius = p_radius

func _ready():
	z_index = 5


func _process(delta: float):
	_elapsed += delta
	queue_redraw()
	if _elapsed >= LIFETIME:
		queue_free()


func _draw():
	var progress := clampf(_elapsed / LIFETIME,0.0,1.0)
	var fade := 1.0-progress
	var wave := 1.0-pow(fade,5.0)
	var radius := _radius * wave
	draw_circle(Vector2.ZERO,radius,Color(0.99,0.41,0.08,0.18*fade))
	draw_arc(Vector2.ZERO,radius,0,TAU,52,Color(0.91,0.24,0.05,fade),1.7*fade,true)
	draw_arc(Vector2.ZERO,radius*0.85,0,TAU,52,Color(1,0.88,0.52,fade),2.5*fade,true)
	for i in 16:
		var direction := Vector2.from_angle(i*2.40)
		var spread := _radius*(0.47+0.49*float(i%5)/4.0)
		var drop := direction*spread*(1.0-fade*fade)
		drop.y -= 11.0*sin(progress*PI)
		draw_line(drop-direction*fade*8.0,drop,Color(0.81,0.16,0.04,fade),3.0*fade,true)
		draw_circle(drop,fade*2.3,Color(1,0.79,0.19,fade))
	draw_circle(Vector2.ZERO,17.0*fade*fade,Color(1,0.89,0.58,fade*fade))
