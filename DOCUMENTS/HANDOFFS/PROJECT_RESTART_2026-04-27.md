# 项目再启动交接文档

更新日期：2026-04-27（长暂停后全面复查同步，含阶段17车辆驾驶系统与 `exclusive_for_level`）

## 下个 Chat 开始时的推荐读法

请让 AI 先读本文档，再按需阅读下列文件：

1. `DOCUMENTS/HANDOFFS/PROJECT_RESTART_2026-04-27.md`：当前项目总览、已知风险、下一步建议。
2. `DOCUMENTS/HANDOFFS/HANDOFF.md`：旧交接文档，保留阶段16前后的细节。
3. `DOCUMENTS/游戏设计概览.md`：主菜单→军营→任务地图→配装→关卡→结算的完整流程。
4. `DOCUMENTS/ROADMAP.md`：阶段进度、长期 Mark、待测试清单。
5. `DOCUMENTS/驾驶系统设计.md`：车辆驾驶系统、地形系统、车型参数、后续扩展。
6. `DOCUMENTS/注意事项.md`：编码规范与项目硬规则。
7. `DOCUMENTS/关卡.md`：关卡、敌人、目标系统的详细设计资料。

## 项目概述

- **项目名**：《花园都市的沙心水源》
- **引擎**：Godot 4.5.x / GDScript
- **类型**：车辆驾驶幸存者 + Roguelike 升级 + RPG 搜打撤 + 基地/AVG
- **当前主循环**：主菜单 → 军营 → 任务地图 → 配装 → 关卡 → 结算 → 返回军营
- **核心资源**：统一使用 `pollution_energy`（污染能量）和素材库 `GameManager.materials`，不再使用独立金币字段。

## 当前项目结构速览

### 全局 Autoload

来自 `project.godot`：

| Autoload | 路径 | 作用 |
|---|---|---|
| `GameManager` | `Scripts/Managers/gameManager.gd` | 局外状态、车辆配置、任务进度、章节、结算、资源 |
| `JsonManager` | `Scripts/Managers/JsonManager.gd` | 读取 `Data/GameData.json`，提供车辆/武器/装甲数据 |
| `GlobalSaveData` | `Scripts/Save/SaveData.gd` | 保存/读取局外状态 |
| `AbilityUpgradeData` | `Scripts/AbilityUpgradeData.gd` | 升级/配件/后置强化数据总表 |
| `GlobalFomulaManager` | `Scripts/Managers/FomulaManager.gd` | 伤害、污染等级等公式 |
| `GameEvents` | `scenes/autoload/game_events.tscn` | 全局信号 |
| `DebugConsole` | `scenes/autoload/debug_console.gd` | 调试控制台 |
| `DialogueRunner` | `scenes/autoload/dialogue_runner.gd` | 军营 NPC 对话入口 |
| `Transitions` | `Transitions/transitions.tscn` | 场景切换动画 |

### 重要文件路径

| 系统 | 路径 |
|---|---|
| 全局管理器 | `Scripts/Managers/gameManager.gd` |
| 任务数据 | `Scripts/MissionData.gd` |
| 配装编辑器 | `Scripts/CarEditor.gd` |
| 配装详情面板 | `Scripts/UI/ListDisplay.gd` |
| 出击费用 | `Scripts/EquipmentCostData.gd` |
| 存档 | `Scripts/Save/SaveData.gd` |
| 升级管理器 | `scenes/manager/upgrade_manager.gd` |
| 升级数据 | `Scripts/AbilityUpgradeData.gd` |
| 升级效果 | `Scripts/UpgradeEffectManager.gd` |
| 武器升级中央处理 | `Scripts/WeaponUpgradeHandler.gd` |
| 玩家 | `scenes/game_object/player/player.gd` |
| 速度/车辆物理组件 | `scenes/component/velocity_component.gd` |
| 地形区域脚本 | `scenes/component/terrain_zone.gd` |
| 关卡基类 | `scenes/Levels/base_level.gd` |
| 任务地图 | `scenes/ui/mission_map.gd` |
| 目标管理器 | `scenes/manager/objective_manager.gd` |
| 目标 HUD | `scenes/ui/objective_hud.gd` |
| 军营 | `scenes/Levels/MilitaryCamp/MilitaryCamp.gd` |
| 章节 HUD | `scenes/ui/progression_hud.gd` |

## 当前已实现核心系统

### 局外与任务循环

- **新游戏初始化**：`GameManager.init_game()` 设定第 1 天、早晨、污染度 7000、初始污染能量 100000、车辆 0 解锁、默认改进公务车 + 机炮。
- **车辆配置**：`GameManager.vehicles_config` 以字符串车辆槽位为 key，配置 `车辆类型`、`主武器类型`、`装甲类型`、`配件`、`配件等级`。
- **任务选择**：`MissionMap` 读取 `MissionData.DESTINATIONS` / `MISSIONS`，显示目的地、任务、奖励、出击条件和出击费用。
- **出击费用**：`EquipmentCostData.calc_total_sortie_cost()` 统一计算主武器、装甲、配件和配件预升级费用；`GameManager.deduct_sortie_cost()` 在出击确认时扣除。
- **关卡开始**：`BaseLevel._ready()` 调用 `GameManager.start_mission()`，清空上一局升级、重置会话素材、连接升级追踪信号。
- **结算**：`GameManager.apply_mission_result()` 推进时间段、计算污染变化、记录通关、发放奖励、构建结算明细。
- **存档**：`SaveData.gd` 保存 `game_state`、车辆配置、解锁内容、`materials` 等。

### 关卡与目标系统

- **任务数据**：`MissionData.gd` 当前定义 9 个任务（含 `level_test`）和 6 个目的地。
- **正式关卡路由**：
  - `recon_patrol`、`salvage_run` → `LevelDesert`
  - `containment`、`extermination`、`outpost_defense`、`high_risk_sweep` → `LevelContaminated`
  - `titan_hunt`、`hive_assault` → `LevelBoss`
  - 未匹配任务 → `LevelTest`
- **目标逻辑**：每个关卡脚本覆写 `_setup_objectives()`，`MissionData.objectives` 只负责 UI 展示。
- **奖励逻辑**：每个关卡脚本覆写 `_get_victory_bonus()` 与 `_get_objective_rewards()`，不在 `MissionData` 硬编码实际发放。
- **章节系统**：`GameManager.CHAPTER_DEFINITIONS` 定义 3 章，通关任务后自动检测章节完成、发放章节奖励、推进 NPC 对话索引。

### 敌人与战斗

- **敌人主题**：沙漠末世污染生物/机械残骸。
- **小怪**：`SandScarab`、`SporeCaster`、`DuneBeetle`、`BloatTick`、`RustHulk`、`AcidSpitter`。
- **Boss**：`BossTitan`、`BossHive`。
- **等级判定**：统一使用 `EnemyRank` 枚举，不使用 `is_elite` / `is_boss` 布尔值与 scale 判定。
- **伤害系统**：装甲厚度、覆甲率、硬攻穿深、软攻、暴击、击穿减伤等由 `FomulaManager` / 玩家与武器脚本协同处理。
- **武器升级中央处理**：`WeaponUpgradeHandler.gd` 负责射速、伤害、暴击、穿透、命中/未命中回调、复杂运行时升级。

### 配装系统

- **车辆编辑器**：`CarEditor.gd` 管理车辆槽位切换、主武器/装甲/配件选择、解锁、装备、卸下、预升级。
- **配件解锁**：局内获得过的配件在结算时自动解锁到 `GameManager.unlocked_parts["配件"]`。
- **配件预升级**：已装备配件可在局外设为 Lv1~Lv3，等级存入车辆配置的 `配件等级`，出击费用随等级增加。
- **带入配件**：关卡开始时 `UpgradeManager.equip_brought_in_accessories()` 将当前车辆配件写入 `GameManager.current_upgrades`。

### 升级系统

- **数据来源**：`AbilityUpgradeData.entries`。
- **升级池**：`UpgradeManager.active_pools` 按白/蓝/紫/红品质维护 `WeightedTable`。
- **升级类型**：
  - `enhancement`：局内强化，每局清空。
  - `accessory`：局内可获得/升级的配件，结算后可解锁到局外。
- **专属/后置**：通过 `exclusive_for` 控制前置，通过 `prefix` 控制互斥词条。
- **新增等级门槛**：`exclusive_for_level` 已加入，用于要求前置升级达到指定等级才让后置强化入池。

## 阶段17新增系统复查结论

### 车辆驾驶系统

涉及文件：

- `scenes/component/velocity_component.gd`
- `scenes/game_object/player/player.gd`
- `DOCUMENTS/驾驶系统设计.md`
- `DOCUMENTS/ROADMAP.md`

当前实现：

- `VelocityComponent` 保留旧敌人接口：`accelerate_to_player()`、`accelerate_in_direction()`、`decelerate()`、`move()`。
- 玩家启用 `use_vehicle_physics = true`，使用 `vehicle_update()` + `vehicle_move()`。
- 速度模型改为 `current_speed` 标量：W 渐进前进加速；S 前进中刹车，低速/停车后倒车；无输入自然减速。
- 惯性转向：实际移动方向 `_move_direction_angle` 按 `grip_factor` 追随车头。
- 漂移判定：`drift_angle > 15°` 且速度大于最大速度 40%。
- 碰撞后速度同步：`vehicle_move()` 使用投影保留方向符号，避免碰墙后速度异常。
- 倒车转向：`player.gd` 中 `current_speed < -2.0` 时反转左右输入。
- 漂移碰撞：漂移状态供 `player.gd` 碰撞伤害逻辑读取，漂移碰撞伤害 ×1.5。
- 车型差异：`VEHICLE_PHYSICS_PRESETS` 定义 4 种车辆的加速/刹车/自然减速/倒车比例/抓地力/基础转向速度。

### 地形系统 TerrainZone

涉及文件：

- `scenes/component/terrain_zone.gd`
- `player.gd` 的 `set_terrain()` / `reset_terrain()`
- `velocity_component.gd` 的 `terrain_speed_multiplier` / `terrain_grip_multiplier`

当前实现：

- `TerrainZone` 是 `Area2D` 脚本，导出 `terrain_name`、`speed_multiplier`、`grip_multiplier`、`affects_enemies`、`enemy_speed_multiplier`。
- 玩家进入地形后调用 `set_terrain()`，离开后根据静态栈回退外层地形或 `reset_terrain()`。
- 静态栈 `_active_terrain_stack` 支持多个地形重叠，后进入的区域优先生效。
- 敌人进入地形可按 `enemy_speed_multiplier` 修改其 `VelocityComponent.max_speed`，离开后恢复。
- `hydro_pneumatic` 对地形减速惩罚减半：在 `player.set_terrain()` 中处理。

重要状态：

- **代码已实现，但本次搜索没有发现关卡 `.tscn` 已实际挂载 `terrain_zone.gd`。**
- 因此地形系统当前应视为“脚本层完成，场景集成/手感测试待做”。

### `exclusive_for_level` 衍生升级等级门槛

涉及文件：

- `scenes/manager/upgrade_manager.gd`
- `Scripts/AbilityUpgradeData.gd`

当前实现：

- `AbilityUpgradeData` 中大量后置强化已配置 `exclusive_for_level`。
- `UpgradeManager.initialize_active_pools()` 初始化升级池时读取 `exclusive_for_level`。
- `UpgradeManager._add_exclusive_upgrades_for(parent_id)` 在选择/升级前置后重新检查等级门槛。
- 带入配件被写入 `current_upgrades[accessory_id] = {"level": brought_in_level}`，因此可支持预升级配件直接解锁高等级后置。

注意：

- 配件前置 Lv1 后置可以由“带入配件”满足。
- 高等级后置必须依赖该前置在 `current_upgrades` 中有足够等级。

## 本次复查发现的高优先级风险

### 1. 非机炮主武器专属升级可能无法入池

涉及文件：

- `scenes/Levels/base_level.gd`
- `scenes/manager/upgrade_manager.gd`
- `Scripts/AbilityUpgradeData.gd`

现象推断：

- `AbilityUpgradeData` 中存在 `exclusive_for: "mg"`、`"howitzer"`、`"tank_gun"`、`"missile"`。
- `UpgradeManager.initialize_active_pools()` 只对 `exclusive_for == "mg"` 特判 `main_weapon_id == "machine_gun"`。
- `howitzer` / `tank_gun` / `missile` 会走通用前置等级检查，但这些主武器本身不是升级条目，`current_upgrades` 中通常没有对应等级，因此可能被排除。
- `BaseLevel._init_upgrade_manager()` 当前先调用 `_add_exclusive_upgrades_for_weapon(main_weapon_id)`，再调用 `start_session()`；而 `start_session()` 会重新初始化池，可能覆盖之前加入的内容。

下次优先验证：

- 装备榴弹炮/坦克炮/导弹进入关卡，升级池是否出现对应专属升级：
  - `howitzer_reload` / `howitzer_radius`
  - `tank_gun_depth` / `tank_gun_penetration`
  - `missile_salvo` / `missile_reload`

建议修复方向：

- 在 `initialize_active_pools()` 中统一把 `mg/howitzer/tank_gun/missile` 视为主武器专属条件，而不是走 `current_upgrades` 前置等级。
- 或让 `start_session()` 内部在初始化池后再根据当前主武器添加专属升级，避免 `BaseLevel` 调用顺序问题。

### 2. `TerrainZone` 尚未确认已放进正式关卡

现象：

- 搜索只发现 `terrain_zone.gd` 与玩家接口，没有发现 `.tscn` 中引用。
- `DOCUMENTS/驾驶系统设计.md` 已完成设计与代码说明，但场景落地可能尚未做。

下次优先验证：

- 在 Godot 编辑器检查 `LevelDesert` / `LevelContaminated` / `LevelBoss` 是否有地形 Area2D。
- 如无，先创建标准地形预制件或在 `LevelDesert` 放一个小范围 `soft_sand` 做功能测试。

### 3. 旧 `Level1` 目录仍存在

现象：

- `scenes/Levels/Level1/` 仍存在，且引用旧模板敌人 `basic_enemy` / `wizard_enemy`。
- `MissionData` 当前正式路由不使用 `Level1`，`LevelTest` 是 fallback。
- `LevelTest.tscn` 根节点名称仍显示为 `Level1`，可能只是节点名未改。

建议：

- 不急着删除。
- 下次清理时先确认无 UID/场景引用，再按 `注意事项.md` 的“假删除优先”策略移动到 `.trash/`。

### 4. 文档中仍有少量旧称呼

现象：

- 部分旧文档仍写“金币 / money”，但当前实际代码统一为 `pollution_energy`。
- `MissionData.check_sortie_condition()` 已使用 `min_pollution_energy`，旧交接中的 `min_money` 已过期。

建议：

- 后续统一文案时把“金币”替换为“污染能量”。

## 下一步建议路线

### 第一优先级：项目再启动验证

- **跑通主循环**：新游戏 → 军营 → 任务地图 → 配装 → LevelDesert → 结算 → 回军营。
- **验证出击费用**：免费机炮、收费主武器、配件预升级费用、资源不足禁止出击。
- **验证升级清空**：每局 `GameManager.current_upgrades` 是否清空后再加入带入配件。
- **验证配件解锁**：局内选取配件 → 结算 → `CarEditor` 中变为已解锁。
- **验证章节推进**：通关要求任务后，章节奖励、NPC 对话索引、ProgressionHUD 是否更新。

### 第二优先级：修复/验证阶段17

- **修复主武器专属升级入池**：重点验证非机炮主武器。
- **落地 TerrainZone 场景测试**：至少在一个关卡放置可见/可感知的地形区域。
- **车辆手感测试**：四车型加速、倒车、转向、漂移、碰撞伤害是否符合预期。
- **HUD 扩展可选**：速度/漂移状态显示，方便调参。

### 第三优先级：体验与内容打磨

- **视觉占位替换**：地雷爆炸、烟雾、AOE 圆形、Boss 场景背景等。
- **数值平衡**：出击费用、Boss 血量、敌人属性、掉落率、污染变化。
- **任务条件扩展**：为正式任务添加更多 `sortie_conditions`。
- **图标风格审查**：88 个现有图标仍待统一风格。

## 待测试清单

- 主武器专属升级入池：机炮/榴弹炮/坦克炮/导弹。
- `exclusive_for_level`：前置 Lv1 / Lv2 / Lv3 的后置解锁时机。
- 预升级配件带入：Lv2/Lv3 配件是否直接解锁对应后置。
- `TerrainZone`：玩家速度、抓地力、敌人速度、重叠地形栈。
- `hydro_pneumatic`：地形减速惩罚减半。
- 漂移碰撞：漂移时碰撞伤害 ×1.5，非漂移不加成。
- 四张关卡稳定性：`LevelTest`、`LevelDesert`、`LevelContaminated`、`LevelBoss` 各跑 10 分钟。
- 目标奖励：通关奖励 + 次要目标奖励正确发放。
- 结算损失：胜利全带出、失败存活/阵亡按比例损失。
- NPC 对话：章节推进后机械师/军需官对话索引变化。
- 存档读取：车辆配置、配件等级、材料、任务进度恢复。

## 编码与项目规则速查

- **禁止 `:=`**：使用显式类型声明，如 `var value: int = 1`。
- **禁止 preload 自身 `.tscn`**：根脚本需要加载自身场景时用 `load()`。
- **不考虑存档兼容**：本项目允许旧存档作废。
- **EnemyRank 枚举**：不用 `is_elite` / `is_boss` 布尔值，不用 scale 判定敌人等级。
- **场景树优先**：尽量在 `.tscn` 中添加子节点并用 `@onready` 引用。
- **文件删除策略**：不确定是否无用的文件先移到 `.trash/` 假删除。
- **资源命名**：当前唯一货币是 `pollution_energy`，显示名“污染能量”。

## 给下个 Chat 的建议开场指令

可以直接发送：

```text
请先阅读 DOCUMENTS/HANDOFFS/PROJECT_RESTART_2026-04-27.md、DOCUMENTS/ROADMAP.md、DOCUMENTS/驾驶系统设计.md、DOCUMENTS/注意事项.md，然后从“本次复查发现的高优先级风险”开始，优先验证并修复非机炮主武器专属升级入池问题，再检查 TerrainZone 是否已集成到关卡场景。
```
