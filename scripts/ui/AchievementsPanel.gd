class_name AchievementsPanel
extends Control
## Список достижений: значок, название, условие, прогресс и награда. Открытые — золотые.

signal closed


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.6)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var v := UIKit.center_panel(self, 640)
	var got: Dictionary = SaveManager.data.get("achievements", {})
	var list := Achievements.all()
	var title := UIKit.label(Loc.t("ACH_TITLE") + "  %d/%d" % [got.size(), list.size()], 40, 900, UIKit.st().ui_title)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UIKit.fit_text(title)
	v.add_child(title)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(0, 820)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(scroll)
	UIKit.drag_scroll(scroll)
	var rows := VBoxContainer.new()
	rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rows.add_theme_constant_override("separation", 8)
	scroll.add_child(rows)
	for a in list:
		rows.add_child(_row(a, got.has(str(a["id"]))))
	var back := UIKit.button(Loc.t("BTN_DONE"), 30, true)
	back.custom_minimum_size = Vector2(0, 80)
	back.pressed.connect(func() -> void:
		closed.emit()
		queue_free())
	v.add_child(back)


func _row(a: Dictionary, done: bool) -> Control:
	var gold := Color("ffd34d")
	var pc := PanelContainer.new()
	var sb := UIKit.panel_style(gold if done else Color(UIKit.st().ui_border, 0.4), 16)
	sb.bg_color = Color(0.12, 0.09, 0.02, 0.85) if done else Color(0, 0, 0, 0.3)
	sb.content_margin_left = 12
	sb.content_margin_right = 12
	sb.content_margin_top = 6
	sb.content_margin_bottom = 6
	pc.add_theme_stylebox_override("panel", sb)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	pc.add_child(h)
	h.add_child(UIKit.Icon.new(str(a.get("icon", "star")), gold if done else Color(1, 1, 1, 0.35), 48))
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 0)
	h.add_child(col)
	col.add_child(UIKit.label(Achievements.title(a), 24, 900, gold if done else UIKit.st().ui_text))
	var d := UIKit.label(Achievements.desc(a), 18, 600, Color(UIKit.st().ui_text, 0.7))
	d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(d)
	if not done:
		var cur := mini(Achievements.stat(SaveManager.data, str(a["stat"])), int(a["goal"]))
		var bar := ProgressBar.new()
		bar.max_value = float(a["goal"])
		bar.value = float(cur)
		bar.show_percentage = false
		bar.custom_minimum_size = Vector2(0, 10)
		var bg := StyleBoxFlat.new()
		bg.bg_color = Color(1, 1, 1, 0.12)
		bg.set_corner_radius_all(5)
		var fg := StyleBoxFlat.new()
		fg.bg_color = UIKit.st().ui_accent
		fg.set_corner_radius_all(5)
		bar.add_theme_stylebox_override("background", bg)
		bar.add_theme_stylebox_override("fill", fg)
		col.add_child(bar)
		col.add_child(UIKit.label(Loc.num("%d / %d" % [cur, int(a["goal"])]), 16, 700, Color(UIKit.st().ui_text, 0.6)))
	var rw := HBoxContainer.new()
	rw.add_theme_constant_override("separation", 4)
	rw.add_child(UIKit.label(Loc.num("+%d" % int(a.get("reward", 0))), 22, 900, gold if not done else Color(1, 1, 1, 0.5)))
	rw.add_child(UIKit.Icon.new("check" if done else "coin", gold, 28))
	h.add_child(rw)
	return pc
