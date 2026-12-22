class_name UIKit
extends RefCounted
## Общие элементы интерфейса в оформлении текущего стиля трассы:
## панели, кнопки, подписи, значки (сердце, монета, сфера, звезда, бонусы, пауза).

const ICONS := ["gear","crown","ball","coin","heart","star","lock","pause","back","check",
	"play","restart","home","bolt","crystal","orb","shield","magnet","fire","flag",
	"speed","slowmo","double","phase","pulse"]
const ICON_X := [10,264,498,746,982,1246]
const ICON_Y := [22,265,516,756,995,1248]
static var _atlas := {}


static func glyph(kind: String) -> AtlasTexture:
	if ArtPack.disabled:
		return null
	var key := kind.trim_prefix("bonus_").trim_suffix("_empty")
	if key == "health":
		key = "heart"
	if key == "gem":
		key = "crystal"
	if _atlas.has(key):
		return _atlas[key]
	var i := ICONS.find(key)
	if i < 0:
		return null
	var x := i % 5
	var y := floori(i / 5.0)
	var tex := AtlasTexture.new()
	tex.atlas = preload("res://art/flux/icons.png")
	var ratio := tex.atlas.get_size() / 1254.0
	tex.region = Rect2(Vector2(ICON_X[x], ICON_Y[y]) * ratio,
		Vector2(ICON_X[x+1]-ICON_X[x], ICON_Y[y+1]-ICON_Y[y]) * ratio)
	tex.filter_clip = true
	_atlas[key] = tex
	return tex


static func fit_size(font: Font, text: String, width: float, points: int) -> int:
	while points > 16 and font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, points).x > width:
		points -= 1
	return points


static func inset(bottom := false) -> float:
	if OS.get_name() not in ["iOS", "Android"]:
		return 0.0
	var area := DisplayServer.get_display_safe_area()
	var screen := DisplayServer.screen_get_size()
	if area.size.x <= 0:
		return 0.0
	var width := (Engine.get_main_loop() as SceneTree).root.get_visible_rect().size.x   # 720, на планшете больше
	return maxf(0, screen.y - area.end.y if bottom else area.position.y) * width / maxf(1, screen.x)


static func panorama(ci: CanvasItem, rect: Rect2, row: int, shade := true) -> void:
	var tex := preload("res://art/flux/worlds.png")
	# В арабском картинка зеркальна: рисунок справа, место для текста слева
	var rtl := Loc.is_rtl()
	var target := Rect2(rect.position, Vector2(-rect.size.x, rect.size.y)) if rtl else rect
	ci.draw_texture_rect_region(tex, target, Rect2(1, row * 256 + 2, 1022, 252))
	if shade:
		var a := Color("06102500")
		var b := Color("061025ee")
		var from := rect.end.x if rtl else rect.position.x
		var split := rect.position.x + rect.size.x * (0.54 if rtl else 0.46)
		ci.draw_polygon(PackedVector2Array([Vector2(from, rect.position.y), Vector2(split, rect.position.y),
			Vector2(split, rect.end.y), Vector2(from, rect.end.y)]), PackedColorArray([a,b,b,a]))
		var solid := rect.position.x if rtl else split
		ci.draw_rect(Rect2(solid, rect.position.y, rect.size.x * 0.54, rect.size.y), b)


static func st() -> TrackStyle:
	return TrackStyles.current()


static func panel_style(border: Color = Color(0, 0, 0, 0), radius: int = -1, bg_alpha: float = -1.0) -> StyleBoxFlat:
	var s := st()
	if border.a == 0.0:
		border = s.ui_border
	if radius < 0 or s.ui_radius < 14:
		radius = s.ui_radius
	var sb := StyleBoxFlat.new()
	sb.bg_color = s.ui_bg if bg_alpha < 0.0 else Color(s.ui_bg, bg_alpha)
	sb.set_corner_radius_all(radius)
	sb.border_color = border
	sb.set_border_width_all(s.ui_border_width)
	sb.content_margin_left = 18
	sb.content_margin_right = 18
	sb.content_margin_top = 12
	sb.content_margin_bottom = 12
	sb.anti_aliasing = true
	return sb


## Аудит: золотой текст (звёзды, монеты). На светлом фоне без обводки (Конструктор) жёлтый
## сливался с жёлтым фоном → берём тёмное золото.
static func gold_text() -> Color:
	var s := st()
	if s.ui_outline.a > 0.0 or s.ui_text.get_luminance() > 0.5:
		return Color("ffd34d")
	return Color("8a4f00")


static func label(text: String, size: int, weight: int = 700, color: Color = Color(0, 0, 0, 0)) -> Label:
	var l := Label.new()
	l.text = text
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	style_label(l, size, weight, color)
	return l


static func style_label(l: Label, size: int, weight: int = 700, color: Color = Color(0, 0, 0, 0)) -> void:
	var s := st()
	l.add_theme_font_override("font", s.font(weight))
	l.set_meta("font_weight", weight)
	l.add_theme_font_size_override("font_size", int(size * s.font_size_scale))
	l.add_theme_color_override("font_color", s.ui_text if color.a == 0.0 else color)
	if s.ui_outline.a > 0.0:
		l.add_theme_constant_override("outline_size", 6)
		l.add_theme_color_override("font_outline_color", s.ui_outline)


## Язык сменился: у подписей другой набор букв, поэтому шрифт берётся заново.
static func refont(node: Node) -> void:
	if node.has_meta("font_weight"):
		(node as Control).add_theme_font_override("font", st().font(int(node.get_meta("font_weight"))))
	for c in node.get_children():
		refont(c)


static func button(text: String, size: int = 30, accent: bool = false) -> Button:
	var b := Button.new()
	b.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	style_button(b, size, accent)
	if text != "" or size > 24:
		fit_text(b)
	return b


## Длинный перевод: подпись или кнопка не растягивает окно, а уменьшает шрифт под свою ширину.
## Работает при любом изменении текста и размера (проверка — перед отрисовкой).
static func fit_text(c: Control, min_size: int = 13) -> void:
	c.set("clip_text", true)
	c.set_meta("fit_base", c.get_theme_font_size("font_size"))
	c.draw.connect(func() -> void:
		var text := str(c.get("text"))
		var room := c.size.x
		if c is Button:
			var sb := c.get_theme_stylebox("normal")
			room -= sb.get_margin(SIDE_LEFT) + sb.get_margin(SIDE_RIGHT)
			if c.icon:
				room -= c.get_theme_constant("icon_max_width") + c.get_theme_constant("h_separation")
			if c is CheckButton:
				room -= c.get_theme_icon("checked").get_width() + 16.0
		var key := "%s|%d" % [text, int(room)]
		if room <= 4.0 or text == "" or c.get_meta("fit_key", "") == key:
			return
		c.set_meta("fit_key", key)
		var f := c.get_theme_font("font")
		var fs := Loc.fit(f, text, int(c.get_meta("fit_base")), room - 4.0, min_size)
		if fs != c.get_theme_font_size("font_size"):
			c.add_theme_font_size_override.call_deferred("font_size", fs))


static func style_button(b: Button, size: int = 30, accent: bool = false) -> void:
	var s := st()
	b.add_theme_font_override("font", s.font(800))
	b.add_theme_font_size_override("font_size", int(size * s.font_size_scale))
	var normal := panel_style(s.ui_accent if accent else s.ui_border, 30)
	if accent:
		normal.bg_color = s.ui_bg.lerp(s.ui_accent, 0.35)
	var hover := panel_style(s.ui_accent, 30)
	hover.bg_color = normal.bg_color
	var pressed := panel_style(s.ui_accent, 30)
	pressed.bg_color = s.ui_bg.lerp(s.ui_accent, 0.55)
	var disabled := panel_style(Color(s.ui_border, 0.3), 30)
	disabled.bg_color = Color(s.ui_bg, s.ui_bg.a * 0.6)
	# v10: объёмная кнопка — снизу тёмный «бортик» толщиной 6 px, при нажатии кнопка «проседает» до 2 px
	var lip := (s.ui_accent if accent else s.ui_border).darkened(0.62)
	lip.a = 1.0
	_lip(normal, lip, 6.0)
	_lip(hover, lip, 6.0)
	_lip(pressed, lip, 2.0)
	_lip(disabled, Color(lip, 0.3), 4.0)
	if accent:
		normal.bg_color = s.ui_accent
		hover.bg_color = s.ui_accent.lightened(0.18)
		pressed.bg_color = s.ui_accent.darkened(0.14)
		normal.border_color = s.ui_accent.lightened(0.42)
	else:
		hover.bg_color = s.ui_bg.lightened(0.1)
		pressed.bg_color = s.ui_bg.lerp(s.ui_accent, 0.22)
	var txt := s.ui_text
	if accent and s.ui_accent_text.a > 0.0:
		txt = s.ui_accent_text
	for k in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(k, txt)
	b.add_theme_color_override("font_disabled_color", Color(s.ui_text, 0.4))
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("hover", hover)
	b.add_theme_stylebox_override("pressed", pressed)
	b.add_theme_stylebox_override("disabled", disabled)
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	b.button_down.connect(func() -> void:
		b.pivot_offset = b.size * 0.5
		b.create_tween().tween_property(b, "scale", Vector2(0.965, 0.965), 0.065))
	b.button_up.connect(func() -> void:
		b.create_tween().tween_property(b, "scale", Vector2.ONE, 0.21).set_trans(Tween.TRANS_BACK))
	b.pressed.connect(func() -> void: AudioManager.play("ui_tap", -4.0))


## v10: нижний «бортик» кнопки (толщина) из тени StyleBoxFlat без размытия.
static func _lip(sb: StyleBoxFlat, col: Color, h: float) -> void:
	sb.shadow_color = col
	sb.shadow_size = 1
	sb.shadow_offset = Vector2(0, h)


## Значок, нарисованный кодом. kind: heart, heart_empty, coin, orb, crystal, star, star_empty,
## pause, shield и виды бонусов (health, magnet, speed, slowmo, double, phase, pulse).
class Icon extends Control:
	var kind := "coin"
	var color := Color.WHITE
	var fill := 1.0          # для радиального таймера бонуса
	var glow := 0.0

	func _init(k: String = "coin", c: Color = Color.WHITE, sz: float = 40.0) -> void:
		texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		kind = k
		color = c
		custom_minimum_size = Vector2(sz, sz)
		size = Vector2(sz, sz)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	## Закрепить в точке родителя (не контейнера): from_end — отступ от конца строки. По вертикали
	## y < 0 — по центру. Работает одинаково при письме слева направо и справа налево.
	func pin(at: Vector2, from_end: bool = false) -> Icon:
		var place := func() -> void:
			var p := get_parent_control()
			if p == null:
				return
			var right := from_end != p.is_layout_rtl()
			position = Vector2(p.size.x - at.x - size.x if right else at.x, (p.size.y - size.y) * 0.5 if at.y < 0.0 else at.y)
		ready.connect(func() -> void:
			get_parent_control().resized.connect(place)
			place.call())
		return self

	func _draw() -> void:
		# Аудит: объёмный значок кодом = десятки сглаженных многоугольников, каждый — отдельный
		# вызов отрисовки (сердце ≈ 64). В мирах без SVG-значков HUD давал ~430 вызовов на кадр.
		# Неподвижный значок рисуем один раз в текстуру и дальше выводим её (1 вызов).
		if fill >= 1.0 and glow <= 0.0 and UIKit.bake_icons and is_inside_tree():
			var px := size * get_viewport().get_final_transform().get_scale().x
			var tex := UIKit.baked_icon(kind, color, px, self)
			if tex:
				var pad := size * UIKit.BAKE_PAD
				draw_texture_rect(tex, Rect2(-pad, size + pad * 2.0), false)
				return
		_paint(self)


	## Рисунок на любом холсте: на экране (self) или в SVG (SvgPen, пак графики).
	func _paint(ci) -> void:
		UIKit.draw_icon(ci, kind, Rect2(Vector2.ZERO, size), color, fill, glow)


## v10: залитый многоугольник с гладкими краями. В Compatibility нет сглаживания (MSAA) для 2D,
## поэтому по краю рисуется тонкая сглаженная линия того же цвета. Только для непрозрачных
## заливок: у полупрозрачных линия дала бы заметный ободок. В SVG (SvgPen) линия не нужна.
static func fill_poly(ci, pts: PackedVector2Array, color: Color,
		uvs: PackedVector2Array = PackedVector2Array(), tex: Texture2D = null) -> void:
	ci.draw_colored_polygon(pts, color, uvs, tex)
	if ci is CanvasItem and tex == null and color.a > 0.9 and pts.size() >= 3:
		var loop := pts.duplicate()
		loop.append(pts[0])
		ci.draw_polyline(loop, color, 1.0, true)


## То же для многоугольника с цветом на каждой вершине (градиент).
static func fill_poly_grad(ci, pts: PackedVector2Array, cols: PackedColorArray,
		uvs: PackedVector2Array = PackedVector2Array(), tex: Texture2D = null) -> void:
	ci.draw_polygon(pts, cols, uvs, tex)
	if not (ci is CanvasItem) or tex != null or pts.size() < 3 or cols.size() != pts.size():
		return
	for c in cols:
		if c.a <= 0.9:
			return
	var loop := pts.duplicate()
	loop.append(pts[0])
	var lc := cols.duplicate()
	lc.append(cols[0])
	ci.draw_polyline_colors(loop, lc, 1.0, true)


## v10: значки объёмные — с толщиной, тёмным контуром и тенью (IconRec). false — плоские, как в v9.
static var icons_3d := true

## Аудит: запечённые значки (см. Icon._draw). Ключ: вид, цвет, размер в пикселях экрана.
static var bake_icons := true
const BAKE_PAD := 0.25          # поле вокруг значка: тень и обводка объёмного рисунка выходят за рамку
static var _baked := {}          # key -> ImageTexture
static var _baking := {}         # key -> Array[WeakRef] значков, ждущих текстуру


static func baked_icon(kind: String, c: Color, px: Vector2, who: CanvasItem) -> Texture2D:
	if glyph(kind) or ArtPack.texture("icons/icon_%s.svg" % kind):
		return null   # SVG-значок и так одна текстура
	var sz := Vector2i(maxi(4, roundi(px.x)), maxi(4, roundi(px.y)))
	var key := "%s|%s|%d|%d" % [kind + ("-rtl" if kind == "back" and Loc.is_rtl() else ""), c.to_html(), sz.x, sz.y]
	if _baked.has(key):
		return _baked[key]
	if _baking.has(key):
		(_baking[key] as Array).append(weakref(who))
		return null
	var tree := who.get_tree()
	_baking[key] = [weakref(who)]
	var pad := Vector2(sz) * BAKE_PAD
	var vp := SubViewport.new()
	vp.size = Vector2i(sz.x + roundi(pad.x * 2.0), sz.y + roundi(pad.y * 2.0))
	vp.transparent_bg = true
	vp.disable_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	var painter := _IconPainter.new()
	painter.kind = kind
	painter.color = c
	painter.rect = Rect2(pad, Vector2(sz))
	vp.add_child(painter)
	tree.root.add_child.call_deferred(vp)
	_finish_bake(tree, vp, key)
	return null


static func _finish_bake(tree: SceneTree, vp: SubViewport, key: String) -> void:
	await tree.process_frame               # вьюпорт уже в дереве
	await RenderingServer.frame_post_draw  # и отрисован один раз
	var img: Image = vp.get_texture().get_image() if is_instance_valid(vp) else null
	if is_instance_valid(vp):
		vp.queue_free()
	if img == null or img.is_empty():
		_baking.erase(key)
		return
	_baked[key] = ImageTexture.create_from_image(img)
	for w in _baking.get(key, []):
		var ic = w.get_ref()
		if ic != null and is_instance_valid(ic):
			ic.queue_redraw()
	_baking.erase(key)


class _IconPainter extends Node2D:
	var kind := ""
	var color := Color.WHITE
	var rect := Rect2()

	func _draw() -> void:
		UIKit.draw_icon(self, kind, rect, color)
## Цвет контура объёмных значков.
const ICON_OUTLINE := Color(0.04, 0.03, 0.09, 0.92)


static func draw_icon(ci, kind: String, r: Rect2, c: Color, fill: float = 1.0, glow: float = 0.0) -> void:
	var ctr := r.get_center()
	var s := minf(r.size.x, r.size.y)
	if glow > 0.0:
		ci.draw_texture_rect(Magnetism.glow_texture(), Rect2(ctr - Vector2(s, s), Vector2(s, s) * 2.0), false, Color(c, glow))
	# v9: свой рисунок из art/…/icons/icon_<kind>.svg (пак графики) вместо нарисованного кодом
	var art: Texture2D = glyph(kind)
	if not art:
		art = ArtPack.texture("icons/icon_%s.svg" % kind)
	if art:
		var tint := Color(0.55, 0.67, 0.84, c.a * 0.42) if kind.ends_with("_empty") else Color(1, 1, 1, c.a)
		if kind == "back" and Loc.is_rtl():   # отрицательная ширина — зеркально
			ci.draw_texture_rect(art, Rect2(r.position, Vector2(-r.size.x, r.size.y)), false, tint)
		else:
			ArtPack.draw_fit(ci, art, r, tint)
		if fill < 1.0:
			ci.draw_arc(ctr, s * 0.52, -PI * 0.5, -PI * 0.5 + TAU * fill, 32, Color(c, 0.95), maxf(3.0, s * 0.08), true)
		return
	if icons_3d and not (ci is IconRec):
		var rec := IconRec.new()
		_icon_shape(rec, kind, r, c, fill)
		rec.replay_3d(ci, s, ICON_OUTLINE)
		return
	_icon_shape(ci, kind, r, c, fill)


## Сам рисунок значка (плоский). draw_icon делает его объёмным.
static func _icon_shape(ci, kind: String, r: Rect2, c: Color, fill: float) -> void:
	var ctr := r.get_center()
	var s := minf(r.size.x, r.size.y)
	var ink := Color(0.04, 0.04, 0.08, 0.85)
	match kind:
		"heart", "heart_empty":
			var pts := PackedVector2Array()
			for i in 40:
				var t := TAU * i / 40.0
				var x := 16.0 * pow(sin(t), 3)
				var y := -(13.0 * cos(t) - 5.0 * cos(2 * t) - 2.0 * cos(3 * t) - cos(4 * t))
				pts.append(ctr + Vector2(x, y + 1.5) * s / 36.0)
			if kind == "heart":
				UIKit.fill_poly(ci, pts, c)
				ci.draw_circle(ctr + Vector2(-s * 0.17, -s * 0.12), s * 0.08, Color(1, 1, 1, 0.6), true, -1.0, true)
			else:
				UIKit.fill_poly(ci, pts, Color(c, 0.18))
			pts.append(pts[0])
			ci.draw_polyline(pts, ink if kind == "heart" else Color(c, 0.6), maxf(2.0, s * 0.06), true)
		"coin":
			ci.draw_circle(ctr, s * 0.46, Color("a8740f"), true, -1.0, true)
			ci.draw_circle(ctr, s * 0.40, c, true, -1.0, true)
			ci.draw_circle(ctr, s * 0.27, c.darkened(0.15), true, -1.0, true)
			ci.draw_arc(ctr, s * 0.34, PI * 1.1, PI * 1.6, 10, Color(1, 1, 1, 0.7), s * 0.06, true)
		"orb":
			ci.draw_circle(ctr, s * 0.44, Color(c, 0.35), true, -1.0, true)
			ci.draw_circle(ctr, s * 0.30, c, true, -1.0, true)
			ci.draw_circle(ctr, s * 0.14, Color(1, 1, 1, 0.85), true, -1.0, true)
		"crystal":
			var p := PackedVector2Array([ctr + Vector2(0, -s * 0.46), ctr + Vector2(s * 0.32, -s * 0.1), ctr + Vector2(0, s * 0.46), ctr + Vector2(-s * 0.32, -s * 0.1)])
			UIKit.fill_poly(ci, p, c)
			UIKit.fill_poly(ci, PackedVector2Array([p[0], p[1], ctr + Vector2(0, -s * 0.05)]), Color(1, 1, 1, 0.45))
		"star", "star_empty":
			var p2 := PackedVector2Array()
			for i in 10:
				var a := -PI * 0.5 + PI * i / 5.0
				var rr := s * (0.48 if i % 2 == 0 else 0.2)
				p2.append(ctr + Vector2(cos(a), sin(a)) * rr)
			UIKit.fill_poly(ci, p2, c if kind == "star" else Color(c, 0.15))
			p2.append(p2[0])
			ci.draw_polyline(p2, ink if kind == "star" else Color(c, 0.5), maxf(2.0, s * 0.05), true)
		"pause":
			ci.draw_rect(Rect2(ctr + Vector2(-s * 0.24, -s * 0.28), Vector2(s * 0.16, s * 0.56)), c)
			ci.draw_rect(Rect2(ctr + Vector2(s * 0.08, -s * 0.28), Vector2(s * 0.16, s * 0.56)), c)
		"back":
			var m := -1.0 if Loc.is_rtl() else 1.0   # в арабском «назад» смотрит вправо
			ci.draw_polyline(PackedVector2Array([ctr + Vector2(s * 0.12 * m, -s * 0.3), ctr + Vector2(-s * 0.18 * m, 0), ctr + Vector2(s * 0.12 * m, s * 0.3)]),
					c, maxf(3.0, s * 0.11), true)
		"globe":
			ci.draw_circle(ctr, s * 0.38, c, false, maxf(2.5, s * 0.07), true)
			ci.draw_line(ctr + Vector2(-s * 0.38, 0), ctr + Vector2(s * 0.38, 0), c, maxf(2.0, s * 0.05), true)
			ci.draw_line(ctr + Vector2(0, -s * 0.38), ctr + Vector2(0, s * 0.38), c, maxf(2.0, s * 0.05), true)
			var gp := PackedVector2Array()
			for i in 33:
				var a := TAU * i / 32.0
				gp.append(ctr + Vector2(cos(a) * s * 0.18, sin(a) * s * 0.38))
			ci.draw_polyline(gp, c, maxf(2.0, s * 0.05), true)
		"sound":
			ci.draw_colored_polygon(PackedVector2Array([ctr + Vector2(-s * 0.42, -s * 0.13), ctr + Vector2(-s * 0.24, -s * 0.13), ctr + Vector2(0, -s * 0.34),
				ctr + Vector2(0, s * 0.34), ctr + Vector2(-s * 0.24, s * 0.13), ctr + Vector2(-s * 0.42, s * 0.13)]), c)
			for i in 2:
				ci.draw_arc(ctr + Vector2(s * 0.02, 0), s * (0.2 + 0.18 * i), -0.85, 0.85, 14, c, maxf(2.5, s * 0.08), true)
		"music":
			var notes := [Vector2(-s * 0.2, s * 0.26), Vector2(s * 0.24, s * 0.18)]
			for n: Vector2 in notes:
				ci.draw_circle(ctr + n, s * 0.13, c, true, -1.0, true)
				ci.draw_line(ctr + n + Vector2(s * 0.1, 0), ctr + n + Vector2(s * 0.1, -s * 0.54), c, maxf(2.5, s * 0.07), true)
			ci.draw_line(ctr + Vector2(-s * 0.13, -s * 0.28), ctr + Vector2(s * 0.37, -s * 0.36), c, maxf(4.0, s * 0.14), true)
		"vibration":
			ci.draw_rect(Rect2(ctr - Vector2(s * 0.18, s * 0.34), Vector2(s * 0.36, s * 0.68)), c, false, maxf(3.0, s * 0.09))
			for side in [-1.0, 1.0]:
				ci.draw_line(ctr + Vector2(side * s * 0.31, -s * 0.16), ctr + Vector2(side * s * 0.31, s * 0.16), c, maxf(2.5, s * 0.06), true)
				ci.draw_line(ctr + Vector2(side * s * 0.42, -s * 0.08), ctr + Vector2(side * s * 0.42, s * 0.08), c, maxf(2.5, s * 0.06), true)
		"motion":   # шар на месте, волны движения перечёркнуты
			for i in 3:
				var wx := -s * 0.4 + i * s * 0.13
				ci.draw_line(ctr + Vector2(wx, -s * (0.1 + 0.07 * i)), ctr + Vector2(wx, s * (0.1 + 0.07 * i)), Color(c, 0.45 + 0.2 * i), maxf(2.5, s * 0.07), true)
			ci.draw_circle(ctr + Vector2(s * 0.2, 0), s * 0.2, c, true, -1.0, true)
			ci.draw_line(ctr + Vector2(-s * 0.36, s * 0.38), ctr + Vector2(s * 0.36, -s * 0.38), c, maxf(3.0, s * 0.08), true)
		"fps":
			ci.draw_arc(ctr + Vector2(0, s * 0.12), s * 0.38, PI, TAU, 24, c, maxf(3.0, s * 0.09), true)
			ci.draw_line(ctr + Vector2(0, s * 0.12), ctr + Vector2(s * 0.18, -s * 0.12), c, maxf(3.0, s * 0.08), true)
			ci.draw_circle(ctr + Vector2(0, s * 0.12), s * 0.08, c, true, -1.0, true)
		"close":
			ci.draw_line(ctr + Vector2(-s * 0.26, -s * 0.26), ctr + Vector2(s * 0.26, s * 0.26), c, maxf(4.0, s * 0.17), true)
			ci.draw_line(ctr + Vector2(s * 0.26, -s * 0.26), ctr + Vector2(-s * 0.26, s * 0.26), c, maxf(4.0, s * 0.17), true)
		"doc":
			ci.draw_polyline(PackedVector2Array([ctr + Vector2(s * 0.12, -s * 0.38), ctr + Vector2(-s * 0.28, -s * 0.38), ctr + Vector2(-s * 0.28, s * 0.38),
				ctr + Vector2(s * 0.28, s * 0.38), ctr + Vector2(s * 0.28, -s * 0.22), ctr + Vector2(s * 0.12, -s * 0.38)]), c, maxf(2.5, s * 0.06), true)
			for i in 3:
				ci.draw_line(ctr + Vector2(-s * 0.15, -s * 0.08 + i * s * 0.14), ctr + Vector2(s * 0.15, -s * 0.08 + i * s * 0.14), c, maxf(2.0, s * 0.05), true)
		"lock":
			ci.draw_arc(ctr + Vector2(0, -s * 0.1), s * 0.18, PI, TAU, 16, c, maxf(2.5, s * 0.08), true)
			ci.draw_rect(Rect2(ctr + Vector2(-s * 0.28, -s * 0.1), Vector2(s * 0.56, s * 0.42)), c)
			ci.draw_circle(ctr + Vector2(0, s * 0.08), s * 0.06, ink, true, -1.0, true)
		"check":
			ci.draw_circle(ctr, s * 0.46, c, true, -1.0, true)
			ci.draw_polyline(PackedVector2Array([ctr + Vector2(-s * 0.22, 0), ctr + Vector2(-s * 0.06, s * 0.17), ctr + Vector2(s * 0.24, -s * 0.16)]),
					ink, maxf(3.0, s * 0.1), true)
		"gear":
			for i in 8:
				var a := TAU * i / 8.0
				ci.draw_line(ctr + Vector2(cos(a), sin(a)) * s * 0.26, ctr + Vector2(cos(a), sin(a)) * s * 0.44, c, maxf(3.0, s * 0.14), true)
			# v10: кольцо вместо круга с тёмной дыркой — сквозь дырку видно кнопку (тёмный значок не сливается)
			ci.draw_circle(ctr, s * 0.235, c, false, s * 0.13, true)
		"ball":
			ci.draw_circle(ctr, s * 0.44, Color(c, 0.3), true, -1.0, true)
			ci.draw_circle(ctr, s * 0.32, c, true, -1.0, true)
			ci.draw_circle(ctr + Vector2(-s * 0.1, -s * 0.1), s * 0.1, Color(1, 1, 1, 0.8), true, -1.0, true)
			ci.draw_arc(ctr, s * 0.44, -0.6, 1.6, 16, Color.WHITE, maxf(2.0, s * 0.05), true)
		"bolt":
			var bp := PackedVector2Array([ctr + Vector2(s * 0.08, -s * 0.46), ctr + Vector2(-s * 0.26, s * 0.06), ctr + Vector2(-s * 0.02, s * 0.06),
				ctr + Vector2(-s * 0.1, s * 0.46), ctr + Vector2(s * 0.26, -s * 0.08), ctr + Vector2(s * 0.02, -s * 0.08)])
			UIKit.fill_poly(ci, bp, c)
		"fire":
			var fp := PackedVector2Array()
			for i in 24:
				var a := TAU * i / 24.0
				var rr := s * 0.3 * (1.0 + 0.5 * maxf(0.0, -sin(a)) * (1.0 - absf(cos(a))))
				fp.append(ctr + Vector2(cos(a) * s * 0.3, sin(a) * rr) + Vector2(0, s * 0.1))
			UIKit.fill_poly(ci, fp, c)
			ci.draw_circle(ctr + Vector2(0, s * 0.18), s * 0.12, Color(1, 1, 0.8, 0.9), true, -1.0, true)
		"flag":
			ci.draw_line(ctr + Vector2(-s * 0.26, -s * 0.42), ctr + Vector2(-s * 0.26, s * 0.44), c, maxf(2.5, s * 0.08), true)
			UIKit.fill_poly(ci, PackedVector2Array([ctr + Vector2(-s * 0.24, -s * 0.4), ctr + Vector2(s * 0.34, -s * 0.24),
				ctr + Vector2(-s * 0.24, -s * 0.06)]), c)
		"crown":
			UIKit.fill_poly(ci, PackedVector2Array([ctr + Vector2(-s * 0.4, s * 0.26), ctr + Vector2(-s * 0.42, -s * 0.24), ctr + Vector2(-s * 0.18, 0),
				ctr + Vector2(0, -s * 0.34), ctr + Vector2(s * 0.18, 0), ctr + Vector2(s * 0.42, -s * 0.24), ctr + Vector2(s * 0.4, s * 0.26)]), c)
		"gem":
			_icon_shape(ci, "crystal", r, c, 1.0)
		"shield":
			var sp := PackedVector2Array([ctr + Vector2(-s * 0.36, -s * 0.34), ctr + Vector2(0, -s * 0.44), ctr + Vector2(s * 0.36, -s * 0.34),
				ctr + Vector2(s * 0.3, s * 0.12), ctr + Vector2(0, s * 0.44), ctr + Vector2(-s * 0.3, s * 0.12)])
			UIKit.fill_poly(ci, sp, Color(c, 0.85))
			sp.append(sp[0])
			ci.draw_polyline(sp, Color(1, 1, 1, 0.8), maxf(2.0, s * 0.05), true)
		_:
			_bonus_icon(ci, kind, ctr, s, c)
	if fill < 1.0:
		# Радиальный таймер бонуса
		ci.draw_arc(ctr, s * 0.52, -PI * 0.5, -PI * 0.5 + TAU * fill, 32, Color(c, 0.95), maxf(3.0, s * 0.08), true)


static func _bonus_icon(ci, kind: String, ctr: Vector2, s: float, c: Color) -> void:
	ci.draw_circle(ctr, s * 0.46, Color(c.darkened(0.6), 0.85), true, -1.0, true)
	ci.draw_arc(ctr, s * 0.46, 0, TAU, 32, c, maxf(2.0, s * 0.05), true)
	bonus_glyph(ci, kind, ctr, s, c)


## Только знак бонуса, без диска (корпуса бонусов в паке графики рисуют его поверх своего корпуса).
static func bonus_glyph(ci, kind: String, ctr: Vector2, s: float, c: Color) -> void:
	var w := maxf(2.5, s * 0.09)
	match kind:
		"health":
			ci.draw_rect(Rect2(ctr - Vector2(s * 0.24, s * 0.07), Vector2(s * 0.48, s * 0.14)), c)
			ci.draw_rect(Rect2(ctr - Vector2(s * 0.07, s * 0.24), Vector2(s * 0.14, s * 0.48)), c)
		"magnet":
			ci.draw_arc(ctr + Vector2(0, s * 0.02), s * 0.2, 0.0, PI, 16, c, w * 1.4, true)
			ci.draw_rect(Rect2(ctr + Vector2(-s * 0.27, -s * 0.22), Vector2(s * 0.14, s * 0.24)), c)
			ci.draw_rect(Rect2(ctr + Vector2(s * 0.13, -s * 0.22), Vector2(s * 0.14, s * 0.24)), c)
			ci.draw_rect(Rect2(ctr + Vector2(-s * 0.27, -s * 0.28), Vector2(s * 0.14, s * 0.07)), Color.WHITE)
			ci.draw_rect(Rect2(ctr + Vector2(s * 0.13, -s * 0.28), Vector2(s * 0.14, s * 0.07)), Color.WHITE)
		"speed":
			for k in 2:
				var o := Vector2(0, s * (0.08 - k * 0.18))
				ci.draw_polyline(PackedVector2Array([ctr + o + Vector2(-s * 0.2, s * 0.1), ctr + o + Vector2(0, -s * 0.08), ctr + o + Vector2(s * 0.2, s * 0.1)]), c, w, true)
		"slowmo":
			ci.draw_arc(ctr, s * 0.26, 0, TAU, 24, c, w * 0.8, true)
			ci.draw_line(ctr, ctr + Vector2(0, -s * 0.18), c, w * 0.8, true)
			ci.draw_line(ctr, ctr + Vector2(s * 0.13, s * 0.05), c, w * 0.8, true)
		"double":
			var f := Magnetism.font(900)
			var fs := int(s * 0.42)
			var ts := f.get_string_size("x2", HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
			ci.draw_string(f, ctr + Vector2(-ts.x * 0.5, fs * 0.36), "x2", HORIZONTAL_ALIGNMENT_LEFT, -1, fs, c)
		"phase":
			ci.draw_circle(ctr + Vector2(-s * 0.06, 0), s * 0.2, Color(c, 0.45), true, -1.0, true)
			ci.draw_circle(ctr + Vector2(s * 0.06, 0), s * 0.2, Color(c, 0.85), true, -1.0, true)
		"pulse":
			for k in 3:
				ci.draw_arc(ctr, s * (0.1 + k * 0.1), 0, TAU, 24, Color(c, 1.0 - k * 0.25), w * 0.6, true)


## Карточка-панель по центру экрана.
static func center_panel(parent: Control, width: float, animate := true) -> VBoxContainer:
	var pc := PanelContainer.new()
	var psb := panel_style(st().ui_accent, 34, maxf(st().ui_bg.a, 0.92))
	# v10: окно приподнято над экраном — мягкая тень снизу
	psb.shadow_color = Color(0, 0, 0, 0.45)
	psb.shadow_size = 18
	psb.shadow_offset = Vector2(0, 10)
	pc.add_theme_stylebox_override("panel", psb)
	pc.set_anchors_preset(Control.PRESET_CENTER)
	pc.custom_minimum_size = Vector2(width, 0)
	pc.grow_horizontal = Control.GROW_DIRECTION_BOTH
	pc.grow_vertical = Control.GROW_DIRECTION_BOTH
	parent.add_child(pc)
	if animate:
		pc.modulate.a = 0
		pc.create_tween().set_ignore_time_scale(true).tween_property(pc, "modulate:a", 1.0, 0.19).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	pc.add_child(v)
	return v


const PILL_ON := Color("2fc765")
const PILL_OFF := Color("53647f")
const PILL_CLOSE := Color("f0435a")

## Объёмная цветная кнопка-«таблетка»: «Вкл/Выкл», выбор из нескольких, крестик.
static func pill(text: String, size: int, col: Color) -> Button:
	var b := button(text, size)
	paint_pill(b, col)
	b.draw.connect(func() -> void:   # блик по верхней половине
		var shine := StyleBoxFlat.new()
		shine.bg_color = Color(1, 1, 1, 0.16)
		shine.set_corner_radius_all(22)
		shine.anti_aliasing = true
		b.draw_style_box(shine, Rect2(7, 5, b.size.x - 14, b.size.y * 0.4)))
	return b


static func paint_pill(b: Button, col: Color) -> void:
	for state in ["normal", "hover", "pressed"]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = col.lightened(0.08) if state == "hover" else (col.darkened(0.1) if state == "pressed" else col)
		sb.set_corner_radius_all(26)
		sb.anti_aliasing = true
		sb.content_margin_left = 10
		sb.content_margin_right = 10
		_lip(sb, col.darkened(0.4), 2.0 if state == "pressed" else 6.0)
		b.add_theme_stylebox_override(state, sb)
	for k in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(k, Color.WHITE)
	b.add_theme_constant_override("outline_size", 6)
	b.add_theme_color_override("font_outline_color", Color(col.darkened(0.55), 0.8))


## Отдельное окно: лента с названием поверх верхнего края и красный крестик в углу.
## v — то, что вернул center_panel.
static func ribbon_window(v: VBoxContainer, title: String, on_close: Callable) -> void:
	var pc := v.get_parent() as PanelContainer
	var sb := pc.get_theme_stylebox("panel") as StyleBoxFlat
	sb.bg_color.a = 1.0
	sb.set_border_width_all(4)
	sb.content_margin_left = 30
	sb.content_margin_right = 30
	sb.content_margin_top = 74
	sb.content_margin_bottom = 30
	var deco := Control.new()
	deco.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pc.add_child(deco)
	var ribbon := Ribbon.new()
	deco.add_child(ribbon)
	ribbon.set_anchors_preset(Control.PRESET_TOP_WIDE)
	ribbon.offset_left = 10
	ribbon.offset_right = -10
	ribbon.offset_top = -122
	ribbon.offset_bottom = -22
	var l := label(title, 40, 900, Color.WHITE)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_constant_override("outline_size", 8)
	l.add_theme_color_override("font_outline_color", Color("2b1a63"))
	fit_text(l, 20)
	ribbon.add_child(l)
	l.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	l.offset_left = Ribbon.TAIL + 14
	l.offset_right = -Ribbon.TAIL - 14
	l.offset_bottom = -Ribbon.DROP
	var x := pill("", 30, PILL_CLOSE)
	x.name = "Close"
	deco.add_child(x)
	x.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	x.offset_left = -38
	x.offset_right = 46
	x.offset_top = -118
	x.offset_bottom = -38
	x.add_child(Icon.new("close", Color.WHITE, 50).pin(Vector2(17, -1)))
	x.pressed.connect(on_close)


## Лента заголовка: плашка и два «хвоста» позади неё.
class Ribbon extends Control:
	const TAIL := 46.0
	const DROP := 20.0
	const MAIN := Color("7a4df0")

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var h := size.y - DROP
		for side in [0, 1]:
			var pts := PackedVector2Array([Vector2(TAIL + 34, DROP), Vector2(0, DROP), Vector2(20, DROP + h * 0.5),
				Vector2(0, size.y), Vector2(TAIL + 34, size.y)])
			var fold := PackedVector2Array([Vector2(TAIL, h - 4), Vector2(TAIL + 34, h - 4), Vector2(TAIL + 34, size.y)])
			if side == 1:
				for i in pts.size():
					pts[i].x = size.x - pts[i].x
				for i in fold.size():
					fold[i].x = size.x - fold[i].x
			draw_colored_polygon(pts, MAIN.darkened(0.35))
			draw_colored_polygon(fold, MAIN.darkened(0.65))
		var plate := StyleBoxFlat.new()
		plate.bg_color = MAIN
		plate.border_color = MAIN.lightened(0.35)
		plate.set_border_width_all(3)
		plate.set_corner_radius_all(16)
		plate.anti_aliasing = true
		draw_style_box(plate, Rect2(TAIL, 0, size.x - TAIL * 2, h))
		var shine := StyleBoxFlat.new()
		shine.bg_color = Color(1, 1, 1, 0.18)
		shine.set_corner_radius_all(10)
		draw_style_box(shine, Rect2(TAIL + 9, 7, size.x - TAIL * 2 - 18, h * 0.32))


## Кнопка-значок (назад, настройки, скины).
static func icon_button(kind: String, sz: float = 84.0, accent: bool = false) -> Button:
	var b := button("", 24, accent)
	b.custom_minimum_size = Vector2(sz, sz)
	var ic := Icon.new(kind, st().ui_text, sz * 0.62)
	b.add_child(ic.pin(Vector2(sz * 0.19, -1)))
	return b


## Счётчик монет игрока: сам обновляется, когда меняется баланс.
class CoinCounter extends HBoxContainer:
	var _label: Label

	func _init(font_size: int = 32) -> void:
		alignment = BoxContainer.ALIGNMENT_END
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_theme_constant_override("separation", 6)
		_label = UIKit.label(str(SaveManager.coins()), font_size, 900, UIKit.gold_text())
		add_child(_label)
		add_child(UIKit.Icon.new("coin", Color("ffc535"), font_size + 8))

	func _ready() -> void:
		SaveManager.coins_changed.connect(_on_coins)

	func _on_coins(n: int) -> void:
		_label.text = str(n)
		pivot_offset = size * 0.5
		scale = Vector2(1.15, 1.15)
		create_tween().tween_property(self, "scale", Vector2.ONE, 0.2)


## Верхняя строка экрана меню: «назад», заголовок, монеты.
static func top_bar(parent: Control, title: String, on_back: Callable) -> HBoxContainer:
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 14)
	bar.custom_minimum_size = Vector2(0, 84)
	parent.add_child(bar)
	var back := icon_button("back")
	back.pressed.connect(on_back)
	bar.add_child(back)
	var t := label(title, 40, 900, st().ui_title)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	t.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	fit_text(t, 20)
	bar.add_child(t)
	var cc := CoinCounter.new(32)
	cc.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.add_child(cc)
	return bar


## Фон меню: небо стиля (тот же шейдер, что в игре).
static func menu_background(parent: Control) -> ColorRect:
	var sky := ColorRect.new()
	sky.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	sky.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/background.gdshader")
	sky.material = mat
	Background.configure_sky(mat, st())
	parent.add_child(sky)
	var veil := ColorRect.new()
	veil.color = Color("050d21b5")
	veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sky.add_child(veil)
	return sky


## v8: прокрутка списка пальцем или мышью прямо по карточкам (кнопкам) и колесом, с инерцией.
## Встроенная прокрутка ScrollContainer не начинается, если палец лёг на кнопку, поэтому
## список прокручиваем сами. moved — касание стало прокруткой: обработчик кнопки его проверяет
## и не срабатывает (иначе отпускание пальца после прокрутки «нажмёт» карточку).
class DragScroll extends Node:
	const THRESHOLD := 14.0
	var scroll: ScrollContainer
	var moved := false
	var _down := false
	var _start := Vector2.ZERO
	var _side := false       # полоса вкладок: прокрутка вбок
	var _start_scroll := 0.0
	var _vel := 0.0
	var _pos := 0.0
	var _last_y := 0.0
	var _last_t := 0

	func _init(sc: ScrollContainer) -> void:
		scroll = sc
		_side = sc.vertical_scroll_mode == ScrollContainer.SCROLL_MODE_DISABLED
		sc.mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _at() -> float:
		return float(scroll.scroll_horizontal if _side else scroll.scroll_vertical)

	func _go(v: float) -> void:
		if _side:
			scroll.scroll_horizontal = int(v)
		else:
			scroll.scroll_vertical = int(v)

	func _along(p: Vector2) -> float:
		return p.x if _side else p.y

	func held() -> bool:
		return _down or absf(_vel) >= 8.0

	func _is_press(e: InputEvent) -> bool:
		return e is InputEventScreenTouch or (e is InputEventMouseButton and (e as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT \
				and e.device != InputEvent.DEVICE_ID_EMULATION)

	func _input(e: InputEvent) -> void:
		if not scroll.is_visible_in_tree():
			return
		if e is InputEventMouseButton and e.pressed and (e as InputEventMouseButton).button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			if scroll.get_global_rect().has_point(e.position):
				_vel = 0.0
				_pos = clampf(_at() + (-90.0 if (e as InputEventMouseButton).button_index == MOUSE_BUTTON_WHEEL_UP else 90.0), 0.0, _max())
				_go(_pos)
			return
		if _is_press(e):
			if e.pressed:
				if scroll.get_global_rect().has_point(e.position):
					_down = true
					moved = false
					_start = e.position
					_start_scroll = _at()
					_pos = _start_scroll
					_vel = 0.0
					_last_y = _along(e.position)
					_last_t = Time.get_ticks_usec()
			elif _down:
				_down = false
				if not moved:
					_vel = 0.0
			return
		var drag := e is InputEventScreenDrag or (e is InputEventMouseMotion and e.device != InputEvent.DEVICE_ID_EMULATION \
				and ((e as InputEventMouseMotion).button_mask & MOUSE_BUTTON_MASK_LEFT) != 0)
		if _down and drag:
			var dy: float = _along(e.position) - _along(_start)
			if not moved and absf(dy) > THRESHOLD:
				moved = true
			if moved:
				var now := Time.get_ticks_usec()
				var dt := maxf(0.001, (now - _last_t) / 1000000.0)
				_vel = lerpf(_vel, -(_along(e.position) - _last_y) / dt, 0.4)
				_last_y = _along(e.position)
				_last_t = now
				_pos = clampf(_start_scroll - dy, 0.0, _max())
				_go(_pos)
				get_viewport().set_input_as_handled()

	func _process(delta: float) -> void:
		if _down or absf(_vel) < 8.0:
			return
		_pos = clampf(_pos + _vel * delta, 0.0, _max())
		_go(_pos)
		_vel *= pow(0.04, delta)
		if _pos <= 0.0 or _pos >= _max():
			_vel = 0.0

	func _max() -> float:
		var c := scroll.get_child(0) as Control if scroll.get_child_count() > 0 else null
		return maxf(0.0, (_along(c.size) if c else 0.0) - _along(scroll.size))


## Подключить прокрутку пальцем к списку. Возвращает её (для проверки moved в обработчиках).
static func drag_scroll(sc: ScrollContainer) -> DragScroll:
	var d := DragScroll.new(sc)
	sc.add_sibling.call_deferred(d)
	return d



## Пульсирующая точка-значок в углу кнопки («есть что купить»).
class Badge extends Control:
	var _t := 0.0

	func _process(delta: float) -> void:
		_t += delta
		queue_redraw()

	func _draw() -> void:
		_paint(self)


	## Рисунок на любом холсте: на экране (self) или в SVG (SvgPen, пак графики).
	func _paint(ci) -> void:
		var k := 1.0 + 0.15 * sin(_t * 5.0)
		ci.draw_circle(Vector2(10, 10), 12 * k, Color(0.02, 0.02, 0.06, 0.8), true, -1.0, true)
		ci.draw_circle(Vector2(10, 10), 9 * k, Color("2bd96b"), true, -1.0, true)


static func add_badge(b: Control) -> void:
	var d := Badge.new()
	d.mouse_filter = Control.MOUSE_FILTER_IGNORE
	d.size = Vector2(20, 20)
	b.add_child(d)
	d.position = Vector2(b.custom_minimum_size.x - 18, -2)


## Аудит: крупный переключатель (стандартный значок CheckButton ~40×24 px — мелко для пальца).
## Значок рисуется один раз в Image (без шейдеров), кэш по цвету.
static var _switch_cache := {}

static func big_toggle(text: String, on: bool, cb: Callable) -> CheckButton:
	var s := st()
	var t := CheckButton.new()
	t.text = text
	t.focus_mode = Control.FOCUS_NONE
	t.button_pressed = on
	t.custom_minimum_size = Vector2(0, 72)
	t.add_theme_font_override("font", s.font(700))
	t.add_theme_font_size_override("font_size", int(28 * s.font_size_scale))
	for k in ["font_color", "font_pressed_color", "font_hover_color", "font_hover_pressed_color", "font_focus_color"]:
		t.add_theme_color_override(k, s.ui_text)
	var on_tex := _switch_icon(true, s.ui_accent)
	var off_tex := _switch_icon(false, Color(s.ui_text, 0.35))
	t.add_theme_icon_override("checked", on_tex)
	t.add_theme_icon_override("unchecked", off_tex)
	t.add_theme_icon_override("checked_mirrored", on_tex)
	t.add_theme_icon_override("unchecked_mirrored", off_tex)
	t.toggled.connect(cb)
	fit_text(t)
	return t


static func _switch_icon(on: bool, col: Color) -> Texture2D:
	var key := "%s_%s" % [on, col.to_html()]
	if _switch_cache.has(key):
		return _switch_cache[key]
	const W := 96
	const H := 52
	var img := Image.create_empty(W, H, false, Image.FORMAT_RGBA8)
	var r := H * 0.5
	var knob_x := (W - r) if on else r
	var track := col if on else Color(col, col.a)
	for y in H:
		for x in W:
			var px := Vector2(x + 0.5, y + 0.5)
			# скруглённая дорожка: расстояние до отрезка между центрами торцов
			var cx := clampf(px.x, r, W - r)
			var d_track := px.distance_to(Vector2(cx, r)) - (r - 1.0)
			var a_track := clampf(0.5 - d_track, 0.0, 1.0)
			var c := Color(track, track.a * a_track)
			var d_knob := px.distance_to(Vector2(knob_x, r)) - (r - 6.0)
			var a_knob := clampf(0.5 - d_knob, 0.0, 1.0)
			if a_knob > 0.0:
				c = c.blend(Color(1, 1, 1, a_knob))
			img.set_pixel(x, y, c)
	var tex := ImageTexture.create_from_image(img)
	_switch_cache[key] = tex
	return tex
