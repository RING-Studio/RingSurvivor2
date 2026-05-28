# RingSurvivor2 项目再启动审计与框架剖析

日期：2026-05-10  
项目路径：`d:\tools\godot\Projects\RingSurvivor2`  
引擎配置：Godot `4.5` / GDScript / `gl_compatibility`  
当前主场景：`project.godot -> run/main_scene="uid://2tjcnb2um8aa" -> scenes/Levels/MainMenu.tscn`

## 0. 审计方法与覆盖范围

本次再启动以“当前工作区真实文件”为准，而不是只沿用旧文档结论。

- **配置入口**：读取了 `project.godot`、autoload、输入、物理层、国际化配置。
- **核心脚本**：重点阅读了 `GameManager`、`MissionData`、`SaveData`、`EquipmentCostData`、`BaseLevel`、三类正式关卡、任务地图、军营、配装、升级、玩家、武器强化、目标、敌人生成、组件、结算、对话与转场。
- **文件台账**：通过只读扫描统计全部非隐藏历史目录文件，并对 `.gd/.tscn/.tres/.json/.dialogue/.csv/.tsv/.md/.gdshader/.cfg/.godot` 等文本/资源文件做引用扫描。
- **资产覆盖**：图片、音频、导入文件、字体、第三方插件等二进制或导入产物按目录与引用关系审计，不逐像素阅读内容。
- **冗余判断原则**：只把“当前主链路不引用 + 存在断链/旧入口/旧架构痕迹”的文件列为高风险过时；仅“静态扫描未引用”的文件不直接判死刑，因为 Godot 存在 uid、编辑器引用、动态加载和插件入口。

## 1. 当前项目体量

当前非 `.git/.godot/.history/.trash/.specstory/.cursor` 文件扫描结果：

- **顶层目录**：`Assets`、`Data`、`DialogueData`、`Dialogues`、`DOCUMENTS`、`resources`、`scenes`、`Scripts`、`Shader`、`Transitions`、`Translation`、`UI`、`addons`、`ai_conversations` 等。
- **主要文件数量**：`.gd` 241 个、`.tscn` 194 个、`.tres` 25 个、`.md` 23 个、`.json` 16 个、`.gdshader` 10 个、`.csv` 9 个、`.dialogue` 3 个。
- **资产导入产物**：`.import` 1263 个、`.png` 1156 个、`.uid` 271 个、`.translation` 54 个、`.ogg` 32 个、`.jpg` 31 个。
- **重要事实**：`addons/dialogue_manager` 与 `addons/phantom_camera` 带有大量示例/插件文件，引用扫描中会出现插件自己的 `examples/`、`dev_scenes/`、`tests/` 缺失引用，不应等同于项目业务断链。

## 2. Godot 项目入口与 Autoload

`project.godot` 当前定义：

- **项目名**：`花园都市的沙心水源`
- **主场景**：`scenes/Levels/MainMenu.tscn`
- **视口**：`1920x1080`，窗口 override `1280x720`，stretch `canvas_items`
- **渲染**：`gl_compatibility`
- **输入**：`up/down/left/right`、`pause`、`LeftClick`、`interact`
- **物理层命名**：layer 1 `wall`、layer 2 `player`、layer 3 `hitbox`、layer 4 `enemy`、layer 5 `energy`

Autoload 是当前架构主轴：

- **`PhantomCameraManager`**：插件相机管理。
- **`DialogueManager`**：第三方 dialogue_manager 插件。
- **`Transitions`**：`Transitions/transitions.tscn`，统一场景遮罩、过渡动画与延迟切场景。
- **`GameManager`**：`Scripts/Managers/gameManager.gd`，全局游戏状态、任务、章节、装备、素材、结算中枢。
- **`MetaProgression`**：`scenes/autoload/meta_progression.gd`，旧元进度/货币保存系统，仍被结算和部分旧 UI 使用。
- **`GameEvents`**：`scenes/autoload/game_events.tscn`，经验、升级、受伤、生命值、收集物事件总线。
- **`JsonManager`**：读取 `Data/GameData.json`。
- **`GlobalSaveData`**：`Scripts/Save/SaveData.gd`，JSON 存档。
- **`GlobalFomulaManager`**：伤害公式、污染等级、比例尺常量。
- **`AbilityUpgradeData`**：升级条目数据库与图标映射。
- **`DamageTextHelper`**：浮动伤害文字颜色。
- **`DebugConsole`**：调试控制台，体量很大，是开发工具。
- **`DialogueRunner`**：统一 AVG 对话/全屏对话运行器。

## 3. 当前主循环框架

当前静态主流程成立，链路如下：

```text
MainMenu
  -> MilitaryCamp
  -> MissionMap
  -> GameManager.select_mission()
  -> MilitaryCamp._start_depart()
  -> GameManager.deduct_sortie_cost()
  -> MissionData.scene_path
  -> LevelDesert / LevelContaminated / LevelBoss
  -> BaseLevel._ready()
  -> GameManager.start_mission()
  -> ObjectiveManager
  -> GameManager.apply_mission_result()
  -> EndScreen.show_settlement()
  -> MilitaryCamp
```

### 3.1 主菜单

- **场景**：`scenes/Levels/MainMenu.tscn`
- **脚本**：`Scripts/MainMenu.gd`
- **职责**：新游戏/读档/退出入口；使用 `Transitions` 切到军营或读档界面。

### 3.2 军营

- **场景**：`scenes/Levels/MilitaryCamp/MilitaryCamp.tscn`
- **脚本**：`scenes/Levels/MilitaryCamp/MilitaryCamp.gd`
- **职责**：
  - 显示 `ProgressionHUD`
  - 建筑交互
  - 打开任务地图
  - 进入配装场景
  - 进入存档场景
  - 触发机械师/军需官对话
- **重要细节**：`depart()` 在无 autosave 时调用 `GameManager.init_game()`，然后弹出 `MissionMap`；`_start_depart()` 会先 `ensure_main_weapon()`，再扣出击费用并切换到任务场景。

### 3.3 任务地图

- **场景**：`scenes/ui/mission_map.tscn`
- **脚本**：`scenes/ui/mission_map.gd`
- **职责**：从 `MissionData.DESTINATIONS` 和 `MissionData.MISSIONS` 动态生成目的地与任务列表；显示难度、目标、奖励、污染变化、时段限制、出击条件与费用；确认后发出 `mission_confirmed(mission_id)`。

### 3.4 配装

- **场景**：`scenes/Levels/CarEditor.tscn`
- **脚本**：`Scripts/CarEditor.gd`
- **职责**：切换车辆槽位、选择主武器/装甲/配件、解锁/装备/卸下配件、预升级配件、显示出击费用。
- **数据来源**：
  - 车辆/主武器/装甲：`Data/GameData.json`
  - 配件：`AbilityUpgradeData.entries` 中 `upgrade_type == "accessory"`
  - 费用：`EquipmentCostData.calc_total_sortie_cost()`

### 3.5 战斗关卡

当前正式任务路由：

- **`recon_patrol` / `salvage_run`** -> `scenes/Levels/LevelDesert/LevelDesert.tscn`
- **`containment` / `extermination` / `outpost_defense` / `high_risk_sweep`** -> `scenes/Levels/LevelContaminated/LevelContaminated.tscn`
- **`titan_hunt` / `hive_assault`** -> `scenes/Levels/LevelBoss/LevelBoss.tscn`
- **`level_test`**：在任务表中存在，但未进入 `MISSION_SCENE_MAP`，因此如被选择会走 `DEFAULT_SCENE_PATH` -> `LevelTest.tscn`。

## 4. 核心状态与数据模型

### 4.1 `GameManager`

`GameManager` 是当前项目最关键的全局状态中枢。

持久化/局外数据：

- `day`、`time_phase`、`pollution`
- `mission_progress`
- `chapter_progress`
- `npc_dialogues`
- `objectives`
- `vehicles_config`
- `unlocked_vehicles`
- `unlocked_parts`
- `materials`

运行时/局内数据：

- `current_mission_id`
- `current_vehicle`
- `current_skill`
- `current_upgrades`
- `roll_points`
- `session_materials`
- `session_player_died`
- `session_acquired_upgrades`
- `mission_resolved`

关键职责：

- **新游戏初始化**：`init_game()` 设置第 1 天、第 1 时段、污染 `7000`、初始 `pollution_energy=100000`、默认车辆 `improved_sedan + machine_gun`。
- **装备配置**：`equip_part()`、`unload_part()`、`get_vehicle_config()`、配件等级读写。
- **属性查询**：从 `JsonManager` 读车型/主武器/装甲基础属性，暴击和升级效果另由玩家与武器处理。
- **任务选择**：`select_mission()` 检查解锁、时段、剩余时段。
- **出击费用**：`deduct_sortie_cost()` 从 `materials` 扣除。
- **任务结算**：`apply_mission_result()` 防重复结算、推进时段、计算污染、记录通关、构建结算。
- **章节推进**：`CHAPTER_DEFINITIONS` 定义三章及奖励、NPC 对话推进。
- **局内奖励带出**：升级返还污染能量、素材按死亡/失败损失比例保留、胜利奖励和次要目标奖励发放。

### 4.2 `MissionData`

`MissionData` 是纯数据表，负责：

- 6 个目的地。
- 9 个任务，其中 8 个正式任务 + 1 个测试任务。
- 任务解锁条件、时段限制、污染变化、奖励预览、目标显示。
- `MISSION_SCENE_MAP` 负责正式任务到场景的路由。

重要边界：`MissionData.objectives` 只用于 UI 显示；关卡内真实逻辑由各关卡的 `ObjectiveManager` 配置。

### 4.3 `SaveData`

`GlobalSaveData` 保存：

- `game_state`
- `selection`
- `vehicles_config`
- `unlocked_vehicles`
- `unlocked_parts`
- `materials`
- `save_time`

读档时有旧存档兼容逻辑：

- 过滤历史非字符串配件 id。
- 规范化 `配件等级`。
- 兼容旧 `money` 字段到 `materials.pollution_energy`。

## 5. 战斗系统框架

### 5.1 `BaseLevel`

所有正式关卡继承 `BaseLevel`。

职责：

- 进入关卡调用 `GameManager.start_mission()`。
- 初始化升级池。
- 调用子类 `_setup_objectives()` 和 `_configure_level()`。
- 连接 `ObjectiveManager` 胜利/失败/目标状态信号。
- 监听 `GameEvents.collectible_collected`。
- 处理玩家死亡、胜利、失败、保存、结算界面。
- 提供收集物掉落、据点生成、区域检测、Boss 生成、暂停菜单等通用方法。

正式关卡通过覆写虚方法实现差异：

- `_setup_objectives()`
- `_configure_level()`
- `_on_enemy_killed_objectives()`
- `_on_collectible_collected_objectives()`
- `_on_area_reached()`
- `_get_boss_id_for_objective()`
- `_get_victory_bonus()`
- `_get_objective_rewards()`

### 5.2 `ObjectiveManager`

目标状态机字段：

- `id`
- `display_name`
- `primary`
- `state`: `hidden / active / completed / failed`
- `progress / target`
- `timer / time_limit`
- `survive`
- `after`

机制：

- 生存类目标到时完成。
- 非生存主目标超时失败。
- `after` 目标会先 hidden，前置完成后激活。
- 所有主目标完成发出 `all_primary_completed`。
- 任一主目标失败发出 `primary_failed`。

### 5.3 正式关卡

#### `LevelDesert`

- **任务**：`recon_patrol`、`salvage_run`
- **结构**：大沙漠单区域。
- **目标**：生存/收集能量核心/击杀奖励。
- **掉落**：`energy_core`、`scarab_chitin`、`scrap_metal` 等。
- **地形**：当前场景中存在 `SoftSandTest` 地形测试区，应视作测试集成而非最终关卡设计完成。

#### `LevelContaminated`

- **任务**：`containment`、`extermination`、`outpost_defense`、`high_risk_sweep`
- **结构**：外围区 + 核心区，含毒雾伤害区域。
- **目标**：生存、限时击杀、据点保卫、高危清剿。
- **特殊机制**：`HazardZones` 每 2 秒造成环境伤害；据点保卫会生成 `DefendOutpost`。

#### `LevelBoss`

- **任务**：`titan_hunt`、`hive_assault`
- **结构**：外围区 + Boss 竞技场。
- **目标**：到达中心区域后解锁 Boss 击杀目标。
- **Boss**：`boss_titan` / `boss_hive`。
- **生成机制**：进入 BossArena 后调用 `BossEnemyManager.spawn_boss()`。

### 5.4 敌人生成

当前正式关卡分别有专用 EnemyManager：

- `desert_enemy_manager.gd`
- `contaminated_enemy_manager.gd`
- `boss_enemy_manager.gd`

共同点：

- 使用 `WeightedTable` 选择敌人场景。
- 根据 `MissionData.difficulty` 调整血量、生成上限、精英概率。
- 根据 `GameManager.pollution` 和区域计算敌人倍率。
- 随机敌人死亡时减少计数并通知父关卡 `notify_enemy_killed()`。

敌人主题：

- `sand_scarab`
- `spore_caster`
- `charger_enemy` / `DuneBeetle`
- `bomber_enemy` / `BloatTick`
- `tank_enemy` / `RustHulk`
- `spitter_enemy` / `AcidSpitter`
- `boss_titan`
- `boss_hive`

## 6. 玩家、武器与升级系统

### 6.1 玩家车辆

`scenes/game_object/player/player.gd` 是战斗玩家主体。

职责：

- 车辆驾驶与碰撞伤害。
- 生命条和 `GameEvents.health_changed`。
- 初始化主武器与配件控制器。
- 动态响应升级事件。
- 处理大量被动升级：生命、暴击、移速、冷却、免死、护盾、维修、地形影响等。
- 与 `VelocityComponent` 配合实现车辆物理。

车型物理参数来自 `VEHICLE_PHYSICS_PRESETS`：

- `improved_sedan`
- `wheeled_vehicle`
- `armored_car`
- `tank`

### 6.2 武器与配件控制器

主武器：

- `machine_gun_ability_controller`
- `howitzer_ability_controller`
- `tank_gun_ability_controller`
- `missile_weapon_ability_controller`

配件控制器映射由 `player.gd -> ACCESSORY_CONTROLLER_MAP` 维护，当前覆盖约 30 种配件，例如：

- `mine`
- `smoke_grenade`
- `radio_support`
- `laser_suppress`
- `external_missile`
- `auto_turret`
- `repair_beacon`
- `shield_emitter`
- `emp_pulse`
- `grav_trap`
- `thunder_coil`
- `cryo_canister`
- `incendiary_canister`
- `acid_sprayer`
- `orbital_ping`
- `med_spray`
- `cluster_mine`
- `chaff_launcher`
- `flare_dispenser`
- `nano_armor`
- `fuel_injector_module`
- `adrenaline_stim`
- `sonar_scanner`
- `ballistic_computer_pod`
- `jammer_field`
- `overwatch_uav`
- `grapeshot_pod`
- `scrap_collector`
- `kinetic_barrier`

### 6.3 `WeaponUpgradeHandler`

`WeaponUpgradeHandler` 在玩家 `_ready()` 中动态创建，是武器强化运行时中枢。

它提供：

- 射速修正。
- 射击方向修正。
- 伤害修正。
- 暴击率/暴击伤害修正。
- 穿透/散布/弹速/寿命等修正。
- 命中、暴击、击杀、未命中事件处理。
- 连射、爆射、过载、扫射、风车、流血、击杀链、压制网等状态机制。

### 6.4 `UpgradeManager`

`UpgradeManager` 是 Roguelike 升级池管理器。

当前机制：

- 从 `AbilityUpgradeData.entries` 初始化数据库。
- 每局 `start_session()` 清空 session，写入带入配件等级，再初始化四个品质池。
- 品质池：white、blue、purple、red。
- 经验升级后抽 3 张卡。
- 选择升级后写入 `GameManager.current_upgrades`。
- `GameEvents.ability_upgrade_added` 通知玩家、武器、结算记录。
- 配件升级会动态实例化 controller。
- 主武器专属强化已按 `machine_gun -> mg`、`howitzer -> howitzer`、`tank_gun -> tank_gun`、`missile -> missile` 匹配。

## 7. 局外成长与经济

### 7.1 出击费用

`EquipmentCostData` 定义：

- 主武器费用：`machine_gun` 免费，`howitzer/tank_gun/missile` 需要污染能量与材料。
- 装甲费用：当前为空。
- 配件费用：按品质大致分为 T1/T2/T3/T4。
- 配件预升级：等级 2/3 会在基础费用上按额外等级增加 50% 基础费用。

### 7.2 材料系统

统一存储在 `GameManager.materials`：

- `pollution_energy`
- `scarab_chitin`
- `scrap_metal`
- `bio_sample`
- `spore_sample`
- `acid_gland`
- `energy_core`

### 7.3 结算规则

`GameManager._build_settlement()` 当前规则：

- 局内升级按品质/等级返还污染能量。
- 胜利全带出。
- 失败但存活损失 10%-30%。
- 失败且死亡损失 60%-90%。
- 胜利奖励与次要目标奖励不受损失比例影响。
- 局内选过的 `accessory` 在结算后自动解锁到局外配件池。

## 8. UI、对话与转场

### 8.1 主要 UI

- `mission_map`：任务选择覆盖层。
- `progression_hud`：军营进度 HUD。
- `objective_hud` / `mission_objective_tracker`：战斗目标显示。
- `user_interface`：战斗生命/经验/等级 UI。
- `upgrade_screen`：升级卡选择。
- `end_screen`：胜败结算。
- `pause_menu`、`options_menu`：暂停与选项。
- `SaveUI`、`LoadUI`、`ConfirmPanel`：存读档与确认弹窗。

### 8.2 对话系统

- `DialogueData/Dialogue1.dialogue`
- `DialogueData/Dialogue2.dialogue`
- `DialogueData/Dialogue3.dialogue`
- `Dialogues/DialogueBalloon.tscn`
- `scenes/autoload/dialogue_runner.gd`

军营中机械师和军需官通过 `DialogueRunner.start()` 播放，全屏遮罩、背景、立绘、暂停、NPC 对话进度推进都由 `DialogueRunner` 统一处理。

### 8.3 转场系统

`Transitions/transitions.tscn + transitions.gd` 当前提供：

- `Diamond`、`Swipe`、`Square`、`Circle`、`Line` 等动画。
- `set_next_scene()` 延迟切场景。
- 动画期间阻挡鼠标输入。

## 9. 数据、资源与文档结构

### 9.1 数据文件

- `Data/GameData.json`：车辆、主武器、装甲基础属性。
- `Scripts/MissionData.gd`：任务数据实际权威表。
- `Scripts/AbilityUpgradeData.gd`：升级条目实际权威表。
- `Scripts/UpgradeEffectManager.gd`：升级数值实际权威表。
- `Scripts/EquipmentCostData.gd`：出击费用实际权威表。

### 9.2 文档与 CSV

`DOCUMENTS` 中存在大量策划/数据整理/路线图/交接文档。当前需要注意：

- 旧文档和 CSV 不一定是运行时权威数据。
- 当前运行时更依赖 GDScript 常量表，而不是 `DOCUMENTS/CSV_*.csv`。
- `ROADMAP.md` 中曾标记 `Contamination/` 与 `SalvageRun/` 已清理，但当前工作区仍存在 `scenes/Levels/Contamination/ContaminationLevel.tscn`，并且它引用不存在脚本；这是文档与实际文件不一致的强证据。

## 10. 过时、冗余、断链文件审计

以下按风险等级列出。

### 10.1 高风险：明确断链或引用不存在目标

这些不是“可疑”，而是当前静态证据明确显示有问题。

#### `scenes/Levels/Contamination/ContaminationLevel.tscn`

- **证据**：第 3 行引用 `res://scenes/Levels/SalvageRun/SalvageRunLevel.gd`。
- **问题**：`scenes/Levels/SalvageRun/SalvageRunLevel.gd` 当前不存在。
- **现状**：该场景也不在 `MissionData.MISSION_SCENE_MAP` 中。
- **判断**：旧原型/遗留场景，当前应列为“待删除或隔离归档”。
- **建议**：如无保留价值，删除 `scenes/Levels/Contamination/`；如需要留作参考，移到 `DOCUMENTS/archive` 或 `scenes/_archive` 并从 Godot 导入范围中剥离。

#### `scenes/ui/meta_menu.gd`

- **证据**：`on_back_pressed()` 调用 `ScreenTransition.transition_to_scene("res://scenes/ui/main_menu.tscn")`。
- **问题 1**：`scenes/ui/main_menu.tscn` 当前不存在。
- **问题 2**：项目当前转场 autoload 名为 `Transitions`，未见 `ScreenTransition` autoload。
- **现状**：`meta_menu.tscn` 是旧元进度 UI；当前主链路没有进入该界面的明确入口。
- **判断**：旧教程/旧元进度残留，若要启用需要修复转场与目标场景；否则应归档。

### 10.2 中高风险：旧入口/旧战斗框架并存

#### `scenes/main/MainScene.tscn` + `scenes/main/main.gd`

- **证据**：不是当前主场景，且 `main.gd` 是更早的生存者式战斗入口，只处理玩家死亡和暂停。
- **问题**：不经过 `MissionData`、`BaseLevel`、`ObjectiveManager`、任务结算与军营流程。
- **判断**：旧教程/原型入口。
- **建议**：如果不再用于测试，归档；如保留，文件名和文档中标注为 `legacy_main_survivor_prototype`。

#### `scenes/Levels/Level1/Level1.tscn` + `Level1.gd` + `level1_enemy_manager.gd`

- **证据**：不在 `MISSION_SCENE_MAP` 中；脚本没有继承 `BaseLevel`，存在旧结算和旧区域逻辑。
- **问题**：与正式关卡基类重复，且没有当前目标系统/结算显示的完整一致性。
- **判断**：历史关卡原型。
- **建议**：归档或明确作为旧兼容测试场景，避免新开发继续接入它。

#### `scenes/manager/enemy_manager.tscn` + `enemy_manager.gd`

- **证据**：正式大关卡都使用专用 EnemyManager；该通用管理器主要被 `MainScene.tscn` 使用。
- **问题**：生成的是 `basic_enemy` / `wizard_enemy` 旧敌人，不参与正式任务生态。
- **判断**：旧教程/原型敌人管理器。

#### `scenes/game_object/basic_enemy/`、`bat_enemy/`、`wizard_enemy/`

- **证据**：正式任务敌人管理器不生成这些旧敌人。
- **问题**：与新敌人体系并存，可能误导维护者。
- **判断**：旧原型敌人，除非 `MainScene` 仍作为测试入口，否则可归档。

### 10.3 中风险：测试/实验场景，应标注用途

#### `scenes/Levels/LevelTest/LevelTest.tscn`

- **证据**：`MissionData.DEFAULT_SCENE_PATH` 指向它，`level_test` 测试任务也存在。
- **现状**：仍有用途：测试任务、默认兜底、快速验证。
- **判断**：不是冗余，但应明确为“测试兜底关卡”。
- **建议**：不要删除；建议在文件夹名或 README 中标注它不是正式关卡。

#### `scenes/Levels/Avg.tscn` + `Scripts/AVGUI.gd`

- **证据**：不在主链路；可能是早期 AVG UI。
- **判断**：疑似早期对话/AVG 原型。
- **建议**：若当前 `DialogueRunner` 已完全替代，应归档。

#### `Scripts/MilitaryCamp.gd`

- **证据**：当前军营正式脚本在 `scenes/Levels/MilitaryCamp/MilitaryCamp.gd`；`Scripts/MilitaryCamp.gd` 是旧 Control 版本，函数名还有 `millitary_camp()` 拼写遗留。
- **判断**：旧军营菜单脚本，可归档。

#### `Scripts/LevelSlection.gd`

- **证据**：文件名拼写为 `LevelSlection`，逻辑是旧车辆切换/关卡切换；当前配装由 `CarEditor` 和 `MissionMap` 主导。
- **判断**：疑似旧关卡选择脚本。

### 10.4 低风险：旧元进度系统并存

#### `Scripts/Managers/meta_progression.gd` 与 `scenes/autoload/meta_progression.gd`

- **证据**：autoload 使用的是 `scenes/autoload/meta_progression.gd`；`Scripts/Managers/meta_progression.gd` 也存在。
- **问题**：命名和职责容易混淆。
- **判断**：需要确认是否仍有引用；如果无引用，旧版可归档。

#### `resources/meta_upgrades/`、`scenes/ui/meta_menu.*`、`meta_upgrade_card.*`

- **现状**：仍是完整旧元升级 UI/资源链，但与当前 `GameManager.materials`、任务/配装/结算主链路关系弱。
- **建议**：决定是否重启“局外永久升级”系统；若不做，整体归档；若要做，需修复 `ScreenTransition` 和目标主菜单路径。

### 10.5 文档与导入产物类问题

- **`DOCUMENTS/CSV_*.csv.import` 生成大量乱码路径引用**：这是 Godot 导入器对中文列名/translation 的导入痕迹，静态扫描会显示许多看似缺失的乱码 `.translation` 路径。应优先确认是否真正需要把 `DOCUMENTS` 下 CSV 作为 Godot 导入资源；如果只是策划文档，建议从导入流程中排除。
- **`project.godot` 国际化 pot 文件包含 `.history` 路径**：`locale/translations_pot_files` 中引用 `.history/DialogueData/...`，当前 `.history` 被忽略但 project 配置仍有历史路径。建议清理，避免编辑器扫描噪音。
- **美术文件乱码引用**：例如 `Assets/鏁屼汉1small.png` 等，可能是历史中文文件名编码迁移造成。由于正式敌人场景仍可能依赖这些 uid/路径，建议先在 Godot 中确认资源加载，再做重命名迁移。

## 11. 当前一致性风险

### 11.1 文档与实际不一致

- `ROADMAP.md` 说 `Contamination/` 与 `SalvageRun/` 已清理，但当前仍存在 `ContaminationLevel.tscn`，且它引用不存在的 `SalvageRunLevel.gd`。
- `Data/GameData.json` 中 `improved_sedan` 备注为“不能搭载武器”，但新游戏默认配置是 `improved_sedan + machine_gun`。这是设计备注和实现不一致，未必是 bug，但需要策划裁决。
- `MissionData` 中部分目标 id 与显示文本存在历史命名差异，例如 `kill_30` 显示“击杀 60 只敌人”。当前逻辑按 id 运作，不影响运行，但可读性较差。

### 11.2 多套历史系统并存

当前存在三代战斗入口痕迹：

- **正式任务制**：`BaseLevel + MissionData + ObjectiveManager + 专用 EnemyManager`
- **测试兜底**：`LevelTest`
- **旧教程/原型**：`MainScene`、`Level1`、`generic enemy_manager`、`basic_enemy/wizard_enemy`

建议后续维护时只把正式任务制作为权威框架。

### 11.3 数据权威来源分散

当前权威数据分散在：

- `GameData.json`
- `MissionData.gd`
- `AbilityUpgradeData.gd`
- `UpgradeEffectManager.gd`
- `EquipmentCostData.gd`
- 多个关卡脚本中的奖励与目标逻辑

这可运行，但再启动后新增内容时容易漏改。建议建立“新增任务/配件/主武器/敌人 checklist”。

### 11.4 `ArenaTimeManager` 定位尴尬

正式胜负由 `ObjectiveManager` 控制，但敌人生成和玩家旧回血逻辑仍依赖 `ArenaTimeManager.arena_difficulty_increased`。它不是废弃文件，但职责已从“胜负计时器”退化为“难度节拍器”。建议重命名或文档化。

## 12. 推荐清理计划

### 第一阶段：只做安全归档，不改逻辑

- **归档断链场景**：`scenes/Levels/Contamination/ContaminationLevel.tscn`
- **归档旧入口**：`scenes/main/MainScene.tscn`、`scenes/main/main.gd`
- **归档旧 Level1**：`scenes/Levels/Level1/`
- **归档旧通用敌人**：`scenes/manager/enemy_manager.*`、`basic_enemy`、`bat_enemy`、`wizard_enemy`
- **归档旧军营脚本**：`Scripts/MilitaryCamp.gd`
- **归档旧关卡选择脚本**：`Scripts/LevelSlection.gd`

执行前建议先新建 `scenes/_archive/` 或 `DOCUMENTS/archive_file_manifest.md`，不要直接删除。

### 第二阶段：修复配置噪音

- 清理 `project.godot` 中 `.history/DialogueData/...` 的 pot 引用。
- 决定 `DOCUMENTS/CSV_*.csv` 是否需要作为 Godot 导入资源；若只是文档，排除导入或移出 Godot 资源树。
- 修复或归档 `meta_menu.gd` 的 `ScreenTransition` 与不存在 `main_menu.tscn` 引用。

### 第三阶段：统一数据权威

- 建立 `DOCUMENTS/CONTENT_AUTHORING_CHECKLIST.md`。
- 明确每类内容的权威来源：任务、奖励、目标、配件、升级效果、装备费用、敌人属性。
- 对 `GameData.json` 备注与实现不一致处做策划裁决。

### 第四阶段：玩法验证

- 手动进 Godot 编辑器验证：主菜单 -> 军营 -> 任务地图 -> 正式任务 -> 结算 -> 回营。
- 验证 `howitzer/tank_gun/missile` 主武器专属升级卡出现。
- 验证 `LevelDesert` 中 `TerrainZone` 体感；决定是否扩展到污染带/Boss 关卡。
- 验证配件在局内获得后结算解锁、局外带入、出击费用计算。

## 13. 当前项目维护心智模型

如果后续继续开发，建议牢记以下模型：

```text
局外状态权威：GameManager
装备基础数据：Data/GameData.json
任务显示与路由：MissionData.gd
关卡胜负逻辑：BaseLevel + ObjectiveManager + 子类关卡脚本
敌人生成：各正式关卡专用 EnemyManager
局内升级池：UpgradeManager + AbilityUpgradeData
升级数值：UpgradeEffectManager
武器升级运行时：WeaponUpgradeHandler
玩家承载升级效果与能力实例化：player.gd
存档：SaveData.gd
全局事件：GameEvents
对话：DialogueRunner + DialogueData
场景切换：Transitions
```

## 14. 结论

当前项目已经形成了比较清晰的正式框架：

- `MainMenu -> MilitaryCamp -> MissionMap -> 正式战斗关卡 -> EndScreen -> MilitaryCamp`
- `GameManager` 作为局外/局内状态中枢。
- `MissionData` 作为任务路由与显示表。
- `BaseLevel + ObjectiveManager` 作为正式关卡胜负框架。
- `UpgradeManager + AbilityUpgradeData + WeaponUpgradeHandler + player.gd` 作为 Roguelike 升级与武器/配件系统。

当前最大的再启动风险不是主链路不存在，而是**历史原型、旧入口、旧元进度、断链场景与正式框架混在同一资源树中**。建议下一步先做“归档而非删除”的清理分支，把断链和旧入口隔离，再继续迭代正式任务制内容。

## 15. 验证记录

- **文档写入验证**：`DOCUMENTS/PROJECT_RESTART_AUDIT_2026-05-10.md` 已创建并读取确认；初次写入 657 行，补充验证记录后共 663 行。
- **Godot 项目加载验证**：使用 `Godot_v4.5.1-stable_mono_win64_console.exe --headless --quit --path` 加载项目，返回 exit code `0`。
- **未执行的验证**：未做完整人工游玩测试；任务地图、正式关卡、结算、主武器专属升级、地形手感仍建议在编辑器中手动验证。
