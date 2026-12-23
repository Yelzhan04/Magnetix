class_name SettingsPanel
extends Control
## Настройки: громкость звуков и музыки (выкл и три ступени), вибрация, «Меньше движения», счётчик FPS («Вкл/Выкл»), качество графики, язык, документы.
## Используется в паузе и в главном меню. Всё сохраняется сразу (SaveManager).

signal closed

const QUALITY := ["auto", "high", "medium", "low"]

var _quality := {}   # качество → кнопка


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color("030a1ae0")
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var v := UIKit.center_panel(self, 600)
	UIKit.ribbon_window(v, Loc.t("SET_TITLE"), close)
	_volume_row(v, "sound", Loc.t("SET_SOUND"), AudioManager.SOUND_BUSES, func() -> void: AudioManager.play("coin", -6.0))
	_volume_row(v, "music", Loc.t("SET_MUSIC"), AudioManager.MUSIC_BUSES)
	_toggle_row(v, "vibration", Loc.t("SET_VIBRATION"), bool(SaveManager.get_setting("vibration", true)), func(on: bool) -> void:
		SaveManager.set_setting("vibration", on)
		AudioManager.vibrate(30))
	_toggle_row(v, "motion", Loc.t("SET_REDUCE_MOTION"), Stage3D.reduce_motion or bool(SaveManager.get_setting("reduce_motion", false)), Stage3D.set_reduce_motion)
	_toggle_row(v, "fps", Loc.t("SET_FPS"), PerfProbe.overlay_on, func(on: bool) -> void:
		SaveManager.set_setting("fps_overlay", on)
		PerfProbe.set_overlay(on))

	_heading(v, Loc.t("SET_GFX"))
	var seg := HBoxContainer.new()
	seg.add_theme_constant_override("separation", 10)
	v.add_child(seg)
	for q: String in QUALITY:
		var b := UIKit.pill(Loc.t("SET_GFX_" + q.to_upper()), 24, UIKit.PILL_OFF)
		b.custom_minimum_size = Vector2(0, 68)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		UIKit.fit_text(b)
		b.pressed.connect(_set_quality.bind(q))
		seg.add_child(b)
		_quality[q] = b
	_paint_quality()

	# Язык и документы
	var gap := Control.new()
	gap.custom_minimum_size.y = 4
	v.add_child(gap)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	v.add_child(row)
	_nav_button(row, "Language", "globe", Loc.info(Loc.lang())["name"], open_language)
	_nav_button(row, "Legal", "doc", Loc.t("SET_LEGAL"), func() -> void: add_child(LegalCenter.new()))
	var again := UIKit.button(Loc.t("SET_REPLAY_TUTORIAL"), 24)
	again.custom_minimum_size = Vector2(0, 70)
	UIKit.fit_text(again)
	again.pressed.connect(func() -> void:
		MechanicIntro.reset_all()
		again.text = Loc.t("SET_REPLAY_DONE")
		again.disabled = true)
	v.add_child(again)


func close() -> void:
	closed.emit()
	queue_free()


func open_language() -> void:
	add_child(LanguagePanel.new())


func _nav_button(row: Container, node_name: String, icon: String, text: String, cb: Callable) -> void:
	var b := UIKit.button(text, 24)
	b.name = node_name
	b.custom_minimum_size = Vector2(0, 76)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for sname in ["normal", "hover", "pressed"]:   # место под значок
		var sb := b.get_theme_stylebox(sname).duplicate() as StyleBox
		sb.content_margin_left = 12.0 if Loc.is_rtl() else 62.0
		sb.content_margin_right = 62.0 if Loc.is_rtl() else 12.0
		b.add_theme_stylebox_override(sname, sb)
	var ic := UIKit.Icon.new(icon, UIKit.st().ui_accent, 40)
	b.add_child(ic.pin(Vector2(14, -1)))
	b.pressed.connect(cb)
	row.add_child(b)


## Язык сменили: экран перестраивается целиком, а игрок остаётся в том же окне выбора языка.
## Экраны меню вызывают это в начале _ready и подписываются на смену языка.
static var _reopen := false

static func follow_language(screen: Node) -> void:
	var on_change := func() -> void:
		_reopen = screen.find_children("*", "SettingsPanel", true, false).size() > 0
		if screen.is_inside_tree():
			screen.get_tree().reload_current_scene.call_deferred()
	Loc.bus.changed.connect(on_change, CONNECT_ONE_SHOT)
	screen.tree_exiting.connect(func() -> void:
		if Loc.bus.changed.is_connected(on_change):
			Loc.bus.changed.disconnect(on_change))
	if _reopen:
		_reopen = false
		show_with_language(screen)


static func show_with_language(parent: Node) -> void:
	var p := SettingsPanel.new()
	parent.add_child.call_deferred(p)
	p.ready.connect(p.open_language)


func _set_quality(q: String) -> void:
	SaveManager.set_setting("quality", q)
	if q == "auto":
		SaveManager.set_setting("auto_level", Stage3D.default_auto_level())
		Stage3D._session_level = -1
		Stage3D._stepped_down = false
		Stage3D._stepped_up = false
	_paint_quality()


func _paint_quality() -> void:
	var cur := str(SaveManager.get_setting("quality", SaveManager.default_quality()))
	if not _quality.has(cur):
		cur = "auto"
	for q: String in _quality:
		UIKit.paint_pill(_quality[q], Color("2c8df0") if q == cur else UIKit.PILL_OFF)


func _heading(v: VBoxContainer, text: String) -> void:
	var l := UIKit.label(text, 26, 800)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(l)


## Начало строки настройки: значок и название. Кнопки справа добавляет вызывающий.
func _row(v: VBoxContainer, icon: String, title: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	v.add_child(row)
	var ic := UIKit.Icon.new(icon, UIKit.st().ui_accent, 50)
	ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(ic)
	var l := UIKit.label(title, 28, 700)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.size_flags_vertical = Control.SIZE_FILL
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	UIKit.fit_text(l)
	row.add_child(l)
	return row


## Громкость ступенями: «выкл», тихо, средне, громко. Нажатие сразу слышно и сохраняется.
func _volume_row(v: VBoxContainer, icon: String, title: String, buses: Array[String], after := Callable()) -> void:
	var seg := HBoxContainer.new()
	seg.add_theme_constant_override("separation", 6)
	_row(v, icon, title).add_child(seg)
	var all: Array[Button] = []
	var paint := func() -> void:
		var now := AudioManager.step_of(buses)
		for i in all.size():
			UIKit.paint_pill(all[i], (UIKit.PILL_ON if i > 0 else UIKit.PILL_CLOSE) if i == now else UIKit.PILL_OFF)
	for i in AudioManager.STEPS.size():
		var b := UIKit.pill("", 20, UIKit.PILL_OFF)
		b.name = "Volume_%s_%d" % [icon, i]
		b.custom_minimum_size = Vector2(68, 72)
		b.tooltip_text = Loc.t("SET_OFF") if i == 0 else "%d / %d" % [i, AudioManager.STEPS.size() - 1]
		b.draw.connect(_draw_step.bind(b, i))
		b.pressed.connect(func() -> void:
			AudioManager.set_step(buses, i)
			paint.call()
			if after.is_valid():
				after.call())
		seg.add_child(b)
		all.append(b)
	paint.call()


## Знак ступени: столбики разной высоты, закрашено столько, какая громкость; «выкл» — крестик.
func _draw_step(b: Button, step: int) -> void:
	var c := b.size * 0.5 + Vector2(0, -3)
	if step == 0:
		for s in [-1.0, 1.0]:
			b.draw_line(c + Vector2(-10, -10 * s), c + Vector2(10, 10 * s), Color.WHITE, 5.0, true)
		return
	for i in 3:
		var h := 12.0 + 9.0 * i
		b.draw_rect(Rect2(c.x - 18.0 + 13.0 * i, c.y + 15.0 - h, 9.0, h), Color(1, 1, 1, 1.0 if i < step else 0.3))


## Строка «значок — название — Вкл/Выкл».
func _toggle_row(v: VBoxContainer, icon: String, title: String, on: bool, cb: Callable) -> void:
	var row := _row(v, icon, title)
	var b := UIKit.pill("", 26, UIKit.PILL_ON)
	b.name = "Toggle_" + icon
	b.toggle_mode = true
	b.button_pressed = on
	b.custom_minimum_size = Vector2(142, 72)
	UIKit.fit_text(b)
	var paint := func() -> void:
		b.text = Loc.t("SET_ON" if b.button_pressed else "SET_OFF")
		UIKit.paint_pill(b, UIKit.PILL_ON if b.button_pressed else UIKit.PILL_OFF)
	paint.call()
	b.toggled.connect(func(now: bool) -> void:
		paint.call()
		cb.call(now))
	row.add_child(b)
