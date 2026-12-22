extends Control
## Магазин косметики: тёмная неоновая витрина. Большое живое 3D-превью в светящейся рамке
## (режимы «Витрина» и «В игре»), вкладки категорий и комплектов, редкость, предпросмотр до
## покупки, покупка за монеты с анимацией. Всё в магазине меняет только внешний вид.
## Магазин всегда в тёмной неоновой теме (классический мир), выбранный мир возвращается на выходе.

const GOLD := Color("ffd34d")
const SHOP_STYLE := "classic"

var _preview: SkinPreview
var _frame: PreviewFrame
var _name: Label
var _rarity: Label
var _info: Label
var _action: Button
var _bought: Label
var _mode_btns: Array[Button] = []
var _tiles: Array[SkinTile] = []
var _tab_btns := {}
var _grid: GridContainer
var _scroll: ScrollContainer
var _drag: UIKit.DragScroll
var _tab_drag: UIKit.DragScroll
var _goal: Label
var _tab := "ball"
var _selected := ""          # id предмета или комплекта на вкладке "sets"
var _prev_style := ""
var _border: FrameBorder

const TABS := ["ball", "sets", "trail", "hit", "switch", "win", "frame", "exclusive"]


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
	var share_frame: Dictionary = {}   # предпросмотр рамки «Поделиться»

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
		if not share_frame.is_empty():
			FrameFx.paint(ci, r.grow(-12), share_frame)


## Плитка предмета (шар, эффект или комплект): рисунок, название, редкость, цена или статус.
class SkinTile extends Button:
	var skin: Dictionary          # предмет каталога или комплект ({"cat": "sets", ...})
	var selected := false
	var st: TrackStyle
	var _t := randf() * 6.0

	func _init(s: TrackStyle, it: Dictionary) -> void:
		st = s
		skin = it
		flat = true
		focus_mode = Control.FOCUS_NONE
		custom_minimum_size = Vector2(150, 196)
		for sname in ["normal", "hover", "pressed", "focus", "disabled"]:
			add_theme_stylebox_override(sname, StyleBoxEmpty.new())

	func _process(delta: float) -> void:
		_t += delta
		if is_visible_in_tree():
			queue_redraw()

	func _draw() -> void:
		_paint(self)


	## Рисунок на любом холсте: на экране (self) или в SVG (SvgPen, пак графики).
	func _paint(ci) -> void:
		var is_set: bool = skin["cat"] == "sets"
		var r := Rect2(Vector2.ZERO, size)
		var rar := str(skin.get("rarity", "epic"))
		var rc: Color = Catalog.RARITY_COLOR[rar]
		var glow: Color = skin.get("glow_c", skin.get("c1_c", rc))
		var sb := UIKit.panel_style(rc if selected else Color(rc, 0.45), 22)
		sb.bg_color = st.ui_bg.lerp(glow, 0.14) if selected else st.ui_bg
		if selected:
			sb.set_border_width_all(4)
			sb.shadow_color = Color(rc, 0.45)
			sb.shadow_size = 12
		ci.draw_style_box(sb, r)
		var id := str(skin["id"])
		var owned: bool
		var worn: bool
		var price: int
		if is_set:
			var total: int = (skin["items"] as Array).size()
			owned = Catalog.set_owned_count(id) == total
			worn = (skin["items"] as Array).all(func(i: String) -> bool: return Cosmetics.equipped(str(Catalog.item(i)["cat"])) == i)
			price = Catalog.set_price(id)
		else:
			owned = Cosmetics.owns(id)
			worn = Cosmetics.equipped(str(skin["cat"])) == id
			price = int(skin.get("price", 0))
		var for_coins := is_set or Catalog.for_coins(skin)
		var c := Vector2(size.x * 0.5, 68)
		if is_set:
			_set_art(ci, c)
		elif skin["cat"] == "ball":
			_ball_art(ci, c)
		else:
			_item_art(ci, c)
		var can_buy := not owned and for_coins and SaveManager.coins() >= price
		if not owned and not can_buy:
			UIKit.draw_icon(ci, "lock", Rect2(Loc.mx(size.x, 8, 28), 8, 28, 28), Color(1, 1, 1, 0.8))
		if can_buy:
			var k := 0.75 + 0.25 * sin(_t * 4.0)
			st.box(ci, Rect2(Loc.mx(size.x, 8, 74), 8, 74, 24), Color(0.12, 0.75, 0.42, k), 12)
			_tag(ci, Loc.t("SHOP_TAG_BUY"), Loc.mx(size.x, 8, 74) + 37.0, 60.0)
		if str(skin.get("anim", "")) != "":
			st.box(ci, Rect2(Loc.mx(size.x, size.x - 70, 62), 8, 62, 24), Color(0.55, 0.25, 0.95, 0.9), 12)
			_tag(ci, Loc.t("SHOP_TAG_ANIM"), Loc.mx(size.x, size.x - 70, 62) + 31.0, 50.0)
		if worn:
			UIKit.draw_icon(ci, "check", Rect2(Loc.mx(size.x, size.x - 40, 32), 8, 32, 32), glow.lightened(0.3))
		var f := st.font(800)
		var fs := int(19 * st.font_size_scale)
		_line(ci, f, Catalog.set_title(id) if is_set else Catalog.title(skin), 138, fs, st.ui_text)
		_line(ci, f, Loc.t("RARITY_" + rar) if not is_set else Loc.num("%d / %d" % [Catalog.set_owned_count(id), (skin["items"] as Array).size()]), 160, 15, rc.lightened(0.15))
		if owned:
			_line(ci, f, Loc.t("SHOP_OWNED"), 184, fs, Color(st.ui_text, 0.55))
		elif for_coins:
			var text := str(price)
			var ps := f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
			var x0 := (size.x - ps.x - 26) * 0.5
			ci.draw_string(f, Vector2(x0, 184), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, GOLD if can_buy else Color(GOLD, 0.45))
			UIKit.draw_icon(ci, "coin", Rect2(x0 + ps.x + 4, 166, 22, 22), Color("ffc535") if can_buy else Color("ffc535", 0.45))
		else:
			UIKit.draw_icon(ci, "crown", Rect2(size.x * 0.5 - 12, 164, 24, 24), rc)

	func _line(ci, f: Font, text: String, y: float, fs: int, col: Color) -> void:
		var n := Loc.fit(f, text, fs, size.x - 14.0, 10)
		ci.draw_string(f, Vector2((size.x - Loc.text_width(f, text, n)) * 0.5, y), text, HORIZONTAL_ALIGNMENT_LEFT, -1, n, col)

	func _ball_art(ci, c: Vector2) -> void:
		var glow: Color = skin["glow_c"]
		var core: Color = skin["core_c"]
		var anim := str(skin.get("anim", ""))
		var beat := 1.0
		if anim == "rainbow":
			glow = Color.from_hsv(fmod(_t * 0.2, 1.0), 0.75, 1.0)
		elif anim == "pulse":
			beat = 1.0 + 0.12 * pow(maxf(0.0, sin(_t * 3.2)), 12.0)
		var pulse := 0.85 + 0.15 * sin(_t * 3.0)
		var art := ArtPack.texture("skins/skin_%s.svg" % skin["id"])   # v9: свой рисунок скина из art/
		if art:
			ArtPack.draw_fit(ci, art, Rect2(c - Vector2(56, 56) * beat, Vector2(112, 112) * beat))
			return
		ci.draw_texture_rect(Magnetism.glow_texture(), Rect2(c - Vector2(62, 62), Vector2(124, 124)), false, Color(glow, 0.55 * pulse))
		ci.draw_circle(c, 34 * beat, glow.darkened(0.35), true, -1.0, true)
		ci.draw_circle(c, 28 * beat, glow, true, -1.0, true)
		ci.draw_circle(c, 17 * beat, core, true, -1.0, true)
		for i in 3:   # частицы скина кружат вокруг шара
			var a := _t * (1.6 + i * 0.4) + i * TAU / 3.0
			ci.draw_circle(c + Vector2(cos(a), sin(a) * 0.6) * (46.0 + 4.0 * sin(_t * 2.0 + i)), 3.0, Color(glow.lightened(0.4), 0.85), true, -1.0, true)
		ci.draw_circle(c + Vector2(-9, -10), 6, Color(1, 1, 1, 0.75), true, -1.0, true)
		ci.draw_arc(c, 42, _t * 2.0, _t * 2.0 + PI * 1.3, 24, Color(glow.lightened(0.3), 0.9), 4.0, true)

	## Значок эффекта: след — линия, удар — лучи, переключение — дуги, победа — искры, рамка.
	func _item_art(ci, c: Vector2) -> void:
		var c1: Color = skin["c1_c"]
		var c2: Color = skin["c2_c"]
		var fx := str(skin.get("fx", ""))
		var seed_v := absi(hash(str(skin["id"])))
		ci.draw_texture_rect(Magnetism.glow_texture(), Rect2(c - Vector2(56, 56), Vector2(112, 112)), false, Color(c1, 0.3))
		match str(skin["cat"]):
			"trail":
				var strands := 3 if fx == "aurora" else (1 if fx in ["ribbon", "comet", "zigzag"] else 2)
				for s in strands:
					var prev := Vector2.ZERO
					for i in 17:
						var k := i / 16.0
						var y := sin(k * 5.0 + s * (PI if fx == "helix" else 0.7) - _t * 3.0) * 14.0 * (1.0 - k * 0.5)
						if fx == "zigzag":
							y = (pingpong(k * 6.0 - _t * 2.0, 1.0) * 2.0 - 1.0) * 14.0
						elif fx in ["dashes", "chain"]:
							y = (s - 0.5) * 16.0
						var p := c + Vector2(lerpf(-46.0, 34.0, k), y)
						if i > 0 and not (fx in ["dashes", "chain"] and i % 2 == 0):
							var w := (2.0 + 9.0 * k) * (1.6 if fx in ["comet", "royal"] and s == 0 else 0.75)
							ci.draw_line(prev, p, Color(c1 if s == 0 else c2, 0.3 + 0.7 * k), w, true)
						prev = p
				ci.draw_circle(c + Vector2(36, 0), 9, Color.WHITE, true, -1.0, true)
			"hit":
				var k := fmod(_t * 0.8, 1.0)
				for i in 10:
					var a := i * TAU / 10.0 + seed_v % 7
					var dir := Vector2(cos(a), sin(a))
					ci.draw_line(c + dir * (10 + 26 * k), c + dir * (20 + 30 * k), Color(c1 if i % 2 == 0 else c2, 1.0 - k * 0.7), 5.0, true)
				ci.draw_circle(c, 11, c2, true, -1.0, true)
			"switch":
				var a := _t * 2.4
				ci.draw_arc(c, 36, a, a + PI, 24, c1, 7.0, true)
				ci.draw_arc(c, 24, -a, -a + PI, 20, c2, 6.0, true)
				ci.draw_circle(c, 9, Color.WHITE, true, -1.0, true)
			"win":
				for i in 14:
					var a := i * 2.4 + seed_v % 11
					var d := 12.0 + fmod(i * 13.0 + _t * 26.0, 36.0)
					ci.draw_circle(c + Vector2(cos(a), sin(a)) * d, 3.0 + (i % 3), c1 if i % 2 == 0 else c2, true, -1.0, true)
				UIKit.draw_icon(ci, "star", Rect2(c - Vector2(18, 18), Vector2(36, 36)), c1)
			_:
				FrameFx.paint(ci, Rect2(c - Vector2(34, 42), Vector2(68, 84)), skin)

	## Комплект: шар комплекта и четыре точки его эффектов.
	func _set_art(ci, c: Vector2) -> void:
		var ball := Catalog.item(str(skin["items"][0]))
		var glow: Color = ball["glow_c"]
		ci.draw_texture_rect(Magnetism.glow_texture(), Rect2(c - Vector2(70, 62), Vector2(140, 124)), false, Color(glow, 0.55))
		ci.draw_circle(c, 30, glow, true, -1.0, true)
		ci.draw_circle(c, 17, ball["core_c"], true, -1.0, true)
		ci.draw_circle(c + Vector2(-8, -9), 5, Color(1, 1, 1, 0.75), true, -1.0, true)
		var items: Array = skin["items"]
		for i in range(1, items.size()):
			var it := Catalog.item(str(items[i]))
			var a := _t * 0.8 + (i - 1) * TAU / (items.size() - 1)
			var p := c + Vector2(cos(a) * 52.0, sin(a) * 34.0)
			ci.draw_circle(p, 9, it["c1_c"], true, -1.0, true)
			ci.draw_circle(p, 4, it["c2_c"], true, -1.0, true)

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
	UIKit.top_bar(box, Loc.t("SHOP_TITLE"), _back)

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
	_border = border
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

	_name = UIKit.label("", 36, 900, st.ui_title)
	_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UIKit.fit_text(_name, 20)
	box.add_child(_name)
	_rarity = UIKit.label("", 20, 900)
	_rarity.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_rarity)
	_info = UIKit.label("", 20, 600, Color(st.ui_text, 0.75))
	_info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_info.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_info.custom_minimum_size.y = 58   # высота не прыгает при выборе
	box.add_child(_info)
	_action = UIKit.button("", 30, true)
	_action.custom_minimum_size = Vector2(440, 80)
	_action.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_action.pressed.connect(_on_action)
	box.add_child(_action)
	# Зачем копить монеты: ближайший шар; на прочих вкладках — что косметика не меняет игру
	_goal = UIKit.label("", 19, 800, Color("ffd34d"))
	_goal.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_goal.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_goal)
	var gift := Ads.offer_button("shop_gift", Loc.t("AD_SHOP_GIFT", {"n": Ads.SHOP_GIFT}),
			func() -> void:
				SaveManager.earn(Ads.SHOP_GIFT, "ad_shop")
				_refresh_action.call_deferred())
	if gift:
		box.add_child(gift)
	_build_tabs(box)
	_scroll = ScrollContainer.new()
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(_scroll)
	_drag = UIKit.drag_scroll(_scroll)
	_grid = GridContainer.new()
	_grid.columns = 4
	_grid.add_theme_constant_override("h_separation", 12)
	_grid.add_theme_constant_override("v_separation", 12)
	_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(_grid)
	_open_tab.call_deferred("ball")
	# QA-снимки: `--shop-tab=trail`, `--shop-pick=id`, `--shop-ingame`, `--shop-celebrate`
	var args := OS.get_cmdline_user_args()
	for a in args:
		if a.begins_with("--shop-tab="):
			_open_tab.call_deferred(a.trim_prefix("--shop-tab="))
		elif a.begins_with("--shop-pick="):
			_select.call_deferred(a.trim_prefix("--shop-pick="))
	if "--shop-ingame" in args:
		_set_mode.call_deferred(SkinPreview.Mode.INGAME)
	if "--shop-celebrate" in args:
		get_tree().create_timer(1.0).timeout.connect(func() -> void:
			_preview.celebrate()
			_frame.gold = 1.0
			_show_bought())


func _build_tabs(box: VBoxContainer) -> void:
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size.y = 62
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(scroll)
	_tab_drag = UIKit.drag_scroll(scroll)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	scroll.add_child(row)
	for tab in TABS + (["store"] if Store.supported() else []):
		var b := Button.new()
		b.text = Loc.t("CAT_" + tab)
		b.focus_mode = Control.FOCUS_NONE
		b.mouse_filter = Control.MOUSE_FILTER_PASS
		b.custom_minimum_size = Vector2(96, 56)
		b.add_theme_font_override("font", TrackStyles.current().font(800))
		b.add_theme_font_size_override("font_size", 19)
		b.pressed.connect(func() -> void:
			if not _tab_drag.moved and tab != _tab:
				AudioManager.play("ui_tap", -4.0)
				_open_tab(tab))
		row.add_child(b)
		_tab_btns[tab] = b


func _style_tabs() -> void:
	for tab in _tab_btns:
		var b: Button = _tab_btns[tab]
		var on: bool = tab == _tab
		var sb := StyleBoxFlat.new()
		sb.set_corner_radius_all(20)
		sb.content_margin_left = 16
		sb.content_margin_right = 16
		sb.bg_color = Color(1, 1, 1, 0.92) if on else Color(0, 0, 0, 0.5)
		sb.border_color = Color(1, 1, 1, 0.28)
		sb.set_border_width_all(0 if on else 2)
		for sname in ["normal", "hover", "pressed", "focus"]:
			b.add_theme_stylebox_override(sname, sb)
		var fc := Color(0.03, 0.05, 0.12) if on else Color(1, 1, 1, 0.85)
		for cname in ["font_color", "font_hover_color", "font_pressed_color"]:
			b.add_theme_color_override(cname, fc)


## Предметы вкладки. Премиум без подключённого магазина не показывается.
static func tab_items(tab: String) -> Array:
	var store := Store.supported()
	if tab == "sets":
		return Catalog.sets().map(func(s: Dictionary) -> Dictionary:
			var d := s.duplicate()
			d["cat"] = "sets"
			return d)
	if tab == "exclusive":
		return Catalog.all().filter(func(it: Dictionary) -> bool: return not Catalog.for_coins(it) and Catalog.visible(it, store))
	return Catalog.of_cat(tab).filter(func(it: Dictionary) -> bool: return Catalog.for_coins(it) or (Catalog.visible(it, store) and Cosmetics.owns(str(it["id"]))))


func _open_tab(tab: String) -> void:
	_tab = tab
	_style_tabs()
	for t in _tiles:
		t.queue_free()
	_tiles.clear()
	for c in _grid.get_children():
		c.queue_free()
	_name.visible = tab != "store"
	_rarity.visible = tab != "store"
	_info.visible = tab != "store"
	_goal.visible = tab != "store"
	if tab == "store":
		_action.visible = false
		var panel := StorePanel.new()
		panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_grid.columns = 1
		_grid.add_child(panel)
		return
	_grid.columns = 2 if tab == "sets" else 4
	var list := tab_items(tab)
	var st := TrackStyles.current()
	for it in list:
		var tile := SkinTile.new(st, it)
		tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tile.pressed.connect(func() -> void:
			if not _drag.moved:
				_select(str(it["id"])))
		_grid.add_child(tile)
		_tiles.append(tile)
	_scroll.scroll_vertical = 0
	# Выбран надетый предмет вкладки, иначе первый
	var pick := Cosmetics.equipped(tab) if tab not in ["sets", "exclusive"] else ""
	if pick == "" and not list.is_empty():
		pick = str(list[0]["id"])
	_selected = ""
	_select(pick)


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
		_preview.replay()
		AudioManager.play("attract", -8.0)


func _entry(id: String) -> Dictionary:
	for t in _tiles:
		if str(t.skin["id"]) == id:
			return t.skin
	return {}


func _select(id: String) -> void:
	var entry := _entry(id)
	if entry.is_empty():
		return
	var again := _selected != "" and _selected != id
	_selected = id
	for t in _tiles:
		t.selected = str(t.skin["id"]) == id
	if again:
		AudioManager.play("ui_tap", -4.0)
	var is_set: bool = entry["cat"] == "sets"
	var cat := str(entry["cat"])
	if is_set:
		_name.text = Catalog.set_title(id)
		var names: Array = (entry["items"] as Array).map(func(i: String) -> String:
			return Catalog.title(Catalog.item(i)) + (" (%s)" % Loc.t("SHOP_OWNED") if Cosmetics.owns(i) else ""))
		_info.text = "  ·  ".join(names)
		_rarity.text = Loc.t("SHOP_SET_HAVE", {"n": Catalog.set_owned_count(id), "total": names.size()}) + "  ·  " + Loc.t("SHOP_SET_SAVE")
		_rarity.add_theme_color_override("font_color", GOLD)
	else:
		_name.text = Catalog.title(entry)
		var rar := str(entry["rarity"])
		_rarity.text = Loc.upper(Loc.t("RARITY_" + rar)) + "  ·  " + Loc.t("CAT_" + cat)
		_rarity.add_theme_color_override("font_color", Catalog.RARITY_COLOR[rar].lightened(0.15))
		_info.text = describe(entry)
	_show_preview(entry)
	_refresh_action()


## Описание предмета: у новых — свой текст, у исходных скинов — частицы и эффект.
static func describe(it: Dictionary) -> String:
	var key := "ITEM_%s_D" % it["id"]
	var text := Loc.t(key)
	if text == key:
		text = (Loc.t("SHOP_ANIMATED") + "  ·  " if str(it.get("anim", "")) != "" else "") + Loc.t("SHOP_INFO", {
				"p": Loc.t("PART_" + str(it.get("particles", "spark"))), "s": Loc.t("SWFX_" + str(it.get("switch_fx", "ring")))})
	return text


## Примерка: выбранный предмет поверх надетого, до покупки.
func _show_preview(entry: Dictionary) -> void:
	var ball := Cosmetics.equipped("ball")
	var look := Cosmetics.loadout()
	var cat := str(entry["cat"])
	var ids: Array = entry["items"] if cat == "sets" else [entry["id"]]
	for i in ids:
		var it := Catalog.item(str(i))
		if it["cat"] == "ball":
			ball = str(i)
		else:
			look[it["cat"]] = it
	var mode: int = SkinPreview.Mode.INGAME if cat in ["trail", "hit", "switch"] else SkinPreview.Mode.SHOWCASE
	if mode != _preview.mode:
		_preview.set_mode(mode)
		_style_mode_buttons(mode)
	_border.share_frame = look["frame"] if cat == "frame" else {}
	_preview.show_look(Skins.by_id(ball), look, cat in ["win", "sets"])


func _update_goal() -> void:
	var g := Skins.next_goal()
	if _tab != "ball":
		_goal.text = Loc.t("SHOP_DEFAULT_LOOK")
	elif g.is_empty():
		_goal.text = Loc.t("SHOP_ALL_OWNED")
	elif int(g["need"]) == 0:
		_goal.text = Loc.t("SHOP_CAN_BUY", {"tag": Loc.t("SHOP_TAG_BUY")})
	else:
		_goal.text = Loc.t("SHOP_NEED_MORE", {"name": Skins.title(g["skin"]), "n": int(g["need"])})


func _refresh_action() -> void:
	_update_goal()
	var entry := _entry(_selected)
	_action.visible = not entry.is_empty()
	if entry.is_empty():
		return
	_action.disabled = false
	if entry["cat"] == "sets":
		var price := Catalog.set_price(_selected)
		if Catalog.set_owned_count(_selected) == (entry["items"] as Array).size():
			_action.text = Loc.t("SHOP_EQUIP_SET")
		elif SaveManager.coins() >= price:
			_action.text = Loc.t("SHOP_BUY_SET", {"n": price})
		else:
			_action.text = Loc.t("SHOP_PRICE_IS", {"n": price})
			_action.disabled = true
		return
	var cat := str(entry["cat"])
	var price := int(entry["price"])
	if Cosmetics.equipped(cat) == _selected:
		# Шар всегда надет какой-то один; эффект можно снять и вернуться к обычному виду
		_action.text = Loc.t("SHOP_SELECTED") if cat == "ball" else Loc.t("SHOP_UNEQUIP")
		_action.disabled = cat == "ball"
	elif Cosmetics.owns(_selected):
		_action.text = Loc.t("SHOP_SELECT") if cat == "ball" else Loc.t("SHOP_EQUIP")
	elif not Catalog.for_coins(entry):
		_action.text = Loc.t("SHOP_SRC_" + Catalog.source(entry))
		_action.disabled = true
	elif SaveManager.coins() >= price:
		_action.text = Loc.t("SHOP_BUY_FOR", {"n": price})
	else:
		_action.text = Loc.t("SHOP_PRICE_IS", {"n": price})
		_action.disabled = true


func _on_action() -> void:
	var entry := _entry(_selected)
	if entry.is_empty():
		return
	var bought := false
	if entry["cat"] == "sets":
		if Catalog.set_owned_count(_selected) < (entry["items"] as Array).size():
			if not SaveManager.buy_set(_selected):
				_refresh_action()
				return
			bought = true
		SaveManager.equip_set(_selected)
	else:
		var cat := str(entry["cat"])
		if not Cosmetics.owns(_selected):
			if not SaveManager.buy_item(_selected):
				_refresh_action()
				return
			bought = true
		elif Cosmetics.equipped(cat) == _selected:
			SaveManager.equip(cat, "")
			_show_preview(entry)
			_refresh_action()
			return
		SaveManager.equip(cat, _selected)
	_show_preview(entry)
	if bought:
		AudioManager.play("powerup", -2.0)
		AudioManager.play("perfect", -6.0)
		_preview.celebrate()
		_frame.gold = 1.0
		_show_bought()
	else:
		AudioManager.play("star", -4.0)
		_preview.spin(0.6)
	_select(_selected)   # статус, отметки комплекта и цена обновляются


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
