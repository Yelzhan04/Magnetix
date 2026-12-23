class_name RunBot
extends RefCounted
## Автопилот INFINITE RUN для проверок: видит то же, что игрок, и ищет безопасный путь по полосам
## на полторы секунды вперёд. Если забег проходим, бот обязан его проходить без бонусов.

const LOOK := 2.0       # с
const CELL := 1.0       # м

var sim: RunSim
var why := ""
var greedy := false     # собирать монеты (для показа), а не только выживать
var _wait := 0.0
var _tick := 0


func _init(s: RunSim) -> void:
	sim = s


func think() -> void:
	_tick += 1
	if _tick % 4 != 0:   # думает 15 раз в секунду
		return
	var v := maxf(sim.speed, 10.0)
	# полюс под ближайшие ворота
	for o in sim.director.obstacles:
		if not o["kind"] in ["gate", "shield", "mplate", "pcrate", "mring"] or o.has("dead") or int(o["pole"]) < 0:
			continue
		var near := float(o["s"]) - (float(o["half"]) if o["kind"] == "mplate" else 0.0) - sim.s
		if near <= 0.0 and (o["kind"] != "mplate" or float(o["s"]) + float(o["half"]) < sim.s - 0.3):
			continue
		if (o["kind"] in ["shield", "pcrate"] or o.has("own")) and absf(sim.path.lane_x(float(o["s"]), mini(sim.lane, sim.path.lane_count(float(o["s"])) - 1)) - float(o["x"])) > 0.6:
			continue
		if near < v * (0.6 if o["kind"] != "mplate" else 0.4) and int(o["pole"]) != sim.pole:
			sim.flip()
		break
	if sim.time < _wait or absf(sim.off) > 0.25:
		return
	var n := sim.path.lane_count(sim.s)
	var cells := int(v * LOOK / CELL)
	var per_lane := maxi(1, int(ceilf(RunDirector.SHIFT * v / CELL)))
	# bad[c * 8 + l] — занята ли полоса l в метре c
	var bad := PackedByteArray()
	bad.resize((cells + 1) * 8)
	for c in cells + 1:
		var cs := sim.s + c * CELL
		var m := sim.path.lane_count(cs)
		for l in 8:
			if l >= m or (sim.path.is_hole(cs, l) or sim.path.is_hole(cs + 0.5, l)) and not _over(cs):
				bad[c * 8 + l] = 1
	# магнитный мост держит, если вовремя сменить полюс; у щитов и ящиков N/S полосу не меняем
	var hold := PackedByteArray()
	hold.resize(cells + 1)
	for o in sim.director.obstacles:
		var kind: String = o["kind"]
		if kind == "mplate":
			for c in range(maxi(0, int(float(o["s"]) - float(o["half"]) - sim.s) - 1), mini(cells, int(float(o["s"]) + float(o["half"]) - sim.s) + 1) + 1):
				for l in sim.path.lane_count(sim.s + c * CELL):
					bad[c * 8 + l] = 0
				if o.has("own"):
					hold[c] = 1
			continue
		if kind in ["shield", "pcrate"] and int(o["pole"]) >= 0:
			for c in range(maxi(0, int(float(o["s"]) - sim.s) - 3), mini(cells, int(float(o["s"]) - sim.s) + 2) + 1):
				hold[c] = 1
			continue
		if kind in RunSim.HARMLESS or o.has("dead"):
			continue
		var ds := float(o.get("base", o["s"])) - sim.s   # машина окажется в base, когда шар доедет
		if ds - float(o["half"]) > cells * CELL:
			if sim.movers:   # движущиеся стоят в списке не по порядку
				continue
			break
		var half := float(o["half"]) / (1.0 - float(o.get("flow", 0.0))) + 1.0
		if ds < -half:
			continue
		for c in range(maxi(0, int(floorf(ds - half))), mini(cells, int(ceilf(ds + half))) + 1):
			var cs := sim.s + c * CELL
			for l in sim.path.lane_count(cs):
				var w := float(o["w"]) + RunSim.R + (0.98 if kind == "mover" else 0.0)
				if absf(sim.path.lane_x(float(o["s"]), l) - float(o["x"])) < w and l != int(o.get("free", -1)):
					bad[c * 8 + l] = 1
	# поиск в ширину: из полосы вперёд или вбок, перестроение занимает per_lane метров
	var goal := -1
	var deepest := 0
	var gain := PackedFloat32Array()
	gain.resize((cells + 1) * 8)
	gain.fill(-1.0)
	var from := PackedInt32Array()
	from.resize((cells + 1) * 8)
	gain[sim.lane] = 100.0
	from[sim.lane] = sim.lane
	for c in cells:
		var cs := sim.s + c * CELL
		var m := sim.path.lane_count(cs)
		var forked := sim.path.gap_at(cs) > 0.2
		for l in m:
			var g := gain[c * 8 + l]
			if g < 0.0:
				continue
			var next_n := sim.path.lane_count(cs + CELL)
			var nl := l if next_n == m else sim.path.nearest_lane(cs + CELL, sim.path.lane_x(cs, l), 0.0)
			if bad[(c + 1) * 8 + nl] == 0:
				_go(gain, from, (c + 1) * 8 + nl, g, from[c * 8 + l])
				if c + 1 > deepest:
					deepest = c + 1
			for d in [-1, 1]:
				var to: int = l + d
				if to < 0 or to >= m or (forked and (to < 2) != (l < 2)):
					continue
				var e := mini(cells, c + per_lane + 1)
				if sim.path.lane_count(sim.s + e * CELL) != m:
					continue
				var ok := true
				for k in range(c, e + 1):
					# первую половину перестроения занята старая полоса, вторую — новая
					var u := float(k - c) / maxf(1.0, e - c)
					if hold[k] == 1 or (u < 0.75 and bad[k * 8 + l] == 1) or (u > 0.25 and bad[k * 8 + to] == 1):
						ok = false
						break
				if ok:
					_go(gain, from, e * 8 + to, g - 1.0 - c * 0.02, (to if c == 0 else from[c * 8 + l]))
					deepest = maxi(deepest, e)
	var top := -1.0
	for c in range(cells, -1, -1):
		for l in 8:
			var i := c * 8 + l
			if gain[i] > top:
				top = gain[i]
				goal = from[i]
		if top >= 0.0:
			break
	why = "depth %d/%d" % [deepest, cells]
	if goal >= 0 and goal != sim.lane:
		sim.swipe(signi(goal - sim.lane))
		_wait = sim.time + 0.05


func _go(gain: PackedFloat32Array, from: PackedInt32Array, i: int, g: float, first: int) -> void:
	if g > gain[i]:
		gain[i] = g
		from[i] = first


## Над разрывом прыжка шар летит — дыры не страшны.
func _over(at: float) -> bool:
	for h in sim.director.jumps:
		if at > float(h["a"]) - 0.5 and at < float(h["b"]) + 0.5:
			return true
	return false
