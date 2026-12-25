extends Area2D
class_name HurtboxComponent

signal hit

@export var health_component: Node

var floating_text_scene = preload("res://scenes/ui/floating_text.tscn")
var _last_armor_tag: String = ""
var _armor_tag_until: int = 0


## 瞬时脉冲和落点技能以命中当刻的敌人位置为准。刚生成的 Area2D
## 在下一次 physics_frame 信号到来时仍可能没有重叠缓存。
static func targets_in_radius(tree: SceneTree, center: Vector2, radius: float,
		group: StringName = &"enemy") -> Array[Node2D]:
	var targets: Array[Node2D] = []
	var rr := radius * radius
	for enemy: Node2D in tree.get_nodes_in_group(group):
		if enemy.is_queued_for_deletion() or enemy.global_position.distance_squared_to(center) > rr:
			continue
		var hurtbox := enemy.get_node_or_null("HurtboxComponent") as HurtboxComponent
		if hurtbox and hurtbox.health_component and hurtbox.health_component.current_health > 0:
			targets.append(enemy)
	return targets


func _ready():
	# 不再自动连接 area_entered，由外部自己处理伤害
	pass

func apply_damage(amount: float, damage_source: String = "weapon", is_critical: bool = false, armor_tag: String = ""):
	"""
	应用伤害
	damage_source: "weapon" | "accessory" | "bleed"
	is_critical: 是否暴击
	"""
	var floating_text = floating_text_scene.instantiate() as Node2D
	var foreground_layer: Node = get_tree().get_first_node_in_group("foreground_layer")
	if foreground_layer:
		foreground_layer.add_child(floating_text)
	elif get_tree().current_scene:
		get_tree().current_scene.add_child(floating_text)
	else:
		add_child(floating_text)
	floating_text.global_position = global_position + (Vector2.UP * 16)
	
	var final_amount: float = amount
	var parent_node: Node = get_parent()
	if parent_node and parent_node.has_meta("sonar_marked_until_msec"):
		var until: int = int(parent_node.get_meta("sonar_marked_until_msec"))
		if GameManager.combat_time_msec < until:
			var bonus: float = float(parent_node.get_meta("sonar_marked_bonus", 0.0))
			if bonus > 0.0:
				final_amount *= (1.0 + bonus)
	if health_component != null:
		health_component.damage(final_amount)
	
	var format_string = "%0.1f"
	if round(final_amount) == final_amount:
		format_string = "%0.0f"
	
	# 根据伤害来源和是否暴击确定颜色
	var color = DamageTextHelper.get_color(damage_source, is_critical)
	var caption: String = format_string % final_amount
	if not armor_tag.is_empty():
		# 机炮连射时每个目标只在首次命中或穿甲状态变化时提示，避免整屏重复文字。
		color = Color("8cf9ec") if armor_tag == "击穿" else Color("ead2b7")
		if _last_armor_tag != armor_tag or GameManager.combat_time_msec >= _armor_tag_until:
			caption = armor_tag + " " + caption
			_last_armor_tag = armor_tag
			_armor_tag_until = GameManager.combat_time_msec + 850
	floating_text.call_deferred("start", caption, color)
	
	# hit 信号仅对武器伤害触发，用于播放受击音效等；配件/流血不触发
	if damage_source == "weapon":
		hit.emit()
