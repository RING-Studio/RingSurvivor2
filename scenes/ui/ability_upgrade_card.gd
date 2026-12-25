extends PanelContainer

signal selected(upgrade_id: String)
signal selection_started

const QUALITY = {
	"white": ["普通", Color("e6c399")],
	"blue": ["精良", Color("73c9ed")],
	"purple": ["稀有", Color("cd9cf6")],
	"red": ["传说", Color("ff8b71")],
}
var slot: int = 0
var _panel: StyleBoxFlat


@onready var name_label: Label = $%NameLabel
@onready var description_label: RichTextLabel = $%DescriptionLabel
@onready var level_label: RichTextLabel = $MarginContainer/VBoxContainer/HBoxContainer/VBoxContainer/LevelLabel
@onready var neworup_label: Label = $%NEWorUP
@onready var icon_texture_rect: TextureRect = $%Icon

var disabled = false
var upgrade_data: Dictionary


func _ready():
	gui_input.connect(on_gui_input)
	mouse_entered.connect(on_mouse_entered)
	mouse_exited.connect(func(): _panel.bg_color = Color("231f26"))
	_panel = get_theme_stylebox("panel").duplicate()
	add_theme_stylebox_override("panel", _panel)
	for control in find_children("*", "Control", true, false):
		control.mouse_filter = Control.MOUSE_FILTER_IGNORE


func play_in(delay: float = 0):
	modulate = Color.TRANSPARENT
	await get_tree().create_timer(delay).timeout
	if not disabled:
		pivot_offset = size * 0.5
		$AnimationPlayer.play("in")
	

func play_discard():
	disabled = true
	$AnimationPlayer.play("discard")


func set_upgrade_data(data: Dictionary):
	if data == null:
		return
	upgrade_data = data

	name_label.text = data.get("name", "未知强化")
	
	# 获取当前等级和最大等级
	var current_level = GameManager.current_upgrades.get(data["id"], {"level": 0})["level"]
	var max_level = data.get("max_level", -1)
	var next_level = current_level + 1
	
	# 处理描述文本，替换动态数值占位符
	var description = data.get("description", "")
	description = _process_description_placeholders(description, data["id"], next_level)
	description_label.text = description
	
	var rank: Array = QUALITY.get(data.get("quality", ""), QUALITY.white)
	var kind: String = "配件" if data.get("upgrade_type") == "accessory" else "强化"
	var source: String = data.get("exclusive_for", "")
	var tag: String = ""
	if not source.is_empty():
		var parent = AbilityUpgradeData.get_entry(source)
		tag = "     " + (str(parent.name) if parent else "主炮") + "专属"
	elif data.id in GameManager.get_brought_in_accessories():
		tag = "     随车配件"
	neworup_label.text = "  %d   /   %s%s%s" % [slot, rank[0], kind, tag]
	neworup_label.add_theme_font_size_override("font_size", 20 if tag.length() > 10 else 23)
	neworup_label.modulate = rank[1]
	_panel.border_color = rank[1]
	if max_level == 1:
		level_label.text = "单级强化" if kind == "强化" else "单级配件"
	elif current_level == 0:
		level_label.text = "新获得  ·  1 级"
	else:
		level_label.text = "%d 级  →  %d 级" % [current_level, next_level]
		if next_level == max_level:
			level_label.text += "（满级）"

	# 设置图标：从 AbilityUpgradeData 中获取
	var icon = AbilityUpgradeData.get_icon(data["id"])
	if icon != null:
		icon_texture_rect.texture = icon
	else:
		icon_texture_rect.texture = null


func select_card():
	if disabled or is_queued_for_deletion():
		return
	disabled = true
	selection_started.emit()
	$AnimationPlayer.play("selected")
	
	for other_card in get_parent().get_children():
		if other_card == self:
			continue
		other_card.play_discard()
	
	await $AnimationPlayer.animation_finished
	selected.emit(upgrade_data["id"])


func on_gui_input(event: InputEvent):
	if disabled:
		return

	if event.is_action_pressed("LeftClick"):
		select_card()


func on_mouse_entered():
	if disabled:
		return

	_panel.bg_color = Color("403440")
	$HoverAnimationPlayer.play("hover")

func _process_description_placeholders(description: String, upgrade_id: String, next_level: int) -> String:
	# 效果表用倍率保存百分比。只有百分比字段才乘 100，距离和秒数保留小数。
	var result: String = description
	var pattern: RegEx = RegEx.create_from_string("\\{([^}]+)\\}")
	for token: RegExMatch in pattern.search_all(description):
		var field: String = token.get_string(1).trim_suffix("_value")
		var value: float = _card_value(upgrade_id, field, next_level)
		# 破障设备的表值直接表示百分数，0.5 对应 0.5%。
		if (description.substr(token.get_end(), 1) == "%" and field != "breach_equip") or field == "fire_suppression_per_part":
			value *= 100.0
		var display: String = String.num(value, 2).trim_suffix(".0")
		if field == "heat_sink_cooling_desc":
			display += "%"
		result = result.replace(token.get_string(), "[color=#83e6c9]%s[/color]" % display)
	return result


var workshop_preview := false

func _owned_effect(id: String) -> float:
	if workshop_preview:
		return 0.0
	var level: int = GameManager.current_upgrades.get(id, {}).get("level", 0)
	return UpgradeEffectManager.get_effect(id, level)


func _card_value(id: String, field: String, level: int) -> float:
	# 主效果直接读取升级表，复合词条的其余数值分别计算，不改动当前配装。
	match field:
		"mobility_servos_reverse": return 0.08 * level
		"addon_armor_reduction": return UpgradeEffectManager.get_config(id)["pierce_reduction_per_level"] * level
		"sap_round_crit": return UpgradeEffectManager.get_config(id)["crit_damage_per_level"] * level
		"extra_ammo_rack_hp": return UpgradeEffectManager.get_config(id)["hp_penalty_per_level"] * level
		"long_barrel_damage_penalty": return UpgradeEffectManager.get_config(id)["damage_penalty_per_level"] * level
		"long_barrel_fire_rate", "mg_programmed_fire_rate": return UpgradeEffectManager.get_config(id)["fire_rate_per_level"] * level
		"tandem_heat_pierce": return UpgradeEffectManager.get_config(id)["pierce_multiplier_per_level"] * level
		"heat_sink_cooling_desc": return 0.5 * level * level

		# 由武器控制器处理的层数、射击间隔与副作用。
		"chain_fire_penalty": return 0.05 * level
		"chain_fire_max_stacks", "burst_fire_max_stacks": return 4 * level
		"scatter_shot_interval": return [10, 8, 7, 6, 5][level - 1]
		"scatter_shot_count": return [1, 1, 2, 2, 3][level - 1]
		"penetration_damage_penalty", "mg_heavy_round_penalty": return 0.10 * level
		"windmill_spread_damage_penalty", "windmill_speed_fire_rate": return 0.10 * level
		"windmill_spread", "mine_multi_damage_penalty", "mine_multi_deploy_count": return level
		"windmill_speed_rotation": return 0.30 * level
		"ricochet_chance": return 0.10 + 0.10 * level
		"spread_shot_damage_ratio": return [0.50, 0.40, 0.30][level - 1]
		"split_shot_count": return 1 + level
		"lethal_strike_interval": return [9, 7, 5, 3][level - 1]
		"mg_overload_penalty": return [0.05, 0.04, 0.03][level - 1]
		"mg_overload_max_stacks": return [12, 15, 20][level - 1]

		# 各控制器的基础值和已拥有的专属强化。卡片的单位为米、秒。
		"爆炸范围": return 48.0 / GlobalFomulaManager.METERS_TO_PIXELS + _owned_effect("mine_range")
		"基础伤害=5lv":
			var multi: int = GameManager.current_upgrades.get("mine_multi_deploy", {}).get("level", 0)
			return maxi(5 * level - multi, 1) * (1.0 + _owned_effect("mine_anti_tank"))
		"冷却时间": return 8.0 if _owned_effect("mine_anti_tank") > 0.0 else 3.0
		"mine_max_deployed": return 10 + 5 * level
		"smoke_radius": return 1.0 + _owned_effect("smoke_range")
		"smoke_duration": return 3.0 + _owned_effect("smoke_duration")
		"smoke_slow": return minf(0.20 * level, 0.90)
		"radio_radius": return 40.0 + _owned_effect("radio_radius")
		"laser_duration", "laser_hits_per_second": return 5
		"laser_range": return 5.0 + _owned_effect("laser_focus")
		"missile_lock_range": return 10
		"missile_radius": return 3.0 + _owned_effect("missile_warhead")
		"decoy_drone_duration": return 5.0 + level + _owned_effect("decoy_duration")
		"auto_turret_damage": return (5.0 + 3.0 * level) * (1.0 + _owned_effect("turret_pierce"))
		"repair_beacon_heal": return 1.0 + level + _owned_effect("beacon_heal")
		"repair_beacon_duration": return 8.0 + 2.0 * level + _owned_effect("beacon_uptime")
		"shield_emitter_capacity": return UpgradeEffectManager.get_effect(id, level) + _owned_effect("shield_capacity")
		"shield_emitter_duration": return 8
		"emp_pulse_duration": return UpgradeEffectManager.get_effect(id, level) + _owned_effect("emp_duration")
		"emp_pulse_radius": return 3.0 + _owned_effect("emp_radius")
		"grav_trap_radius", "cryo_canister_radius": return 2
		"grav_trap_duration": return 3.0 + level + _owned_effect("grav_duration")
		"thunder_coil_targets": return 3.0 + level + _owned_effect("coil_chain_count")
		"thunder_coil_damage": return UpgradeEffectManager.get_effect(id, level) + _owned_effect("coil_damage")
		"cryo_canister_duration": return 4.0 + level + _owned_effect("cryo_duration")
		"incendiary_canister_damage": return 3.0 + 2.0 * level + _owned_effect("fire_damage")
		"incendiary_canister_radius": return 1.5
		"acid_sprayer_damage": return 4.0 + 2.0 * level
		"orbital_ping_damage": return UpgradeEffectManager.get_effect(id, level) + _owned_effect("orbital_damage")
		"orbital_ping_delay": return maxf(3.0 - _owned_effect("orbital_delay_cut"), 0.5)
		"med_spray_heal": return (1.0 + level) / maxf(1.0 - _owned_effect("med_tick_rate"), 0.2)
		"med_duration": return 4.0 + (0.0 if workshop_preview else 0.5 * GameManager.current_upgrades.get("med_radius", {}).get("level",0))
		"med_spray_radius": return 2.0 + _owned_effect("med_radius")
		"cluster_mine_damage": return 6 + 3 * level
		"chaff_radius": return 3.0 + _owned_effect("chaff_density")
		"chaff_duration": return 2.0 + 0.5 * level + _owned_effect("chaff_duration")
		"flare_duration": return 2.0 + 0.5 * level
		"nano_armor_heal": return 2.0 + level + _owned_effect("nano_repair_rate")
		"fuel_injector_speed": return 0.30 + 0.05 * level + _owned_effect("fuel_boost")
		"fuel_injector_duration": return 2.5 + 0.5 * level
		"adrenaline_stim_trigger": return clampf(0.30 + 0.02 * level + _owned_effect("stim_trigger_hp"), 0.1, 0.9)
		"adrenaline_stim_duration": return 3.0 + 0.5 * level + _owned_effect("stim_duration")
		"sonar_range": return 3.0 + _owned_effect("sonar_range")
		"sonar_duration": return 4.0 + 0.5 * level
		"ballistic_damage": return 6 + 4 * level
		"ballistic_radius": return 1.5 + _owned_effect("ballistic_aoe")
		"jammer_radius":
			if id == "jammer_field":
				return 3.0 + _owned_effect("jammer_radius")
		"jammer_duration": return 3.0 + 0.5 * level + _owned_effect("jammer_intensity")
		"uav_damage": return (5.0 + 3.0 * level) * (1.0 + _owned_effect("uav_laser_tag"))
		"uav_duration": return 6 + level
		"grapeshot_damage": return 3 + 2 * level
		"scrap_chance": return minf(0.10 + 0.03 * level + _owned_effect("scrap_drop_rate"), 0.9)
		"scrap_heal": return 1.0 + level + _owned_effect("scrap_value")
		"barrier_reduction": return minf(0.25 + 0.05 * level + _owned_effect("barrier_reflect"), 0.85)
		"barrier_duration": return 3.0 + 0.5 * level + _owned_effect("barrier_angle")

	if field.ends_with("_cooldown") and id in BASE_COOLDOWN_SECONDS:
		var seconds: float = BASE_COOLDOWN_SECONDS[id]
		var speed: float = 1.0 + _owned_effect("cooling_device")
		match id:
			"radio_support": seconds -= 5.0 * level
			"laser_suppress": speed += _owned_effect("laser_overheat_cut")
			"flare_dispenser": speed += _owned_effect("flare_cooldown")
			"fuel_injector_module": speed += _owned_effect("fuel_efficiency")
		return seconds / speed
	return UpgradeEffectManager.get_effect(id, level)


# 当前各配件场景的控制器默认冷却秒数。升级测试会逐个与实际控制器核对。
const BASE_COOLDOWN_SECONDS: Dictionary = {
	"radio_support": 60, "laser_suppress": 30, "external_missile": 6,
	"decoy_drone": 30, "auto_turret": 40, "repair_beacon": 35,
	"shield_emitter": 45, "emp_pulse": 25, "grav_trap": 22, "thunder_coil": 8,
	"cryo_canister": 18, "incendiary_canister": 15, "acid_sprayer": 12,
	"orbital_ping": 25, "med_spray": 26, "cluster_mine": 18,
	"chaff_launcher": 22, "flare_dispenser": 24, "nano_armor": 12,
	"fuel_injector_module": 18, "sonar_scanner": 18, "ballistic_computer_pod": 20,
	"jammer_field": 22, "overwatch_uav": 25, "grapeshot_pod": 14, "kinetic_barrier": 30,
}
