class_name RunHudFx
extends RefCounted
## INFINITE RUN: живые части экрана забега — счётчик с бегущими цифрами, летящие монеты, шкала
## скорости, плашка события, магнитная шторка и картинка поражения. Каждая рисует себя сама одним
## узлом, поэтому на анимации не тратятся новые узлы.

const FONT := preload("res://assets/fonts/RussoOne-Regular.ttf")
const INK := Color(0.02, 0.03, 0.1, 0.85)


## Счётчик метров: цифры прокручиваются, как в механическом одометре.
class Odometer extends Control:
	var px := 66
	var col := Color.WHITE
	var pre := ""
	var post := ""
	var value := 0.0
	var punch := 0.0            # 0..1 — вздрогнуть на круглом числе
	var _w := 0.0
	var _shown := -1.0

	func _init(size_px: int) -> void:
		px = size_px
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		clip_contents = true
		for d in 10:
			_w = maxf(_w, FONT.get_string_size(str(d), HORIZONTAL_ALIGNMENT_LEFT, -1, px).x)

	## Слова вокруг числа берутся из перевода «{n} м».
	func unit(text: String) -> void:
		var i := text.find("{n}")
		pre = text.substr(0, i) if i > 0 else ""
		post = text.substr(i + 3) if i >= 0 else ""

	func put(v: float, delta: float) -> void:
		value = v
		punch = move_toward(punch, 0.0, delta * 2.2)
		if absf(v - _shown) > 0.02 or punch > 0.0:
			_shown = v
			queue_redraw()

	func _draw() -> void:
		var n := maxi(1, str(int(value)).length())
		var f := Magnetism.font(900)
		var up := int(px * 0.5)
		var a := f.get_string_size(pre, HORIZONTAL_ALIGNMENT_LEFT, -1, up).x
		var b := f.get_string_size(post, HORIZONTAL_ALIGNMENT_LEFT, -1, up).x
		var k := 1.0 + 0.14 * sin(punch * PI)
		draw_set_transform(size * 0.5 * (1.0 - k), 0.0, Vector2(k, k))
		var y := size.y * 0.5 + px * 0.36
		var c := col.lerp(Color("ffe27a"), punch)
		# сначала все обводки, потом все цифры: так видеокарта рисует счётчик двумя пачками
		for ink in [true, false]:
			var x := (size.x - a - b - _w * n) * 0.5
			for i in n:
				var p := pow(10.0, n - 1 - i)
				var d := int(value / p) % 10
				var part := fposmod(value / p, 1.0)
				# старшая цифра трогается, только когда младшие подходят к девятке
				var roll := part if i == n - 1 else maxf(0.0, (part - 1.0 + 1.0 / p) * p)
				roll = smoothstep(0.66, 1.0, roll)
				_digit(x + a, y - roll * px * 1.05, d, c, ink)
				if roll > 0.01:
					_digit(x + a, y + (1.0 - roll) * px * 1.05, (d + 1) % 10, c, ink)
				x += _w
		var left := (size.x - a - b - _w * n) * 0.5
		for w in [[pre, left], [post, left + a + _w * n]]:
			if w[0] != "":
				draw_string_outline(f, Vector2(w[1], y), w[0], HORIZONTAL_ALIGNMENT_LEFT, -1, up, 9, INK)
				draw_string(f, Vector2(w[1], y), w[0], HORIZONTAL_ALIGNMENT_LEFT, -1, up, c)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	func _digit(x: float, y: float, d: int, c: Color, ink: bool) -> void:
		var t := str(d)
		var at := Vector2(x + (_w - FONT.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x) * 0.5, y)
		if ink:
			draw_string_outline(FONT, at, t, HORIZONTAL_ALIGNMENT_LEFT, -1, px, 11, INK)
		else:
			draw_string(FONT, at, t, HORIZONTAL_ALIGNMENT_LEFT, -1, px, c)


## Монеты летят от шара к счётчику и крутятся. Не больше восьми сразу.
class CoinFly extends Control:
	signal landed
	const MAX := 8
	var _list: Array[Dictionary] = []

	func _init() -> void:
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func throw(from: Vector2, to: Vector2) -> void:
		if _list.size() < MAX:
			_list.append({"a": from, "b": to, "k": 0.0, "side": randf_range(-90.0, 90.0)})

	func clear() -> void:
		_list.clear()
		queue_redraw()

	func step(delta: float) -> void:
		if _list.is_empty():
			return
		var i := _list.size() - 1
		while i >= 0:
			_list[i]["k"] = float(_list[i]["k"]) + delta * 2.3
			if float(_list[i]["k"]) >= 1.0:
				_list.remove_at(i)
				landed.emit()
			i -= 1
		queue_redraw()

	func _draw() -> void:
		for c in _list:
			var k: float = c["k"]
			var u := k * k * (3.0 - 2.0 * k)
			var a: Vector2 = c["a"]
			var b: Vector2 = c["b"]
			var p := a.lerp(b, u) + Vector2(float(c["side"]), -60.0) * sin(u * PI)
			var r := lerpf(15.0, 19.0, u)
			for j in 3:   # хвост из искр
				var v := maxf(0.0, u - 0.05 * (j + 1))
				var t := a.lerp(b, v) + Vector2(float(c["side"]), -60.0) * sin(v * PI)
				draw_circle(t, 5.0 - j * 1.3, Color(1.0, 0.85, 0.4, 0.45 - j * 0.12))
			var w := maxf(0.16, absf(cos(k * 11.0)))
			draw_set_transform(p, 0.0, Vector2(w, 1.0))
			draw_circle(Vector2.ZERO, r, Color("8a4d05"))
			draw_circle(Vector2.ZERO, r * 0.88, Color("ffc535"))
			draw_circle(Vector2.ZERO, r * 0.6, Color("ffe58a"))
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## Шкала скорости: деления загораются от голубого к огненному.
class SpeedBar extends ColorRect:
	var _k := 0.0
	var _t := 0.0
	var _m := ShaderMaterial.new()

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		_m.shader = preload("res://shaders/run_speedbar.gdshader")
		material = _m

	func put(v: float, fast: bool, delta: float) -> void:
		_k = lerpf(_k, v, 1.0 - exp(-delta * 6.0))
		_t += delta
		_m.set_shader_parameter("k", _k)
		_m.set_shader_parameter("boost", 1.0 if fast else 0.0)
		_m.set_shader_parameter("clock", _t)


## Плашка: имя события или нового мира. Две полосы сходятся с краёв, буквы встают между ними.
class Banner extends Control:
	var _k := 1.0
	var _hold := 1.6
	var _c := Color.WHITE
	var _label: Label
	var _sub: Label

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		visible = false
		anchor_right = 1.0
		anchor_top = 0.13
		anchor_bottom = 0.13
		offset_bottom = 118
		_label = _text(56, 16, 66)
		_sub = _text(24, 80, 30)

	func _text(fs: int, y: float, h: float) -> Label:
		var l := UIKit.label("", fs, 900, Color.WHITE)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		l.anchor_right = 1.0
		l.offset_left = 30
		l.offset_right = -30
		l.offset_top = y
		l.offset_bottom = y + h
		l.add_theme_constant_override("outline_size", 12 if fs > 40 else 7)
		l.add_theme_color_override("font_outline_color", INK)
		add_child(l)
		UIKit.fit_text(l)
		return l

	func open(text: String, sub: String, c: Color, hold: float) -> void:
		_label.text = text
		_label.add_theme_color_override("font_color", c.lerp(Color.WHITE, 0.55))
		_sub.text = sub
		_lay()
		_c = c
		_k = 0.0
		_hold = hold
		visible = true

	# у арабского, хинди и азиатских шрифтов строка выше латинской: плашка растёт под неё
	func _lay() -> void:
		var a := maxf(66.0, _label.get_combined_minimum_size().y)
		var b := maxf(30.0, _sub.get_combined_minimum_size().y)
		_label.offset_top = 16.0 if a <= 66.0 else 6.0
		_label.offset_bottom = _label.offset_top + a
		_sub.offset_top = _label.offset_bottom - (2.0 if a <= 66.0 else 14.0)
		_sub.offset_bottom = _sub.offset_top + b
		offset_bottom = maxf(118.0, _sub.offset_bottom + 8.0) if _sub.text != "" else maxf(118.0, a + 12.0)

	func close() -> void:
		visible = false
		_k = 99.0

	func step(delta: float) -> void:
		if not visible:
			return
		_k += delta
		var a := smoothstep(0.0, 0.28, _k) * (1.0 - smoothstep(_hold, _hold + 0.3, _k))
		if _k > _hold + 0.3:
			visible = false
			return
		_label.pivot_offset = _label.size * 0.5
		_label.scale = Vector2.ONE * (1.0 + 0.5 * exp(-_k * 11.0) - 0.02 * sin(_k * 5.0))
		_label.modulate.a = a
		_sub.modulate.a = a * smoothstep(0.18, 0.4, _k)
		queue_redraw()

	func _draw() -> void:
		var in_k := 1.0 - pow(1.0 - clampf(_k / 0.26, 0.0, 1.0), 3.0)
		var out := smoothstep(_hold, _hold + 0.3, _k)
		var h := size.y * (1.0 - out)
		var y := size.y * 0.5 * out
		var w := size.x * 0.5
		for s in 2:   # левая и правая половины съезжаются к середине
			var x0 := lerpf(-w - 60.0, 0.0, in_k) if s == 0 else lerpf(size.x + 60.0, w, in_k)
			draw_rect(Rect2(x0, y, w + 1.0, h), Color(0.02, 0.03, 0.1, 0.55))
			for e in 2:
				draw_rect(Rect2(x0, y + (h - 5.0) * e, w + 1.0, 5.0), _c)
		if in_k > 0.98 and out < 0.5:   # блик пробегает по плашке
			var u := fposmod(_k * 0.9, 1.4) * size.x
			for j in 3:
				var x := u + j * 26.0
				draw_colored_polygon(PackedVector2Array([Vector2(x, 6), Vector2(x + 12, 6), Vector2(x - 28, h - 6), Vector2(x - 40, h - 6)]), Color(_c, 0.20))


## Магнитная шторка: синяя и красная половины разлетаются, как одинаковые полюса.
class Wipe extends Control:
	var _k := 9.0

	func _init() -> void:
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		visible = false

	func open() -> void:
		_k = 0.0
		visible = true
		queue_redraw()

	func step(delta: float) -> void:
		if not visible:
			return
		_k += delta / 0.5
		visible = _k < 1.0
		queue_redraw()

	func _draw() -> void:
		var u := smoothstep(0.1, 1.0, _k)
		var w := size.x * 0.5
		var go := (w + 80.0) * u * u
		var teeth := 9
		for s in 2:
			var sg := -1.0 if s == 0 else 1.0
			var c := Color("1487ff") if s == 0 else Color("f0283c")
			var x := w + sg * go
			var far := x + sg * (w + 90.0)
			var q := PackedVector2Array([Vector2(far, 0)])
			for i in teeth * 2 + 1:   # зубцы двух половин входят друг в друга
				q.append(Vector2(x + (26.0 if i % 2 == 0 else -26.0), size.y * i / (teeth * 2.0)))
			q.append(Vector2(far, size.y))
			draw_colored_polygon(q, c)
			var edge := PackedVector2Array()
			for i in teeth * 2 + 1:
				edge.append(Vector2(x + (26.0 if i % 2 == 0 else -26.0), size.y * i / (teeth * 2.0)))
			draw_polyline(edge, Color.WHITE, 8.0)
			var t := "N" if s == 0 else "S"
			var ts := FONT.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, 170)
			draw_string(FONT, Vector2(x + sg * w * 0.5 - ts.x * 0.5, size.y * 0.5 + 60.0), t, HORIZONTAL_ALIGNMENT_LEFT, -1, 170, Color(1, 1, 1, 0.9))


## Поражение: своя картинка каждого мира поверх замедленного кадра.
class Defeat extends ColorRect:
	const PAINT := [["36e0ff", "ff3d92"], ["dff8ff", "b04dff"], ["ffe14d", "ff3d5a"], ["ffc04a", "ffffff"], ["ffc414", "ff3a14"]]
	var _k := 9.0
	var _m := ShaderMaterial.new()

	func _init() -> void:
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		_m.shader = preload("res://shaders/run_defeat.gdshader")
		material = _m
		_m.set_shader_parameter("k", 1.0)   # один прозрачный кадр под загрузкой: шейдер собран заранее
		_k = 0.99

	func open(world: int, at: Vector2) -> void:
		_k = 0.0
		visible = true
		_m.set_shader_parameter("k", 0.0)
		_m.set_shader_parameter("style", world)
		_m.set_shader_parameter("main_c", Color(PAINT[world][0]))
		_m.set_shader_parameter("hot_c", Color(PAINT[world][1]))
		_m.set_shader_parameter("at", at / size)
		_m.set_shader_parameter("aspect", size.x / maxf(1.0, size.y))

	func step(real: float) -> void:
		if not visible:
			return
		_k += real / 1.05
		visible = _k < 1.0
		_m.set_shader_parameter("k", _k)
