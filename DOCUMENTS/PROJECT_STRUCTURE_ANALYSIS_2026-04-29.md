# RingSurvivor2 项目实现结构剖析

日期：2026-04-29  
项目路径：`d:\tools\godot\Projects\RingSurvivor2`  
引擎：Godot 4.5.x / GDScript  
当前主场景：`scenes/Levels/MainMenu.tscn`

## 0. 方法说明与交叉复核结论

用户要求启动 `gpt`、`claude`、`gemini` 三个 thinking subagent 分别剖析项目，再对比一致性。当前 IDE 工具环境没有真实启动三家外部模型或外部 thinking subagent 的接口，因此本文件没有伪造外部模型输出。

为尽量贴近该流程，本次采用以下可审计替代流程：

- **视角 A：架构/入口视角**
  - 关注 `project.godot`、autoload、主场景、场景跳转、目录分层、全局单例职责。
- **视角 B：玩法流程/核心循环视角**
  - 关注新游戏、军营、任务地图、配装、出击、战斗、目标、结算、回营的端到端链路。
- **视角 C：数据/状态/风险视角**
  - 关注 `GameManager`、`MissionData`、`SaveData`、`AbilityUpgradeData`、`UpgradeManager`、资源经济、升级池、实现与文档/数据的潜在不一致。

三视角核对结果：

- **一致结论**：项目核心是“全局状态单例 + 数据表 + 场景树组件”的 Godot 架构。`GameManager` 是局外/局内状态中枢，`MissionData` 是任务纯数据表，正式战斗关卡继承 `BaseLevel`，战斗内目标由 `ObjectiveManager` 管理，敌人由各关卡自己的 EnemyManager 生成，玩家车辆由 `player.gd + velocity_component.gd + WeaponUpgradeHandler + UpgradeManager` 组合实现。
- **一致结论**：核心循环当前静态链路成立：`MainMenu -> MilitaryCamp -> MissionMap -> GameManager.select_mission/deduct_sortie_cost -> mission scene -> BaseLevel/GameManager.start_mission -> ObjectiveManager -> GameManager.apply_mission_result -> EndScreen -> MilitaryCamp`。
- **不一致/需注意点**：部分历史/测试系统仍存在，例如 `Level1`、`LevelTest`、`ArenaTimeManager` 与正式 `BaseLevel` 流程并存；`GameData.json` 中 `improved_sedan` 的备注说“不能搭载武器”，但新游戏默认配置为 `improved_sedan + machine_gun`；正式任务与测试任务的污染条件/默认污染值存在测试用途差异。这些不一定是 bug，但文档中应明确。

## 1. 项目总体定位

RingSurvivor2 当前实现形态是一个 Godot 2D 项目，玩法由以下模块拼接：

- **局外基地/AVG/RPG 层**
  - 主菜单、军营、NPC 对话、存档、配装、任务地图、章节推进。
- **任务地图与局外策略层**
  - 任务解锁、时段消耗、污染变化、出击条件、配装成本、奖励预览。
- **战斗关卡层**
  - 车辆驾驶、生存者式自动武器/配件、经验升级、升级卡池、敌潮生成、目标完成、素材掉落。
- **Roguelike 升级层**
  - 每局开始清空局内升级，通过经验升级抽取能力/配件/强化；局内获得配件可在结算后解锁到局外。
- **局外成长/资源层**
  - 污染能量 `pollution_energy` 与材料统一存在 `GameManager.materials` 中，用于出击消耗、通关奖励和结算收益。

## 2. 引擎配置与项目入口

### 2.1 `project.godot`

关键配置：

- **项目名**：`花园都市的沙心水源`
- **主场景**：`run/main_scene="uid://2tjcnb2um8aa"`
  - 该 uid 对应 `scenes/Levels/MainMenu.tscn`
- **显示配置**：
  - 设计视口：`1920x1080`
  - 窗口覆盖：`1280x720`
  - stretch mode：`canvas_items`
- **渲染**：`gl_compatibility`
- **输入**：
  - `up/down/left/right`：车辆移动/转向
  - `pause`：暂停菜单
  - `LeftClick`
  - `interact`：军营交互
- **物理层命名**：
  - layer 1: `wall`
  - layer 2: `player`
  - layer 3: `hitbox`
  - layer 4: `enemy`
  - layer 5: `energy`

### 2.2 Autoload 单例

`project.godot` 的 `[autoload]` 是项目架构核心：

- **`PhantomCameraManager`**
  - 插件相机管理器。
- **`DialogueManager`**
  - 第三方 dialogue_manager 插件。
- **`Transitions`**
  - `Transitions/transitions.tscn`，统一场景过渡与延迟切换。
- **`GameManager`**
  - `Scripts/Managers/gameManager.gd`，最重要的全局状态管理器。
- **`MetaProgression`**
  - `scenes/autoload/meta_progression.gd`，旧/元进度货币和升级保存。
- **`GameEvents`**
  - `scenes/autoload/game_events.tscn`，事件总线。
- **`JsonManager`**
  - `Scripts/Managers/JsonManager.gd`，读取 `Data/GameData.json`。
- **`GlobalSaveData`**
  - `Scripts/Save/SaveData.gd`，存档读写。
- **`GlobalFomulaManager`**
  - `Scripts/Managers/FomulaManager.gd`，伤害公式、比例尺、污染等级。
- **`AbilityUpgradeData`**
  - `Scripts/AbilityUpgradeData.gd`，升级条目数据库。
- **`DamageTextHelper`**
  - 浮动伤害数字颜色/显示辅助。
- **`DebugConsole`**
  - 调试控制台。
- **`DialogueRunner`**
  - `scenes/autoload/dialogue_runner.gd`，统一 AVG/对话运行器。

## 3. 目录结构与职责分层

### 3.1 `Scripts/`

偏“全局数据、局外 UI、系统逻辑”。

- **`Scripts/Managers/gameManager.gd`**
  - 全局状态、任务、章节、装备配置、出击费用、结算。
- **`Scripts/MissionData.gd`**
  - 任务/目的地/场景路由/出击条件/污染变化的纯数据与查询函数。
- **`Scripts/EquipmentCostData.gd`**
  - 武器、配件、预升级的出击费用计算。
- **`Scripts/AbilityUpgradeData.gd`**
  - Roguelike 升级条目与图标映射。
- **`Scripts/UpgradeEffectManager.gd`**
  - 升级效果数值配置和 `get_effect()`。
- **`Scripts/WeaponUpgradeHandler.gd`**
  - 武器强化运行时效果中枢。
- **`Scripts/CarEditor.gd`**
  - 局外配装 UI 控制。
- **`Scripts/Save/SaveData.gd`**
  - JSON 存档。
- **`Scripts/Managers/JsonManager.gd`**
  - 读取 `Data/GameData.json` 中车辆/武器/装甲基础数据。
- **`Scripts/Managers/FomulaManager.gd`**
  - 伤害公式、`METERS_TO_PIXELS = 16.0`、污染等级枚举。
- **`Scripts/weighted_table.gd`**
  - 权重随机表，被敌人生成和升级池使用。

### 3.2 `Data/`

- **`Data/GameData.json`**
  - 车辆类型：`improved_sedan`、`wheeled_vehicle`、`armored_car`、`tank`
  - 主武器类型：`machine_gun`、`howitzer`、`tank_gun`、`missile`
  - 装甲类型：`homogeneous_steel`、`composite`、`light_material`

这是装备基础属性来源，`GameManager.get_player_property()` 通过 `JsonManager` 读取。

### 3.3 `scenes/Levels/`

偏“场景与关卡”。

- **`MainMenu.tscn` + `Scripts/MainMenu.gd`**
  - 主菜单入口。
- **`MilitaryCamp/MilitaryCamp.tscn` + `MilitaryCamp.gd`**
  - 军营核心场景。
- **`CarEditor.tscn` + `Scripts/CarEditor.gd`**
  - 配装场景。
- **`LevelDesert/LevelDesert.tscn` + `level_desert.gd`**
  - 沙漠正式关卡。
- **`LevelContaminated/LevelContaminated.tscn` + `level_contaminated.gd`**
  - 污染带正式关卡。
- **`LevelBoss/LevelBoss.tscn` + `level_boss.gd`**
  - Boss 正式关卡。
- **`LevelTest/LevelTest.tscn`**
  - 测试关卡。
- **`Level1/Level1.tscn`**
  - 较旧/历史关卡。
- **`base_level.gd`**
  - 正式战斗关卡基类。

### 3.4 `scenes/manager/`

偏“局内管理器”。

- **`upgrade_manager.gd`**
  - 局内升级数据库、升级池、升级抽取、升级应用。
- **`objective_manager.gd`**
  - 关卡目标状态机。
- **`experience_manager.gd`**
  - 经验收集、升级事件。
- **`arena_time_manager.gd`**
  - 旧/通用时间难度管理器，部分正式流程已由 `ObjectiveManager` 的时间目标替代。
- **`enemy_manager.gd`**
  - 通用敌人管理器，正式大关卡更常使用各自专用 EnemyManager。

### 3.5 `scenes/game_object/`

偏“战斗实体”。

- **`player/player.gd`**
  - 战斗玩家车辆主体。
- **敌人**
  - `sand_scarab`
  - `spore_caster`
  - `charger_enemy`
  - `bomber_enemy`
  - `tank_enemy`
  - `spitter_enemy`
- **Boss**
  - `boss_titan`
  - `boss_hive`
- **掉落物/目标物**
  - `collectible.gd`
  - `experience_vial.gd`
  - `defend_outpost.gd`

### 3.6 `scenes/component/`

偏“可复用组件”。

- **`health_component.gd`**
  - 生命/死亡/回复。
- **`velocity_component.gd`**
  - 敌人通用移动 + 玩家车辆物理。
- **`hurtbox_component.gd`**
  - 受击盒，应用伤害并显示浮动文字。
- **`hitbox_component.gd`**
  - 命中盒，携带伤害数据。
- **`terrain_zone.gd`**
  - 地形区域，影响玩家速度/抓地力与敌人速度。
- **掉落、死亡、闪烁、音频随机播放等组件**

### 3.7 `scenes/ability/`

偏“武器/配件能力”。

主武器控制器：

- `machine_gun_ability_controller`
- `howitzer_ability_controller`
- `tank_gun_ability_controller`
- `missile_weapon_ability_controller`

配件控制器由 `player.gd` 的 `ACCESSORY_CONTROLLER_MAP` 映射实例化，例如：

- `mine`
- `smoke_grenade`
- `radio_support`
- `laser_suppress`
- `external_missile`
- `auto_turret`
- `shield_emitter`
- `emp_pulse`
- `grav_trap`
- `acid_sprayer`
- 等。

## 4. 主流程：从启动到回营

### 4.1 主菜单

场景：`scenes/Levels/MainMenu.tscn`  
脚本：`Scripts/MainMenu.gd`

关键导出：

- `next_scene = res://scenes/Levels/MilitaryCamp/MilitaryCamp.tscn`
- `load_scene = res://scenes/Levels/LoadUI.tscn`

流程：

1. `_ready()` 播放反向转场进入。
2. `goto_next_scene()` 播放转场。
3. 动画结束后 `change_scene_to_file(next_scene)`。
4. `load()` 通过 `Transitions.set_next_scene(load_scene)` 去读档界面。
5. `quit()` 退出游戏。

### 4.2 军营

场景：`scenes/Levels/MilitaryCamp/MilitaryCamp.tscn`  
脚本：`scenes/Levels/MilitaryCamp/MilitaryCamp.gd`

军营负责：

- 显示 `ProgressionHUD`
- 与建筑交互
- 打开任务地图
- 跳转配装界面
- 跳转存档界面
- 启动 NPC 对话

关键函数：

- **`depart()`**
  - 若没有 autosave，则 `GameManager.init_game()`。
  - 打开任务地图 `_open_mission_map()`。
- **`_open_mission_map()`**
  - 实例化 `scenes/ui/mission_map.tscn`。
  - 连接 `mission_confirmed` 与 `canceled`。
  - 关闭玩家控制。
- **`_on_mission_confirmed(mission_id)`**
  - 恢复玩家控制。
  - 调用 `GameManager.select_mission(mission_id)`。
  - 成功则 `_start_depart()`。
- **`_start_depart()`**
  - `ensure_main_weapon()` 保证有主武器。
  - `GameManager.deduct_sortie_cost()` 扣除当前配装出击费用。
  - 读取 `MissionData.get_mission(current_mission_id)` 的 `scene_path`。
  - 通过 `Transitions` 切到任务场景。
- **`car_editor()`**
  - 进入配装场景。
- **`save()`**
  - 进入存档 UI。
- **`npc()` / `npc_quartermaster()`**
  - 通过 `DialogueRunner.start()` 播放 NPC 对话。

### 4.3 任务地图

场景：`scenes/ui/mission_map.tscn`  
脚本：`scenes/ui/mission_map.gd`

职责：

- 根据 `MissionData.DESTINATIONS` 创建目的地按钮。
- 根据 `MissionData.get_missions_for_destination()` 显示任务列表。
- 根据 `GameManager.is_mission_unlocked()` 显示锁定/通关状态。
- 显示任务描述、难度、目标、奖励预览、出击条件、出击费用、污染变化。
- 确认任务后发出 `mission_confirmed(mission_id)` 信号。

确认按钮禁用逻辑综合：

- 任务未解锁。
- 当前时段不允许。
- 剩余时段不足。
- `MissionData.all_sortie_conditions_met()` 不满足。
- `EquipmentCostData.can_afford()` 判断出击费用不足。

### 4.4 配装界面

场景：`scenes/Levels/CarEditor.tscn`  
脚本：`Scripts/CarEditor.gd`

职责：

- 选择车辆槽位。
- 切换装备槽：`主武器类型`、`装甲类型`、`配件`。
- 显示装备列表。
- 显示装备信息与按钮状态。
- 解锁、装备、卸下配件/武器/装甲。
- 预览当前配装的出击费用。

数据来源：

- 主武器/装甲：`Data/GameData.json`
- 配件：`AbilityUpgradeData.entries` 中 `upgrade_type == "accessory"`
- 解锁状态：`GameManager.unlocked_parts`
- 配置写入：`GameManager.equip_part()` / `GameManager.unload_part()`
- 配件预升级等级：`GameManager.set_accessory_level()` / `get_brought_in_accessory_level()`

### 4.5 战斗关卡进入

正式关卡继承 `BaseLevel`。

`BaseLevel._ready()` 顺序：

1. `GameManager.start_mission()`
   - 清空上一局 `current_upgrades`
   - 清空 `roll_points`
   - 清空 `session_materials`
   - 清空 `session_acquired_upgrades`
   - 连接 `GameEvents.ability_upgrade_added` 以追踪本局获得升级
2. 连接玩家 `HealthComponent.died` 到 `_on_player_died()`。
3. 播放进入转场。
4. `_init_upgrade_manager()`。
5. `_setup_objectives()`，由子类配置目标。
6. 连接 `ObjectiveManager` 信号：
   - `all_primary_completed -> _on_victory`
   - `primary_failed -> _on_defeat`
   - `objective_state_changed -> _on_objective_changed`
7. 连接 `GameEvents.collectible_collected`。
8. `_configure_level()`，由子类做区域、敌人生成等配置。

### 4.6 战斗胜负与结算

胜利：

- `ObjectiveManager` 判断所有主目标完成。
- 发出 `all_primary_completed`。
- `BaseLevel._on_victory()` 调用：
  - `objective_manager.get_completed_secondary_ids()`
  - 子类 `_get_victory_bonus()`
  - 子类 `_get_objective_rewards()`
  - `GameManager.apply_mission_result("victory", ...)`
  - `GlobalSaveData.save_game()`
  - 实例化 `end_screen_scene`
  - `end_screen_instance.set_victory()`
  - `end_screen_instance.show_settlement(GameManager.get_last_settlement())`

失败：

- 主目标失败或玩家死亡。
- 调用 `GameManager.apply_mission_result("defeat")`。
- 存档并显示失败结算。

### 4.7 结算界面与回营

场景：`scenes/ui/end_screen.tscn`  
脚本：`scenes/ui/end_screen.gd`

关键导出：

- `continue_scene = res://scenes/Levels/MilitaryCamp/MilitaryCamp.tscn`
- `quit_scene = res://scenes/Levels/MainMenu.tscn`

流程：

- `_ready()` 时 `get_tree().paused = true`。
- `show_settlement(settlement)` 显示：
  - 损失说明
  - 升级返还污染能量
  - 带出素材
  - 通关奖励
  - 次要目标奖励
  - 新解锁配件
- `on_continue_button_pressed()`：
  - 取消暂停
  - `Transitions.set_next_scene(continue_scene)`
  - 回到军营
- `on_quit_button_pressed()`：
  - 回主菜单

## 5. `GameManager`：全局状态核心

路径：`Scripts/Managers/gameManager.gd`

这是项目最核心的全局单例，承担局外和局内的状态协调。

### 5.1 持久化状态

- **时间**
  - `day`
  - `time_phase`
  - `PHASES_PER_DAY = 3`
- **污染值**
  - `pollution`
- **任务进度**
  - `mission_progress`
  - 每个任务保存 `unlocked`、`clear_count`、`best_score`、`max_difficulty`、`completed_objectives`
- **章节进度**
  - `chapter_progress`
  - `chapter`
- **NPC 对话进度**
  - `npc_dialogues`
- **局外目标**
  - `objectives`
- **车辆配置**
  - `vehicles_config`
- **解锁车辆与部件**
  - `unlocked_vehicles`
  - `unlocked_parts`
- **材料与货币**
  - `materials`
  - `pollution_energy` 是 `materials["pollution_energy"]` 的快捷属性。

### 5.2 运行时状态

- `current_mission_id`
- `current_vehicle`
- `current_skill`
- `current_upgrades`
- `roll_points`
- `mission_resolved`
- `session_materials`
- `session_player_died`
- `session_acquired_upgrades`
- `_last_settlement`

### 5.3 新游戏初始化

`init_game()` 设置：

- `day = 1`
- `time_phase = 1`
- `pollution = 7000`
- 默认车辆配置：
  - 车辆：`improved_sedan`
  - 主武器：`machine_gun`
  - 装甲：`null`
  - 配件：`[]`
- 默认解锁：
  - 车辆槽 0
  - 主武器 `machine_gun`
- 初始材料：
  - `pollution_energy = 100000`

### 5.4 车辆与属性计算

`GameManager.get_player_property(property_name)` 从三个来源叠加：

- 车型基础：`车辆类型`
- 装甲基础：`装甲类型`
- 主武器基础：`主武器类型`

衍生接口：

- `get_player_base_damage()`
- `get_player_hard_attack_multiplier_percent()`
- `get_player_soft_attack_multiplier_percent()`
- `get_player_hard_attack_depth_mm()`
- `get_player_armor_thickness()`
- `get_player_armor_coverage()`
- `get_player_armor_damage_reduction_percent()`
- `get_player_max_health()`

### 5.5 任务选择与出击

- `select_mission(mission_id)`
  - 检查任务存在。
  - 检查解锁状态。
  - 检查时段。
  - 检查剩余时间段。
  - 设置 `current_mission_id` 和 HUD 文本。
- `get_total_sortie_cost()`
  - 使用 `EquipmentCostData.calc_total_sortie_cost()`。
- `can_afford_sortie()`
  - 检查材料是否足够。
- `deduct_sortie_cost()`
  - 实际扣资源。

### 5.6 任务开始

`start_mission()`：

- `mission_resolved = false`
- 清空 `current_upgrades`
- `roll_points = 0`
- 清空本局素材、死亡标记、升级记录
- 连接 `GameEvents.ability_upgrade_added` 到 `_on_session_upgrade_added()`
- 设置 HUD 文本为执行中

### 5.7 任务结算

`apply_mission_result(result, completed_obj_ids, victory_bonus, objective_rewards)`：

- 防止重复结算：`mission_resolved`
- 推进时段：`_advance_time_phase_by(time_cost)`
- 根据 `MissionData.calc_pollution_after()` 或默认规则改变污染
- 胜利时 `record_mission_clear()`
- `_build_settlement()` 构建并发放收益
- 更新 HUD 文本

`_build_settlement()` 核心：

- 根据本局 `current_upgrades` 计算升级返还污染能量。
- 根据胜败/是否死亡计算带出比例。
- 将 `session_materials` 按比例带出。
- 胜利奖励和次要目标奖励不受损失比例影响。
- 本局获得过的 `upgrade_type == "accessory"` 自动解锁到局外。
- 断开本局升级追踪信号。
- 返回结算字典给 `EndScreen` 展示。

## 6. `MissionData`：任务纯数据表

路径：`Scripts/MissionData.gd`

### 6.1 目的地

`DESTINATIONS` 定义任务地图上的 6 个目的地：

- `patrol_zone`：外围巡逻区
- `scrapyard`：废弃工厂
- `contamination_belt`：污染带
- `comm_outpost`：通信据点
- `titan_lair`：巨兽巢穴
- `deep_hive`：虫巢深处

每个目的地包含：

- `id`
- `name`
- `map_position`
- `icon`
- `missions`

### 6.2 任务

`MISSIONS` 当前包含正式任务和测试任务：

- `recon_patrol`：野外侦察
- `salvage_run`：残骸回收
- `containment`：污染封锁
- `extermination`：歼灭行动
- `outpost_defense`：据点保卫
- `titan_hunt`：巨兽讨伐
- `hive_assault`：虫巢清剿
- `high_risk_sweep`：高危清剿
- `level_test`：测试关卡

每个任务通常包含：

- `id`
- `name`
- `description`
- `destination_id`
- `difficulty`
- `time_cost`
- `allow_phases`
- `reward_preview`
- `pollution_rules`
- `unlock_condition`
- `sortie_conditions`（可选）
- `objectives`（仅 UI 显示）

注意：`MissionData` 的 `objectives` 只用于显示，真实逻辑由各关卡脚本调用 `ObjectiveManager.add_objective()` 配置。

### 6.3 场景路由

`MISSION_SCENE_MAP`：

- `recon_patrol`、`salvage_run` -> `LevelDesert.tscn`
- `containment`、`extermination`、`outpost_defense`、`high_risk_sweep` -> `LevelContaminated.tscn`
- `titan_hunt`、`hive_assault` -> `LevelBoss.tscn`

未配置任务使用：

- `DEFAULT_SCENE_PATH = res://scenes/Levels/LevelTest/LevelTest.tscn`

### 6.4 条件系统

支持的出击条件：

- `min_pollution`
- `max_pollution`
- `min_day`
- `max_day`
- `has_weapon`
- `has_armor`
- `min_pollution_energy`
- `cleared_mission`

### 6.5 污染变化

`calc_pollution_after(current_pollution, mission, result)` 根据任务的 `pollution_rules` 计算。

任务可定义：

- 胜利：`mult` + `add`
- 失败：`mult` + `add`

## 7. 存档系统

路径：`Scripts/Save/SaveData.gd`

默认存档路径：`user://autosave.json`

保存字段：

- `game_state`
  - day
  - time_phase
  - pollution
  - mission_progress
  - chapter_progress
  - npc_dialogues
  - objectives
  - chapter
- `selection`
  - current_vehicle
  - current_skill
- `vehicles_config`
- `unlocked_vehicles`
- `unlocked_parts`
- `materials`
- `save_time`

读取时做两类规范化：

- `_normalize_vehicles_config()`
  - 配件只保留 String id。
  - 保留 `配件等级`，且只保留 String key。
- `_normalize_unlocked_parts()`
  - `配件` 中只保留 String id。

兼容旧存档：

- 若旧存档有 `money` 且 `materials` 没有 `pollution_energy`，则把 `money` 转为 `materials["pollution_energy"]`。

## 8. 装备与出击费用系统

路径：`Scripts/EquipmentCostData.gd`

费用不是装备时扣除，而是出击时根据当前配装扣除。

### 8.1 主武器费用

- `machine_gun`：免费
- `howitzer`：污染能量 300 + 废金属 1
- `tank_gun`：污染能量 500 + 废金属 2
- `missile`：污染能量 600 + 废金属 1 + 能量核心 1

### 8.2 配件费用

按 Tier 大致分为：

- T1 白品质：污染能量 100
- T2 蓝品质：污染能量 200
- T3 紫品质：污染能量 400 + 废金属 1
- T4 红品质：污染能量 600 + 特殊材料/废金属

### 8.3 配件预升级费用

`MAX_ACCESSORY_LEVEL = 3`

`get_accessory_total_cost(accessory_id, level)`：

- level 1：基础费用。
- level 2/3：每额外等级增加基础值的 50%。

### 8.4 总费用计算

`calc_total_sortie_cost(vehicle_config)`：

1. 合并主武器费用。
2. 合并装甲费用。
3. 合并配件费用。
4. 配件费用考虑 `配件等级`。

## 9. 战斗关卡基类与正式关卡

### 9.1 `BaseLevel`

路径：`scenes/Levels/base_level.gd`

统一职责：

- 调用 `GameManager.start_mission()`。
- 初始化升级池。
- 配置并连接目标管理器。
- 监听玩家死亡。
- 监听收集物拾取。
- 处理胜利、失败、结算、存档、EndScreen。
- 提供 Boss 生成接口。
- 提供敌人死亡通知入口。
- 提供收集物掉落逻辑。
- 提供区域检测辅助函数。
- 提供暂停菜单。

子类覆写点：

- `_setup_objectives()`
- `_configure_level()`
- `_on_enemy_killed_objectives()`
- `_on_collectible_collected_objectives()`
- `_on_area_reached()`
- `_get_boss_id_for_objective()`
- `_get_victory_bonus()`
- `_get_objective_rewards()`

### 9.2 `LevelDesert`

路径：`scenes/Levels/LevelDesert/level_desert.gd`

对应任务：

- `recon_patrol`
- `salvage_run`

特点：

- 大型开阔沙漠。
- 单个 PlayArea。
- 默认激活敌人区域 `REGION_TYPE_1`。
- 无 Boss。
- 有沙漠素材掉落。
- 当前已最小接入 `TerrainZone` 测试区域：`SoftSandTest`。

任务逻辑：

- `recon_patrol`
  - 主目标：存活 600 秒。
  - 次要目标：击杀 60 只敌人。
  - 通关奖励：污染能量 200。
- `salvage_run`
  - 主目标：收集 80 个能量核心。
  - 次要目标：击杀 100 只敌人。
  - 通关奖励：污染能量 260。

### 9.3 `LevelContaminated`

路径：`scenes/Levels/LevelContaminated/level_contaminated.gd`

对应任务：

- `containment`
- `extermination`
- `outpost_defense`
- `high_risk_sweep`

特点：

- 大型污染带。
- 外围区 + 核心区。
- `HazardZones` 环境伤害区域。
- 进入毒雾每 2 秒造成 2 点伤害。
- 可生成防守据点。

任务逻辑：

- `containment`
  - 主目标：存活 600 秒。
  - 次要目标：击杀 15 只精英敌人。
- `extermination`
  - 主目标：600 秒内击杀 150 只敌人。
  - 次要目标：击杀 10 只精英敌人。
- `outpost_defense`
  - 主目标：保护据点 600 秒。
  - 次要目标：据点血量保持 50% 以上。
- `high_risk_sweep`
  - 主目标：击杀 200 只敌人。
  - 次要目标：击杀 25 只精英敌人。

### 9.4 `LevelBoss`

路径：`scenes/Levels/LevelBoss/level_boss.gd`

对应任务：

- `titan_hunt`
- `hive_assault`

特点：

- 中型 Boss 场地。
- 外围区 + BossArena。
- 进入中央区域触发区域目标和 Boss 生成。

任务逻辑：

- `titan_hunt`
  - 主目标 1：到达巨兽巢穴。
  - 主目标 2：击杀污染巨兽，前置为到达巢穴。
  - 次要目标：120 秒内击杀巨兽。
  - Boss：`boss_titan`
- `hive_assault`
  - 主目标 1：调查污染源。
  - 主目标 2：击杀孵化母体。
  - 次要目标：击杀 30 只膨爆蜱。
  - 次要目标：收集 10 个生物样本。
  - Boss：`boss_hive`

## 10. `ObjectiveManager` 目标系统

路径：`scenes/manager/objective_manager.gd`

目标字段：

- `id`
- `display_name`
- `primary`
- `state`
  - `hidden`
  - `active`
  - `completed`
  - `failed`
- `progress`
- `target`
- `timer`
- `time_limit`
- `survive`
- `after`

信号：

- `all_primary_completed`
- `primary_failed`
- `objective_state_changed(obj_id, new_state)`

核心规则：

- 没有 `after` 的目标默认 `active`。
- 有 `after` 的目标默认 `hidden`。
- 前置目标完成后，后续目标激活。
- 生存类目标 `survive == true`：时间到即完成。
- 非生存主目标：时间到即失败。
- 非生存次要目标：时间到失败，但不影响全局胜负。
- 所有主目标完成时触发胜利。
- 任一主目标失败时触发失败。

## 11. 敌人生成系统

正式关卡使用各自专用 EnemyManager，例如：

- `LevelDesert/desert_enemy_manager.gd`
- `LevelContaminated/contaminated_enemy_manager.gd`
- `LevelBoss/boss_enemy_manager.gd`

以 `desert_enemy_manager.gd` 为例：

- 使用 `WeightedTable` 维护敌人场景权重。
- 根据当前任务难度设置：
  - HP 倍率
  - 生成上限加成
  - 精英概率
- 定时器触发生成。
- 当前区域为 `NONE` 时不生成。
- 根据玩家周围 `SPAWN_RADIUS` 找生成点。
- 随机敌人加入 `random_enemy` 分组并跟踪计数。
- 敌人死亡时通知父关卡 `notify_enemy_killed(enemy)`。

生成敌人示例：

- `SandScarab`
- `SporeCaster`
- `DuneBeetle`
- `BloatTick`
- `RustHulk`
- `AcidSpitter`

精英机制：

- 根据难度概率生成精英。
- 精英缩放到 `1.5`。
- `enemy_rank = 1`。
- HP 再乘以 3。
- 经验掉落概率提高。

## 12. 玩家车辆、驾驶与地形

### 12.1 玩家主体

路径：`scenes/game_object/player/player.gd`

职责非常集中：

- 玩家车辆移动。
- 生命与受伤处理。
- 接触敌人的碰撞伤害。
- 装备主武器控制器。
- 装备/局内获得配件控制器。
- 被动配件状态同步。
- 升级后重算属性。
- 地形修正。
- 漂移/碰撞伤害相关扩展。

### 12.2 车辆物理

玩家 `_ready()` 中：

- `velocity_component.use_vehicle_physics = true`
- `_apply_vehicle_type_physics()` 设置车型参数。
- `_move_direction_angle = rotation`

`player.gd` 的车型物理预设：

- `improved_sedan`
- `wheeled_vehicle`
- `armored_car`
- `tank`

每个预设包含：

- `forward_acceleration`
- `brake_deceleration`
- `natural_deceleration`
- `reverse_speed_ratio`
- `grip_factor`
- `rotation_speed_base`

`_process(delta)` 中：

- 左右输入控制转向。
- 转向受到速度曲线影响。
- 倒车时转向反转。
- W/S 控制油门、刹车、倒车。
- 调用 `velocity_component.vehicle_update()` 与 `vehicle_move()`。

### 12.3 `VelocityComponent`

路径：`scenes/component/velocity_component.gd`

双用途：

- 敌人普通移动：`accelerate_to_player()`、`accelerate_in_direction()`、`move()`。
- 玩家车辆物理：`vehicle_update()`、`vehicle_move()`。

车辆模型：

- `current_speed` 是标量速度。
- 正值前进，负值倒车。
- 有前进加速度、刹车减速度、自然减速。
- 有倒车最大速度比例。
- 实际移动方向 `_move_direction_angle` 渐进跟随车头方向。
- `grip_factor` 越高越跟手，越低越漂移。
- `terrain_speed_multiplier` 和 `terrain_grip_multiplier` 可由地形区修正。

漂移判定：

- `drift_angle > 15°`
- 且当前速度超过最大速度 40%。

### 12.4 `TerrainZone`

路径：`scenes/component/terrain_zone.gd`

职责：

- Area2D 地形区。
- 玩家进入时调用 `player.set_terrain(speed_multiplier, grip_multiplier)`。
- 玩家离开时恢复或应用栈顶地形。
- 支持重叠区域，使用静态 `_active_terrain_stack` 后进优先。
- 可选影响敌人速度。

导出变量：

- `terrain_name`
- `speed_multiplier`
- `grip_multiplier`
- `affects_enemies`
- `enemy_speed_multiplier`

当前正式接入：

- `LevelDesert.tscn` 中的 `Regions/TerrainZones/SoftSandTest`。
- `LevelContaminated` / `LevelBoss` 暂未正式设计地形区。

## 13. 战斗伤害与生命系统

### 13.1 `HealthComponent`

路径：`scenes/component/health_component.gd`

职责：

- `max_health`
- `current_health`
- `damage(amount, context)`
- `heal(heal_amount)`
- `get_health_percent()`
- `check_death()`

信号：

- `died`
- `health_changed`
- `health_decreased`
- `healed(amount)`

特殊：

- 玩家在 DebugConsole God Mode 下可免伤。
- 如果 owner 有 `before_take_damage()`，会先让 owner 修改伤害。
- 玩家 `player.gd` 利用此入口实现护盾、一次性免死、减伤等。

### 13.2 `HurtboxComponent`

路径：`scenes/component/hurtbox_component.gd`

职责：

- `apply_damage(amount, damage_source, is_critical)`。
- 生成浮动伤害文字。
- 应用声呐标记增伤。
- 调用绑定的 `HealthComponent.damage()`。
- 对武器伤害触发 `hit` 信号。

### 13.3 伤害公式

路径：`Scripts/Managers/FomulaManager.gd`

`calculate_damage()` 参数：

- 基础伤害
- 硬攻倍率
- 软攻倍率
- 硬攻深度
- 敌方装甲厚度
- 敌方覆甲率
- 敌方硬攻伤害减免

规则：

- 若硬攻深度 > 敌方装甲厚度：视为击穿。
- 击穿时硬攻和部分软攻生效，并扣除硬攻伤害减免。
- 未击穿时伤害按未覆甲部分计算。

## 14. 武器、配件与升级系统

### 14.1 升级数据

路径：`Scripts/AbilityUpgradeData.gd`

包含：

- 升级条目数组 `entries`
- 升级图标映射
- `get_entry(upgrade_id)` 查询

升级条目通常包含：

- `id`
- `name`
- `description`
- `quality`
- `max_level`
- `upgrade_type`
  - `enhancement`
  - `accessory`
- `exclusive_for`
- `exclusive_for_level`
- `prefix`

主武器专属升级使用：

- `exclusive_for = "mg"`
- `exclusive_for = "howitzer"`
- `exclusive_for = "tank_gun"`
- `exclusive_for = "missile"`

### 14.2 升级效果数据

路径：`Scripts/UpgradeEffectManager.gd`

职责：

- 维护 `upgrade_configs`。
- 支持 linear/custom 配置。
- `get_effect(upgrade_id, level)` 返回数值效果。
- `get_config(upgrade_id)` 返回完整配置。

大量复杂效果实际由 `WeaponUpgradeHandler` 或 `player.gd` 读取 `GameManager.current_upgrades` 后执行。

### 14.3 `UpgradeManager`

路径：`scenes/manager/upgrade_manager.gd`

职责：

- 初始化升级数据库。
- 初始化局内升级池。
- 根据当前主武器、已带入配件、本局配件决定可抽取词条。
- 抽取 3 张升级卡。
- 应用升级。
- 处理配件加入、强化升级、满级移除。
- 处理 prefix 互斥。
- 触发 `GameEvents.ability_upgrade_added`。

核心数据：

- `upgrade_database`
- `active_pools`
  - white
  - blue
  - purple
  - red
- `session_equipped_accessories`

本轮修复后的主武器专属逻辑：

- `MAIN_WEAPON_EXCLUSIVE_PREFIXES`
  - `machine_gun -> mg`
  - `howitzer -> howitzer`
  - `tank_gun -> tank_gun`
  - `missile -> missile`
- `MAIN_WEAPON_EXCLUSIVE_IDS`
  - `mg`
  - `howitzer`
  - `tank_gun`
  - `missile`

`initialize_active_pools()` 对主武器专属条目使用“当前装备主武器前缀”判断，而不是通用前置等级判断。

### 14.4 升级抽卡

流程：

1. `ExperienceManager` 收到经验瓶事件。
2. 经验满后发出 `GameEvents.level_up(current_level)`。
3. `UpgradeManager.on_level_up()` 实例化 `upgrade_screen.tscn`。
4. `pick_upgrades()` 从 `active_pools` 抽取卡牌。
5. 玩家选择后 `on_upgrade_selected()`。
6. `apply_upgrade(upgrade_id)` 修改 `GameManager.current_upgrades`。
7. 发出 `GameEvents.ability_upgrade_added`。
8. 玩家和武器处理器收到事件后更新运行时能力。

### 14.5 `WeaponUpgradeHandler`

路径：`Scripts/WeaponUpgradeHandler.gd`

由 `player.gd` 在 `_ready()` 中 `WeaponUpgradeHandler.new()` 并加为子节点。

职责：

- 作为 `instance` 暴露给武器/能力控制器。
- 根据 `GameManager.current_upgrades` 计算射速、伤害、暴击、穿透、弹道方向等修正。
- 维护复杂状态：
  - 连射层数
  - 爆射层数
  - 机炮过载层数
  - 致命一击计数
  - 专注目标与层数
  - 流血层数
  - 临时射速加成
  - 压制网、热切换等复杂效果

武器控制器可通过它获取：

- `get_fire_rate_modifier()`
- `get_fire_direction_modifier()`
- `get_damage_modifier()`
- 其他弹道/暴击/事件处理函数

### 14.6 主武器实例化

`player.gd.setup_equipped_abilities()` 根据当前车辆 `主武器类型` 添加控制器：

- `machine_gun` -> `machine_gun_ability_controller.tscn`
- `howitzer` -> `howitzer_ability_controller.tscn`
- `tank_gun` -> `tank_gun_ability_controller.tscn`
- `missile` -> `missile_weapon_ability_controller.tscn`

### 14.7 配件实例化

`player.gd` 将局外带入配件与局内获得配件合并：

- `GameManager.get_brought_in_accessories()`
- `upgrade_manager.get_session_equipped_accessories()`

然后通过 `ACCESSORY_CONTROLLER_MAP` 实例化对应控制器。

被动配件不一定有控制器，部分直接在 `player.gd` 中通过 `_sync_passive_accessories()` 和伤害/回复/移动逻辑处理。

## 15. 经验、掉落与素材带出

### 15.1 经验

`experience_manager.gd`：

- 监听 `GameEvents.experience_vial_collected(number)`。
- 增加经验。
- 经验满后等级 +1。
- 发出 `GameEvents.level_up(new_level)`。

### 15.2 敌人死亡

典型流程：

1. 敌人 `HealthComponent.died`。
2. EnemyManager 跟踪的死亡回调 `_on_random_enemy_died(enemy)`。
3. 调用父关卡 `notify_enemy_killed(enemy)`。
4. `BaseLevel.notify_enemy_killed(enemy)`：
   - 尝试掉落素材 `Collectible.spawn_at()`。
   - 解析敌人 rank/class。
   - 调用子类 `_on_enemy_killed_objectives()` 推进目标。

### 15.3 收集物

`BaseLevel._on_collectible_collected(collectible_type)`：

- `GameManager.collect_session_material(collectible_type)` 累加本局素材。
- 调用子类 `_on_collectible_collected_objectives()` 推进收集目标。

### 15.4 结算带出

`GameManager._build_settlement()`：

- 胜利：100% 带出。
- 失败但存活：损失 10%-30%。
- 失败且死亡：损失 60%-90%。
- 升级返还能量和本局素材受损失比例影响。
- 通关奖励和次要目标奖励仅胜利时发放，不受损失比例影响。

## 16. 对话与章节推进

### 16.1 `DialogueRunner`

路径：`scenes/autoload/dialogue_runner.gd`

支持：

- overlay 模式。
- fullscreen 模式。
- 暂停后方场景。
- 对话结束后释放场景或跳转。
- 背景图与左右角色立绘。
- NPC 对话结束后自动推进 `GameManager.npc_dialogues[npc_id]`。

### 16.2 军营 NPC

`MilitaryCamp.gd` 中：

- `npc_mechanic` 对话序列：`intro/day2/day3/idle`
- `npc_quartermaster` 对话序列：`intro/day2/day3/day4/idle`

### 16.3 章节系统

`GameManager.CHAPTER_DEFINITIONS`：

- 第一章：需要 `recon_patrol`、`salvage_run`
- 第二章：需要 `containment`、`extermination`、`outpost_defense`
- 第三章：需要 `titan_hunt`、`hive_assault`

章节完成后：

- 发放材料奖励。
- 解锁下一章。
- 推进 NPC 对话索引。

## 17. UI 系统

关键 UI：

- `MainMenu.tscn`
  - 开始、读取、选项、退出。
- `MilitaryCamp.tscn`
  - 军营建筑交互。
- `mission_map.tscn`
  - 任务地图覆盖层。
- `CarEditor.tscn`
  - 配装。
- `upgrade_screen.tscn`
  - 升级卡牌。
- `end_screen.tscn`
  - 战斗结算。
- `objective_hud.gd`
  - 关卡内目标显示。
- `progression_hud.gd`
  - 军营进度概览。
- `pause_menu.gd`
  - 暂停菜单。

UI 与逻辑的典型连接方式：

- UI 调用 `GameManager` 或 `MissionData` 查询状态。
- UI 发出信号给场景脚本。
- 场景脚本再进行状态修改或场景跳转。
- 战斗内 UI 通过事件总线 `GameEvents` 接收经验、血量、升级等变化。

## 18. 转场系统

路径：`Transitions/transitions.gd`

职责：

- 作为 CanvasLayer 覆盖屏幕。
- 提供多种转场动画枚举：
  - Swipe
  - Square
  - Circle
  - Diamond
  - Line
- `set_next_scene(scene)` 设置动画结束后的场景。
- `_on_animation_finished()` 中若 `next_scene` 不为空则 `change_scene_to_file(next_scene)`。

项目中大量场景跳转都走 `Transitions`：

- 主菜单进入军营。
- 军营进入配装/存档/任务。
- 任务结算继续回军营。

## 19. 事件总线

路径：`scenes/autoload/game_events.gd`

信号：

- `experience_vial_collected(number)`
- `ability_upgrade_added(upgrade_id, current_upgrades)`
- `player_damaged`
- `experience_updated(current_experience, target_experience)`
- `level_up(new_level)`
- `health_changed(current, max)`
- `collectible_collected(collectible_type)`

主要用途：

- 经验瓶 -> 经验管理器。
- 经验升级 -> 升级管理器弹卡。
- 升级选择 -> 玩家/武器更新能力。
- 收集物拾取 -> 关卡结算素材与目标推进。
- 玩家受伤/生命变化 -> UI 更新。

注意：`health_changed(current:Transitions.transition_type, max:int)` 的类型标注看起来不合理，应是历史遗留/误标注，但不影响信号实际 emit 的两个数值参数。

## 20. 当前重要实现一致性与风险点

### 20.1 已修复：非机炮主武器专属升级入池

问题来源：

- 原逻辑中 `mg` 特判为当前主武器 `machine_gun`。
- `howitzer/tank_gun/missile` 走了通用 `exclusive_for` 前置等级逻辑。
- 这些主武器专属升级没有对应的 `current_upgrades[parent]` 等级，因此可能无法入池。

当前修复：

- `UpgradeManager` 使用统一映射：
  - `machine_gun -> mg`
  - `howitzer -> howitzer`
  - `tank_gun -> tank_gun`
  - `missile -> missile`
- `initialize_active_pools()` 根据当前装备主武器决定主武器专属升级入池。
- `_add_exclusive_upgrades_for_weapon()` 也使用同一映射。

### 20.2 TerrainZone 接入状态

- `terrain_zone.gd` 实现完整。
- 当前正式场景中已在 `LevelDesert.tscn` 加入最小测试区 `SoftSandTest`。
- `LevelContaminated` 和 `LevelBoss` 还未设计正式地形区。
- 建议先手动验证沙地体感，再按关卡设计添加正式区域。

### 20.3 历史/测试系统并存

项目中存在多代系统：

- `Level1`：旧/历史关卡。
- `LevelTest`：测试关卡。
- `ArenaTimeManager`：旧式定时胜利/难度提升系统。
- 正式关卡：`BaseLevel + ObjectiveManager`。

这不是立即 bug，但文档和维护时需要区分“正式链路”和“旧/测试链路”。

### 20.4 数据与实现可能不一致

示例：

- `GameData.json` 中 `improved_sedan` 备注写“不能搭载武器”，但 `GameManager.init_game()` 默认配置为 `improved_sedan + machine_gun`。
- `level_test` 的出击条件要求污染度 ≤ 5000，但新游戏默认污染度是 7000，因此测试任务默认可能不可出击。这可能是测试用途，不一定是 bug。
- `MissionData.objectives` 只显示 UI，真实目标逻辑在关卡子类中。如果二者文案/数量不一致，会造成 UI 与实际目标不一致。

### 20.5 单例/全局状态耦合较高

大量系统直接读取：

- `GameManager.current_upgrades`
- `GameManager.current_vehicle`
- `GameManager.materials`
- `GameManager.current_mission_id`

优点：实现快、链路直观。  
缺点：测试隔离困难，旧状态泄漏需要谨慎。

当前 `GameManager.start_mission()` 已主动重置局内关键状态，这是保持闭环稳定的关键。

## 21. 推荐维护原则

### 21.1 修改任务时

同时检查：

- `MissionData.MISSIONS`
- `MissionData.MISSION_SCENE_MAP`
- 对应关卡子类 `_setup_objectives()`
- 对应关卡子类 `_get_victory_bonus()`
- 对应关卡子类 `_get_objective_rewards()`
- MissionMap 显示是否与真实目标一致

### 21.2 添加新主武器时

至少检查：

- `Data/GameData.json` 的 `主武器类型`
- `player.gd.setup_equipped_abilities()` 的 match 分支
- 对应 ability controller/弹体场景
- `EquipmentCostData.WEAPON_COSTS`
- `AbilityUpgradeData.entries` 的专属升级
- `UpgradeManager.MAIN_WEAPON_EXCLUSIVE_PREFIXES`
- `UpgradeEffectManager` 数值效果
- `WeaponUpgradeHandler` 是否需要特殊运行时效果

### 21.3 添加新配件时

至少检查：

- `AbilityUpgradeData.entries`
- `EquipmentCostData.ACCESSORY_COSTS`
- `player.gd.ACCESSORY_CONTROLLER_MAP` 或被动逻辑
- `UpgradeEffectManager`
- `UpgradeManager` 的专属衍生入池逻辑
- `ListDisplay` 的描述/按钮状态
- 结算后解锁行为是否符合预期

### 21.4 添加新关卡时

建议继承 `BaseLevel`，并配置：

- 关卡 `.tscn`
- 关卡脚本 `_setup_objectives()`
- 关卡脚本 `_configure_level()`
- 专用 EnemyManager 或复用现有 EnemyManager
- `ObjectiveManager` 子节点
- `UpgradeManager` 子节点
- `ExperienceManager`
- `end_screen_scene`
- `MissionData.MISSION_SCENE_MAP`

### 21.5 添加新素材时

检查：

- 掉落配置 `_collectible_drops`
- `EquipmentCostData.MATERIAL_DISPLAY_NAMES`
- `end_screen.gd` 的 `MATERIAL_DISPLAY_NAMES`
- 任务奖励/章节奖励
- 存档材料字典无需额外结构迁移，`materials` 可直接接受新 key

## 22. 推荐后续验证清单

### 22.1 手动 playtest

- 新游戏进入军营。
- 打开任务地图。
- 选择 `recon_patrol`。
- 确认扣费、加载 `LevelDesert`。
- 升级触发后确认升级卡正常。
- 完成/失败后确认结算。
- 点击继续返回军营。

### 22.2 主武器升级池专项

分别装备：

- `howitzer`
- `tank_gun`
- `missile`

进入关卡后确认对应专属升级会出现在卡池：

- `howitzer_reload`
- `howitzer_radius`
- `tank_gun_depth`
- `tank_gun_penetration`
- `missile_salvo`
- `missile_reload`

### 22.3 TerrainZone 专项

在 `LevelDesert` 中驾驶通过 `SoftSandTest`：

- 确认速度下降。
- 确认抓地变化。
- 确认离开后恢复。
- 确认敌人进入后速度恢复逻辑正常。

### 22.4 UI/目标一致性

逐任务对照：

- `MissionData.objectives`
- 关卡 `_setup_objectives()`
- `ObjectiveHUD` 实际显示
- 结算的次要目标奖励

## 23. 总结

当前 RingSurvivor2 的实现结构已经形成比较清晰的正式闭环：

1. **入口层**：`MainMenu` 进入 `MilitaryCamp`。
2. **局外层**：军营承载 NPC、存档、配装、任务地图。
3. **任务层**：`MissionData` 定义任务、路由、污染、解锁和条件。
4. **出击层**：`GameManager` 检查任务、扣除出击费用、记录当前任务。
5. **战斗层**：正式关卡继承 `BaseLevel`，组合 `ObjectiveManager`、EnemyManager、Player、UpgradeManager。
6. **升级层**：经验升级触发 `UpgradeManager` 抽卡，选择后通过 `GameEvents` 更新玩家/武器能力。
7. **结算层**：`GameManager.apply_mission_result()` 推进时段/污染/任务进度/奖励，`EndScreen` 展示并返回军营。

从三视角复核看，主要架构认知是一致的；当前最需要维护者持续注意的是“正式系统与旧测试系统并存”、“显示数据与实际目标逻辑分离”、“全局状态耦合较高”这三类风险。
