class_name SettingsPanel
extends Control
## Настройки: громкость музыки и звуков (отдельно), вибрация, качество графики.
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
	var title := UIKit.label("НАСТРОЙКИ", 44, 900, UIKit.st().ui_title)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(title)
	_music = _slider_row(v, "Музыка", AudioManager.music_volume, func(x: float) -> void: AudioManager.set_music_volume(x))
	_sfx = _slider_row(v, "Звуки", AudioManager.sfx_volume, func(x: float) -> void:
		AudioManager.set_sfx_volume(x)
		AudioManager.play("coin", -6.0))
	_vib = CheckButton.new()
	_vib.text = "Вибрация"
	_vib.focus_mode = Control.FOCUS_NONE
	_vib.button_pressed = bool(SaveManager.get_setting("vibration", true))
	_vib.add_theme_font_override("font", UIKit.st().font(700))
	_vib.add_theme_font_size_override("font_size", 28)
	_vib.add_theme_color_override("font_color", UIKit.st().ui_text)
	_vib.add_theme_color_override("font_pressed_color", UIKit.st().ui_text)
	_vib.add_theme_color_override("font_hover_color", UIKit.st().ui_text)
	_vib.toggled.connect(func(on: bool) -> void:
		SaveManager.set_setting("vibration", on)
		AudioManager.vibrate(30))
	v.add_child(_vib)
	_quality = UIKit.button("", 26)
	_quality.custom_minimum_size = Vector2(0, 70)
	_update_quality()
	_quality.pressed.connect(func() -> void:
		var hq: bool = SaveManager.get_setting("quality", "high") == "high"
		SaveManager.set_setting("quality", "low" if hq else "high")
		_update_quality())
	v.add_child(_quality)
	var note := UIKit.label("Качество применится с началом уровня", 18, 500, Color(UIKit.st().ui_text, 0.6))
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(note)
	var back := UIKit.button("ГОТОВО", 32, true)
	back.custom_minimum_size = Vector2(0, 84)
	back.pressed.connect(func() -> void:
		closed.emit()
		queue_free())
	v.add_child(back)


func _update_quality() -> void:
	var hq: bool = SaveManager.get_setting("quality", "high") == "high"
	_quality.text = "Графика: " + ("высокая (тени, свечение)" if hq else "экономная (без теней)")


func _slider_row(v: VBoxContainer, title: String, value: float, cb: Callable) -> HSlider:
	var row := VBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	var h := HBoxContainer.new()
	var l := UIKit.label(title, 28, 700)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(l)
	var pct := UIKit.label("%d%%" % roundi(value * 100.0), 26, 800, UIKit.st().ui_accent)
	h.add_child(pct)
	row.add_child(h)
	var s := HSlider.new()
	s.min_value = 0.0
	s.max_value = 1.0
	s.step = 0.05
	s.value = value
	s.focus_mode = Control.FOCUS_NONE
	s.custom_minimum_size = Vector2(0, 48)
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
