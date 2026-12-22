extends Node
## Тестовый автопилот для QA (не для игроков).
## Каждые пару кадров «проигрывает» вперёд два варианта — оставить полярность или сменить —
## по упрощённой модели движения шара (те же параметры, что у MagnetBall) и предсказанию
## опасностей (danger_at у препятствий). Меняет полярность, если впереди опасность, а другой
## вариант безопаснее; если оба безопасны — когда другой соберёт заметно больше предметов.
## Модель рассчитана на трассу «вверх» (forward = (0, -1)) — так устроены все уровни.
## Запуск без окна:  godot --headless --path . -- --autoplay [--level=res://data/levels/x.json]
## Печатает AUTOPLAY: FINISHED / DIED и выходит с кодом 0 / 1.

var player: MagnetBall
var obstacles: ObstacleManager
var events: EventManager
## Насколько вперёд «смотрит» бот, с.
@export var horizon: float = 1.05
@export var step: float = 1.0 / 30.0
@export var min_interval: float = 0.2
@export var think_every: int = 2
## Лимит времени, чтобы тест не висел вечно.
@export var timeout: float = 300.0

var _t := 0.0
var _last_switch := -10.0
var _frame := 0
var _log := false
var _hz: Array[Node] = []
var _surfs: Array[MagneticSurface] = []
var _items: Array[Dictionary] = []
var _tunnels: Array[Node] = []
var _mods: Array[Node] = []
var _collect: CollectibleManager
var _gate_need := 0
## QA-снимки экрана: `-- --autoplay --shots=1.5,4,8 --shot-dir=/tmp/x`
var _shots: Array[float] = []
var _shot_dir := ""
## QA: поставить игру на паузу в момент T (`--pause-at=5`), чтобы снять экран паузы.
var _pause_at := -1.0
# Замер производительности: реальное время кадра (логика + физика, без отрисовки в headless)
var _frames := 0
var _frame_us := 0
var _worst_us := 0
## QA: `--spikes[=мс]` — печатать кадры дольше порога (по умолчанию 120 мс).
var _spike_us := _spike_threshold()
var _last_us := 0
var _bot_us := 0
var _max_nodes := 0
# Вызовы отрисовки (видны только с окном/xvfb, в headless — 0)
var _dc_sum := 0
var _dc_max := 0
var _dc_n := 0
var _dumps: Array[float] = []
# QA «обезьянка»: случайные касания + проверка застревания и выхода из коридора
var _monkey := false
var _rng := RandomNumberGenerator.new()
var _next_tap := 0.0
var _prog_y := INF
var _prog_t := 0.0
var _trace := Vector2(-1, -1)


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shots="):
			for v in a.trim_prefix("--shots=").split(","):
				_shots.append(float(v))
		elif a.begins_with("--shot-dir="):
			_shot_dir = a.trim_prefix("--shot-dir=")
		elif a.begins_with("--pause-at="):
			_pause_at = float(a.trim_prefix("--pause-at="))
		elif a.begins_with("--dump-draw="):
			for v in a.trim_prefix("--dump-draw=").split(","):
				_dumps.append(float(v))
	_log = "--bot-log" in OS.get_cmdline_user_args()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--trace="):   # QA: позиция шара в отрезке времени `--trace=15,19`
			var tv := a.trim_prefix("--trace=").split(",")
			_trace = Vector2(float(tv[0]), float(tv[1]))
		if a.begins_with("--monkey="):   # QA: «человек наугад» — случайные касания (стресс-тест)
			_monkey = true
			_rng.seed = int(a.trim_prefix("--monkey="))
			_next_tap = _rng.randf_range(0.2, 1.0)
	_collect = get_tree().get_first_node_in_group(&"collectibles") as CollectibleManager


func _process(delta: float) -> void:
	if get_tree().paused:
		_t += delta
	else:
		var now := Time.get_ticks_usec()
		if _last_us > 0:
			var d := now - _last_us
			_frames += 1
			_frame_us += d
			_worst_us = maxi(_worst_us, d)
			if d > _spike_us:
				print("AUTOPLAY: SPIKE t=%.2f ms=%.1f y=%d nodes=%d" % [_t, d / 1000.0, player.global_position.y if is_instance_valid(player) else 0,
						int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))])
		_last_us = now
		_max_nodes = maxi(_max_nodes, int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)))
		var dc := int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
		if dc > 0:
			_dc_sum += dc
			_dc_max = maxi(_dc_max, dc)
			_dc_n += 1
	if not _dumps.is_empty() and _t >= _dumps[0]:
		_dumps.pop_front()
		_dump_draw()
	if not _shots.is_empty() and _t >= _shots[0]:
		var at: float = _shots.pop_front()
		await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		img.save_png("%s/shot_%05.2f.png" % [_shot_dir, at])
		if _shots.is_empty() and "--quit-after-shots" in OS.get_cmdline_user_args():
			# Freeze physics before shutdown so a landing cannot start another sound.
			get_tree().paused = true
			print("AUTOPLAY: SHOTS DONE")
			GameManager.quit(0)


func _physics_process(delta: float) -> void:
	if get_tree().paused:
		return
	_t += delta
	if _pause_at > 0.0 and _t >= _pause_at:
		_pause_at = -1.0
		get_parent().call("_pause")
	if _t > timeout:
		_t = -INF
		print("AUTOPLAY: TIMEOUT pos=%s" % player.global_position)
		GameManager.quit(2)
		return
	if player == null or not player.alive:
		return
	_check_sanity(delta)
	if _trace.x >= 0.0 and _t >= _trace.x and _t <= _trace.y and _frame % 6 == 0:
		print("AUTOPLAY: TRACE t=%.2f pos=%s vel=%s pole=%d contact=%s" % [_t, player.global_position.round(), player.velocity.round(), player.pole, player.get_slide_collision_count()])
	if _monkey:
		_frame += 1
		if _t >= _next_tap:
			_next_tap = _t + _rng.randf_range(0.12, 1.3)
			player.switch_polarity()
		return
	_frame += 1
	if _frame % think_every != 0 or _t - _last_switch < min_interval:
		return
	var t0 := Time.get_ticks_usec()
	_gather()
	var stay := _simulate(false)
	var sw := _simulate(true)
	_bot_us += Time.get_ticks_usec() - t0
	var do_switch := false
	var why := ""
	if stay["hit"] < INF:
		do_switch = sw["hit"] > float(stay["hit"]) + 0.05
		var src: Node = stay.get("src")
		why = "опасность через %.2f с: %s" % [stay["hit"], (src.get_script().get_global_name() if src and src.get_script() else "стена")]
	elif sw["hit"] == INF and float(sw["value"]) > float(stay["value"]) + 1.5:
		do_switch = true
		why = "предметы %.0f > %.0f" % [sw["value"], stay["value"]]
	if do_switch and player.switch_polarity():
		_last_switch = _t
		if _log:
			print("AUTOPLAY: switch #%d at %s -> %s (%s)" % [player.switch_count, player.global_position.round(),
					Magnetism.pole_letter(player.pole), why])


## Собрать всё, что может встретиться в горизонте прогноза.
func _gather() -> void:
	var p := player.global_position
	var reach_y := p.y - player.forward_speed * player.speed_mult * horizon - 200.0
	_hz.clear()
	for h in get_tree().get_nodes_in_group(&"hazards"):
		var n := h as Node2D
		var r: float = h.reach() if h.has_method("reach") else 400.0
		if n.global_position.y - r < p.y + 80.0 and n.global_position.y + r > reach_y:
			_hz.append(h)
	_surfs.clear()
	for s in get_tree().get_nodes_in_group(Magnetism.GROUP):
		var ms := s as MagneticSurface
		if ms == null or not ms.is_solid():
			continue
		var ext := maxf(ms.size.x, ms.size.y) * 0.5
		if ms.global_position.y - ext < p.y + 80.0 and ms.global_position.y + ext > reach_y - 400.0:
			_surfs.append(ms)
	_tunnels = get_tree().get_nodes_in_group(&"tunnels")
	_mods.clear()
	for m in get_tree().get_nodes_in_group(&"ball_mods"):
		var mn := m as Node2D
		var mr: float = m.reach()
		if mn.global_position.y - mr < p.y + 80.0 and mn.global_position.y + mr > reach_y:
			_mods.append(m)
	_items = _collect.items_between(reach_y, p.y + 60.0) if _collect else ([] as Array[Dictionary])
	_gate_need = 0
	for o in get_tree().get_nodes_in_group(&"obstacles"):
		if o is EnergyGate and not o.is_open and o.global_position.y < p.y and o.global_position.y > p.y - 2400.0:
			_gate_need = maxi(_gate_need, o.need - (_collect.orb_bank if _collect else 0))


## Прогноз пути шара: {"hit": время первой опасности или INF, "value": ценность собранного}.
func _simulate(switch: bool) -> Dictionary:
	var pl := player
	var pole := Magnetism.opposite(pl.pole) if switch else pl.pole
	var pos := pl.global_position
	var side := pl.side_velocity().x
	var fwd := maxf(pl.forward_speed * pl.speed_mult * 0.6, -pl.velocity.y)
	var r := pl.radius
	var value := 0.0
	var taken := {}
	var t := 0.0
	# Состояние модели для модификаторов (зоны, порталы, батуты, конвейеры, ворота полярности)
	var st := {"used": {}}
	while t < horizon:
		t += step
		st["pos"] = pos
		st["side"] = side
		st["pole"] = pole
		st["invert"] = false
		st["magnet"] = events.magnet_at(t) if events else 1.0
		st["force"] = events.force_at(t) if events else 0.0
		st["fwd_mult"] = 1.0
		st["hit"] = false
		for m in _mods:
			m.sim_step(st, t)
			if st["hit"]:
				return {"hit": t, "value": value, "src": m}
		pos = st["pos"]
		side = st["side"]
		pole = st["pole"]
		var mk: float = st["magnet"]
		fwd = move_toward(fwd, pl.forward_speed * pl.speed_mult * float(st["fwd_mult"]), pl.forward_accel * step)
		var invert: bool = st["invert"]
		for tn in _tunnels:
			if tn.contains(pos):
				invert = true
		var attract := Magnetism.opposite(pole) if invert else pole
		# Цель притяжения — по тем же правилам, что у шара
		var best_d := INF
		var best_cp := Vector2.ZERO
		var best_k := 1.0
		for s in _surfs:
			if not s.is_magnetic() or s.pole != attract:
				continue
			var cp := s.closest_point(pos)
			var to := cp - pos
			var d := to.length()
			var along := -to.y
			if d > 0.001 and d < pl.attract_range and d < best_d and along > -pl.behind_cutoff and along < pl.ahead_cutoff:
				best_d = d
				best_cp = cp
				best_k = s.strength
		if best_d < INF:
			var dx := best_cp.x - pos.x
			var gap := maxf(0.0, absf(dx) - r)
			var dir := signf(dx)
			var want := minf(pl.max_side_speed, sqrt(2.0 * pl.arrive_decel * gap) + pl.touch_speed) * best_k * mk
			var acc := (pl.attract_accel if side * dir < want else pl.arrive_decel) * mk
			side = move_toward(side, dir * want, acc * step)
		else:
			side = move_toward(side, 0.0, pl.air_drag * step)
		side = clampf(side + float(st["force"]) * step, -pl.max_side_speed, pl.max_side_speed)
		pos += Vector2(side, -fwd) * step
		# Коридор: за грань боковой стены шар не заходит (как _keep_on_track у шара). Без этого
		# на большой боковой скорости шаг модели «влетал» внутрь стены и бот видел ложный удар.
		if pos.x < 40.0 + r or pos.x > 680.0 - r:
			pos.x = clampf(pos.x, 40.0 + r, 680.0 - r)
			side = 0.0
		# Стены: лобовой удар — проигрыш, боковое касание — скольжение
		for s in _surfs:
			var cp2 := s.closest_point(pos)
			var away := pos - cp2
			var d2 := away.length()
			if d2 >= r - 1.0:
				continue
			if d2 < 0.5:
				return {"hit": t, "value": value}
			var n := away / d2
			if n.y > 0.85:
				return {"hit": t, "value": value}
			pos = cp2 + n * r
			if side * n.x < 0.0:
				side = 0.0
		pos.x = clampf(pos.x, 40.0 + r, 680.0 - r)
		for h in _hz:
			if h.danger_at(pos, t, r + 6.0):
				return {"hit": t, "value": value, "src": h}
		for i in _items.size():
			var it := _items[i]
			if taken.has(i):
				continue
			var kind: String = it["kind"]
			if pos.distance_to(it["pos"]) < CollectibleManager.PICK_R[kind] + r * 0.5:
				taken[i] = true
				match kind:
					"coin":
						value += 1.0
					"orb":
						value += 8.0 if _gate_need > 0 else 2.0
					"crystal":
						value += 5.0
					"powerup":
						value += 4.0
	return {"hit": INF, "value": value}


static func _spike_threshold() -> int:
	for a in OS.get_cmdline_user_args():
		if a == "--spikes":
			return 120000
		if a.begins_with("--spikes="):
			return int(float(a.trim_prefix("--spikes=")) * 1000.0)
	return 1 << 40


## Средняя и худшая стоимость кадра (реальное время; бот вычтен из среднего), максимум узлов.
func perf_line() -> String:
	var n := maxf(1.0, float(_frames))
	return "frame_avg=%.2fms frame_worst=%.2fms bot_avg=%.2fms nodes_max=%d draw_calls_avg=%d draw_calls_max=%d" % [
		(_frame_us - _bot_us) / n / 1000.0, _worst_us / 1000.0, _bot_us / n / 1000.0, _max_nodes,
		_dc_sum / maxi(1, _dc_n), _dc_max]


## QA: из чего складываются вызовы отрисовки (оценка по видимым в кадре объектам).
func _dump_draw() -> void:
	var st := Stage3D.current
	if st == null:
		return
	var cam := st.camera
	var planes := cam.get_frustum()
	var groups := {}
	var shadows := st.light.shadow_enabled
	for root in [st.views, st.fx]:
		for ch in root.get_children():
			var key := String(ch.get_meta("kind", ch.name))
			if key.begins_with("@") and key.get_slice("@", 1) != "Node3D":
				key = key.get_slice("@", 1)
			elif key.begins_with("@") or key == "":
				var scr: Script = ch.get_script()
				key = String(scr.get_global_name()) if scr and scr.get_global_name() != &"" else ch.get_class()
			key = key.rstrip("0123456789")
			var n := _count_draws(ch, planes, shadows)
			if n > 0:
				groups[key] = groups.get(key, 0) + n
				if "--dump-detail" in OS.get_cmdline_user_args() and key in ["Node3D", "SurfaceView3D"]:
					print("   %s %s n=%d kids=%s" % [key, ch.name, n, _kid_summary(ch)])
	var keys := groups.keys()
	keys.sort_custom(func(a, b): return groups[a] > groups[b])
	var total := 0
	var parts := []
	for k in keys:
		total += groups[k]
		parts.append("%s=%d" % [k, groups[k]])
	print("AUTOPLAY: DRAW t=%.1f est=%d real=%d :: %s" % [_t, total,
		int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)), ", ".join(parts)])


func _count_draws(n: Node, planes: Array[Plane], shadows: bool) -> int:
	if n is Node3D and not (n as Node3D).visible:
		return 0
	var c := 0
	if n is GeometryInstance3D:
		var gi := n as GeometryInstance3D
		var aabb := gi.global_transform * gi.get_aabb()
		var inside := true
		for pl in planes:
			# все 8 углов за плоскостью → вне
			var out := true
			for i in 8:
				if not pl.is_point_over(aabb.get_endpoint(i)):
					out = false
					break
			if out:
				inside = false
				break
		if inside:
			var surf := 1
			if n is MeshInstance3D and (n as MeshInstance3D).mesh:
				surf = (n as MeshInstance3D).mesh.get_surface_count()
			elif n is MultiMeshInstance3D and (n as MultiMeshInstance3D).multimesh:
				surf = (n as MultiMeshInstance3D).multimesh.mesh.get_surface_count()
			elif n is Label3D:
				surf = 2 if (n as Label3D).outline_size > 0 else 1
			var passes := 1
			var mat := gi.material_override
			if mat and mat.next_pass:
				passes += 1
			if shadows and gi.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
				passes += 1
			c += surf * passes
	for ch in n.get_children():
		c += _count_draws(ch, planes, shadows)
	return c


func _kid_summary(n: Node) -> String:
	var out := []
	for c in n.get_children():
		var m := ""
		if c is MeshInstance3D and (c as MeshInstance3D).mesh:
			m = (c as MeshInstance3D).mesh.get_class()
		out.append("%s:%s%s" % [c.get_class(), m, "+" + str(c.get_child_count()) if c.get_child_count() > 0 else ""])
	return ",".join(out)


## Проверки здравого смысла для QA: шар не стоит на месте, не вылетает из коридора, не NaN.
func _check_sanity(delta: float) -> void:
	var p := player.global_position
	if not p.is_finite():
		print("AUTOPLAY: ANOMALY nan pos t=%.2f" % _t)
		GameManager.quit(3)
		return
	if p.x < player.track_center_x - player.track_half_width - 2.0 or p.x > player.track_center_x + player.track_half_width + 2.0:
		print("AUTOPLAY: ANOMALY out_of_track pos=%s t=%.2f" % [p.round(), _t])
	# Застревание: за 1.5 с шар продвинулся вперёд меньше чем на 15% от ожидаемого
	_prog_t += delta
	if _prog_y == INF:
		_prog_y = p.y
	if _prog_t >= 1.5:
		var moved := _prog_y - p.y
		var expect := player.forward_speed * _prog_t
		if moved < expect * 0.15 and not get_tree().paused:
			print("AUTOPLAY: ANOMALY stuck moved=%.0f expect=%.0f pos=%s t=%.2f" % [moved, expect, p.round(), _t])
		_prog_y = p.y
		_prog_t = 0.0
