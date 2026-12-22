class_name ProfilePanel
extends Control
## Окно «Профиль»: шар игрока в купленной рамке, уровень, числа и прогресс миров. Только данные
## этого устройства: входа в аккаунт и сети нет.

signal closed

var _pages: Array[VBoxContainer] = []
var _tabs: Array[Button] = []


## Портрет: надетый шар и рамка «Поделиться».
class Portrait extends Control:
	func _init() -> void:
		custom_minimum_size = Vector2(150, 188)

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		var skin := Catalog.item(SaveManager.current_skin())
		draw_rect(r, Color("0a1430"))
		draw_texture_rect(Magnetism.glow_texture(), r.grow(-4), false, Color(skin["glow_c"], 0.35))
		ShopTile.art(self, skin, r.get_center(), 0.86, 0.6)
		var frame := Cosmetics.look("frame")
		if frame.is_empty():
			draw_rect(r, UIKit.st().ui_accent, false, 3.0)
		else:
			FrameFx.paint(self, r, frame)


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.66)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var v := UIKit.center_panel(self, 660)
	UIKit.ribbon_window(v, Loc.t("PROFILE_TITLE"), _close)
	v.custom_minimum_size.x = 600
	v.add_theme_constant_override("separation", 14)
	_head(v)
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 12)
	v.add_child(tabs)
	# обе вкладки лежат друг на друге: высота окна при переключении не прыгает
	var pages := MarginContainer.new()
	v.add_child(pages)
	for i in 2:
		var page := VBoxContainer.new()
		page.add_theme_constant_override("separation", 12)
		pages.add_child(page)
		_pages.append(page)
		var b := UIKit.pill(Loc.t(["PROFILE_TAB_RECORDS", "PROFILE_WORLDS"][i]), 24, UIKit.PILL_OFF)
		b.custom_minimum_size = Vector2(0, 62)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		UIKit.fit_text(b, 14)
		b.pressed.connect(func() -> void:
			AudioManager.play("ui_tap", -4.0)
			_open(i))
		tabs.add_child(b)
		_tabs.append(b)
	var box := _pages[0]
	var d := SaveManager.data
	var ach := Achievements.all()
	var g := GridContainer.new()
	g.columns = 2
	g.add_theme_constant_override("h_separation", 12)
	g.add_theme_constant_override("v_separation", 12)
	box.add_child(g)
	_tile(g, "check", Loc.t("PROFILE_WINS"), str(int(d["stats"].get("wins", 0))), Color("2fe08a"))
	_tile(g, "star", Loc.t("PROFILE_PERFECT"), str(int(d["stats"].get("perfect_runs", 0))), Color("ffd34d"))
	_tile(g, "crown", Loc.t("PROFILE_INFINITE"), Loc.t("HUD_METERS", {"n": int(d["infinite"]["best_m"])}), Color("36d5ff"))
	_tile(g, "speed", Loc.t("PROFILE_WEEKLY"), Loc.t("HUD_METERS", {"n": int(WeeklyRun.state()["best_m"])}), Color("ff8a1f"))
	_tile(g, "coin", Loc.t("PROFILE_COINS"), str(int(d["stats"].get("coins_earned", 0))), Color("ffc535"))
	_tile(g, "ball", Loc.t("PROFILE_ITEMS"), "%d / %d" % [PlayerProfile.items_owned(), PlayerProfile.items_total()], Color("b46bff"))
	_wide(box, Loc.t("PROFILE_ACH"), (d["achievements"] as Dictionary).size(), ach.size(), Color("ffd34d"), "")
	box = _pages[1]
	for id in Catalog.WORLDS:
		if id == "any":
			continue
		var w := PlayerProfile.world(id)
		_wide(box, Loc.t("WORLD_" + id), w["done"], w["total"], Catalog.item("set_" + {"classic": "neon", "scifi": "quantum", "popart": "comic", "artdeco": "golden", "brick": "factory"}[id])["glow_c"],
				"%d / %d" % [w["stars"], w["stars_max"]])
	var note := UIKit.label(Loc.t("PROFILE_LOCAL"), 19, 600, Color(UIKit.st().ui_text, 0.65))
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(note)
	_open(1 if "--qa-profile=worlds" in OS.get_cmdline_user_args() else 0)


## Показать вкладку: 0 — рекорды, 1 — миры.
func _open(i: int) -> void:
	for k in 2:
		_pages[k].modulate.a = 1.0 if k == i else 0.0
		_pages[k].process_mode = Node.PROCESS_MODE_INHERIT if k == i else Node.PROCESS_MODE_DISABLED
		UIKit.paint_pill(_tabs[k], UIKit.PILL_ON if k == i else UIKit.PILL_OFF)


func _head(box: VBoxContainer) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 20)
	box.add_child(row)
	row.add_child(Portrait.new())
	var col := VBoxContainer.new()
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 8)
	row.add_child(col)
	var lv := PlayerProfile.level()
	var t := UIKit.label(Loc.t("PROFILE_LEVEL", {"n": lv["level"]}), 44, 900)
	UIKit.fit_text(t, 20)
	col.add_child(t)
	col.add_child(_bar(lv["xp"] - lv["from"], lv["to"] - lv["from"], UIKit.st().ui_accent))
	var x := UIKit.label(Loc.t("PROFILE_XP", {"n": lv["xp"], "next": lv["to"]}), 21, 700, Color(UIKit.st().ui_text, 0.75))
	UIKit.fit_text(x)
	col.add_child(x)


func _bar(value: float, top: float, col: Color) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.max_value = maxf(1.0, top)
	bar.value = value
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(0, 16)
	bar.mouse_filter = Control.MOUSE_FILTER_PASS
	for q in [["background", Color(1, 1, 1, 0.12)], ["fill", col]]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = q[1]
		sb.set_corner_radius_all(8)
		sb.anti_aliasing = true
		bar.add_theme_stylebox_override(q[0], sb)
	return bar


func _card(parent: Container, col: Color) -> VBoxContainer:
	var pc := PanelContainer.new()
	var sb := UIKit.panel_style(Color(col, 0.5), 18)
	sb.bg_color = Color("0b1733")
	sb.set_content_margin_all(12)
	pc.add_theme_stylebox_override("panel", sb)
	pc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pc.mouse_filter = Control.MOUSE_FILTER_PASS
	parent.add_child(pc)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	pc.add_child(v)
	return v


func _tile(parent: Container, icon: String, title: String, value: String, col: Color) -> void:
	var v := _card(parent, col)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	v.add_child(h)
	h.add_child(UIKit.Icon.new(icon, col, 28))
	var a := UIKit.label(title, 20, 700, Color(1, 1, 1, 0.75))
	a.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UIKit.fit_text(a, 11)
	h.add_child(a)
	var b := UIKit.label(Loc.num(value), 34, 900)
	UIKit.fit_text(b, 16)
	v.add_child(b)


## Строка с полосой: достижения или мир (справа — звёзды мира).
func _wide(parent: Container, title: String, have: int, total: int, col: Color, stars: String) -> void:
	var v := _card(parent, col)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	v.add_child(h)
	var a := UIKit.label(title, 23, 800)
	a.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UIKit.fit_text(a, 12)
	h.add_child(a)
	h.add_child(UIKit.label(Loc.num("%d / %d" % [have, total]), 21, 800, Color(1, 1, 1, 0.85)))
	if stars != "":
		h.add_child(UIKit.Icon.new("star", Color("ffd34d"), 24))
		h.add_child(UIKit.label(Loc.num(stars), 21, 800, Color("ffd34d")))
	v.add_child(_bar(have, total, col))


func _close() -> void:
	closed.emit()
	queue_free()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		_close()
