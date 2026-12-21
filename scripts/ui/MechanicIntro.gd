class_name MechanicIntro
extends CanvasLayer
## MAGNETIXX 2.0, фаза 5: обучение новой механике в замедлении.
## Когда впереди впервые (за всю игру) появляется объект нового вида:
##  1. время плавно замедляется (Engine.time_scale 1 → 0.22 за 0.35 с настоящего времени);
##  2. объект подсвечивается — кольцо в 3D у объекта и пульсирующий круг на экране,
##     от шара к нему тянется пунктир;
##  3. сверху карточка: название механики и короткое объяснение из правил мира;
##  4. значок касания показывает, что делать; игрок пробует сам — смена полярности,
##     или объект подъехал близко, или прошло 4.5 с;
##  5. время плавно возвращается к обычному.
## Увиденные механики хранятся в сохранении (SaveManager.data["mech_seen"]) и больше не
## показываются; «Настройки → Показать обучение снова» сбрасывает список.
## Бот (--autoplay) обучение не видит, если не задан --tutorial: результаты QA не меняются.

const SLOW := 0.22
const T_IN := 0.35
const T_OUT := 0.45
const HOLD_MAX := 4.5
const CLOSE_PX := 260.0

const TITLES := {
	"panel": "Перегрузка стены", "mine": "Энергомина", "turret": "Магнитная турель",
	"flip": "Стена-перевёртыш", "island": "Магнитный остров", "slide_spikes": "Ездящие шипы",
	"laser": "Вращающийся лазер", "electric": "Электростена",
	"gravity": "Гравитационная зона", "gravity_zero": "Невесомость", "gravity_invert": "Обратное поле",
	"portal": "Портал", "box": "Ящик", "tnt": "Динамит", "bounce": "Батут", "pgate": "Ворота полярности",
	"pendulum": "Маятник", "mgate": "Механические ворота", "gear": "Шестерня", "clock_panel": "Часовая ловушка",
	"timezone": "Зона времени", "conveyor": "Конвейер", "cargo": "Падающий груз", "crane": "Кран",
	"dwall": "Кирпичная стена", "press": "Гидропресс",
	"gate": "Энерговорота", "platform": "Движущаяся платформа", "crusher": "Пресс", "blades": "Лезвия",
	"tunnel": "Гравитационный тоннель", "trap": "Магнитная ловушка", "spike_wall": "Шипованная стена",
}

var game: Node
var player: MagnetBall
var stage: Stage3D
var target: Node2D
var kind := ""
var text := ""
var color := Color.WHITE

var _ov: _Overlay
var _phase := "in"
var _pt := 0.0
var _last_us := 0
var _tapped := false
var _ring: MeshInstance3D
var _done := false


static func seen(k: String) -> bool:
	return k in SaveManager.data.get("mech_seen", [])


static func mark_seen(k: String) -> void:
	var arr: Array = SaveManager.data.get("mech_seen", [])
	if not k in arr:
		arr.append(k)
		SaveManager.data["mech_seen"] = arr
		SaveManager.save_game()


## Сбросить обучение (настройки): полное обучение первой трассы и все подсказки механик.
static func reset_all() -> void:
	SaveManager.data["mech_seen"] = []
	SaveManager.data["tutorial_done"] = false
	SaveManager.save_game()


## Показывать ли обучение этой механике сейчас.
static func wanted(k: String) -> bool:
	if k == "" or not TITLES.has(k):
		return false
	if "--autoplay" in OS.get_cmdline_user_args() and not "--tutorial" in OS.get_cmdline_user_args():
		return false
	if "--tutorial" in OS.get_cmdline_user_args():
		return true   # QA: показывать всегда, независимо от сохранения
	return not seen(k)


func _ready() -> void:
	add_to_group(&"gameplay_hints")
	layer = 5
	process_mode = Node.PROCESS_MODE_PAUSABLE
	_ov = _Overlay.new()
	_ov.intro = self
	_ov.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_ov.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_ov)
	_last_us = Time.get_ticks_usec()
	mark_seen(kind)
	player.polarity_changed.connect(func(_p: int) -> void: _tapped = true)
	player.died.connect(func(_r: String) -> void: _finish())
	player.reached_finish.connect(func() -> void: _finish())
	AudioManager.play("ui_open", -6.0, 0.9)
	if stage:
		stage.zoom_punch(3.0)
		_spawn_ring()


func _spawn_ring() -> void:
	if not is_instance_valid(target):
		return
	var th := stage.theme
	_ring = th.mi(th.quad_mesh(Vector2(2, 2)), th.new_glow(color, 3, 1.8), Theme3D.to3d(target.global_position, 0.08), null)
	_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	(_ring.material_override as ShaderMaterial).set_shader_parameter("freq", 3.0)
	stage.fx.add_child(_ring)
	_ring.global_position = Theme3D.to3d(target.global_position, 0.08)


func _process(_d: float) -> void:
	var now := Time.get_ticks_usec()
	var dt := minf(0.1, float(now - _last_us) / 1000000.0)   # настоящее время
	_last_us = now
	if _done:
		return
	if not is_instance_valid(player) or not player.alive:
		_finish()
		return
	_pt += dt
	_ov.real_t += dt
	var close := not is_instance_valid(target) or \
			absf(player.global_position.y - target.global_position.y) < CLOSE_PX
	match _phase:
		"in":
			var k := clampf(_pt / T_IN, 0.0, 1.0)
			Engine.time_scale = lerpf(1.0, SLOW, _ease(k))
			_ov.alpha = k
			if k >= 1.0:
				_phase = "hold"
				_pt = 0.0
		"hold":
			Engine.time_scale = SLOW
			_qa_shot()
			# Игрок попробовал (сменил полярность) — даём долю секунды увидеть результат
			if (_tapped and _pt > 0.8) or close or _pt > HOLD_MAX:
				_phase = "out"
				_pt = 0.0
				if _tapped:
					_ov.praise = true
					AudioManager.play("star", -10.0, 1.3)
		"out":
			var k := clampf(_pt / T_OUT, 0.0, 1.0)
			Engine.time_scale = lerpf(SLOW, 1.0, _ease(k))
			_ov.alpha = 1.0 - k
			if k >= 1.0:
				_finish()
	if _ring and is_instance_valid(_ring):
		var s := 1.2 + 0.25 * sin(_ov.real_t * 6.0)
		_ring.scale = Vector3(s, s, 1)
		(_ring.material_override as ShaderMaterial).set_shader_parameter("strength", 1.8 * _ov.alpha)
		if is_instance_valid(target):
			_ring.global_position = Theme3D.to3d(target.global_position, 0.08)
	_ov.queue_redraw()


## QA: `--tutorial --shot-dir=D` — снимок каждой карточки обучения (intro_<вид>.png).
var _shot_taken := false
func _qa_shot() -> void:
	if _shot_taken or _pt < 0.4:
		return
	_shot_taken = true
	print("QA: INTRO %s tapped=%s" % [kind, _tapped])
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shot-dir="):
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png("%s/intro_%s.png" % [a.trim_prefix("--shot-dir="), kind])


func _ease(k: float) -> float:
	return k * k * (3.0 - 2.0 * k)


func talking() -> bool:
	return not _done


func _finish() -> void:
	if _done:
		return
	_done = true
	if is_instance_valid(player) and player.alive:
		Engine.time_scale = 1.0
	if _ring and is_instance_valid(_ring):
		_ring.queue_free()
	queue_free()


func _exit_tree() -> void:
	if not _done and Engine.time_scale < 1.0:
		Engine.time_scale = 1.0


## Экранный слой: затемнение по краям, круг вокруг объекта, пунктир от шара, карточка.
class _Overlay extends Control:
	var intro: MechanicIntro
	var alpha := 0.0
	var real_t := 0.0
	var praise := false

	func _draw() -> void:
		_paint(self)

	func _paint(ci) -> void:
		if alpha <= 0.01 or intro == null:
			return
		var st := TrackStyles.current()
		var vs := get_viewport_rect().size
		var a := alpha
		# Лёгкое затемнение — фокус на объекте, но трасса видна
		ci.draw_rect(Rect2(Vector2.ZERO, vs), Color(0.015, 0.035, 0.095, 0.38 * a))
		var c := intro.color
		var ball := Vector2.ZERO
		var obj := Vector2.INF
		if intro.stage and is_instance_valid(intro.player):
			ball = intro.stage.screen_pos(intro.player.interpolated_position())
			if is_instance_valid(intro.target):
				obj = intro.stage.screen_pos(intro.target.global_position)
		if obj != Vector2.INF:
			var pulse := 0.5 + 0.5 * sin(real_t * 6.0)
			var r := 70.0 + 14.0 * pulse
			ci.draw_arc(obj, r, 0.0, TAU, 48, Color(c, 0.95 * a), 5.0, true)
			ci.draw_arc(obj, r + 16.0, 0.0, TAU, 48, Color(c, 0.35 * a * (1.0 - pulse)), 3.0, true)
			# Пунктир от шара к объекту, «бегущий» вперёд
			var d := obj - ball
			var n := int(d.length() / 26.0)
			for i in n:
				var k := (float(i) + fmod(real_t * 3.0, 1.0)) / maxf(1.0, n)
				if k > 0.15 and k < 0.85:
					ci.draw_circle(ball + d * k, 4.0, Color(c, 0.8 * a), true, -1.0, true)
		# Карточка сверху
		var w := minf(640.0, vs.x - 40.0)
		# Карточка не закрывает подсвеченный объект: если он вверху — карточка под ним
		var cy := 180.0
		if obj != Vector2.INF and obj.y < cy + 150.0 + 100.0:
			cy = clampf(obj.y + 110.0, 180.0, maxf(180.0, ball.y - 330.0))
		var card := Rect2((vs.x - w) * 0.5, cy, w, 150.0)
		# Аудит: карточка всегда тёмная; в мирах с тёмным текстом интерфейса (Конструктор, Поп-арт)
		# описание сливалось с фоном → на тёмной карточке текст светлый.
		var body_col: Color = st.ui_text if st.ui_text.get_luminance() > 0.5 else Color(0.92, 0.94, 1.0)
		st.box(ci, card, Color(st.ui_bg, 0.96 * a), 22, Color(intro.color, 0.8 * a), 2)
		ci.draw_rect(Rect2(card.position + Vector2(12, 28), Vector2(4, card.size.y - 56)), Color(c, a))
		var title: String = MechanicIntro.TITLES.get(intro.kind, "Новое!")
		if praise:
			title = "Отлично!"
		ci.draw_string(st.font(900), card.position + Vector2(30, 52), ("НОВОЕ: " if not praise else "") + title.to_upper(),
				HORIZONTAL_ALIGNMENT_LEFT, w - 50, 32, Color(st.ui_title, a))
		ci.draw_multiline_string(st.font(600), card.position + Vector2(30, 92), intro.text,
				HORIZONTAL_ALIGNMENT_LEFT, w - 50, 24, 2, Color(body_col, a))
		# Значок касания внизу: «попробуй сам»
		if not praise:
			var tp := Vector2(vs.x * 0.5, vs.y - 300.0)
			var k2 := fmod(real_t * 1.4, 1.0)
			ci.draw_circle(tp, 26.0, Color(1, 1, 1, 0.85 * a), true, -1.0, true)
			ci.draw_arc(tp, 26.0 + 40.0 * k2, 0.0, TAU, 40, Color(1, 1, 1, (1.0 - k2) * 0.8 * a), 4.0, true)
			ci.draw_string(st.font(800), tp + Vector2(-160, 72), "Попробуй: тапни", HORIZONTAL_ALIGNMENT_CENTER, 320, 26, Color(1, 1, 1, a))
