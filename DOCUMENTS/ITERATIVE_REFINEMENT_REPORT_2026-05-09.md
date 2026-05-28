# RingSurvivor2 10 轮迭代检查与修复报告

日期：2026-05-09
项目：`d:\tools\godot\Projects\RingSurvivor2`
引擎验证：Godot 4.5.1 stable mono headless

## 目标

本轮工作按“检查 subagent + 修复 subagent”的方式进行内部模拟：每轮先基于真实代码定位风险，再对明确问题做最小必要修复。重点关注 Godot 4.x GDScript 解析稳定性、信号连接/断开健壮性、动态 UI 生命周期、空引用保护、关卡/敌人管理器清理、任务与升级系统的逻辑一致性。

## 总体验收结论

- 验收状态：通过初步静态与项目加载验收。
- Godot 加载：`Godot_v4.5.1-stable_mono_win64_console.exe --headless --path ... --quit` 执行通过，退出码为 0。
- 静态检查：项目主要脚本中未再发现 `mini()`、`for i in connections.size()`、`:=` 目标风险项。
- 变更范围：17 个脚本文件。
- 建议：仍需在 Godot 编辑器中人工游玩验收任务地图、存档 UI、升级卡池、沙漠/污染区/Boss 关卡刷怪与 Boss 触发流程。

## 10 轮迭代摘要

### 第 1 轮：基础语法与解析风险

检查发现：部分脚本存在可能导致运行失败或严格解析不稳定的写法。

修复内容：

- 将 `thunder_coil_ability_controller.gd` 中错误的 `mini()` 改为 Godot 内置 `min()`。
- 调整 `MilitaryCamp.gd` 中 HUD 实例化的显式类型声明，避免类型推断风格不一致。
- 修正 `game_events.gd` 中生命值变化信号的参数类型一致性。

### 第 2 轮：CarEditor 动态 UI 生命周期

检查发现：配装界面刷新配件列表时旧按钮只从节点树移除，未释放；多个 UI 节点访问缺少空引用保护。

修复内容：

- `Scripts/CarEditor.gd` 清理动态按钮时使用 `queue_free()`。
- 对车辆/配件选择、费用显示、列表刷新等路径增加空引用保护。
- 减少场景节点缺失时直接崩溃的风险。

### 第 3 轮：SaveUI / LoadUI 动态按钮与存档数据

检查发现：存档/读档界面刷新会重复生成按钮；删除按钮子节点访问有隐式假设；存档时间读取返回值缺少类型保护。

修复内容：

- `Scripts/UI/SaveUI.gd` 与 `Scripts/UI/LoadUI.gd` 刷新前释放旧按钮。
- 增加 UI 容器与模板按钮空检查。
- 删除按钮绑定前检查子节点数量与类型。
- 显示存档时间时验证返回值类型与键存在性。

### 第 4 轮：SaveData 文件读写健壮性

检查发现：`FileAccess.open()` 失败时未检查返回值；存档存在性与时间读取在异常路径可能返回不稳定类型。

修复内容：

- `Scripts/Save/SaveData.gd` 在保存/读取时检查文件句柄。
- `HasSave()` 明确返回 `bool`。
- `get_save_time()` 明确返回 `Dictionary`，无效数据返回空字典。

### 第 5 轮：BaseLevel 关卡信号生命周期

检查发现：关卡基类连接玩家死亡、目标完成、收集事件等信号后缺少退出断开，场景切换后可能残留回调。

修复内容：

- `scenes/Levels/base_level.gd` 追踪玩家 `HealthComponent`。
- 信号连接前使用 `is_connected()` 防重复连接。
- 新增退出清理，安全断开玩家死亡、目标完成和收集事件信号。

### 第 6 轮：升级系统稳定性

检查发现：升级管理器监听 `GameEvents.level_up` 缺少防重连/退出断开；升级界面在场景或升级列表为空时可能报错。

修复内容：

- `scenes/manager/upgrade_manager.gd` 增加信号防重连与退出断开。
- `pick_upgrades()` 在数据库未初始化时安全返回。
- `on_level_up()` 增加升级界面场景和候选升级列表检查。
- `scenes/ui/upgrade_screen.gd` 增加卡片容器、刷新按钮、卡片场景空检查。

### 第 7 轮：MissionMap 任务确认与动态按钮

检查发现：任务地图按钮重建时可能重复累积；确认出击只依赖按钮 `disabled` 状态，缺少二次验证；多个 UI 节点访问缺少保护。

修复内容：

- `scenes/ui/mission_map.gd` 重建目的地按钮前释放旧按钮并清空记录数组。
- 多个按钮信号连接增加防重复连接。
- 新增确认任务前的条件复核，包括解锁、阶段、出击条件和费用。
- 多处 UI 更新增加空引用保护。

### 第 8 轮：组件级生命周期与伤害显示

检查发现：生命组件可能重复发出死亡信号；伤害浮字依赖 `foreground_layer` 一定存在；地形区域释放时可能遗留玩家/敌人地形效果。

修复内容：

- `scenes/component/health_component.gd` 增加死亡状态锁，避免重复死亡 emit 和重复释放。
- `scenes/component/hurtbox_component.gd` 在缺失 `foreground_layer` 时回退到当前场景或自身节点。
- `scenes/component/terrain_zone.gd` 增加信号防重连和退出清理，恢复受影响敌人与玩家地形状态。

### 第 9 轮：EnemyManager 信号与敌人追踪

检查发现：沙漠、污染区、Boss 三个敌人管理器存在相同风险：Timer/难度信号未防重连，退出时未断开；敌人死亡信号可能重复连接；生成敌人时假设 `entities_layer` 一定存在。

修复内容：

- `scenes/Levels/LevelDesert/desert_enemy_manager.gd`
- `scenes/Levels/LevelContaminated/contaminated_enemy_manager.gd`
- `scenes/Levels/LevelBoss/boss_enemy_manager.gd`

具体修复：

- Timer 与竞技场难度信号连接前检查 `is_connected()`。
- 新增 `_exit_tree()` 断开 Timer 与难度信号。
- 敌人场景抽取为空时直接返回或跳过。
- 缺失 `entities_layer` 时回退添加到当前管理器节点，避免空引用崩溃。
- `_track_enemy()` 防止空敌人与重复追踪。
- 死亡信号绑定前检查是否已连接。
- `random_enemy_count` 保持使用 `max(0, value - 1)` 防止负数。

备注：Boss 管理器未在 Boss 死亡后重置 `boss_spawned`，因为现有调用链依赖该标志防止玩家离开/重进 Boss 区域时重复生成 Boss。

### 第 10 轮：回归验证与补漏

检查发现：早先多文件补丁中部分文件没有实际落地，需要按真实 `git diff` 重新核对。

补漏修复：

- `Scripts/UI/ConfirmPanel.gd`：断开信号前检查节点和连接状态。
- `Scripts/MainMenu.gd`：使用 `Transitions.set_next_scene()`，避免手动连接动画完成信号造成重复连接风险。
- `scenes/user_interface.gd`：事件总线信号连接/断开增加连接状态检查。
- 补齐 `hurtbox_component.gd`、`terrain_zone.gd`、`thunder_coil_ability_controller.gd` 的实际落地状态。
- 补齐污染区与 Boss EnemyManager 修复。

验证命令：

- 静态搜索：未发现目标风险项 `mini()`、`for i in connections.size()`、`:=`。
- Godot 加载：Godot 4.5.1 headless 项目加载退出码 0。

## 修改文件清单

- `Scripts/CarEditor.gd`
- `Scripts/MainMenu.gd`
- `Scripts/UI/ConfirmPanel.gd`
- `Scripts/UI/LoadUI.gd`
- `Scripts/UI/SaveUI.gd`
- `Scripts/Save/SaveData.gd`
- `scenes/Levels/base_level.gd`
- `scenes/Levels/LevelBoss/boss_enemy_manager.gd`
- `scenes/Levels/LevelContaminated/contaminated_enemy_manager.gd`
- `scenes/Levels/LevelDesert/desert_enemy_manager.gd`
- `scenes/Levels/MilitaryCamp/MilitaryCamp.gd`
- `scenes/ability/thunder_coil_ability_controller/thunder_coil_ability_controller.gd`
- `scenes/autoload/game_events.gd`
- `scenes/component/health_component.gd`
- `scenes/component/hurtbox_component.gd`
- `scenes/component/terrain_zone.gd`
- `scenes/manager/upgrade_manager.gd`
- `scenes/ui/mission_map.gd`
- `scenes/ui/upgrade_screen.gd`
- `scenes/user_interface.gd`

注：实际 `git status` 中只会列出相对上次提交有差异的文件；若某些文件在前序会话已经保存或被后续状态覆盖，请以当前 `git diff` 为准。

## 验收建议

建议人工按以下路径测试：

1. 主菜单进入营地，确认转场正常。
2. 打开存档/读档界面，重复刷新、保存、删除存档，确认按钮不重复堆积。
3. 进入任务地图，测试未解锁任务、费用不足任务、条件不满足任务和正常任务出击。
4. 进入沙漠任务，观察普通刷怪、精英波、敌人死亡计数。
5. 进入污染区任务，观察污染区刷怪与精英波。
6. 进入 Boss 任务，进入 Boss 区域，确认 Boss 只生成一次，击杀后结算流程正常。
7. 升级时反复刷新升级卡，确认无空列表崩溃。
8. 在有地形区域的关卡中进入/退出地形，确认玩家与敌人速度恢复正常。

## 当前风险与后续建议

- Godot headless 加载只能证明项目可加载，不能替代完整游戏流程测试。
- `TimeCounter.gd` 与 `mine_ability_controller.gd` 仍有局部 Timer 直接连接写法，但它们属于节点初始化场景，当前未判定为必须修复项。
- 建议提交前运行一次 Godot 编辑器内完整 playtest，再执行 `git diff` 审阅全部改动。
