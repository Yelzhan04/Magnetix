class_name CollectionReward
extends Control
## Экран завершённой коллекции. Предметы коллекции по спирали слетаются в центр, вспышка —
## и из неё рождается наградной шар: живая 3D-модель, название, «надеть» или «дальше».

signal closed

const FLY := 1.9          # сколько летят предметы, с

var _id: String
var _item: Dictionary
var _things: Array = []
var _t := 0.0
var _born := false
var _preview: SkinPreview
var _sky: Control
var _box: VBoxContainer


func _init(id: String = "neon") -> void:
	_id = id
	_item = Catalog.item(Catalog.master if id == "master" else str(Collections.by_id(id)["reward"]))
	_things = Collections.all().map(func(c: Dictionary) -> Dictionary: return Catalog.item(str(c["reward"]))) if id == "master" else Collections.items(id)


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var bg := ColorRect.new()
	bg.color = Color(0.01, 0.01, 0.03, 0.97)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var side := minf(size.x - 60.0, size.y * 0.46)
	_preview = SkinPreview.new(Vector2(side, side))
	_preview.position = Vector2((size.x - side) * 0.5, _center().y - side * 0.5)
	_preview.sway = 0.25
	_preview.modulate.a = 0.0
	add_child(_preview)
	_sky = Control.new()
	_sky.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sky.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_sky.draw.connect(_draw_sky)
	add_child(_sky)
	var title := _label(Loc.t("COL_COMPLETE"), 46, Color("ffd34d"))
	title.position = Vector2(30, maxf(60.0, UIKit.inset() + 30.0))
	title.size = Vector2(size.x - 60, 60)
	add_child(title)
	var sub := _label(Loc.t("COL_MASTER") if _id == "master" else Collections.title(_id), 28, Color.WHITE)
	sub.position = title.position + Vector2(0, 62)
	sub.size = Vector2(size.x - 60, 40)
	add_child(sub)
	_box = VBoxContainer.new()
	_box.add_theme_constant_override("separation", 14)
	add_child(_box)
	_box.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_box.offset_left = 50
	_box.offset_right = -50
	_box.offset_top = -330 - UIKit.inset(true)
	_box.offset_bottom = -40 - UIKit.inset(true)
	_box.modulate.a = 0.0
	_box.add_child(_label(Catalog.title(_item), 40, Color.WHITE))
	_box.add_child(_label(Loc.t("COL_NOT_SOLD"), 21, Catalog.RARITY_COLOR["mythic"].lightened(0.25)))
	var wear := UIKit.button(Loc.t("SHOP_SELECT"), 30, true)
	wear.pressed.connect(func() -> void:
		SaveManager.select_skin(str(_item["id"]))
		AudioManager.play("star", -4.0)
		_close())
	var next := UIKit.button(Loc.t("COL_LATER"), 26)
	next.pressed.connect(_close)
	for b: Button in [wear, next]:
		b.custom_minimum_size = Vector2(0, 80)
		_box.add_child(b)
	AudioManager.play("powerup", -6.0, 0.7)


func _label(text: String, fs: int, col: Color) -> Label:
	var l := UIKit.label(text, fs, 900, col)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	UIKit.fit_text(l, 16)
	return l


func _center() -> Vector2:
	return Vector2(size.x * 0.5, size.y * 0.44)


func _process(delta: float) -> void:
	_t += delta
	_sky.queue_redraw()
	if _born or _t < FLY:
		return
	_born = true
	_preview.modulate.a = 1.0
	_preview.show_look(_item, {}, false)
	_preview.celebrate()
	AudioManager.play("perfect", -2.0)
	AudioManager.vibrate(60)
	create_tween().tween_property(_box, "modulate:a", 1.0, 0.5).set_delay(0.5)


func _draw_sky() -> void:
	var c := _center()
	var col: Color = _item["glow_c"]
	if not _born:
		var k := clampf(_t / FLY, 0.0, 1.0)
		for i in 14:
			var a := _t * 0.5 + i * TAU / 14.0
			_sky.draw_colored_polygon(PackedVector2Array([c, c + Vector2.from_angle(a) * 900.0, c + Vector2.from_angle(a + 0.22) * 900.0]), Color(col, 0.10 * k))
		for i in _things.size():
			var u := clampf(k * 1.5 - 0.5 * i / float(_things.size()), 0.0, 1.0)
			var e := u * u
			var p := c + Vector2.from_angle(i * TAU / _things.size() + e * 5.0) * lerpf(maxf(size.x * 0.44, 300.0), 0.0, e)
			ShopTile.art(_sky, _things[i], p, lerpf(0.5, 0.12, e), 0.6, 1.0)
		_sky.draw_circle(c, 14.0 + 60.0 * k * k, Color(col.lightened(0.6), k), true, -1.0, true)
	else:   # вспышка рождения
		var f := clampf((_t - FLY) / 0.55, 0.0, 1.0)
		if f < 1.0:
			_sky.draw_circle(c, 80.0 + 900.0 * f, Color(1, 1, 1, 0.95 * (1.0 - f)), true, -1.0, true)


func _close() -> void:
	closed.emit()
	queue_free()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST and _born:
		_close()
