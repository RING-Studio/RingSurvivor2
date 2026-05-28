extends Area2D
class_name TerrainZone
## 地形区域 — 放置在关卡场景中，玩家进入时影响车辆速度和抓地力
## 用法：在关卡 .tscn 中创建 Area2D + CollisionShape2D，挂载此脚本，设置导出变量

## 地形类型（用于调试显示）
@export var terrain_name: String = "soft_sand"

## 速度倍率（1.0 = 无影响，0.75 = 减速25%，1.1 = 加速10%）
@export var speed_multiplier: float = 0.75

## 抓地力倍率（1.0 = 正常，0.6 = 容易漂移，1.3 = 更抓地）
@export var grip_multiplier: float = 0.7

## 是否也影响敌人速度（乘到敌人 VelocityComponent.max_speed 上）
@export var affects_enemies: bool = true

## 敌人速度倍率（仅当 affects_enemies=true 时生效）
@export var enemy_speed_multiplier: float = 0.8

var _player_inside: bool = false
var _affected_enemies: Array[Node2D] = []

## 静态栈：追踪玩家当前所在的所有地形区域（后进优先）
static var _active_terrain_stack: Array[TerrainZone] = []


func _ready() -> void:
	if not body_entered.is_connected(_on_body_entered):
		body_entered.connect(_on_body_entered)
	if not body_exited.is_connected(_on_body_exited):
		body_exited.connect(_on_body_exited)


func _exit_tree() -> void:
	_active_terrain_stack.erase(self)
	for enemy in _affected_enemies.duplicate():
		if is_instance_valid(enemy):
			_restore_enemy(enemy)
	var player: Node = get_tree().get_first_node_in_group("player")
	if player:
		_apply_top_terrain(player)


func _on_body_entered(body: Node) -> void:
	if body.is_in_group("player") and not _player_inside:
		_player_inside = true
		_active_terrain_stack.append(self)
		_apply_top_terrain(body)
	
	if affects_enemies and body.is_in_group("enemy"):
		_slow_enemy(body)


func _on_body_exited(body: Node) -> void:
	if body.is_in_group("player") and _player_inside:
		_player_inside = false
		_active_terrain_stack.erase(self)
		_apply_top_terrain(body)
	
	if affects_enemies and body in _affected_enemies:
		_restore_enemy(body)


static func _apply_top_terrain(player: Node) -> void:
	"""应用栈顶地形（最后进入的区域优先），栈空则重置"""
	# 清理已释放的区域
	_active_terrain_stack = _active_terrain_stack.filter(func(z: TerrainZone) -> bool: return is_instance_valid(z))
	if _active_terrain_stack.size() > 0:
		var top: TerrainZone = _active_terrain_stack.back()
		if player.has_method("set_terrain"):
			player.set_terrain(top.speed_multiplier, top.grip_multiplier)
	else:
		if player.has_method("reset_terrain"):
			player.reset_terrain()


func _process(_delta: float) -> void:
	# 定期清理已死亡的敌人引用
	if _affected_enemies.size() > 0:
		_affected_enemies = _affected_enemies.filter(func(e: Node2D) -> bool: return is_instance_valid(e))


func _slow_enemy(enemy: Node2D) -> void:
	if enemy in _affected_enemies:
		return
	_affected_enemies.append(enemy)
	var vc: Node = enemy.get_node_or_null("VelocityComponent")
	if vc:
		if not enemy.has_meta("_terrain_original_max_speed"):
			enemy.set_meta("_terrain_original_max_speed", vc.max_speed)
		vc.max_speed = int(float(vc.max_speed) * enemy_speed_multiplier)


func _restore_enemy(enemy: Node2D) -> void:
	_affected_enemies.erase(enemy)
	if not is_instance_valid(enemy):
		return
	var vc: Node = enemy.get_node_or_null("VelocityComponent")
	if vc and enemy.has_meta("_terrain_original_max_speed"):
		vc.max_speed = int(enemy.get_meta("_terrain_original_max_speed"))
		enemy.remove_meta("_terrain_original_max_speed")
