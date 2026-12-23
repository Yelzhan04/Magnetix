class_name RunDirector
extends RefCounted
## INFINITE RUN: режиссёр забега. Решает, какой сегмент трассы будет следующим, что на нём стоит
## и когда сменится мир. Чистая логика без узлов сцены: её целиком прогоняют автотесты.
##
## Правило честности: ряд препятствий ставится, только если из ЛЮБОЙ полосы, на которой игрок мог
## уцелеть до этого, он успевает в свободную полосу на текущей скорости (reach). Движущиеся
## препятствия занимают в расчёте все полосы, до которых достают.

## Скорость, м/с: старт, потолок и как быстро к нему подходит. [ДОГАДКА]
const V0 := 14.0
const V1 := 34.0
const V_SPAN := 2600.0
## С какого метра начинается каждый из пяти этапов.
const STAGES := [0.0, 300.0, 900.0, 1900.0, 3200.0]
## Время между рядами в начале и на пределе, с.
const ROW_SLOW := 1.45
const ROW_FAST := 0.74
## Реакция и время на смену одной полосы, с.
const REACT := 0.30
const SHIFT := 0.19
const MAX_MOVES := 2    # больше двух перестроений подряд игра не требует никогда

const WORLDS := 5
const WORLD_LEN := Vector2(430.0, 600.0)
## На сколько вперёд готова трасса. Мир за развилкой выбирается, когда шар уже свернул,
## поэтому от съезда до следующего сегмента должно быть больше.
const AHEAD := 124.0

## Сегменты: [вид, с какого этапа, вес].
const SECTIONS := [
	["straight", 0, 2.0], ["curve", 0, 3.0], ["up", 0, 1.2], ["down", 0, 1.2], ["wide", 0, 1.0],
	["turn", 1, 2.6], ["wave", 1, 1.4], ["narrow", 1, 1.1], ["jump", 1, 1.3], ["fork", 1, 1.0],
	["snake", 2, 1.8], ["sharp", 2, 1.8], ["bridge", 2, 0.7], ["twist", 2, 0.7],
	["esses", 1, 1.6], ["banked", 1, 1.4], ["mixed", 1, 2.4], ["chicane", 2, 1.3], ["roller", 2, 1.3], ["spiral", 2, 0.7],
]
## Редкие события, по одному на мир: из каких сегментов состоят. Длятся 10–20 секунд.
const EVENTS := ["neon_rush", "quantum_shift", "comic_explosion", "golden_spiral", "factory_overload"]
const EVENT_PLANS := [
	["rush", "rush_bend", "rush"], ["hop", "isle", "hop", "isle", "hop", "isle"], ["boom", "boom_bend", "boom"],
	["spiral", "coil"], ["press", "press_bend", "press"],
]
## Версия генератора. 1 — как раньше: на ней доигрываются недели, начатые до обновления (WeeklyRun).
## 2 — полярные заслоны, магнитные мосты, ящики N/S и двенадцать новых событий.
## 3 — четыре особых участка (SECTS) и четыре события, перестроенные заново (REMADE).
const GEN := 3
## События версии 2 (номера 0–4 — старые): свои у каждого мира, подряд не повторяются.
enum Ev { RHYTHM = 5, STORM, TRAIN, RIFT, SMASH, TREASURE, ECLIPSE, PARADE, CLOCK, BELT,
	RINGS, ROTORS, GRAVITY, CURRENT, HIGHWAY, BRIDGE, ARC, CONVEYOR }
const WORLD_EVENTS := [[0, Ev.RHYTHM, Ev.STORM, Ev.TRAIN], [1, Ev.RIFT, Ev.ECLIPSE], [2, Ev.SMASH, Ev.PARADE],
	[3, Ev.TREASURE, Ev.CLOCK], [4, Ev.TRAIN, Ev.BELT]]
## Версия 3: какое событие на какое заменено.
const REMADE := {0: Ev.HIGHWAY, Ev.RIFT: Ev.BRIDGE, 3: Ev.ARC, Ev.BELT: Ev.CONVEYOR}
## Особые участки бывают в любом мире между событиями: [номер, с какого этапа].
const SECTS := [[Ev.RINGS, 1], [Ev.CURRENT, 1], [Ev.ROTORS, 2], [Ev.GRAVITY, 2]]
const SECT_FIRST := Vector2(750.0, 1000.0)
const SECT_PAUSE := Vector2(60.0, 90.0)       # с от участка до участка
const SECT_AWAY := 15.0                       # с между участком и событием — не меньше
const RING_STEP := 0.8                        # с между кольцами «Магнитного тоннеля»
const FLOW := 0.35                            # попутная машина и груз едут с этой долей скорости шара
const EVENT_FIRST2 := Vector2(350.0, 500.0)
const EVENT_PAUSE2 := Vector2(50.0, 75.0)
const LOUD := ["jump", "twist", "bridge", "fork", "spiral"]
const EVENT_GAP := 50.0        # м до и после события без прыжков, развилок и витков
const RHYTHM_STEP := 1.6       # с между воротами «Полярного ритма»
const TREASURE_COINS := 60
const HASTE := 1.18            # «Ход часов» и «Сбой конвейера»: насколько шар бывает быстрее обычного
const CRATE_RUN := 8.0         # сколько метров ящик N/S успевает проехать навстречу
## Первое событие и пауза между событиями. Паузу считаем в секундах: на скорости метры летят быстрее.
static var event_first := Vector2(650.0, 950.0)
static var event_at := -1.0    # QA: место первого события (--event-at)
static var event_only := -1    # QA: какое событие ставить (--event=N)
const EVENT_PAUSE := Vector2(75.0, 125.0)
## Одиночные препятствия (1 полоса) и парные (2 соседние): [вид, с какого этапа, вес].
const SINGLES := [["block", 0, 4.0], ["riser", 1, 1.6], ["spinner", 1, 1.5], ["press", 2, 1.4], ["hole", 1, 1.2]]
const PAIRS := [["wide", 0, 2.0], ["mover", 1, 2.6], ["laser", 2, 2.0], ["ferry", 2, 1.0], ["gap2", 2, 0.8]]
## Половина длины вдоль трассы и ширины поперёк. Ширина парных — с соседней полосой.
const SIZE := {"block": Vector2(0.75, 0.6), "riser": Vector2(0.75, 0.6), "spinner": Vector2(0.8, 0.45), "press": Vector2(0.75, 0.7),
	"wide": Vector2(1.7, 0.45), "mover": Vector2(0.75, 0.7), "laser": Vector2(1.75, 0.18), "ferry": Vector2(0.95, 0.0), "gate": Vector2(9.0, 0.1), "rail": Vector2(0.8, 0.0),
	"shield": Vector2(0.8, 0.1), "mplate": Vector2(9.0, 0.0), "pcrate": Vector2(0.75, 0.55), "bolt": Vector2(0.8, 1.6),
	"train": Vector2(0.85, 4.5), "belt": Vector2(0.8, 0.0),
	"mring": Vector2(9.0, 0.0), "rotor": Vector2(9.0, 0.25), "auto": Vector2(0.75, 1.25), "cargo": Vector2(0.72, 0.6)}
const LANE_ARM := RunPath.LANE + 0.35   # полуширина рукава развилки
const BONUSES := [["shield", 2.4], ["magnet", 2.4], ["speed", 1.8], ["phase", 1.4], ["double", 1.6], ["gift", 1.2]]

var path: RunPath
var rng := RandomNumberGenerator.new()
## Готовое к показу, по возрастанию s: препятствия и предметы.
var obstacles: Array[Dictionary] = []
var items: Array[Dictionary] = []
var jumps: Array[Dictionary] = []
var forks: Array[Dictionary] = []
var mixes: Array[Dictionary] = []
## Арки: туннели, порталы миров, въезды на рукава развилки.
var arches: Array[Dictionary] = []
## События {kind, a, b} и участки без кварталов по сторонам {a, b} (внутри витков спирали).
var events: Array[Dictionary] = []
var bare_sides: Array[Dictionary] = []
## Журнал для тестов: ряды {s, end, n, blocked, dt, free} и сегменты.
var keep_log := false
var log_rows: Array[Dictionary] = []
var log_sections: Array[Dictionary] = []

var world := 0
var _world_from := 0.0
var _world_len := 0.0
var _last := ""
var _open_fork: Dictionary = {}
var _seen: Array[int] = []
var _pole := 1                  # полюс, который игроку понадобится сейчас (0 — N, 1 — S)
var _gate_s := 0.0
var _bonus_s := 0.0
var _orb_s := 0.0
var _row_end := 0.0             # где кончился прошлый ряд
var _alive: Array[int] = []     # полосы, на которых можно было уцелеть
var _guide := 1                 # по этой полосе ведут монеты
var _coin_s := 0.0
var _plan: Array = []           # оставшиеся сегменты идущего события
var _event := -1                # номер идущего события
var _gen := GEN
var _last_event := -1
var _loud_s := -INF             # где кончился последний прыжок, развилка или виток
var _quiet_to := -INF           # до этого места после события их не ставим
var _haste := 1.0
var _sect_s := INF
var _event_end := -INF
var _last_sect := -1
var _train_lane := 0
var _event_s := 0.0
var _crate_s := 0.0
var _figure := ""               # рисунок из нескольких рядов: слалом, лесенка, коридор
var _figure_left := 0
var _figure_dir := 1


func _init(p: RunPath, seed_value: int, start_world: int = 0, gen: int = GEN) -> void:
	path = p
	_gen = gen
	rng.seed = seed_value
	world = start_world
	_seen = [start_world]
	_world_len = rng.randf_range(WORLD_LEN.x, WORLD_LEN.y) * 0.8
	_bonus_s = 90.0
	_orb_s = 60.0
	_gate_s = 160.0
	_crate_s = 75.0
	var first := EVENT_FIRST2 if gen >= 2 else event_first
	_event_s = rng.randf_range(first.x, first.y)
	if event_at >= 0.0:
		_event_s = event_at
	if gen >= 3:
		_sect_s = rng.randf_range(SECT_FIRST.x, SECT_FIRST.y)
	_add({"kind": "start", "len": 46.0, "n": 3})
	_alive = [0, 1, 2]
	_row_end = 34.0
	_coin_s = 24.0
	_coins_to(44.0, 1)


# --- Темп ---------------------------------------------------------------------------

static func speed(d: float) -> float:
	return V0 + (V1 - V0) * (1.0 - exp(-maxf(0.0, d) / V_SPAN))


static func stage(d: float) -> int:
	var k := 0
	for i in STAGES.size():
		if d >= STAGES[i]:
			k = i
	return k


## Насыщенность 0..1: растёт весь забег, но всё медленнее.
static func heat(d: float) -> float:
	return 1.0 - exp(-maxf(0.0, d) / 1500.0)


## Сколько полос игрок успевает пройти за dt секунд.
static func reach(dt: float) -> int:
	return clampi(int(floorf((dt - REACT) / SHIFT + 0.001)), 0, MAX_MOVES)


static func row_time(d: float) -> float:
	return lerpf(ROW_SLOW, ROW_FAST, heat(d))


# --- Сегменты -------------------------------------------------------------------------

## Достроить трассу так, чтобы впереди шара (путь s) было не меньше AHEAD метров.
func advance(s: float) -> void:
	var grown := false
	while path.length() < s + AHEAD:
		_next_section(s)
		grown = true
	if grown:
		var by_s := func(a: Dictionary, b: Dictionary) -> bool: return float(a["s"]) < float(b["s"])
		obstacles.sort_custom(by_s)
		items.sort_custom(by_s)
		arches.sort_custom(by_s)


func _add(sec: Dictionary) -> Dictionary:
	if not sec.has("wa"):
		sec["wa"] = world
	path.append(sec)
	_last = str(sec["kind"])
	if _last in LOUD:
		_loud_s = path.length()
	if keep_log:
		sec["ev"] = _event
		log_sections.append(sec)
	if _last in ["rush", "rush_bend", "spiral", "coil", "press", "press_bend"]:
		_tunnel(sec, {"rush": 8.0, "rush_bend": 8.0, "spiral": 12.0}.get(_last, 14.0))
	elif _last in ["roll", "over"]:     # под перевёрнутой дорогой арки показывают, где верх
		_tunnel(sec, 12.0)
	elif _last in ["straight", "curve", "turn", "narrow", "bridge", "twist"] and stage(float(sec["s0"])) >= 1:
		if _last in ["bridge", "twist"] or rng.randf() < 0.34:
			_tunnel(sec)
	return sec


## Туннель: ряд арок над дорогой.
func _tunnel(sec: Dictionary, step: float = 9.0) -> void:
	var s := float(sec["s0"]) + 16.0
	while s < float(sec["s0"]) + float(sec["len"]) - 2.0:
		_arch(s, 0.0, path.half_width(s), world)
		s += step


func _arch(s: float, x: float, w: float, of: int, big: bool = false) -> void:
	arches.append({"s": s, "x": x, "w": w, "world": of, "big": big, "event": -1 if _event == Ev.GRAVITY else _event})


func _pick(table: Array, k: int, skip: Array = []) -> String:
	var sum := 0.0
	for r in table:
		if int(r[1]) <= k and not r[0] in skip:
			sum += float(r[2])
	var t := rng.randf() * sum
	for r in table:
		if int(r[1]) <= k and not r[0] in skip:
			t -= float(r[2])
			if t <= 0.0:
				return r[0]
	return table[0][0]


## Знак поворота: трасса не уходит дальше ±75° от общего направления и поэтому не пересекает себя.
func _side(angle: float) -> float:
	if path.end_yaw() + angle > 1.3:
		return -1.0
	if path.end_yaw() - angle < -1.3:
		return 1.0
	return 1.0 if rng.randf() < 0.5 else -1.0


func _next_section(ball_s: float) -> void:
	var s := path.length()
	var k := stage(s)
	var v := speed(s)
	if not _open_fork.is_empty():
		_change_world(ball_s)
		return
	if not _plan.is_empty():
		_event_section(str(_plan.pop_front()), v)
		if _plan.is_empty():
			_end_event()
		return
	var clear := not _last in ["jump", "twist", "bridge", "fork"] if _gen < 2 else s - _loud_s > EVENT_GAP
	if s > _event_s and s - _world_from > 50.0 and clear:
		_start_event(world if _gen < 2 else _pick_event(), s, v)
		return
	if s > _sect_s and event_only < 0 and s - _world_from > 50.0 and clear and s >= _quiet_to and s - _event_end > v * SECT_AWAY and _event_s - s > v * 8.0:
		_start_event(_pick_sect(k), s, v)
		return
	if s - _world_from > _world_len and s >= _quiet_to:
		_world_fork(v)
		return
	var skip: Array = [_last]
	if _last in ["jump", "twist", "bridge", "fork", "spiral"]:
		skip = ["jump", "twist", "bridge", "fork", "spiral"]
	if s < _quiet_to:
		skip = LOUD + [_last]
	var kind := _pick(SECTIONS, k, skip)
	var n := 3
	match kind:
		"straight":
			_fill(_add({"kind": kind, "len": v * 2.6, "n": n}))
		"curve":
			var a := rng.randf_range(0.35, 0.65)
			_fill(_add({"kind": kind, "len": maxf(46.0, v * 2.5), "n": n, "turn": a * _side(a)}))
		"turn":
			var a := rng.randf_range(0.8, 1.15)
			_fill(_add({"kind": kind, "len": maxf(48.0, v * 2.3), "n": n, "turn": a * _side(a)}))
		"sharp":
			var a := rng.randf_range(0.55, 0.75)
			var side := _side(a)
			_fill(_add({"kind": kind, "len": maxf(24.0, v * 1.1), "n": n, "turn": a * side}))
			_fill(_add({"kind": "after", "len": v * 1.6, "n": n}))
		"snake":
			var a := rng.randf_range(0.35, 0.5)
			_fill(_add({"kind": kind, "len": maxf(62.0, v * 3.0), "n": n, "bend": a * _side(a)}))
		"up", "down":
			var dh := rng.randf_range(5.0, 9.0) * (1.0 if kind == "up" else -1.0)
			if absf(path.end_z() + dh) > 26.0:
				dh = -dh
			var a := rng.randf_range(0.0, 0.4)
			_fill(_add({"kind": kind, "len": maxf(44.0, v * 2.4), "n": n, "dh": dh, "turn": a * _side(a)}))
		"wave":
			_fill(_add({"kind": kind, "len": maxf(56.0, v * 2.8), "n": n, "wave": rng.randf_range(0.7, 1.1), "waves": 2.0}))
		"wide":
			n = 5 if k >= 2 and rng.randf() < 0.5 else 4
			var a := rng.randf_range(0.0, 0.5)
			_fill(_add({"kind": kind, "len": v * 3.2 + 14.0, "n": n, "turn": a * _side(a)}))
		"narrow":
			var a := rng.randf_range(0.2, 0.6)
			_fill(_add({"kind": kind, "len": v * 2.4 + 14.0, "n": 2, "turn": a * _side(a)}))
		"bridge":
			var a := rng.randf_range(0.2, 0.5)
			_calm(_add({"kind": kind, "len": v * 1.5 + 16.0, "n": 1, "turn": a * _side(a)}))
		"twist":
			_calm(_add({"kind": kind, "len": maxf(56.0, v * 2.6), "n": n, "twist": 1.0 if rng.randf() < 0.5 else -1.0}))
		"esses":
			var a := rng.randf_range(0.32, 0.46)
			_fill(_add({"kind": kind, "len": maxf(88.0, v * 4.2), "n": n, "bend": a * (1.0 if rng.randf() < 0.5 else -1.0), "bends": 2.0}))
		"banked":
			var a := rng.randf_range(0.85, 1.15)
			_fill(_add({"kind": kind, "len": maxf(56.0, v * 2.6), "n": n, "turn": a * _side(a), "bank": 2.1}))
		"chicane":
			var a := rng.randf_range(0.45, 0.6)
			var side := _side(a)
			_fill(_add({"kind": kind, "len": maxf(24.0, v * 1.1), "n": n, "turn": a * side}))
			_fill(_add({"kind": "after", "len": maxf(26.0, v * 1.2), "n": n, "turn": -a * side}))
			_fill(_add({"kind": "after", "len": v * 1.2, "n": n}))
		"roller":
			_fill(_add({"kind": kind, "len": maxf(66.0, v * 3.2), "n": n, "wave": rng.randf_range(0.7, 1.0), "waves": 2.0,
					"bend": rng.randf_range(0.3, 0.45) * _side(0.45)}))
		"mixed":      # случайная смесь поворота, высоты, волны, змейки, наклона и ширины
			_fill(_add(_mixture(v, k)))
		"spiral":
			_spiral(v)
		"jump":
			_jump(v)
		"fork":
			_fork(v, 44.0, {"kind": "path"})


func _mixture(v: float, k: int) -> Dictionary:
	var sec := {"kind": "mixed", "len": maxf(60.0, v * rng.randf_range(2.6, 3.6)), "n": 3}
	var a := rng.randf_range(0.2, 0.8)
	sec["turn"] = a * _side(a)
	sec["bank"] = rng.randf_range(0.8, 1.9)
	if rng.randf() < 0.6:
		var dh := rng.randf_range(-6.0, 6.0)
		sec["dh"] = dh if absf(path.end_z() + dh) < 26.0 else -dh
	if rng.randf() < 0.45:
		sec["wave"] = rng.randf_range(0.3, 0.7)
		sec["waves"] = float(rng.randi_range(1, 2))
	if rng.randf() < 0.4:
		sec["bend"] = rng.randf_range(-0.25, 0.25)
	if rng.randf() < 0.3:
		sec["n"] = 4 if k >= 2 or rng.randf() < 0.5 else 2
		sec["len"] = float(sec["len"]) + 14.0
	return sec


## Виток: трасса делает полный круг и проходит под собой (или над собой) с запасом по высоте.
func _spiral(v: float) -> void:
	var dh := -15.0 if path.end_z() > -8.0 else 15.0
	var side := 1.0 if rng.randf() < 0.5 else -1.0
	var sec := _add({"kind": "spiral", "len": maxf(180.0, v * 7.2), "n": 3, "turn": TAU * side, "dh": dh, "bank": 1.6})
	bare_sides.append({"a": float(sec["s0"]) + 8.0, "b": float(sec["s0"]) + float(sec["len"])})
	if _event == Ev.ARC:
		_arc(sec, 2 if side > 0.0 else 0)
	else:
		_fill(sec)


# --- События ------------------------------------------------------------------------------

func _start_event(kind: int, s: float, v: float) -> void:
	_event = kind
	_plan = ["ev", "ev_bend", "ev"]
	if kind < 5:
		_plan = (EVENT_PLANS[world] as Array).duplicate()
	elif kind in [Ev.SMASH, Ev.TREASURE, Ev.ECLIPSE, Ev.RINGS, Ev.ROTORS, Ev.CURRENT]:
		_plan.pop_back()      # эти короче
	elif kind == Ev.GRAVITY:
		_plan = ["roll", "over", "roll"]
	elif kind == Ev.ARC:
		_plan = ["spiral", "coil"]
	_haste = HASTE if kind in [Ev.CLOCK, Ev.BELT] else 1.0
	_world_len += v * 15.0      # событие не отнимает время у самого мира
	_figure = ""
	events.append({"kind": kind, "world": world, "a": s, "b": INF})


func _event_section(kind: String, v: float) -> void:
	match kind:
		"rush", "press", "boom":
			var a := rng.randf_range(0.0, 0.3)
			_fill(_add({"kind": kind, "len": v * 4.0, "n": 3, "turn": a * _side(a)}))
		"rush_bend", "press_bend", "boom_bend":
			var a := rng.randf_range(0.3, 0.42)
			_fill(_add({"kind": kind, "len": maxf(80.0, v * 5.0), "n": 3, "bend": a * (1.0 if rng.randf() < 0.5 else -1.0), "bends": 2.0}))
		"hop":        # парящие платформы: между ними шар летит сам
			_jump(v)
		"isle":
			_fill(_add({"kind": kind, "len": v * 2.2, "n": 3}))
		"ev", "ev_bend":
			var a := rng.randf_range(0.2, 0.36)
			var sec := {"kind": kind, "len": v * 4.6, "n": 3}
			if kind == "ev":
				sec["turn"] = a * _side(a)
			else:
				sec["len"] = maxf(80.0, v * 5.0)
				sec["bend"] = a * (1.0 if rng.randf() < 0.5 else -1.0)
				sec["bends"] = 2.0
			_event_fill(_add(sec))
		"spiral":
			_spiral(v)
		"roll", "over":     # пол-оборота, дорога вниз головой, ещё пол-оборота
			var a := rng.randf_range(0.1, 0.25)
			var sec := {"kind": kind, "len": maxf(48.0, v * (2.5 if kind == "roll" else 5.0)), "n": 3, "turn": a * _side(a)}
			if _plan.is_empty():
				sec["roll0"] = 0.5
			if kind == "over":
				sec["roll0"] = 0.5
				_fill(_add(sec))
			else:
				sec["twist"] = 0.5
				_helix(_add(sec))
		"coil":
			_calm(_add({"kind": kind, "len": maxf(76.0, v * 3.4), "n": 3, "twist": 1.0 if rng.randf() < 0.5 else -1.0}))


func _end_event() -> void:
	events[-1]["b"] = path.length()
	var sect := is_sect(_event)
	if not sect:
		_last_event = _event
	_event = -1
	_haste = 1.0
	var v := speed(path.length())
	if sect and event_only < 0:
		_sect_s = path.length() + v * rng.randf_range(SECT_PAUSE.x, SECT_PAUSE.y)
		_event_s = maxf(_event_s, path.length() + v * SECT_AWAY)
	else:
		var pause := EVENT_PAUSE2 if _gen >= 2 else EVENT_PAUSE
		_event_s = path.length() + v * rng.randf_range(pause.x, pause.y)
		_event_end = path.length()
	if _gen >= 2:
		_quiet_to = path.length() + EVENT_GAP


# --- События версии 2 -----------------------------------------------------------------------

func _pick_event() -> int:
	if event_only >= 0:
		return event_only
	var list: Array = WORLD_EVENTS[world]
	if _gen >= 3:
		list = list.map(func(e: int) -> int: return REMADE.get(e, e))
	list = list.filter(func(e: int) -> bool: return e != _last_event)
	return list[rng.randi() % list.size()]


static func is_sect(kind: int) -> bool:
	return kind >= Ev.RINGS and kind <= Ev.CURRENT


func _pick_sect(k: int) -> int:
	var list := SECTS.filter(func(q: Array) -> bool: return k >= int(q[1]) and int(q[0]) != _last_sect)
	_last_sect = list[rng.randi() % list.size()][0]
	return _last_sect


func _event_fill(sec: Dictionary) -> void:
	match _event:
		Ev.RHYTHM:
			_beat(sec, _gate_row, RHYTHM_STEP)
		Ev.PARADE:
			_beat(sec, _shields, 1.5)
		Ev.RIFT:
			_rift(sec)
		Ev.TRAIN:
			_train(sec)
		Ev.SMASH:
			_smash(sec)
		Ev.TREASURE:
			_treasure(sec)
		Ev.RINGS:
			_rings(sec)
		Ev.ROTORS:
			_rotors(sec)
		Ev.CURRENT:
			_current(sec)
		Ev.BRIDGE:
			_bridges(sec)
		_:
			if _event in [Ev.BELT, Ev.CONVEYOR]:
				_belts(sec)
			_fill(sec)


## Одинаковые ряды в ровном ритме: ворота или щиты каждые step секунд.
func _beat(sec: Dictionary, row: Callable, step: float) -> void:
	var s0 := float(sec["s0"])
	var end := s0 + float(sec["len"])
	var n := int(sec["n"])
	var v := speed(s0)
	if _alive.size() != n or path.lane_count(s0) != n:
		_set_lanes(n, s0)
	var s := maxf(_row_end + v * step, s0 + 1.0)
	while s < end - 1.0:
		row.call(s, n, (s - _row_end) / v)
		s += v * step
	_coins_to(minf(end - 1.0, _row_end + v * 0.5), _guide)


func _gate_row(s: float, n: int, _dt: float) -> bool:
	_coins_to(s - 1.2, _guide)
	_pole = 1 - _pole
	var o := _ob("gate", s, 0, 0.0)
	o["pole"] = _pole
	o["w"] = RunPath.width_for(n)
	_note(s, s, n, [], (s - _row_end) / speed(s), _alive.duplicate())
	_set_lanes(n, s)
	_row_end = s
	return true


## Полярный заслон: каждая полоса закрыта щитом N, S или глухим. Свой щит пропускает.
## solid_n — сколько глухих; на параде букв их нет.
func _shields(s: float, n: int, dt: float) -> bool:
	var solid_n := 0 if n < 3 or _event == Ev.PARADE else (1 if n < 5 else 2)
	var moves := reach(dt - 0.15)     # время ещё и на касание
	for attempt in 8:
		var order := range(n)
		for i in range(n - 1, 0, -1):
			var j := rng.randi_range(0, i)
			var t: int = order[i]
			order[i] = order[j]
			order[j] = t
		var solid: Array = order.slice(0, solid_n)
		var free: Array = order.slice(solid_n)
		free.sort()
		if not _fair(_alive, free, moves):
			continue
		var bad: Array[int] = []
		bad.assign(solid)
		_note(s, s, n, bad, dt, _alive.duplicate())
		var p := rng.randi() % 2
		for l: int in n:
			var o := _ob("shield", s, l, path.lane_x(s, l))
			o["pole"] = -1
			if not l in solid:
				o["pole"] = p
				p = 1 - p
		var guide := _near(free, _guide)
		_coins_to(s - 1.2, _guide, guide)
		_guide = guide
		_alive.assign(free)
		_row_end = s
		return true
	return false


## Магнитный мост: разрыв во всю ширину, плиты держат только шар своего полюса. Между плитами —
## кусок обычной дороги: есть где сменить полюс.
func _plates(s: float, n: int, count: int) -> float:
	var v := speed(s) * _haste
	_coins_to(s - 1.0, _guide)
	var at := s
	for i in count:
		var ln := maxf(9.0, v * 0.8)
		_pole = 1 - _pole
		path.cut(at, at + ln, 255)
		var o := _ob("mplate", at + ln * 0.5, 0, 0.0)
		o["pole"] = _pole
		o["half"] = ln * 0.5
		o["w"] = path.half_width(at)
		o["lanes"] = n
		for j in 4:
			_item("coin", at + ln * (0.2 + 0.2 * j), path.lane_x(at + ln * 0.5, mini(_guide, n - 1)), 0.0)
		_note(at, at + ln, n, [], (at - _row_end) / v, _alive.duplicate())
		_row_end = at + ln
		at += ln + v * 0.55
	_coin_s = _row_end + 2.0
	_set_lanes(n, _row_end)
	return _row_end


static func plates_len(v: float, count: int) -> float:
	return count * maxf(9.0, v * 0.8) + (count - 1) * v * 0.55


## Ящики N и S едут навстречу по всем полосам: свой полюс сбрасывает ящик с дороги.
func _pole_crates(s: float, n: int) -> float:
	_coins_to(s - CRATE_RUN - 1.0, _guide)
	var p := rng.randi() % 2
	for l in n:
		var o := _ob("pcrate", s, l, path.lane_x(s, l))
		o["pole"] = p
		o["base"] = s
		p = 1 - p
	_note(s, s, n, [], (s - CRATE_RUN - _row_end) / speed(s), _alive.duplicate())
	_coin_s = maxf(_coin_s, s + 2.0)
	_set_lanes(n, s)
	_row_end = s
	return s


## Разлом: ряды выпавших плит вперемешку с магнитными мостами.
func _rift(sec: Dictionary) -> void:
	var s0 := float(sec["s0"])
	var end := s0 + float(sec["len"])
	var n := int(sec["n"])
	var v := speed(s0)
	if _alive.size() != n or path.lane_count(s0) != n:
		_set_lanes(n, s0)
	var s := maxf(_row_end + v * 1.1, s0 + v * 1.1)   # число полос только что сменилось: дать оглядеться
	var plate := false
	while s < end - v * 0.4 - 2.0:
		if plate and s + plates_len(v, 1) < end - 2.0:
			s = _plates(s, n, 1)
		else:
			var dt := (s - _row_end) / v
			var free: Array = _one_free(n, reach(dt))
			var ln := v * 0.35
			var bad: Array[int] = []
			var mask := 0
			for l in n:
				if not l in free:
					bad.append(l)
					mask |= 1 << l
			_note(s, s + ln, n, bad, dt, _alive.duplicate())
			_coins_to(s - 1.2, _guide, free[0])
			_guide = free[0]
			path.cut(s, s + ln, mask)
			_alive.assign(free)
			_row_end = s + ln
			s = _row_end
			_coins_to(s + 1.0, _guide)
		plate = not plate
		s += v * 1.05
	_coins_to(minf(end - 1.0, _row_end + v * 0.5), _guide)


## Случайная полоса, до которой успеет шар из любой живой; если одной мало — две соседние средние.
func _one_free(n: int, moves: int) -> Array:
	var ok := []
	for l in n:
		if _fair(_alive, [l], moves):
			ok.append([l])
	if ok.is_empty():
		return [1, 2] if n > 3 else [n / 2]
	return ok[rng.randi() % ok.size()]


## Встречный поезд: состав идёт по одной крайней полосе всё событие, на остальных — обычные ряды.
func _train(sec: Dictionary) -> void:
	var s0 := float(sec["s0"])
	var end := s0 + float(sec["len"])
	var n := int(sec["n"])
	var v := speed(s0)
	var first: bool = events[-1]["a"] == s0 or not events[-1].has("train")
	if first:
		_set_lanes(n, s0)
		_train_lane = 0 if rng.randf() < 0.5 else n - 1
		events[-1]["train"] = _train_lane
	var from := s0
	if first:
		from = maxf(_row_end, s0) + v * 1.6     # гудок и свет на полосе заранее
		var was := _alive.duplicate()
		_alive.assign(range(n).filter(func(l: int) -> bool: return l != _train_lane))
		_note(from, from, n, [_train_lane] as Array[int], 1.6, was)
		_guide = _near(_alive, _guide)
		_row_end = from
		events[-1]["train_a"] = from
	var stop := end if not _plan.is_empty() else end - v * 0.8
	events[-1]["train_b"] = stop
	var c := from
	while c + 1.0 < stop:
		var half := minf(4.5, (stop - c) * 0.5)
		var o := _ob("train", c + half, _train_lane, path.lane_x(c + half, _train_lane))
		o["half"] = half
		o["var"] = 1 if first and c == from else 0
		c += half * 2.0
	var s := _row_end + v * 1.0
	while s < stop - 3.0:
		var dt := (s - _row_end) / v
		var open: Array = range(n).filter(func(l: int) -> bool: return l != _train_lane)
		var free: Array = [open[rng.randi() % open.size()]]
		if not _fair(_alive, free, reach(dt)):
			free = [_alive[0]]
		var bad: Array[int] = []
		for l: int in open:
			if not l in free:
				bad.append(l)
		var row_end := s
		var was2 := _alive.duplicate()
		for l in bad:
			row_end = maxf(row_end, _put_single(s, l))
		_note(s, row_end, n, ([_train_lane] as Array[int]) + bad, dt, was2)
		_coins_to(s - 1.2, _guide, free[0])
		_guide = free[0]
		_coins_to(row_end + 1.0, _guide)
		_alive.assign(free)
		_row_end = row_end
		s = row_end + v * maxf(1.0, row_time(s))


## Комикс-разгром: шар неуязвим и сносит всё (RunSim), поэтому препятствия стоят стеной.
func _smash(sec: Dictionary) -> void:
	var s0 := float(sec["s0"])
	var end := s0 + float(sec["len"])
	var n := int(sec["n"])
	var v := speed(s0)
	_set_lanes(n, s0)
	var s := maxf(_row_end + v * 1.2, s0 + 2.0)
	var stop := end - (1.0 if not _plan.is_empty() else v * 1.6)
	while s < stop:
		for l in n:
			if rng.randf() < 0.8:
				_ob("block", s, l, path.lane_x(s, l))
		s += v * 0.42
	_row_end = end - (0.0 if not _plan.is_empty() else v * 0.8)
	_coin_s = end


## Сокровищница: препятствий нет, монеты идут узорами. За событие не больше TREASURE_COINS.
func _treasure(sec: Dictionary) -> void:
	var s0 := float(sec["s0"])
	var n := int(sec["n"])
	var ln := float(sec["len"])
	_set_lanes(n, s0)
	var count := TREASURE_COINS / 2 - 2
	var waves := float(rng.randi_range(2, 3))
	var kind := rng.randi() % 3
	for i in count:
		var u := (i + 0.5) / count
		var s := s0 + 2.0 + (ln - 4.0) * u
		var k := 0.0
		match kind:
			0:    # волна от края к краю
				k = sin(TAU * waves * u)
			1:    # лесенка по полосам
				k = float(int(u * waves * 4.0) % 3 - 1)
			_:    # две нити, которые сходятся и расходятся
				k = (1.0 if i % 2 == 0 else -1.0) * absf(cos(PI * waves * u))
		_item("coin", s, k * path.lane_x(s, n - 1), 0.0)
	_coin_s = s0 + ln
	_row_end = s0 + ln - 2.0


## Сбой конвейера: полосы-ленты. Стрелки на полу видны заранее: вперёд — быстрее, назад — медленнее.
func _belts(sec: Dictionary) -> void:
	if not events[-1].has("belt"):
		events[-1]["belt"] = rng.randi() % 3
	var s := float(sec["s0"]) + 4.0
	while s < float(sec["s0"]) + float(sec["len"]) - 2.0:
		for l in int(sec["n"]):
			var dir := belt_dir(l, int(events[-1]["belt"]))
			if dir != 0:
				_ob("belt", s, l, path.lane_x(s, l))["var"] = 0 if dir > 0 else 1
		s += 9.0


## Куда тянет лента полосы: +1 быстрее, −1 медленнее, 0 — обычная дорога.
static func belt_dir(lane: int, turn: int) -> int:
	return [1, 0, -1][(lane + turn) % 3]


# --- Версия 3: особые участки и перестроенные события -----------------------------------------------

## Начало сетки участка: до первого ряда не меньше secs секунд. Если число полос только что
## сменилось, ряд ждёт, пока новые полосы появятся и игрок успеет на них перейти.
func _grid(sec: Dictionary, secs: float) -> float:
	var s0 := float(sec["s0"])
	var v := speed(s0)
	if _alive.size() != int(sec["n"]) or path.lane_count(s0) != int(sec["n"]):
		_set_lanes(int(sec["n"]), s0)
		_row_end = maxf(_row_end, s0 + float(sec["blend"]) * 0.6)
		secs = maxf(secs, 1.0)
	return maxf(_row_end + v * secs, s0 + 1.0)


## Поставить ряд обычных препятствий на полосы bad и провести монеты к полосе guide.
func _wall(s: float, n: int, bad: Array[int], guide: int) -> void:
	var was := _alive.duplicate()
	var row_end := s
	for l in bad:
		row_end = maxf(row_end, _put_single(s, l))
	_note(s, row_end, n, bad, (s - _row_end) / speed(s), was)
	_coins_to(s - 1.2, _guide, guide)
	_guide = guide
	_coins_to(row_end + 1.0, _guide)
	_alive.assign(range(n).filter(func(l: int) -> bool: return not l in bad))
	_row_end = row_end


## Магнитный тоннель: кольца N и S подряд. Свой полюс даёт заряд сверхрежима, чужой просто пропускает.
## Каждый третий удар ритма — препятствие на одной полосе.
func _rings(sec: Dictionary) -> void:
	var end := float(sec["s0"]) + float(sec["len"])
	var n := int(sec["n"])
	var s := _grid(sec, 1.0)
	var v := speed(s)
	var i := 0
	while s < end - 1.0:
		if i % 3 == 2:
			var l := rng.randi() % n
			var free: Array = range(n).filter(func(q: int) -> bool: return q != l)
			_wall(s, n, [l] as Array[int], _near(free, _guide))
			s = maxf(s + v * RING_STEP, _row_end + v * 0.45)
		else:
			_pole = 1 - _pole if rng.randf() < 0.65 else _pole
			var o := _ob("mring", s, 0, 0.0)
			o["pole"] = _pole
			o["w"] = path.half_width(s)
			s += v * RING_STEP
		i += 1
	_coins_to(minf(end - 1.0, _row_end + v * 0.5), _guide)


## Вращающийся проход: колесо закрывает все полосы, кроме одной. Она заранее отмечена светом на дороге.
func _rotors(sec: Dictionary) -> void:
	var end := float(sec["s0"]) + float(sec["len"])
	var n := int(sec["n"])
	var s := _grid(sec, 1.5)
	var v := speed(s)
	while s < end - 1.0:
		var dt := (s - _row_end) / v
		var open := range(n).filter(func(l: int) -> bool: return l != _guide and _fair(_alive, [l], reach(dt)))
		var free: int = open[rng.randi() % open.size()] if not open.is_empty() else int(_one_free(n, reach(dt))[0])
		var bad: Array[int] = []
		bad.assign(range(n).filter(func(l: int) -> bool: return l != free))
		var o := _ob("rotor", s, free, 0.0)
		o["w"] = path.half_width(s)
		o["free"] = free
		o["dir"] = 1.0 if free > _guide else -1.0
		o["v"] = v
		path.shine(s - v * 0.95, s + 2.0, 1 << free)
		_note(s, s, n, bad, dt, _alive.duplicate())
		_coins_to(s - 1.2, _guide, free)
		_guide = free
		_alive.assign([free])
		_row_end = s
		s += v * clampf(row_time(s) * 1.35, 1.1, 1.6)
	_coins_to(minf(end - 1.0, _row_end + v * 0.5), _guide)


## Энергетический коридор: полосы загораются по очереди. На горящей больше сфер, но в конце её
## закрывает препятствие: надо перейти на следующую.
func _current(sec: Dictionary) -> void:
	var end := float(sec["s0"]) + float(sec["len"])
	var n := int(sec["n"])
	var s := _grid(sec, 0.7)
	var v := speed(s)
	var lit := clampi(_guide, 0, n - 1)
	while s < end - v * 0.6:
		var to := minf(s + v * clampf(row_time(s) * 1.25, 1.05, 1.5), end - 1.0)
		path.shine(s, to - 1.5, 1 << lit)
		_item("orb", (s + to) * 0.5, path.lane_x((s + to) * 0.5, lit), 0.0)
		_guide = lit
		var next := lit + (1 if rng.randf() < 0.5 else -1)
		if next < 0 or next >= n:
			next = 2 * lit - next
		var bad: Array[int] = [lit]
		var far := 3 - lit - next
		if n == 3 and stage(s) >= 2 and rng.randf() < 0.45 and _fair(_alive, [next], reach((to - _row_end) / v)):
			bad.append(far)
			bad.sort()
		_wall(to, n, bad, next)
		lit = next
		s = _row_end + 1.0
	_coins_to(minf(end - 1.0, _row_end + v * 0.5), _guide)


## Гравитационный коридор: пока дорога переворачивается, рядов нет, монеты идут спиралью.
func _helix(sec: Dictionary) -> void:
	var s0 := float(sec["s0"])
	var ln := float(sec["len"])
	var n := int(sec["n"])
	_set_lanes(n, s0)
	var from := maxf(_coin_s, s0 + 4.0)
	var count := 9
	for i in count:
		var s := lerpf(from, s0 + ln - 8.0, (i + 0.5) / count)
		_item("coin", s, sin(TAU * 1.5 * (i + 0.5) / count) * path.lane_x(s, n - 1), 0.0)
	_coin_s = s0 + ln
	_row_end = s0 + ln - 4.0


## Квантовый мост: у каждой полосы своя плита, соседние — разных полюсов. Можно сменить полюс
## или перейти на соседнюю полосу. Мосты чередуются с рядами выпавших плит.
func _bridges(sec: Dictionary) -> void:
	var end := float(sec["s0"]) + float(sec["len"])
	var n := int(sec["n"])
	var s := _grid(sec, 1.1)
	var v := speed(s)
	var plate := true
	while s < end - v * 0.4 - 2.0:
		if plate and s + plates_len(v, 1) < end - 2.0:
			s = _lane_plates(s, n)
			if s + v * 0.7 + plates_len(v, 1) < end - 2.0 and rng.randf() < 0.6:
				s = _lane_plates(s + v * 0.7, n)
		else:
			var dt := (s - _row_end) / v
			var free: int = _one_free(n, reach(dt))[0]
			var ln := v * 0.35
			var bad: Array[int] = []
			bad.assign(range(n).filter(func(l: int) -> bool: return l != free))
			var mask := 0
			for l in bad:
				mask |= 1 << l
			_note(s, s + ln, n, bad, dt, _alive.duplicate())
			_coins_to(s - 1.2, _guide, free)
			_guide = free
			path.cut(s, s + ln, mask)
			_alive.assign([free])
			_row_end = s + ln
			s = _row_end
			_coins_to(s + 1.0, _guide)
		plate = not plate
		s += v * 1.05
	_coins_to(minf(end - 1.0, _row_end + v * 0.5), _guide)


func _lane_plates(s: float, n: int) -> float:
	var v := speed(s)
	var ln := maxf(9.0, v * 0.8)
	_coins_to(s - 1.0, _guide)
	path.cut(s, s + ln, 255)
	var first := rng.randi() % 2
	for l in n:
		var o := _ob("mplate", s + ln * 0.5, l, path.lane_x(s + ln * 0.5, l))
		o["pole"] = (first + l) % 2
		o["half"] = ln * 0.5
		o["w"] = RunPath.LANE * 0.5
		o["own"] = true       # держит только свою полосу
	for j in 4:
		var at := s + ln * (0.2 + 0.2 * j)
		_item("coin", at, path.lane_x(at, _guide), 0.0)
	_note(s, s + ln, n, [], (s - _row_end) / v, _alive.duplicate())
	_row_end = s + ln
	_coin_s = _row_end + 2.0
	_set_lanes(n, _row_end)
	return _row_end


## Золотая спираль: по внутренней дуге идут монеты, на внешней между препятствиями лежат сферы.
func _arc(sec: Dictionary, inner: int) -> void:
	var end := float(sec["s0"]) + float(sec["len"])
	var n := int(sec["n"])
	var s := _grid(sec, 1.2)
	var v := speed(s)
	var outer := n - 1 - inner
	var i := 0
	while s < end - 2.0:
		var bad: Array[int] = []
		if i % 3 == 2:          # изредка перекрыта и внутренняя дуга
			bad = [inner] as Array[int]
			if rng.randf() < 0.5:
				bad.append(outer)
		else:
			bad = [outer] as Array[int]
			if stage(s) >= 1 and rng.randf() < 0.6:
				bad.append(1)
		bad.sort()
		var free: Array = range(n).filter(func(l: int) -> bool: return not l in bad)
		if not _fair(_alive, free, reach((s - _row_end) / v)):
			bad = [outer] as Array[int]
			free = range(n).filter(func(l: int) -> bool: return l != outer)
		_wall(s, n, bad, _near(free, inner))
		var step := v * maxf(1.05, row_time(s))
		if i % 2 == 0 and _row_end + step < end - 2.0:
			_item("orb", _row_end + step * 0.5, path.lane_x(_row_end + step * 0.5, outer), 0.0)
		s = _row_end + step
		i += 1
	_coins_to(minf(end - 1.0, _row_end + v * 0.5), _guide)


## Машина или груз: едет по своей полосе (flow — доля скорости шара, минус — навстречу) и встречает
## шар ровно в точке base, поэтому честность ряда считается как для неподвижного препятствия.
func _put_mover(s: float, lane: int) -> float:
	var kind := "auto" if _event == Ev.HIGHWAY else "cargo"
	var flow := FLOW
	if kind == "cargo":
		flow *= belt_dir(lane, int(events[-1]["belt"]))
	var half: float = SIZE[kind].y / (1.0 - flow)
	var o := _ob(kind, s + half - 0.5, lane, path.lane_x(s + half, lane))
	o["base"] = o["s"]
	o["flow"] = flow
	return s + half * 2.0 - 0.5


## Спокойный участок: только монеты и бонус.
func _calm(sec: Dictionary) -> void:
	var s0 := float(sec["s0"])
	var end := s0 + float(sec["len"])
	_set_lanes(int(sec["n"]), s0)
	_coins_to(end - 6.0, _mid())
	_maybe_bonus(end - 5.0)
	_row_end = end - 2.0


## Прыжок: разгонная плита и разрыв во всю ширину. Шар летит сам, поэтому пройти можно всегда.
func _jump(v: float) -> void:
	var fly := v * rng.randf_range(0.95, 1.15)
	var sec := _add({"kind": "jump", "len": 12.0 + fly + 16.0, "n": 3, "dh": rng.randf_range(-3.5, 0.0) if path.end_z() > -20.0 else 0.0})
	var a := float(sec["s0"]) + 12.0
	var b := a + fly
	path.cut(a + 1.0, b - 2.5, 255)
	var hop := {"a": a, "b": b, "h": 1.5 + fly * 0.075}
	jumps.append(hop)
	obstacles.append({"kind": "pad", "s": a - 1.6, "x": 0.0, "world": world, "lane": 1, "var": 0})
	_set_lanes(3, float(sec["s0"]))
	var lane := rng.randi_range(0, 2)
	_coin_s = a + fly * 0.12
	for i in 7:
		var s := a + fly * (0.14 + 0.72 * i / 6.0)
		_item("coin", s, path.lane_x(s, lane), jump_height(hop, s) + 0.1)
	_coin_s = b + 2.0
	_row_end = b + 2.0
	_alive = [0, 1, 2]


static func jump_height(hop: Dictionary, s: float) -> float:
	var u := clampf((s - float(hop["a"])) / (float(hop["b"]) - float(hop["a"])), 0.0, 1.0)
	return 4.0 * float(hop["h"]) * u * (1.0 - u)


## Развилка: дорога расширяется, делится на два рукава разной высоты и сходится обратно.
func _fork(v: float, body: float, info: Dictionary) -> Dictionary:
	var ramp := 16.0
	var split := 20.0
	var up := 1.0 if rng.randf() < 0.5 else -1.0
	var a := rng.randf_range(0.2, 0.55)
	var sec := _add({"kind": "fork", "len": split + ramp + maxf(body, v * 2.0) + ramp, "n": 4, "split": split, "fork": ramp,
			"gap": rng.randf_range(1.8, 2.6), "lift": [1.7 * up, -1.1 * up], "turn": a * _side(a)})
	var s0 := float(sec["s0"])
	info.merge({"s0": s0, "split": s0 + split, "end": s0 + float(sec["len"]), "chosen": -1})
	var rich := rng.randi_range(0, 1)       # на одном рукаве монеты и сферы, на другом бонус
	info["left"] = "coin" if rich == 0 else "bonus"
	info["right"] = "coin" if rich == 1 else "bonus"
	forks.append(info)
	for side in 2:   # въезд на каждый рукав: у развилки миров — в стиле мира, куда она ведёт
		var as_s := s0 + split + ramp * 0.8
		_arch(as_s, (path.lane_x(as_s, side * 2) + path.lane_x(as_s, side * 2 + 1)) * 0.5, LANE_ARM,
				int(info["worlds"][side]) if info.has("worlds") else world, info.has("worlds"))
	_set_lanes(4, s0)
	var from := s0 + split + ramp
	var to := s0 + float(sec["len"]) - ramp
	for arm in 2:
		var base := arm * 2
		var hot := arm == rich
		var s := from + v * 0.5
		var free := base + rng.randi_range(0, 1)
		while s < to:
			var end := s
			if stage(s) >= 1 or hot:
				var bad := base + (1 - (free - base))
				end = _put_single(s, bad, arm)
				_note(s, end, 4, [bad], maxf(0.9, row_time(s)), [base, base + 1])
			if hot:
				for i in 5:
					var cs := s - 3.2 + i * 1.6
					_item("coin", cs, path.lane_x(cs, free), 0.0)
			s = end + v * maxf(0.9, row_time(s))
			if rng.randf() < 0.55:
				free = base + (1 - (free - base))
		var mid := (from + to) * 0.5 + 4.0
		if hot:
			_item("orb", to, path.lane_x(to, _open_lane(to, free, base)), 0.0)
		else:
			_item(_bonus_kind(), to, path.lane_x(to, _open_lane(to, free, base)), 0.0)
			_item("orb", mid, path.lane_x(mid, _open_lane(mid, base + rng.randi_range(0, 1), base)), 0.0)
	_bonus_s = to + 90.0
	_row_end = to
	_alive = [0, 1, 2, 3]
	_coin_s = float(info["end"]) + 4.0
	return info


## Полоса рукава, где предмет не окажется внутри препятствия или над дырой.
func _open_lane(s: float, want: int, base: int) -> int:
	for lane: int in [want, base * 2 + 1 - want]:
		var ok := not (path.is_hole(s - 0.8, lane) or path.is_hole(s, lane) or path.is_hole(s + 0.8, lane))
		for o in obstacles:
			if absf(float(o["s"]) - s) < float(o.get("half", 0.0)) + 1.0 and absf(float(o["x"]) - path.lane_x(s, lane)) < float(o.get("w", 0.0)) + 0.5:
				ok = false
		if ok:
			return lane
	return want


## Развилка в конце мира: каждый рукав ведёт в свой мир.
func _world_fork(v: float) -> void:
	var options: Array[int] = []
	for w in WORLDS:
		if w != world and not w in _seen:
			options.append(w)
	if options.size() < 2:   # все миры пройдены — круг начинается заново
		_seen = [world]
		options.clear()
		for w in WORLDS:
			if w != world:
				options.append(w)
	var a: int = options.pop_at(rng.randi() % options.size())
	var b: int = options[rng.randi() % options.size()]
	# от съезда до конца развилки больше AHEAD: следующий сегмент строится уже после выбора
	_open_fork = _fork(v, AHEAD - 24.0, {"kind": "world", "worlds": [a, b]})


func _change_world(ball_s: float) -> void:
	var f := _open_fork
	_open_fork = {}
	var side := int(f["chosen"])
	if side < 0:
		side = 0
		f["late"] = ball_s > 0.0
	var to: int = f["worlds"][side]
	var sec := _add({"kind": "mix", "len": 54.0, "n": 3, "wa": world, "wb": to, "mix": true,
			"turn": rng.randf_range(0.0, 0.35) * _side(0.35)})
	mixes.append({"a": sec["s0"], "b": float(sec["s0"]) + float(sec["len"]), "wa": world, "wb": to})
	_arch(float(sec["s0"]) + 27.0, 0.0, RunPath.width_for(3), to, true)
	world = to
	_seen.append(to)
	_world_from = path.length()
	_world_len = rng.randf_range(WORLD_LEN.x, WORLD_LEN.y) + speed(path.length()) * 6.0
	_calm(sec)


# --- Ряды препятствий --------------------------------------------------------------------

## Число полос изменилось: где бы игрок ни был, считаем, что он может оказаться на любой.
func _set_lanes(n: int, s: float) -> void:
	if _alive.size() != n or path.lane_count(s) != n:
		_guide = clampi(roundi(float(_guide) * (n - 1) / 2.0) if _guide < 3 else n - 1, 0, n - 1)
	_guide = mini(_guide, n - 1)
	_alive.clear()
	for l in n:
		_alive.append(l)


func _mid() -> int:
	return clampi(_guide, 0, _alive.size() - 1)


func _fill(sec: Dictionary) -> void:
	var s0 := float(sec["s0"])
	var end := s0 + float(sec["len"])
	var n := int(sec["n"])
	var v := speed(s0) * _haste
	var had := path.lane_count(s0)
	var s := _row_end + v * row_time(s0)
	var since := _row_end
	if had != n or _alive.size() != n:
		_set_lanes(n, s0)
		var blend := float(sec["blend"])
		s = maxf(s, s0 + blend + v * 0.6)
		since = maxf(since, s0 + blend * 0.6)   # на новые полосы можно перейти, только когда они появились
	s = maxf(s, s0 + 1.0)
	while s < end - 2.0:
		var dt := (s - maxf(_row_end, since)) / v
		var row_end := s
		if s > 120.0 and s > _gate_s:
			row_end = _gate(s, n) if _gen < 2 else _pole_row(s, n, dt, end)
		else:
			row_end = _row(s, n, dt)
		_maybe_bonus(row_end + v * 0.35, end)
		var step := row_time(s) * rng.randf_range(0.95, 1.25)
		if stage(s) >= 2 and rng.randf() < 0.22:
			step = maxf(0.66, row_time(s) * 0.78)     # быстрая пара рядов
		s = row_end + speed(row_end) * _haste * step
	_coins_to(minf(end - 1.0, _row_end + v * 0.5), _guide)


func _row(s: float, n: int, dt: float) -> float:
	var k := stage(s)
	var moves := reach(dt)
	for attempt in 12:
		# сколько полос оставить свободными: в начале почти все, дальше чаще одну
		var most := maxi(1, n - 1)
		var free_n := most
		if k >= 1:
			free_n = 1 + int(floorf(pow(rng.randf(), 0.6 + 1.6 * heat(s)) * most))
			free_n = clampi(free_n, 1, most)
		if k >= 4 and rng.randf() < 0.5:
			free_n = 1
		var order := range(n)
		for i in range(n - 1, 0, -1):
			var j := rng.randi_range(0, i)
			var t: int = order[i]
			order[i] = order[j]
			order[j] = t
		var free: Array = order.slice(0, free_n)
		if attempt == 0 and k >= 1:
			free = _figure_free(n, k, free)
		free.sort()
		if not _fair(_alive, free, moves):
			continue
		var was := _alive.duplicate()
		var bad: Array[int] = []
		for l in n:
			if not l in free:
				bad.append(l)
		var row_end := _put_row(s, bad)
		_note(s, row_end, n, bad, dt, was)
		var guide := _near(free, _guide)
		_coins_to(s - 1.2, _guide, guide)
		_guide = guide
		_coins_to(row_end + 1.0, _guide)
		_alive.assign(free)
		_row_end = row_end
		_crates(row_end, n, free)
		return row_end
	_row_end = maxf(_row_end, s - speed(s) * 0.4)
	return s


## Рисунок на 3–5 рядов: слалом от края к краю, лесенка по одной полосе, коридор. Если очередной ряд
## рисунка не проходит правило честности, ряд ставится как обычно.
func _figure_free(n: int, k: int, free: Array) -> Array:
	if _figure_left <= 0:
		_figure = ""
		if rng.randf() > 0.24:
			return free
		_figure = ["slalom", "stairs", "corridor"][rng.randi() % 3]
		_figure_left = rng.randi_range(3, 5)
		_figure_dir = 1 if rng.randf() < 0.5 else -1
	_figure_left -= 1
	var g := clampi(_guide, 0, n - 1)
	match _figure:
		"slalom":
			_figure_dir = -_figure_dir
			g = 0 if _figure_dir < 0 else n - 1
		"stairs":
			if g + _figure_dir < 0 or g + _figure_dir >= n:
				_figure_dir = -_figure_dir
			g += _figure_dir if n > 1 else 0
	if k >= 2 or n < 3:
		return [g]
	return [g, g + 1 if g + 1 < n else g - 1]


## Хрупкие предметы: разбиваются о шар и ничем не грозят. Стоят только на свободных полосах.
func _crates(row_end: float, n: int, free: Array) -> void:
	var s := row_end + speed(row_end) * 0.3
	if s < _crate_s or s > path.length() - 2.0 or n < 2:
		return
	var party := _event == 2
	_crate_s = s + (0.0 if party else rng.randf_range(55.0, 120.0))
	for l: int in free:
		if party or l == _guide:
			_item("crate", s, path.lane_x(s, l), 0.0)


## Из каждой полосы, где можно было уцелеть, есть свободная не дальше moves перестроений.
static func _fair(alive: Array, free: Array, moves: int) -> bool:
	for a in alive:
		var ok := false
		for f in free:
			if absi(int(a) - int(f)) <= moves:
				ok = true
		if not ok:
			return false
	return true


static func _near(list: Array, to: int) -> int:
	var best: int = list[0]
	for l in list:
		if absi(int(l) - to) < absi(best - to):
			best = l
	return best


## Расставить препятствия по занятым полосам: соседние чаще закрывает одно парное.
func _put_row(s: float, bad: Array[int]) -> float:
	var end := s
	var i := 0
	if _event in [Ev.HIGHWAY, Ev.CONVEYOR]:
		for l in bad:
			end = maxf(end, _put_mover(s, l))
		return end
	if _event == Ev.STORM:     # молнии бьют только в отмеченные полосы
		for l in bad:
			_ob("bolt", s + SIZE["bolt"].y, l, path.lane_x(s, l))
		return s + SIZE["bolt"].y * 2.0
	while i < bad.size():
		var pair := i + 1 < bad.size() and bad[i + 1] == bad[i] + 1
		if pair and rng.randf() < (0.72 if _event != 4 else 0.12):
			end = maxf(end, _put_pair(s, bad[i]))
			i += 2
		else:
			end = maxf(end, _put_single(s, bad[i]))
			i += 1
	return end


func _put_single(s: float, lane: int, _arm: int = -1) -> float:
	var kind := _pick(SINGLES, stage(s))
	if _event == 4 and rng.randf() < 0.8:
		kind = "press"
	if kind == "hole":
		var ln := clampf(speed(s) * 0.22, 3.0, 6.5)
		path.cut(s, s + ln, 1 << lane)
		return s + ln
	_ob(kind, s, lane, path.lane_x(s, lane))
	return s + SIZE[kind].y


func _put_pair(s: float, lane: int) -> float:
	var kind := _pick(PAIRS, stage(s))
	var x := (path.lane_x(s, lane) + path.lane_x(s, lane + 1)) * 0.5
	if kind == "gap2" or kind == "ferry":
		var ln := clampf(speed(s) * 0.26, 4.0, 7.5)
		path.cut(s, s + ln, 3 << lane)
		if kind == "ferry":   # над двойным разрывом ходит платформа, на неё можно попасть
			var o := _ob(kind, s + ln * 0.5, lane, x)
			o["half"] = ln * 0.5
			for i in 3:
				_item("coin", s + ln * (0.25 + 0.25 * i), path.lane_x(s, lane), 0.0, o)
		return s + ln
	_ob(kind, s, lane, x)
	return s + SIZE[kind].y


func _ob(kind: String, s: float, lane: int, x: float) -> Dictionary:
	var o := {"kind": kind, "s": s, "x": x, "lane": lane, "world": _world_at(s), "var": rng.randi() % 3,
			"ph": rng.randf(), "half": SIZE[kind].y, "w": SIZE[kind].x}
	obstacles.append(o)
	return o


func _world_at(s: float) -> int:
	var w := path.world(s)
	return int(w[1]) if float(w[2]) > 0.5 else int(w[0])


## Ряд, где решает полюс: ворота, полярный заслон, магнитный мост или ящики N/S.
func _pole_row(s: float, n: int, dt: float, end: float) -> float:
	var kind := rng.randf()
	var v := speed(s)
	var room := end - 2.0 - s
	var out := -1.0
	if stage(s) >= 1 and _event < 0:
		if kind < 0.36 and n >= 2:
			if _shields(s, n, dt):
				out = s
		elif kind < 0.54 and room > plates_len(v, 1):
			out = _plates(s, n, 2 if room > plates_len(v, 2) and rng.randf() < 0.5 else 1)
		elif kind < 0.72 and room > v * 0.35 + CRATE_RUN:
			out = _pole_crates(s + v * 0.35 + CRATE_RUN, n)
	if out < 0.0:
		out = _gate(s, n)
	_gate_s = out + v * rng.randf_range(3.5, 7.0)
	return out


## Магнитные ворота: во всю ширину, проехать можно только со своим полюсом.
func _gate(s: float, n: int) -> float:
	_pole = 1 - _pole if rng.randf() < 0.75 else _pole
	var o := _ob("gate", s, 0, 0.0)
	o["pole"] = _pole
	o["w"] = RunPath.width_for(n)
	_gate_s = s + speed(s) * rng.randf_range(5.0, 11.0)
	var was := _alive.duplicate()
	_note(s, s, n, [], (s - _row_end) / speed(s), was)
	_coins_to(s + 3.0, _guide)
	_set_lanes(n, s)
	_row_end = s
	# за воротами иногда идёт магнитная полоса того же полюса: ехать по ней — собирать заряд
	if rng.randf() < 0.5:
		var ln := speed(s) * 0.5
		var r := _ob("rail", s + 3.0 + ln * 0.5, _guide, path.lane_x(s, _guide))
		r["pole"] = _pole
		r["half"] = ln * 0.5
	return s


func _note(s: float, end: float, n: int, bad: Array, dt: float, was: Array) -> void:
	if keep_log:
		log_rows.append({"s": s, "end": end, "n": n, "bad": bad.duplicate(), "dt": dt, "was": was.duplicate(), "v": speed(s)})


# --- Предметы ------------------------------------------------------------------------------

func _item(kind: String, s: float, x: float, z: float, on: Dictionary = {}) -> void:
	items.append({"kind": kind, "s": s, "x": x, "z": z, "on": on})


## Дорожка монет до пути to по полосе from; если полоса меняется — плавно переходит.
func _coins_to(to: float, from: int, next: int = -1) -> void:
	if next < 0:
		next = from
	var room := to - _coin_s
	if room < 3.0:
		return
	# не сплошной лентой: дорожка до 9 монет перед самым рядом
	var s := maxf(_coin_s, to - 9.0 * 1.7)
	if rng.randf() < 0.24 and next == from:
		_coin_s = to + 1.7
		return
	var first := s
	while s <= to:
		var u := smoothstep(0.15, 0.85, (s - first) / maxf(1.0, to - first))
		var a := path.lane_x(s, mini(from, path.lane_count(s) - 1))
		var b := path.lane_x(s, mini(next, path.lane_count(s) - 1))
		if not path.is_hole(s, path.nearest_lane(s, lerpf(a, b, u))):
			_item("coin", s, lerpf(a, b, u), 0.0)
		s += 1.7
	_coin_s = s


func _bonus_kind() -> String:
	var sum := 0.0
	for b in BONUSES:
		sum += float(b[1])
	var t := rng.randf() * sum
	for b in BONUSES:
		t -= float(b[1])
		if t <= 0.0:
			return b[0]
	return "shield"


func _maybe_bonus(s: float, limit: float = INF) -> void:
	if s >= minf(limit, path.length()) - 1.0:
		return
	if s > _bonus_s:
		_bonus_s = s + rng.randf_range(150.0, 230.0)
		_item(_bonus_kind(), s, path.lane_x(s, mini(_guide, path.lane_count(s) - 1)), 0.0)
	elif s > _orb_s:
		_orb_s = s + rng.randf_range(35.0, 65.0)
		_item("orb", s, path.lane_x(s, rng.randi() % path.lane_count(s)), 0.0)
