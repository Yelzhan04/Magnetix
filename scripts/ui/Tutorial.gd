class_name Tutorial
extends CanvasLayer
## Обучение на первой трассе (≈20 с) для тех, кто играет впервые, и короткая
## «подсказка-стрелка» в начале первых забегов.
##
## Шаги полного обучения:
##  1. «Безопасные секунды»: время замедлено, стрелки показывают, какая стена тянет шар
##     (своего цвета), а какая отталкивает;
##  2. «Тапни где угодно»: время почти стоит, пока игрок не сменит полярность;
##  3. похвала и пояснение, куда теперь тянет;
##  4. первая опасность по курсу: замедление и подсказка уйти к другой стене;
##  5. первая монета: на что они нужны; финал — «Дальше сам!».
## Время замедляется через Engine.time_scale, а сам узел считает настоящее время.

enum Mode { FULL, ARROWS }

## Сколько первых забегов показывать стрелки «тянет/отталкивает» в начале уровня.
const ARROW_RUNS := 6
const ARROW_TIME := 2.6

var game: Node
var player: MagnetBall
var stage: Stage3D
var obstacles: ObstacleManager
var collectibles: CollectibleManager
var mode: int = Mode.FULL

var _ov: _Overlay
var _step := ""
var _step_t := 0.0
var _t := 0.0
var _last_us := 0
var _danger_done := false
var _coin_done := false
var _done := false
var _switched := false


## Нужно ли полное обучение: первая трасса, первый уровень, ещё не пройдено.
static func wanted() -> bool:
	if "--tutorial" in OS.get_cmdline_user_args():
		return true
	if "--autoplay" in OS.get_cmdline_user_args():
		return false
	# Первый уровень любого мира: пока все миры открыты, новичок может начать не с Классики
	return GameManager.mode == "level" and GameManager.level_index == 0 \
			and not bool(SaveManager.data.get("tutorial_done", false))


## Нужны ли стрелки в начале обычного уровня (первые забеги).
static func arrows_wanted() -> bool:
	if "--autoplay" in OS.get_cmdline_user_args():
		return false
	return int(SaveManager.data.get("stats", {}).get("runs", 0)) < ARROW_RUNS


func _ready() -> void:
	add_to_group(&"gameplay_hints")
	layer = 4
	process_mode = Node.PROCESS_MODE_PAUSABLE
	_ov = _Overlay.new()
	_ov.tut = self
	_ov.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_ov.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_ov)
	_last_us = Time.get_ticks_usec()
	player.polarity_changed.connect(_on_switch)
	player.died.connect(func(_r: String) -> void: _finish(false))
	player.reached_finish.connect(func() -> void: _finish(true))
	if collectibles:
		collectibles.picked.connect(func(kind: String, _v: int, _at: Vector2) -> void:
			if kind == "coin":
				_on_coin())
	var hud := get_tree().get_first_node_in_group(&"hud")
	if hud and hud.has_method("hide_hint") and mode == Mode.FULL:
		hud.hide_hint()
	_go("wait" if mode == Mode.FULL else "arrows")


func _go(step: String) -> void:
	_step = step
	_step_t = 0.0
	match step:
		"wait":
			_slow(0.35)      # экран загрузки ещё гаснет: шар уже едет, но медленно
		"intro":
			_slow(0.35)
			_ov.say("Шар тянется к стене своего цвета", "а от стены другого цвета отталкивается")
			_ov.arrows = true
		"tap":
			_slow(0.12)
			_ov.say("Тапни в любом месте экрана", "шар сменит полярность и полетит к другой стене")
			_ov.tap_hint = true
		"nice":
			_slow(1.0)
			_ov.tap_hint = false
			var red := player.pole == Magnetism.Pole.RED
			_ov.say("Отлично!", "теперь шар тянет к %s стене" % ("красной" if red else "синей"))
		"run":
			_ov.arrows = false
			_ov.say("", "")
		"danger":
			_slow(0.28)
			_ov.say("Впереди опасность!", "тапни, чтобы уйти к другой стене")
			_ov.tap_hint = true
		"saved":
			_slow(1.0)
			_ov.tap_hint = false
			_ov.say("Вот так!", "пролетел рядом и не задел: за это дают очки")
		"coin":
			_ov.say("Монеты копятся", "за них в магазине открываются скины")
		"outro":
			_ov.say("Обучение пройдено!", "дальше сам: удачи")
		"arrows":
			_ov.arrows = true
			_ov.compact = true


func _slow(scale: float) -> void:
	Engine.time_scale = scale


func _on_switch(_p: int) -> void:
	_switched = true
	if _step == "tap":
		AudioManager.play("ui_open", -8.0)
		_go("nice")
	elif _step == "danger":
		_go("saved")


func _on_coin() -> void:
	if mode == Mode.FULL and not _coin_done and _step == "run":
		_coin_done = true
		_go("coin")


func _process(_delta: float) -> void:
	var now := Time.get_ticks_usec()
	var dt := minf(0.1, float(now - _last_us) / 1000000.0)   # настоящее время, без замедления
	_last_us = now
	if _done or not is_instance_valid(player):
		return
	_t += dt
	_step_t += dt
	_ov.real_t = _t
	match _step:
		"wait":
			if _step_t > 0.45:
				_go("intro")
		"intro":
			if _step_t > 2.4 or _switched:
				_go("tap" if not _switched else "nice")
		"tap":
			if _step_t > 7.0:          # не дождались — едем дальше обычным темпом
				_slow(1.0)
				_ov.tap_hint = false
				_go("run")
		"nice":
			if _step_t > 1.7:
				_go("run")
		"run":
			if not _danger_done and obstacles and obstacles.lane_danger(player.global_position,
					player.forward_dir, player.forward_speed * player.speed_mult, 0.75, player.radius):
				_danger_done = true
				_go("danger")
			elif _t > 22.0:
				_go("outro")
		"danger":
			if _step_t > 3.0:
				_slow(1.0)
				_ov.tap_hint = false
				_go("run")
		"saved":
			if _step_t > 1.8:
				_go("run")
		"coin":
			if _step_t > 2.0:
				_go("run")
		"outro":
			if _step_t > 2.0:
				_finish(true)
		"arrows":
			if _t > ARROW_TIME:
				_ov.arrows = false
				_ov.fade_all()
				_done = true
	_ov.queue_redraw()


## Полное обучение сейчас что-то показывает (подсказки мира в это время ждут, иначе плашки
## накладываются друг на друга).
func talking() -> bool:
	return mode == Mode.FULL and not _done and _step != "run"


func _finish(save: bool) -> void:
	if _done:
		return
	_done = true
	if Engine.time_scale < 1.0 and is_instance_valid(player) and player.alive:
		Engine.time_scale = 1.0
	_ov.arrows = false
	_ov.tap_hint = false
	_ov.fade_all()
	if save and mode == Mode.FULL and not "--tutorial" in OS.get_cmdline_user_args():
		SaveManager.data["tutorial_done"] = true
		SaveManager.save_game()


func _exit_tree() -> void:
	if not _done and Engine.time_scale < 1.0:
		Engine.time_scale = 1.0


## Рисунок обучения: стрелки «тянет/отталкивает», плашка с текстом, значок касания.
class _Overlay extends Control:
	var tut: Tutorial
	var arrows := false
	var tap_hint := false
	var compact := false
	var real_t := 0.0
	var _title := ""
	var _sub := ""
	var _text_a := 0.0
	var _arrow_a := 0.0
	var _tap_a := 0.0
	var _said_t := 0.0
	var _fading := false

	func say(title: String, sub: String) -> void:
		_title = title
		_sub = sub
		_said_t = real_t

	func fade_all() -> void:
		_fading = true

	func _process(_d: float) -> void:
		var k := 0.15
		var want_text := 0.0 if (_fading or _title == "") else 1.0
		_text_a = lerpf(_text_a, want_text, k)
		_arrow_a = lerpf(_arrow_a, 1.0 if arrows and not _fading else 0.0, k)
		_tap_a = lerpf(_tap_a, 1.0 if tap_hint and not _fading else 0.0, k)
		queue_redraw()

	func _draw() -> void:
		_paint(self)


	## Рисунок на любом холсте: на экране (self) или в SVG (SvgPen, пак графики).
	func _paint(ci) -> void:
		var st := TrackStyles.current()
		var p := tut.player
		if not is_instance_valid(p):
			return
		if _arrow_a > 0.02:
			_draw_arrows(ci, st, p)
		if _text_a > 0.02 and _title != "":
			_draw_caption(ci, st)
		if _tap_a > 0.02:
			_draw_tap(ci, st)

	func _wall_points(p: MagnetBall) -> Array:
		# Ближайшая стена каждого цвета сбоку от шара
		var attract := p.pole
		var res := [null, null]   # [тянущая, отталкивающая] — точки на трассе
		var best := [INF, INF]
		for n in p.get_tree().get_nodes_in_group(Magnetism.GROUP):
			var s := n as MagneticSurface
			if s == null or not s.is_magnetic():
				continue
			var cp := s.closest_point(p.global_position)
			var to := cp - p.global_position
			if absf(to.dot(p.forward_dir)) > 90.0:
				continue
			var i := 0 if s.pole == attract else 1
			if to.length() < best[i]:
				best[i] = to.length()
				res[i] = cp
		return res

	func _draw_arrows(ci, st: TrackStyle, p: MagnetBall) -> void:
		var stage := tut.stage
		var b := stage.screen_pos(p.global_position, 0.0)
		var pts := _wall_points(p)
		var a := _arrow_a
		var lbl_fs := 26 if compact else 30
		var f := st.font(900)
		# Тянет: шевроны бегут от шара к стене своего цвета
		if pts[0] != null:
			var w: Vector2 = stage.screen_pos(pts[0], 0.0)
			var c := st.pole_color(p.pole)
			_chevrons(ci, b, w, c, a, 1.0)
			_label(ci, f, "ТЯНЕТ", w + (b - w).normalized() * 70.0 + Vector2(0, -46), lbl_fs, c, a)
		# Отталкивает: шевроны бегут от стены другого цвета к шару и дальше
		if pts[1] != null:
			var w2: Vector2 = stage.screen_pos(pts[1], 0.0)
			var c2 := st.pole_color(Magnetism.opposite(p.pole))
			_chevrons(ci, w2, b, c2, a * 0.85, 1.0)
			_label(ci, f, "ОТТАЛКИВАЕТ", w2 + (b - w2).normalized() * 110.0 + Vector2(0, 52), lbl_fs - 2, c2, a * 0.9)

	func _chevrons(ci, from: Vector2, to: Vector2, c: Color, a: float, _dir: float) -> void:
		var v := to - from
		var dist := v.length()
		if dist < 60.0:
			return
		var d := v / dist
		var nrm := Vector2(-d.y, d.x)
		var gap := 46.0
		var shift := fmod(real_t * 110.0, gap)
		var x := 40.0 + shift
		while x < dist - 30.0:
			var pos := from + d * x
			var edge := minf(1.0, minf(x - 30.0, dist - 30.0 - x) / 60.0)
			var col := Color(c.lightened(0.25), a * clampf(edge, 0.0, 1.0))
			var s := 15.0
			ci.draw_polyline(PackedVector2Array([pos - d * s + nrm * s, pos, pos - d * s - nrm * s]), Color(0, 0, 0, col.a * 0.45), 11.0, true)
			ci.draw_polyline(PackedVector2Array([pos - d * s + nrm * s, pos, pos - d * s - nrm * s]), col, 6.0, true)
			x += gap

	func _label(ci, f: Font, s: String, center: Vector2, fs: int, c: Color, a: float) -> void:
		var w := f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var pos := Vector2(clampf(center.x - w * 0.5, 16.0, size.x - w - 16.0), center.y)
		var r := Rect2(pos + Vector2(-12, -fs * 0.95), Vector2(w + 24, fs * 1.35))
		ci.draw_style_box(_pill(Color(0, 0, 0, 0.55 * a), Color(c, 0.8 * a)), r)
		ci.draw_string(f, pos, s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(c.lightened(0.35), a))

	func _pill(bg: Color, border: Color) -> StyleBoxFlat:
		var sb := StyleBoxFlat.new()
		sb.bg_color = bg
		sb.border_color = border
		sb.set_border_width_all(2)
		sb.set_corner_radius_all(14)
		sb.anti_aliasing = true
		return sb

	func _draw_caption(ci, st: TrackStyle) -> void:
		var a := _text_a
		var pop := clampf((real_t - _said_t) / 0.25, 0.0, 1.0)
		var sc := lerpf(0.85, 1.0, ease(pop, 0.4))
		var f := st.font(900)
		var f2 := st.font(600)
		var fs := 42
		var fs2 := 27
		# У шрифтов некоторых миров (Sci-Fi) строка шире: уменьшаем, чтобы влезла в экран
		var room := size.x - 40.0 - 64.0
		while fs > 26 and f.get_string_size(_title, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > room:
			fs -= 1
		while fs2 > 18 and f2.get_string_size(_sub, HORIZONTAL_ALIGNMENT_LEFT, -1, fs2).x > room:
			fs2 -= 1
		var w := maxf(f.get_string_size(_title, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x,
				f2.get_string_size(_sub, HORIZONTAL_ALIGNMENT_LEFT, -1, fs2).x)
		w = minf(w + 64.0, size.x - 40.0)
		var h := 128.0 if _sub != "" else 84.0
		var c := Vector2(size.x * 0.5, 300.0)
		ci.draw_set_transform(c, 0.0, Vector2(sc, sc))
		var r := Rect2(Vector2(-w * 0.5, -h * 0.5), Vector2(w, h))
		ci.draw_style_box(_pill(Color(0.02, 0.03, 0.08, 0.82 * a), Color(st.ui_accent, 0.75 * a)), r)
		var tw := f.get_string_size(_title, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		ci.draw_string(f, Vector2(-tw * 0.5, -h * 0.5 + 54), _title, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1, 1, 1, a))
		if _sub != "":
			var sw := minf(f2.get_string_size(_sub, HORIZONTAL_ALIGNMENT_LEFT, -1, fs2).x, w - 30.0)
			ci.draw_string(f2, Vector2(-sw * 0.5, -h * 0.5 + 100), _sub, HORIZONTAL_ALIGNMENT_LEFT, w - 30.0, fs2, Color(0.85, 0.9, 1.0, a))
		ci.draw_set_transform(Vector2.ZERO)

	func _draw_tap(ci, st: TrackStyle) -> void:
		var a := _tap_a
		var c := Vector2(size.x * 0.5, size.y - 250.0)
		var ph := fmod(real_t * 1.3, 1.0)
		for i in 2:
			var e := fmod(ph + i * 0.5, 1.0)
			ci.draw_arc(c, 34.0 + 70.0 * e, 0.0, TAU, 48, Color(1, 1, 1, a * (1.0 - e) * 0.8), 5.0, true)
		var press := 0.5 + 0.5 * sin(real_t * TAU * 1.3)
		ci.draw_arc(c, 38.0 + 12.0 * press, 0, TAU, 32, Color(st.ui_accent, a * (1.0 - press)), 3.0, true)
		ci.draw_circle(c, 30.0 - 6.0 * press, Color(1, 1, 1, a * 0.9), true, -1.0, true)
		ci.draw_circle(c, 20.0 - 4.0 * press, Color(st.ui_accent, a), true, -1.0, true)
		var f := st.font(900)
		var s := "ТАП"
		var w := f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, 30).x
		ci.draw_string(f, c + Vector2(-w * 0.5, 96), s, HORIZONTAL_ALIGNMENT_LEFT, -1, 30, Color(1, 1, 1, a))
