extends BaseLevel
## LevelDesert — 开阔沙漠关卡（大型，用于巡逻/回收类任务）
## 对应任务：recon_patrol, salvage_run
## 场地约 19200×10800（LevelTest 的 ~10 倍），单区域，无 Boss

# ========== 区域 ==========
const PatrolRadio = preload("res://scenes/Levels/LevelDesert/patrol_radio.gd")
const PatrolStatus = preload("res://scenes/ui/user_interface_patrol.gd")
const FIELD_REPAIR: int = 25
const PATROL_TARGET: int = 60
var patrol_kills: int = 0
var patrol_repaired: bool = false
var repair_amount: int = 0
var _play_area: Area2D = null
var _entered_play_area: bool = false


func _configure_level() -> void:
	if GameManager.current_mission_id == "recon_patrol":
		# PhantomCameraHost 会逐帧同步玩家相机，必须修改源相机。
		_get_player().get_node("PhantomCamera2D").zoom = Vector2(2.7, 2.7)
		$GameCamera.zoom = Vector2(2.7, 2.7)
		$ArenaTimeUI.hide()
		$ObjectiveHUDLayer.hide()
		var clock = preload("res://scenes/ui/patrol_clock.gd").new()
		clock.name = "PatrolClock"
		clock.level = self
		$CanvasLayer.add_child(clock)
		var radio: PatrolRadio = PatrolRadio.new()
		radio.name = "PatrolRadio"
		radio.clock = objective_manager
		$CanvasLayer.add_child(radio)
		# 首次升级前，能量在机炮射程内自动回收，之后需驾驶接近到约 108px。
		$ExperienceManager.target_experience = 3
		GameEvents.experience_updated.emit(0, 3)
		var status: PatrolStatus = PatrolStatus.new()
		status.player = _get_player()
		status.experience = $ExperienceManager
		$CanvasLayer/UserInterface.add_child(status)
		var pickup: Area2D = _get_player().get_node("PickupArea2D")
		pickup.scale = Vector2.ONE * 18.0
		GameEvents.level_up.connect(_on_first_upgrade, CONNECT_ONE_SHOT)
	# 连接唯一的大区域
	_play_area = get_node_or_null("Regions/PlayArea") as Area2D
	if _play_area:
		_connect_area_signal(_play_area, _on_play_area_entered, _on_play_area_exited)
	# 默认激活生成
	var em: Node = _get_enemy_manager()
	if em:
		em.set_current_region(em.RegionType.REGION_TYPE_1)


func _unhandled_key_input(event: InputEvent) -> void:
	if GameManager.current_mission_id != "recon_patrol" or GameManager.mission_resolved:
		return
	if not (event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_SPACE):
		return
	if patrol_repaired or patrol_kills < PATROL_TARGET or not is_instance_valid(_player_health_component):
		return
	var hp: Node = _player_health_component
	if hp.current_health <= 0 or hp.current_health >= hp.max_health:
		return
	get_viewport().set_input_as_handled()
	patrol_repaired = true
	var before: float = hp.current_health
	hp.heal(FIELD_REPAIR)
	repair_amount = mini(FIELD_REPAIR, ceili(hp.current_health - before))


func _on_first_upgrade(_level: int) -> void:
	var player: Node2D = _get_player()
	if player:
		player.get_node("PickupArea2D").scale = Vector2.ONE * 8.0


func _setup_objectives() -> void:
	if not objective_manager:
		return

	var mission_id: String = GameManager.current_mission_id

	match mission_id:
		"recon_patrol":
			# 沙漠巡逻：存活 600 秒（10 分钟），次要目标击杀
			objective_manager.add_objective({
				"id": "survive_patrol",
				"display_name": "试泵期间存活",
				"primary": true,
				"time_limit": 600,
				"survive": true
			})
			objective_manager.add_objective({
				"id": "kill_30",
				"display_name": "击杀 60 只敌人",
				"primary": false,
				"target": PATROL_TARGET
			})
		"salvage_run":
			# 残骸回收：收集 80 个能量核心，次要目标击杀
			objective_manager.add_objective({
				"id": "collect_cores",
				"display_name": "收集 80 个能量核心",
				"primary": true,
				"target": 80
			})
			objective_manager.add_objective({
				"id": "kill_bonus",
				"display_name": "击杀 100 只敌人",
				"primary": false,
				"target": 100
			})
			# 击杀掉落能量核心（30% 概率）
			_collectible_drops.append({
				"type": "energy_core",
				"color": Color(0.2, 0.8, 1.0),
				"drop_chance": 0.30
			})

	# 通用掉落：沙漠关卡所有任务都有少量素材掉落
	_collectible_drops.append({
		"type": "scarab_chitin",
		"color": Color(0.6, 0.45, 0.2),
		"drop_chance": 0.08,
		"enemy_filter": "SandScarab"
	})
	_collectible_drops.append({
		"type": "scrap_metal",
		"color": Color(0.5, 0.5, 0.55),
		"drop_chance": 0.12,
		"enemy_filter": "RustHulk"
	})
	_collectible_drops.append({
		"type": "scarab_chitin",
		"color": Color(0.6, 0.45, 0.2),
		"drop_chance": 0.06,
		"enemy_filter": "DuneBeetle"
	})


func _get_victory_bonus() -> Dictionary:
	match GameManager.current_mission_id:
		"recon_patrol":
			return {"pollution_energy": 200}
		"salvage_run":
			return {"pollution_energy": 260}
	return {}

func _get_objective_rewards() -> Dictionary:
	match GameManager.current_mission_id:
		"recon_patrol":
			return {
				"kill_30": {"display_name": "击杀 60 只敌人", "pollution_energy": 100},
			}
		"salvage_run":
			return {
				"kill_bonus": {"display_name": "击杀 100 只敌人", "pollution_energy": 150, "materials": {"scrap_metal": 1}},
			}
	return {}


func _on_enemy_killed_objectives(enemy: Node2D, is_elite: bool, is_boss: bool, enemy_class: String) -> void:
	patrol_kills += 1
	for obj in objective_manager.get_all_objectives():
		var oid: String = obj["id"]
		if obj["state"] != "active" or obj["target"] <= 0:
			continue
		if oid in ["kill_30", "kill_bonus"]:
			objective_manager.report_progress(oid)


func _on_collectible_collected_objectives(collectible_type: String) -> void:
	if collectible_type == "energy_core":
		if objective_manager.is_active("collect_cores"):
			objective_manager.report_progress("collect_cores")


# ========== 区域信号 ==========

func _on_play_area_entered(body: Node) -> void:
	if _is_player(body):
		_entered_play_area = true
		var em: Node = _get_enemy_manager()
		if em:
			em.set_current_region(em.RegionType.REGION_TYPE_1)

func _on_play_area_exited(body: Node) -> void:
	if _is_player(body):
		_entered_play_area = false
		var em: Node = _get_enemy_manager()
		if em:
			em.set_current_region(em.RegionType.NONE)
