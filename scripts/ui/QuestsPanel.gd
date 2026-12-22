class_name QuestsPanel
extends Control
## Окно «Задания»: три на сегодня, три на неделю и сундук недели.

signal closed

var _list: VBoxContainer


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.66)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var v := UIKit.center_panel(self, 660)
	UIKit.ribbon_window(v, Loc.t("QUEST_TITLE"), _close)
	var coins := UIKit.CoinCounter.new(30)
	coins.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(coins)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(600, minf(880.0, get_viewport_rect().size.y - 330.0))
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(scroll)
	UIKit.drag_scroll(scroll)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 10)
	scroll.add_child(_list)
	_refresh()


func _refresh() -> void:
	for c in _list.get_children():
		c.queue_free()
	var q := Quests.state()
	var hours := ceili(TimeGuard.seconds_to_midnight() / 3600.0)
	_header(Loc.t("QUEST_TODAY"), Loc.t("QUEST_NEW_IN", {"n": hours}))
	for i in (q["daily"] as Array).size():
		_row("daily", i, q["daily"][i])
	_header(Loc.t("QUEST_WEEK"), "")
	for i in (q["weekly"] as Array).size():
		_row("weekly", i, q["weekly"][i])
	var chest := UIKit.button("", 26, Quests.chest_ready())
	chest.custom_minimum_size = Vector2(0, 76)
	if int(q.get("chest_week", -1)) == int(q["week"]):
		chest.text = Loc.t("QUEST_CHEST_DONE")
		chest.disabled = true
	elif Quests.chest_ready():
		chest.text = Loc.t("QUEST_CHEST_OPEN")
		chest.pressed.connect(func() -> void:
			var got := Quests.open_chest()
			if got.is_empty():
				return
			AudioManager.play("perfect", -4.0)
			_toast(Loc.t("GIFT_NEW_ITEM", {"name": Catalog.title(Catalog.item(str(got["item"])))}) if got["item"] != "" else Loc.num("+%d" % int(got["coins"])))
			_refresh())
	else:
		chest.text = Loc.t("QUEST_CHEST")
		chest.disabled = true
	_list.add_child(chest)


func _header(title: String, note: String) -> void:
	var h := HBoxContainer.new()
	var t := UIKit.label(title, 30, 900, UIKit.st().ui_title)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(t)
	if note != "":
		h.add_child(UIKit.label(note, 19, 700, Color(UIKit.st().ui_text, 0.65)))
	_list.add_child(h)


func _row(period: String, index: int, e: Dictionary) -> void:
	var gold := Color("ffd34d")
	var info := Quests.info(str(e["id"]))
	var done := Quests.done(e)
	var claimed := bool(e["claimed"])
	var pc := PanelContainer.new()
	var sb := UIKit.panel_style(gold if done and not claimed else Color(UIKit.st().ui_border, 0.4), 16)
	sb.bg_color = Color("3c3025") if done and not claimed else Color("091328")
	sb.content_margin_left = 14
	sb.content_margin_right = 14
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	pc.add_theme_stylebox_override("panel", sb)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 4)
	pc.add_child(col)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 8)
	col.add_child(top)
	var name := UIKit.label(Quests.text(str(e["id"])), 22, 800)
	name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	top.add_child(name)
	top.add_child(UIKit.label(Loc.num("+%d" % int(info.get("reward", 0))), 22, 900, gold if not claimed else Color(1, 1, 1, 0.45)))
	top.add_child(UIKit.Icon.new("check" if claimed else "coin", gold, 28))
	var bar := ProgressBar.new()
	bar.max_value = float(info.get("goal", 1))
	bar.value = float(e["progress"])
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(0, 12)
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(1, 1, 1, 0.12)
	bg.set_corner_radius_all(6)
	var fg := StyleBoxFlat.new()
	fg.bg_color = Color("2fe08a") if done else UIKit.st().ui_accent
	fg.set_corner_radius_all(6)
	bar.add_theme_stylebox_override("background", bg)
	bar.add_theme_stylebox_override("fill", fg)
	col.add_child(bar)
	var bottom := HBoxContainer.new()
	bottom.add_theme_constant_override("separation", 8)
	col.add_child(bottom)
	var prog := UIKit.label(Loc.num("%d / %d" % [int(e["progress"]), int(info.get("goal", 0))]), 18, 700, Color(UIKit.st().ui_text, 0.65))
	prog.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bottom.add_child(prog)
	if done and not claimed:
		var b := _small(Loc.t("QUEST_CLAIM"), true)
		b.pressed.connect(func() -> void:
			if Quests.claim(period, index) > 0:
				AudioManager.play("coin", -4.0)
				AudioManager.play("star", -6.0, 1.2)
				_refresh())
		bottom.add_child(b)
	elif period == "daily" and not done and Quests.reroll_price() > 0:
		var b := _small(Loc.t("QUEST_REROLL", {"n": Quests.reroll_price()}), false)
		b.disabled = SaveManager.coins() < Quests.reroll_price()
		b.pressed.connect(func() -> void:
			if Quests.reroll(index):
				AudioManager.play("ui_tap")
				_refresh())
		bottom.add_child(b)
	if period == "daily" and claimed and not bool(e.get("bonus", false)):
		var reward := Quests.reward(str(e["id"]))
		var offer := Ads.offer_button("quest_bonus", Loc.t("AD_QUEST"), func() -> void:
			e["bonus"] = true
			SaveManager.earn(reward, "ad_quest")
			_refresh.call_deferred(), "quest|%d|%s" % [TimeGuard.today(), e["id"]])
		if offer:
			col.add_child(offer)
	_list.add_child(pc)


func _small(text: String, accent: bool) -> Button:
	var b := UIKit.button(text, 20, accent)
	b.custom_minimum_size = Vector2(240, 56)
	b.mouse_filter = Control.MOUSE_FILTER_PASS
	return b


func _toast(text: String) -> void:
	var l := UIKit.label(text, 30, 900, Color("ffd34d"))
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_constant_override("outline_size", 10)
	l.add_theme_color_override("font_outline_color", Color(0.1, 0.05, 0.0))
	add_child(l)
	l.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	l.custom_minimum_size.x = 600
	l.position.x = (size.x - 600) * 0.5
	var tw := l.create_tween()
	tw.tween_interval(1.6)
	tw.tween_property(l, "modulate:a", 0.0, 0.4)
	tw.tween_callback(l.queue_free)


## Строки «задание выполнено» для экранов итогов.
static func done_rows(v: Container) -> void:
	var seen := {}
	for id in SaveManager.take_new_quests():
		if seen.has(id):
			continue
		seen[id] = true
		var l := UIKit.label(Loc.t("QUEST_DONE_TOAST", {"name": Quests.text(str(id))}), 20, 800, Color("29ffd1"))
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		v.add_child(l)


func _close() -> void:
	closed.emit()
	queue_free()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		_close()
