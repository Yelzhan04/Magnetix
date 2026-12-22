class_name EventManager
extends Node
## Мировые события уровня (из JSON): включаются, когда шар входит в отрезок трассы.
## Правило честности: никакого случайного урона. Удары идут по фиксированному узору
## (по очереди слева/справа, начиная с полосы шара), каждый — с предупреждением на полу
## не меньше 0.85 с; смена гравитации/времени объявляется на HUD заранее.
##  electric_storm   — Классика: молнии бьют по очереди в полосы (круг-предупреждение 0.9 с);
##  laser_rush       — лучи перекрывают половину трассы по очереди (вторая половина свободна);
##  magnetic_chaos   — стены впереди мигают и меняют полярность (не ранит);
##  gravity_collapse — Sci-Fi: гравитация влево → невесомость → вправо → невесомость..., смена через 0.8 с после объявления;
##  coin_rush        — дорожки монет, монеты x2;
##  combo_fever      — Поп-арт: монеты x2, окно комбо 4 с, змейка монет;
##  time_distortion  — Ар-деко: механизмы то медленнее, то быстрее (объявляется заранее);
##  factory_overload — Фабрика: грузы падают по очереди в полосы (тень 1 с).
## Старые имена: energy_storm → electric_storm, gravity_shift → gravity_collapse.
## JSON: "events": [{"type":"electric_storm","from":2400,"to":4200}, ...]  (from/to — px от старта)

signal started(type: String, title: String, color: Color)
signal finished(type: String)
signal gravity_dir_changed(dir: int)

const TYPES: Array[String] = ["electric_storm", "laser_rush", "magnetic_chaos", "gravity_collapse", "coin_rush",
	"combo_fever", "time_distortion", "factory_overload"]
const ALIASES := {"energy_storm": "electric_storm", "gravity_shift": "gravity_collapse"}
## Свой короткий звук у каждого события (assets/audio/gen_warn_sfx.py).
const SOUNDS := {"electric_storm": "ev_storm", "laser_rush": "ev_laser", "magnetic_chaos": "ev_chaos",
	"gravity_collapse": "ev_gravity", "coin_rush": "ev_bonus", "combo_fever": "ev_bonus",
	"time_distortion": "ev_time", "factory_overload": "ev_overload"}
const LANES := [70.0, 650.0]
## Гравитационный коллапс: фазы [режим, длительность].
const GRAVITY_SEQ := [["left", 2.2], ["zero", 1.5], ["right", 2.2], ["zero", 1.5]]
## Искажение времени: фазы [масштаб, длительность].
const TIME_SEQ := [[0.5, 2.0], [1.0, 1.0], [1.3, 1.6], [1.0, 1.0]]
const ANNOUNCE := 0.8

var player: MagnetBall
var collectibles: CollectibleManager
var combo: ComboManager
var spawn_root: Node2D
var start_y := 0.0
var events: Array[Dictionary] = []
var gravity_dir := 0
var gravity_force := 2400.0
var zero_magnet := 0.35
## Текст на HUD: что происходит / что будет (пусто — ничего).
var status_text := ""
var status_color := Color.WHITE


static func color_of(type: String) -> Color:
	match type:
		"electric_storm":
			return Color("b45cff")
		"magnetic_chaos":
			return Color("ff4fd8")
		"laser_rush":
			return Color("ff3355")
		"coin_rush":
			return Color("ffc535")
		"gravity_collapse":
			return Color("29ffd1")
		"combo_fever":
			return Color("ff5fa2")
		"time_distortion":
			return Color("d9b45a")
		"factory_overload":
			return Color("f7c613")
	return Color.WHITE


static func canonical(type: String) -> String:
	return str(ALIASES.get(type, type))


func setup(list: Array, start: float) -> void:
	start_y = start
	events.clear()
	append(list)


## Добавить события (бесконечный забег — вместе с новыми блоками трассы).
func append(list: Array) -> void:
	for e in list:
		if typeof(e) != TYPE_DICTIONARY:
			continue
		var type := canonical(str(e.get("type", "")))
		if not type in TYPES:
			push_warning("[Events] пропущено неизвестное событие: %s" % [e])
			continue
		var ev: Dictionary = (e as Dictionary).duplicate()
		ev["type"] = type
		ev["from"] = float(ev.get("from", 0.0))
		ev["to"] = float(ev.get("to", ev["from"] + 1500.0))
		ev["active"] = false
		ev["done"] = false
		ev["timer"] = 0.6
		ev["n"] = 0
		ev["phase"] = 0
		ev["phase_t"] = 0.0
		events.append(ev)
		if type in ["coin_rush", "combo_fever"]:
			_spawn_coin_rush(ev)


func _spawn_coin_rush(ev: Dictionary) -> void:
	# Змейка монет вдоль всего отрезка события (через полосы)
	var d: float = ev["from"] + 150.0
	while d < ev["to"] - 100.0:
		var x := lerpf(90.0, 630.0, 0.5 + 0.5 * sin(d / 260.0))
		collectibles.add_item("coin", Vector2(x, start_y - d))
		d += 55.0


func active_types() -> Array[String]:
	var out: Array[String] = []
	for e in events:
		if e["active"]:
			out.append(e["type"])
	return out


func _physics_process(delta: float) -> void:
	status_text = ""
	if player == null or not player.alive:
		return
	var d := start_y - player.global_position.y
	for e in events:
		var inside: bool = d >= e["from"] and d <= e["to"]
		if inside and not e["active"] and not e["done"]:
			_begin(e)
		elif e["active"] and not inside:
			_end(e)
		if e["active"]:
			_tick(e, delta)


## Полоса шара: 0 — левая половина, 1 — правая.
func _ball_lane() -> int:
	return 0 if player.global_position.x < 360.0 else 1


func _begin(e: Dictionary) -> void:
	e["active"] = true
	var type: String = e["type"]
	AudioManager.play(SOUNDS[type], -3.0)
	var st := Stage3D.current
	# Узор ударов начинается с полосы шара и дальше идёт строго по очереди
	e["lane0"] = _ball_lane()
	match type:
		"coin_rush", "combo_fever":
			collectibles.coin_mult *= 2
			if type == "combo_fever" and combo:
				combo.window = 4.0
			if st:
				st.set_tint(Color(1.0, 0.75, 0.2, 0.18) if type == "coin_rush" else Color(1.0, 0.35, 0.65, 0.16))
		"electric_storm":
			e["timer"] = 0.5
			if st:
				st.set_tint(Color(0.5, 0.2, 1.0, 0.2))
		"factory_overload":
			e["timer"] = 0.4
			if st:
				st.set_tint(Color(1.0, 0.6, 0.1, 0.14))
		"gravity_collapse", "time_distortion":
			e["phase"] = -1
			e["phase_t"] = 1.0     # первая фаза — после объявления
		"magnetic_chaos":
			e["timer"] = 1.0
	started.emit(type, Loc.t("EVENT_" + type), color_of(type))


func _end(e: Dictionary) -> void:
	e["active"] = false
	e["done"] = true
	var st := Stage3D.current
	match e["type"]:
		"coin_rush", "combo_fever":
			collectibles.coin_mult = maxi(1, collectibles.coin_mult / 2)
			if combo:
				combo.window = ComboManager.WINDOW
			if st:
				st.set_tint(Color(0, 0, 0, 0))
		"electric_storm", "factory_overload":
			if st:
				st.set_tint(Color(0, 0, 0, 0))
		"gravity_collapse":
			gravity_dir = 0
			gravity_dir_changed.emit(0)
		"time_distortion":
			Obstacle.event_scale = 1.0
			Obstacle.refresh_scale()
			if st:
				st.set_tint(Color(0, 0, 0, 0))
	AudioManager.play("ev_end", -8.0)
	finished.emit(e["type"])


func _tick(e: Dictionary, delta: float) -> void:
	e["timer"] = float(e["timer"]) - delta
	var p := player.global_position
	var v := player.forward_speed * player.speed_mult
	match e["type"]:
		"electric_storm":
			if e["timer"] <= 0.0:
				e["timer"] = float(e.get("interval", 1.3))
				var strike := StormStrike.new()
				var lane: int = (int(e["lane0"]) + int(e["n"])) % 2
				e["n"] = int(e["n"]) + 1
				strike.position = Vector2(LANES[lane], p.y - v * (strike.warn_t + 0.08))
				spawn_root.add_child(strike)
		"factory_overload":
			if e["timer"] <= 0.0:
				e["timer"] = float(e.get("interval", 1.45))
				var c := FallingCargo.new()
				var lane2: int = (int(e["lane0"]) + int(e["n"])) % 2
				e["n"] = int(e["n"]) + 1
				c.configure({"warn": 1.0, "size": 100.0, "trigger": 0.0, "auto": true})
				c.position = Vector2([96.0, 624.0][lane2], p.y - v * (1.0 + FallingCargo.FALL))
				spawn_root.add_child(c)
		"laser_rush":
			if e["timer"] <= 0.0:
				e["timer"] = float(e.get("interval", 1.6))
				var ls := LaserSweep.new()
				var lane3: int = (int(e["lane0"]) + int(e["n"])) % 2
				e["n"] = int(e["n"]) + 1
				if lane3 == 0:
					ls.setup(40.0, 420.0)
				else:
					ls.setup(300.0, 680.0)
				ls.position = Vector2(360.0, p.y - v * (ls.warn_t + 0.25))
				spawn_root.add_child(ls)
		"magnetic_chaos":
			if e["timer"] <= 0.0:
				e["timer"] = float(e.get("interval", 2.6))
				var n := 0
				for s in get_tree().get_nodes_in_group(Magnetism.GROUP):
					var ms := s as MagneticSurface
					if ms == null or not ms.is_magnetic():
						continue
					var top := ms.global_position.y - maxf(ms.size.x, ms.size.y) * 0.5
					var bottom := ms.global_position.y + maxf(ms.size.x, ms.size.y) * 0.5
					if bottom > p.y - 1500.0 and top < p.y - 250.0:
						ms.begin_swap(0.6)
						n += 1
				if n > 0:
					AudioManager.play("zap", -8.0, 1.4)
		"gravity_collapse":
			_advance(e, delta, GRAVITY_SEQ)
			var mode := _gravity_mode(e)
			match mode:
				"left":
					player.add_force(Vector2(-gravity_force, 0))
				"right":
					player.add_force(Vector2(gravity_force, 0))
				"zero":
					player.mod_magnet *= zero_magnet
			var dir := -1 if mode == "left" else (1 if mode == "right" else 0)
			if dir != gravity_dir:
				gravity_dir = dir
				gravity_dir_changed.emit(dir)
			var nxt: Array = _next_of(e, GRAVITY_SEQ)
			if float(e["phase_t"]) < ANNOUNCE:
				_announce(Loc.t({"left": "STATUS_GRAV_LEFT", "right": "STATUS_GRAV_RIGHT", "zero": "STATUS_ZERO_G"}[str(nxt[0])]), color_of("gravity_collapse"))
		"time_distortion":
			_advance(e, delta, TIME_SEQ)
			var k := 1.0 if int(e["phase"]) < 0 else float(TIME_SEQ[int(e["phase"])][0])
			if not is_equal_approx(Obstacle.event_scale, k):
				Obstacle.event_scale = k
				Obstacle.refresh_scale()
				if Stage3D.current:
					Stage3D.current.set_tint(Color(0.3, 0.45, 1.0, 0.18) if k < 1.0 else (Color(1.0, 0.4, 0.2, 0.16) if k > 1.0 else Color(0, 0, 0, 0)))
				AudioManager.play("slowmo" if k < 1.0 else "speed", -8.0)
			var nxt2: Array = _next_of(e, TIME_SEQ)
			if float(e["phase_t"]) < ANNOUNCE:
				var nk: float = float(nxt2[0])
				_announce(Loc.t("STATUS_TIME_SLOWER" if nk < 1.0 else ("STATUS_TIME_FASTER" if nk > 1.0 else "STATUS_TIME_NORMAL")), color_of("time_distortion"))


## Перейти к следующей фазе последовательности, когда текущая кончилась.
func _advance(e: Dictionary, delta: float, seq: Array) -> void:
	e["phase_t"] = float(e["phase_t"]) - delta
	if float(e["phase_t"]) <= 0.0:
		e["phase"] = (int(e["phase"]) + 1) % seq.size()
		e["phase_t"] = float(seq[int(e["phase"])][1])


func _next_of(e: Dictionary, seq: Array) -> Array:
	return seq[(int(e["phase"]) + 1) % seq.size()]


func _gravity_mode(e: Dictionary) -> String:
	return "" if int(e["phase"]) < 0 else str(GRAVITY_SEQ[int(e["phase"])][0])


func _announce(text: String, c: Color) -> void:
	status_text = text
	status_color = c


## Боковая сила события через dt секунд (для бота-тестировщика), px/с².
func force_at(dt: float) -> float:
	for e in events:
		if e["active"] and e["type"] == "gravity_collapse":
			var mode := _mode_after(e, dt)
			return -gravity_force if mode == "left" else (gravity_force if mode == "right" else 0.0)
	return 0.0


## Множитель магнита события через dt секунд (невесомость), для бота.
func magnet_at(dt: float) -> float:
	for e in events:
		if e["active"] and e["type"] == "gravity_collapse" and _mode_after(e, dt) == "zero":
			return zero_magnet
	return 1.0


func _mode_after(e: Dictionary, dt: float) -> String:
	var ph := int(e["phase"])
	var left := float(e["phase_t"]) - dt
	while left < 0.0:
		ph = (ph + 1) % GRAVITY_SEQ.size()
		left += float(GRAVITY_SEQ[ph][1])
	return "" if ph < 0 else str(GRAVITY_SEQ[ph][0])
