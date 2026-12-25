extends RefCounted
## 车载弹药箱独立于四个通用配件位。阶段补给跟随本局转换器等级，升级后仍可换回常规弹。
const GUNS := ["machine_gun", "tank_gun", "howitzer", "breacher"]
const LABELS := {"ap":"穿甲弹", "he":"榴弹", "apfsds":"尾翼脱壳穿甲弹", "guided":"炮射导弹",
	"sap":"半穿甲弹", "heat":"破甲弹", "rocket":"火箭增程弹"}
const CODES := {"ap":"AP", "he":"HE", "apfsds":"APFSDS", "guided":"炮射导弹",
	"sap":"SAP", "heat":"HEAT", "rocket":"火箭增程"}
const BOX := [
	["ap","he","apfsds"],
	["ap","he","apfsds","guided"],
	["he","ap","sap","heat"],
	["he","heat","rocket"],
]
const RANK := [1,1,5,10]


static func armor_round(gun: int) -> String:
	return "heat" if GUNS[gun] == "breacher" else "ap"


static func name_for(gun: int, id: String) -> String:
	if GUNS[gun] == "breacher" and id == "heat":
		return "破甲弹头"
	if gun == 0 and id == "apfsds":
		return "脱壳穿甲弹链"
	return LABELS.get(id, id)


static func rank_for(gun: int, id: String) -> int:
	var i: int = BOX[gun].find(id)
	return RANK[i] if i >= 0 else -1


static func allowed(gun: int, level: int) -> Array:
	var out: Array = []
	for i in BOX[gun].size():
		if level >= RANK[i]:
			out.append(BOX[gun][i])
	return out


static func active_gun() -> int:
	var gun: String = GameManager.get_vehicle_config(GameManager.current_vehicle).get("主武器类型", "machine_gun")
	return maxi(0,GUNS.find(gun))


static func active() -> String:
	var gun := active_gun()
	var id: String = GameManager.get_meta("shell_id","")
	return id if id in BOX[gun] else BOX[gun][0]


static func equip(id: String, level: int) -> bool:
	if id not in allowed(active_gun(), level):
		return false
	GameManager.set_meta("shell_id",id)
	return true


static func cycle(level: int) -> void:
	var available := allowed(active_gun(), level)
	equip(available[(available.find(active())+1) % available.size()], level)
