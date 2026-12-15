extends Node
## Autoload: замер производительности (MAGNETIXX 2.0, фаза 1).
## Считает реальное время каждого кадра, отдельно — время логики (_process + физика)
## и время отрисовки (CPU и GPU, если драйвер умеет таймер-запросы).
##
## Как включить счётчик FPS на экране:
##   • в игре: Настройки → «Счётчик FPS»;
##   • в браузере: добавить к адресу ?fps=1  (например https://…gitlab.io/?fps=1);
##   • QA: `-- --fps`.
## QA-отчёт в конце забега (бот): `-- --autoplay … --perf` → строка PERFX в консоли.
##
## Ничего не создаёт и не считает, пока выключен (кроме одного чтения времени за кадр).

const WIN := 240   # кадров в скользящем окне для экрана

var enabled := false
var overlay_on := false
var _report := false

var _last_us := 0
var _ring := PackedInt32Array()
var _ring_i := 0
var _ring_n := 0
# За забег (сбрасывается в begin_run)
var _frames := 0
var _sum_us := 0
var _over_17 := 0
var _over_33 := 0
var _over_50 := 0
var _hitches := 0   # кадры > 100 мс
var _all := PackedInt32Array()
var _logic_us := 0
var _render_cpu := 0.0
var _render_gpu := 0.0
var _render_n := 0
var _dc_sum := 0
var _prim_sum := 0
var _dc_n := 0
var _mem_start := 0.0
var _mem_peak := 0.0
var _skip := 0.0

var _layer: CanvasLayer
var _label: Label
var _upd := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_priority = -1000
	_ring.resize(WIN)
	var args := OS.get_cmdline_user_args()
	_report = "--perf" in args or "--bench" in args
	var want_overlay := "--fps" in args or bool(SaveManager.get_setting("fps_overlay", false))
	if OS.has_feature("web"):
		var q: Variant = JavaScriptBridge.eval("location.search", true)
		if typeof(q) == TYPE_STRING and ("fps=1" in str(q)):
			want_overlay = true
	enabled = true
	if _report:
		RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	set_overlay(want_overlay)
	begin_run()


## Показать/скрыть счётчик на экране.
func set_overlay(on: bool) -> void:
	overlay_on = on
	if on and _layer == null:
		_layer = CanvasLayer.new()
		_layer.layer = 128
		add_child(_layer)
		_label = Label.new()
		# Внизу слева, под полосой полярности: не закрывает сердца, счёт и паузу
		_label.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
		_label.offset_left = 8
		_label.offset_top = -50
		_label.offset_bottom = -4
		_label.grow_vertical = Control.GROW_DIRECTION_BEGIN
		_label.add_theme_font_size_override("font_size", 16)
		_label.add_theme_color_override("font_color", Color(0.75, 1.0, 0.8))
		_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
		_label.add_theme_constant_override("outline_size", 5)
		_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_layer.add_child(_label)
		RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	if _layer:
		_layer.visible = on


## Начать новый счёт (вызывает Game в начале уровня).
func begin_run() -> void:
	_frames = 0
	_sum_us = 0
	_over_17 = 0
	_over_33 = 0
	_over_50 = 0
	_hitches = 0
	_all = PackedInt32Array()
	_logic_us = 0
	_render_cpu = 0.0
	_render_gpu = 0.0
	_render_n = 0
	_dc_sum = 0
	_prim_sum = 0
	_dc_n = 0
	_mem_start = Performance.get_monitor(Performance.MEMORY_STATIC)
	_mem_peak = _mem_start
	_skip = 1.0   # первая секунда — загрузка, её не считаем
	_last_us = 0


func _process(_delta: float) -> void:
	var now := Time.get_ticks_usec()
	if _last_us > 0:
		var d := int(now - _last_us)
		_ring[_ring_i] = d
		_ring_i = (_ring_i + 1) % WIN
		_ring_n = mini(_ring_n + 1, WIN)
		if not get_tree().paused:
			if _skip > 0.0:
				_skip -= d / 1e6
			elif d < 2000000:
				_count(d)
	_last_us = now
	if overlay_on:
		_upd -= _delta
		if _upd <= 0.0:
			_upd = 0.5
			_label.text = overlay_text()


func _count(d: int) -> void:
	_frames += 1
	_sum_us += d
	if d > 17500:
		_over_17 += 1
	if d > 34000:
		_over_33 += 1
	if d > 51000:
		_over_50 += 1
	if d > 100000:
		_hitches += 1
	if _report and _all.size() < 20000:
		_all.append(d)
	_logic_us += int((Performance.get_monitor(Performance.TIME_PROCESS) + Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)) * 1e6)
	var dc := int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	if dc > 0:
		_dc_sum += dc
		_prim_sum += int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
		_dc_n += 1
	if _report or overlay_on:
		var rid := get_viewport().get_viewport_rid()
		_render_cpu += RenderingServer.viewport_get_measured_render_time_cpu(rid) + RenderingServer.get_frame_setup_time_cpu()
		_render_gpu += RenderingServer.viewport_get_measured_render_time_gpu(rid)
		_render_n += 1
	if _frames % 30 == 0:
		_mem_peak = maxf(_mem_peak, Performance.get_monitor(Performance.MEMORY_STATIC))


func overlay_text() -> String:
	var sum := 0
	var worst := 0
	for i in _ring_n:
		sum += _ring[i]
		worst = maxi(worst, _ring[i])
	var avg := sum / maxf(1.0, _ring_n) / 1000.0
	var q := ""
	if Stage3D.current:
		var st := Stage3D.current
		q = "  %s %d/%d" % [quality_name(st.quality), st.auto_level + 1, Stage3D.LEVELS.size()]
	var gpu := RenderingServer.viewport_get_measured_render_time_gpu(get_viewport().get_viewport_rid())
	return "%d FPS  кадр %.1f мс, худший %.0f\n%sвызовов %d%s" % [
		roundi(1000.0 / maxf(avg, 0.01)), avg, worst / 1000.0,
		("GPU %.1f мс  " % gpu) if gpu > 0.0 else "",
		int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)), q]


## Итог забега одной строкой (QA).
func report_line() -> String:
	var n := maxf(1.0, _frames)
	var sorted := _all.duplicate()
	sorted.sort()
	var p95 := 0.0
	var p99 := 0.0
	if sorted.size() > 0:
		p95 = sorted[int(sorted.size() * 0.95)] / 1000.0
		p99 = sorted[mini(sorted.size() - 1, int(sorted.size() * 0.99))] / 1000.0
	var rn := maxf(1.0, _render_n)
	return "frames=%d avg=%.2fms p95=%.2fms p99=%.2fms max=%.1fms over17=%.1f%% over33=%.1f%% over50=%.1f%% hitches=%d render_cpu=%.2fms render_gpu=%.2fms draw_calls=%d prims=%d mem_mb=%.1f->%.1f" % [
		_frames, _sum_us / n / 1000.0, p95, p99, (sorted[-1] / 1000.0) if sorted.size() > 0 else 0.0,
		_over_17 * 100.0 / n, _over_33 * 100.0 / n, _over_50 * 100.0 / n, _hitches,
		_render_cpu / rn, _render_gpu / rn,
		_dc_sum / maxi(1, _dc_n), _prim_sum / maxi(1, _dc_n),
		_mem_start / 1048576.0, _mem_peak / 1048576.0]


## Бенчмарк (`?bench=1` в браузере): итог крупно на экране, чтобы снять его на телефоне.
func show_bench_result() -> void:
	var n := maxf(1.0, _frames)
	var sorted := _all.duplicate()
	sorted.sort()
	var p99 := float(sorted[mini(sorted.size() - 1, int(sorted.size() * 0.99))]) / 1000.0 if sorted.size() > 0 else 0.0
	var avg := _sum_us / n / 1000.0
	var q := "?"
	if Stage3D.current:
		var st := Stage3D.current
		q = "%s, ступень %d из %d" % [quality_name(st.quality), st.auto_level + 1, Stage3D.LEVELS.size()]
	var layer := CanvasLayer.new()
	layer.layer = 129
	add_child(layer)
	var bg := ColorRect.new()
	bg.color = Color(0, 0, 0, 0.92)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(bg)
	var l := Label.new()
	l.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size", 34)
	l.text = "ЗАМЕР ЗАВЕРШЁН\n\nСредний FPS: %d\nСреднее время кадра: %.1f мс\n1%% худших кадров: %.0f мс\nКадров дольше 33 мс: %.1f%%\nРывков > 100 мс: %d\nКачество в конце: %s\n\nСделайте скриншот и пришлите его" % [
		roundi(1000.0 / maxf(avg, 0.01)), avg, p99, _over_33 * 100.0 / n, _hitches, q]
	layer.add_child(l)


static func quality_name(q: String) -> String:
	return {"auto": "авто", "high": "высокое", "medium": "среднее", "low": "низкое"}.get(q, q)
