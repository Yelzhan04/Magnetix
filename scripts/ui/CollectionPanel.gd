class_name CollectionPanel
extends Control
## Окно коллекции мира: награда, процент, все предметы. Собранные яркие с галочкой,
## недостающие тёмные с замком; касание открывает предмет в магазине.

signal closed
signal picked(item_id: String)
signal reward(collection_id: String)      # полная коллекция: показать экран награды

var _id: String
var _drag: UIKit.DragScroll


## Ячейка предмета. Рисуется один раз, без анимации: в окне их три десятка.
class Cell extends Button:
	var it: Dictionary
	var caption := ""

	func _init(item: Dictionary) -> void:
		it = item
		flat = true
		focus_mode = Control.FOCUS_NONE
		mouse_filter = Control.MOUSE_FILTER_PASS
		custom_minimum_size = Vector2(140, 150)
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		for n in ["normal", "hover", "pressed", "focus", "disabled"]:
			add_theme_stylebox_override(n, StyleBoxEmpty.new())

	func _draw() -> void:
		var own := Cosmetics.owns(str(it["id"]))
		var rc: Color = Catalog.RARITY_COLOR[str(it["rarity"])]
		var sb := UIKit.panel_style(Color(rc, 0.9 if own else 0.35), 16)
		sb.bg_color = Color("12233f") if own else Color("0a1122")
		draw_style_box(sb, Rect2(Vector2.ZERO, size))
		ShopTile.art(self, it, Vector2(size.x * 0.5, 58), 0.62, 0.6, 1.0)
		if not own:   # недостающий предмет в тени: видно, что искать
			var shade := StyleBoxFlat.new()
			shade.bg_color = Color(0.03, 0.05, 0.11, 0.62)
			shade.set_corner_radius_all(14)
			draw_style_box(shade, Rect2(Vector2(2, 2), size - Vector2(4, 4)))
		UIKit.draw_icon(self, "check" if own else "lock", Rect2(size.x - 32, 6, 26, 26), Color("2fe08a") if own else Color(1, 1, 1, 0.75))
		var f := UIKit.st().font(800)
		var text := Catalog.title(it)
		var fs := Loc.fit(f, text, 17, size.x - 12.0, 10)
		draw_string(f, Vector2((size.x - Loc.text_width(f, text, fs)) * 0.5, 122), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1, 1, 1, 1.0 if own else 0.7))
		if own:
			return
		var price := Loc.num(str(int(it["price"])))
		var w := f.get_string_size(price, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
		draw_string(f, Vector2((size.x - w - 20) * 0.5, 142), price, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color("ffd34d"))
		UIKit.draw_icon(self, "coin", Rect2((size.x + w - 20) * 0.5 + 4, 128, 17, 17), Color("ffc535"))


class Head extends Control:
	var skin: Dictionary
	func _draw() -> void:
		var t := ShopTile.new(UIKit.st(), skin)
		t.custom_minimum_size = Vector2.ZERO
		t.size = size
		t._paint(self)
		t.free()


func _init(id: String = "neon") -> void:
	_id = id


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.7)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	_build()


func _build() -> void:
	for c in get_children():
		if c is PanelContainer:
			c.queue_free()
	var master := _id == "master"
	var v := UIKit.center_panel(self, 670)
	UIKit.ribbon_window(v, Loc.t("COL_MASTER") if master else Collections.title(_id), _close)
	var skin := {"id": "master", "cat": "collections"} if master else Collections.by_id(_id).duplicate()
	skin["cat"] = "collections"
	var head := Head.new()
	head.skin = skin
	head.custom_minimum_size = Vector2(610, 162)
	v.add_child(head)
	if master:
		_text(v, Loc.t("COL_MASTER_INFO", {"n": Collections.completed(), "total": Collections.all().size()}))
		for c in Collections.all():
			var p := Collections.progress(c["id"])
			var b := UIKit.button("%s  ·  %d%%" % [Collections.title(c["id"]), p["percent"]], 24, p["percent"] >= 100)
			b.custom_minimum_size = Vector2(0, 70)
			b.pressed.connect(func() -> void:
				_id = c["id"]
				_build())
			v.add_child(b)
		_claim(v, Loc.t("COL_TAKE_BALL"), Collections.master_state(), _take_master)
		return
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	v.add_child(row)
	_claim(row, Loc.t("COL_TAKE_HALF", {"n": int(skin["half"])}), Collections.state(_id, "half"), func() -> void:
		if Collections.claim_half(_id) > 0:
			AudioManager.play("coin", -4.0)
			AudioManager.play("star", -6.0, 1.2)
			_build())
	_claim(row, Loc.t("COL_TAKE_BALL"), Collections.state(_id, "full"), func() -> void:
		if Collections.claim_full(_id) != "":
			reward.emit(_id)
			_close())
	var left := int(Collections.progress(_id)["price_left"])
	_text(v, Loc.t("COL_LEFT", {"n": left}) if left > 0 else Loc.t("COL_DONE"))
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(610, clampf(get_viewport_rect().size.y - 640.0, 360.0, 820.0))
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(scroll)
	_drag = UIKit.drag_scroll(scroll)
	var g := GridContainer.new()
	g.columns = 4
	g.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	g.add_theme_constant_override("h_separation", 10)
	g.add_theme_constant_override("v_separation", 10)
	scroll.add_child(g)
	for it in Collections.items(_id):
		var c := Cell.new(it)
		c.pressed.connect(func() -> void:
			if not _drag.moved:
				picked.emit(str(it["id"]))
				_close())
		g.add_child(c)


func _claim(box: Container, text: String, state: String, act: Callable) -> void:
	var b := UIKit.button(Loc.t("COL_TAKEN") if state == "claimed" else text, 23, state == "ready")
	b.disabled = state != "ready"
	b.custom_minimum_size = Vector2(0, 72)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.pressed.connect(act)
	box.add_child(b)


func _take_master() -> void:
	if Collections.claim_master() != "":
		reward.emit("master")
		_close()


func _text(v: Container, text: String) -> void:
	var l := UIKit.label(text, 20, 700, Color(UIKit.st().ui_text, 0.8))
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(l)


func _close() -> void:
	closed.emit()
	queue_free()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		_close()
