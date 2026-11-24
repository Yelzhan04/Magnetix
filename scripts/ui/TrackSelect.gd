extends Control
## Экран выбора трассы: пять стилей, у каждого живое превью в своём оформлении.
## Касание карточки — экран уровней этой трассы. Вверху: настройки, монеты, скины шара.

var _sky_mat: ShaderMaterial
var _title: Label
var _cards: Array[TrackCard] = []
var _fade: ColorRect
var _t := 0.0


## Карточка стиля: фон стиля, анимированное превью (стены, шипы, шар), название.
class TrackCard extends Button:
	var style: TrackStyle
	var index := 0
	var last_played := false
	var stars := Vector2i.ZERO
	var _t := 0.0

	func _init(st: TrackStyle, i: int) -> void:
		style = st
		index = i
		flat = true
		focus_mode = Control.FOCUS_NONE
		clip_contents = true
		custom_minimum_size = Vector2(640, 176)
		_t = i * 1.3
		for sname in ["normal", "hover", "pressed", "focus", "disabled"]:
			add_theme_stylebox_override(sname, StyleBoxEmpty.new())
		button_down.connect(func() -> void:
			pivot_offset = size * 0.5
			create_tween().tween_property(self, "scale", Vector2(0.96, 0.96), 0.08))
		button_up.connect(func() -> void:
			create_tween().tween_property(self, "scale", Vector2.ONE, 0.15).set_trans(Tween.TRANS_BACK))

	func _process(delta: float) -> void:
		_t += delta
		queue_redraw()

	func _draw() -> void:
		var st := style
		var r := Rect2(Vector2.ZERO, size)
		# Фон в цветах стиля (вертикальный градиент неба)
		st.box(self, r, st.sky_top.lerp(st.sky_bottom, 0.35), 26)
		draw_polygon(PackedVector2Array([Vector2(0, size.y * 0.5), Vector2(size.x, size.y * 0.5), size, Vector2(0, size.y)]),
				PackedColorArray([Color(st.sky_bottom, 0.0), Color(st.sky_bottom, 0.0), Color(st.sky_bottom, 0.8), Color(st.sky_bottom, 0.8)]))
		# Превью слева
		var pv := Rect2(16, 10, 230, size.y - 20)
		st.draw_preview(self, pv, _t)
		# Текст
		var x := 272.0
		var tf := st.font(800)
		var tfs := int(40 * st.font_size_scale)
		var title_col := st.ui_title
		var outline := 0 if st.ui_outline.a <= 0.0 and st.id != "popart" else 6
		var oc := Color(0, 0, 0, 0.6) if st.id != "popart" else Color(0.06, 0.04, 0.1)
		if outline > 0:
			draw_string_outline(tf, Vector2(x, 78), st.title, HORIZONTAL_ALIGNMENT_LEFT, size.x - x - 20, tfs, outline, oc)
		draw_string(tf, Vector2(x, 78), st.title, HORIZONTAL_ALIGNMENT_LEFT, size.x - x - 20, tfs, title_col)
		var sf := st.font(500)
		var sub_col := st.ui_text if st.ui_bg.get_luminance() > 0.5 == (st.sky_top.get_luminance() > 0.5) else st.ui_text
		draw_string(sf, Vector2(x, 118), st.subtitle, HORIZONTAL_ALIGNMENT_LEFT, size.x - x - 20, int(24 * st.font_size_scale), Color(sub_col, 0.85))
		# Номер и отметка «последняя»
		var badge := "%d" % (index + 1)
		draw_string(st.font(900), Vector2(size.x - 52, 50), badge, HORIZONTAL_ALIGNMENT_LEFT, -1, 34, Color(title_col, 0.45))
		if last_played:
			st.box(self, Rect2(x, 134, 150, 30), Color(st.ui_accent, 0.9), 15)
			draw_string(Magnetism.font(700), Vector2(x + 14, 156), "ПОСЛЕДНЯЯ", HORIZONTAL_ALIGNMENT_LEFT, -1, 17, Color(0.05, 0.05, 0.1))
		# Звёзды трассы
		if stars.y > 0:
			UIKit.draw_icon(self, "star", Rect2(size.x - 128, size.y - 50, 32, 32), Color("ffd34d"))
			draw_string(st.font(800), Vector2(size.x - 90, size.y - 25), "%d/%d" % [stars.x, stars.y],
					HORIZONTAL_ALIGNMENT_LEFT, -1, 24, title_col)
		# Рамка
		var sb := StyleBoxFlat.new()
		sb.draw_center = false
		sb.set_corner_radius_all(26)
		sb.set_border_width_all(3)
		sb.border_color = Color(st.ui_accent, 0.9) if is_hovered() else Color(st.ui_border, 0.9 if st.ui_border_width > 2 else 0.55)
		sb.anti_aliasing = true
		draw_style_box(sb, r)


func _ready() -> void:
	# Меню всегда в классическом оформлении; карточки — каждая в своём
	TrackStyles.set_current("classic")
	AudioManager.play_music(TrackStyles.current().music_path)
	set_anchors_preset(Control.PRESET_FULL_RECT)

	var sky := ColorRect.new()
	sky.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	sky.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sky_mat = ShaderMaterial.new()
	_sky_mat.shader = preload("res://shaders/background.gdshader")
	sky.material = _sky_mat
	Background.configure_sky(_sky_mat, TrackStyles.current())
	add_child(sky)

	var box := VBoxContainer.new()
	box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	box.offset_left = 40
	box.offset_right = -40
	box.offset_top = 40
	box.offset_bottom = -30
	box.add_theme_constant_override("separation", 16)
	add_child(box)

	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 12)
	box.add_child(top)
	var gear := UIKit.icon_button("gear", 76)
	gear.pressed.connect(func() -> void: add_child(SettingsPanel.new()))
	top.add_child(gear)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(spacer)
	var coins := UIKit.CoinCounter.new(30)
	coins.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top.add_child(coins)
	var skins := UIKit.icon_button("ball", 76)
	skins.pressed.connect(GameManager.open_skins)
	top.add_child(skins)

	_title = Label.new()
	_title.text = "MAGNET RUSH"
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.add_theme_font_override("font", Magnetism.font(900))
	_title.add_theme_font_size_override("font_size", 78)
	_title.add_theme_color_override("font_color", Color.WHITE)
	_title.add_theme_constant_override("outline_size", 14)
	_title.add_theme_color_override("font_outline_color", Color(0.18, 0.4, 1.0, 0.55))
	box.add_child(_title)

	var sub := Label.new()
	sub.text = "Выбери трассу"
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.add_theme_font_override("font", Magnetism.font(600))
	sub.add_theme_font_size_override("font_size", 30)
	sub.add_theme_color_override("font_color", Color(1, 1, 1, 0.7))
	box.add_child(sub)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	box.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 18)
	scroll.add_child(list)

	var styles := TrackStyles.all()
	for i in styles.size():
		var card := TrackCard.new(styles[i], i)
		card.last_played = styles[i].id == GameManager.style_id
		card.stars = GameManager.style_stars(styles[i].id)
		card.pressed.connect(_on_card_pressed.bind(styles[i].id))
		list.add_child(card)
		_cards.append(card)
		# Карточки выезжают по очереди
		card.modulate.a = 0.0
		var tw := create_tween()
		tw.tween_interval(0.08 * i)
		tw.tween_property(card, "modulate:a", 1.0, 0.3)

	_fade = ColorRect.new()
	_fade.color = Color(0.01, 0.015, 0.04)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fade.modulate.a = 0.0
	add_child(_fade)


func _process(delta: float) -> void:
	_t += delta
	_title.scale = Vector2.ONE * (1.0 + 0.015 * sin(_t * 2.0))
	_title.pivot_offset = _title.size * 0.5


func _on_card_pressed(id: String) -> void:
	AudioManager.play("ui_tap")
	AudioManager.play("switch_n", -6.0)
	for c in _cards:
		c.disabled = true
	var tw := create_tween()
	tw.tween_property(_fade, "modulate:a", 1.0, 0.25)
	await tw.finished
	GameManager.play_style(id)
