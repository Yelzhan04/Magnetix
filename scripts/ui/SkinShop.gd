extends Control
## Магазин косметики: тёмная неоновая витрина. Сверху живое 3D-превью (режимы «Витрина» и
## «В игре») с примеркой до покупки, ниже вкладки: подборка недели, всё, категории, мифические,
## комплекты, коллекции миров, эксклюзив. Фильтры по редкости, миру и наличию, порядок по цене.
## Всё в магазине меняет только внешний вид. Карточки — ShopTile, окно фильтров — ShopFilter,
## окно коллекции — CollectionPanel. Магазин всегда в тёмной теме, выбранный мир вернётся на выходе.

const GOLD := Color("ffd34d")
const SHOP_STYLE := "classic"
const SkinTile := preload("res://scripts/ui/ShopTile.gd")
const TABS := ["featured", "all", "ball", "trail", "hit", "switch", "win", "aura", "pet", "frame", "mythic", "sets", "collections", "exclusive"]
## Вкладки без фильтров: в них свой короткий список.
const TAB_ICONS := {"featured": "star", "ball": "ball", "trail": "speed", "hit": "fire", "switch": "magnet", "win": "crown",
	"aura": "orb", "pet": "heart", "mythic": "crystal", "sets": "double", "collections": "check", "exclusive": "shield", "store": "coin"}
const PLAIN_TABS := ["featured", "sets", "collections", "store"]
const COLUMNS := 3

## Фильтры живут, пока игра запущена: при возврате в магазин список такой же.
static var filter := ShopFilter.empty()

var _preview: SkinPreview
var _frame: PreviewFrame
var _name: Label
var _rarity: Label
var _info: Label
var _info_row: HBoxContainer
var _action: Button
var _bought: Label
var _mode_btns: Array[Button] = []
var _tiles: Array[SkinTile] = []
var _tab_btns := {}
var _tab_edges: Array[Control] = []
var _filter_bar: HBoxContainer
var _filter_btn: Button
var _found: Label
var _grid: GridContainer
var _scroll: ScrollContainer
var _drag: UIKit.DragScroll
var _tab_scroll: ScrollContainer
var _tab_drag: UIKit.DragScroll
var _note: Label
var _tab := ""
var _list: Array = []        # предметы вкладки после фильтров
var _built := 0              # сколько карточек уже создано: длинный список строится по частям
var _selected := ""          # id предмета или комплекта на вкладке "sets"
var _prev_style := ""
var _border: FrameBorder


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
	box.offset_left = 28
	box.offset_right = -28
	box.offset_top = maxf(36, UIKit.inset() + 8)
	box.offset_bottom = -maxf(24, UIKit.inset(true))
	box.add_theme_constant_override("separation", 11)
	add_child(box)
	UIKit.top_bar(box, Loc.t("SHOP_TITLE"), _back)

	_frame = PreviewFrame.new()
	_frame.custom_minimum_size = Vector2(get_viewport_rect().size.x - 56, clampf(get_viewport_rect().size.y * 0.30, 300, 440))
	_frame.mouse_filter = Control.MOUSE_FILTER_STOP
	_frame.gui_input.connect(_on_frame_input)
	box.add_child(_frame)
	_preview = SkinPreview.new(_frame.custom_minimum_size - Vector2(12, 12))
	_frame.preview = _preview
	_frame.add_child(_preview)
	_preview.position = Vector2(6, 6)   # после add_child: иначе справа налево сдвигается
	var border := FrameBorder.new()
	_border = border
	border.frame = _frame
	border.mouse_filter = Control.MOUSE_FILTER_IGNORE
	border.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_frame.add_child(border)
	_frame.add_child(_mode_toggle())
	# Название и редкость — поверх нижнего края превью
	var cap := VBoxContainer.new()
	cap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cap.add_theme_constant_override("separation", -4)
	_frame.add_child(cap)
	cap.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	cap.offset_left = 20
	cap.offset_right = -20
	cap.offset_top = -86
	cap.offset_bottom = -10
	cap.grow_vertical = Control.GROW_DIRECTION_BEGIN   # высокие строки (арабский) растут вверх, а не за рамку
	cap.alignment = BoxContainer.ALIGNMENT_END
	_name = UIKit.label("", 34, 900, Color.WHITE)
	_rarity = UIKit.label("", 19, 900)
	for l: Label in [_name, _rarity]:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.add_theme_constant_override("outline_size", 10)
		l.add_theme_color_override("font_outline_color", Color(0.01, 0.02, 0.05, 0.9))
		UIKit.fit_text(l, 14)
		cap.add_child(l)
	_bought = UIKit.label(Loc.t("SHOP_BOUGHT"), 64, 900, GOLD)
	_bought.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_bought.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_bought.add_theme_color_override("font_outline_color", Color(0.15, 0.07, 0.0))
	_bought.add_theme_constant_override("outline_size", 14)
	_bought.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_bought.visible = false
	_frame.add_child(_bought)

	_info_row = HBoxContainer.new()
	_info_row.add_theme_constant_override("separation", 14)
	_info_row.custom_minimum_size.y = 84   # высота не прыгает при выборе
	box.add_child(_info_row)
	_info = UIKit.label("", 20, 600, Color(st.ui_text, 0.82))
	_info.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_info.max_lines_visible = 4
	_info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_info.size_flags_vertical = Control.SIZE_FILL
	_info_row.add_child(_info)
	_action = UIKit.button("", 28, true)
	_action.custom_minimum_size = Vector2(290, 80)
	_action.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_action.pressed.connect(_on_action)
	_info_row.add_child(_action)
	var gift := Ads.offer_button("shop_gift", Loc.t("AD_SHOP_GIFT", {"n": Ads.SHOP_GIFT}),
			func() -> void:
				SaveManager.earn(Ads.SHOP_GIFT, "ad_shop")
				_refresh_action.call_deferred())
	if gift:
		box.add_child(gift)
	_build_tabs(box)
	_build_filter_bar(box)
	_note = UIKit.label("", 19, 800, GOLD)
	_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_note)
	_scroll = ScrollContainer.new()
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(_scroll)
	_drag = UIKit.drag_scroll(_scroll)
	_grid = GridContainer.new()
	_grid.add_theme_constant_override("h_separation", 12)
	_grid.add_theme_constant_override("v_separation", 14)
	_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(_grid)
	_open_tab.call_deferred("featured")
	_qa.call_deferred()


## QA-снимки: `--shop-tab=trail`, `--shop-pick=id`, `--shop-ingame`, `--shop-celebrate`,
## `--shop-filter`, `--shop-col=neon`, `--shop-reward=neon`
func _qa() -> void:
	var args := OS.get_cmdline_user_args()
	for a in args:
		if a.begins_with("--shop-tab="):
			_open_tab(a.trim_prefix("--shop-tab="))
		elif a.begins_with("--shop-pick="):
			_select(a.trim_prefix("--shop-pick="))
		elif a.begins_with("--shop-col="):
			_open_collection(a.trim_prefix("--shop-col="))
		elif a.begins_with("--shop-reward="):
			_show_reward(a.trim_prefix("--shop-reward="))
	if "--shop-filter" in args:
		_open_filter()
	if "--shop-ingame" in args:
		_set_mode(SkinPreview.Mode.INGAME)
	if "--shop-celebrate" in args:
		get_tree().create_timer(1.0).timeout.connect(func() -> void:
			_preview.celebrate()
			_frame.gold = 1.0
			_show_bought())


func _build_tabs(box: VBoxContainer) -> void:
	_tab_scroll = ScrollContainer.new()
	_tab_scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_tab_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	_tab_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var strip := Control.new()
	strip.custom_minimum_size.y = 60
	strip.clip_contents = true
	box.add_child(strip)
	strip.add_child(_tab_scroll)
	_tab_drag = UIKit.drag_scroll(_tab_scroll)
	for i in 2:   # тень у края: дальше есть ещё вкладки
		var edge := Control.new()
		edge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		edge.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		strip.add_child(edge)
		_tab_edges.append(edge)
		edge.draw.connect(func() -> void:
			var x0 := 0.0 if i == 0 else edge.size.x
			var x1 := 64.0 if i == 0 else edge.size.x - 64.0
			var c := Color(0.02, 0.04, 0.1, 0.92)
			var o := Color(c, 0.0)
			edge.draw_polygon(PackedVector2Array([Vector2(x0, 0), Vector2(x1, 0), Vector2(x1, edge.size.y), Vector2(x0, edge.size.y)]),
					PackedColorArray([c, o, o, c]))
			var a := Vector2(14.0 if i == 0 else edge.size.x - 14.0, edge.size.y * 0.5)
			var k := 7.0 if i == 0 else -7.0
			edge.draw_polyline(PackedVector2Array([a + Vector2(k, -9), a, a + Vector2(k, 9)]), Color(1, 1, 1, 0.85), 3.0, true))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	_tab_scroll.add_child(row)
	for tab in TABS + (["store"] if Store.supported() else []):
		var b := Button.new()
		b.text = Loc.t("CAT_" + tab)
		b.focus_mode = Control.FOCUS_NONE
		b.mouse_filter = Control.MOUSE_FILTER_PASS
		b.custom_minimum_size = Vector2(92, 56)
		b.add_theme_font_override("font", TrackStyles.current().font(800))
		b.add_theme_font_size_override("font_size", 20)
		b.pressed.connect(func() -> void:
			if not _tab_drag.moved and tab != _tab:
				AudioManager.play("ui_tap", -4.0)
				_open_tab(tab))
		b.draw.connect(func() -> void:
			_paint_tab_icon(b, tab)
			# точка: есть новинки или награда коллекции
			if (Collections.any_ready() if tab == "collections" else tab in Catalog.CATS and Catalog.of_cat(tab).any(Catalog.is_new)):
				b.draw_circle(Vector2(b.size.x - 11, 11), 7.0, Color("ff3d6a"), true, -1.0, true))
		row.add_child(b)
		_tab_btns[tab] = b


## Значок вкладки: рисунок из набора игры; «Всё» — четыре плитки, «Рамки» — рамка.
func _paint_tab_icon(b: Button, tab: String) -> void:
	var r := Rect2(Vector2(b.size.x - 42.0 if b.is_layout_rtl() else 14.0, b.size.y * 0.5 - 14.0), Vector2(28, 28))
	var ink := Color(0.03, 0.05, 0.12) if tab == _tab else Color(1, 1, 1, 0.85)
	if TAB_ICONS.has(tab):
		UIKit.draw_icon(b, TAB_ICONS[tab], r, Color.WHITE)
	elif tab == "all":
		for i in 4:
			b.draw_rect(Rect2(r.position + Vector2(3 + 13 * (i % 2), 3 + 13 * (i / 2)), Vector2(9, 9)), ink)
	else:
		b.draw_rect(r.grow(-4), ink, false, 3.0)
		b.draw_rect(r.grow(-10), Color(ink, 0.5))


func _build_filter_bar(box: VBoxContainer) -> void:
	_filter_bar = HBoxContainer.new()
	_filter_bar.add_theme_constant_override("separation", 12)
	box.add_child(_filter_bar)
	_filter_btn = UIKit.pill("", 21, UIKit.PILL_OFF)
	_filter_btn.custom_minimum_size = Vector2(210, 54)
	_filter_btn.pressed.connect(_open_filter)
	_filter_bar.add_child(_filter_btn)
	_found = UIKit.label("", 20, 700, Color(1, 1, 1, 0.72))
	_found.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_found.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	UIKit.fit_text(_found, 12)
	_filter_bar.add_child(_found)


func _style_tabs() -> void:
	for tab in _tab_btns:
		var b: Button = _tab_btns[tab]
		var on: bool = tab == _tab
		var sb := StyleBoxFlat.new()
		sb.set_corner_radius_all(20)
		sb.content_margin_left = 16 if b.is_layout_rtl() else 48
		sb.content_margin_right = 48 if b.is_layout_rtl() else 16
		sb.bg_color = Color(1, 1, 1, 0.92) if on else Color(0, 0, 0, 0.5)
		sb.border_color = Color(1, 1, 1, 0.28)
		sb.set_border_width_all(0 if on else 2)
		for sname in ["normal", "hover", "pressed", "focus"]:
			b.add_theme_stylebox_override(sname, sb)
		var fc := Color(0.03, 0.05, 0.12) if on else Color(1, 1, 1, 0.85)
		for cname in ["font_color", "font_hover_color", "font_pressed_color"]:
			b.add_theme_color_override(cname, fc)


## Предметы вкладки без фильтров. Премиум без подключённого магазина не показывается.
static func tab_items(tab: String) -> Array:
	var store := Store.supported()
	var tagged := func(list: Array, cat: String) -> Array:
		return list.map(func(s: Dictionary) -> Dictionary:
			var d := s.duplicate()
			d["cat"] = cat
			return d)
	match tab:
		"featured":
			return Catalog.featured(TimeGuard.week_of(TimeGuard.today()))
		"sets":
			return tagged.call(Catalog.sets(), "sets")
		"collections":
			return tagged.call(Collections.all() + [{"id": "master"}], "collections")
		"exclusive":
			return Catalog.all().filter(func(it: Dictionary) -> bool: return not Catalog.for_coins(it) and Catalog.visible(it, store))
	return Catalog.all().filter(func(it: Dictionary) -> bool:
		if tab in Catalog.CATS and it["cat"] != tab or tab == "mythic" and it["rarity"] != "mythic":
			return false
		return Catalog.for_coins(it) or (Catalog.visible(it, store) and Cosmetics.owns(str(it["id"]))))


func _open_tab(tab: String) -> void:
	_tab = tab
	_style_tabs()
	_show_tab_button.call_deferred()
	for c in _grid.get_children():
		c.queue_free()
	_tiles.clear()
	_built = 0
	var goods := tab not in ["store", "collections"]
	_info_row.visible = goods
	_filter_bar.visible = tab not in PLAIN_TABS
	_scroll.scroll_vertical = 0
	_list = tab_items(tab) if tab != "store" else []
	if _filter_bar.visible:
		_list = ShopFilter.apply(_list, filter)
		var n := ShopFilter.count(filter)
		_filter_btn.text = Loc.t("FILTER_BTN") + (" (%d)" % n if n > 0 else "")
		UIKit.paint_pill(_filter_btn, Color("7a4df0") if n > 0 else UIKit.PILL_OFF)
		_found.text = Loc.t("FILTER_FOUND", {"n": _list.size()}) + "  ·  " + Loc.t("SORT_" + str(filter["sort"]))
	_grid.columns = {"sets": 2, "collections": 1, "store": 1}.get(tab, COLUMNS)
	_update_note()
	if tab == "store":
		_name.text = ""
		_rarity.text = ""
		var panel := StorePanel.new()
		panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_grid.add_child(panel)
		return
	_build_tiles(12)
	_selected = ""
	if tab == "collections":
		_show_preview(Catalog.item(Catalog.master))
		_name.text = Catalog.title(Catalog.item(Catalog.master))
		_set_rarity(Catalog.item(Catalog.master))
		return
	# Выбран надетый предмет вкладки, иначе первый
	var pick := Cosmetics.equipped(tab) if tab in Catalog.CATS else ""
	if _entry(pick).is_empty():
		pick = str(_list[0]["id"]) if not _list.is_empty() else ""
	if pick != "":
		_select(pick, true)
	else:
		_info.text = ""
		_action.visible = false


func _build_tiles(limit: int) -> void:
	var st := TrackStyles.current()
	for i in range(_built, mini(_list.size(), _built + limit)):
		var it: Dictionary = _list[i]
		var tile := SkinTile.new(st, it)
		if _tab == "collections":
			tile.custom_minimum_size = Vector2(0, 162)
		tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tile.selected = str(it["id"]) == _selected
		tile.pressed.connect(func() -> void:
			if _drag.moved:
				return
			if it["cat"] == "collections":
				_open_collection(str(it["id"]))
			else:
				_select(str(it["id"])))
		_grid.add_child(tile)
		_tiles.append(tile)
		_built = i + 1


func _process(_delta: float) -> void:
	if _built < _list.size():
		_build_tiles(9)
	var area := _scroll.get_global_rect()
	var x := _tab_scroll.scroll_horizontal
	_tab_edges[0].visible = x > 4
	_tab_edges[1].visible = x < _tab_scroll.get_h_scroll_bar().max_value - _tab_scroll.size.x - 4
	for t in _tiles:
		t.live = area.intersects(t.get_global_rect())


## Выбранная вкладка целиком видна в полосе вкладок.
func _show_tab_button() -> void:
	if _tab_btns.has(_tab):
		await get_tree().process_frame
		if is_instance_valid(_tab_scroll):
			_tab_scroll.ensure_control_visible(_tab_btns[_tab])


func _exit_tree() -> void:
	_restore_style()


func _restore_style() -> void:
	if _prev_style != "":
		TrackStyles.set_current(_prev_style)
		_prev_style = ""


# --- Окна -----------------------------------------------------------------------

func _open_filter() -> void:
	AudioManager.play("ui_tap", -4.0)
	var w := ShopFilter.new(filter)
	w.applied.connect(func(f: Dictionary) -> void:
		filter = f
		_open_tab(_tab))
	add_child(w)


func _open_collection(id: String) -> void:
	AudioManager.play("ui_tap", -4.0)
	var w := CollectionPanel.new(id)
	w.picked.connect(func(item_id: String) -> void:   # недостающий предмет — сразу к нему в магазине
		filter = ShopFilter.empty()
		_open_tab(str(Catalog.item(item_id)["cat"]))
		_select(item_id)
		_scroll_to(item_id))
	w.reward.connect(_show_reward)
	w.closed.connect(_refresh_marks)
	add_child(w)


## Экран завершённой коллекции: своё превью, поэтому витрина под ним стоит на паузе.
func _show_reward(id: String) -> void:
	_pause_preview(true)
	var w := CollectionReward.new(id)
	w.closed.connect(func() -> void:
		_pause_preview(false)
		_refresh_marks()
		_open_tab("collections"))
	add_child(w)


func _pause_preview(on: bool) -> void:
	_preview.process_mode = Node.PROCESS_MODE_DISABLED if on else Node.PROCESS_MODE_INHERIT
	_preview.viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED if on else SubViewport.UPDATE_ALWAYS


func _refresh_marks() -> void:
	for b: Button in _tab_btns.values():
		b.queue_redraw()


func _scroll_to(id: String) -> void:
	_build_tiles(_list.size())
	await get_tree().process_frame
	await get_tree().process_frame
	for t in _tiles:
		if is_instance_valid(t) and str(t.skin["id"]) == id:
			_scroll.scroll_vertical = int(t.position.y)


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
		b.custom_minimum_size = Vector2(132, 56)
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
	for it in _list:
		if str(it["id"]) == id:
			return it
	return {}


func _set_rarity(it: Dictionary) -> void:
	var rar := str(it["rarity"])
	var world := str(it.get("world", "any"))
	_rarity.text = Loc.upper(Loc.t("RARITY_" + rar)) + "  ·  " + Loc.t("ONE_" + str(it["cat"])) + "  ·  " + Loc.t("WORLD_" + world)
	_rarity.add_theme_color_override("font_color", Catalog.RARITY_COLOR[rar].lightened(0.2))


func _select(id: String, quiet: bool = false) -> void:
	var entry := _entry(id)
	if entry.is_empty():
		return
	var again := _selected != id
	_selected = id
	for t in _tiles:
		t.selected = str(t.skin["id"]) == id
	if again and not quiet:
		AudioManager.play("ui_tap", -4.0)
	if entry["cat"] == "sets":
		_name.text = Catalog.set_title(id)
		var names: Array = (entry["items"] as Array).map(func(i: String) -> String:
			return Catalog.title(Catalog.item(i)) + (" (%s)" % Loc.t("SHOP_OWNED") if Cosmetics.owns(i) else ""))
		_info.text = "  ·  ".join(names)
		_rarity.text = Loc.t("SHOP_SET_HAVE", {"n": Catalog.set_owned_count(id), "total": names.size()}) + "  ·  " + Loc.t("SHOP_SET_SAVE")
		_rarity.add_theme_color_override("font_color", GOLD)
	else:
		_name.text = Catalog.title(entry)
		_set_rarity(entry)
		_info.text = describe(entry)
		if not quiet and Catalog.is_new(entry):
			SaveManager.mark_seen(id)
			_refresh_marks()
		if again and not quiet and entry["rarity"] == "mythic":   # мифический предмет выходит с эффектом
			AudioManager.play("powerup", -8.0, 0.8)
			_frame.gold = 0.8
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


## Строка над карточками: ближайшая цель или честное пояснение вкладки.
func _update_note() -> void:
	match _tab:
		"featured": _note.text = Loc.t("SHOP_NOTE_FEATURED")
		"mythic": _note.text = Loc.t("SHOP_NOTE_MYTHIC")
		"collections": _note.text = Loc.t("SHOP_NOTE_COLLECTIONS")
		"ball":
			var g := Skins.next_goal()
			if g.is_empty():
				_note.text = Loc.t("SHOP_ALL_OWNED")
			elif int(g["need"]) == 0:
				_note.text = Loc.t("SHOP_CAN_BUY", {"tag": Loc.t("SHOP_TAG_BUY")})
			else:
				_note.text = Loc.t("SHOP_NEED_MORE", {"name": Skins.title(g["skin"]), "n": int(g["need"])})
		_: _note.text = Loc.t("SHOP_DEFAULT_LOOK")
	if _list.is_empty() and _tab != "store":
		_note.text = Loc.t("FILTER_EMPTY")
	_note.visible = _tab != "store"


func _refresh_action() -> void:
	_update_note()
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
