extends RefCounted
## 四种主炮共用一次伤害结算。发射时已经计算全局伤害，这里只再计算目标、
## 暴击和装甲。depth 是毫米穿深，和一枚弹能穿过几个目标无关。

const Shell = preload("res://scenes/ability/shell_profile.gd")

static func apply(hurtbox: HurtboxComponent, base_damage: float, depth_bonus: int = 0,
		can_continue: bool = false, crit_chance: float = 0.0, crit_mult: float = 2.0,
		ammo: Dictionary = {}) -> Dictionary:
	var target := hurtbox.get_parent() as Node2D
	var health: Node = hurtbox.health_component
	if not target or not target.is_in_group("enemy") or not health or health.current_health <= 0:
		return {}

	var handler := WeaponUpgradeHandler.instance
	var crit_base: float = GameManager.get_global_crit_rate() + crit_chance
	var chance: float = crit_base
	if handler:
		handler.on_weapon_hit(target)
		base_damage = handler.get_target_damage_modifier(base_damage, target)
		chance = handler.get_crit_rate_modifier(crit_base, target)

	var critical := randf() < chance
	var depth: int = Shell.depth_mm(ammo, depth_bonus)
	if critical:
		if handler:
			crit_mult = handler.get_crit_damage_modifier(crit_mult, maxf(0.0, chance - crit_base))
			if handler.is_lethal_strike_active():
				crit_mult *= 2.0
			depth += roundi(handler.get_precision_bore_depth_bonus(true))
			handler.on_weapon_critical(target)
	elif handler:
		handler.on_non_crit_hit()

	var thickness: int = int(target.get("armor_thickness")) if "armor_thickness" in target else 0
	if "armor" in target and not "armor_thickness" in target:
		thickness = int(target.get("armor"))
	var coverage: float = 0.0
	if "armorCoverage" in target:
		coverage = float(target.get("armorCoverage"))
	elif "armor_coverage" in target:
		coverage = float(target.get("armor_coverage"))
	# 少数旧场景仍以百分数保存覆甲率。
	if coverage > 1.0:
		coverage *= 0.01
	var reduction: float = 0.0
	if "hardAttackDamageReductionPercent" in target:
		reduction = float(target.get("hardAttackDamageReductionPercent"))

	var hard: float = ammo.hard if ammo.has("hard") else GameManager.get_player_hard_attack_multiplier_percent()
	var soft: float = ammo.soft if ammo.has("soft") else GameManager.get_player_soft_attack_multiplier_percent()
	var weak_spot: bool = ammo.get("id") == "sap" and thickness >= depth and randf() < 0.30
	if weak_spot:
		depth = thickness + 1
	var core: int = GameManager.current_upgrades.get("tank_gun_depth", {}).get("level", 0)
	if core > 0:
		hard *= 1.0 + core * UpgradeEffectManager.get_config("tank_gun_depth").hard_attack_per_level
	var damage: float = GlobalFomulaManager.calculate_damage(base_damage, hard,
		soft, depth, thickness,
		clampf(coverage, 0.0, 1.0), clampf(reduction, 0.0, 1.0))
	if critical:
		damage *= crit_mult
	var pierced := depth > thickness
	var tag := ""
	if thickness >= 10 and coverage > 0.0:
		tag = "弱点" if weak_spot else ("击穿" if pierced else "未穿")
	hurtbox.apply_damage(damage, "weapon", critical, tag)
	if handler:
		if can_continue and pierced and health.current_health > 0:
			var fragment: float = handler.get_shock_fragment_damage(damage, true)
			if fragment > 0.0:
				hurtbox.apply_damage(fragment, "weapon", false)
		if health.current_health <= 0:
			handler.on_enemy_killed(target)
			if critical:
				handler.on_enemy_killed_by_critical(target)
	return {"damage": damage, "critical": critical, "killed": health.current_health <= 0, "pierced": pierced}
