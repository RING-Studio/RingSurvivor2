extends "res://scenes/game_object/tank_enemy/tank_enemy.gd"
## 全覆甲使主炮伤害取决于穿深。冲撞仍走首领的质量和反伤计算。

const ARMOR_MM := 260


func _ready() -> void:
	super()
	add_to_group("range_heavy")
	armor_thickness = ARMOR_MM
	armorCoverage = 1.0
	enemy_rank = EnemyRank.BOSS
	hard_attack_depth_mm = 30
	base_damage = 3
	velocity_component.max_speed = 27
