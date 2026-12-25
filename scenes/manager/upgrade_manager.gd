extends Node

@export var experience_manager: Node
@export var upgrade_screen_scene: PackedScene

# 升级池数据库：存储所有升级条目（包括专属强化）
var upgrade_database: Dictionary = {}
var database_initialized: bool = false

# 局内升级池：当前对局中实际可抽取的升级
var active_pools: Dictionary = {
	"white": WeightedTable.new(),
	"blue": WeightedTable.new(),
	"purple": WeightedTable.new(),
	"red": WeightedTable.new()
}

# 已装备的配件列表（局内）
var session_equipped_accessories: Array[String] = []

# 冷却类配件（用于决定“冷却装置”是否应进入升级池）
# 说明：当前版本尚未完整落地这些配件，因此 cooling_device 会被自动隐藏，避免出现“无效果升级”。
const COOLDOWN_ACCESSORY_IDS: Array[String] = [
	"radio_support",
	"laser_suppress",
	"external_missile",
	"decoy_drone",
	"auto_turret",
	"repair_beacon",
	"shield_emitter",
	"emp_pulse",
	"grav_trap",
	"thunder_coil",
	"cryo_canister",
	"incendiary_canister",
	"acid_sprayer",
	"orbital_ping",
	"med_spray",
	"cluster_mine",
	"chaff_launcher",
	"flare_dispenser",
	"nano_armor",
	"fuel_injector_module",
	"adrenaline_stim",
	"sonar_scanner",
	"ballistic_computer_pod",
	"jammer_field",
	"overwatch_uav",
	"grapeshot_pod",
	"kinetic_barrier",
]

const MAIN_WEAPON_EXCLUSIVE_PREFIXES: Dictionary = {
	"machine_gun": "mg",
	"howitzer": "howitzer",
	"tank_gun": "tank_gun",
	"breacher": "breacher",
	"missile": "missile",
}

const MAIN_WEAPON_EXCLUSIVE_IDS: Array[String] = [
	"mg",
	"howitzer",
	"tank_gun",
	"breacher",
	"missile",
]

func _ready():
	# 初始化数据库（全局，只初始化一次）
	initialize_database()
	if not GameEvents.level_up.is_connected(on_level_up):
		GameEvents.level_up.connect(on_level_up)

func _exit_tree() -> void:
	if GameEvents.level_up.is_connected(on_level_up):
		GameEvents.level_up.disconnect(on_level_up)

func initialize_database():
	"""初始化升级数据库（所有升级条目，包括专属强化）"""
	if database_initialized:
		return
	
	for entry in AbilityUpgradeData.entries:
		var upgrade_id = entry["id"]
		upgrade_database[upgrade_id] = entry.duplicate()
		if not GameManager.current_upgrades.has(upgrade_id):
			GameManager.current_upgrades[upgrade_id] = {"level": 0}
	
	database_initialized = true

func initialize_active_pools():
	"""初始化局内升级池（根据当前装备状态）"""
	# 清空现有池子
	for quality in active_pools:
		active_pools[quality] = WeightedTable.new()
	
	# 获取当前主武器（从vehicle_config或session状态）
	var vehicle_config: Dictionary = GameManager.get_vehicle_config(GameManager.current_vehicle)
	var main_weapon_id: Variant = vehicle_config.get("主武器类型", null)
	var main_weapon_exclusive_prefix: String = _get_weapon_exclusive_prefix(main_weapon_id)
	
	# 已装备的配件 = 带入的（从 vehicle_config 读）+ 局内选的（session）
	var brought_in: Array = vehicle_config.get("配件", [])
	var equipped_accessories: Array = []
	for a in brought_in:
		if a is String:
			equipped_accessories.append(a)
	for a in session_equipped_accessories:
		equipped_accessories.append(a)
	
	# 遍历数据库，决定哪些加入局内池
	for upgrade_id in upgrade_database:
		var entry = upgrade_database[upgrade_id]
		var exclusive_for = entry.get("exclusive_for", "")
		if not _can_use(str(upgrade_id), str(main_weapon_id)):
			continue
		
		# 检查专属条件
		var should_add = true
		if exclusive_for != "":
			if exclusive_for in MAIN_WEAPON_EXCLUSIVE_IDS:
				should_add = (exclusive_for == main_weapon_exclusive_prefix)
			else:
				# 通用前置检查：检查前置升级等级是否满足 exclusive_for_level 门槛
				var required_level: int = int(entry.get("exclusive_for_level", 1))
				var parent_level: int = GameManager.current_upgrades.get(exclusive_for, {}).get("level", 0)
				if parent_level < required_level:
					# 也检查是否在已装备配件中（带入配件视为满足 lv1 门槛）
					if exclusive_for in equipped_accessories and required_level <= 1:
						should_add = true
					else:
						should_add = false
		
		# 冷却装置：仅当存在【冷却类】配件时才进入池（避免当前版本出现无效升级）
		if should_add and upgrade_id == "cooling_device":
			var has_cooldown_accessory: bool = false
			for accessory_id in equipped_accessories:
				if accessory_id in COOLDOWN_ACCESSORY_IDS:
					has_cooldown_accessory = true
					break
			should_add = has_cooldown_accessory
		
		if should_add:
			var quality = entry.get("quality", "white")
			var current_level = GameManager.current_upgrades.get(upgrade_id, {}).get("level", 0)
			var max_level = entry.get("max_level", -1)
			
			# 未满级才加入
			if max_level == -1 or current_level < max_level:
				active_pools[quality].add_item(upgrade_id, 1)


func _can_use(id: String, weapon: String) -> bool:
	if GameManager.get_meta("workshop_demo", false) and id == "breath_hold":
		return false
	if weapon in ["howitzer", "breacher", "tank_gun"]:
		if id in ["ricochet", "split_shot", "recoil_compensator"]:
			return false
		# 定点爆破没有弹体穿透、弹丸寿命，也不使用风车类的方向改写。
		if weapon != "tank_gun" and id in ["penetration", "long_barrel", "tandem_heat",
				"shock_fragment", "tracer_rounds", "sweep_fire", "windmill", "chaos_fire"]:
			return false
	return true


func equip_brought_in_accessories():
	"""读取当前车辆配装中的「带入配件」，写入 current_upgrades 并加入专属池。不写入 session。"""
	var vehicle_config: Dictionary = GameManager.get_vehicle_config(GameManager.current_vehicle)
	if vehicle_config.is_empty():
		return
	var brought_in: Array = vehicle_config.get("配件", [])
	for accessory_id in brought_in:
		if accessory_id is not String:
			push_error("配件 id 必须为 String，实际类型: %s" % typeof(accessory_id))
			continue
		var level: int = GameManager.get_brought_in_accessory_level(GameManager.current_vehicle, accessory_id)
		GameManager.current_upgrades[accessory_id] = {"level": level}
		_add_exclusive_upgrades_for(accessory_id)

func start_session():
	"""开始新对局时调用：清空 session，用独立函数装备带入配件，再初始化池。"""
	if not database_initialized:
		initialize_database()
	session_equipped_accessories.clear()
	equip_brought_in_accessories()
	initialize_active_pools()

func get_session_equipped_accessories() -> Array[String]:
	"""获取局内已装备的配件列表"""
	return session_equipped_accessories

func apply_upgrade(upgrade_id: String):
	if not database_initialized:
		initialize_database()
	
	if not GameManager.current_upgrades.has(upgrade_id):
		GameManager.current_upgrades[upgrade_id] = {"level": 0}

	var entry = upgrade_database.get(upgrade_id)
	if entry == null:
		push_warning("无法找到升级数据: %s" % upgrade_id)
		return
	
	# 带入配件已由 start_session 写入实际等级；第一次再选也要按卡面升一级。
	if entry.get("upgrade_type") == "accessory" and upgrade_id not in session_equipped_accessories:
		session_equipped_accessories.append(upgrade_id)
	GameManager.current_upgrades[upgrade_id]["level"] += 1

	# 添加该升级的衍生强化到池中（通用：配件、强化均适用）
	# 同时重新检查以该升级为前置的衍生升级（升级可能达到新的等级门槛）
	_add_exclusive_upgrades_for(upgrade_id)
	
	# 检查是否满级，从局内池移除
	var max_level = entry.get("max_level", 0)
	if max_level != -1 and GameManager.current_upgrades[upgrade_id]["level"] >= max_level:
		var quality = entry.get("quality", "white")
		active_pools[quality].remove_item(upgrade_id)
	
	# 处理定向词条互斥逻辑
	_handle_prefix_exclusivity(upgrade_id)
	
	# 每次升级增加1个roll点
	GameManager.roll_points += 1
	
	GameEvents.emit_ability_upgrade_added(upgrade_id, GameManager.current_upgrades)

func _add_exclusive_upgrades_for(parent_id: String):
	"""当玩家选择某升级后，将以它为前置（exclusive_for）的衍生强化加入局内池。
	适用于配件、强化等任何类型的升级。
	仅当前置等级 >= exclusive_for_level 门槛时才加入。"""
	if not database_initialized:
		initialize_database()
	if parent_id in MAIN_WEAPON_EXCLUSIVE_IDS:
		_add_weapon_exclusive_upgrades_for(parent_id)
		return
	
	var parent_level: int = GameManager.current_upgrades.get(parent_id, {}).get("level", 0)
	var weapon: String = str(GameManager.get_vehicle_config(GameManager.current_vehicle).get("主武器类型", ""))
	
	for upgrade_id in upgrade_database:
		var entry = upgrade_database[upgrade_id]
		if entry.get("exclusive_for", "") != parent_id:
			continue
		if not _can_use(str(upgrade_id), weapon):
			continue
		
		# 检查前置等级门槛
		var required_level: int = int(entry.get("exclusive_for_level", 1))
		if parent_level < required_level:
			continue
		
		var quality: String = entry.get("quality", "white")
		var current_level: int = GameManager.current_upgrades.get(upgrade_id, {}).get("level", 0)
		var max_level: int = int(entry.get("max_level", -1))
		
		# 检查是否已在池中（避免重复添加）
		var already_in_pool: bool = false
		for item in active_pools[quality].items:
			if item["item"] == upgrade_id:
				already_in_pool = true
				break
		
		if not already_in_pool and (max_level == -1 or current_level < max_level):
			active_pools[quality].add_item(upgrade_id, 1)

func _add_exclusive_upgrades_for_weapon(weapon_id: Variant):
	"""当玩家装备主武器后，将其专属强化加入局内池。weapon_id 为英文 id 字符串，如 machine_gun。"""
	if not database_initialized:
		initialize_database()
	
	var exclusive_prefix: String = _get_weapon_exclusive_prefix(weapon_id)
	if exclusive_prefix == "":
		return
	
	_add_weapon_exclusive_upgrades_for(exclusive_prefix)

func _get_weapon_exclusive_prefix(weapon_id: Variant) -> String:
	if weapon_id is not String:
		return ""
	return str(MAIN_WEAPON_EXCLUSIVE_PREFIXES.get(weapon_id, ""))

func _add_weapon_exclusive_upgrades_for(parent_id: String) -> void:
	for upgrade_id in upgrade_database:
		var entry = upgrade_database[upgrade_id]
		if entry.get("exclusive_for", "") != parent_id:
			continue
		
		var quality: String = entry.get("quality", "white")
		var current_level: int = GameManager.current_upgrades.get(upgrade_id, {}).get("level", 0)
		var max_level: int = int(entry.get("max_level", -1))
		
		var already_in_pool: bool = false
		for item in active_pools[quality].items:
			if item["item"] == upgrade_id:
				already_in_pool = true
				break
		
		if not already_in_pool and (max_level == -1 or current_level < max_level):
			active_pools[quality].add_item(upgrade_id, 1)

func _get_quality_probabilities(current_level: int) -> Dictionary:
	"""
	计算品质概率分布
	基础（微调）：白:蓝:紫:红 = 80:15:4:1
	50级及以上固定：白:蓝:紫:红 = 30:40:20:10
	线性增长
	"""
	var level_factor = min(float(current_level) / 50.0, 1.0)
	
	var white_prob = 80.0 - (level_factor * 50.0)  # 80 -> 30
	var blue_prob = 15.0 + (level_factor * 25.0)   # 15 -> 40
	var purple_prob = 4.0 + (level_factor * 16.0)  # 4 -> 20
	var red_prob = 1.0 + (level_factor * 9.0)      # 1 -> 10
	
	return {
		"white": white_prob,
		"blue": blue_prob,
		"purple": purple_prob,
		"red": red_prob
	}

func _get_available_qualities() -> Array[String]:
	"""获取有可用升级的品质列表"""
	var available: Array[String] = []
	for quality in ["white", "blue", "purple", "red"]:
		if active_pools[quality].items.size() > 0:
			available.append(quality)
	return available

func _pick_quality(probabilities: Dictionary, available_qualities: Array[String]) -> String:
	"""根据概率分布和可用品质，随机选择一个品质"""
	if available_qualities.size() == 0:
		push_error("所有品质池都为空！")
		return ""
	
	# 只计算可用品质的总权重
	var total_weight = 0.0
	for quality in available_qualities:
		total_weight += probabilities[quality]
	
	if total_weight <= 0:
		# 如果总权重为0，随机选择一个可用品质
		return available_qualities[randi() % available_qualities.size()]
	
	var chosen_weight = randf() * total_weight
	var iteration_sum = 0.0
	
	for quality in available_qualities:
		iteration_sum += probabilities[quality]
		if chosen_weight <= iteration_sum:
			return quality
	
	# 兜底：返回第一个可用品质
	return available_qualities[0]

func _pick_quality_with_retry(current_level: int, exclude: Array[String], max_retries: int = 10) -> String:
	"""判定品质，如果品质池为空则重试"""
	var probabilities = _get_quality_probabilities(current_level)
	var available_qualities = _get_available_qualities()
	
	if available_qualities.size() == 0:
		push_error("所有品质池都为空，无法选择升级！")
		return ""
	
	for retry in range(max_retries):
		var quality = _pick_quality(probabilities, available_qualities)
		
		# 检查该品质池中是否有不在exclude中的升级
		var pool = active_pools[quality]
		var has_available = false
		for item in pool.items:
			if item["item"] not in exclude:
				has_available = true
				break
		
		if has_available:
			return quality
		
		# 如果该品质池中没有可用升级，从可用列表中移除并重试
		available_qualities.erase(quality)
		if available_qualities.size() == 0:
			break
	
	# 如果所有重试都失败，返回第一个有可用升级的品质（忽略概率）
	available_qualities = _get_available_qualities()
	for quality in available_qualities:
		var pool = active_pools[quality]
		for item in pool.items:
			if item["item"] not in exclude:
				return quality
	
	push_error("无法找到可用的升级！")
	return ""

func _pick_loadout_card(level: int, exclude: Array[String]) -> String:
	# 只读取已激活条目，满级、前置等级和互斥条件均由原池维护。首升认识
	# 主炮，之后主炮与带入件轮流优先，防止低稀有度的单件抢走连续十次展示。
	var config: Dictionary = GameManager.get_vehicle_config(GameManager.current_vehicle)
	var weapon: String = _get_weapon_exclusive_prefix(config.get("主武器类型"))
	var parts: Array = config.get("配件", [])
	var gun_cards := WeightedTable.new()
	var gear_cards := WeightedTable.new()
	var odds := _get_quality_probabilities(level)
	for quality: String in active_pools:
		var weight := maxi(1, roundi(sqrt(odds[quality])))
		for item: Dictionary in active_pools[quality].items:
			var id: String = item.item
			if id in exclude:
				continue
			var parent: String = upgrade_database[id].get("exclusive_for", "")
			if weapon != "" and parent == weapon:
				gun_cards.add_item(id, weight)
			elif id in parts or parent in parts:
				gear_cards.add_item(id, weight)
	var pool := gun_cards if level % 2 == 0 else gear_cards
	if pool.items.is_empty():
		pool = gear_cards if pool == gun_cards else gun_cards
	return "" if pool.items.is_empty() else pool.pick_item()


func pick_upgrades() -> Array[Dictionary]:
	"""从已激活的品质池抽取三项，初次侦察延后改变瞄准方式的卡。"""
	if not database_initialized:
		initialize_database()
	var chosen_upgrades: Array[Dictionary] = []
	var exclude: Array[String] = []
	
	# 获取当前玩家等级
	var current_level = 1
	if experience_manager != null:
		current_level = experience_manager.current_level
	
	var first_patrol: bool = (GameManager.current_mission_id == "recon_patrol"
		and GameManager.get_mission_clear_count("recon_patrol") == 0)
	if first_patrol and current_level < 5:
		# 随机方向和风车在缺少弹道时容易错过整群目标。仅本次抽取排除，不改永久池。
		exclude.append_array(["chaos_fire", "windmill", "sweep_fire"])

	var workshop: bool = GameManager.get_meta("workshop_demo", false)
	if workshop:
		var linked: String = _pick_loadout_card(current_level, exclude)
		if linked != "":
			chosen_upgrades.append(upgrade_database[linked])
			exclude.append(linked)

	for i in range(chosen_upgrades.size(), 3):
		# 判定品质
		var quality = _pick_quality_with_retry(current_level, exclude)
		if quality == "":
			break
		
		# 从局内池中抽取
		var chosen_id = active_pools[quality].pick_item(exclude)
		if chosen_id == null:
			break
		
		exclude.append(chosen_id)
		var entry = upgrade_database.get(chosen_id)
		if entry != null:
			chosen_upgrades.append(entry)
	
	# 初次巡逻前两次升级，优先提供射速或穿透。
	if not workshop and first_patrol and current_level <= 3 and chosen_upgrades.size() == 3:
		if not exclude.has("rapid_fire") and not exclude.has("long_barrel"):
			var guaranteed: String = "rapid_fire"
			if current_level == 3 and _can_use("long_barrel", str(GameManager.get_vehicle_config(GameManager.current_vehicle).get("主武器类型"))):
				guaranteed = "long_barrel"
			# 保留抽到的稀有和传说选项。
			for slot in 3:
				if chosen_upgrades[slot].quality in ["white", "blue"]:
					chosen_upgrades[slot] = upgrade_database[guaranteed]
					break
	return chosen_upgrades


func _handle_prefix_exclusivity(selected_upgrade_id: String):
	"""处理定向词条的互斥逻辑：选择带 prefix 的升级后，移除同 prefix 的其他升级"""
	var selected_entry = upgrade_database.get(selected_upgrade_id)
	if selected_entry == null:
		return
	
	var selected_prefix = selected_entry.get("prefix", "")
	if selected_prefix == "":
		return
	
	# 遍历数据库，移除同 prefix 但不同 id 的升级
	for upgrade_id in upgrade_database:
		if upgrade_id == selected_upgrade_id:
			continue
		var entry = upgrade_database[upgrade_id]
		var other_prefix = entry.get("prefix", "")
		if other_prefix == selected_prefix:
			_remove_upgrade_from_pools(upgrade_id)

func _remove_upgrade_from_pools(upgrade_id: String):
	"""从所有品质池中移除指定的强化"""
	var entry = upgrade_database.get(upgrade_id)
	if entry == null:
		return
	
	var quality = entry.get("quality", "white")
	active_pools[quality].remove_item(upgrade_id)

func on_upgrade_selected(upgrade: String):
	apply_upgrade(upgrade)
	
func on_level_up(current_level: int):
	if upgrade_screen_scene == null:
		push_warning("升级界面场景未配置，无法显示升级选择。")
		return
	var chosen_upgrades = pick_upgrades()
	if chosen_upgrades.is_empty():
		push_warning("没有可用升级，跳过升级界面。")
		return
	var upgrade_screen_instance = upgrade_screen_scene.instantiate()
	add_child(upgrade_screen_instance)
	upgrade_screen_instance.set_upgrade_manager(self)
	upgrade_screen_instance.set_ability_upgrades(chosen_upgrades)
	if not upgrade_screen_instance.upgrade_selected.is_connected(on_upgrade_selected):
		upgrade_screen_instance.upgrade_selected.connect(on_upgrade_selected)
