extends Node

signal arena_difficulty_increased(arena_difficulty: int)

const DIFFICULTY_INTERVAL = 5

@export var end_screen_scene: PackedScene

@onready var timer = $Timer
@onready var objectives: ObjectiveManager = get_node_or_null("../ObjectiveManager")

var arena_difficulty = 0


func _ready():
	timer.timeout.connect(on_timer_timeout)


func _process(delta):
	var next_time_target = timer.wait_time - ((arena_difficulty + 1) * DIFFICULTY_INTERVAL)
	if timer.time_left <= next_time_target:
		arena_difficulty += 1
		arena_difficulty_increased.emit(arena_difficulty)


func _has_mission_objectives() -> bool:
	# BaseLevel 在子节点 ready 后才配置目标，不能在这里提前缓存判断结果。
	return objectives != null and not objectives.get_all_objectives().is_empty()


func get_time_elapsed() -> float:
	if _has_mission_objectives():
		return objectives.get_time_elapsed()
	return timer.wait_time - timer.time_left


func on_timer_timeout():
	# 有任务目标时，此计时器只控制难度节奏，不能抢在 BaseLevel 前结算。
	if _has_mission_objectives():
		return
	if not GameManager.apply_mission_result("victory"):
		return
	GlobalSaveData.save_game()
	var end_screen_instance = end_screen_scene.instantiate()
	add_child(end_screen_instance)
	end_screen_instance.play_jingle()
	MetaProgression.save()
