class_name RunTests
extends RefCounted
## Проверки INFINITE RUN: трасса, честность препятствий, правила, сохранения, сцена.
## Отдельно от остальных: `-- --test --only=infinite`.
## Длинные забеги (десятки километров): `-- --infinite-soak=метры [--seed=N] [--bare]`.

var host: Node


func _init(h: Node) -> void:
	host = h


func all() -> void:
	await host._run("INFINITE RUN: трасса без разрывов и резких скачков", _track)
	await host._run("INFINITE RUN: одно зерно — одна и та же трасса", _same_seed)
	await host._run("INFINITE RUN: каждый ряд препятствий можно пройти", _rows)
	await host._run("INFINITE RUN: автопилот проходит трассу без бонусов", _bot)
	await host._run("INFINITE RUN: удары, щит, ворота, дыры, развилка", _rules)
	await host._run("INFINITE RUN: щиты, мост, ящики и события версии 2", _polar)
	await host._run("INFINITE RUN: особые участки и события версии 3", _sections)
	await host._run("INFINITE RUN: у портала между мирами нет опасностей", _doors)
	await host._run("INFINITE RUN: бонусы и монеты", _bonuses)
	await host._run("INFINITE RUN: редкие события, спираль и хрупкие предметы", _events)
	await host._run("INFINITE RUN: рекорды отдельно от остальных режимов", _save)
	await host._run("INFINITE RUN: сцена, рестарт, узлы переиспользуются", _scene)


func _ok(e: Array[String], ok: bool, what: String) -> void:
	host._check(e, ok, what)


## Прогнать директора вперёд без шара.
static func build(seed_v: int, to: float, world: int = 0) -> RunDirector:
	var d := RunDirector.new(RunPath.new(), seed_v, world)
	d.keep_log = true
	var s := 0.0
	while s < to:
		d.advance(s)
		for f in d.forks:
			if int(f["chosen"]) < 0 and s > float(f["split"]):
				f["chosen"] = seed_v % 2
		s += 4.0
	return d


## Все пары миров: на участке перехода (по 27 м до и после портала) нет ни одного ряда препятствий.
func _doors(e: Array[String]) -> void:
	var pairs := {}
	for sd in 40:
		var d := build(sd, 6000.0, sd % 5)
		for m in d.mixes:
			pairs[Vector2i(m["wa"], m["wb"])] = true
			for r in d.log_rows:
				var s := float(r["s"])
				_ok(e, float(r["end"]) <= float(m["a"]) or s >= float(m["b"]), "зерно %d: препятствие на переходе, %.0f м" % [sd, s])
	_ok(e, pairs.size() == 20, "встретились не все пары миров: %d из 20" % pairs.size())


func _track(e: Array[String]) -> void:
	var kinds := {}
	var worlds := {}
	for sd in 6:
		var p := RunPath.new()
		var d := RunDirector.new(p, sd, sd % 5)
		d.keep_log = true
		var s := 0.0
		var was := p.frame(0.0)
		var hw := p.half_width(0.0)
		var worst := Vector3.ZERO
		while s < 5000.0:
			s += RunPath.STEP
			d.advance(s)
			for f in d.forks:
				if int(f["chosen"]) < 0 and s > float(f["split"]):
					f["chosen"] = sd % 2
			var f2 := p.frame(s)
			worst.x = maxf(worst.x, f2.origin.distance_to(was.origin))
			worst.y = maxf(worst.y, was.basis.y.angle_to(f2.basis.y))
			worst.z = maxf(worst.z, absf(p.half_width(s) - hw))
			_ok(e, p.lane_count(s) >= 1 and is_finite(f2.origin.x), "полотно пропало на %d м" % int(s)) if p.lane_count(s) < 1 else null
			was = f2
			hw = p.half_width(s)
		_ok(e, worst.x < RunPath.STEP * 1.02, "разрыв трассы %.3f м (зерно %d)" % [worst.x, sd])
		_ok(e, worst.y < 0.05, "излом %.3f рад на полметра (зерно %d)" % [worst.y, sd])
		_ok(e, worst.z < 0.1, "ширина прыгает на %.2f м (зерно %d)" % [worst.z, sd])
		for q in d.log_sections:
			kinds[q["kind"]] = true
			worlds[q["wa"]] = true
	for k in RunDirector.SECTIONS:
		_ok(e, kinds.has(k[0]), "сегмент %s ни разу не появился" % k[0])
	_ok(e, worlds.size() == 5, "встретились не все миры: %s" % [worlds.keys()])


func _same_seed(e: Array[String]) -> void:
	var a := build(77, 1500.0)
	var b := build(77, 1500.0)
	var c := build(78, 1500.0)
	var sig := func(d: RunDirector) -> String:
		var out := ""
		for q in d.log_sections:
			out += "%s%.2f " % [q["kind"], q["len"]]
		for o in d.obstacles:
			out += "%s%.2f%.2f " % [o["kind"], o["s"], o["x"]]
		return out
	_ok(e, sig.call(a) == sig.call(b), "одно зерно дало разные трассы")
	_ok(e, sig.call(a) != sig.call(c), "разные зёрна дали одну трассу")


## Независимо от генератора: из любой полосы, где можно было уцелеть, успеть в свободную.
func _rows(e: Array[String]) -> void:
	var rows := 0
	var stages := {}
	for sd in 10:
		var d := build(100 + sd, 6000.0, sd % 5)
		for r in d.log_rows:
			rows += 1
			stages[RunDirector.stage(float(r["s"]))] = true
			var free := []
			for l in int(r["n"]):
				if not l in r["bad"]:
					free.append(l)
			var moves := mini(2, int(floorf((float(r["dt"]) - RunDirector.REACT) / RunDirector.SHIFT + 0.001)))
			for from in r["was"]:
				var near := 99
				for f in free:
					near = mini(near, absi(int(f) - int(from)))
				if near > maxi(0, moves):
					_ok(e, false, "ряд на %d м не пройти с полосы %d: %s" % [int(r["s"]), from, r])
					return
	# монеты и бонусы не прячутся внутри препятствий и над дырами
	var hidden := {}
	for sd in 20:
		var d := build(sd, 900.0 + 240.0 * sd, sd % 5)
		for it in d.items:
			if float(it["s"]) < d.path.tail() + 4.0:   # начало дороги уже забыто: дыр там не узнать
				continue
			if not (it["on"] as Dictionary).is_empty():
				continue
			if d.path.is_hole(float(it["s"]), d.path.nearest_lane(float(it["s"]), float(it["x"]))) and not _in_jump(d, float(it["s"])) and not _on_plate(d, it):
				hidden["hole"] = int(hidden.get("hole", 0)) + 1
			for o in d.obstacles:
				# сквозь щит и ящик своего полюса проходят, в «Комикс-разгроме» всё ломается
				if (o["kind"] == "shield" and int(o["pole"]) >= 0) or o["kind"] == "pcrate" or _in_smash(d, float(o["s"])):
					continue
				if o.has("free") and d.path.nearest_lane(float(o["s"]), float(it["x"])) == int(o["free"]):
					continue
				if not o["kind"] in RunSim.HARMLESS and absf(float(o["s"]) - float(it["s"])) < float(o["half"]) + 0.7 \
						and absf(float(o["x"]) - float(it["x"])) < float(o["w"]) + 0.3:
					hidden[o["kind"]] = int(hidden.get(o["kind"], 0)) + 1
	_ok(e, hidden.is_empty(), "предметы внутри препятствий: %s" % hidden)
	_ok(e, rows > 1500, "мало рядов: %d" % rows)
	_ok(e, stages.size() == 5, "этапы: %s" % [stages.keys()])


func _in_jump(d: RunDirector, s: float) -> bool:
	for h in d.jumps:
		if s > float(h["a"]) - 0.5 and s < float(h["b"]) + 0.5:
			return true
	return false


func _on_plate(d: RunDirector, it: Dictionary) -> bool:
	for o in d.obstacles:
		if o["kind"] == "mplate" and absf(float(o["s"]) - float(it["s"])) < float(o["half"]) + 0.6:
			return true
	return false


func _in_smash(d: RunDirector, s: float) -> bool:
	for ev in d.events:
		if int(ev["kind"]) == RunDirector.Ev.SMASH and s >= float(ev["a"]) and s <= float(ev["b"]) + 1.0:
			return true
	return false


func _bot(e: Array[String]) -> void:
	for sd in 3:
		var sim := RunSim.new(500 + sd, sd)
		sim.bare = true
		var bot := RunBot.new(sim)
		while sim.alive and sim.distance() < 2500.0:
			bot.think()
			sim.step(1.0 / 60.0)
		_ok(e, sim.alive, "зерно %d: гибель (%s) на %d м, %s" % [500 + sd, sim.death, int(sim.distance()), bot.why])
		_ok(e, sim.director.obstacles.size() + sim.director.items.size() < 260, "позади копятся предметы")


## Пустая прямая, на которую тест сам ставит препятствие в at метрах впереди.
func _field(o: Dictionary = {}, at: float = 20.0) -> RunSim:
	var sim := RunSim.new(1, 0)
	sim.time = 2.0
	sim.director.obstacles.clear()
	sim.director.items.clear()
	if not o.is_empty():
		o["s"] = sim.s + at
		o["world"] = 0
		if not o.has("x"):
			o["x"] = sim.path.lane_x(float(o["s"]), int(o.get("lane", 1)))
		sim.director.obstacles.append(o)
	return sim


func _go(sim: RunSim, secs: float) -> void:
	var t := 0.0
	while t < secs and sim.alive:
		sim.step(1.0 / 60.0)
		t += 1.0 / 60.0


func _rules(e: Array[String]) -> void:
	var block := {"kind": "block", "lane": 1, "w": 0.75, "half": 0.6, "var": 0, "ph": 0.0}
	var sim := _field(block.duplicate())
	_go(sim, 2.0)
	_ok(e, not sim.alive and sim.death == "crash", "лобовой удар не закончил забег")
	sim = _field(block.duplicate())
	sim.swipe(1)
	_go(sim, 1.8)
	_ok(e, sim.alive and sim.lane == 2, "соседняя полоса должна быть безопасной")
	sim = _field(block.duplicate())
	sim.shield = true
	_go(sim, 1.8)
	_ok(e, sim.alive and not sim.shield, "щит должен спасти один раз")
	# сбоку: первый раз отбрасывает, второй — конец
	sim = _field(block.duplicate(), 6.0)
	sim.swipe(1)
	_go(sim, 0.32)
	sim.off = 0.0
	sim.x = sim.path.lane_x(sim.s, 2)
	while float(sim.director.obstacles[0]["s"]) - sim.s > 1.2:
		sim.step(1.0 / 60.0)
	sim.swipe(-1)
	_go(sim, 0.2)
	_ok(e, sim.alive and sim.stumble > 0.0 and sim.lane == 2, "касание бортом: жив=%s, предупреждение=%.1f, полоса=%d" % [sim.alive, sim.stumble, sim.lane])
	# ворота
	for pole in 2:
		sim = _field({"kind": "gate", "pole": pole, "x": 0.0, "w": 3.1, "half": 0.1})
		sim.pole = 0
		_go(sim, 1.8)
		_ok(e, sim.alive == (pole == 0), "ворота %d с полюсом 0: жив=%s" % [pole, sim.alive])
	# дыра
	sim = _field()
	sim.path.cut(sim.s + 15.0, sim.s + 20.0, 1 << 1)
	_go(sim, 2.0)
	_ok(e, not sim.alive and sim.death == "fall", "над дырой шар должен упасть")
	sim = _field()
	sim.path.cut(sim.s + 15.0, sim.s + 20.0, 1 << 1)
	sim.swipe(-1)
	_go(sim, 1.6)
	_ok(e, sim.alive, "рядом с дырой ехать можно")
	# край дороги
	sim = _field()
	for i in 5:
		sim.swipe(-1)
		_go(sim, 0.25)
	_ok(e, sim.alive and sim.lane == 0 and absf(sim.x - sim.path.lane_x(sim.s, 0)) < 0.01, "с края дороги съехать нельзя")
	# шар всегда на полосе, что бы ни делала дорога
	sim = RunSim.new(9, 0)
	sim.bare = true
	var bot := RunBot.new(sim)
	var off_road := -9.0
	while sim.alive and sim.distance() < 1500.0:
		bot.think()
		sim.step(1.0 / 60.0)
		off_road = maxf(off_road, absf(sim.x) - sim.path.half_width(sim.s) - sim.path.gap_at(sim.s))
	_ok(e, off_road < -0.3, "шар вышел за край дороги на %.2f" % off_road)


## События идут 10–20 секунд и не чаще раза в минуту; виток спирали не задевает сам себя;
## хрупкий предмет не ранит и не мешает ехать дальше.
## Полярные щиты, магнитный мост, ящики N/S, поезд, сокровищница и старая трасса недельного забега.
func _polar(e: Array[String]) -> void:
	for own in [true, false]:
		var a := _field({"kind": "shield", "half": 0.2, "w": 0.95, "lane": 1})
		a.director.obstacles[0]["pole"] = a.pole if own else 1 - a.pole
		_go(a, 2.0)
		_ok(e, a.alive == own, "щит %s полюса: жив %s" % ["своего" if own else "чужого", a.alive])
		var b := _field({"kind": "pcrate", "half": 0.6, "w": 0.75, "lane": 1})
		b.director.obstacles[0]["pole"] = b.pole if own else 1 - b.pole
		b.director.obstacles[0]["base"] = b.director.obstacles[0]["s"]
		_go(b, 2.0)
		_ok(e, b.alive == own, "ящик %s полюса: жив %s" % ["своего" if own else "чужого", b.alive])
		var c := _field({"kind": "mplate", "half": 6.0, "w": 3.0, "lane": 1})
		c.director.obstacles[0]["pole"] = c.pole if own else 1 - c.pole
		c.path.cut(c.s + 14.0, c.s + 26.0, 255)
		_go(c, 2.2)
		_ok(e, c.alive == own, "мост %s полюса: жив %s" % ["своего" if own else "чужого", c.alive])
	var x := _field({"kind": "shield", "half": 0.2, "w": 0.95, "lane": 1, "pole": -1})
	_go(x, 2.0)
	_ok(e, not x.alive, "глухой щит пропустил шар")
	# у события всегда есть ширина на манёвр, золота в «Сокровищнице» не больше 60
	for q in [[RunDirector.Ev.TREASURE, 3], [RunDirector.Ev.TRAIN, 0]]:
		RunDirector.event_only = q[0]
		for sd in 3:
			var d := build(40 + sd, 1500.0, q[1])
			for ev in d.events:
				if not is_finite(float(ev["b"])) or float(ev["a"]) < d.path.tail() + 5.0 or float(ev["b"]) > 1500.0:
					continue
				var gold := 0
				for it in d.items:
					gold += int(it["kind"] == "coin" and float(it["s"]) >= float(ev["a"]) and float(it["s"]) <= float(ev["b"]))
				_ok(e, int(ev["kind"]) != RunDirector.Ev.TREASURE or (gold >= 25 and gold <= 60), "золота в сокровищнице: %d" % gold)
				if ev.has("train"):
					_ok(e, int(ev["train"]) in [0, d.path.lane_count(float(ev["train_a"]) + 1.0) - 1], "поезд не с краю: %s" % ev)
	RunDirector.event_only = -1
	# разгром: препятствие ломается, забег продолжается
	var s := _field({"kind": "block", "half": 0.6, "w": 0.75, "lane": 1})
	s.director.events.append({"kind": RunDirector.Ev.SMASH, "world": 2, "a": s.s - 1.0, "b": s.s + 200.0})
	_go(s, 1.6)
	_ok(e, s.alive and s.stumble == 0.0, "в «Комикс-разгроме» препятствие остановило шар")
	# недели, начатые до обновления, играют на прежней трассе
	_ok(e, WeeklyRun.rules(WeeklyRun.GEN2_WEEK - 1)["gen"] == 1 and WeeklyRun.rules(WeeklyRun.GEN2_WEEK)["gen"] == 2 \
			and WeeklyRun.rules(WeeklyRun.GEN3_WEEK - 1)["gen"] == 2 and WeeklyRun.rules(WeeklyRun.GEN3_WEEK)["gen"] == 3, "трасса недели сменилась не с новой недели")
	_ok(e, _print(7919, 1, 1, 4000.0) == "af170e28ec026722eafae13e752e9b9f", "трасса версии 1 изменилась")
	_ok(e, _print(7919, 4, 2, 9000.0) == "20bd79445a1726113f8262d598c77c4e", "трасса версии 2 изменилась")


## Отпечаток трассы: препятствия и предметы до точки to.
func _print(seed_v: int, world: int, gen: int, to: float) -> String:
	var h := ""
	var old := RunDirector.new(RunPath.new(), seed_v, world, gen)
	var at := 0.0
	while at < to:
		old.advance(at)
		for f in old.forks:
			if int(f["chosen"]) < 0 and at > float(f["split"]):
				f["chosen"] = 1
		at += 40.0
	for o in old.obstacles:
		h += "%s%.3f%.3f%d" % [o["kind"], o["s"], o["x"], o.get("pole", 9)]
	for i in old.items:
		h += "%s%.3f%.3f" % [i["kind"], i["s"], i["x"]]
	return h.md5_text()


## Версия 3: кольца не наказывают, колесо пускает только по отмеченной полосе, у каждой полосы моста
## свой полюс, машины встречают шар в точке base, участок не совпадает с прыжками, развилками и порталом.
func _sections(e: Array[String]) -> void:
	for own in [true, false]:
		var a := _field({"kind": "mring", "half": 0.0, "w": 3.0, "x": 0.0})
		a.director.obstacles[0]["pole"] = a.pole if own else 1 - a.pole
		_go(a, 1.8)
		_ok(e, a.alive and a.charge == (1 if own else 0), "кольцо %s полюса: жив %s, заряд %d" % ["своего" if own else "чужого", a.alive, a.charge])
		var b := _field({"kind": "rotor", "half": 0.25, "w": 3.0, "x": 0.0, "free": 1 if own else 2, "dir": 1.0, "v": 15.0})
		_go(b, 1.8)
		_ok(e, b.alive == own, "колесо, проход %s: жив %s" % ["на полосе шара" if own else "рядом", b.alive])
		var c := _field()
		for l in 3:
			c.director.obstacles.append({"kind": "mplate", "s": c.s + 20.0, "x": c.path.lane_x(c.s + 20.0, l), "lane": l, "half": 6.0,
					"w": RunPath.LANE * 0.5, "own": true, "world": 0, "pole": c.pole if (l == 1) == own else 1 - c.pole})
		c.path.cut(c.s + 14.0, c.s + 26.0, 255)
		_go(c, 2.2)
		_ok(e, c.alive == own, "плита полосы %s полюса: жив %s" % ["своего" if own else "чужого", c.alive])
	for flow: float in [RunDirector.FLOW, 0.0, -RunDirector.FLOW]:
		for lane in [1, 2]:
			var m := _field({"kind": "auto", "half": 1.25, "w": 0.75, "lane": lane, "flow": flow}, 40.0)
			var car: Dictionary = m.director.obstacles[0]
			car["base"] = car["s"]
			m.director.events.append({"kind": RunDirector.Ev.HIGHWAY, "world": 0, "a": 0.0, "b": 500.0})
			_go(m, 3.6)
			_ok(e, m.alive == (lane == 2), "машина (%.2f) на полосе %d: жив %s" % [flow, lane, m.alive])
			_ok(e, m.alive or absf(m.s - float(car["base"])) < 1.7 / (1.0 - flow) + 0.6, "машина встретила шар не там: %.1f м от точки" % (m.s - float(car["base"])))
	# «Меньше движения»: дорога не переворачивается, а препятствия те же
	var rolls := []
	for flat in [false, true]:
		RunPath.flat = flat
		RunDirector.event_only = RunDirector.Ev.GRAVITY
		var d := build(11, 700.0)
		var top := 0.0
		for i in RunPath.N:
			top = maxf(top, absf(d.path.twist[i]))
		rolls.append(top)
		rolls.append(d.obstacles.size() + d.items.size())
	RunPath.flat = false
	RunDirector.event_only = -1
	_ok(e, rolls[0] > PI and rolls[2] == 0.0 and rolls[1] == rolls[3], "переворот дороги: %s" % [rolls])
	var kinds := {}
	for sd in 10:
		var d := build(700 + sd, 9000.0, sd % 5)
		var from := -1.0
		for q in d.log_sections:
			if q.has("ev") and RunDirector.is_sect(int(q["ev"])):
				kinds[q["ev"]] = true
				from = float(q["s0"])
				_ok(e, from >= RunDirector.SECT_FIRST.x and q["kind"] in ["ev", "ev_bend", "roll", "over"], "участок: %s" % q)
			elif from >= 0.0 and q["kind"] in RunDirector.LOUD:
				_ok(e, float(q["s0"]) - from > 60.0, "сразу после участка идёт %s, %.0f м" % [q["kind"], q["s0"]])
				from = -1.0
		# после смены числа полос первый ряд ждёт, пока новые полосы появятся
		for i in range(1, d.log_sections.size()):
			var q: Dictionary = d.log_sections[i]
			if int(q["ev"]) < RunDirector.Ev.RINGS or int(q["n"]) == int(d.log_sections[i - 1]["n"]):
				continue
			for r in d.log_rows:
				if float(r["s"]) >= float(q["s0"]) and not (r["bad"] as Array).is_empty():
					_ok(e, float(r["s"]) > float(q["s0"]) + float(q["blend"]), "ряд на %.0f м раньше, чем появились полосы" % r["s"])
					break
	_ok(e, kinds.size() == 4, "встретились не все участки: %s" % [kinds.keys()])


func _events(e: Array[String]) -> void:
	var kinds := {}
	var spirals := 0
	for sd in 15:
		var p := RunPath.new()
		var d := RunDirector.new(p, 300 + sd, sd % 5)
		d.keep_log = true
		var s := 0.0
		var last_b := 0.0
		var sect_b := 0.0
		var seen := {}
		var loops := {}
		while s < 9000.0:
			s += 6.0
			d.advance(s)
			for f in d.forks:
				if int(f["chosen"]) < 0 and s > float(f["split"]):
					f["chosen"] = sd % 2
			for ev in d.events:
				var a: float = ev["a"]
				if not is_finite(float(ev["b"])) or seen.has(a):
					continue
				seen[a] = true
				kinds[ev["kind"]] = true
				var secs := (float(ev["b"]) - a) / RunDirector.speed(a)
				_ok(e, secs > 9.0 and secs < 20.5, "событие %d длится %.1f с" % [ev["kind"], secs])
				if RunDirector.is_sect(int(ev["kind"])):
					_ok(e, last_b == 0.0 or (a - last_b) / RunDirector.speed(a) > 12.0, "участок вплотную к событию: %d и %d м" % [last_b, a])
					sect_b = ev["b"]
					continue
				_ok(e, sect_b == 0.0 or (a - sect_b) / RunDirector.speed(a) > 12.0, "событие вплотную к участку: %d и %d м" % [sect_b, a])
				_ok(e, last_b == 0.0 or (a - last_b) / RunDirector.speed((a + last_b) * 0.5) > 45.0, "события слишком часто: %d и %d м" % [last_b, a])
				last_b = ev["b"]
			for b in d.bare_sides:
				if loops.has(b["a"]) or p.length() < float(b["b"]) + 60.0 or p.tail() > float(b["a"]) - 40.0:
					continue
				loops[b["a"]] = true
				spirals += 1
				var gap := _clearance(p, float(b["a"]) - 40.0, float(b["b"]) + 40.0)
				_ok(e, gap > 6.0, "виток спирали на %d м проходит в %.1f м от самого себя" % [b["a"], gap])
		while not d.events.is_empty() and float(d.events[0]["b"]) < s:
			d.events.pop_front()
	_ok(e, kinds.size() == 19, "встретились не все события: %s" % [kinds.keys()])
	_ok(e, spirals > 2, "спиралей мало: %d" % spirals)
	var sim := _field()
	var got := []
	sim.event.connect(func(kind: String, _i: Dictionary) -> void: got.append(kind))
	sim.director.items.append({"kind": "crate", "s": sim.s + 12.0, "x": sim.x, "z": 0.0, "on": {}})
	var was := sim.score
	var v := sim.speed
	_go(sim, 1.5)
	_ok(e, sim.alive and "crate" in got and sim.score > was and sim.speed >= v and sim.stumble == 0.0, "хрупкий предмет помешал забегу: %s" % [got])


## Наименьший просвет по высоте между витками: точки рядом в плане, но далеко по пути.
func _clearance(p: RunPath, a: float, b: float) -> float:
	var out := INF
	var at := PackedVector3Array()
	var s := a
	while s < b:
		at.append(p.frame(s).origin)
		s += 2.0
	for i in at.size():
		for j in range(i + 15, at.size()):
			if Vector2(at[i].x - at[j].x, at[i].y - at[j].y).length() < 7.5:
				out = minf(out, absf(at[i].z - at[j].z))
	return out


func _bonuses(e: Array[String]) -> void:
	var sim := _field()
	for i in 3:
		sim.director.items.append({"kind": "coin", "s": sim.s + 8.0 + i * 2.0, "x": 0.0, "z": 0.0, "on": {}})
	_go(sim, 1.5)
	_ok(e, sim.coins == 3, "монет собрано %d из 3" % sim.coins)
	sim = _field()
	sim.fx["magnet"] = 5.0
	sim.director.items.append({"kind": "coin", "s": sim.s + 12.0, "x": sim.path.lane_x(sim.s, 2), "z": 0.0, "on": {}})
	_go(sim, 1.5)
	_ok(e, sim.coins == 1, "магнит не притянул монету с соседней полосы")
	for kind in ["shield", "magnet", "speed", "phase", "double", "gift"]:
		sim = _field()
		sim.director.items.append({"kind": kind, "s": sim.s + 8.0, "x": 0.0, "z": 0.0, "on": {}})
		_go(sim, 0.9)
		var on: bool = sim.shield if kind == "shield" else (sim.coins == RunSim.GIFT if kind == "gift" else sim.fx[kind] > 0.0)
		_ok(e, on and sim.used.get(kind, 0) == 1, "бонус %s не сработал" % kind)
	sim = _field()
	sim._charge(RunSim.CHARGE_MAX)
	_ok(e, sim.fx["over"] > 0.0 and sim.charge == 0, "полный заряд не включил перегрузку")
	sim = _field({"kind": "block", "lane": 1, "w": 0.75, "half": 0.6, "var": 0, "ph": 0.0})
	sim.fx["speed"] = 5.0
	_go(sim, 1.8)
	_ok(e, sim.alive and sim.smashed == 1, "ускорение должно сносить препятствия")


func _save(e: Array[String]) -> void:
	host._fresh_save()
	var before := JSON.stringify([SaveManager.data["levels"], SaveManager.data["endless"], SaveManager.data["daily"]])
	var res := {"meters": 700, "score": 1500, "coins": 40, "max_speed": 20.0}
	_ok(e, SaveManager.commit_infinite("run-inf-1", res) and res["record"], "первый забег не засчитан")
	_ok(e, not SaveManager.commit_infinite("run-inf-1", res), "забег засчитан дважды")
	SaveManager.commit_infinite("run-inf-2", {"meters": 300, "score": 2500, "coins": 10, "max_speed": 25.0})
	var r := SaveManager.infinite()
	_ok(e, int(r["best_m"]) == 700 and int(r["best_score"]) == 2500 and int(r["runs"]) == 2 and int(r["coins"]) == 50 and float(r["max_speed"]) == 25.0, "статистика: %s" % r)
	_ok(e, SaveManager.coins() >= 50, "монеты не попали в кошелёк")
	_ok(e, before == JSON.stringify([SaveManager.data["levels"], SaveManager.data["endless"], SaveManager.data["daily"]]), "изменились чужие рекорды")
	for i in 12:
		SaveManager.commit_infinite("run-inf-x%d" % i, {"meters": i, "coins": 0})
	_ok(e, (SaveManager.infinite()["last"] as Array).size() == SaveManager.INFINITE_LAST, "список забегов не ограничен")
	SaveManager.load_game()
	_ok(e, int(SaveManager.infinite()["best_m"]) == 700, "рекорд не пережил перезапуск")
	# сохранение прошлой версии: ключа ещё нет
	var old := SaveManager.data.duplicate(true)
	old.erase("infinite")
	var merged := SaveManager._merge(SaveManager.defaults(), old)
	_ok(e, int(merged["infinite"]["runs"]) == 0 and merged["coins"] == old["coins"], "старое сохранение не дополнилось")
	host._fresh_save()


## Модели событий лежат в запасе только для мира, где шар, и для следующего.
func _late(g: RunGame, e: Array[String]) -> void:
	var st := g.stage
	var worlds := {}
	for key: String in st._pool:
		var p := key.rsplit("_", true, 2)
		if p[0] in RunStage.LATE and not (st._pool[key] as Array).is_empty():
			worlds[int(p[1])] = true
	_ok(e, worlds.has(g.sim.director.world), "для мира %d нет запаса моделей событий: %s" % [g.sim.director.world, worlds.keys()])
	_ok(e, worlds.size() <= 3, "запас моделей событий прошлых миров не освободился: %s" % [worlds.keys()])


func _scene(e: Array[String]) -> void:
	host._fresh_save()
	GameManager.mode = "infinite"
	var g := RunGame.new()
	host.add_child(g)
	var tree := host.get_tree()
	while not g._ready_done:
		await tree.process_frame
	_ok(e, g.mode == RunGame.Mode.MENU, "сцена должна открыться с экрана запуска")
	g.start()
	_ok(e, g.mode == RunGame.Mode.PLAY and g.sim.distance() < 1.0, "старт не начал забег")
	_ride(g, 700.0, e)
	var nodes := g.stage.node_total()
	_ride(g, 2200.0, e)
	# запас растёт, только пока в нём не хватает моделей: на сотнях километров — до 400 узлов;
	# ещё до 45 узлов — модели событий следующего мира, пока шар не въехал в него
	_ok(e, g.stage.node_total() <= nodes + 95, "узлы копятся: было %d, стало %d" % [nodes, g.stage.node_total()])
	_late(g, e)
	var coins := SaveManager.coins()
	var got := g.sim.coins
	g.start()
	_ok(e, g.sim.distance() < 1.0 and g.sim.alive and g.stage._live.size() < 60, "рестарт не сбросил забег")
	_ok(e, SaveManager.coins() >= coins + got and int(SaveManager.infinite()["runs"]) == 1, "незаконченный забег не засчитан")
	g.pause()
	_ok(e, tree.paused and g.hud.is_open(), "пауза не остановила забег")
	g.resume()
	_ok(e, not tree.paused and g.mode == RunGame.Mode.HOLD, "после паузы нужен отсчёт")
	tree.paused = false
	g.queue_free()
	await tree.process_frame
	GameManager.mode = "level"
	host._fresh_save()


## Забег со сценой: каждое препятствие ближе 60 м видно, камера над дорогой и смотрит вперёд.
static func _ride(g: RunGame, to: float, e: Array[String]) -> void:
	var bot := RunBot.new(g.sim)
	g.sim.bare = true
	var n := 0
	while g.sim.alive and g.sim.distance() < to:
		for i in 2:
			bot.think()
			g.sim.step(1.0 / 60.0)
		g.stage.update(1.0 / 30.0)
		n += 1
		var hit := in_camera(g)
		if hit != "" and e.size() < 5:
			e.append("камера прошла сквозь %s" % hit)
		if n % 10 != 0:
			continue
		for bad in inspect(g):
			if e.size() < 5:
				e.append("%d м: %s" % [int(g.sim.distance()), bad])
	if not g.sim.alive:
		e.append("автопилот погиб на %d м: %s" % [int(g.sim.distance()), g.sim.death])


## Что не так с картинкой в этот момент (пустой список — всё в порядке).
static func inspect(g: RunGame) -> Array[String]:
	var out: Array[String] = []
	var st := g.stage
	var sim := g.sim
	var shown := {}
	for q in st._live:
		if q["type"] in ["item", "arch", "portal", "giant", "crate"]:
			continue
		var o: Dictionary = q["o"]
		shown[int(float(o["s"]) * 100.0) * 64 + int(float(o["x"]) * 4.0 + 24.0)] = q["node"]
	for o in sim.director.obstacles:
		var ds := float(o["s"]) - sim.s
		if ds < 0.0 or ds > 60.0 or o.has("dead"):
			continue
		var node: Node3D = shown.get(int(float(o["s"]) * 100.0) * 64 + int(float(o["x"]) * 4.0 + 24.0))
		if node == null or not node.is_visible_in_tree():
			out.append("невидимое препятствие %s в %.1f м" % [o["kind"], ds])
			continue
		var drawn := node.position
		if node.has_node("Swing"):   # маятник: рама стоит, бьёт груз на конце плеча
			var arm := node.get_node("Swing") as Node3D
			drawn = arm.global_transform * Vector3(0, 0, -RunProps.SWING_L) - node.global_basis.z.normalized() * (RunProps.SWING_Z - RunProps.SWING_L)
		if drawn.distance_to(sim.path.place(float(o["s"]), sim.ob_x(o)).origin) > 0.3 and not o["kind"] in ["rail", "mplate"]:   # эти лежат плитами вдоль дороги
			out.append("%s нарисовано не там, где удар: %s, а должно быть %s, до него %.1f м, %s" % [o["kind"], drawn, sim.path.place(float(o["s"]), sim.ob_x(o)).origin, ds, o])
	if st.debris.multimesh.instance_count != RunDebris.MAX or st.life.get_child_count() != RunStage.KINDS.size() + 1:
		out.append("обломки или транспорт создают новые узлы")
	var covered := 0
	for r in st._road:
		if r.visible:
			covered += 1
	if covered < int(RunStage.FRONT / RunStage.CHUNK):
		out.append("дорога видна только на %d кусков" % covered)
	var cam := st.camera
	var wall := in_camera(g)
	if wall != "":
		out.append("камера внутри препятствия: %s" % wall)
	var ball := cam.global_transform.affine_inverse() * st.holder.global_position
	if not cam.global_position.is_finite() or ball.z > -3.0 or ball.z < -14.0 or absf(ball.x) > 4.5:
		out.append("камера потеряла шар: %s" % ball)
	return out


## Очень длинный забег со сценой: память, узлы и ошибки. Печатает строку на каждые 2 км.
static func soak(root: Node, meters: float, seed_v: int, bare: bool) -> void:
	GameManager.mode = "infinite"
	var g := RunGame.new()
	root.add_child(g)
	while not g._ready_done:
		await root.get_tree().process_frame
	g.start()
	g._new_sim(seed_v, seed_v % 5)
	g.stage.reset(g.sim)
	g.set_process(false)
	g.sim.bare = bare
	var bot := RunBot.new(g.sim)
	var bad := 0
	var mark := 2000.0
	var n := 0
	var spent := PackedInt32Array()   # мкс на кадр: правила, достройка трассы и расстановка моделей
	while g.sim.alive and g.sim.distance() < meters:
		bot.think()
		g.sim.step(1.0 / 60.0)
		bot.think()
		var t0 := Time.get_ticks_usec()
		g.sim.step(1.0 / 60.0)
		g.stage.update(1.0 / 30.0)
		spent.append(Time.get_ticks_usec() - t0)
		n += 1
		if n % 10 == 0:
			for q in inspect(g):
				bad += 1
				if bad < 6:
					print("SOAK: %d м: %s" % [int(g.sim.distance()), q])
		if n % 600 == 0:
			await root.get_tree().process_frame
		if g.sim.distance() > mark:
			print("SOAK: seed=%d %d м, узлов %d, память %.1f МБ, объектов %d, скорость %.1f" % [seed_v, int(mark), g.stage.node_total(),
					OS.get_static_memory_usage() / 1048576.0, int(Performance.get_monitor(Performance.OBJECT_COUNT)), g.sim.speed])
			mark += 2000.0
	spent.sort()
	print("SOAK: кадр без отрисовки, мс: медиана %.2f, 99%% %.2f, худший %.2f" % [spent[spent.size() / 2] / 1000.0,
			spent[int(spent.size() * 0.99)] / 1000.0, spent[-1] / 1000.0])
	print("SOAK: seed=%d ИТОГ %s %d м, ошибок картинки %d" % [seed_v, "жив" if g.sim.alive else "погиб (%s)" % g.sim.death, int(g.sim.distance()), bad])
	GameManager.quit(0 if g.sim.alive and bad == 0 else 1)


## Высокие предметы, которые камера проходит насквозь: всё, что выше трёх метров, но ниже пяти.
static func in_camera(g: RunGame) -> String:
	var st := g.stage
	var road := g.sim.path
	for q in st._live:
		if not q["type"] in ["gate", "press", "mover", "block", "wide", "laser", "riser", "spinner"]:
			continue
		var node: Node3D = q["node"]
		for c in node.find_children("*", "MeshInstance3D", true, false):
			var m := c as MeshInstance3D
			if not m.is_visible_in_tree() or m.mesh == null:
				continue
			var p := m.global_transform.affine_inverse() * st.camera.global_position
			if m.mesh.get_aabb().grow(0.12).has_point(p) and m.mesh is ArrayMesh:
				for box in [m.mesh.get_aabb()]:
					# рамка пустая внутри: опасна только её верхняя балка
					if p.z > box.end.z - 0.5 or not q["type"] in ["gate", "press", "mover"]:
						return "%s на %d м" % [q["type"], int(road.length())]
	return ""
