extends Area2D
class_name TerrainZone
## 地形区域 — 放置在关卡场景中，玩家进入时影响车辆速度和抓地力
## 用法：在关卡 .tscn 中创建 Area2D + CollisionShape2D，挂载此脚本，设置导出变量

## 地形 ID（驾驶仪表使用）
@export var terrain_name: String = "soft_sand"

## 速度倍率（1.0 = 无影响，0.75 = 减速25%，1.1 = 加速10%）
@export var speed_multiplier: float = 0.75

## 抓地力倍率（1.0 = 正常，0.6 = 容易漂移，1.3 = 更抓地）
@export var grip_multiplier: float = 0.7

## 是否也影响敌人速度（与冲锋、烟雾等状态独立计算）
@export var affects_enemies: bool = true

## 敌人速度倍率（仅当 affects_enemies=true 时生效）
@export var enemy_speed_multiplier: float = 0.8

## 记录本区的对象，地形被卸载时主动撤销影响。地形栈由每个移动组件独立持有。
var _occupants: Dictionary[Node, bool] = {}


func _ready() -> void:
	if not body_entered.is_connected(_on_body_entered):
		body_entered.connect(_on_body_entered)
	if not body_exited.is_connected(_on_body_exited):
		body_exited.connect(_on_body_exited)


func _exit_tree() -> void:
	for body in _occupants.keys():
		if is_instance_valid(body):
			_on_body_exited(body)
	_occupants.clear()


func _on_body_entered(body: Node) -> void:
	var is_player: bool = body.is_in_group("player")
	if _occupants.has(body) or not (is_player or (affects_enemies and body.is_in_group("enemy"))):
		return
	var vc: Node = body.get_node_or_null("VelocityComponent")
	if not vc:
		return
	_occupants[body] = is_player
	vc.terrain_zones.append(self)
	_apply_top_terrain(body, vc, is_player)


func _on_body_exited(body: Node) -> void:
	if not _occupants.has(body):
		return
	var is_player: bool = _occupants[body]
	_occupants.erase(body)
	var vc: Node = body.get_node_or_null("VelocityComponent")
	if vc:
		vc.terrain_zones.erase(self)
		_apply_top_terrain(body, vc, is_player)


static func _apply_top_terrain(body: Node, vc: Node, is_player: bool) -> void:
	# 后进入的区域优先，不叠乘。离开时恢复仍然覆盖该对象的最近一层。
	var top: TerrainZone = null if vc.terrain_zones.is_empty() else vc.terrain_zones.back()
	if not is_player:
		vc.terrain_speed_multiplier = top.enemy_speed_multiplier if top else 1.0
	elif top:
		body.set_terrain(top.speed_multiplier, top.grip_multiplier, top.terrain_name)
	else:
		body.reset_terrain()
