# ROADMAP

更新日期：2026-03-08（阶段16-E完成 + 阶段16-D完成 + 阶段16-C完成 + 阶段16-B完成 + 阶段16-A完成 + 阶段15完整 + 阶段14完成）

## 资料口径与过期说明
- 主口径：`DOCUMENTS/升级合集.md`、`DOCUMENTS/配件系统实现方案.md`、`DOCUMENTS/关卡.md`、`DOCUMENTS/策划书v2.md`
- 参考：`DOCUMENTS/新數據.md`（内容不全，仅作对照）
- 过期：`DOCUMENTS/数据整理.md`、`DOCUMENTS/幸存者武器装甲配件测试文档.md`（旧设定与旧表）
- 归档：`DOCUMENTS/策划书.md`（旧版口径，污染/时间相关以 `策划书v2.md` 为准）、`DOCUMENTS/旧设计档案.md`

## 当前实现基线（已具备）
- 玩家驾驶、碰撞受伤、经验升级、三选一升级流程
- 机炮主武器完整可用（扫射/风车/乱射/弹射/分裂/流血/溅射）
- 伤害公式（软攻/硬攻/穿深/覆甲率）与伤害数字颜色
- 升级池与品质、专属前置、前缀互斥
- 配件：地雷 + 专属强化（范围/装填速度/布雷/AT）；装填与冷却已统一为倍率设计（间隔=基础间隔/速度倍率，倍率≤0 为 INF）
- Level1 区域污染度与敌人生成框架

## 阶段 1：资料口径与数据收敛 ✅ 已完成
目标
- 明确文档与数据的唯一口径，消除历史冲突与旧表干扰
主要工作
- 统一升级 ID 与数值口径（如 `mine_range`、`mine_anti_tank`、`crit_rate` 品质）
- 对齐 `AbilityUpgradeData` / `UpgradeEffectManager` / `升级合集.md`
- 标记并隔离过期文档条目，避免被误用
验收标准
- 代码中所有升级条目在 `升级合集.md` 中可查且描述一致
- 关键冲突项完成统一并形成明确结论记录
- 升级池不再出现"文档不存在/代码无效果"的升级

**完成情况**：口径已统一（暴击/暴伤/冷却装置/地雷系）；射速·装填·冷却改为倍率设计并落地地雷；过期文档已标注；`cooling_device` 无冷却类配件时不入池。

## 阶段 2：核心战斗与关卡稳定 ✅ 已完成
目标
- Level1 可稳定运行 5-10 分钟，升级与战斗无明显逻辑错误
主要工作
- 校验 Region 逻辑与点污染度/上限/倍率公式的一致性
- 完成精英/BOSS 标记逻辑（支持地雷·AT）
- 补齐关键 TODO（如地雷爆炸表现、hit 信号用途）
验收标准
- Region1/2/3 的生成上限与倍率随污染度变化可复现
- BOSS 只生成一次且 `is_boss` 为真，精英 `is_elite` 可正确识别
- 机炮/地雷/升级流程无报错，伤害颜色与暴击逻辑正确

**完成情况**：Region 点污染度与属性倍率已与 `关卡.md` 对齐（REGION_1 倍率 1.0+污染度/1000，REGION_2/3 为 1.1+污染度/500）；BOSS 仅进入 Region3 时生成一次并设 `is_boss=true`；随机敌人生成 12% 概率精英（scale 2.0、`is_elite=true`），地雷·AT 可正确识别精英/BOSS；地雷爆炸增加扩散+淡出表现；`HurtboxComponent` 的 hit 信号仅对 weapon 伤害触发并已注释说明。

感想：
1、应当将hit信号扩展为weapon_hit等种类（hit也保留）。但是信号触发太频繁是不是会导致其他问题？
2、地雷的爆炸效果现在的实现不太好，我觉得得等我手动进行动画创建。不着急，因为不影响其他功能的实现。请你帮我mark一下，我准备好了自己进行

**Mark**：地雷爆炸表现已在 `mine_ability.gd` 的 `_play_explosion_effect()` 处标注为「待手动替换」占位，准备好后可用自制爆炸动画/粒子替换当前扩散+淡出实现。

## 阶段 3：通用升级与生存/机动扩展 ✅ 已完成
目标
- 将文档中的通用升级完整落地为可用效果
主要工作
- 实装 `repair_kit`、`cabin_ac`、`heat_sink` 等生存类升级
- 实装 `christie_suspension`、`gas_turbine`、`hydro_pneumatic` 等机动类升级
- 实装 `addon_armor`、`relief_valve` 等击穿减伤逻辑
验收标准
- 新增升级可抽取并可叠加生效
- 移速与回复等数值变化可在游戏中验证
- 击穿减伤仅在穿深大于装甲厚度时生效

**完成情况**：
- `repair_kit`：在 `player.gd` 中以定时器实现"每 N 秒回复 1 点耐久"，并按"冷却速度倍率"动态缩短间隔。
- `cabin_ac`：通过 `HealthComponent.healed` 信号触发 3 秒冷却加速（不可叠加），并在 buff 结束时自动恢复维护工具箱间隔。
- `heat_sink`：实现耐久上限惩罚（-5lv）与基于"差值×0.1lv%"的全局冷却速度加成（目前用于维护工具箱）。
- `christie_suspension` / `gas_turbine`：按等级提升 `VelocityComponent.max_speed`。
- `hydro_pneumatic`：已落地为"若存在移速惩罚（倍率<1），惩罚减半"的规则（当前版本无减速来源时无感知属正常）。
- `addon_armor` / `relief_valve`：在玩家受击（碰撞伤害）时，若满足"穿深 > 装甲厚度"则对最终伤害再乘以 \(1-\text{减免}\)。

## 阶段 4：配件系统扩展 ✅ 已完成
目标
- 从"地雷单配件"扩展为多配件组合玩法
主要工作
- 落地至少 3 个主动配件（烟雾弹/无线电/激光压制/外挂导弹任选）
- 落地 1-2 个被动配件（纤维内衬/爆反/红外对抗）
- 接入 `cooling_device` 的全局配件冷却效果
- 配件专属强化进入升级池并影响对应配件
验收标准
- 配件可在局内获得并触发效果，伤害来源显示为 `accessory`
- 专属强化仅在拥有对应配件时出现
- `cooling_device` 对所有配件冷却生效且可叠加

**完成情况**：
- 主动配件已落地：`smoke_grenade`（装填类）、`radio_support` / `laser_suppress` / `external_missile`（冷却类）。
- 视觉占位：烟雾弹云团用 alpha=64 的圆形绘制占位（`smoke_cloud.gd` 的 `_draw()`），后续可替换为粒子/动画。
- `cooling_device`：对冷却类配件的冷却计时生效（radio/laser/missile），可叠加。
- 专属强化：烟雾弹（范围/持续）、无线电（半径）、外挂导弹（伤害）均为 `exclusive_for`，仅在拥有对应配件后进入池。
- `radio_support`：按文档"不分敌我"，炮击范围内玩家也会受伤（当前实现为直接扣耐久）。
- `laser_suppress`：目标锁定依赖敌人 `is_aiming_player` 状态；当前以"WizardEnemy 5米内视为瞄准"做简化实现（后续接入真实瞄准/射击状态可替换）。
- `ir_counter`：恢复原设计——5米内"正在瞄准玩家"的最近远程敌人穿甲率固定为0%（当前实现为该敌人的 `hard_attack_depth_mm` 视为 0，从而不触发击穿）。
- 被动配件：`spall_liner` / `era_block` 已实现"一次性免死"，并下沉到 `HealthComponent.damage()` 前一层拦截（覆盖所有调用 `HealthComponent.damage()` 的伤害入口；若未来引入新的受伤入口仍应走 HealthComponent）。

## 阶段 5：主武器扩展与差异化 ✅ 已完成
目标
- 完成多主武器形态并形成玩法差异
主要工作
- 实装 `howitzer` / `tank_gun` / `missile` 中至少两种（本阶段：三种均已落地）
- 补齐武器专属升级与 `exclusive_for` 规则
验收标准
- 切换主武器后控制器与升级池正确切换
- 不同主武器具备明显差异化射击方式

**完成情况**：
- 主武器控制器已新增：`HowitzerAbilityController`、`TankGunAbilityController`、`MissileWeaponAbilityController`，并在 `player.gd` 按 `主武器类型` 动态实例化。
- 差异化：
  - `howitzer`：慢射 + 爆炸 AOE（范围伤害占位使用红色 alpha=64 圆形）。
  - `tank_gun`：单发高速炮弹 + 可穿透（受 `penetration` 与专属穿透强化影响），并支持专属"穿深"加成。
  - `missile`：锁定最近敌人追踪飞行，命中/超时爆炸 AOE（占位使用红色 alpha=64 圆形）。
- 升级池切换：
  - `UpgradeManager._add_exclusive_upgrades_for_weapon()` 已扩展支持 `howitzer` / `tank_gun` / `missile`，进入关卡时按当前主武器把对应 `exclusive_for` 的专属强化加入池。
- 专属强化新增（示例）：
  - `howitzer_reload` / `howitzer_radius`
  - `tank_gun_depth` / `tank_gun_penetration`
  - `missile_salvo` / `missile_reload`

## 阶段 6：元进度、基地与叙事
目标
- 实现"局外基地—局内战斗—结算回基地"的循环
主要工作
- 污染值/天数/时间段推进与存档
- 基地交互（任务选择、载具编辑、AVG 对话）
- （延期）"设为出战/当前出战"按钮与多车型出战选择，待 MAP/任务选择界面阶段一并实现
验收标准
- 完整流程可跑通：开始界面 → 基地 → 关卡 → 结算 → 基地
- 存档可恢复污染值、天数、车辆配置与解锁内容

**当前进度（2026-02-11）**：
- 已完成：结算回基地链路打通；任务胜负均推进时间段并自动存档；污染变动默认规则已落地（胜利 `floor(污染*0.9)+300`，失败 `+300`，下限 `0`）。
- 待完成：任务选择/MAP 界面、任务条件校验细化、基地内"任务信息与结果反馈"UI。

## 阶段 7：升级池大扩充（设计落表）✅ 已完成
目标
- 完成"基础升级 100 项（不含后置）+ 配件 35 项"的统一设计口径
主要工作
- 新增扩充文档：`DOCUMENTS/升级扩充清单v1.md`
- 按"通用强化 / 主武器通用强化 / 配件"三大类完成 100 项落表
- 补齐前置/后置关系模板与协同组合建议（后置不计入 100）
验收标准
- 基础条目总数达到 100，且配件不少于 35
- 所有条目具备唯一 ID、类型、品质与 MaxLevel 约束
- 前置后置关系可直接映射到 `exclusive_for` 机制

**完成情况**：已完成落表与统计；实现阶段尚未开始。

## 阶段 8：扩充第一批实现（12 配件 + 20 强化）✅ 已完成
目标
- 在不破坏当前可玩闭环的前提下，先落地一批"高体感"新增内容
主要工作
- 配件优先：`decoy_drone`、`auto_turret`、`repair_beacon`、`shield_emitter`、`emp_pulse`、`grav_trap`、`thunder_coil`、`cryo_canister`、`incendiary_canister`、`acid_sprayer`、`orbital_ping`、`med_spray`
- 强化优先：`armor_breaker`、`weakpoint_strike`、`overdrive_trigger`、`recoil_compensator`、`execution_protocol` 等 20 项
- 完成对应数据接入：`AbilityUpgradeData` + `UpgradeEffectManager` + `UpgradeManager` 入池规则
验收标准
- 新增 12 个配件均可在局内触发且无报错
- 新增 20 个强化可抽取、可升级、可叠加
- 单局中至少能稳定出现 2 种新增配件构筑路线

**完成情况（2026-02-13）**：
- 8.1~8.5 全部完成。12 个配件控制器 + 20 个强化数据/效果全部落地。
- player.gd 配件实例化已重构为 `ACCESSORY_CONTROLLER_MAP` 统一管理 17 种配件。
- shield_emitter 护盾吸收已接入 `before_take_damage` 管线。
- CarEditor 配件面板已修复：选项保持、图标显示、描述参数替换 + BBCode。
- 遗留打磨项已移至 Mark A（弹道接口实际生效、视觉占位替换等）。

## 阶段 9：扩充第二批实现（余下配件 + 后置链第一批）✅ 已完成
目标
- 将配件总量扩到 35，并让构筑深度来自"前置→后置"链路
主要工作
- 补齐未实现的新增配件至 35
- 上线后置链第一批（每个已实现配件至少 2 条后置）
- 完善互斥、权重、品质分布，避免升级池被稀释
验收标准
- 配件总量达到 35，后置链可通过 `exclusive_for` 正常触发
- 抽卡体验中"白板项过多"问题可控（有可量化权重方案）
- 现有老构筑（机炮/地雷/导弹）不被新系统破坏

**完成情况（2026-02-13）**：
- 已新增 13 个配件 + 旧配件后置链第一批（36 条）全部落地
- 品质分布微调（白/蓝/紫/红 80/15/4/1，不改变同品质等概率）
- 待完成：进一步平衡数值与视觉占位替换（权重/同品质等概率未改动）

## 阶段 10：怪物扩展与 LevelTest ✅ 已完成
目标
- 丰富敌人种类（新小怪/精英增强/Boss），在 LevelTest 中可测试验证
主要工作
- 10.1 将现有 Level1 重命名为 LevelTest（场景 + 脚本 + 引用）
- 10.2 实现新敌人（6种，弃用外部模板，全部重做沙漠/污染主题）
- 10.3 EnemyRank 枚举重构（替代 is_elite/is_boss + scale 判定）
- 10.4 实现 Boss：BossTitan（污染巨兽）、BossHive（孵化母体）
- 10.5 将新敌人接入 LevelTest 生成表进行测试
验收标准
- 6 种小怪可正常生成、行为正确、可被击杀
- EnemyRank 枚举判定精英/Boss 生效
- 2 种 Boss 可通过区域触发生成
- LevelTest 可稳定运行 5 分钟以上

**当前进度（2026-02-14）**：
- 10.1 ✅ Level1 已重命名为 LevelTest（场景/脚本/引用全部更新）
- 10.2 ✅ 6 种敌人已实现（弃用外部模板 basic_enemy/wizard_enemy，全部重做）：
  - SandScarab（沙漠圣甲虫）—— 基础近战，追踪玩家
  - SporeCaster（孢子投手）—— 中距离远程，停下射击孢子弹，具有 is_aiming_player
  - DuneBeetle（沙丘甲虫）—— 冲锋型：追踪→蓄力→冲刺→眩晕
  - BloatTick（膨爆蜱）—— 自爆型：接近玩家自爆 AoE，被击杀也爆炸
  - RustHulk（锈壳重甲）—— 重装机械：高装甲+高HP+免疫击退
  - AcidSpitter（酸液射手）—— 远程：保持距离发射酸液弹丸
- 10.3 ✅ EnemyRank 枚举替代 is_elite/is_boss 布尔值，删除所有 scale 判定逻辑
  - `enum EnemyRank { NORMAL=0, ELITE=1, BOSS=2 }`
  - 精英增幅：scale 1.5、HP×3、药瓶必掉
  - mine_ability 等判定已切换为 `enemy_rank >= 1`
- 10.5 ✅ 新敌人已接入 LevelTest 生成表（权重：圣甲虫4/孢子投手2/沙丘甲虫2/膨爆蜱1/锈壳重甲1/酸液射手1）
- 10.4 ✅ Boss 已实现：BossTitan（污染巨兽，冲击波AoE）、BossHive（孵化母体，召唤小怪）
  - LevelTest Region3 默认生成 BossTitan，可通过 `spawn_boss("boss_hive")` 切换
- ⏳ MissionData 已更新为 8 关卡配置（含目标类型、解锁链、难度星级）
- ⏳ MissionSelectPanel 已增强（难度星级显示、目标描述、解锁链检查）
- ⏳ 军营 MissionMap 已实现玩家控制禁用/恢复
- 注意事项更新：禁止使用 `:=` 进行类型推断，一律显式声明类型
- 修复：machine_gun_ability.gd 自身 preload 自身 .tscn 导致 "Parse Error: Busy" 循环加载，改用 load()

## 阶段 11：关卡系统与 MissionMap ✅ 已完成
目标
- 实现完整的关卡选择 → 关卡内战斗 → 结算闭环
主要工作
- 11.1 MissionData 重构为纯数据表（objectives 仅存显示信息，无逻辑参数）
- 11.2 MissionMap 地图场景（目的地图标 + 点击弹出任务面板）
- 11.3 ObjectiveManager（关卡内目标逻辑管理）+ ObjectiveHUD（目标 HUD 显示）
- 11.4 关卡结算 + Roguelike 升级清空
- 11.5 关卡解锁链 + 场景路由 + Boss 条件生成

**已完成内容**：
- ✅ MissionData 简化：objectives 只含 id/display_name/primary，无 params/trigger/逻辑
- ✅ DESTINATIONS 目的地系统（6 个目的地 + 关联关卡）
- ✅ MissionMap 地图场景：目的地按钮 + 右侧详情面板 + 目标列表显示
- ✅ MilitaryCamp 使用 MissionMap（替代旧 MissionSelectPanel）
- ✅ ObjectiveManager：Node 子节点，负责目标状态/进度/触发链/胜负判定
- ✅ ObjectiveHUD：PanelContainer 子节点（在 CanvasLayer 下），从 ObjectiveManager 读取状态
- ✅ ObjectiveManager + ObjectiveHUD 作为 LevelTest.tscn 场景树子节点（非 new/add_child）
- ✅ 关卡结算：apply_mission_result 记录通关 + 已完成目标
- ✅ Roguelike 升级清空：start_mission() 清空 current_upgrades + roll_points
- ✅ Boss 条件生成：reach_area → 触发链解锁 boss_kill → Region3 生成 Boss
- ✅ 策划书v2 全面更新

---

## 阶段 12：关卡进阶与实体系统 ✅ 已完成
目标
- 实现收集物/据点等关卡实体，丰富目标类型的可玩性
主要工作
- 12.1 收集物系统（掉落物拾取 → ObjectiveManager.report_progress）
- 12.2 防守据点实体（有 HP、可被敌人攻击、毁坏触发 report_fail）
- 12.3 次要目标奖励实际发放逻辑（money/材料入账）
- 12.4 关卡难度递增（根据 mission.difficulty 调整敌人属性/密度/精英率）
验收标准
- collect 和 defend 目标类型可正常运作
- 次要目标完成后奖励正确入账

**完成情况（2026-02-14）**：
- 12.1 ✅ `Collectible` 实体（`scenes/game_object/collectible/`）：磁吸拾取、浮动动画、全局信号 `collectible_collected`
  - `CollectibleDropComponent`（`scenes/component/`）：可挂在敌人身上，按概率/类型过滤掉落
  - LevelTest 集成：`salvage_run` 掉落能量核心(30%)，`hive_assault` 膨爆蜱掉落生物样本(40%)
- 12.2 ✅ `DefendOutpost` 实体（`scenes/game_object/defend_outpost/`）：有 HP、血条、敌人接近造成伤害、毁坏信号
  - LevelTest 集成：`outpost_defense` 在地图中心生成据点，毁坏 → `report_fail("defend_outpost")`
  - 次要目标：据点血量 <50% → `report_fail("defend_no_hit")`
- 12.3 ✅→⚠️ 目标奖励框架（已修正）：
  - 原实现（刚性 `OBJECTIVE_REWARDS` + `MISSION_VICTORY_REWARDS` 表）已移除
  - 奖励不局限于 money，可含素材、解锁、主线推进等多种组合
  - 奖励由关卡脚本全权管理，不在 MissionData 硬编码
  - `_build_settlement()` 保留结算信息钩子，待 Mark C 实现完整发放
  - MissionMap 不显示奖励，但已显示"已完成目标"绿色 ✓
- 12.4 ✅ 关卡难度递增：`mission.difficulty` 1~5 影响：
  - HP 倍率：1.0/1.2/1.5/1.8/2.2
  - 生成上限：+0/+2/+4/+6/+8
  - 精英概率：12%/15%/20%/25%/30%
  - 高难度缩短生成间隔

## 阶段 13：独立关卡场景 ✅ 已完成
目标
- 为不同关卡创建独立场景，摆脱全部使用 LevelTest 的现状
主要工作
- 13.0 抽取 BaseLevel.gd 基类（通用生命周期、目标系统、收集物、敌人通知、Debug）
- 13.1 创建 2 个大型独立关卡场景（LevelDesert、LevelContaminated）
- 13.2 每个场景配置自己的 ObjectiveManager 目标
- 13.3 场景路由（MissionData.MISSION_SCENE_MAP）+ 特殊机制
验收标准
- 3 个关卡场景可进入（LevelTest/LevelDesert/LevelContaminated）

**完成情况（2026-02-15）**：
- 13.0 ✅ `BaseLevel.gd` 基类（`scenes/Levels/base_level.gd`）
  - 任务生命周期、ObjectiveManager 信号连接、收集物掉落/拾取
  - 通用敌人击杀路由、据点生成、区域检测辅助、Debug/暂停
  - 子类通过虚方法覆写：`_setup_objectives()`、`_configure_level()`、
    `_on_enemy_killed_objectives()`、`_on_collectible_collected_objectives()`、
    `_on_area_reached()`、`_get_boss_id_for_objective()`
- 13.0 ✅ `LevelTest.gd` 重构为 `extends BaseLevel`，保留全部原有功能
- 13.1 ✅ **LevelDesert**（`scenes/Levels/LevelDesert/`）— 开阔沙漠
  - 场地 9600×5400（LevelTest 的 ~5 倍）
  - 单区域（PlayArea），中等敌人密度，SPAWN_RADIUS=750
  - 敌人权重偏向基础近战（沙漠甲虫），无 Boss
  - 任务：`recon_patrol`（存活 300 秒）、`salvage_run`（收集 40 核心）
- 13.1 ✅ **LevelContaminated**（`scenes/Levels/LevelContaminated/`）— 污染带
  - 场地 9600×5400，双区域（外围 + 核心区）
  - 核心区更高污染/更多敌人、精英概率偏高
  - **环境毒雾伤害**：2 个 HazardZone（600px 半径），每 2 秒对区域内玩家造成 2 点伤害
  - 敌人权重均衡（更多危险敌人），SPAWN_RADIUS=700
  - 任务：`containment`（360 秒生存）、`extermination`（480 秒 80 杀）、
    `outpost_defense`（420 秒据点保卫）、`high_risk_sweep`（540 秒 120 杀）
- 13.2 ✅ 每个关卡脚本各自覆写 `_setup_objectives()` 定义独立目标
  - 目标数值已按大型关卡（~10 分钟）重新校准
- 13.3 ✅ `MissionData.MISSION_SCENE_MAP` 场景路由表
  - recon_patrol/salvage_run → LevelDesert
  - containment/extermination/outpost_defense/high_risk_sweep → LevelContaminated
  - titan_hunt/hive_assault → LevelTest（保留 Boss + Region3 机制）

## 工具：DebugConsole 全局控制台 ✅ 已完成
- 全局 autoload（CanvasLayer），任意场景可用
- 输入 "DEBUG" 激活调试模式，按 ` 呼出/隐藏控制台
- 命令：`unlock level <id>` / `add money <n>` / `add <mat> <n>` / `get <upgrade> [n]`
  / `god` / `win` / `lose` / `xp <n>` / `pollution <n>` / `list missions` / `list upgrades` / `help`
- 使用文档：`DOCUMENTS/DEBUG_CONSOLE.md`

---

## 阶段 14：NPC 对话系统 ✅ 已完成
目标
- 统一 AVG 对话系统，支持两种模式
主要工作
- 14.1 ✅ DialogueRunner autoload — 统一 AVG 对话入口
  - overlay 模式：对话气泡覆盖在当前场景上方
  - fullscreen 模式：全屏遮罩 + 背景图 + 角色立绘 + 对话气泡
  - 可选：暂停后方场景（默认暂停）、释放当前场景并跳转
  - 军营 NPC 已切换到 DialogueRunner（不再切换场景）
- 14.2 ✅ NPC 对话文本与进度追踪（npc_dialogues）
  - `GameManager.npc_dialogues` 追踪每个 NPC 对话序列索引
  - `DialogueRunner` 新增 `npc_id` 配置项，对话结束自动推进
  - 军营机械师 NPC 4 段对话序列：intro → day2 → day3 → idle
  - 对话进度随存档持久化
- 14.3 ✅ 章节奖励与剧情推进框架
  - `CHAPTER_DEFINITIONS` 定义 3 个章节（初入荒野 / 深入污染 / 终局之战）
  - 每章含必须通关的任务列表、金币/素材奖励、NPC 对话解锁
  - `check_chapter_completion()` 在通关后自动检测章节是否完成
  - `_complete_chapter()` 发放奖励 + 解锁下一章 + 推进 NPC 对话
  - `get_progression_summary()` 提供进度摘要供 UI 使用
- 14.4 ✅ 剧情推进触发
  - `_check_story_progression()` 在目标完成后调用
  - `record_mission_clear()` 中自动检查章节完成
  - 章节完成自动推进 `chapter` 变量和 NPC 对话索引

---

## 阶段 15：升级扩充第三批 ✅ 已完成（2026-02-19）
目标
- 将文档中有设计+有图标但无代码的 17 个升级落地
主要工作
- 15.1 AbilityUpgradeData.gd 新增 17 个 entry（升级合集遗留 8 + 扩充清单v1 B区 9）— ✅
- 15.2 UpgradeEffectManager.gd 新增 17 个效果 config — ✅
- 15.3 upgrade_icons 字典接入 17 个已有 PNG — ✅
- 15.4 player.gd 实现全局stat类升级（thermal_imager, laser_rangefinder, extra_ammo_rack）— ✅
- 15.5 WeaponUpgradeHandler 实现武器stat类（long_barrel, tandem_heat, sap_round, ammo_belt, extra_ammo_rack 射速）— ✅
- 15.6 machine_gun_ability_controller 实现 mg_programmed 机炮专属效果 — ✅
- 15.7 ✅ 9 个复杂运行时机制升级全部实现
  - WeaponUpgradeHandler: suppressive_net/thermal_bolt(射速) + stable_platform/fallback_firing(伤害) + on_non_crit_hit/on_weapon_miss/check_multi_feed 回调
  - 弹体脚本: precision_bore(暴击穿深) + shock_fragment(穿透破片) + 未命中检测
  - machine_gun_controller: multi_feed 免费射击
  - player.gd: breach_equip 碰撞伤害 + detonation_link 暴击击杀AoE
验收标准
- 升级池可刷出所有 17 个新升级，显示正确图标和描述
- stat类升级对玩家属性/武器参数有正确数值影响
- 运行时机制升级在战斗中正确触发
- 无新增 lint/parse error

---

## 阶段 16-A：Bug 修复 + 章节进度 UI ✅ 已完成（2026-02-19）
目标
- 修复已知 Bug，实现章节进度 UI
主要工作
- 16-A.1 ✅ 修复机炮弹体全局伤害加成不生效 Bug
  - `machine_gun_ability.gd` 的 `_compute_damage_against()` 从 `get_target_damage_modifier()` 切换为 `get_damage_modifier()`
  - 现在 `stable_platform`/`fallback_firing`/`kill_chain`/`damage_bonus`/`overdrive_trigger`/`long_barrel` 等全局伤害词条对机炮正确生效
- 16-A.2 ✅ 军营章节进度 HUD（`ProgressionHUD`）
  - `scenes/ui/progression_hud.gd`：CanvasLayer 常驻面板，显示在军营右上角
  - 显示：当前章节名称、任务通关数/总数、逐章节任务完成状态（✓/○/🔒）
  - 可折叠/展开、任务地图/NPC 对话时自动隐藏
  - 数据源：`GameManager.get_progression_summary()` + `CHAPTER_DEFINITIONS`
  - 集成到 `MilitaryCamp.gd`：`_ready()` 创建，overlay 切换时控制可见性
- 16-A.3 ✅ 更新 UPGRADE_ICON_DRAWING.md（7.2 节 17 个升级状态从"无 entry"更新为"已完成"）

---

## 阶段 16-B：LevelBoss 独立场景 + 配装出击费用系统 ✅ 已完成（2026-02-19）
目标
- 为 Boss 关卡创建独立场景，实现完整的配装出击费用系统
主要工作
- 16-B.1 ✅ LevelBoss 独立关卡场景
  - `scenes/Levels/LevelBoss/`：Boss 战专用关卡（中型场地 9600×5400）
  - `level_boss.gd` extends BaseLevel，覆写所有虚方法
  - `boss_enemy_manager.gd`：Boss 关卡专用敌人管理器
  - 外围 + 中央 Boss 竞技场两区域，进入中央区域触发 Boss 生成
  - titan_hunt / hive_assault 从 LevelTest 迁移到 LevelBoss
  - `MISSION_SCENE_MAP` 更新：titan_hunt/hive_assault → LevelBoss
- 16-B.2 ✅ 配装出击费用系统（Mark E.2：策划书 5B.3）
  - `EquipmentCostData.gd`：装备出击费用表（主武器/配件分 4 个费用层级）
  - `GameManager` 新增：`get_total_sortie_cost()`、`can_afford_sortie()`、`deduct_sortie_cost()`
  - `MissionMap`：任务详情面板显示出击费用及资源余额，资源不足时禁止出击
  - `MilitaryCamp`：出击时自动扣除费用
  - `CarEditor/ListDisplay`：装备详情显示出击费用
  - `DebugConsole`：`cost` 命令查看当前配装出击费用
验收标准
- titan_hunt/hive_assault 使用 LevelBoss 场景，Boss 按区域触发生成
- 出击费用按配装计算，资源不足时禁止出击

---

## 阶段 16-C：目标奖励系统 + 军需官 NPC ✅ 已完成（2026-02-19）
目标
- 实现关卡目标奖励系统，让次要目标有实际收益
- 添加第二个 NPC（军需官），丰富军营交互
主要工作
- 16-C.1 ✅ 目标奖励系统
  - `BaseLevel` 新增虚方法 `_get_victory_bonus()` + `_get_objective_rewards()`
  - `GameManager._build_settlement()` 扩展：处理通关奖励 + 次要目标奖励（金币+素材，不受损失比例影响）
  - `GameManager.apply_mission_result()` 签名扩展为 4 参数（兼容旧调用）
  - LevelDesert / LevelContaminated / LevelBoss 各自覆写两个虚方法，定义 8 个任务的通关奖励和 9 个次要目标的额外奖励
  - `end_screen.gd` 新增通关奖励显示（绿色）+ 次要目标奖励逐条显示（金色 ✓）
- 16-C.2 ✅ 军需官 NPC
  - `DialogueData/Dialogue3.dialogue`：5 段对话（intro → day2 → day3 → day4 → idle）
  - `MilitaryCamp.tscn` 新增 `npc_quartermaster` Building 节点（沙黄色调 NPC 精灵）
  - `MilitaryCamp.gd` 重构 NPC 对话为通用方法 `_start_npc_dialogue(npc_id, resource)`
  - `NPC_DIALOGUE_SEQUENCES` 新增 `npc_quartermaster` 条目
  - `CHAPTER_DEFINITIONS` 的 `unlock_npc_dialogues` key 修正为 `npc_mechanic`/`npc_quartermaster`
验收标准
- 胜利结算画面显示通关奖励和已完成次要目标的额外奖励
- 金币/素材正确入账到 `GameManager.money` / `materials`
- 军需官 NPC 可在军营中交互，对话按进度推进

---

## 阶段 16-D：配件预升级 + Bug修复 + QoL改进 ✅ 已完成（2026-02-19）
目标
- 实现配件预升级系统（策划书 5B.4），让已装备配件可提升等级
- 修复损坏的 PNG 图标文件导致的编译失败
- 修复 `level_desert.gd` 的 Parse Error
- 任务地图和进度面板 QoL 改进
主要工作
- 16-D.1 ✅ Bug修复
  - 32 个升级图标 PNG 为非法文件（非 PNG 格式），导致 `AbilityUpgradeData.gd` preload 失败，级联使整个项目无法编译
  - 解决方案：删除损坏文件及 `.import`，将 32 个 preload 替换为 `null`
  - `level_desert.gd` 第 84 行：`_:` match case 被放在 match 块外部导致 Parse Error → 已删除孤立代码
- 16-D.2 ✅ 配件预升级系统
  - `EquipmentCostData.gd`：新增 `MAX_ACCESSORY_LEVEL = 3`、`get_accessory_total_cost()`；`calc_total_sortie_cost()` 读取 `"配件等级"` 字典
  - `GameManager.gd`：新增 `set_accessory_level()`，修改 `get_brought_in_accessory_level()` 增加 clamp，`unload_part()` 卸载时重置等级
  - `ListDisplay.gd`：动态创建预升级控件（HBoxContainer + Label + ±按钮），已装备配件显示等级调整UI + 等级调整后费用 + 按等级展示能力数值
  - `CarEditor.gd`：连接 `accessory_level_changed` 信号刷新配装面板
  - `debug_console.gd`：新增 `acclv <id> <lv>` 命令
- 16-D.3 ✅ QoL 改进
  - `mission_map.gd`：任务详情面板新增通关奖励预览（`reward_preview`），未解锁任务显示解锁条件并可查看详情
  - `progression_hud.gd`：新增资源一览区域（金币 + 所有素材），方便在军营查看当前资源
  - 文件删除策略写入 `注意事项.md` 和 `.cursor/rules/`，建立 `.trash/` 假删除机制
验收标准
- 车辆编辑器中已装备配件显示预升级控件，可升至 Lv.3
- 出击费用随配件等级增长
- 描述文本按当前等级展示数值
- 卸载配件后等级重置为 1
- Debug 命令 `acclv` 可正常使用
- 任务地图显示通关奖励预览和解锁条件
- 进度面板显示金币和素材

---

## 阶段 16-E：配装界面优化 + 出击条件系统 + HUD修复 ✅ 已完成（2026-03-06）
目标
- 优化配装界面交互体验，实现出击条件系统，修复 ProgressionHUD
主要工作
- 16-E.1 ✅ 配装界面优化
  - 操作按钮重构：解锁/装备/卸下合并为单个 ActionButton（按状态切换文本）
  - 新增升级/降级按钮（UpgradeButton / DowngradeButton），非配件类型时 disabled
  - 按钮改为 disabled 状态而非隐藏（未选中部件时仍隐藏）
  - 信息面板优化：未解锁显示解锁条件而非效果，解锁后显示当前等级效果
  - 费用显示在信息和按钮之间（CostLabel），始终可见
  - 新增预估总出击费用显示（SortieCostLabel），可负担绿色/不可负担红色
- 16-E.2 ✅ 出击条件系统
  - `MissionData.gd` 新增 `sortie_conditions` 字段：支持 min/max_pollution、min/max_day、has_weapon、has_armor、min_pollution_energy、cleared_mission 等条件类型
  - `check_sortie_condition()` / `evaluate_sortie_conditions()` / `all_sortie_conditions_met()` 三个查询函数
  - 任务信息面板显示条件列表：满足绿色 + checkmark，不满足红色 + cross
  - 条件不满足时出击按钮 disabled，文本变为「条件未满足 | 费用」
- 16-E.3 ✅ 出击按钮费用显示
  - 确认出击按钮始终显示费用：「确认出击 | 金币 100」
  - 可负担 → 绿色字体 + enabled；不可负担 → 红色字体「资源不足 | 费用」+ disabled
  - 条件未满足 → 红色字体「条件未满足 | 费用」+ disabled
- 16-E.4 ✅ ProgressionHUD 修复
  - 恢复被误删的 `scenes/ui/progression_hud.gd`
  - 在 `MilitaryCamp.gd._ready()` 中实例化并挂载 ProgressionHUD
  - 删除旧的 `scenes/Levels/HUD.tscn` + `Scripts/UI/HUD.gd`
- 16-E.5 ✅ 测试关卡
  - 新增 `level_test` 任务在 patrol_zone 目的地，含 3 个出击条件（天数/污染度/金币）
  - 使用 DEFAULT_SCENE_PATH (LevelTest) 场景
验收标准
- 配装界面按钮按状态正确切换，费用始终可见
- 出击条件在任务面板中正确显示并阻止不满足条件的出击
- ProgressionHUD 在军营正常显示
涉及文件
- `Scripts/UI/ListDisplay.gd`：ActionButton/UpgradeButton/DowngradeButton 状态管理
- `Scripts/CarEditor.gd`：合并按钮回调，新增 sortie_cost_label
- `scenes/Levels/CarEditor.tscn`：按钮节点重命名，新增 CostLabel + SortieCostLabel
- `Scripts/MissionData.gd`：新增 sortie_conditions 支持 + level_test 任务
- `scenes/ui/mission_map.gd`：出击按钮费用+颜色，出击条件显示
- `scenes/Levels/MilitaryCamp/MilitaryCamp.gd`：实例化 ProgressionHUD

---

## 阶段 17：车辆驾驶系统 + 衍生升级门槛 ✅ 已完成（2026-03-08）
目标
- 将"带方向的八向移动"改为有物理感的车辆驾驶
- 完善衍生升级入池条件
主要工作
- 17.1 ✅ 加速系统：W渐进加速/S刹车倒车/无输入自然减速
  - `velocity_component.gd` 新增 `vehicle_update()` / `vehicle_move()` 车辆物理接口
  - `current_speed` 标量速度模型，区分前进/倒车/刹车/自然减速
  - 碰撞后用点积投影保留速度方向
- 17.2 ✅ 惯性转向 + 漂移系统
  - 实际移动方向 `_move_direction_angle` 通过 `grip_factor` 渐进跟随车头
  - 漂移判定：夹角 > 15° 且速度 > 40% 时进入漂移状态
  - 漂移中碰撞伤害 ×1.5（与 breach_equip 叠加）
  - 倒车时转向反向（符合真实驾驶）
- 17.3 ✅ 速度-转向曲线
  - 静止时转向极慢(0.3×)，30%速度最灵活(1.0×)，满速较慢(0.5×)
- 17.4 ✅ 地形交互系统
  - `TerrainZone`（`scenes/component/terrain_zone.gd`）：Area2D 脚本，导出 speed/grip 倍率
  - 静态栈管理多层地形重叠（后进优先）
  - 影响敌人速度（存储/恢复原始速度）
  - 液气悬挂减半地形减速惩罚（`set_terrain()` 中处理）
- 17.5 ✅ 车型差异化物理参数
  - `VEHICLE_PHYSICS_PRESETS` 常量表：4种车辆各有不同加速/刹车/抓地力/转向
  - 改进公务车（灵活）→ 坦克（笨重高惯性）渐进过渡
- 17.6 ✅ 衍生升级等级门槛（exclusive_for_level）
  - `upgrade_manager.gd` `initialize_active_pools()` + `_add_exclusive_upgrades_for()` 新增等级检查
  - `AbilityUpgradeData.gd` 每组配件后置第二个设为 lv2，地雷布雷 lv2、AT lv3
  - 流血链：碎片淬火 lv1、集束破片 lv2
验收标准
- W 按住后车辆渐进加速，松开后惯性滑行
- 高速急转弯产生可感知的漂移
- 低速时转向极慢，需要先加速才能灵活转弯
- 不同车型驾驶手感明显不同
- 地形区域正确影响速度和抓地力
- 升级衍生门槛按配置等级生效
设计文档
- `DOCUMENTS/驾驶系统设计.md`

---

## 代码健康度审查（2026-02-19）

### 已发现问题与修复状态

#### 高优先级
| 问题 | 状态 | 说明 |
|------|------|------|
| 孤立场景：`Contamination/` 和 `SalvageRun/` | ✅ 已清理 | 两个早期原型场景未被任何任务路由，`ContaminationLevel.tscn` 引用不存在的 `SalvageRunLevel.gd`。已删除两个目录 |

#### 中优先级
| 问题 | 状态 | 说明 |
|------|------|------|
| `:=` 违规使用（4处） | ✅ 已修复 | `player.gd` (const)、`SaveData.gd` (2x函数默认参数)、`upgrade_screen.gd` (const) |
| 3 个升级缺少 UpgradeEffectManager 配置 | ⚠️ 低风险 | `windmill_spread`、`windmill_speed`、`mine_multi_deploy` 效果由各自控制器/WeaponUpgradeHandler 直接处理，不走 UpgradeEffectManager |
| 17 个文档设计升级未实现到代码 | ✅ 全部完成 | 数据entry+效果config+图标映射+全部gameplay效果（含9个复杂运行时机制）均已实现 |
| 62 个后置专属升级图标 | ✅ 已绘制 | 2026-02-26 完成，见 `DOCUMENTS/HANDOFFS/UPGRADE_ICON_DRAWING.md` |
| 88 个现有图标风格审查 | 📋 待审查 | 风格一致性审查，可能需重绘 |

#### 低优先级
| 问题 | 状态 | 说明 |
|------|------|------|
| `player.gd` 有 7+ 处 debug print | ✅ 已清理 | 移除了所有非必要的 `print()` 调用 |
| `player.gd` 死代码分支 | ✅ 已清理 | 移除 `global_health_1/2/3/4`、`global_crit_rate_1/2` 等旧分支 |
| `player.gd` 注释掉的动画代码 | ✅ 已清理 | 移除行 269-274 的注释代码块 |

### 待实现升级清单（文档有设计但代码未落地） → ✅ 阶段15已落地

17 个升级在阶段 15 中完成了数据 entry、效果 config、图标映射。

**已完成gameplay效果（stat类）：**
- `thermal_imager`（暴击率+5%）、`laser_rangefinder`（暴击率+4%）— player.gd 全局暴击
- `extra_ammo_rack`（耐久/移速减益，射速/装填加成）— player.gd + WeaponUpgradeHandler
- `long_barrel`（穿透+，射速+，伤害-）、`tandem_heat`（穿透+，对护甲伤害+）— WeaponUpgradeHandler
- `sap_round`（对轻甲伤害+，暴伤+）、`ammo_belt`（射速/装填+）— WeaponUpgradeHandler
- `mg_programmed`（对轻甲伤害+，射速+）— machine_gun_ability_controller + WeaponUpgradeHandler

**运行时机制升级（已全部实现）：**
- `suppressive_net` — ✅ 500ms窗口内3+命中触发3秒射速加成
- `stable_platform` — ✅ 移动时伤害加成（velocity > threshold）
- `multi_feed` — ✅ 机炮射击后概率免费额外射击
- `precision_bore` — ✅ 暴击时额外穿深转伤害加成
- `detonation_link` — ✅ 暴击击杀后60px范围AoE爆破
- `shock_fragment` — ✅ 穿透后对同一目标附加破片伤害
- `fallback_firing` — ✅ 未命中积累加成，命中时消耗
- `thermal_bolt` — ✅ 暴击+1层非暴击-1层，层数×射速加成
- `breach_equip` — ✅ 碰撞时对敌人造成(速度×耐久×系数)伤害

---

## 长期 Mark（非当前阶段）

### Mark A：单局体验打磨（后置）
- 目标：把"扩充数量"转化为"可读、可选、可玩"的稳定体感
- 内容：构筑平衡、节奏校准、反馈特效、文案与提示优化
- 来自阶段8遗留：✅ 弹道接口生效；✅ 机炮目标特定加成；⏳ 视觉占位替换；⏳ 地雷爆炸特效
- ✅ 精英波事件（arena_difficulty 递增时触发精英波）
- ✅ 素材掉落多样化（6 种素材按敌人类型过滤掉落）

### Mark V：美术与视觉
- MissionMap 地图美化（背景图、目的地图标素材）
- 概念图 pptx 对应 UI 还原
- 敌人/配件视觉占位替换
- 各种特效完善

### Mark S：纯代码实体 → tscn 场景化 ✅ 已完成
- 目标：将当前通过 `.new()` 纯代码实例化的实体改为 `.tscn` 场景文件，方便手动编辑视觉/碰撞等
- **完成情况**：10 个实体已全部转为 .tscn 场景化
  - 创建了 10 个 `.tscn` 文件
  - 所有 `Node2D.new() + set_script()` / `Script.new()` 改为 `load/preload().instantiate() + setup()`
  - 7 个使用 `get_meta()` 传参的实体改为 `setup()` 方法
  - 影响的控制器/敌人：auto_turret_controller、decoy_drone_controller、flare_dispenser_controller、
    repair_beacon_controller、grav_trap_controller、incendiary_canister_controller、
    cryo_canister_controller、radio_support_controller、bomber_enemy、spitter_enemy、spore_caster

### Mark X：玩家升级与怪物经验掉落重做
- 目标：修改经验掉落/升级曲线机制（用户有后续具体描述，待补充）
- 触发时机：用户描述后实现

### Mark L：关卡规模与任务时长 ✅ 已完成
- **场地扩大**：LevelDesert + LevelContaminated 均从 9600×5400 → 19200×10800（LevelTest ~10 倍）
- **任务时间**：所有正式关卡任务统一为 ~600 秒（10 分钟）
  - recon_patrol: 600s 存活 + 60 击杀
  - salvage_run: 80 核心 + 100 击杀（掉率提升至 30%）
  - containment: 600s 存活 + 15 精英击杀
  - extermination: 600s 150 击杀 + 10 精英
  - outpost_defense: 600s 据点保卫
  - high_risk_sweep: 600s 200 击杀 + 25 精英
- **生成参数**：SPAWN_RADIUS 1100-1200、map_center 调整到新地图中心
- **Contaminated 增加 2 个毒雾区**：总共 4 个（四角分布），半径 1000
- **MissionData 显示文本**已同步更新
- LevelTest 保留作为迷你测试场景

### Test Mark（待测试）
- 主武器弹道配件效果
- 机炮目标特定加成
- 阶段9~10 配件与怪物行为
- Roguelike 升级清空流程
- 阶段12 收集物拾取、据点防守、奖励结算、难度缩放
- NPC 对话进度推进（跨存档持久化）
- 配件解锁流程（选取→解锁→CarEditor显示→结算新解锁）
- 结算带出物品系统（能量返还、素材损失比例）
- 四张关卡场景稳定性（LevelTest/LevelDesert/LevelContaminated/LevelBoss 各跑10分钟）
- 配装出击费用系统（费用计算、资源不足禁止出击、扣费正确性）
- 配件预升级系统（Lv1~3 费用递增、卸载重置、局内等级初始化）
- 出击条件系统（条件检查、UI 显示、条件不满足时禁止出击）
- 目标奖励系统（通关奖励 + 次要目标奖励发放正确性）
- LevelBoss Boss 生成与区域触发（进入竞技场→Boss生成→击杀→胜利）
- 章节完成自动推进（通关→章节奖励→NPC 对话解锁→下一章解锁）

### Mark T：科技处废除 ✅ 已完成
- 原有的"科技处"场景（TechScene）和相关逻辑已废除
- 已删除：`Scripts/TechScene.gd`、`Scripts/TechList.gd`、`scenes/Levels/TechScene.tscn`
- 已清理：军营 TechBase 建筑节点、`tech_scene` 导出变量、`tech_upgrades` 存档字段
- `GameManager.tech_upgrades` 已替换为 `GameManager.materials`（素材库）

### Mark B：资源回流与局外成长（后置）
- 目标：让"打完一局回基地"有长期收益和策略价值
- 内容：结算资源统一入账、成长曲线、失败补偿、存档扩展
- 触发时机：任务系统最小闭环跑通后
- **前置已完成**：
  - ✅ 素材类型多样化：scarab_chitin / scrap_metal / bio_sample / spore_sample / acid_gland / energy_core
  - ✅ 不同敌人掉落不同素材（enemy_filter 机制）
  - ✅ 收集物自动记录到 session_materials → 结算带出
  - ✅ SaveData 容错加固（兼容缺失字段的旧存档）

### Mark E：配装系统进阶
- 目标：实现完整的"解锁 → 装备（预制造）→ 出击结算"配装闭环
- 前置：Mark C（带出物品系统提供素材来源）
- 详见策划书 5B

#### E.1 解锁系统 ✅ 已完成
- **配件解锁条件**：在任务中选取过该升级即自动解锁
  - `GameManager.session_acquired_upgrades` 追踪当局获得的所有升级
  - 连接 `GameEvents.ability_upgrade_added` 信号记录
  - 结算时 `_build_settlement()` 扫描 accessory 类型升级并自动加入 `unlocked_parts["配件"]`
- **CarEditor 显示**：
  - 未解锁配件显示 🔒 前缀 + 灰色按钮
  - ListDisplay 描述区域显示解锁条件文本（金色提示）
  - 未解锁配件不允许装备（`equip_part()` 检查）
- **结算画面**：显示新解锁的配件名称（金色高亮 Label）
- **DebugConsole**：`unlock_acc <id>` / `unlock_acc all` 命令
- 武器/装甲解锁条件：怪物素材 + 任务推进（各不相同，具体待定）

#### E.2 装备 / 预制造 ✅ 已完成（阶段16-B，2026-02-19）
- 解锁后的配件/武器/装甲可"装备"
- 装备需花费资源（能量/money、怪物素材等）
- 资源在**出击时结算**而非装备时扣除
- 出击时资源不足 → 提示并禁止出击
- `EquipmentCostData.gd`：装备出击费用表（主武器/配件分 4 个费用层级 T1~T4）
- `GameManager`：`get_total_sortie_cost()`、`can_afford_sortie()`、`deduct_sortie_cost()`
- `MissionMap`：出击费用显示 + 资源余额 + 不足时禁止出击
- `MilitaryCamp`：出击时自动扣除费用

#### E.3 配件预升级 ✅ 已完成（阶段16-D，2026-02-19）
- 装备某配件后可在车辆编辑器中升级至 Lv.1~3
- 费用在出击时结算：Lv2 = +50%金币 +1×素材，Lv3 = +100%金币 +2×素材
- `EquipmentCostData.get_accessory_total_cost()` 计算等级费用
- `calc_total_sortie_cost()` 自动读取 `"配件等级"` 字典
- `ListDisplay` 动态创建预升级控件（+/- 按钮 + 等级标签）
- 卸载配件自动重置等级
- 局内 `upgrade_manager.equip_brought_in_accessories()` 按等级初始化
- Debug 命令：`acclv <id> <lv>`

#### 实现顺序
1. E.1 解锁系统（含 UI 改造） ✅
2. E.2 装备 / 预制造 + 出击资源检查 ✅
3. E.3 配件预升级 ✅

### Mark D：代码健康度清理 ✅ 已完成（2026-02-19）
- 删除孤立场景 `scenes/Levels/Contamination/`、`scenes/Levels/SalvageRun/`（早期原型，无任务路由，有脚本引用错误）
- 修复 4 处 `:=` 违规：`player.gd`、`SaveData.gd`(2x)、`upgrade_screen.gd`
- 清理 `player.gd` 中 7+ 处 debug print、死代码分支（`global_health_*`/`global_crit_rate_*`）、注释动画代码

### Mark C：任务结算与带出物品系统 ✅ 已完成
- 目标：实现完整的"关卡结算 → 带出物品 → 局外资源积累"闭环

#### 已实现内容
**1. 会话追踪**
- `GameManager.session_materials`：记录当局收集的素材（类型 → 数量）
- `GameManager.session_player_died`：标记玩家是否死亡（影响损失比例）
- `GameManager.collect_session_material(type, amount)`：关卡中拾取素材时调用
- `BaseLevel._on_collectible_collected()` 自动调用 `collect_session_material()`

**2. 升级返还能量**
- 公式：`品质基准 × 等级 / max(等级上限, 等级) × 10`
- 品质基准值：白=1, 蓝=3, 紫=8, 红=20
- 通过 `AbilityUpgradeData.get_entry()` 查找升级品质和等级上限

**3. 损失规则**
- 胜利：保留 100%
- 失败 + 玩家存活：损失 10-30%（随机）
- 失败 + 玩家死亡：损失 60-90%（随机）
- 损失比例同时作用于能量和素材

**4. 资源入账**
- 结算后自动写入 `GameManager.materials`
- 能量存为 `materials["pollution_energy"]`
- 素材按类型累加

**5. 结算画面**
- `end_screen.gd` 新增 `show_settlement()` 方法
- 显示：损失描述、污染能量获取、素材列表（含原始/最终数量对比）
- BaseLevel 的 victory/defeat/player_died 三个出口均调用 `show_settlement()`

#### 背景设定（污染能量）
玩家阵营配备污染转换器，可将污染怪物身上提取的"污染能量"转换为可用能量。
集齐一定能量即可进行一次"升级"。但升级在污染转换器过载后（即任务时限结束）会失效，
返还一定数量能量并存入能量池（即局外能量）。

#### 未来扩展
- [x] 目标奖励由关卡脚本管理（可触发 money/素材/解锁/主线推进等多种组合）→ 阶段16-C 已完成
- [ ] 不同关卡可自定义损失比例、免损物品等（当前为全局默认规则）
