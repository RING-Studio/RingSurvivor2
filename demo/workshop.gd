extends Control
## 车库编辑的是独立草稿。配件位确认后才写回，取消时恢复原配件和预升级等级。
const Kit = preload("res://demo/loadout.gd")
const Mount = preload("res://demo/mount.gd")
const Ammo = preload("res://demo/ammunition.gd")
const ShellProfile = preload("res://scenes/ability/shell_profile.gd")
const Card = preload("res://scenes/ui/ability_upgrade_card.gd")
const TYPE = preload("res://Assets/Fonts/ChillRoundM.ttf")
const GOLD = Color("ffc371")
const PAPER = Color("fff0cb")
const TEAL = Color("87dfcd")
const INK = Color("0a1a23")
const SUB = Color("b4caca")
const LINE = Color("41606a")
const ALERT = Color("ff9676")
signal launch(kit)
signal store_plan(kit)
signal back
var kit := Kit.new()
var fields := {}
var slot := -1
var section := 0
var choice := ""
var rank := 1
var panel: Control
var ui_sound := AudioStreamPlayer.new()


func open(plan: Variant) -> void:
	kit.restore(plan)
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(ui_sound)
	ui_sound.stream = preload("res://Assets/audio/click2.ogg")
	ui_sound.volume_db = -12
	_refresh("launch")


func _draw() -> void:
	draw_rect(Rect2(0,0,1920,1080), INK)
	draw_rect(Rect2(0,0,1920,130), Color("102530"))
	draw_rect(Rect2(0,130,1920,3), Color("ad8155"))
	draw_rect(Rect2(0,939,1920,141), Color("112731"))
	draw_rect(Rect2(0,939,1920,2), LINE)
	draw_rect(Rect2(55,179,716,438), Color("132f39"))
	for x in range(56, 770, 34):
		draw_line(Vector2(x,179), Vector2(x,617), Color("20414a"))
	for y in range(179,618,34):
		draw_line(Vector2(56,y), Vector2(770,y), Color("20414a"))
	for y in [179,617]:
		for x in range(55,771,17):
			var h := 12 if (x-55)%85 == 0 else 5
			draw_line(Vector2(x,y), Vector2(x,y + (h if y == 179 else -h)), Color("50787e"), 2)
	for x in [55,771]:
		for y in [179,617]:
			draw_polyline(PackedVector2Array([Vector2(x,y+sign(400-y)*24), Vector2(x,y), Vector2(x+sign(410-x)*24,y)]), TEAL, 3)
	draw_line(Vector2(817,170), Vector2(817,899), Color("35515b"), 2)
	for i in 8:
		draw_line(Vector2(60+i*16,122), Vector2(82+i*16,99), GOLD, 7)


func _text(value: String, x: int, y: int, pts: int, color := PAPER) -> Label:
	var label := Label.new()
	label.add_theme_font_override("font", TYPE)
	label.add_theme_font_size_override("font_size", pts)
	label.add_theme_color_override("font_color", color)
	label.text = value
	label.position = Vector2(x, y)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(label)
	return label


func _button(id: String, title: String, x: int, y: int, w: int, h: int, action: Callable, on := false, disabled := false, pts := 27) -> Button:
	var b := Button.new()
	panel.add_child(b)
	b.clip_text = true
	b.name = id
	fields[id] = b
	b.text = title
	b.disabled = disabled
	b.focus_mode = FOCUS_NONE if disabled else FOCUS_ALL
	b.mouse_default_cursor_shape = CURSOR_FORBIDDEN if disabled else CURSOR_POINTING_HAND
	b.add_theme_font_override("font", TYPE)
	b.add_theme_font_size_override("font_size", pts)
	for state in ["normal", "pressed", "hover", "disabled", "focus", "hover_pressed"]:
		var box := StyleBoxFlat.new()
		box.set_content_margin_all(0)
		var strong: bool = on or state == "pressed"
		box.bg_color = GOLD if strong else Color("1b3541")
		box.border_color = Color("ffda96") if strong else LINE
		box.set_border_width_all(2)
		if state == "hover":
			box.bg_color = Color("ffdc9e") if on else Color("305361")
			box.border_color = TEAL
		if state == "disabled":
			box.bg_color = Color("11232d")
			box.border_color = Color("253e47")
		if state == "focus":
			box.bg_color = Color.TRANSPARENT
			box.border_color = TEAL
			box.set_border_width_all(3)
			box.set_expand_margin_all(4)
		b.add_theme_stylebox_override(state, box)
		var tint := Color("739096") if state == "disabled" else (INK if strong else PAPER)
		b.add_theme_color_override("font_color" if state == "normal" else "font_%s_color" % state, tint)
	b.position = Vector2(x,y)
	b.size = Vector2(w,h)
	if disabled:
		b.modulate = Color(0.80,0.89,0.92,0.62)
		if id.begins_with("gun") or id.begins_with("armor"):
			b.tooltip_text = "改进公务车只能使用机炮，无法加装装甲" if kit.hull == 0 else "履带坦克不能使用轻型材料"
			b.draw.connect(func():
				# 斜纹与低对比底色区分禁用态，名称保留可读性。
				for n in 3:
					var start := Vector2(w-42+n*9,h-9)
					b.draw_line(start,start+Vector2(10,-13),SUB,3.0,true))
	b.pressed.connect(func():
		ui_sound.play()
		action.call())
	return b


func _item_icon(b: Button, id: String) -> void:
	b.icon = AbilityUpgradeData.get_icon(id)
	b.expand_icon = true
	b.add_theme_constant_override("icon_max_width", 61)
	b.add_theme_constant_override("h_separation", 15)
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	for style in ["normal", "hover", "pressed", "disabled", "focus"]:
		b.get_theme_stylebox(style).content_margin_left = 12


func _refresh(focus: String) -> void:
	if panel:
		panel.hide()
		panel.queue_free()
	fields.clear()
	panel = Control.new()
	add_child(panel)
	panel.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_text("车辆工坊", 54, 23, 53)
	_text("水源镇  /  试泵巡逻   10:00", 323, 46, 26, TEAL)
	_text("快速装车", 724, 47, 25, SUB)
	for i in Kit.PRESETS.size():
		_button("preset%d" % i, Kit.PRESETS[i][0], 856+i*255, 32, 237, 66, _preset.bind(i), false, slot != -1)
	_preview()
	if slot < 0:
		_equipment()
	else:
		_catalog()
	_footer()
	var next: Button = fields.get(focus)
	if not next or next.disabled:
		next = fields.get("cancel" if slot >= 0 else "back")
	next.grab_focus()


func _preview() -> void:
	var stats := kit.stats()
	var model := JsonManager.get_category_by_id("车辆类型", Kit.HULLS[kit.hull])
	var gun := JsonManager.get_category_by_id("主武器类型", Kit.GUNS[kit.gun])
	_text(model.Name + "    /    " + gun.Name, 86, 201, 30, PAPER)
	_text("%s 吨" % ("%.1f" % (stats.mass_kg / 1000.0)).trim_suffix(".0"), 614, 203, 26, TEAL)
	var rig := Node2D.new()
	rig.position = Vector2(400 if kit.gun != 1 else 365,399)
	rig.scale = Vector2.ONE * (6.1 if kit.gun != 1 else 5.4)
	panel.add_child(rig)
	var body := Sprite2D.new()
	rig.add_child(body)
	var mount := Mount.new()
	rig.add_child(mount)
	mount.assemble(body, kit.hull, kit.gun, false)
	_text(Kit.TRAITS[kit.hull], 86, 554, 26, TEAL)
	_text("车体耐久", 62, 634, 23, SUB)
	_text("装甲厚度", 255, 634, 23, SUB)
	_text("覆甲率", 454, 634, 23, SUB)
	_text("车体转向", 626, 634, 23, SUB)
	_text(str(stats.hp), 62, 666, 38)
	_text("%d mm" % stats.armor_mm, 255, 666, 36)
	_text("%d%%" % roundi(stats.coverage * 100), 454, 666, 36)
	_text("%d°/s" % stats.turn, 626, 666, 36)
	var low: int = stats.river_alternate if kit.amphibious else stats.river_speed
	var high: int = stats.river_speed if kit.amphibious else stats.river_alternate
	var short := not kit.amphibious and kit.total() + Kit.AMPHIBIOUS_COST > Kit.BUDGET
	var title := "拆下两栖套件" if kit.amphibious else "两栖化改装"
	var fit := _button("amphibious", title, 60, 730, 233, 61, _toggle_amphibious, kit.amphibious, slot >= 0 or short, 26)
	fit.tooltip_text = "两栖化不占配件位，抵消 65% 涉水损速。拆下可退回配件能量。"
	var fee := "%d 能量" % Kit.AMPHIBIOUS_COST
	_text("配额不足" if short else ("已装   " if kit.amphibious else "") + fee, 317, 745, 23, ALERT if short else SUB)
	_text("涉水   %d → %d km/h" % [low,high], 523, 742, 26, TEAL)
	_text("地形极速    km/h", 60, 808, 23, TEAL)
	for i in 5:
		var speed: int = stats[["road_speed","speed","sand_speed","mud_speed","river_speed"][i]]
		var x := 62 + i*148
		_text(["公路","沙地","松沙","淤泥","涉水"][i], x, 855, 24, SUB)
		_text(str(speed), x+71, 846, 35, PAPER)
		var bar := ColorRect.new()
		bar.color = Color("294855")
		bar.position = Vector2(x,901)
		bar.size = Vector2(116,9)
		panel.add_child(bar)
		var fill := ColorRect.new()
		fill.color = GOLD if i == 0 else (Color("83e2ef") if i == 4 else TEAL)
		fill.size = Vector2(minf(speed * 3.2,116),9)
		bar.add_child(fill)


func _toggle_amphibious() -> void:
	if slot < 0 and (kit.amphibious or kit.total() + Kit.AMPHIBIOUS_COST <= Kit.BUDGET):
		kit.amphibious = not kit.amphibious
		_refresh("amphibious")

func _equipment() -> void:
	_text("01    底盘", 856, 148, 27, TEAL)
	var speed := Mount.traverse_deg(kit.hull,kit.gun,kit.armor) * (1.0 + float(kit.bonuses.get("traverse",0.0)))
	var sweep: float = 180.0 / speed + Mount.RAMP[kit.gun] * (0.5 + 0.5 / 1.5)
	_text("炮塔转速   %d°/s      ·      半圈约   %.2f 秒" % [roundi(speed),sweep], 1310, 151, 24, GOLD)
	for i in 4:
		var hull := JsonManager.get_category_by_id("车辆类型", Kit.HULLS[i])
		_button("hull%d" % i, hull.Name, 856+i*255, 193, 237, 61, _equip.bind("hull",i), kit.hull == i)
	var gun := JsonManager.get_category_by_id("主武器类型", Kit.GUNS[kit.gun])
	var shell := ShellProfile.get_profile(kit.gun,kit.shell)
	var rpm := roundi(gun.FireRatePerMinute * (1.0 + float(kit.bonuses.get("reload",0.0))))
	_text("02    主炮", 856, 270, 27, TEAL)
	_text("伤害  %d     穿深  %d mm     射速  %d 发/分     射程  %.1f m" % [shell.damage, shell.depth + kit.bonuses.get("depth",0), rpm, shell.reach],1114,274,23,GOLD)
	for i in 4:
		var label: String = JsonManager.get_category_by_id("主武器类型", Kit.GUNS[i]).Name
		_button("gun%d" % i, label, 856+i*255, 314, 237, 61, _equip.bind("gun",i), kit.gun == i, kit.hull == 0 and i != 0)
	_text("03    弹药箱",856,391,27,TEAL)
	var hint: String = shell.hint
	if shell.radius > 0.0:
		hint += "  ·  半径 %s m" % shell.radius
	_text(hint,1075,395,23,PAPER)
	_text("高阶弹随局内等级解锁",1616,395,21,SUB)
	for i in Ammo.BOX[kit.gun].size():
		var id: String = Ammo.BOX[kit.gun][i]
		var title: String = Ammo.CODES[id] + "   " + Ammo.name_for(kit.gun,id) if i < 2 else "%d级   %s" % [Ammo.RANK[i],Ammo.CODES[id]]
		var b := _button("round_"+id,title,856+i*255,437,237,57,_set_round.bind(id),kit.shell == id,i>=2,24)
		b.tooltip_text = Ammo.name_for(kit.gun,id) + "   /   " + ShellProfile.get_profile(kit.gun,id).hint
	if Ammo.BOX[kit.gun].size() == 3:
		_text("Q    局内切换",1673,451,23,TEAL)
	_text("04    装甲", 856, 512, 27, TEAL)
	var notes := ["取消装甲，减重 20%  ·  提速但无防护", "穿深大于甲厚会击穿，未穿仍会伤及裸露部位", "厚度 ×1.5，增重 20%  ·  起步和转向变慢"]
	if kit.hull == 3 and kit.armor == 2:
		notes[2] = "重型工程底盘    ·    甲厚 ×1.5    ·    炮塔转速降低 22%"
	_text("公务车无法加装装甲" if kit.hull == 0 else notes[kit.armor], 1083, 516, 23, SUB)
	for i in 3:
		var label: String = JsonManager.get_category_by_id("装甲类型", Kit.ARMORS[i]).Name
		_button("armor%d" % i, label, 856+i*340, 559, 322, 61, _equip.bind("armor",i), kit.hull != 0 and kit.armor == i, kit.hull == 0 or (kit.hull == 3 and i == 0))
	_text("05    随车配件   %d / 4" % (4-kit.slots.count("")), 856, 655, 27, TEAL)
	_text("点击装配或预升级    /    局内可继续强化", 1371, 661, 23, SUB)
	for i in 4:
		var id: String = kit.slots[i]
		var label := "＋     加装配件    %02d" % (i+1)
		if id != "":
			label = "%s    Lv.%d      %d" % [AbilityUpgradeData.get_entry(id).name, kit.levels[i], Kit.price(id,kit.levels[i])]
		var b := _button("slot%d" % i, label, 856+(i%2)*510, 722+(i/2)*96, 492, 82, _edit.bind(i), false, false, 25)
		if id != "":
			_item_icon(b,id)


func _footer() -> void:
	if slot >= 0:
		_button("cancel", "取消    Esc", 57, 970, 218, 77, cancel)
		_button("uninstall", "卸下配件", 300, 970, 213, 77, _install.bind("",1), false, kit.slots[slot] == "")
	else:
		_button("back", "取消    Esc", 57, 970, 205, 77, cancel)
		_button("save", "保存图纸并回营", 284, 970, 288, 77, func(): store_plan.emit(kit))
		_text("Q   战斗换弹",609,994,24,TEAL)
	var fee := kit.total()
	if slot >= 0:
		fee += Kit.price(choice,rank) - Kit.price(kit.slots[slot],kit.levels[slot])
	var over := fee > Kit.BUDGET
	_text("配件能量     %d  /  %d" % [fee,Kit.BUDGET], 856, 962, 31, ALERT if over else GOLD)
	_text("超出 %d，降低等级或卸下配件" % (fee-Kit.BUDGET) if over else "每次出击重新配给，底盘、装甲与主炮免费", 856, 1012, 22, SUB)
	if slot < 0:
		_button("launch", "保存并选关      空格", 1465, 965, 393, 85, start, true, over, 31)
	else:
		var taken: bool = kit.slots.has(choice) and choice != kit.slots[slot]
		_button("apply", "其他槽位已装" if taken else "确认装配", 1465, 965, 393, 85, _install.bind(choice,rank), true, taken or over, 31)


func _catalog() -> void:
	_text("配件位    %02d" % (slot+1), 856, 162, 31, TEAL)
	_text("选择配件后，可在下方调整初始等级。", 1370, 168, 24, SUB)
	for i in 4:
		_button("tab%d" % i, Kit.SECTIONS[i], 856+255*i, 221, 237, 60, _browse.bind(i), section == i, false, 25)
	for i in Kit.PARTS[section].size():
		var id: String = Kit.PARTS[section][i]
		var taken: bool = id in kit.slots and id != kit.slots[slot]
		var text := "%s     %s" % [AbilityUpgradeData.get_entry(id).name, "已装" if taken else str(Kit.price(id,1))]
		var step := 59 if Kit.PARTS[section].size() > 10 else 72
		var b := _button(id, text, 856+(i%2)*510, 301+(i/2)*step, 492, step-9, _select.bind(id), id == choice and not taken, taken, 24)
		_item_icon(b,id)
		if not taken and Kit.price(id,1) + kit.total() - Kit.price(kit.slots[slot],kit.levels[slot]) > Kit.BUDGET:
			b.modulate = Color(0.92,0.78,0.73,0.76)
			b.tooltip_text = "当前配额不足，可查看详情或先卸下其他配件"
	var entry: Dictionary = AbilityUpgradeData.get_entry(choice)
	_text(entry.name + "    /    %d 能量" % Kit.price(choice,rank), 856, 677, 28, GOLD)
	var cap := Kit.max_level(choice)
	_button("minus", "−", 1504, 665, 66, 59, _adjust.bind(-1), false, rank <= 1, 32)
	_text("Lv.%d  /  %d" % [rank,cap], 1594, 676, 26, PAPER)
	_button("plus", "＋", 1790, 665, 66, 59, _adjust.bind(1), false, rank >= cap, 30)
	var formatter := Card.new()
	formatter.workshop_preview = true
	var description: String = formatter._process_description_placeholders(entry.description,choice,rank)
	formatter.free()
	var info := RichTextLabel.new()
	info.add_theme_font_override("normal_font",TYPE)
	info.add_theme_font_size_override("normal_font_size",24)
	info.add_theme_color_override("default_color", PAPER)
	info.bbcode_enabled = true
	info.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
	info.text = description.replace("\n", "      ")
	info.position = Vector2(856,745)
	info.size = Vector2(994,100)
	panel.add_child(info)
	var extras := PackedStringArray()
	for e in AbilityUpgradeData.entries:
		if e.get("exclusive_for") == choice:
			extras.append(e.name)
	_text("局内专属    " + "   /   ".join(extras) if extras.size() else "局内可抽取此配件的后续等级" if entry.max_level > rank else "装配后立即生效", 856, 861, 24, TEAL)


func _preset(index: int) -> void:
	kit.preset(index)
	_refresh("preset%d" % index)


func _equip(field: String, index: int) -> void:
	if field == "hull":
		kit.select_hull(index)
	elif field == "gun":
		kit.select_gun(index)
	else:
		kit.set(field, index)
	_refresh(field + str(index))


func _set_round(id: String) -> void:
	kit.shell = id
	_refresh("round_"+id)


func _edit(index: int) -> void:
	slot = index
	choice = kit.slots[slot]
	if choice == "":
		_browse(0)
	else:
		section = Kit.category(choice)
		_select(choice)


func _browse(index: int) -> void:
	section = index
	for id in Kit.PARTS[index]:
		if id not in kit.slots or id == kit.slots[slot]:
			choice = id
			break
	rank = kit.levels[slot] if choice == kit.slots[slot] else 1
	_refresh("tab%d" % section)


func _select(id: String) -> void:
	choice = id
	rank = kit.levels[slot] if choice == kit.slots[slot] else 1
	_refresh(id)


func _adjust(step: int) -> void:
	rank = clampi(rank+step, 1, Kit.max_level(choice))
	_refresh("plus" if (step > 0 and rank < Kit.max_level(choice)) or rank == 1 else "minus")


func _install(id: String, lvl: int) -> void:
	kit.slots[slot] = id
	kit.levels[slot] = lvl
	cancel()


func cancel() -> void:
	if slot < 0:
		back.emit()
	else:
		var last := slot
		slot = -1
		_refresh("slot%d" % last)


func start() -> void:
	if slot < 0 and kit.total() <= Kit.BUDGET:
		launch.emit(kit)
