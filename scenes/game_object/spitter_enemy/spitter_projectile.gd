extends Node2D

# 喷射者弹丸
const Cover = preload("res://scenes/Levels/LevelDesert/patrol_cover.gd")

var _direction: Vector2 = Vector2.RIGHT
var _speed: float = 150.0
var _damage: float = 2.0
var _lifetime: float = 3.0
var _elapsed: float = 0.0
var _depth_mm: int = 0
const HIT_RADIUS: float = 8.0


func setup(p_direction: Vector2, p_speed: float, p_damage: float, p_lifetime: float, depth_mm: int = 0) -> void:
	_depth_mm = depth_mm
	_direction = p_direction
	_speed = p_speed
	_damage = p_damage
	_lifetime = p_lifetime

func _ready():
	z_index = 3


func _process(delta: float):
	_elapsed += delta
	if _elapsed >= _lifetime:
		queue_free()
		return

	var origin := global_position
	global_position += _direction * _speed * delta
	# 酸液的腐蚀穿深只用于车甲。用整帧位移判定，低帧率下也不能穿过岩壁。
	if Cover.intercept(get_tree(), origin, global_position, 0.0) != Vector2.INF:
		queue_free()
		return

	# 碰撞检测：检查与玩家的距离
	var player = get_tree().get_first_node_in_group("player") as Node2D
	if player:
		var dist: float = global_position.distance_to(player.global_position)
		if dist <= HIT_RADIUS:
			# 命中玩家
			if player.has_node("HealthComponent"):
				var player_health = player.get_node("HealthComponent")
				player_health.damage(_damage, {"depth_mm": _depth_mm, "damage_source": "enemy_shot"})
			queue_free()
			return

	queue_redraw()


func _draw():
	var color := Color("ff663c") if _depth_mm > 300 else Color("8edf53")
	draw_line(Vector2.ZERO, -_direction * 12.0, Color(color, 0.6), 3.0)
	draw_circle(Vector2.ZERO, 5.0, Color("532c28"))
	draw_circle(Vector2.ZERO, 4.0, color)
	draw_circle(Vector2.ZERO, 1.8, Color("ffe990"))
