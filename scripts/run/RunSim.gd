class_name RunSim
extends RefCounted
## INFINITE RUN: правила забега без картинки. Знает, где шар, что он задел и что подобрал.
## Сцена (RunGame) только показывает это состояние, поэтому длинные тестовые забеги и автопилот
## гоняют ровно ту же игру, в которую играет человек.
##
## Шар живёт в координатах дороги: s — путь, lane — полоса, off — сколько ещё ехать до её
## середины, z — высота над полотном. Полоса едет вместе с дорогой, и шар всегда на ней.

signal event(kind: String, info: Dictionary)

const R := 0.46                 # радиус шара в метрах режима
const LANE_SPEED := RunPath.LANE / RunDirector.SHIFT
const GRACE := 0.14             # прощаем касание на волосок
const STUMBLE := 4.0            # сколько секунд второй боковой удар смертелен
const CHARGE_MAX := 8           # сфер до «перегрузки»
const DURATION := {"magnet": 10.0, "speed": 4.5, "phase": 6.0, "double": 10.0, "over": 5.0}
const SAFE_AFTER := 1.4         # неуязвимость после щита и после конца ускорения
const GIFT := 25
const START_TIME := 1.1
## Предметы дороги, о которые нельзя удариться.
const HARMLESS := ["pad", "ferry", "rail", "gate", "mplate", "belt", "mring"]
const START := 6.0              # место шара на трассе в начале забега, м

var path := RunPath.new()
var director: RunDirector
var seed_value := 0

var s := START
var x := 0.0
var z := 0.0
var off := 0.0
var lane := 1
var arm := -1                   # рукав развилки, 0 левый, 1 правый, −1 обычная дорога
var side_v := 0.0
var pole := 1
var alive := true
var time := 0.0
var speed := 0.0
var top_speed := 0.0
var stage := 0

var shield := false
var fx := {"magnet": 0.0, "speed": 0.0, "phase": 0.0, "double": 0.0, "over": 0.0}
var safe := 0.0
var stumble := 0.0
var charge := 0
var coins := 0
var score := 0.0
var gates := 0
var near := 0
var smashed := 0
var used := {}                  # какие бонусы подобраны: вид → сколько раз
var death := ""
## Для проверок: бонусы и щиты не действуют, забег надо пройти «голым» шаром.
var bare := false

var hop: Dictionary = {}        # прыжок, в котором сейчас шар
var _hop_i := 0
var _n := 3
var _bias := 0.0
var _last_shift := -9.0
var _boost := 0.0
var _pace := 1.0
var _hover := 0.0
var _flip_t := -9.0
var _pole_was := 1
var chain := 0                  # сколько препятствий снесено подряд («Комикс-разгром»)
var _chain_t := 0.0
var rings := 0                  # колец своего полюса подряд («Магнитный тоннель»)
var overtakes := 0              # близких обгонов подряд («Неоновое шоссе»)
var _overtake_t := 0.0
var movers := false            # впереди есть машины или груз


func _init(seed_v: int, world: int = 0, gen: int = RunDirector.GEN) -> void:
	seed_value = seed_v
	director = RunDirector.new(path, seed_v, world, gen)
	director.advance(0.0)
	_n = path.lane_count(s)


## Пройдено метров (с нуля, без разгонного места).
func distance() -> float:
	return maxf(0.0, s - START)


func invulnerable() -> bool:
	return safe > 0.0 or fx["speed"] > 0.0 or fx["phase"] > 0.0 or fx["over"] > 0.0


## Сносит препятствия, а не проходит сквозь них.
func smashing() -> bool:
	return fx["speed"] > 0.0 or fx["over"] > 0.0


## Идущее событие {kind, a, b} или пустой словарь.
func event_now() -> Dictionary:
	for e in director.events:
		if s >= float(e["a"]) and s < float(e["b"]):
			return e
	return {}


func multiplier() -> float:
	return (1.0 + 0.25 * stage) * (2.0 if fx["double"] > 0.0 else 1.0)


## «Ход часов» и «Сбой конвейера» меняют скорость шара: от 1 / HASTE до HASTE.
func pace() -> float:
	var ev := event_now()
	if ev.is_empty():
		return 1.0
	var top := RunDirector.HASTE - 1.0
	match int(ev["kind"]):
		RunDirector.Ev.CLOCK:      # секунду быстро, секунду медленно, по стуку
			return 1.0 + top * clampf(sin(PI * time) * 4.0, -1.0, 1.0)
		RunDirector.Ev.BELT:
			return 1.0 + top * RunDirector.belt_dir(lane, int(ev.get("belt", 0)))
	return 1.0


## Полюс подходит; только что сменённый тоже засчитывается: игрок нажал вовремя.
func _pole_ok(p: int, grace: float = 0.12) -> bool:
	return p == pole or (p == _pole_was and time - _flip_t < grace)


# --- Управление ------------------------------------------------------------------------

## Свайп: −1 влево, +1 вправо.
func swipe(dir: int) -> void:
	if not alive or time < 0.15:
		return
	var to := lane + dir
	_bias = float(dir)
	if to < 0 or to >= _n:
		event.emit("edge", {"dir": dir})
		return
	if path.gap_at(s) > 0.25 and (to < 2) != (lane < 2):   # рукава развилки разошлись
		event.emit("edge", {"dir": dir})
		return
	var was := path.lane_x(s, lane) + off
	lane = to
	off = was - path.lane_x(s, lane)
	_last_shift = time
	event.emit("lane", {"dir": dir})


## Касание: сменить полюс.
func flip() -> void:
	if not alive:
		return
	_pole_was = pole
	_flip_t = time
	pole = 1 - pole
	event.emit("flip", {"pole": pole})


# --- Шаг ---------------------------------------------------------------------------------

func step(delta: float) -> void:
	if not alive:
		return
	time += delta
	for k in fx:
		if fx[k] > 0.0:
			fx[k] = maxf(0.0, fx[k] - delta)
			if fx[k] == 0.0:
				if k in ["speed", "over", "phase"]:
					safe = maxf(safe, SAFE_AFTER)
				event.emit("fx_end", {"kind": k})
	safe = maxf(0.0, safe - delta)
	stumble = maxf(0.0, stumble - delta)
	_boost = move_toward(_boost, 1.0 if fx["speed"] > 0.0 else 0.0, delta * 2.2)
	speed = RunDirector.speed(distance()) * (1.0 + 0.32 * _boost) * ease(clampf(time / START_TIME, 0.0, 1.0), 0.6)
	_pace = move_toward(_pace, pace(), delta * 1.6)
	speed *= _pace
	top_speed = maxf(top_speed, speed)
	_smash_event(delta)
	var s0 := s
	s += speed * delta
	director.advance(s)
	_traffic(delta)
	var st := RunDirector.stage(distance())
	if st > stage:
		stage = st
		event.emit("stage", {"stage": st})
	score += (s - s0) * multiplier()

	_lanes()
	var x0 := x
	off = move_toward(off, 0.0, LANE_SPEED * delta)
	x = path.lane_x(s, lane) + off
	side_v = (x - x0) / maxf(delta, 0.0001)
	_forks()
	_flight(delta)
	_hit_test(x0)
	if alive:
		_holes()
	if alive:
		_pickups(delta)
	_prune()


## Комикс-разгром: пока идёт событие, шар сносит всё и неуязвим. Конец — как у обычной «перегрузки».
func _smash_event(delta: float) -> void:
	_chain_t -= delta
	if _chain_t <= 0.0:
		chain = 0
	var ev := event_now()
	if not ev.is_empty() and int(ev["kind"]) == RunDirector.Ev.SMASH and s < float(ev["b"]) - speed * 0.9:
		fx["over"] = maxf(fx["over"], 0.25)


## Машины и груз едут по своим полосам и встречают шар в точке base (RunDirector._put_mover).
func _traffic(delta: float) -> void:
	_overtake_t -= delta
	if _overtake_t <= 0.0:
		overtakes = 0
	movers = false
	var ev := event_now()
	for e in director.events:
		if int(e["kind"]) in [RunDirector.Ev.HIGHWAY, RunDirector.Ev.CONVEYOR]:
			ev = e
	if ev.is_empty() or not int(ev["kind"]) in [RunDirector.Ev.HIGHWAY, RunDirector.Ev.CONVEYOR]:
		return
	for o in director.obstacles:
		if o.has("flow"):
			o["s"] = float(o["base"]) - float(o["flow"]) * (float(o["base"]) - s)
			movers = true


## Ящик N/S едет навстречу; рядом с шаром своего полюса улетает с дороги.
func _pole_crate(o: Dictionary) -> bool:
	var base := float(o["base"])
	o["s"] = base - RunDirector.CRATE_RUN * smoothstep(0.0, 1.0, clampf((46.0 - (base - s)) / 34.0, 0.0, 1.0))
	var ds := float(o["s"]) - s
	if ds > 0.0 and ds < maxf(5.0, speed * 0.28) and int(o["pole"]) == pole and absf(x - float(o["x"])) < 1.0:
		o["dead"] = true
		score += 50.0 * multiplier()
		event.emit("push", {"o": o})
		return true
	return false


## Дорога стала шире или уже: остаёмся там, где были, и встаём на ближайшую полосу.
func _lanes() -> void:
	var n := path.lane_count(s)
	if n == _n:
		return
	_n = n
	var want := x if absf(off) < 0.05 else x - off
	lane = path.nearest_lane(s, want, _bias)
	off = x - path.lane_x(s, lane)


func _forks() -> void:
	arm = -1
	for f in director.forks:
		if s < float(f["split"]):
			break
		if s > float(f["end"]):
			continue
		if int(f["chosen"]) < 0:
			f["chosen"] = 0 if lane < 2 else 1
			event.emit("fork", {"side": f["chosen"], "fork": f})
		if path.gap_at(s) > 0.25:
			arm = int(f["chosen"])


func _flight(delta: float) -> void:
	if hop.is_empty():
		while _hop_i < director.jumps.size() and float(director.jumps[_hop_i]["b"]) < s:
			_hop_i += 1
		if _hop_i < director.jumps.size() and s >= float(director.jumps[_hop_i]["a"]):
			hop = director.jumps[_hop_i]
			event.emit("jump", hop)
	if not hop.is_empty():
		z = RunDirector.jump_height(hop, s)
		if s >= float(hop["b"]):
			hop = {}
			z = 0.0
			event.emit("land", {})
		return
	_hover = maxf(0.0, _hover - delta)
	z = move_toward(z, 0.9 if _hover > 0.0 else 0.0, delta * 6.0)


# --- Препятствия ---------------------------------------------------------------------------

## Где препятствие сейчас поперёк дороги (движущиеся ходят между двумя полосами).
func ob_x(o: Dictionary) -> float:
	match o["kind"]:
		"mover":
			return float(o["x"]) + sin(TAU * (float(o["ph"]) + time * 0.42)) * 0.98
		"ferry":
			return float(o["x"]) + sin(TAU * (float(o["ph"]) + time * 0.3)) * 0.95
	return float(o["x"])


## Насколько поднята плита пресса, 0..1.
func press_up(o: Dictionary) -> float:
	var u := fposmod(float(o["ph"]) + time * 0.55, 1.0)
	return smoothstep(0.0, 0.45, u) * (1.0 - smoothstep(0.82, 0.92, u))


## Препятствие, выезжающее из пола: готово за секунду с лишним до встречи.
func riser_up(o: Dictionary) -> float:
	var t := (float(o["s"]) - s) / maxf(speed, 8.0)
	return 1.0 - smoothstep(1.15, 1.75, t)


func _hit_test(x0: float) -> void:
	for o in director.obstacles:
		var ds := float(o["s"]) - s
		if ds - (float(o["half"]) if o["kind"] == "train" else 0.0) > 14.0 and o["kind"] != "pcrate":
			if movers:   # встречный груз может стоять в списке дальше
				continue
			break
		if o.has("dead"):
			continue
		var kind: String = o["kind"]
		var half := float(o.get("half", 0.0))
		match kind:
			"pad", "ferry", "mplate", "belt":
				continue
			"pcrate":
				if _pole_crate(o):
					continue
				ds = float(o["s"]) - s
			"shield":
				if ds <= 0.0:
					var on := absf(x - float(o["x"])) < float(o["w"])
					if not on or invulnerable() or _pole_ok(int(o["pole"])):
						o["dead"] = true
						if on and int(o["pole"]) >= 0:
							gates += 1
							score += 50.0 * multiplier()
							event.emit("gate", {"o": o})
					else:
						o["dead"] = true
						_hit(o, false)
						if not alive:
							return
				continue
			"rotor":      # колесо: пройти можно только через открытую полосу
				if ds <= 0.0:
					if absf(x - path.lane_x(s, int(o["free"]))) > RunPath.LANE * 0.5 + GRACE:
						_hit(o, false)
						if not alive:
							return
					elif not o.has("dead"):
						score += 50.0 * multiplier()
						event.emit("rotor", {"o": o})
					o["dead"] = true
				continue
			"mring":
				if ds <= 0.0:
					o["dead"] = true
					var own := _pole_ok(int(o["pole"]))
					rings = rings + 1 if own else 0
					if own:
						score += 25.0 * multiplier()
						_charge(1)
					event.emit("ring", {"o": o, "own": own, "n": rings})
				continue
			"rail":
				if absf(ds) < half and int(o["pole"]) == pole and z < 0.3 and absf(x - float(o["x"])) < 0.9:
					score += speed * 0.05 * multiplier()
					if not o.has("on"):
						o["on"] = true
						event.emit("rail", {"o": o})
						_charge(1)
				continue
			"gate":
				if ds <= 0.0:
					o["dead"] = true
					if _pole_ok(int(o["pole"]), 0.0) or invulnerable():
						gates += 1
						score += 50.0 * multiplier()
						event.emit("gate", {"o": o})
					else:
						_hit(o, false)
				continue
		var reach_s := half + R * 0.8
		if absf(ds) > reach_s:
			if ds < -reach_s and not o.has("passed"):
				o["passed"] = true
				if kind == "auto":
					_overtake(o)
				elif time - _last_shift < 0.42 and absf(x - ob_x(o)) < float(o["w"]) + R + 0.75 and z < 0.5:
					near += 1
					score += 20.0 * multiplier()
					event.emit("near", {"o": o})
			elif ds > 0.0:
				o["beside"] = absf(x - ob_x(o)) >= float(o["w"]) + R - GRACE
			continue
		if z > 1.7 or (kind == "press" and press_up(o) > 0.8):
			continue
		var gap := absf(x - ob_x(o)) - (float(o["w"]) + R - GRACE)
		if gap >= 0.0:
			o["beside"] = true
			continue
		# въехали сбоку, пока препятствие рядом, — это касание бортом, а не лобовой удар
		var side: bool = o.get("beside", false) and absf(ds) < reach_s - 0.1 and absf(x - x0) > 0.0001
		_hit(o, side)
		if not alive:
			return


## Близкий обгон: шар только что ушёл из полосы машины или едет вплотную к ней. Подряд — дороже.
func _overtake(o: Dictionary) -> void:
	if time - _last_shift > 0.8 or absf(x - float(o["x"])) > RunPath.LANE * 1.4 or smashing():
		return
	near += 1
	overtakes += 1
	_overtake_t = 3.5
	score += 20.0 * multiplier() * mini(overtakes, 5)
	event.emit("near", {"o": o, "n": overtakes})


func _hit(o: Dictionary, side: bool) -> void:
	if fx["phase"] > 0.0 and not smashing():
		return
	if invulnerable():
		if smashing() and o["kind"] != "gate":
			o["dead"] = true
			smashed += 1
			chain += 1
			_chain_t = 1.2
			score += 25.0 * multiplier() * (mini(chain, 10) if not event_now().is_empty() and int(event_now()["kind"]) == RunDirector.Ev.SMASH else 1)
			event.emit("smash", {"o": o, "chain": chain})
		return
	if shield:
		shield = false
		safe = SAFE_AFTER
		if o["kind"] != "gate":
			o["dead"] = true
		event.emit("shield_break", {"o": o})
		return
	if side and stumble <= 0.0:
		stumble = STUMBLE
		var dir := -1 if x < ob_x(o) else 1
		var back := clampi(path.nearest_lane(s, x + dir * RunPath.LANE * 0.6), 0, _n - 1)
		if path.gap_at(s) > 0.25:
			back = clampi(back, 0, 1) if arm == 0 else clampi(back, 2, 3)
		off = x - path.lane_x(s, back)
		lane = back
		safe = maxf(safe, 0.35)
		event.emit("stumble", {"o": o, "dir": dir})
		return
	_die("gate" if o["kind"] == "gate" or (o["kind"] == "shield" and int(o["pole"]) >= 0) else "crash", o)


func _holes() -> void:
	if not hop.is_empty() or z > 0.35:
		return
	var i := path.nearest_lane(s, x)
	if absf(x - path.lane_x(s, i)) > 0.68:
		return   # шар между полосами держится за край
	if not (path.is_hole(s - 0.45, i) and path.is_hole(s + 0.35, i)):
		return
	for o in director.obstacles:
		if float(o["s"]) - float(o.get("half", 0.0)) - s > 10.0:
			break
		if o["kind"] == "mplate" and absf(float(o["s"]) - s) < float(o["half"]) + 0.6 and _pole_ok(int(o["pole"])) \
				and (not o.has("own") or absf(x - float(o["x"])) < float(o["w"]) + 0.2):
			if not o.has("on"):
				o["on"] = true
				score += 40.0 * multiplier()
				event.emit("plate", {"o": o})
			return
		if o["kind"] == "ferry" and absf(float(o["s"]) - s) < float(o["half"]) + 0.4 and absf(x - ob_x(o)) < 0.95 + 0.35:
			if not o.has("on"):
				o["on"] = true
				score += 40.0 * multiplier()
				event.emit("ferry", {"o": o})
			return
	if invulnerable():
		_hover = 0.25
		return
	if shield:
		shield = false
		safe = SAFE_AFTER
		_hover = 0.9
		event.emit("shield_break", {"o": {}})
		return
	_die("fall", {})


func _die(why: String, o: Dictionary) -> void:
	alive = false
	death = why
	event.emit("death", {"why": why, "o": o})


## Продолжение после поражения (за рекламу): тот же забег, пара секунд неуязвимости.
func revive() -> void:
	if alive:
		return
	alive = true
	death = ""
	safe = 3.0
	stumble = 0.0
	event.emit("revive", {})


# --- Предметы ---------------------------------------------------------------------------------

## Место предмета: монеты на платформе едут вместе с ней.
func item_x(it: Dictionary) -> float:
	var on: Dictionary = it["on"]
	return ob_x(on) if not on.is_empty() else float(it["x"])


func _pickups(delta: float) -> void:
	var wide: float = 9.0 if fx["magnet"] > 0.0 else (5.0 if fx["over"] > 0.0 else 1.5)
	for it in director.items:
		var ds := float(it["s"]) - s
		if ds > 12.0:
			break
		if it.has("dead"):
			continue
		var kind: String = it["kind"]
		var ix := item_x(it)
		if it.has("pull"):   # магнит уже тянет предмет к шару
			it["pull"] = float(it["pull"]) + delta * 4.5
			if float(it["pull"]) >= 1.0:
				_take(it)
			continue
		if ds < -1.2:
			continue
		var dz := absf(float(it["z"]) - z)
		if absf(ds) < 0.95 and absf(ix - x) < 0.85 and dz < 1.15:
			_take(it)
		elif kind == "coin" and ds < wide and absf(ix - x) < maxf(1.25, wide) and ds > -0.8 and dz < 4.0:
			if wide > 2.0 or absf(ds) < 1.3:
				it["pull"] = 0.0


func _take(it: Dictionary) -> void:
	it["dead"] = true
	var kind: String = it["kind"]
	if bare and not kind in ["coin", "crate"]:
		return
	match kind:
		"coin":
			var n := 2 if fx["double"] > 0.0 else 1
			coins += n
			score += 5.0 * multiplier()
			event.emit("coin", {"it": it, "n": n})
			return
		"crate":
			score += 5.0 * multiplier()
			event.emit("crate", {"it": it})
			return
		"orb":
			score += 15.0 * multiplier()
			event.emit("orb", {"it": it})
			_charge(1)
			return
		"gift":
			coins += GIFT
			score += 100.0 * multiplier()
		"shield":
			shield = true
		_:
			fx[kind] = DURATION[kind]
	used[kind] = int(used.get(kind, 0)) + 1
	event.emit("bonus", {"it": it, "kind": kind})


## Заряд от сфер и магнитных полос; полный заряд включает «перегрузку».
func _charge(n: int) -> void:
	if fx["over"] > 0.0 or bare:
		return
	charge += n
	if charge >= CHARGE_MAX:
		charge = 0
		fx["over"] = DURATION["over"]
		used["over"] = int(used.get("over", 0)) + 1
		event.emit("over", {})


## Забыть всё, что осталось позади: память не растёт, сколько бы ни длился забег.
func _prune() -> void:
	var back := s - 22.0
	while not director.obstacles.is_empty() and float(director.obstacles[0]["s"]) + float(director.obstacles[0].get("half", 0.0)) < back:
		var o: Dictionary = director.obstacles.pop_front()
		o["gone"] = true
	while not director.items.is_empty() and float(director.items[0]["s"]) < back:
		director.items.pop_front()["gone"] = true
	while not director.jumps.is_empty() and float(director.jumps[0]["b"]) < back:
		director.jumps.pop_front()
		_hop_i = maxi(0, _hop_i - 1)
	while not director.forks.is_empty() and float(director.forks[0]["end"]) < back:
		director.forks.pop_front()
	while not director.mixes.is_empty() and float(director.mixes[0]["b"]) < back:
		director.mixes.pop_front()
	while not director.events.is_empty() and float(director.events[0]["b"]) < back:
		director.events.pop_front()
	while not director.bare_sides.is_empty() and float(director.bare_sides[0]["b"]) < back:
		director.bare_sides.pop_front()
	while not director.arches.is_empty() and float(director.arches[0]["s"]) < back:
		director.arches.pop_front()["gone"] = true
