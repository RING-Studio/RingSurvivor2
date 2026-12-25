extends RefCounted
## 独立试玩只保存出击图纸。等级与装备交给本篇关卡的 start_session 读取。
const Impact = preload("res://scenes/component/vehicle_impact.gd")
const Ammo = preload("res://demo/ammunition.gd")
const HULLS = ["improved_sedan", "wheeled_vehicle", "armored_car", "tank"]
const GUNS = Ammo.GUNS
const ARMORS = ["light_material", "homogeneous_steel", "composite"]
const TRAITS = ["轻巧灵活，转弯快。限机炮，无装甲。", "公路极速高，进松沙要提前收油。", "抓地稳，越过沙丘损速少。", "可原地转向，松沙不减速。重车起步慢。"]
const TACTICS = ["高射速压制轻甲，面对重甲时绕行。", "高速穿甲弹，初始一炮最多贯穿三个目标。", "预判虫群位置，越过前排曲射，爆炸半径 3.5 米。", "5.6 米内开火，装填约 2.7 秒，间隙用车头破阵。"]
const PRESETS = [
	["公路游击", 1, 0, 1, ["mine", "fuel_injector_module", "nano_armor"]],
	["穿甲突击", 2, 1, 1, ["grapeshot_pod", "addon_armor", "nano_armor", "kinetic_buffer"]],
	["曲射支援", 2, 2, 1, ["grav_trap", "mine", "nano_armor", "med_spray"]],
	["工程破障", 3, 3, 2, ["breach_equip", "mobility_servos", "med_spray"]],
]
const SECTIONS = ["机动与冲撞", "装甲与抢修", "火力支援", "控场与干扰"]
const PARTS = [
	["breach_equip", "mobility_servos", "christie_suspension", "gas_turbine", "hydro_pneumatic", "fuel_injector_module", "adrenaline_stim", "overpressure_limiter", "kinetic_buffer", "kinetic_barrier"],
	["addon_armor", "relief_valve", "era_block", "spall_liner", "shield_emitter", "repair_kit", "nano_armor", "med_spray", "emergency_repair", "scrap_collector"],
	["mine", "cluster_mine", "grapeshot_pod", "auto_turret", "thunder_coil", "incendiary_canister", "acid_sprayer", "laser_suppress", "overwatch_uav", "ballistic_computer_pod", "external_missile"],
	["smoke_grenade", "grav_trap", "decoy_drone", "sonar_scanner", "cryo_canister", "emp_pulse", "chaff_launcher", "flare_dispenser", "jammer_field", "repair_beacon"],
]
# 主炮与装甲由军营配给，配件沿用费用表。旧表未定价的被动件按品质补价。
const BUDGET = 1000
const AMPHIBIOUS_COST = 100
const COSTS = {"white": 100, "blue": 200, "purple": 400, "red": 600}
var hull := 1
var gun := 0
var armor := 1
var shell := "ap"
var amphibious := false
var bonuses := {}
var slots := ["", "", "", ""]
var levels := [1, 1, 1, 1]


func preset(index: int) -> void:
	var setup: Array = PRESETS[index]
	hull = setup[1]
	gun = setup[2]
	shell = Ammo.BOX[gun][0]
	armor = setup[3]
	amphibious = false
	for i in 4:
		slots[i] = setup[4][i] if i < setup[4].size() else ""
		levels[i] = 1


func select_hull(index: int) -> void:
	hull = index
	if hull == 0:
		select_gun(0)
		armor = 1
	elif hull == 3 and armor == 0:
		armor = 1


func select_gun(index: int) -> void:
	if index != gun:
		gun = index
		shell = Ammo.BOX[gun][0]


static func category(id: String) -> int:
	for i in PARTS.size():
		if id in PARTS[i]:
			return i
	return -1


static func max_level(id: String) -> int:
	return mini(EquipmentCostData.MAX_ACCESSORY_LEVEL, AbilityUpgradeData.get_entry(id).max_level)


static func price(id: String, level: int) -> int:
	if id.is_empty():
		return 0
	var fee := EquipmentCostData.get_accessory_total_cost(id, level)
	if fee.has("pollution_energy"):
		return fee.pollution_energy
	var base: int = COSTS[AbilityUpgradeData.get_entry(id).quality]
	return base + base * (level - 1) / 2


func total() -> int:
	var out := AMPHIBIOUS_COST if amphibious else 0
	for i in slots.size():
		out += price(slots[i], levels[i])
	return out


func as_config() -> Dictionary:
	var parts: Array = []
	var ranks := {}
	for i in slots.size():
		if slots[i] != "":
			parts.append(slots[i])
			ranks[slots[i]] = levels[i]
	var plan := {"车辆类型": HULLS[hull], "主武器类型": GUNS[gun], "弹种": shell,
		"装甲类型": null if hull == 0 else ARMORS[armor], "配件": parts, "配件等级": ranks}
	if amphibious:
		plan["两栖化"] = true
	return plan


func restore(saved: Variant) -> void:
	preset(0)
	if not saved is Dictionary or saved.get("车辆类型") not in HULLS:
		return
	gun = maxi(0, GUNS.find(saved.get("主武器类型")))
	armor = ARMORS.find(saved.get("装甲类型"))
	if armor < 0:
		armor = 1
	select_hull(HULLS.find(saved["车辆类型"]))
	# 06 及以前的破障车可能以 AP 出击。只迁移这门炮，榴弹炮 HEAT 仍需 10 级。
	var round_id: Variant = saved.get("弹种")
	if GUNS[gun] == "breacher" and round_id == "ap":
		round_id = Ammo.armor_round(gun)
	shell = round_id if round_id in Ammo.allowed(gun,1) else Ammo.BOX[gun][0]
	slots.fill("")
	var ranks: Variant = saved.get("配件等级")
	if saved.get("配件") is Array:
		for id in saved["配件"]:
			if not id is String or category(id) < 0 or id in slots:
				continue
			var i := slots.find("")
			if i == -1:
				break
			var lvl: Variant = ranks.get(id, 1) if ranks is Dictionary else 1
			levels[i] = clampi(lvl, 1, max_level(id)) if lvl is int else 1
			slots[i] = id
	if total() > BUDGET:
		preset(0)
		return
	# 旧图纸原样读取。若两栖套件超出配额，保留其余已装配件。
	amphibious = saved.get("两栖化") is bool and saved["两栖化"] and total() + AMPHIBIOUS_COST <= BUDGET


func deploy() -> bool:
	if total() > BUDGET or shell not in Ammo.allowed(gun,1):
		return false
	GameManager.init_game()
	GameManager.set_meta("workshop_demo", true)
	GameManager.set_meta("research_bonuses",bonuses.duplicate())
	GameManager.set_meta("shell_id",shell)
	GameManager.current_vehicle = hull
	GameManager.unlocked_vehicles = [0, 1, 2, 3]
	GameManager.unlocked_parts["主武器类型"] = GUNS.duplicate()
	GameManager.unlocked_parts["装甲类型"] = ARMORS.duplicate()
	for section in PARTS:
		GameManager.unlocked_parts["配件"].append_array(section)
	GameManager.vehicles_config[str(hull)] = as_config()
	return GameManager.select_mission("recon_patrol")


func stats() -> Dictionary:
	var setup := as_config()
	var p := Impact.profile(HULLS[hull], setup["装甲类型"], true, amphibious)
	var ranks: Dictionary = setup["配件等级"]
	p.hp = int(JsonManager.get_category_by_id("车辆类型", HULLS[hull]).Health) + int(UpgradeEffectManager.get_effect("addon_armor", ranks.get("addon_armor", 0)))
	p.hp += int(bonuses.get("health",0))
	var boost := 1.0
	for id in ["gas_turbine", "christie_suspension"]:
		boost += UpgradeEffectManager.get_effect(id, ranks.get(id, 0))
	# 与玩家控制器的整数限速、液气悬挂和仪表取整保持一致。
	var cap := int(p.speed * boost)
	var suspension := ranks.has("hydro_pneumatic")
	var surfaces := {"road_speed":"hard_ground", "sand_speed":"soft_sand", "mud_speed":"contaminated", "river_speed":"river"}
	for field in surfaces:
		var id: String = surfaces[field]
		var factor := Impact.terrain_factor(p, id, Impact.SURFACE_SPEED[id], suspension)
		p[field] = roundi(cap * factor * 3.6 / GlobalFomulaManager.METERS_TO_PIXELS)
	p.speed = roundi(cap * 3.6 / GlobalFomulaManager.METERS_TO_PIXELS)
	var alternate := p.duplicate()
	alternate.amphibious = not amphibious
	var wet := Impact.terrain_factor(alternate, "river", Impact.SURFACE_SPEED.river, suspension)
	p.river_alternate = roundi(cap * wet * 3.6 / GlobalFomulaManager.METERS_TO_PIXELS)
	p.turn = roundi(rad_to_deg(p.rotation_speed_base * (1.0 + 0.12 * ranks.get("mobility_servos", 0) + bonuses.get("turn",0))))
	return p
