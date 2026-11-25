class_name SvgPen
extends RefCounted
## Запись рисунка в SVG. Повторяет методы рисования CanvasItem (draw_circle, draw_rect, draw_line,
## draw_polyline, draw_arc, draw_colored_polygon, draw_polygon, draw_texture_rect, draw_string,
## draw_string_outline, draw_style_box, draw_set_transform…), поэтому тот же код, что рисует игру,
## можно направить в SvgPen и получить точную векторную копию (пак графики для Figma).
## Код рисования принимает «холст» без типа (ci), и ему всё равно, экран это или SvgPen.

var _items := PackedStringArray()
var _defs := PackedStringArray()
var _grad_cache := {}
var _next_id := 0
## Положение текущего элемента на листе (сдвиг всего, что рисуется).
var base := Transform2D.IDENTITY
## То, что код задал через draw_set_transform*.
var _xf := Transform2D.IDENTITY
## Общая прозрачность (modulate карточек и т. п.).
var opacity := 1.0
## Для capture: куда на листе ставить снимаемый узел (сдвиг/масштаб × обратное положение на экране).
var root_xf := Transform2D.IDENTITY
var _ids := {}


# --- Структура ---------------------------------------------------------------------------

## Начать группу (в Figma — слой с этим именем). clip — обрезка по прямоугольнику (в координатах base).
func begin(name: String, clip: Rect2 = Rect2()) -> void:
	var id := _uid(name)
	if clip.size != Vector2.ZERO:
		var cid := _uid(name + "_clip")
		var p := clip.position
		_defs.append('<clipPath id="%s"><rect x="%s" y="%s" width="%s" height="%s"%s/></clipPath>' % [
			cid, _n(p.x), _n(p.y), _n(clip.size.x), _n(clip.size.y), _tr(base)])
		_items.append('<g id="%s" clip-path="url(#%s)">' % [id, cid])
	else:
		_items.append('<g id="%s">' % id)


func end() -> void:
	_items.append("</g>")


## Подпись на листе (не часть ассета).
func caption(text: String, pos: Vector2, size: int = 18, color: Color = Color(1, 1, 1, 0.75)) -> void:
	_items.append('<text x="%s" y="%s" font-family="\'Exo 2\'" font-weight="600" font-size="%d"%s>%s</text>' % [
		_n(pos.x), _n(pos.y), size, _fill(color), _esc(text)])


func clear_transform() -> void:
	_xf = Transform2D.IDENTITY


func is_empty() -> bool:
	return _items.is_empty()


func to_svg(w: float, h: float, bg: Color = Color(0, 0, 0, 0)) -> String:
	var out := PackedStringArray()
	out.append('<svg xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink" width="%s" height="%s" viewBox="0 0 %s %s">' % [
		_n(w), _n(h), _n(w), _n(h)])
	if not _defs.is_empty():
		out.append("<defs>")
		out.append_array(_defs)
		out.append("</defs>")
	if bg.a > 0.0:
		out.append('<rect id="background" width="%s" height="%s"%s/>' % [_n(w), _n(h), _fill(bg)])
	out.append_array(_items)
	out.append("</svg>")
	return "\n".join(out)


func save(path: String, w: float, h: float, bg: Color = Color(0, 0, 0, 0)) -> bool:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		push_error("[SvgPen] не удалось записать %s" % path)
		return false
	f.store_string(to_svg(w, h, bg))
	f.close()
	return true


# --- Методы CanvasItem ------------------------------------------------------------------------

func draw_set_transform(position: Vector2, rotation: float = 0.0, scale: Vector2 = Vector2.ONE) -> void:
	_xf = Transform2D(rotation, scale, 0.0, position)


func draw_set_transform_matrix(xform: Transform2D) -> void:
	_xf = xform


func draw_circle(position: Vector2, radius: float, color: Color, filled: bool = true, width: float = -1.0, _aa: bool = false) -> void:
	if radius <= 0.0 or color.a <= 0.0:
		return
	var paint := _fill(color) if filled else _stroke(color, width)
	_items.append('<circle cx="%s" cy="%s" r="%s"%s%s/>' % [_n(position.x), _n(position.y), _n(radius), paint, _tr()])


func draw_rect(rect: Rect2, color: Color, filled: bool = true, width: float = -1.0, _aa: bool = false) -> void:
	if color.a <= 0.0:
		return
	rect = rect.abs()
	var paint := _fill(color) if filled else _stroke(color, width)
	_items.append('<rect x="%s" y="%s" width="%s" height="%s"%s%s/>' % [
		_n(rect.position.x), _n(rect.position.y), _n(rect.size.x), _n(rect.size.y), paint, _tr()])


func draw_line(from: Vector2, to: Vector2, color: Color, width: float = -1.0, _aa: bool = false) -> void:
	if color.a <= 0.0:
		return
	_items.append('<line x1="%s" y1="%s" x2="%s" y2="%s"%s%s/>' % [
		_n(from.x), _n(from.y), _n(to.x), _n(to.y), _stroke(color, width), _tr()])


func draw_dashed_line(from: Vector2, to: Vector2, color: Color, width: float = -1.0, dash: float = 2.0, _aligned: bool = true, _aa: bool = false) -> void:
	if color.a <= 0.0:
		return
	_items.append('<line x1="%s" y1="%s" x2="%s" y2="%s"%s stroke-dasharray="%s %s"%s/>' % [
		_n(from.x), _n(from.y), _n(to.x), _n(to.y), _stroke(color, width), _n(dash), _n(dash), _tr()])


func draw_polyline(points: PackedVector2Array, color: Color, width: float = -1.0, _aa: bool = false) -> void:
	if points.size() < 2 or color.a <= 0.0:
		return
	var closed := points.size() > 2 and points[0].is_equal_approx(points[points.size() - 1])
	var pts := points
	if closed:
		pts = points.slice(0, points.size() - 1)
	_items.append('<%s points="%s"%s stroke-linejoin="round"%s/>' % [
		"polygon" if closed else "polyline", _pts(pts), _stroke(color, width), _tr()])


func draw_multiline(points: PackedVector2Array, color: Color, width: float = -1.0, _aa: bool = false) -> void:
	for i in range(0, points.size() - 1, 2):
		draw_line(points[i], points[i + 1], color, width)


func draw_arc(center: Vector2, radius: float, start_angle: float, end_angle: float, point_count: int, color: Color,
		width: float = -1.0, _aa: bool = false) -> void:
	if color.a <= 0.0 or radius <= 0.0:
		return
	var span := end_angle - start_angle
	if absf(span) >= TAU - 0.001:
		_items.append('<circle cx="%s" cy="%s" r="%s"%s%s/>' % [_n(center.x), _n(center.y), _n(radius), _stroke(color, width), _tr()])
		return
	var p0 := center + Vector2(cos(start_angle), sin(start_angle)) * radius
	var p1 := center + Vector2(cos(end_angle), sin(end_angle)) * radius
	var large := 1 if absf(span) > PI else 0
	var sweep := 1 if span > 0.0 else 0
	_items.append('<path d="M %s %s A %s %s 0 %d %d %s %s"%s%s/>' % [
		_n(p0.x), _n(p0.y), _n(radius), _n(radius), large, sweep, _n(p1.x), _n(p1.y), _stroke(color, width), _tr()])


func draw_colored_polygon(points: PackedVector2Array, color: Color, _uvs: PackedVector2Array = PackedVector2Array(),
		_texture: Texture2D = null) -> void:
	if points.size() < 3 or color.a <= 0.0:
		return
	_items.append('<polygon points="%s"%s%s/>' % [_pts(points), _fill(color), _tr()])


## Цвет на каждой вершине: в SVG такого нет, берём линейный градиент между двумя самыми разными вершинами.
func draw_polygon(points: PackedVector2Array, colors: PackedColorArray, uvs: PackedVector2Array = PackedVector2Array(),
		texture: Texture2D = null) -> void:
	if points.size() < 3 or colors.is_empty():
		return
	if colors.size() == 1:
		draw_colored_polygon(points, colors[0], uvs, texture)
		return
	var bi := 0
	var bj := 0
	var best := -1.0
	for i in colors.size():
		for j in range(i + 1, colors.size()):
			var d := _cdist(colors[i], colors[j])
			if d > best:
				best = d
				bi = i
				bj = j
	if best < 0.01:
		draw_colored_polygon(points, colors[0])
		return
	var gid := _uid("grad")
	var a := points[bi]
	var b := points[bj]
	_defs.append('<linearGradient id="%s" gradientUnits="userSpaceOnUse" x1="%s" y1="%s" x2="%s" y2="%s">%s%s</linearGradient>' % [
		gid, _n(a.x), _n(a.y), _n(b.x), _n(b.y), _stop(0.0, colors[bi]), _stop(1.0, colors[bj])])
	_items.append('<polygon points="%s" fill="url(#%s)"%s%s/>' % [_pts(points), gid, _op(), _tr()])


func draw_texture_rect(texture: Texture2D, rect: Rect2, _tile: bool, modulate: Color = Color.WHITE, _transpose: bool = false) -> void:
	if texture == null or modulate.a <= 0.0:
		return
	rect = rect.abs()
	var paint := ""
	if texture is GradientTexture2D:
		paint = ' fill="url(#%s)"' % _gradient_tex(texture as GradientTexture2D, modulate)
	elif texture is GradientTexture1D:
		paint = ' fill="url(#%s)"' % _gradient_1d(texture as GradientTexture1D, modulate)
	else:
		_image(texture, rect, modulate)
		return
	_items.append('<rect x="%s" y="%s" width="%s" height="%s"%s%s%s/>' % [
		_n(rect.position.x), _n(rect.position.y), _n(rect.size.x), _n(rect.size.y), paint, _op(), _tr()])


## Часть картинки (src_rect) в прямоугольник rect: вырезаем часть и вставляем PNG.
func draw_texture_rect_region(texture: Texture2D, rect: Rect2, src_rect: Rect2, modulate: Color = Color.WHITE,
		_transpose: bool = false, _clip_uv: bool = true) -> void:
	if texture == null or modulate.a <= 0.0:
		return
	var img := texture.get_image()
	if img == null or img.is_empty():
		return
	var r := Rect2i(src_rect).intersection(Rect2i(Vector2i.ZERO, img.get_size()))
	if r.size.x <= 0 or r.size.y <= 0:
		return
	_image(ImageTexture.create_from_image(img.get_region(r)), rect.abs(), modulate)


func draw_texture(texture: Texture2D, position: Vector2, modulate: Color = Color.WHITE) -> void:
	if texture:
		draw_texture_rect(texture, Rect2(position, texture.get_size()), false, modulate)


func draw_string(font: Font, pos: Vector2, text: String, alignment: int = HORIZONTAL_ALIGNMENT_LEFT, width: float = -1.0,
		font_size: int = 16, modulate: Color = Color.WHITE, _j: int = 3, _d: int = 0, _o: int = 0, _ov: float = 0.0) -> void:
	if text.strip_edges() == "" or modulate.a <= 0.0:
		return
	_items.append(_text(font, pos, text, alignment, width, font_size, modulate, 0))


func draw_string_outline(font: Font, pos: Vector2, text: String, alignment: int = HORIZONTAL_ALIGNMENT_LEFT, width: float = -1.0,
		font_size: int = 16, size: int = 1, modulate: Color = Color.WHITE, _j: int = 3, _d: int = 0, _o: int = 0, _ov: float = 0.0) -> void:
	if text.strip_edges() == "" or modulate.a <= 0.0 or size <= 0:
		return
	_items.append(_text(font, pos, text, alignment, width, font_size, modulate, size))


func draw_style_box(style_box: StyleBox, rect: Rect2) -> void:
	if not (style_box is StyleBoxFlat):
		return
	var sb := style_box as StyleBoxFlat
	var r := Rect2(rect.position - Vector2(sb.expand_margin_left, sb.expand_margin_top),
			rect.size + Vector2(sb.expand_margin_left + sb.expand_margin_right, sb.expand_margin_top + sb.expand_margin_bottom))
	var rad := float(sb.corner_radius_top_left)
	rad = minf(rad, minf(r.size.x, r.size.y) * 0.5)
	if sb.shadow_size > 0 and sb.shadow_color.a > 0.0:
		var fid := _uid("shadow")
		_defs.append('<filter id="%s" x="-50%%" y="-50%%" width="200%%" height="200%%"><feGaussianBlur stdDeviation="%s"/></filter>' % [
			fid, _n(sb.shadow_size * 0.5)])
		var sr := Rect2(r.position + sb.shadow_offset, r.size)
		_items.append('<rect x="%s" y="%s" width="%s" height="%s" rx="%s"%s filter="url(#%s)"%s/>' % [
			_n(sr.position.x), _n(sr.position.y), _n(sr.size.x), _n(sr.size.y), _n(rad), _fill(sb.shadow_color), fid, _tr()])
	if sb.draw_center and sb.bg_color.a > 0.0:
		_items.append('<rect x="%s" y="%s" width="%s" height="%s" rx="%s"%s%s/>' % [
			_n(r.position.x), _n(r.position.y), _n(r.size.x), _n(r.size.y), _n(rad), _fill(sb.bg_color), _tr()])
	var bw := float(maxi(maxi(sb.border_width_left, sb.border_width_right), maxi(sb.border_width_top, sb.border_width_bottom)))
	if bw > 0.0 and sb.border_color.a > 0.0:
		var ir := r.grow(-bw * 0.5)
		_items.append('<rect x="%s" y="%s" width="%s" height="%s" rx="%s"%s%s/>' % [
			_n(ir.position.x), _n(ir.position.y), _n(ir.size.x), _n(ir.size.y), _n(maxf(0.0, rad - bw * 0.5)), _stroke(sb.border_color, bw), _tr()])


# --- Снимок интерфейса (дерево Control → SVG) -------------------------------------------

## Записать видимое дерево интерфейса: панели и кнопки (их стили), надписи (живой текст),
## значки и карточки (через их _paint), цветные прямоугольники. 3D-превью (SubViewport) — картинкой.
func capture(node: Node, alpha: float = 1.0) -> void:
	if node is CanvasLayer:
		if not (node as CanvasLayer).visible:
			return
		for ch in node.get_children():
			capture(ch, alpha)
		return
	if not (node is CanvasItem):
		for ch in node.get_children():
			capture(ch, alpha)
		return
	var ci := node as CanvasItem
	if not ci.visible:
		return
	var a := alpha * ci.modulate.a
	if a <= 0.01:
		return
	if not (node is Control):
		for ch in node.get_children():
			capture(ch, a)
		return
	var c := node as Control
	base = root_xf * c.get_global_transform()
	_xf = Transform2D.IDENTITY
	opacity = a * c.self_modulate.a
	var r := Rect2(Vector2.ZERO, c.size)
	begin(str(c.name), r if c.clip_contents else Rect2())
	_paint_control(c, r)
	_xf = Transform2D.IDENTITY
	for ch in c.get_children():
		capture(ch, a)
	end()


func _paint_control(c: Control, r: Rect2) -> void:
	if c.has_method("_paint"):
		c.call("_paint", self)
		return
	if c is Button:
		var b := c as Button
		var sb := b.get_theme_stylebox("disabled" if b.disabled else "normal")
		if sb and not b.flat:
			draw_style_box(sb, r)
		if b.text != "":
			_label_like(b, b.text, r, HORIZONTAL_ALIGNMENT_CENTER, VERTICAL_ALIGNMENT_CENTER, false,
					"font_disabled_color" if b.disabled else "font_color")
		return
	if c is PanelContainer or c is Panel:
		var sbp := c.get_theme_stylebox("panel")
		if sbp:
			draw_style_box(sbp, r)
		return
	if c is Label:
		var l := c as Label
		var txt := l.text.to_upper() if l.uppercase else l.text
		_label_like(l, txt, r, l.horizontal_alignment, l.vertical_alignment, l.autowrap_mode != TextServer.AUTOWRAP_OFF)
		return
	if c is ColorRect:
		var cr := c as ColorRect
		if cr.material is ShaderMaterial:
			_sky(r)
		else:
			draw_rect(r, cr.color)
		return
	if c is TextureRect:
		var tr := c as TextureRect
		if tr.texture:
			draw_texture_rect(tr.texture, r, false, tr.self_modulate)
		return
	if c is SubViewportContainer:
		for ch in c.get_children():
			if ch is SubViewport:
				_image((ch as SubViewport).get_texture(), r, Color.WHITE)
		return
	if c is Range and c.get_class() in ["HSlider", "ProgressBar"]:
		var rg := c as Range
		var k := clampf((rg.value - rg.min_value) / maxf(0.001, rg.max_value - rg.min_value), 0.0, 1.0)
		var bg := c.get_theme_stylebox("slider" if c is HSlider else "background")
		var fg := c.get_theme_stylebox("grabber_area" if c is HSlider else "fill")
		var tr2 := Rect2(0, r.size.y * 0.5 - 6, r.size.x, 12) if c is HSlider else r
		if bg:
			draw_style_box(bg, tr2)
		if fg:
			draw_style_box(fg, Rect2(tr2.position, Vector2(tr2.size.x * k, tr2.size.y)))


## Небо меню (шейдер) — вертикальный градиент цветов мира.
func _sky(r: Rect2) -> void:
	var st := TrackStyles.current()
	var gid := _uid("sky")
	_defs.append('<linearGradient id="%s" x1="0" y1="0" x2="0" y2="1">%s%s</linearGradient>' % [
		gid, _stop(0.0, st.sky_top), _stop(1.0, st.sky_bottom)])
	_items.append('<rect x="0" y="0" width="%s" height="%s" fill="url(#%s)"%s%s/>' % [_n(r.size.x), _n(r.size.y), gid, _op(), _tr()])


## Текст надписи/кнопки с выравниванием, переносом строк, контуром и тенью как в Label.
func _label_like(c: Control, text: String, r: Rect2, h_align: int, v_align: int, wrap: bool, color_key: String = "font_color") -> void:
	if text.strip_edges() == "":
		return
	var f := c.get_theme_font("font")
	var fs := c.get_theme_font_size("font_size")
	var col := c.get_theme_color(color_key)
	var oc := c.get_theme_color("font_outline_color")
	var osz := c.get_theme_constant("outline_size")
	var shc := c.get_theme_color("font_shadow_color")
	var sho := Vector2(c.get_theme_constant("shadow_offset_x"), c.get_theme_constant("shadow_offset_y"))
	var spacing := float(c.get_theme_constant("line_spacing")) if c is Label else 0.0
	var inner := r
	var sb: StyleBox = c.get_theme_stylebox("normal")
	if sb:
		inner = Rect2(r.position + Vector2(sb.get_margin(SIDE_LEFT), sb.get_margin(SIDE_TOP)),
				r.size - Vector2(sb.get_margin(SIDE_LEFT) + sb.get_margin(SIDE_RIGHT), sb.get_margin(SIDE_TOP) + sb.get_margin(SIDE_BOTTOM)))
	var lines := PackedStringArray()
	for para in text.split("\n"):
		if wrap:
			lines.append_array(_wrap(para, f, fs, inner.size.x))
		else:
			lines.append(para)
	var lh := f.get_height(fs) + spacing
	var total := lh * lines.size() - spacing
	var y0 := inner.position.y
	if v_align == VERTICAL_ALIGNMENT_CENTER:
		y0 += (inner.size.y - total) * 0.5
	elif v_align == VERTICAL_ALIGNMENT_BOTTOM:
		y0 += inner.size.y - total
	var asc := f.get_ascent(fs)
	for i in lines.size():
		var line := lines[i]
		var p := Vector2(inner.position.x, y0 + i * lh + asc)
		var al := h_align if h_align != HORIZONTAL_ALIGNMENT_FILL else HORIZONTAL_ALIGNMENT_LEFT
		if shc.a > 0.0 and sho != Vector2.ZERO:
			draw_string(f, p + sho, line, al, inner.size.x, fs, shc)
		if osz > 0 and oc.a > 0.0:
			draw_string_outline(f, p, line, al, inner.size.x, fs, osz, oc)
		draw_string(f, p, line, al, inner.size.x, fs, col)


static func _wrap(s: String, f: Font, fs: int, w: float) -> PackedStringArray:
	var out := PackedStringArray()
	var line := ""
	for word in s.split(" "):
		var t := word if line == "" else line + " " + word
		if line != "" and f.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > w:
			out.append(line)
			line = word
		else:
			line = t
	if line != "":
		out.append(line)
	return out


# --- Внутреннее ------------------------------------------------------------------------------

func _uid(name: String) -> String:
	var clean := ""
	for ch in name:
		clean += ch if (ch >= "a" and ch <= "z") or (ch >= "A" and ch <= "Z") or (ch >= "0" and ch <= "9") or ch == "_" or ch == "-" else "_"
	if clean == "" or (clean[0] >= "0" and clean[0] <= "9"):
		clean = "e_" + clean
	if not _ids.has(clean):
		_ids[clean] = 1
		return clean
	_ids[clean] += 1
	return "%s_%d" % [clean, _ids[clean]]


func _n(v: float) -> String:
	var s := "%.2f" % v
	if s.contains("."):
		s = s.rstrip("0").rstrip(".")
	return "0" if s == "-0" else s


func _pts(points: PackedVector2Array) -> String:
	var parts := PackedStringArray()
	for p in points:
		parts.append("%s,%s" % [_n(p.x), _n(p.y)])
	return " ".join(parts)


func _hex(c: Color) -> String:
	return "#" + Color(clampf(c.r, 0, 1), clampf(c.g, 0, 1), clampf(c.b, 0, 1)).to_html(false)


func _fill(c: Color) -> String:
	var a := clampf(c.a, 0.0, 1.0) * opacity
	return ' fill="%s"%s' % [_hex(c), (' fill-opacity="%s"' % _n(a)) if a < 0.999 else ""]


func _stroke(c: Color, width: float) -> String:
	var a := clampf(c.a, 0.0, 1.0) * opacity
	return ' fill="none" stroke="%s" stroke-width="%s"%s' % [_hex(c), _n(width if width > 0.0 else 1.0),
			(' stroke-opacity="%s"' % _n(a)) if a < 0.999 else ""]


func _op() -> String:
	return (' opacity="%s"' % _n(opacity)) if opacity < 0.999 else ""


func _stop(off: float, c: Color) -> String:
	return '<stop offset="%s" stop-color="%s" stop-opacity="%s"/>' % [_n(off), _hex(c), _n(clampf(c.a, 0.0, 1.0))]


func _cdist(a: Color, b: Color) -> float:
	return absf(a.r - b.r) + absf(a.g - b.g) + absf(a.b - b.b) + absf(a.a - b.a)


## Итоговое преобразование элемента (лист × то, что задал код).
func _tr(extra: Transform2D = Transform2D.IDENTITY) -> String:
	var t := base * _xf if extra == Transform2D.IDENTITY else extra
	if t.is_equal_approx(Transform2D.IDENTITY):
		return ""
	if t.x.is_equal_approx(Vector2.RIGHT) and t.y.is_equal_approx(Vector2.DOWN):
		return ' transform="translate(%s %s)"' % [_n(t.origin.x), _n(t.origin.y)]
	return ' transform="matrix(%s %s %s %s %s %s)"' % [_n(t.x.x), _n(t.x.y), _n(t.y.x), _n(t.y.y), _n(t.origin.x), _n(t.origin.y)]


func _gradient_tex(t: GradientTexture2D, modulate: Color) -> String:
	var key := "%d|%s" % [t.get_instance_id(), modulate.to_html()]
	if _grad_cache.has(key):
		return _grad_cache[key]
	var g := t.gradient
	var id := _uid("glow" if t.fill == GradientTexture2D.FILL_RADIAL else "band")
	var stops := _stops(g, modulate)
	if t.fill == GradientTexture2D.FILL_RADIAL:
		var r := t.fill_from.distance_to(t.fill_to)
		_defs.append('<radialGradient id="%s" cx="%s" cy="%s" r="%s">%s</radialGradient>' % [
			id, _n(t.fill_from.x), _n(t.fill_from.y), _n(r), stops])
	else:
		_defs.append('<linearGradient id="%s" x1="%s" y1="%s" x2="%s" y2="%s">%s</linearGradient>' % [
			id, _n(t.fill_from.x), _n(t.fill_from.y), _n(t.fill_to.x), _n(t.fill_to.y), stops])
	_grad_cache[key] = id
	return id


func _gradient_1d(t: GradientTexture1D, modulate: Color) -> String:
	var id := _uid("band")
	_defs.append('<linearGradient id="%s" x1="0" y1="0" x2="1" y2="0">%s</linearGradient>' % [id, _stops(t.gradient, modulate)])
	return id


func _stops(g: Gradient, modulate: Color) -> String:
	var s := ""
	if g == null:
		return _stop(0.0, modulate) + _stop(1.0, modulate)
	for i in g.get_point_count():
		s += _stop(g.get_offset(i), g.get_color(i) * modulate)
	return s


func _image(texture: Texture2D, rect: Rect2, modulate: Color) -> void:
	var img := texture.get_image()
	if img == null or img.is_empty():
		return
	img = img.duplicate()
	if img.is_compressed():
		img.decompress()
	var b64 := Marshalls.raw_to_base64(img.save_png_to_buffer())
	_items.append('<image x="%s" y="%s" width="%s" height="%s" preserveAspectRatio="none" xlink:href="data:image/png;base64,%s"%s%s/>' % [
		_n(rect.position.x), _n(rect.position.y), _n(rect.size.x), _n(rect.size.y), b64,
		(' opacity="%s"' % _n(modulate.a * opacity)) if modulate.a * opacity < 0.999 else "", _tr()])


## Шрифт → [семейство, насыщенность, «утолщение»] (как в Figma: Exo 2 900 и т. п.).
## У шрифтов без жирного начертания игра утолщает буквы (variation_embolden) — в SVG это обводка тем же цветом.
static func font_info(font: Font) -> Array:
	var w := 400
	var emb := 0.0
	var f := font
	var tag := TextServerManager.get_primary_interface().name_to_tag("wght")
	if f is FontVariation:
		var fv := f as FontVariation
		if fv.variation_opentype.has(tag):
			w = int(fv.variation_opentype[tag])
		emb = fv.variation_embolden
		f = fv.base_font
	var family := "Exo 2"
	if f is FontFile:
		var ff := f as FontFile
		if ff.font_name != "":
			family = ff.font_name
		# У вариативного шрифта имя бывает с начертанием по умолчанию («Rubik Light») — нужно семейство.
		for suffix in [" ExtraLight", " Light", " Thin", " Regular", " Medium", " SemiBold", " ExtraBold", " Bold", " Black"]:
			if family.ends_with(suffix):
				family = family.trim_suffix(suffix)
				break
	return [family, w, emb]


## outline > 0 — контур надписи (draw_string_outline), иначе заливка.
func _text(font: Font, pos: Vector2, text: String, alignment: int, width: float, font_size: int, color: Color, outline: int) -> String:
	var info := font_info(font)
	var anchor := ""
	var x := pos.x
	if width > 0.0 and alignment == HORIZONTAL_ALIGNMENT_CENTER:
		anchor = ' text-anchor="middle"'
		x = pos.x + width * 0.5
	elif width > 0.0 and alignment == HORIZONTAL_ALIGNMENT_RIGHT:
		anchor = ' text-anchor="end"'
		x = pos.x + width
	var emb := float(info[2]) * font_size / 16.0
	var paint := ""
	if outline > 0:
		paint = _stroke(color, float(outline) + emb) + ' stroke-linejoin="round"'
	else:
		paint = _fill(color)
		if emb > 0.05:
			var a := clampf(color.a, 0.0, 1.0) * opacity
			paint += ' stroke="%s" stroke-width="%s" stroke-linejoin="round"%s' % [_hex(color), _n(emb), (' stroke-opacity="%s"' % _n(a)) if a < 0.999 else ""]
	return '<text x="%s" y="%s" font-family="\'%s\'" font-weight="%d" font-size="%d"%s%s%s>%s</text>' % [
		_n(x), _n(pos.y), _esc(str(info[0])), int(info[1]), font_size, anchor, paint, _tr(), _esc(text)]


static func _esc(s: String) -> String:
	return s.replace("&", "&amp;").replace("<", "&lt;").replace(">", "&gt;").replace('"', "&quot;")
