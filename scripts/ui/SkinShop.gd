extends Control
## Магазин скинов: тёмная неоновая витрина. Большое живое 3D-превью в светящейся рамке
## (режимы «Витрина» и «В игре»), 12 скинов, покупка за монеты с анимацией и выбор.
## Скины меняют только внешний вид (ядро, свечение, частицы, эффект переключения, появление).
## Магазин всегда в тёмной неоновой теме (классический мир), выбранный мир возвращается на выходе.

const GOLD := Color("ffd34d")
const SHOP_STYLE := "classic"

var _preview: SkinPreview
var _frame: PreviewFrame
var _name: Label
var _info: Label
var _action: Button
var _bought: Label
var _mode_btns: Array[Button] = []
var _tiles: Array[SkinTile] = []
var _drag: UIKit.DragScroll
var _goal: Label
var _selected := ""
var _prev_style := ""


## Рамка превью: тёмная подложка и неоновое свечение цвета полярности (золото при покупке).
class PreviewFrame extends Control:
	var preview: SkinPreview
	var gold := 0.0
	var _t := 0.0

	func color() -> Color:
		var c := preview.glow_color if preview else Color.WHITE
		return c.lerp(GOLD, clampf(gold, 0.0, 1.0))

	func _process(delta: float) -> void:
		_t += delta
		gold = move_toward(gold, 0.0, delta * 0.9)
		queue_redraw()

	func _draw() -> void:
		_paint(self)


	## Рисунок на любом холсте: на экране (self) или в SVG (SvgPen, пак графики).
	func _paint(ci) -> void:
		var col := color()
		var sb := StyleBoxFlat.new()
		sb.bg_color = SkinPreview.BG
		sb.set_corner_radius_all(26)
		sb.shadow_color = Color(col, 0.32 + 0.08 * sin(_t * 3.0) + 0.4 * gold)
		sb.shadow_size = 26 + int(16 * gold)
		ci.draw_style_box(sb, Rect2(Vector2.ZERO, size))


## Неоновый контур поверх картинки превью.
class FrameBorder extends Control:
	var frame: PreviewFrame

	func _process(_delta: float) -> void:
		queue_redraw()

	func _draw() -> void:
		_paint(self)


	## Рисунок на любом холсте: на экране (self) или в SVG (SvgPen, пак графики).
	func _paint(ci) -> void:
		var col := frame.color()
		var r := Rect2(Vector2.ZERO, size)
		var sb := StyleBoxFlat.new()
		sb.draw_center = false
		sb.set_corner_radius_all(26)
		sb.set_border_width_all(4)
		sb.border_color = col.lightened(0.3)
		ci.draw_style_box(sb, r)
		var inner := StyleBoxFlat.new()
		inner.draw_center = false
		inner.set_corner_radius_all(20)
		inner.set_border_width_all(2)
		inner.border_color = Color(col, 0.45)
		ci.draw_style_box(inner, r.grow(-7))
		# Бегущий блик по верхней кромке
		var k := fmod(frame._t * 0.35, 1.0)
		var x := lerpf(40.0, size.x - 40.0, k)
		ci.draw_texture_rect(Magnetism.glow_texture(), Rect2(x - 70, -22, 140, 44), false, Color(col.lightened(0.5), 0.6))


## Плитка скина: шар в цветах скина, цена или отметка «выбран».
class SkinTile extends Button:
	var skin: Dictionary
	var selected := false
	var st: TrackStyle
	var _t := randf() * 6.0

	func _init(s: TrackStyle, sk: Dictionary) -> void:
		st = s
		skin = sk
		flat = true
		focus_mode = Control.FOCUS_NONE
		custom_minimum_size = Vector2(150, 176)
		for sname in ["normal", "hover", "pressed", "focus", "disabled"]:
			add_theme_stylebox_override(sname, StyleBoxEmpty.new())

	func _process(delta: float) -> void:
		_t += delta
		queue_redraw()

	func _draw() -> void:
		_paint(self)


	## Рисунок на любом холсте: на экране (self) или в SVG (SvgPen, пак графики).
	func _paint(ci) -> void:
		var r := Rect2(Vector2.ZERO, size)
		var glow: Color = skin["glow_c"]
		var core: Color = skin["core_c"]
		var anim := str(skin.get("anim", ""))
		var beat := 1.0
		if anim == "rainbow":
			glow = Color.from_hsv(fmod(_t * 0.2, 1.0), 0.75, 1.0)
		elif anim == "pulse":
			beat = 1.0 + 0.12 * pow(maxf(0.0, sin(_t * 3.2)), 12.0)
		var sb := UIKit.panel_style(glow if selected else Color(st.ui_border, 0.35), 22)
		sb.bg_color = st.ui_bg.lerp(glow, 0.14) if selected else st.ui_bg
		if selected:
			sb.set_border_width_all(4)
			sb.shadow_color = Color(glow, 0.45)
			sb.shadow_size = 12
		ci.draw_style_box(sb, r)
		var owned := SaveManager.owns_skin(skin["id"])
		var c := Vector2(size.x * 0.5, 70)
		var pulse := 0.85 + 0.15 * sin(_t * 3.0)
		var art := ArtPack.texture("skins/skin_%s.svg" % skin["id"])   # v9: свой рисунок скина из art/
		if art:
			ArtPack.draw_fit(ci, art, Rect2(c - Vector2(56, 56) * beat, Vector2(112, 112) * beat))
		else:
			ci.draw_texture_rect(Magnetism.glow_texture(), Rect2(c - Vector2(66, 66), Vector2(132, 132)), false, Color(glow, 0.55 * pulse))
			ci.draw_circle(c, 34 * beat, glow.darkened(0.35), true, -1.0, true)
			ci.draw_circle(c, 28 * beat, glow, true, -1.0, true)
			ci.draw_circle(c, 17 * beat, core, true, -1.0, true)
			# Частицы скина кружат вокруг шара
			for i in 3:
				var a := _t * (1.6 + i * 0.4) + i * TAU / 3.0
				ci.draw_circle(c + Vector2(cos(a), sin(a) * 0.6) * (48.0 + 4.0 * sin(_t * 2.0 + i)), 3.0, Color(glow.lightened(0.4), 0.85), true, -1.0, true)
			ci.draw_circle(c + Vector2(-9, -10), 6, Color(1, 1, 1, 0.75), true, -1.0, true)
			ci.draw_arc(c, 42, _t * 2.0, _t * 2.0 + PI * 1.3, 24, Color(glow.lightened(0.3), 0.9), 4.0, true)
		var can_buy := not owned and SaveManager.coins() >= int(skin.get("price", 0))
		if not owned and not can_buy:
			ci.draw_circle(c, 36, Color(0, 0, 0, 0.45), true, -1.0, true)
			UIKit.draw_icon(ci, "lock", Rect2(c - Vector2(16, 16), Vector2(32, 32)), Color(1, 1, 1, 0.85))
		# Значки: «можно купить» (хватает монет) и «анимированный»
		if can_buy:
			var k := 0.75 + 0.25 * sin(_t * 4.0)
			st.box(ci, Rect2(Loc.mx(size.x, 8, 74), 8, 74, 24), Color(0.12, 0.75, 0.42, k), 12)
			_tag(ci, Loc.t("SHOP_TAG_BUY"), Loc.mx(size.x, 8, 74) + 37.0, 60.0)
		if anim != "":
			st.box(ci, Rect2(Loc.mx(size.x, size.x - 70, 62), 8, 62, 24), Color(0.55, 0.25, 0.95, 0.9), 12)
			_tag(ci, Loc.t("SHOP_TAG_ANIM"), Loc.mx(size.x, size.x - 70, 62) + 31.0, 50.0)
		var f := st.font(800)
		var fs := int(20 * st.font_size_scale)
		var nm := Skins.title(skin)
		var nfs := Loc.fit(f, nm, fs, size.x - 14.0)
		ci.draw_string(f, Vector2((size.x - Loc.text_width(f, nm, nfs)) * 0.5, 136), nm, HORIZONTAL_ALIGNMENT_LEFT, -1, nfs, st.ui_text)
		if SaveManager.current_skin() == skin["id"]:
			UIKit.draw_icon(ci, "check", Rect2(Loc.mx(size.x, size.x - 40, 32), 8, 32, 32), glow.lightened(0.3))
		elif not owned:
			var price := str(int(skin.get("price", 0)))
			var ps := f.get_string_size(price, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
			var x0 := (size.x - ps.x - 26) * 0.5
			var can := SaveManager.coins() >= int(skin.get("price", 0))
			ci.draw_string(f, Vector2(x0, 164), price, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, GOLD if can else Color(GOLD, 0.45))
			UIKit.draw_icon(ci, "coin", Rect2(x0 + ps.x + 4, 146, 22, 22), Color("ffc535") if can else Color("ffc535", 0.45))
		else:
			var own := Loc.t("SHOP_OWNED")
			var os := f.get_string_size(own, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
			ci.draw_string(f, Vector2((size.x - os.x) * 0.5, 164), own, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(st.ui_text, 0.55))

	func _tag(ci, text: String, cx: float, room: float) -> void:
		var f := Magnetism.font(800)
		var fs := Loc.fit(f, text, 15, room, 9)
		ci.draw_string(f, Vector2(cx - Loc.text_width(f, text, fs) * 0.5, 26), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color.WHITE)


func _ready() -> void:
	GameManager.notify_web_ready()
	_prev_style = TrackStyles.current().id
	TrackStyles.set_current(SHOP_STYLE)
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var st := TrackStyles.current()
	UIKit.menu_background(self)
	# Затемнение: магазин темнее меню, чтобы светились только шар и рамка
	var dim := ColorRect.new()
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.0, 0.0, 0.02, 0.45)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)
	var box := VBoxContainer.new()
	box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	box.offset_left = 32
	box.offset_right = -32
	box.offset_top = maxf(36, UIKit.inset() + 8)
	box.offset_bottom = -maxf(30, UIKit.inset(true))
	box.add_theme_constant_override("separation", 12)
	add_child(box)
	UIKit.top_bar(box, Loc.t("SKINS_TITLE"), _back)

	_frame = PreviewFrame.new()
	_frame.custom_minimum_size = Vector2(get_viewport_rect().size.x - 64, clampf(get_viewport_rect().size.y * 0.30, 300, 440))
	_frame.mouse_filter = Control.MOUSE_FILTER_STOP
	_frame.gui_input.connect(_on_frame_input)
	box.add_child(_frame)
	_preview = SkinPreview.new(_frame.custom_minimum_size - Vector2(12, 12))
	_preview.position = Vector2(6, 6)
	_frame.preview = _preview
	_frame.add_child(_preview)
	var border := FrameBorder.new()
	border.frame = _frame
	border.mouse_filter = Control.MOUSE_FILTER_IGNORE
	border.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_frame.add_child(border)
	_frame.add_child(_mode_toggle())
	_bought = UIKit.label(Loc.t("SHOP_BOUGHT"), 64, 900, GOLD)
	_bought.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_bought.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_bought.add_theme_color_override("font_outline_color", Color(0.15, 0.07, 0.0))
	_bought.add_theme_constant_override("outline_size", 14)
	_bought.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_bought.visible = false
	_frame.add_child(_bought)

	_name = UIKit.label("", 40, 900, st.ui_title)
	_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_name)
	_info = UIKit.label("", 22, 600, Color(st.ui_text, 0.75))
	_info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_info)
	_action = UIKit.button("", 32, true)
	_action.custom_minimum_size = Vector2(440, 84)
	_action.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_action.pressed.connect(_on_action)
	box.add_child(_action)

	# Зачем копить монеты: ближайший скин и сколько до него осталось
	_goal = UIKit.label("", 22, 800, Color("ffd34d"))
	_goal.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_goal.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_goal)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(scroll)
	_drag = UIKit.drag_scroll(scroll)
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 12)
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(grid)
	for sk in Skins.all():
		var tile := SkinTile.new(st, sk)
		tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tile.pressed.connect(func() -> void:
			if not _drag.moved:
				_select(str(sk["id"])))
		grid.add_child(tile)
		_tiles.append(tile)
	_select.call_deferred(SaveManager.current_skin())
	# QA-снимки: `--shop-ingame` — сразу режим «В игре», `--shop-celebrate` — анимация покупки на 1-й секунде
	var args := OS.get_cmdline_user_args()
	if "--shop-ingame" in args:
		_set_mode.call_deferred(SkinPreview.Mode.INGAME)
	if "--shop-celebrate" in args:
		get_tree().create_timer(1.0).timeout.connect(func() -> void:
			_preview.celebrate()
			_frame.gold = 1.0
			_show_bought())


func _exit_tree() -> void:
	_restore_style()


func _restore_style() -> void:
	if _prev_style != "":
		TrackStyles.set_current(_prev_style)
		_prev_style = ""


## Переключатель «Витрина / В игре» в левом верхнем углу рамки.
func _mode_toggle() -> HBoxContainer:
	var row := HBoxContainer.new()
	row.layout_direction = Control.LAYOUT_DIRECTION_LTR
	row.position = Vector2(20, 18)
	row.add_theme_constant_override("separation", 8)
	for i in 2:
		var b := Button.new()
		b.text = Loc.t("SHOP_MODE_SHOWCASE") if i == 0 else Loc.t("SHOP_MODE_INGAME")
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(132, 62)
		b.add_theme_font_override("font", TrackStyles.current().font(800))
		b.add_theme_font_size_override("font_size", 18)
		b.pressed.connect(_set_mode.bind(i))
		row.add_child(b)
		_mode_btns.append(b)
	_style_mode_buttons(SkinPreview.Mode.SHOWCASE)
	return row


func _style_mode_buttons(active: int) -> void:
	for i in _mode_btns.size():
		var b := _mode_btns[i]
		var on := i == active
		var sb := StyleBoxFlat.new()
		sb.set_corner_radius_all(22)
		sb.bg_color = Color(1, 1, 1, 0.92) if on else Color(0, 0, 0, 0.5)
		sb.border_color = Color(1, 1, 1, 0.35)
		sb.set_border_width_all(0 if on else 2)
		for sname in ["normal", "hover", "pressed", "focus"]:
			b.add_theme_stylebox_override(sname, sb)
		var fc := Color(0.03, 0.05, 0.12) if on else Color(1, 1, 1, 0.85)
		for cname in ["font_color", "font_hover_color", "font_pressed_color"]:
			b.add_theme_color_override(cname, fc)


func _set_mode(m: int) -> void:
	if m == _preview.mode:
		return
	AudioManager.play("ui_tap", -4.0)
	_preview.set_mode(m)
	_style_mode_buttons(m)


func _on_frame_input(event: InputEvent) -> void:
	var tap: bool = (event is InputEventMouseButton and event.pressed and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT) \
			or (event is InputEventScreenTouch and event.pressed)
	if tap and _preview.mode == SkinPreview.Mode.SHOWCASE:
		_preview.spin(0.8)
		AudioManager.play("attract", -8.0)


func _select(id: String) -> void:
	var first := _selected == ""
	_selected = id
	for t in _tiles:
		t.selected = t.skin["id"] == id
	var sk := Skins.by_id(id)
	_name.text = Skins.title(sk)
	_info.text = (Loc.t("SHOP_ANIMATED") + "  ·  " if str(sk.get("anim", "")) != "" else "") + Loc.t("SHOP_INFO", {
			"p": Loc.t("PART_" + str(sk.get("particles", "spark"))), "s": Loc.t("SWFX_" + str(sk.get("switch_fx", "ring")))})
	_update_goal()
	if not first:
		AudioManager.play("ui_tap", -4.0)
		_preview.spin()
	_preview.show_skin(sk)
	_refresh_action()


func _update_goal() -> void:
	var g := Skins.next_goal()
	if g.is_empty():
		_goal.text = Loc.t("SHOP_ALL_OWNED")
	elif int(g["need"]) == 0:
		_goal.text = Loc.t("SHOP_CAN_BUY", {"tag": Loc.t("SHOP_TAG_BUY")})
	else:
		_goal.text = Loc.t("SHOP_NEED_MORE", {"name": Skins.title(g["skin"]), "n": int(g["need"])})


func _refresh_action() -> void:
	_update_goal()
	var sk := Skins.by_id(_selected)
	var price := int(sk.get("price", 0))
	if SaveManager.current_skin() == _selected:
		_action.text = Loc.t("SHOP_SELECTED")
		_action.disabled = true
	elif SaveManager.owns_skin(_selected):
		_action.text = Loc.t("SHOP_SELECT")
		_action.disabled = false
	elif SaveManager.coins() >= price:
		_action.text = Loc.t("SHOP_BUY_FOR", {"n": price})
		_action.disabled = false
	else:
		_action.text = Loc.t("SHOP_PRICE_IS", {"n": price})
		_action.disabled = true


func _on_action() -> void:
	var sk := Skins.by_id(_selected)
	var bought := false
	if not SaveManager.owns_skin(_selected):
		if not SaveManager.buy_skin(_selected, int(sk.get("price", 0))):
			_refresh_action()
			return
		bought = true
	SaveManager.select_skin(_selected)
	_preview.show_skin(sk)
	if bought:
		AudioManager.play("powerup", -2.0)
		AudioManager.play("perfect", -6.0)
		_preview.celebrate()
		_frame.gold = 1.0
		_show_bought()
	else:
		AudioManager.play("star", -4.0)
		_preview.spin(0.6)
	_refresh_action()


## Надпись «КУПЛЕНО!»: выпрыгивает над шаром и тает.
func _show_bought() -> void:
	_bought.visible = true
	_bought.modulate.a = 1.0
	_bought.pivot_offset = _bought.size * 0.5
	_bought.scale = Vector2(0.3, 0.3)
	var tw := _bought.create_tween()
	tw.tween_property(_bought, "scale", Vector2(1.15, 1.15), 0.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(_bought, "scale", Vector2.ONE, 0.12)
	tw.tween_interval(0.8)
	tw.tween_property(_bought, "modulate:a", 0.0, 0.35)
	tw.tween_callback(func() -> void: _bought.visible = false)


func _back() -> void:
	_restore_style()
	GameManager.close_skins()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		_back()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and (event as InputEventKey).keycode == KEY_ESCAPE:
		_back()
