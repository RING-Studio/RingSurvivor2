extends RefCounted
const Ammo = preload("res://demo/ammunition.gd")
## 弹药面板和实弹读取同一行。伤害、穿深给出基础值，局内强化在此基础上叠加。
const GUNS := ["machine_gun", "tank_gun", "howitzer", "breacher"]
const TYPES := [
	{
		"ap": {"hint": "高速直射，压制轻甲"},
		"he": {"damage": 5, "depth": 5, "radius": 1.4, "hard": 0.2, "soft": 1.0, "hint": "命中炸开，压制密集轻敌"},
		"apfsds": {"depth": 125, "hard": 1.1, "soft": 0.35, "pierce": 1, "hint": "穿甲弹链，多贯穿一个目标"},
	},
	{
		"ap": {"hint": "直线贯穿，初始最多命中三只"},
		"he": {"damage": 25, "depth": 12, "radius": 2.7, "hard": 0.3, "soft": 1.0, "hint": "命中首个目标爆炸"},
		"apfsds": {"depth": 360, "hard": 1.2, "soft": 0.25, "pierce": 2, "hint": "高穿深，多贯穿两个目标"},
		"guided": {"damage": 29, "depth": 250, "hard": 1.0, "soft": 0.5, "radius": 2.35, "speed": 420, "hint": "炮射追踪，丢失目标后重新锁定"},
	},
	{
		"he": {"radius": 3.5, "hint": "越过掩体，曲射覆盖虫群"},
		"ap": {"depth": 90, "hard": 0.85, "soft": 0.38, "radius": 1.95, "hint": "小范围曲射，适合中甲"},
		"sap": {"depth": 85, "hard": 1.0, "soft": 0.6, "radius": 3.0, "hint": "对重甲有 30% 概率命中弱点"},
		"heat": {"depth": 320, "hard": 1.45, "soft": 0.15, "radius": 1.75, "hint": "集中爆破，可从正面击穿重甲"},
	},
	{
		"he": {"radius": 3.25, "hint": "近距重爆破，冲撞掩护装填"},
		"heat": {"damage": 23, "depth": 230, "hard": 1.25, "soft": 0.32, "radius": 1.85, "hint": "牺牲伤害与范围，集中破甲"},
		"rocket": {"damage": 42, "depth": 80, "radius": 4.1, "reach": 9.0, "speed": 740, "hint": "火箭增程，扩大爆破范围与伤害"},
	},
]


static func get_profile(gun: int, shell: String) -> Dictionary:
	var stats: Dictionary = JsonManager.get_category_by_id("主武器类型", GUNS[gun])
	var kind: String = shell if TYPES[gun].has(shell) else ("ap" if gun < 2 else "he")
	var data := {"id": kind, "damage": float(stats.BaseDamage), "depth": int(stats.HardAttackDepthMm),
		"radius": 0.0, "reach": [200,300,300,90][gun] / GlobalFomulaManager.METERS_TO_PIXELS,
		"speed": float(stats.BulletVelocity), "pierce": 0, "hint": ""}
	data.merge(TYPES[gun][kind], true)
	data.damage_delta = data.damage - stats.BaseDamage
	data.depth_delta = data.depth - stats.HardAttackDepthMm
	return data


static func current(gun: int) -> Dictionary:
	var data := get_profile(gun, GameManager.get_meta("shell_id", ""))
	data.depth_delta += int(GameManager.get_meta("research_bonuses", {}).get("depth", 0))
	if data.id == Ammo.armor_round(gun) and GameManager.get_meta("training_id", "") == "fire":
		var lesson := GameManager.get_tree().current_scene
		if lesson and lesson.has_method("training_depth"):
			data.depth_delta += lesson.training_depth()
	# 保留发射时的装甲参数。弹体飞行期间换弹或升级不能改写在途弹。
	data.depth_mm = int(GameManager.get_player_hard_attack_depth_mm()) + int(data.depth_delta)
	if not data.has("hard"):
		data.hard = GameManager.get_player_hard_attack_multiplier_percent()
		data.soft = GameManager.get_player_soft_attack_multiplier_percent()
	return data


static func depth_mm(data: Dictionary, bonus := 0) -> int:
	if data.has("depth_mm"):
		return int(data.depth_mm) + bonus
	return int(GameManager.get_player_hard_attack_depth_mm()) + int(data.get("depth_delta", 0)) + bonus
