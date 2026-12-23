class_name WorldArrival
extends CanvasLayer
## Появление нового мира: перед самым первым забегом в мире его дома вырастают по бокам дороги
## от шара вдаль, поверх — номер и название мира. Один раз за всё время, не дольше DURATION,
## касание или клавиша — сразу к игре. Игра стоит на паузе, поэтому сцена ничего не меняет в забеге.
## Настройка «Меньше движения»: дома стоят сразу, видно только название.

signal finished

const DURATION := 1.4
## До какой дальности (м) доходит волна: дальше камера уровня не смотрит.
const REACH := 42.0

var stage: Stage3D
var _t := 0.0
var _done := false
var _card: Control


## Мир ещё ни разу не открывали. У старых сохранений мир с рекордом или пройденным уровнем уже знаком.
static func wanted(style: String) -> bool:
	if style in SaveManager.data.get("worlds_met", []):
		return false
	if SaveManager.endless_best(style) > 0:
		return false
	return GameManager.style_completed(style) == 0


static func mark(style: String) -> void:
	var arr: Array = SaveManager.data.get("worlds_met", [])
	if not style in arr:
		arr.append(style)
		SaveManager.data["worlds_met"] = arr
		SaveManager.save_game()


## До открытия экрана загрузки: домов ещё нет, шар появится вместе с забегом.
func prepare() -> void:
	stage.still_frame(0.0)
	_apply()
	stage.ball.visible = false


func _ready() -> void:
	layer = 60
	process_mode = Node.PROCESS_MODE_ALWAYS
	_card = Control.new()
	_card.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_card.mouse_filter = Control.MOUSE_FILTER_STOP   # касание пропускает сцену и не доходит до кнопок
	_card.gui_input.connect(func(e: InputEvent) -> void:
		if (e is InputEventMouseButton or e is InputEventScreenTouch) and e.is_pressed():
			skip())
	_card.draw.connect(_paint)
	add_child(_card)
	AudioManager.play("world_" + TrackStyles.current().id, -5.0)


func _unhandled_key_input(e: InputEvent) -> void:
	if e.is_pressed() and not e.is_echo():
		get_viewport().set_input_as_handled()
		skip()


func _process(delta: float) -> void:
	# Первый кадр после загрузки бывает длинным: волна не должна перескочить
	_t += minf(delta, 0.05)
	stage.still_frame(delta)
	_apply()
	_card.queue_redraw()
	if _t >= DURATION:
		skip()


func skip() -> void:
	if _done:
		return
	_done = true
	stage.set_rise(1.0e4)
	stage.ball.visible = true
	finished.emit()
	queue_free()


func _apply() -> void:
	if not Stage3D.reduce_motion:
		stage.set_rise(lerpf(-8.0, REACH, ease(_t / DURATION, 1.35)))


func _paint() -> void:
	var st := TrackStyles.current()
	var sz := _card.size
	var a := smoothstep(0.0, 0.22, _t) * (1.0 - smoothstep(DURATION - 0.22, DURATION, _t))
	var y := sz.y * 0.3 + (0.0 if Stage3D.reduce_motion else 26.0 * pow(1.0 - minf(_t / 0.35, 1.0), 3.0))
	var band := Color(0.01, 0.02, 0.05, 0.62 * a)
	var clear := Color(band, 0.0)
	for half in [[-130.0, 0.0, clear, band], [0.0, 120.0, band, clear]]:
		UIKit.fill_poly_grad(_card, PackedVector2Array([Vector2(0, y + half[0]), Vector2(sz.x, y + half[0]), Vector2(sz.x, y + half[1]), Vector2(0, y + half[1])]),
			PackedColorArray([half[2], half[2], half[3], half[3]]))
	var n := Loc.t("MENU_WORLD_N", {"n": "%02d" % (TrackStyles.IDS.find(st.id) + 1)})
	var title := Loc.upper(st.title)
	var f := st.font(900)
	_line(n, y - 44.0, 28, st.font(800), Color(st.ui_accent, a), sz.x)
	_line(title, y + 26.0, Loc.fit(f, title, int(64 * st.font_size_scale), sz.x - 60.0), f, Color(1, 1, 1, a), sz.x)


func _line(s: String, y: float, fs: int, f: Font, c: Color, w: float) -> void:
	var x := (w - f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x) * 0.5
	_card.draw_string_outline(f, Vector2(x, y), s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 10, Color(0.01, 0.02, 0.05, c.a * 0.8))
	_card.draw_string(f, Vector2(x, y), s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, c)
