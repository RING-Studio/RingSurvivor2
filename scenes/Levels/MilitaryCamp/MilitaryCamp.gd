extends Node2D

@export var player: CharacterBody2D
@export var next_scene: StringName = &""
@export var npc_scene: StringName = &""
@export var car_editor_scene: StringName = &""
@export var save_scene: StringName = &""
## 机械师对话资源
@export var npc_dialogue_resource: DialogueResource
## 机械师对话背景图
@export var npc_bg_texture: Texture2D
## 机械师左侧角色立绘
@export var npc_char_left: Texture2D
## 机械师右侧角色立绘
@export var npc_char_right: Texture2D
## 军需官对话资源
@export var qm_dialogue_resource: DialogueResource
## 独立剧情不消耗 NPC 日常对话进度
@export var water_story_resource: DialogueResource

@onready var _camp_story: CanvasLayer = $CampStory
@onready var _story_button: Button = $CampStory/StoryButton
@onready var _replay_button: MenuButton = $CampStory/ReplayButton

const WATER_STORY_TITLES: Array[String] = ["before_patrol", "after_patrol", "after_salvage"]
const WATER_STORY_NAMES: Array[String] = ["别让桶响", "送到哪儿", "干着跑"]

const MissionMapScene: PackedScene = preload("res://scenes/ui/mission_map.tscn")
var _mission_map: MissionMap = null
var _hud: ProgressionHUD

# NPC 对话序列定义（14.2）— 按顺序播放，每次对话推进索引
# 格式: { "npc_id": [Array of dialogue title strings] }
const NPC_DIALOGUE_SEQUENCES: Dictionary = {
	"npc_mechanic": ["intro", "day2", "day3", "idle"],
	"npc_quartermaster": ["intro", "day2", "day3", "day4", "idle"],
}


func _ready() -> void:
	Transitions.transition( Transitions.transition_type.Diamond , true)
	_hud = ProgressionHUD.new()
	add_child(_hud)
	var latest: int = _water_story_index()
	_story_button.text = "十分钟的水 · " + WATER_STORY_NAMES[latest]
	_story_button.pressed.connect(play_water_story)
	_replay_button.visible = latest > 0
	var menu: PopupMenu = _replay_button.get_popup()
	menu.add_theme_font_size_override("font_size", 24)
	for index in range(latest):
		menu.add_item(WATER_STORY_NAMES[index], index)
	menu.id_pressed.connect(play_water_story)

func _water_story_index() -> int:
	if GameManager.get_mission_clear_count("recon_patrol") == 0:
		return 0
	if GameManager.get_mission_clear_count("salvage_run") == 0:
		return 1
	return 2

func get_water_story_title() -> String:
	return WATER_STORY_TITLES[_water_story_index()]

func play_water_story(index: int = -1) -> void:
	var latest: int = _water_story_index()
	if index < -1 or index > latest or not _camp_story.visible:
		return
	var title: String = get_water_story_title() if index == -1 else WATER_STORY_TITLES[index]
	_show_camp_dialogue(water_story_resource, title, {
		"mode": "fullscreen",
		"bg_color": Color(0.04, 0.06, 0.08, 0.48),
	})

func depart():
	if not can_depart():
		return
	_open_mission_map()

func can_depart() -> bool:
	"""出击条件占位：目前仅要求污染值非负。"""
	return GameManager.pollution >= 0

func _open_mission_map() -> void:
	if _mission_map == null:
		_mission_map = MissionMapScene.instantiate() as MissionMap
		add_child(_mission_map)
		_mission_map.mission_confirmed.connect(_on_mission_confirmed)
		_mission_map.canceled.connect(_on_mission_canceled)
	_mission_map.open()
	_set_player_control(false)

func _on_mission_confirmed(mission_id: String) -> void:
	_set_player_control(true)
	if GameManager.select_mission(mission_id):
		_start_depart()

func _on_mission_canceled() -> void:
	_set_player_control(true)

func _set_player_control(enabled: bool) -> void:
	"""启用或禁用玩家移动与交互"""
	_camp_story.visible = enabled
	_hud.visible = enabled
	if player:
		if not enabled:
			player.interaction_hint.visible = false
		player.set_process_input(enabled)
		player.set_physics_process(enabled)
		player.set_process(enabled)

func _start_depart() -> void:
	ensure_main_weapon()
	# Mark E.2：出击时扣除配装费用
	if not GameManager.deduct_sortie_cost():
		push_warning("[Depart] 资源不足，无法出击")
		return
	var mission: Dictionary = MissionData.get_mission(GameManager.current_mission_id)
	var scene_path: String = mission.get("scene_path", "")
	if scene_path.is_empty():
		scene_path = next_scene
	Transitions.set_next_scene(scene_path)
	Transitions.transition( Transitions.transition_type.Diamond )

func ensure_main_weapon():
	"""确保当前车辆有主武器，如果没有则设置为机炮"""
	var vehicle_config: Dictionary = GameManager.get_vehicle_config(GameManager.current_vehicle)
	if vehicle_config.is_empty():
		GameManager.equip_part(GameManager.current_vehicle, "主武器类型", "machine_gun")
		return

	var main_weapon = vehicle_config.get("主武器类型")
	if main_weapon == null:
		GameManager.equip_part(GameManager.current_vehicle, "主武器类型", "machine_gun")
		print("主武器为空，已自动设置为机炮")

func npc():
	_start_npc_dialogue("npc_mechanic", npc_dialogue_resource)

func npc_quartermaster():
	_start_npc_dialogue("npc_quartermaster", qm_dialogue_resource)

func _start_npc_dialogue(npc_id: String, resource: DialogueResource) -> void:
	var sequence: Array = NPC_DIALOGUE_SEQUENCES.get(npc_id, ["start"])
	var title: String = GameManager.get_npc_dialogue_title(npc_id, sequence)

	var config: Dictionary = {
		"mode": "fullscreen",
		"pause_scene": true,
		"free_scene": false,
		"npc_id": npc_id,
	}
	if npc_bg_texture:
		config["bg_texture"] = npc_bg_texture
	if npc_char_left:
		config["char_left"] = npc_char_left
	if npc_char_right:
		config["char_right"] = npc_char_right
	_show_camp_dialogue(resource, title, config)

func _show_camp_dialogue(resource: DialogueResource, title: String, config: Dictionary) -> void:
	if not resource or not resource.titles.has(title):
		push_warning("[MilitaryCamp] 找不到对话段落 %s" % title)
		return
	if DialogueRunner.is_active() or get_tree().paused or Transitions.next_scene != &"":
		return
	if _mission_map != null and _mission_map.visible:
		return
	_set_player_control(false)
	DialogueRunner.dialogue_ended.connect(_on_camp_dialogue_ended, CONNECT_ONE_SHOT)
	DialogueRunner.start(resource, title, config)

func _on_camp_dialogue_ended(_resource: DialogueResource) -> void:
	_set_player_control(true)

func car_editor():
	Transitions.set_next_scene(car_editor_scene)
	Transitions.transition( Transitions.transition_type.Diamond )

func save():
	Transitions.set_next_scene(save_scene)
	Transitions.transition( Transitions.transition_type.Diamond )

func _unhandled_input(event: InputEvent) -> void:
	# 对话进行中不处理交互
	if DialogueRunner.is_active():
		return
	# 任务地图打开时不处理交互
	if _mission_map != null and _mission_map.visible:
		return
	if event.is_action_pressed("interact"):
		var building: Building = can_interact()
		if building != null:
			if building.name == "Depart":
				depart()
			elif building.name == "npc":
				npc()
			elif building.name == "npc_quartermaster":
				npc_quartermaster()
			elif building.name == "Save":
				save()
			elif building.name == "CarEditor":
				car_editor()

func can_interact() -> Building:
	for building: Building in $Buildings.get_children():
		if building.can_interact(player):
			return building
	return null

func _process(delta: float) -> void:
	# 面板打开时隐藏交互提示
	if _mission_map != null and _mission_map.visible:
		player.interaction_hint.visible = false
		return
	var building: Building = can_interact()
	player.interaction_hint.visible = building != null
	if building != null:
		player.interaction_hint.text = "F 出击" if building.name == "Depart" else "F 交互"
