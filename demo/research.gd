extends RefCounted
## 独立试玩专用。营地库存独立于单局的配件配给，也不读取本篇的初始军费。
const BRANCHES := [
	["炮塔火控", "traverse", "reload", "depth"],
	["底盘传动", "turn", "accel", "reverse"],
	["车体保障", "health", "brake", "pickup"],
]
const TECH := {
	"traverse": {"name": "回转座圈", "icon": "stable_platform", "stat": "炮塔转速", "step": 0.05,
		"desc": "缩短从车头转到侧后方的时间，适合慢速重炮。"},
	"reload": {"name": "装填滑轨", "icon": "ammo_belt", "stat": "主炮射速", "step": 0.04,
		"desc": "加快主炮装填，副武器和配件的冷却时间保持不变。", "parent": "traverse"},
	"depth": {"name": "弹芯改良", "icon": "tank_gun_depth", "stat": "主炮穿深", "step": 5,
		"desc": "来弹穿深超过甲厚才算击穿，装甲较厚的目标尤其值得留意。", "parent": "traverse"},
	"turn": {"name": "差速转向", "icon": "mobility_servos", "stat": "车体转速", "step": 0.05,
		"desc": "缩小转弯半径，便于对准下一次正撞或掉头拾取能量。"},
	"accel": {"name": "低挡增扭", "icon": "gas_turbine", "stat": "加速度", "step": 0.08,
		"desc": "车体起步更快，撞击损速后能更快恢复巡航。", "parent": "turn"},
	"reverse": {"name": "倒挡齿轮", "icon": "christie_suspension", "stat": "倒车极速", "step": 0.10,
		"desc": "提高倒车速度，给河岸、掩体附近的掉头留出空间。", "parent": "turn"},
	"health": {"name": "加强隔舱", "icon": "reinforced_bulkhead", "stat": "耐久上限", "step": 8,
		"desc": "所有车辆出击时额外获得耐久，装甲厚度和覆甲率保持不变。"},
	"brake": {"name": "制动助力", "icon": "kinetic_buffer", "stat": "制动力", "step": 0.12,
		"desc": "更快刹停，便于重车在转弯前控制速度。", "parent": "health"},
	"pickup": {"name": "回收线圈", "icon": "scrap_collector", "stat": "拾取半径", "step": 0.08,
		"desc": "扩大能量瓶拾取范围，减少在敌群里折返的次数。", "parent": "health"},
}
const LIMIT := 2
const LESSON_REWARD := 20
const PRICES := [
	[{"pollution_energy": 20}, {"pollution_energy": 60, "scarab_chitin": 6}],
	[{"pollution_energy": 55, "scarab_chitin": 5},
	 {"pollution_energy": 125, "scarab_chitin": 16, "scrap_metal": 1}],
]


static func wallet(cfg: ConfigFile) -> Dictionary:
	var stock := {"pollution_energy": 0, "scarab_chitin": 0, "scrap_metal": 0}
	var stored: Variant = cfg.get_value("research", "stock", {})
	if stored is Dictionary:
		_add(stock, stored)
	return stock


static func complete_training(cfg: ConfigFile, id: String) -> int:
	if id not in ["drive","fire"] or cfg.get_value("training",id,false):
		return 0
	var stock := wallet(cfg)
	stock.pollution_energy += LESSON_REWARD
	cfg.set_value("research","stock",stock)
	cfg.set_value("training",id,true)
	return LESSON_REWARD


static func _add(stock: Dictionary, incoming: Dictionary) -> void:
	for id in incoming:
		var count: Variant = incoming[id]
		if id is String and count is int and count > 0:
			stock[id] = stock.get(id, 0) + count


static func settle(cfg: ConfigFile, settlement: Dictionary) -> Dictionary:
	# 只收取已按胜负折损的收益。结果页与回营页共用同一个结算对象。
	var result: String = settlement.get("result", "")
	if result not in ["victory", "defeat"] or settlement.get("_research_counted", false):
		return {}
	var gains := {"pollution_energy": maxi(0, int(settlement.get("total_upgrade_energy_final", 0)))}
	_add(gains, settlement.get("final_materials", {}))
	if result == "victory":
		for source in ["victory_bonus", "total_obj"]:
			gains.pollution_energy += maxi(0, int(settlement.get(source + "_pe", 0)))
			_add(gains, settlement.get(source + "_materials", {}))
	var stock := wallet(cfg)
	_add(stock, gains)
	cfg.set_value("research", "stock", stock)
	settlement["_research_counted"] = true
	return gains


static func levels(cfg: ConfigFile) -> Dictionary:
	var result := {}
	var saved: Variant = cfg.get_value("research", "levels", {})
	if not saved is Dictionary:
		return result
	for path in BRANCHES:
		for id in path.slice(1):
			var value: Variant = saved.get(id, 0)
			if value is int and value > 0:
				var cap: int = LIMIT if id == path[1] else result.get(path[1], 0)
				if cap > 0:
					result[id] = mini(value, cap)
	return result


static func bonuses(cfg: ConfigFile) -> Dictionary:
	var ranks := levels(cfg)
	var result := {}
	for id in TECH:
		result[id] = TECH[id].step * ranks.get(id, 0)
	return result


static func price(id: String, current: int) -> Dictionary:
	if not TECH.has(id) or current < 0 or current >= LIMIT:
		return {}
	return PRICES[int(TECH[id].has("parent"))][current].duplicate()


static func available(cfg: ConfigFile, id: String) -> bool:
	if not TECH.has(id):
		return false
	var ranks := levels(cfg)
	var rank: int = ranks.get(id, 0)
	var parent: String = TECH[id].get("parent", "")
	if rank >= LIMIT or (parent != "" and ranks.get(parent, 0) <= rank):
		return false
	var stock := wallet(cfg)
	var cost := price(id, rank)
	for resource in cost:
		if stock[resource] < cost[resource]:
			return false
	return true


static func purchase(cfg: ConfigFile, id: String) -> bool:
	if not available(cfg, id):
		return false
	var ranks := levels(cfg)
	var stock := wallet(cfg)
	var rank: int = ranks.get(id, 0)
	var cost := price(id, rank)
	for resource in cost:
		stock[resource] -= cost[resource]
	ranks[id] = rank + 1
	cfg.set_value("research", "stock", stock)
	cfg.set_value("research", "levels", ranks)
	return true
