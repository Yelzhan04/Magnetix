class_name EventManager
extends Node
## Заранее заданные события уровня (из JSON): включаются, когда шар входит в отрезок трассы.
##  energy_storm   — молнии бьют в полосы перед шаром (круг-предупреждение 0.9 с);
##  magnetic_chaos — стены впереди мигают и меняют полярность;
##  laser_rush     — лучи перекрывают часть трассы (свободная сторона — спасение);
##  coin_rush      — дорожки монет, монеты x2;
##  gravity_shift  — боковая «гравитация» сносит шар, направление меняется.
## JSON: "events": [{"type":"energy_storm","from":2400,"to":4200}, ...]  (from/to — px от старта)

signal started(type: String, title: String, color: Color)
signal finished(type: String)
signal gravity_dir_changed(dir: int)

const TITLES := {
	"energy_storm": "ЭНЕРГОШТОРМ", "magnetic_chaos": "МАГНИТНЫЙ ХАОС", "laser_rush": "ЛАЗЕРНЫЙ ШТУРМ",
	"coin_rush": "ЗОЛОТАЯ ЛИХОРАДКА", "gravity_shift": "СДВИГ ГРАВИТАЦИИ",
}
const LANES := [70.0, 360.0, 650.0]

var player: MagnetBall
var collectibles: CollectibleManager
var spawn_root: Node2D
var start_y := 0.0
var events: Array[Dictionary] = []
var gravity_dir := 0


static func color_of(type: String) -> Color:
	match type:
		"energy_storm":
			return Color("b45cff")
		"magnetic_chaos":
			return Color("ff4fd8")
		"laser_rush":
			return Color("ff3355")
		"coin_rush":
			return Color("ffc535")
		"gravity_shift":
			return Color("29ffd1")
	return Color.WHITE


func setup(list: Array, start: float) -> void:
	start_y = start
	events.clear()
	for e in list:
		if typeof(e) != TYPE_DICTIONARY or not TITLES.has(str(e.get("type", ""))):
			push_warning("[Events] пропущено неизвестное событие: %s" % [e])
			continue
		var ev: Dictionary = (e as Dictionary).duplicate()
		ev["from"] = float(ev.get("from", 0.0))
		ev["to"] = float(ev.get("to", ev["from"] + 1500.0))
		ev["active"] = false
		ev["done"] = false
		ev["timer"] = 0.6
		ev["dir"] = 1
		events.append(ev)
		if ev["type"] == "coin_rush":
			_spawn_coin_rush(ev)


func _spawn_coin_rush(ev: Dictionary) -> void:
	# Змейка монет вдоль всего отрезка события (через полосы)
	var d: float = ev["from"] + 150.0
	var lane := 0
	while d < ev["to"] - 100.0:
		var x := lerpf(90.0, 630.0, 0.5 + 0.5 * sin(d / 260.0))
		collectibles.add_item("coin", Vector2(x, start_y - d))
		d += 55.0
		lane += 1


func active_types() -> Array[String]:
	var out: Array[String] = []
	for e in events:
		if e["active"]:
			out.append(e["type"])
	return out


func _physics_process(delta: float) -> void:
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


func _begin(e: Dictionary) -> void:
	e["active"] = true
	var type: String = e["type"]
	AudioManager.play("alarm", -4.0)
	var st := Stage3D.current
	match type:
		"coin_rush":
			collectibles.coin_mult *= 2
			if st:
				st.set_tint(Color(1.0, 0.75, 0.2, 0.18))
		"energy_storm":
			if st:
				st.set_tint(Color(0.5, 0.2, 1.0, 0.2))
		"gravity_shift":
			e["timer"] = 0.0
		"magnetic_chaos":
			e["timer"] = 1.0
	started.emit(type, TITLES[type], color_of(type))


func _end(e: Dictionary) -> void:
	e["active"] = false
	e["done"] = true
	var st := Stage3D.current
	match e["type"]:
		"coin_rush":
			collectibles.coin_mult = maxi(1, collectibles.coin_mult / 2)
			if st:
				st.set_tint(Color(0, 0, 0, 0))
		"energy_storm":
			if st:
				st.set_tint(Color(0, 0, 0, 0))
		"gravity_shift":
			gravity_dir = 0
			gravity_dir_changed.emit(0)
	finished.emit(e["type"])


func _tick(e: Dictionary, delta: float) -> void:
	e["timer"] = float(e["timer"]) - delta
	var p := player.global_position
	var v := player.forward_speed * player.speed_mult
	match e["type"]:
		"energy_storm":
			if e["timer"] <= 0.0:
				e["timer"] = float(e.get("interval", 1.15))
				var strike := StormStrike.new()
				# Чаще — в полосу, где шар сейчас; иначе в случайную
				var x: float = p.x if randf() < 0.6 else LANES[randi() % LANES.size()]
				strike.position = Vector2(clampf(x, 70.0, 650.0), p.y - v * (strike.warn_t + 0.08))
				spawn_root.add_child(strike)
		"laser_rush":
			if e["timer"] <= 0.0:
				e["timer"] = float(e.get("interval", 1.5))
				var ls := LaserSweep.new()
				var left: bool = p.x < 360.0 if randf() < 0.65 else randf() < 0.5
				if left:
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
		"gravity_shift":
			if e["timer"] <= 0.0:
				e["timer"] = float(e.get("interval", 2.4))
				e["dir"] = -int(e["dir"])
				gravity_dir = int(e["dir"])
				gravity_dir_changed.emit(gravity_dir)
			player.add_force(Vector2(gravity_dir * float(e.get("force", 2600.0)), 0.0))
