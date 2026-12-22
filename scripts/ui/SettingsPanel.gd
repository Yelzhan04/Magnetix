class_name SettingsPanel
extends Control
## Настройки: громкость по каналам (общая, музыка, звуки, интерфейс, фон), вибрация, качество графики.
## Используется в паузе и в главном меню. Всё сохраняется сразу (SaveManager).

signal closed

var _music: HSlider
var _sfx: HSlider
var _vib: CheckButton
var _quality: Button


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.55)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var v := UIKit.center_panel(self, 560)
	var title := UIKit.label(Loc.t("SET_TITLE"), 44, 900, UIKit.st().ui_title)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(title)
	# Язык и правовая информация
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	v.add_child(row)
	_nav_button(row, "Language", "globe", Loc.info(Loc.lang())["name"], open_language)
	_nav_button(row, "Legal", "doc", Loc.t("SET_LEGAL"), func() -> void: add_child(LegalCenter.new()))
	_slider_row(v, Loc.t("SET_VOL_MASTER"), AudioManager.get_volume("Master"), func(x: float) -> void:
		AudioManager.set_volume("Master", x))
	_music = _slider_row(v, Loc.t("SET_VOL_MUSIC"), AudioManager.music_volume, func(x: float) -> void: AudioManager.set_music_volume(x))
	_sfx = _slider_row(v, Loc.t("SET_VOL_SFX"), AudioManager.sfx_volume, func(x: float) -> void:
		AudioManager.set_sfx_volume(x)
		AudioManager.play("coin", -6.0))
	_slider_row(v, Loc.t("SET_VOL_UI"), AudioManager.get_volume("UI"), func(x: float) -> void:
		AudioManager.set_volume("UI", x)
		AudioManager.play("ui_tap", -4.0))
	_slider_row(v, Loc.t("SET_VOL_AMBIENT"), AudioManager.get_volume("Ambient"), func(x: float) -> void:
		AudioManager.set_volume("Ambient", x))
	_vib = UIKit.big_toggle(Loc.t("SET_VIBRATION"), bool(SaveManager.get_setting("vibration", true)), func(on: bool) -> void:
		SaveManager.set_setting("vibration", on)
		AudioManager.vibrate(30))
	v.add_child(_vib)
	_quality = UIKit.button("", 26)
	_quality.custom_minimum_size = Vector2(0, 70)
	_update_quality()
	_quality.pressed.connect(func() -> void:
		var order := ["auto", "high", "medium", "low"]
		var cur := str(SaveManager.get_setting("quality", SaveManager.default_quality()))
		var nxt: String = order[(order.find(cur) + 1) % order.size()]
		SaveManager.set_setting("quality", nxt)
		if nxt == "auto":
			SaveManager.set_setting("auto_level", Stage3D.default_auto_level())
			Stage3D._session_level = -1
			Stage3D._stepped_down = false
			Stage3D._stepped_up = false
		_update_quality())
	v.add_child(_quality)
	var note := UIKit.label(Loc.t("SET_GFX_NOTE"), 18, 500, Color(UIKit.st().ui_text, 0.6))
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(note)
	var fps := UIKit.big_toggle(Loc.t("SET_FPS"), PerfProbe.overlay_on, func(on: bool) -> void:
		SaveManager.set_setting("fps_overlay", on)
		PerfProbe.set_overlay(on))
	v.add_child(fps)
	var again := UIKit.button(Loc.t("SET_REPLAY_TUTORIAL"), 24)
	again.custom_minimum_size = Vector2(0, 60)
	again.pressed.connect(func() -> void:
		MechanicIntro.reset_all()
		again.text = Loc.t("SET_REPLAY_DONE")
		again.disabled = true
		AudioManager.play("ui_tap", -4.0))
	v.add_child(again)
	var back := UIKit.button(Loc.t("BTN_DONE"), 32, true)
	back.custom_minimum_size = Vector2(0, 84)
	back.pressed.connect(func() -> void:
		closed.emit()
		queue_free())
	v.add_child(back)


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


func _update_quality() -> void:
	match str(SaveManager.get_setting("quality", SaveManager.default_quality())):
		"high":
			_quality.text = Loc.t("SET_GFX_HIGH")
		"medium":
			_quality.text = Loc.t("SET_GFX_MEDIUM")
		"low":
			_quality.text = Loc.t("SET_GFX_LOW")
		_:
			_quality.text = Loc.t("SET_GFX_AUTO")


func _slider_row(v: VBoxContainer, title: String, value: float, cb: Callable) -> HSlider:
	var row := VBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	var h := HBoxContainer.new()
	var l := UIKit.label(title, 24, 700)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(l)
	var pct := UIKit.label("%d%%" % roundi(value * 100.0), 22, 800, UIKit.st().ui_accent)
	h.add_child(pct)
	row.add_child(h)
	var s := HSlider.new()
	s.min_value = 0.0
	s.max_value = 1.0
	s.step = 0.05
	s.value = value
	s.focus_mode = Control.FOCUS_NONE
	s.custom_minimum_size = Vector2(0, 40)
	var grab := StyleBoxFlat.new()
	grab.bg_color = UIKit.st().ui_accent
	grab.content_margin_top = 6
	grab.content_margin_bottom = 6
	grab.set_corner_radius_all(6)
	var track := StyleBoxFlat.new()
	track.bg_color = Color(UIKit.st().ui_text, 0.18)
	track.content_margin_top = 6
	track.content_margin_bottom = 6
	track.set_corner_radius_all(6)
	s.add_theme_stylebox_override("slider", track)
	s.add_theme_stylebox_override("grabber_area", grab)
	s.add_theme_stylebox_override("grabber_area_highlight", grab)
	s.value_changed.connect(func(x: float) -> void:
		pct.text = "%d%%" % roundi(x * 100.0)
		cb.call(x))
	row.add_child(s)
	v.add_child(row)
	return s
