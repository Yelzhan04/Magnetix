class_name RunHud
extends CanvasLayer
## INFINITE RUN: экран забега — метры, рекорд, скорость, монеты, заряд, активные бонусы, пауза,
## подсказки и короткие сообщения. Окна паузы и итогов тоже здесь.

signal pause_pressed
signal resume_pressed
signal restart_pressed
signal menu_pressed

const SLOTS := {"shield": Color("5ad7ff"), "magnet": Color("ffc535"), "speed": Color("ff8a1f"),
	"phase": Color("b45cff"), "double": Color("ffe14d"), "over": Color("29ffd1")}

var root := Control.new()
var _play := Control.new()
var _dist: Label
var _record: Label
var _bar: ProgressBar
var _coins: Label
var _speed: Label
var _charge: Gauge
var _slots := {}
var _toast: Label
var _toast_sub: Label
var _toast_tw: Tween
var _tip: PanelContainer
var _tip_label: Label
var _signs: Array[PanelContainer] = []
var _vignette: ColorRect
var _vig_k := 0.0
var _overlay: Control
var _shown := {}
var _count: Label


## Кружок с дугой: заряд перегрузки или остаток бонуса.
class Gauge extends Control:
	var icon := "bolt"
	var col := Color.WHITE
	var k := 0.0:
		set(v):
			if absf(v - k) > 0.004:
				k = v
				queue_redraw()

	func _init(kind: String, c: Color, sz: float) -> void:
		icon = kind
		col = c
		custom_minimum_size = Vector2(sz, sz)
		size = custom_minimum_size
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(UIKit.Icon.new(kind, c, sz * 0.52).pin(Vector2(sz * 0.24, -1)))

	func _draw() -> void:
		var c := size * 0.5
		var r := c.x - 4.0
		draw_circle(c, r, Color(0.02, 0.04, 0.12, 0.72), true, -1.0, true)
		draw_arc(c, r, 0.0, TAU, 40, Color(1, 1, 1, 0.16), 5.0, true)
		if k > 0.005:
			draw_arc(c, r, -PI * 0.5, -PI * 0.5 + TAU * k, 40, col, 6.0, true)


func _ready() -> void:
	layer = 10
	process_mode = Node.PROCESS_MODE_ALWAYS
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.layout_direction = Control.LAYOUT_DIRECTION_LTR
	add_child(root)
	_vignette = ColorRect.new()
	_vignette.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var vm := ShaderMaterial.new()
	vm.shader = preload("res://shaders/run_vignette.gdshader")
	_vignette.material = vm
	_vignette.visible = false
	root.add_child(_vignette)
	_play.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_play.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_play.visible = false
	root.add_child(_play)
	_build()


func _build() -> void:
	var y := maxf(18.0, UIKit.inset() + 6.0)
	var pause := UIKit.icon_button("pause", 76)
	pause.pressed.connect(func() -> void: pause_pressed.emit())
	_play.add_child(pause)
	pause.position = Vector2(20, y)

	_dist = _label("0", 66, Vector2(0.5, 0), Vector2(-190, y - 12), Vector2(380, 78))
	_dist.add_theme_font_override("font", preload("res://assets/fonts/RussoOne-Regular.ttf"))
	_bar = ProgressBar.new()
	_bar.show_percentage = false
	for part in ["background", "fill"]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(1, 1, 1, 0.18) if part == "background" else Color("ffd34d")
		sb.set_corner_radius_all(4)
		_bar.add_theme_stylebox_override(part, sb)
	_bar.max_value = 1.0
	_bar.step = 0.001
	_play.add_child(_bar)
	_bar.anchor_left = 0.5
	_bar.anchor_right = 0.5
	_bar.offset_left = -110
	_bar.offset_right = 110
	_bar.offset_top = y + 70
	_bar.offset_bottom = y + 78
	_record = _label("", 22, Vector2(0.5, 0), Vector2(-190, y + 80), Vector2(380, 30))
	_record.add_theme_color_override("font_color", Color("ffe195"))

	var icon := UIKit.Icon.new("coin", Color("ffc535"), 40)
	_play.add_child(icon)
	icon.anchor_left = 1.0
	icon.anchor_right = 1.0
	icon.offset_left = -60
	icon.offset_right = -20
	icon.offset_top = y + 4
	icon.offset_bottom = y + 44
	_coins = _label("0", 36, Vector2(1, 0), Vector2(-200, y), Vector2(132, 46), HORIZONTAL_ALIGNMENT_RIGHT)
	_coins.add_theme_color_override("font_color", Color("ffd34d"))
	_speed = _label("", 22, Vector2(1, 0), Vector2(-200, y + 48), Vector2(180, 30), HORIZONTAL_ALIGNMENT_RIGHT)
	_charge = Gauge.new("orb", Color("29ffd1"), 76)
	_play.add_child(_charge)
	_charge.position = Vector2(20, y + 92)
	for kind in SLOTS:
		var g := Gauge.new({"over": "bolt"}.get(kind, kind), SLOTS[kind], 76)
		g.anchor_left = 1.0
		g.anchor_right = 1.0
		g.visible = false
		_play.add_child(g)
		_slots[kind] = g

	_toast = _label("", 50, Vector2(0.5, 0.25), Vector2(-340, -40), Vector2(680, 64))
	_toast_sub = _label("", 27, Vector2(0.5, 0.25), Vector2(-340, 24), Vector2(680, 40))
	_count = _label("", 150, Vector2(0.5, 0.42), Vector2(-200, -100), Vector2(400, 200))
	for l: Label in [_toast, _toast_sub, _count]:
		l.modulate.a = 0.0
	UIKit.fit_text(_toast)
	UIKit.fit_text(_toast_sub)

	_tip = _panel(Color("ffd34d"))
	_tip.anchor_left = 0.5
	_tip.anchor_right = 0.5
	_tip.anchor_top = 0.8
	_tip.anchor_bottom = 0.8
	_tip.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_tip.custom_minimum_size = Vector2(560, 0)
	_tip_label = UIKit.label("", 28, 800, Color.WHITE)
	_tip_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_tip_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_tip.add_child(_tip_label)
	_tip.modulate.a = 0.0

	for i in 2:   # указатели миров у развилки
		var p := _panel(Color.WHITE)
		p.anchor_left = float(i)
		p.anchor_right = float(i)
		p.anchor_top = 0.36
		p.anchor_bottom = 0.36
		p.grow_horizontal = Control.GROW_DIRECTION_END if i == 0 else Control.GROW_DIRECTION_BEGIN
		p.offset_left = 16 if i == 0 else -16
		p.offset_right = p.offset_left
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 0)
		p.add_child(v)
		var l := UIKit.label("", 26, 900, Color.WHITE)
		l.name = "Name"
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.custom_minimum_size = Vector2(250, 0)
		UIKit.fit_text(l)
		v.add_child(l)
		p.modulate.a = 0.0
		_signs.append(p)


func _panel(c: Color) -> PanelContainer:
	var p := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.03, 0.05, 0.14, 0.82)
	sb.border_color = c
	sb.set_border_width_all(3)
	sb.set_corner_radius_all(20)
	sb.anti_aliasing = true
	sb.set_content_margin_all(14)
	p.add_theme_stylebox_override("panel", sb)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_play.add_child(p)
	return p


func _label(text: String, fs: int, anchor: Vector2, at: Vector2, sz: Vector2, align := HORIZONTAL_ALIGNMENT_CENTER) -> Label:
	var l := UIKit.label(text, fs, 900, Color.WHITE)
	l.horizontal_alignment = align
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_constant_override("outline_size", maxi(6, fs / 6))
	l.add_theme_color_override("font_outline_color", Color(0.02, 0.03, 0.1, 0.85))
	_play.add_child(l)
	l.anchor_left = anchor.x
	l.anchor_right = anchor.x
	l.anchor_top = anchor.y
	l.anchor_bottom = anchor.y
	l.offset_left = at.x
	l.offset_top = at.y
	l.offset_right = at.x + sz.x
	l.offset_bottom = at.y + sz.y
	l.pivot_offset = sz * 0.5
	return l


func show_play(on: bool) -> void:
	_play.visible = on
	if on:
		_shown.clear()
		hide_tip()
		for p in _signs:
			p.modulate.a = 0.0
		_toast.modulate.a = 0.0
		_toast_sub.modulate.a = 0.0


## Надпись меняется, только когда изменилось число: пересборка текста каждый кадр не нужна.
func _put(l: Label, key: String, value: int, text: Callable) -> void:
	if _shown.get(key, -1) != value:
		_shown[key] = value
		l.text = text.call()


func refresh(sim: RunSim, best: int, delta: float) -> void:
	var m := int(sim.distance())
	_put(_dist, "m", m, func() -> String: return Loc.t("HUD_METERS", {"n": m}))
	_put(_coins, "c", sim.coins, func() -> String: return str(sim.coins))
	var kmh := int(sim.speed * 3.6)
	_put(_speed, "v", kmh, func() -> String: return Loc.t("RUN_KMH", {"n": kmh}))
	var record := best > 0 and m <= best
	_put(_record, "r", best if record else -2, func() -> String:
		return Loc.t("HUD_RECORD_M", {"n": best}) if record else (Loc.t("HUD_NEW_RECORD") if best > 0 else ""))
	_bar.visible = best > 0
	_bar.value = clampf(float(m) / maxf(1.0, best), 0.0, 1.0)
	_charge.k = 1.0 if sim.fx["over"] > 0.0 else float(sim.charge) / RunSim.CHARGE_MAX
	var y := maxf(18.0, UIKit.inset() + 6.0) + 92.0
	for kind in _slots:
		var g: Gauge = _slots[kind]
		var left: float = (1.0 if sim.shield else 0.0) if kind == "shield" else float(sim.fx[kind]) / float(RunSim.DURATION[kind])
		g.visible = left > 0.0
		if left > 0.0:
			g.k = left
			g.offset_left = -96
			g.offset_right = -20
			g.offset_top = y
			g.offset_bottom = y + 76
			y += 84.0
	# края экрана: предупреждение важнее ускорения
	var want := 0.0
	var col := Color("ff2b45")
	if sim.alive and sim.stumble > 0.0:
		want = 0.55 + 0.25 * sin(sim.time * 12.0)
	elif sim.fx["over"] > 0.0:
		want = 0.55
		col = SLOTS["over"]
	elif sim.fx["speed"] > 0.0:
		want = 0.5
		col = SLOTS["speed"]
	elif sim.fx["phase"] > 0.0:
		want = 0.4
		col = SLOTS["phase"]
	_vig_k = lerpf(_vig_k, want, 1.0 - exp(-delta * 8.0))
	_vignette.visible = _vig_k > 0.02
	if _vignette.visible:
		var vm := _vignette.material as ShaderMaterial
		vm.set_shader_parameter("strength", _vig_k)
		if want > 0.0:
			vm.set_shader_parameter("color", col)
	_show_signs(sim, delta)


## Перед развилкой миров: названия миров слева и справа, выбранная сторона ярче.
func _show_signs(sim: RunSim, delta: float) -> void:
	var on := false
	for f in sim.director.forks:
		if f["kind"] != "world":
			continue
		var ds := float(f["split"]) - sim.s
		if ds < -6.0 or ds > sim.speed * 3.2:
			continue
		on = true
		for i in 2:
			var st := TrackStyles.by_id(TrackStyles.IDS[f["worlds"][i]])
			var l := _signs[i].find_child("Name", true, false) as Label
			if l.text != st.title:
				l.text = st.title
				(_signs[i].get_theme_stylebox("panel") as StyleBoxFlat).border_color = st.ui_accent
			var mine := (sim.lane < 2) == (i == 0) and sim._n == 4
			_signs[i].modulate = _signs[i].modulate.lerp(Color(1, 1, 1, 1.0 if mine or sim._n != 4 else 0.45), 1.0 - exp(-delta * 9.0))
	if not on:
		for p in _signs:
			p.modulate.a = move_toward(p.modulate.a, 0.0, delta * 4.0)


func toast(text: String, sub: String = "", col: Color = Color.WHITE, hold: float = 1.3) -> void:
	_toast.text = text
	_toast.add_theme_color_override("font_color", col)
	_toast_sub.text = sub
	if _toast_tw and _toast_tw.is_valid():
		_toast_tw.kill()
	_toast.scale = Vector2(0.6, 0.6)
	_toast.modulate.a = 0.0
	_toast_sub.modulate.a = 0.0
	_toast_tw = create_tween()
	_toast_tw.tween_property(_toast, "modulate:a", 1.0, 0.12)
	_toast_tw.parallel().tween_property(_toast, "scale", Vector2.ONE, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_toast_tw.parallel().tween_property(_toast_sub, "modulate:a", 1.0, 0.25).set_delay(0.1)
	_toast_tw.tween_interval(hold)
	_toast_tw.tween_property(_toast, "modulate:a", 0.0, 0.3)
	_toast_tw.parallel().tween_property(_toast_sub, "modulate:a", 0.0, 0.3)


func tip(text: String) -> void:
	_tip_label.text = text
	_tip.create_tween().tween_property(_tip, "modulate:a", 1.0, 0.25)


func hide_tip() -> void:
	if _tip.modulate.a > 0.0:
		_tip.create_tween().tween_property(_tip, "modulate:a", 0.0, 0.25)


func count(n: int) -> void:
	_count.text = str(n) if n > 0 else ""
	_count.modulate.a = 1.0
	_count.scale = Vector2(1.5, 1.5)
	var tw := _count.create_tween()
	tw.tween_property(_count, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(_count, "modulate:a", 0.0, 0.4).set_delay(0.12)


# --- Окна ------------------------------------------------------------------------------------------

func _open(dim: float) -> VBoxContainer:
	close()
	_overlay = Control.new()
	_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	_overlay.layout_direction = Control.LAYOUT_DIRECTION_RTL if Loc.is_rtl() else Control.LAYOUT_DIRECTION_LTR
	root.add_child(_overlay)
	var bg := ColorRect.new()
	bg.color = Color(0.012, 0.028, 0.085, dim)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.add_child(bg)
	return UIKit.center_panel(_overlay, 600)


func close() -> void:
	if _overlay and is_instance_valid(_overlay):
		_overlay.queue_free()
	_overlay = null


func is_open() -> bool:
	return _overlay != null and is_instance_valid(_overlay)


func _button(v: Container, text: String, sig: Signal, icon: String, accent: bool = false, h: float = 86.0) -> Button:
	var b := UIKit.button(text, 32, accent)
	b.icon = UIKit.glyph(icon)
	b.add_theme_constant_override("icon_max_width", 40)
	b.custom_minimum_size = Vector2(0, h)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.pressed.connect(func() -> void: sig.emit())
	UIKit.fit_text(b, 16)
	v.add_child(b)
	return b


func _title(v: Container, text: String, col: Color, fs: int) -> Label:
	var l := UIKit.label(text, fs, 900, col)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UIKit.fit_text(l)
	v.add_child(l)
	return l


func show_pause() -> void:
	var v := _open(0.6)
	_title(v, Loc.t("PAUSE_TITLE"), UIKit.st().ui_title, 56)
	_button(v, Loc.t("BTN_CONTINUE"), resume_pressed, "play", true)
	_button(v, Loc.t("BTN_RESTART"), restart_pressed, "restart")
	var s := UIKit.button(Loc.t("SET_TITLE"), 32)
	s.custom_minimum_size = Vector2(0, 86)
	s.pressed.connect(func() -> void: _overlay.add_child(SettingsPanel.new()))
	v.add_child(s)
	_button(v, Loc.t("BTN_EXIT_MENU"), menu_pressed, "home")


func overlay() -> Control:
	return _overlay


func show_over(res: Dictionary) -> void:
	var v := _open(0.62)
	var rec := bool(res.get("record", false))
	_title(v, Loc.t("HUD_NEW_RECORD") if rec else Loc.t("RUN_OVER_TITLE"), Color("29ffd1") if rec else Color("ff3b5c"), 52)
	_title(v, Loc.t(str(res["reason"])), Color(UIKit.st().ui_text, 0.8), 26)
	var m := _title(v, Loc.t("HUD_METERS", {"n": int(res["meters"])}), UIKit.st().ui_title, 92)
	m.pivot_offset = Vector2(270, 56)
	m.scale = Vector2(0.6, 0.6)
	m.create_tween().tween_property(m, "scale", Vector2.ONE, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_title(v, Loc.t("ENDLESS_BEST", {"n": int(SaveManager.infinite()["best_m"])}), Color("ffe195"), 28)
	var c := HBoxContainer.new()
	c.alignment = BoxContainer.ALIGNMENT_CENTER
	c.add_theme_constant_override("separation", 8)
	c.add_child(UIKit.label(Loc.num("+%d" % int(res["coins"])), 44, 900, Color("ffd34d")))
	c.add_child(UIKit.Icon.new("coin", Color("ffc535"), 46))
	v.add_child(c)
	RunMenuPanel.stats(v, [
		[Loc.t("STAT_SCORE"), str(int(res["score"]))],
		[Loc.t("RUN_TOP_SPEED"), Loc.t("RUN_KMH", {"n": int(float(res["max_speed"]) * 3.6)})],
		[Loc.t("RUN_GATES"), str(int(res["gates"]))],
		[Loc.t("STAT_NEAR"), str(int(res["near"]))],
	])
	var used: Dictionary = res["used"]
	if not used.is_empty():
		_title(v, Loc.t("RUN_USED"), Color(UIKit.st().ui_text, 0.75), 22)
		var h := HBoxContainer.new()
		h.alignment = BoxContainer.ALIGNMENT_CENTER
		h.add_theme_constant_override("separation", 12)
		v.add_child(h)
		for kind in used:
			var cell := HBoxContainer.new()
			cell.add_theme_constant_override("separation", 2)
			cell.add_child(UIKit.Icon.new({"over": "bolt", "gift": "crystal"}.get(kind, kind), SLOTS.get(kind, Color("7af0ff")), 40))
			cell.add_child(UIKit.label(Loc.num("%d" % int(used[kind])), 24, 800))
			h.add_child(cell)
	_button(v, Loc.t("BTN_RESTART"), restart_pressed, "restart", true, 96)
	_button(v, Loc.t("BTN_EXIT_MENU"), menu_pressed, "home", false, 80)


## Язык сменили на паузе: подписи собираются заново.
func relabel() -> void:
	UIKit.refont(root)
	_shown.clear()
