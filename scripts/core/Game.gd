extends Node2D
## Игровая сцена: собирает уровень, ставит шар и связывает между собой менеджеры
## (препятствия, предметы, бонусы, комбо, события), правила мира (WorldManager), HUD,
## 2D-камеру и 3D-сцену.
## Победа — награды начисляются один раз (жетон забега), поражение — экран с причиной.

## Замедление времени в момент поражения.
@export var death_slowmo: float = 0.3
## Очки за финиш и за каждое оставшееся HP. [ДОГАДКА]
@export var finish_score: int = 300
@export var hp_score: int = 100
## Perfect Run (финиш без потери HP): очки и монеты сверху. [ДОГАДКА]
@export var perfect_score: int = 500
@export var perfect_coins: int = 25
## Горизонт «точного переключения»: опасность была на курсе ближе этого времени, с.
@export var precise_horizon: float = 0.55

@onready var level: LevelLoader = $Level
@onready var player: MagnetBall = $Player
@onready var camera: GameCamera = $Camera
@onready var hud: GameHUD = $HUD
@onready var stage: Stage3D = $Stage3D
@onready var obstacles: ObstacleManager = $ObstacleManager
@onready var collectibles: CollectibleManager = $CollectibleManager
@onready var powerups: PowerUpManager = $PowerUpManager
@onready var combo: ComboManager = $ComboManager
@onready var events: EventManager = $EventManager

var _time := 0.0
var _running := false
var _ended := false
var _autoplay := false
var _start := Vector2.ZERO
var _track_length := 1.0
var _inverted := false
var _precise: Dictionary = {}     # ожидающее подтверждения «точное переключение»
var _precise_cd := 0.0
var _result: Dictionary = {}
var _qa_quit := false
var _bot: Node
var world: WorldManager
## v8: режим забега (GameManager.mode) и его данные.
var _mode := "level"
var _gen: RunModes.EndlessGen
var _endless_best := 0
var _endless_record_shown := false
var _endless_goal := 0          # QA: `--endless-goal=N` — остановить забег на N метрах
var _daily: Dictionary = {}
## Снимок экрана в конце забега (для картинки «Поделиться»).
var _snap: Image
## Бесконечный забег: держим построенным столько пути впереди и столько позади шара, px.
const ENDLESS_AHEAD := 3600.0
const ENDLESS_KEEP := 1400.0


var _load_t0 := 0
var _step_t0 := 0


## QA: время шагов сборки уровня (`--autoplay` или `--qa-journey`) — строка LOADSTEP.
func _step(what: String) -> void:
	var now := Time.get_ticks_usec()
	if _step_t0 > 0 and (_autoplay or "--qa-journey" in OS.get_cmdline_user_args()):
		print("LOADSTEP %s %.1fms" % [what, (now - _step_t0) / 1000.0])
	_step_t0 = now


func _ready() -> void:
	_load_t0 = Time.get_ticks_msec()
	_step_t0 = Time.get_ticks_usec()
	# Игровая сцена работает и на паузе (кнопка «Назад»), её дети — только без паузы
	process_mode = Node.PROCESS_MODE_ALWAYS
	for c in get_children():
		c.process_mode = Node.PROCESS_MODE_ALWAYS if c == hud else Node.PROCESS_MODE_PAUSABLE
	Engine.time_scale = 1.0
	get_tree().paused = false
	_autoplay = "--autoplay" in OS.get_cmdline_user_args()
	# QA: `--stay` — не выходить после финиша/поражения (снять экраны победы и поражения)
	_qa_quit = _autoplay and not "--stay" in OS.get_cmdline_user_args()
	GameManager.start_level()
	AudioManager.duck_music(false)

	obstacles.player = player
	collectibles.player = player
	powerups.player = player
	powerups.collectibles = collectibles
	powerups.obstacles = obstacles
	events.player = player
	events.collectibles = collectibles
	events.combo = combo
	events.spawn_root = level
	level.collectibles = collectibles
	# Правила мира — до сборки уровня: препятствия сразу сообщают о себе
	world = WorldManager.new()
	world.name = "World"
	world.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(world)
	world.setup(TrackStyles.current().id)
	combo.tiers = world.config.combo_tiers
	hud.set_plate(world.config.hud_plate)

	_connect_hud()
	# Сборка по шагам под экраном загрузки (Loading): между шагами экран успевает
	# перерисоваться и сдвинуть полосу. Пока идёт сборка, игра на паузе.
	get_tree().paused = true
	_step("setup")
	Loading.set_progress(0.2, Loc.t("LOAD_TRACK"))
	await get_tree().process_frame
	_mode = GameManager.mode
	var loaded := false
	match _mode:
		"endless":
			var seed_value := int(GameManager.run_data.get("seed", 1))
			for a in OS.get_cmdline_user_args():
				if a.begins_with("--seed="):
					seed_value = int(a.trim_prefix("--seed="))
				elif a.begins_with("--endless-goal="):
					_endless_goal = int(a.trim_prefix("--endless-goal="))
			_gen = RunModes.EndlessGen.new(TrackStyles.current().id, seed_value)
			_endless_best = SaveManager.endless_best(TrackStyles.current().id)
			level.preload_blocks(_gen.pool.map(func(p: Dictionary) -> String: return str(p["entry"]["block"])))
			loaded = level.load_data(RunModes.endless_level(TrackStyles.current().id, _gen), "бесконечный забег")
		"daily":
			_daily = GameManager.run_data.get("info", {})
			loaded = level.load_data(GameManager.run_data.get("level", {}), "задание дня")
		_:
			loaded = level.load_level(GameManager.current_level_path)
	if not loaded:
		get_tree().paused = false
		Loading.hide_now()
		player.alive = false
		player.visible = false
		hud.show_game_over("LOSE_LOAD_FAILED", {}, false)
		if _autoplay:
			print("AUTOPLAY: LOAD FAILED %s" % GameManager.current_level_path)
			GameManager.quit(2)
		return

	var cfg := level.player_config()
	player.forward_dir = cfg["forward"]
	player.forward_speed = cfg["speed"]
	player.teleport(cfg["start"])
	player.set_pole(cfg["pole"])
	player.velocity = player.forward_dir * player.forward_speed
	_start = cfg["start"]
	_track_length = maxf(1.0, (level.finish.position - _start).dot(player.forward_dir)) if level.finish else maxf(1.0, level.length)
	events.setup(level.events, _start.y)
	collectibles.finalize()

	camera.target = player
	camera.snap()
	stage.cam2d = camera
	_step("level_data")
	Loading.set_progress(0.5, Loc.t("LOAD_OBSTACLES"))
	await get_tree().process_frame
	stage.build_track(_start.y, level.finish.position.y if level.finish else _start.y - level.length)
	_step("track3d")
	Loading.set_progress(0.72, Loc.t("LOAD_LIGHTS"))
	await get_tree().process_frame
	stage.attach_player(player, Skins.by_id(SaveManager.current_skin()))
	_step("player3d")
	Loading.set_progress(0.85, Loc.t("LOAD_SHADERS"))
	await stage.warmup()
	_step("warmup")
	AudioManager.duck_music(false)
	AudioManager.set_intensity(0.0)
	AudioManager.set_event(false)
	AudioManager.set_danger(false)

	_connect_game()
	var title := str(level.data.get("title", GameManager.current_level_title))
	match _mode:
		"endless":
			hud.set_title(Loc.t("ENDLESS_TITLE") + " · " + TrackStyles.current().title)
			hud.set_endless(_endless_best)
		"daily":
			hud.set_title(Loc.t("DAILY_TITLE") + " · " + TrackStyles.current().title)
		_:
			hud.set_level(GameManager.level_index + 1, title)
	hud.set_hp(player.health.hp, player.health.max_hp, false)
	hud.set_pole(player.pole, true)
	hud.set_coins(0)
	hud.set_orbs(0)
	hud.set_score(0)
	if "--nohud" in OS.get_cmdline_user_args():   # QA: цена интерфейса
		hud.visible = false
	# Забег начинается, когда экран загрузки начал открываться: раньше шар уже летел
	# под закрытым экраном (до 0,4 с вслепую), а звук появления звучал, пока шара не видно.
	var arrival := _world_arrival()
	await Loading.finish()
	if not is_inside_tree():
		return
	if arrival:
		add_child(arrival)
		await arrival.finished
		if not is_inside_tree():
			return
	get_tree().paused = false
	player.view.appear()
	AudioManager.play("respawn", -8.0)
	_running = true
	PerfProbe.begin_run()
	if _autoplay:
		print("AUTOPLAY: LOADED ms=%d" % (Time.get_ticks_msec() - _load_t0))
	_start_tutorial()
	GameManager.notify_web_ready()

	if _autoplay and not "--no-bot" in OS.get_cmdline_user_args():   # --no-bot: QA-снимки обучения
		var bot := preload("res://scripts/core/AutoPilot.gd").new()
		bot.player = player
		bot.obstacles = obstacles
		bot.events = events
		bot.process_mode = Node.PROCESS_MODE_ALWAYS
		add_child(bot)
		_bot = bot


## Самый первый забег в мире: его дома вырастают у игрока на глазах (WorldArrival, один раз).
func _world_arrival() -> WorldArrival:
	var id := TrackStyles.current().id
	var args := OS.get_cmdline_user_args()
	if not "--qa-arrival" in args:
		var first := WorldArrival.wanted(id)
		WorldArrival.mark(id)
		if not first or _autoplay or "--qa-journey" in args:
			return null
	var a := WorldArrival.new()
	a.stage = stage
	a.prepare()
	return a


## Обучение на первой трассе или стрелки «тянет/отталкивает» в первых забегах.
func _start_tutorial() -> void:
	var full := Tutorial.wanted()
	if not full and not Tutorial.arrows_wanted():
		return
	var tut := Tutorial.new()
	tut.mode = Tutorial.Mode.FULL if full else Tutorial.Mode.ARROWS
	tut.game = self
	tut.player = player
	tut.stage = stage
	tut.obstacles = obstacles
	tut.collectibles = collectibles
	add_child(tut)
	_tut = tut


var _tut: Tutorial
var _hint_seq := 0


## 2.0: первая встреча с механикой за всю игру — обучение в замедлении (MechanicIntro).
## Уже знакомые механики подсказок не показывают (раньше подсказка была в каждом забеге).
var _intro: MechanicIntro


func _on_mech_seen(kind: String, text: String, c: Color, node: Node2D) -> void:
	if not MechanicIntro.wanted(kind):
		return
	if _autoplay:
		print("QA: MECH-Q %s t=%.2f run=%s y=%d ny=%d" % [kind, Time.get_ticks_msec() / 1000.0, _running, player.global_position.y, node.global_position.y if node else 0])
	_mech_q.append({"kind": kind, "text": text, "c": c, "ref": weakref(node) if node != null else null})
	if not _mech_pumping:
		_mech_pump()


## Очередь знакомств с механиками: по одной карточке, первой — ближайший объект впереди.
var _mech_q: Array[Dictionary] = []
var _mech_pumping := false


func _mech_pump() -> void:
	_mech_pumping = true
	while not _mech_q.is_empty():
		# Ждём, пока говорит обучение или другая карточка, и пока не начался забег (отсчёт на старте)
		var waited := 0.0
		while (is_instance_valid(_tut) and _tut.talking()) or (is_instance_valid(_intro) and _intro.talking()) \
				or (not _running and waited < 6.0):
			if not is_inside_tree() or _leaving:   # аудит: игрок ушёл со сцены — очередь больше не нужна
				_mech_pumping = false
				return
			await get_tree().create_timer(0.25, false).timeout
			waited += 0.25
		if not is_inside_tree() or _leaving or not _running or not player.alive:
			break
		# Ближайший впереди объект; без объекта (зоны без узла) — по порядку
		var best := 0
		var best_d := INF
		for i in _mech_q.size():
			var r: WeakRef = _mech_q[i]["ref"]
			var n: Node2D = r.get_ref() as Node2D if r else null
			var d := player.global_position.y - n.global_position.y if n and n.is_inside_tree() else 0.0
			if d < best_d:
				best_d = d
				best = i
		var it: Dictionary = _mech_q.pop_at(best)
		var kind: String = it["kind"]
		if not MechanicIntro.wanted(kind):
			continue
		var ref: WeakRef = it["ref"]
		var tgt: Node2D = null
		if ref != null:
			tgt = ref.get_ref() as Node2D
			if tgt == null or not tgt.is_inside_tree():
				continue
		var dist := player.global_position.y - tgt.global_position.y if tgt else INF
		# Объект уже позади — не объясняем (покажем при следующей встрече)
		if dist < -40.0:
			if _autoplay:
				print("QA: INTRO-SKIP %s (позади)" % kind)
			continue
		# Объект уже рядом — короткая плашка, без замедления
		if dist < MechanicIntro.CLOSE_PX + 80.0:
			MechanicIntro.mark_seen(kind)
			hud.tip(it["text"], it["c"])
			if _autoplay:
				print("QA: INTRO-TIP %s dist=%d" % [kind, dist])
			continue
		var mi := MechanicIntro.new()
		mi.game = self
		mi.player = player
		mi.stage = stage
		mi.target = tgt
		mi.kind = kind
		mi.text = it["text"]
		mi.color = it["c"]
		add_child(mi)
		_intro = mi
	_mech_pumping = false


## Подсказка мира при первой встрече (старый вариант, сейчас не подключён). Пока обучение говорит, она ждёт (показывается последняя).
func _on_world_hint(text: String, c: Color) -> void:
	_hint_seq += 1
	var seq := _hint_seq
	while is_instance_valid(_tut) and _tut.talking():
		if not is_inside_tree():
			return
		await get_tree().create_timer(0.25, false).timeout
		if seq != _hint_seq:
			return
	if _running and player.alive:
		hud.tip(text, c)


func _connect_hud() -> void:
	hud.pause_requested.connect(_pause)
	hud.resume_requested.connect(_resume)
	hud.restart_requested.connect(_restart)
	hud.next_requested.connect(_next)
	hud.home_requested.connect(_home)
	hud.share_requested.connect(_share)


func _connect_game() -> void:
	player.polarity_changed.connect(_on_polarity_changed)
	player.died.connect(_on_player_died)
	player.reached_finish.connect(_on_finished)
	player.damaged.connect(_on_damaged)
	player.landed.connect(func(impact: float) -> void: camera.shake(0.12 + 0.2 * impact))
	var hs := player.health
	hs.hp_changed.connect(func(hp: int, mx: int) -> void: hud.set_hp(hp, mx))
	hs.healed.connect(func(hp: int) -> void: hud.heal_fx(hp))
	hs.shield_changed.connect(func(on: bool) -> void: hud.set_shield(on))
	hs.shield_broken.connect(_on_shield_broken)
	hs.phase_changed.connect(powerups.on_phase_changed)
	hs.phase_used.connect(_on_phase_used)

	collectibles.picked.connect(_on_picked)
	collectibles.chain_done.connect(_on_chain_done)
	collectibles.powerup_picked.connect(_on_powerup_picked)
	collectibles.orbs_changed.connect(func(bank: int) -> void: hud.set_orbs(bank))
	powerups.activated.connect(_on_bonus_started)
	powerups.ended.connect(_on_bonus_ended)
	powerups.message.connect(func(text: String, c: Color) -> void:
		hud.popup(text, c, _screen(player.global_position) + Vector2(0, -110), 36))
	combo.combo_changed.connect(_on_combo_changed)
	combo.score_changed.connect(func(s: int) -> void: hud.set_score(s))
	combo.popup.connect(func(text: String, c: Color, at: Vector2) -> void:
		hud.popup(text, c, _screen(at if at != Vector2.INF else player.global_position) + Vector2(0, -60)))
	obstacles.near_miss.connect(func(_src: Node, at: Vector2) -> void: combo.add("near_miss", at))
	events.started.connect(_on_event_started)
	events.finished.connect(func(_type: String) -> void: stage.set_event(not events.active_types().is_empty()))
	combo.tier_up.connect(_on_tier_up)
	world.mechanic.connect(_on_mechanic)
	world.first_seen.connect(_on_mech_seen)
	for g in get_tree().get_nodes_in_group(&"obstacles"):
		_hook_gate(g)


func _hook_gate(g: Node) -> void:
	if g is EnergyGate:
		(g as EnergyGate).opened.connect(func() -> void:
			hud.popup(Loc.t("POP_GATE_OPEN"), Color("b45cff"), _screen(player.global_position) + Vector2(0, -140), 34))


## Точка трассы → экран (для HUD).
func _screen(p: Vector2) -> Vector2:
	if Stage3D.current:
		return stage.screen_pos(p)
	return get_viewport().get_canvas_transform() * p


func _physics_process(delta: float) -> void:
	if not _running or get_tree().paused:
		return
	_time += delta
	if _mode == "endless":
		_update_endless()
	else:
		hud.set_progress((player.global_position - _start).dot(player.forward_dir) / _track_length)
	if _mode == "daily" and Engine.get_physics_frames() % 15 == 0:
		_update_daily_goal()
	if Engine.get_physics_frames() % 10 == 0:
		_update_music()
	# Тихий гул скорости и далёкие звуки мира
	var fast := clampf(inverse_lerp(Stage3D.SPEED_SLOW, Stage3D.SPEED_FAST, player.forward_speed * player.speed_mult), 0.0, 1.3)
	AudioManager.set_wind(0.04 + 0.09 * fast if player.alive else 0.0, fast * 0.7)
	AudioManager.world_life(delta)
	hud.update_bonus_timers(powerups)
	hud.combo_window = combo.window
	var inv := player.field_invert or player.zone_invert
	if inv != _inverted:
		_inverted = inv
		hud.set_inverted(_inverted)
	_update_status()
	_update_clean(delta)
	_precise_cd = maxf(0.0, _precise_cd - delta)
	if not _precise.is_empty():
		_precise["t"] = float(_precise["t"]) - delta
		if player.health.hits_taken != int(_precise["hits"]):
			_precise = {}
		elif float(_precise["t"]) <= 0.0:
			combo.add("precise", player.global_position)
			_precise = {}


# --- v8: бесконечный забег и задание дня ----------------------------------------------

func _update_endless() -> void:
	var d := (player.global_position - _start).dot(player.forward_dir)
	player.forward_speed = RunModes.endless_speed(d)
	if _ext_step > 0 or level.length - d < ENDLESS_AHEAD:
		_extend_endless(d)
	var m := RunModes.meters(d)
	hud.set_distance(m)
	if _endless_best > 0 and m > _endless_best and not _endless_record_shown:
		_endless_record_shown = true
		hud.endless_record()
		if player.view:
			player.view.on_record()
		AudioManager.play("star", -4.0, 1.2)
	if _endless_goal > 0 and m >= _endless_goal and _autoplay:
		_endless_goal = 0
		print("AUTOPLAY: ENDLESS GOAL m=%d time=%.2f hp=%d blocks=%d speed=%.0f nodes=%d items=%d extend_worst=%.1fms steps_us=%s" % [m, _time,
				player.health.hp, _gen.n, player.forward_speed, get_tree().get_node_count(), collectibles.item_count(),
				_ext_worst_us / 1000.0, _ext_us])
		print("AUTOPLAY: PERF ", _bot.call("perf_line") if _bot else "")
		if _qa_quit:
			GameManager.quit(0)


## Достроить блок впереди и убрать пройденное позади (узлы, предметы, пол и декор).
var _ext_worst_us := 0
var _ext_step := 0
var _ext_d := 0.0
var _ext_us := [0, 0, 0, 0]


## Достройка разбита на три кадра (блок → уборка позади → пол и декор), чтобы на телефоне
## не было рывка: каждый шаг — несколько миллисекунд.
func _extend_endless(d: float) -> void:
	if _ext_step == 0:
		_ext_step = 1
		_ext_d = d
	var t0 := Time.get_ticks_usec()
	match _ext_step:
		1:
			var first := level.get_child_count()
			var evs := level.append_blocks([_gen.next()])
			if not evs.is_empty():
				events.append(evs)
			for i in range(first, level.get_child_count()):
				_hook_gate(level.get_child(i))
		2:
			level.prune_behind(_ext_d - ENDLESS_KEEP)
			collectibles.prune_behind(player.global_position.y + 900.0)
			collectibles.finalize()
		3:
			stage.extend_track(player.global_position.y + ENDLESS_KEEP, _start.y - level.length)
	var dt := Time.get_ticks_usec() - t0
	_ext_us[_ext_step] = maxi(int(_ext_us[_ext_step]), dt)
	_ext_worst_us = maxi(_ext_worst_us, dt)
	_ext_step = 0 if _ext_step >= 3 else _ext_step + 1


## Задание дня: прогресс цели под полосой прогресса.
func _update_daily_goal() -> void:
	var res := _stats()
	var g := RunModes.goal_progress(_daily, res)
	var ok := RunModes.goal_met(_daily, res)
	var text := RunModes.goal_text(_daily)
	match str(_daily.get("goal", "")):
		"nohit":
			text = Loc.t("GOALHUD_NOHIT" if g.x == 0 else "GOALHUD_NOHIT_FAIL")
		"coins":
			text = Loc.t("GOALHUD_COINS", {"a": g.x, "b": g.y})
		"combo":
			text = Loc.t("GOALHUD_COMBO", {"a": mini(g.x, g.y), "b": g.y})
		"near":
			text = Loc.t("GOALHUD_NEAR", {"a": mini(g.x, g.y), "b": g.y})
		"chains":
			text = Loc.t("GOALHUD_CHAINS", {"a": mini(g.x, g.y), "b": g.y})
	hud.set_goal(text, ok and str(_daily.get("goal", "")) != "nohit" and str(_daily.get("goal", "")) != "coins")


## Динамическая музыка: слой «напряжения» растёт с комбо и во время события мира,
## на последнем сердце музыка глохнет (фильтр), чтобы опасность была слышна.
func _update_music() -> void:
	var k: float = [0.0, 0.35, 0.6, 1.0][combo.level()]
	if not events.active_types().is_empty():
		k = maxf(k, 0.85)
	AudioManager.set_event(not events.active_types().is_empty())
	AudioManager.set_intensity(k)
	stage.set_combo([0.0, 0.35, 0.6, 1.0][combo.level()])
	AudioManager.set_danger(player.health.hp == 1 and player.health.max_hp > 1)


## Строка состояния: объявления событий, зоны гравитации/времени, конвейер.
func _update_status() -> void:
	var text := ""
	var c := Color("29ffd1")
	for z in get_tree().get_nodes_in_group(&"ball_mods"):
		if z is GravityZone and z.inside:
			var nx: String = z.upcoming(z.t)
			if nx != "":
				text = Loc.t("STATUS_NEXT", {"what": Loc.t({"left": "STATUS_LEFT", "right": "STATUS_RIGHT", "zero": "STATUS_ZERO_G", "invert": "STATUS_INVERT"}.get(nx, nx))})
				c = GravityZone.COLORS.get(nx, c)
	if text == "" and events.status_text != "":
		text = events.status_text
		c = events.status_color
	if text != "" and fmod(_time, 0.4) > 0.28:
		text = " "      # мигание объявления (пробел — та же строка, без перестройки HUD)
	elif text == "":
		if player.zone_magnet < 0.9:
			text = Loc.t("STATUS_ZERO_G")
			c = Color("9fd8ff")
		elif player.zone_force < -1.0:
			text = Loc.t("STATUS_GRAV_LEFT")
		elif player.zone_force > 1.0:
			text = Loc.t("STATUS_GRAV_RIGHT")
		elif player.zone_fwd > 1.05:
			text = Loc.t("STATUS_CONV_FAST")
			c = Color("f7c613")
		elif player.zone_fwd < 0.95:
			text = Loc.t("STATUS_CONV_SLOW")
			c = Color("ff8a5b")
		elif Obstacle.zone_scale < 1.0:
			text = Loc.t("STATUS_TIME_SLOWED")
			c = Color("f3e6c4")
	hud.set_status(text, c)


func _on_polarity_changed(p: int) -> void:
	hud.set_pole(p)
	hud.hide_hint()
	if player.last_switch_forced:
		return
	# «Точное переключение»: прямо по курсу была опасность, и шар ушёл от неё
	if _precise_cd <= 0.0 and _precise.is_empty() and obstacles.lane_danger(player.global_position,
			player.forward_dir, player.forward_speed * player.speed_mult, precise_horizon, player.radius):
		_precise = {"t": precise_horizon + 0.1, "hits": player.health.hits_taken}
		_precise_cd = 1.0


func _on_damaged(hp: int, reason: String) -> void:
	if _autoplay:
		print("AUTOPLAY: HIT %s hp=%d at %s t=%.2f" % [reason, hp, player.global_position.round(), _time])
	hud.damage_flash()
	camera.shake(0.4)
	camera.push(-player.side_velocity(), 1.0)   # шар уже отброшен от препятствия: удар с другой стороны
	combo.break_combo()
	_precise = {}
	_clean_t = 0.0
	_clean_n = 0
	hud.popup(Loc.t("POP_HIT"), Color("ff3b5c"), _screen(player.global_position) + Vector2(0, -80), 38)
	if world.comic_words():
		hud.crash_panel()


func _on_shield_broken() -> void:
	if _autoplay:
		print("AUTOPLAY: SHIELD BROKEN at %s" % player.global_position.round())
	if player.view:
		player.view.shield_break()
	hud.white_flash(0.35)
	camera.shake(0.4)
	hud.popup(Loc.t("POP_SHIELD_SAVED"), Color("5ad7ff"), _screen(player.global_position) + Vector2(0, -90), 34)


func _on_phase_used() -> void:
	hud.popup(Loc.t("POP_PHASE"), Color("d9b3ff"), _screen(player.global_position) + Vector2(0, -90), 34)


## Отложенный вызов, который живёт не дольше сцены уровня (таймер дерева пережил бы
## «Заново» и вызвал функцию уже удалённой игры) и стоит на паузе.
func _later(sec: float, fn: Callable) -> void:
	var tw := create_tween()
	tw.set_pause_mode(Tween.TWEEN_PAUSE_STOP)
	tw.tween_interval(sec)
	tw.tween_callback(fn)


func _on_picked(kind: String, value: int, at: Vector2) -> void:
	combo.add(kind, at, value)
	hud.fly_to_counter(_screen(at), kind)
	if kind == "coin":
		_later(0.45, func() -> void: hud.bump_coins(collectibles.coins))


## v8 риск и награда: цепочка монет собрана целиком.
func _on_chain_done(count: int, bonus: int, at: Vector2) -> void:
	combo.add("coin_chain", at, count)
	hud.popup(Loc.t("POP_CHAIN", {"n": count, "b": bonus}), Color("ffd23f"), _screen(at) + Vector2(0, -100), 40)
	_later(0.3, func() -> void: hud.bump_coins(collectibles.coins))


## v8: серия без ошибок — каждые CLEAN_STEP секунд без урона растущий бонус очков и монет.
const CLEAN_STEP := 10.0
var _clean_t := 0.0
var _clean_n := 0
var best_clean := 0.0


func _update_clean(delta: float) -> void:
	_clean_t += delta
	best_clean = maxf(best_clean, _clean_t)
	if _clean_t >= CLEAN_STEP * (_clean_n + 1):
		_clean_n += 1
		var pts := 100 * _clean_n
		var coins_bonus := 2 * _clean_n
		combo.add_score(pts)
		collectibles.award_coins(coins_bonus, player.global_position)
		hud.popup(Loc.t("POP_CLEAN", {"n": int(CLEAN_STEP * _clean_n), "b": pts}), Color("7dffb2"),
				_screen(player.global_position) + Vector2(0, -150), 36)


## Первая встреча с бонусом: короткое пояснение, что он делает (один раз на сохранение).
func _on_powerup_picked(kind: String, at: Vector2) -> void:
	combo.add("powerup", at)
	powerups.activate(kind)
	var seen: Array = SaveManager.data.get("bonus_seen", [])
	if kind not in seen and kind in PowerUpManager.KINDS:
		seen.append(kind)
		SaveManager.data["bonus_seen"] = seen
		hud.tip(Loc.t("PUTIP_" + kind), CollectibleManager.powerup_color(stage.theme, kind) if Stage3D.current else Color.WHITE)


func _on_bonus_started(kind: String, duration: float) -> void:
	var c := CollectibleManager.powerup_color(stage.theme, kind) if Stage3D.current else Color.WHITE
	hud.bonus_started(kind, duration, c)
	_update_tint()


func _on_bonus_ended(kind: String) -> void:
	hud.bonus_ended(kind)
	_update_tint()


func _update_tint() -> void:
	if powerups.is_active("slowmo"):
		hud.set_tint(Color(0.3, 0.45, 1.0, 0.12))
	elif powerups.is_active("phase"):
		hud.set_tint(Color(0.7, 0.35, 1.0, 0.1))
	else:
		hud.set_tint(Color(0, 0, 0, 0))


func _on_combo_changed(count: int, mult: int) -> void:
	hud.set_combo(count, mult)
	if player.view:
		player.view.combo_level = combo.level()


## Механика мира сработала в пользу игрока: очки, комбо, комикс-слово.
func _on_mechanic(kind: String, at: Vector2) -> void:
	combo.add(kind, at)
	if kind == "gate_pass" and player.view:
		player.view.on_gate()
	var sp := _screen(at) + Vector2(0, -120)
	# Комикс-слова встают у края экрана на высоте шара и ниже: трасса впереди остаётся открытой
	if world.comic_words():
		var w := world.word_for(kind)
		if w != "":
			hud.comic(w, _comic_side(40.0), Color("ffe14d") if kind != "gate_pass" else Color("29ffd1"), 34)
		return
	match kind:
		"portal":
			hud.popup(Loc.t("POP_TELEPORT"), Color("5ad7ff"), sp, 34)
		"wall_break":
			hud.popup(Loc.t("POP_WALL_BREAK", {"n": ComboManager.POINTS["wall_break"]}), Color("f7c613"), sp, 34)
		"smash":
			hud.popup("+%d" % ComboManager.POINTS["smash"], Color("ffe14d"), sp, 30)
		"gate_pass":
			hud.popup(Loc.t("POP_RIGHT_COLOR"), Color("29ffd1"), sp, 32)


## Место для комикс-слова: край экрана напротив шара.
func _comic_side(down: float) -> Vector2:
	var w := get_viewport().get_visible_rect().size.x
	var sp := _screen(player.global_position)
	return Vector2(0.0 if sp.x > w * 0.5 else w, sp.y + down)


func _on_tier_up(mult: int, _at: Vector2) -> void:
	if not world.comic_words():
		return
	var w := world.word_for_tier(mult)
	if w == "":
		return
	hud.comic(w, _comic_side(170.0), Color("ff5fa2") if mult >= 7 else Color("ffe14d"), 44 if mult >= 7 else 38, 0.5)
	if mult >= 7:
		hud.halftone_flash(Color("ffe14d") if mult < 10 else Color.WHITE)
		camera.shake(0.3)


func _on_event_started(_type: String, title: String, c: Color) -> void:
	hud.banner(title, c, 1.4)
	if _autoplay:
		print("AUTOPLAY: EVENT %s t=%.2f" % [_type, _time])
	stage.set_event(true)
	camera.shake(0.25)


# --- Конец забега --------------------------------------------------------------------

func _stats() -> Dictionary:
	return {
		"progress": clampf((player.global_position - _start).dot(player.forward_dir) / _track_length, 0.0, 1.0),
		"score": combo.score,
		"coins": collectibles.coins,
		"orbs": collectibles.orbs,
		"crystals": collectibles.crystals,
		"hp_lost": player.health.hp_lost,
		"max_combo": combo.max_combo,
		"switches": player.switch_count,
		"near_misses": combo.near_misses,
		"precise": combo.precise_switches,
		"time": _time,
		"chains": collectibles.chains_done,
		"coins_total": collectibles.coins_total,
		"coins_picked": collectibles.coins_total - collectibles.count_alive("coin"),
		"meters": RunModes.meters((player.global_position - _start).dot(player.forward_dir)),
	}


func _on_player_died(reason: String) -> void:
	if _ended:
		return
	_running = false
	_ended = true
	powerups.stop_all()
	_update_tint()
	GameManager.on_player_died(reason)
	SaveManager.record_attempt(true, _stats())
	Analytics.track("level_fail", {"level_id": GameManager.current_level_id, "mode": _mode, "reason": reason,
			"progress_pct": int(float(_stats().get("progress", 0.0)) * 100.0)})
	camera.shake(1.0)
	hud.damage_flash()
	AudioManager.duck_music(true)
	AudioManager.set_intensity(0.0)
	AudioManager.set_event(false)
	AudioManager.set_danger(false)
	_result = _stats()
	if _mode == "endless":
		_result["committed"] = SaveManager.commit_endless(GameManager.run_token, TrackStyles.current().id, _result)
	elif _mode == "daily":
		_daily_result(_result, false)
	if _autoplay and _mode == "endless":
		print("AUTOPLAY: ENDLESS DIED blocks=%d nodes=%d items=%d extend_worst=%.1fms bonus=%s record=%s" % [_gen.n,
				get_tree().get_node_count(), collectibles.item_count(), _ext_worst_us / 1000.0, _result.get("bonus_coins"), _result.get("record")])
	if _autoplay and "--audio-audit" in OS.get_cmdline_user_args():
		print(AudioManager.audit_report())
	if _autoplay:
		print("AUTOPLAY: DIED reason=%s pos=%s time=%.2f switches=%d hp_lost=%d progress=%.2f meters=%d" % [
			reason, player.global_position, _time, player.switch_count, player.health.hp_lost, float(_result["progress"]),
			int(_result["meters"])])
		if "--bench" in OS.get_cmdline_user_args():
			print("PERFX: ", PerfProbe.report_line())
			PerfProbe.show_bench_result()
		if _qa_quit:
			GameManager.quit(1)
			return
	# Короткое замедление — поражение читается, а не просто «мигает»
	Engine.time_scale = death_slowmo
	await get_tree().create_timer(0.4, true, false, true).timeout
	# Headless QA has no rendered frame to capture.
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		_snap = ShareCard.grab(get_viewport())   # кадр поражения — для картинки «Поделиться»
	Engine.time_scale = 1.0
	AudioManager.play("game_over", -2.0)
	await get_tree().create_timer(0.35, true, false, true).timeout
	if _mode == "endless":
		hud.show_endless_over(reason, _result)
	else:
		hud.show_game_over(reason, _result, false)
	_qa_share()


func _on_finished() -> void:
	if _ended:
		return
	_running = false
	_ended = true
	powerups.stop_all()
	_update_tint()
	var res := _stats()
	var hp := player.health.hp
	var perfect := player.health.hp_lost == 0
	res["perfect"] = perfect
	res["stars"] = 3 if perfect else (2 if player.health.hp_lost == 1 else 1)
	var bonus := finish_score + hp * hp_score + (perfect_score if perfect else 0)
	combo.add_score(bonus)
	res["score"] = combo.score
	res["coins"] = collectibles.coins + (perfect_coins if perfect else 0)
	res["progress"] = 1.0
	_result = res
	GameManager.on_level_finished()
	Analytics.track("level_complete", {"level_id": GameManager.current_level_id, "mode": _mode,
			"stars": res["stars"], "time_s": int(res.get("time", 0.0)), "coins": res["coins"]})
	SaveManager.record_attempt(false, res)
	if _mode == "daily":
		_daily_result(res, true)
		res["committed"] = SaveManager.commit_daily(GameManager.run_token, res, bool(res["goal_ok"]))
	else:
		res["committed"] = SaveManager.commit_run(GameManager.run_token, GameManager.current_level_id, res)
	hud.set_progress(1.0)
	camera.shake(0.4)
	if perfect:
		hud.banner(Loc.t("WIN_PERFECT"), Color("29ffd1"), 1.2)
	AudioManager.victory_sting(perfect)
	if _autoplay:
		print("AUTOPLAY: FINISHED time=%.2f switches=%d hp=%d hp_lost=%d coins=%d/%d orbs=%d crystals=%d score=%d max_combo=%d near=%d precise=%d stars=%d committed=%s" % [
			_time, player.switch_count, hp, player.health.hp_lost, collectibles.coins, collectibles.coins_total,
			collectibles.orbs, collectibles.crystals, combo.score, combo.max_combo, combo.near_misses,
			combo.precise_switches, res["stars"], res["committed"]])
		print("AUTOPLAY: PERF ", _bot.call("perf_line"))
		if "--perf" in OS.get_cmdline_user_args() or "--bench" in OS.get_cmdline_user_args():
			print("PERFX: ", PerfProbe.report_line())
		if "--audio-audit" in OS.get_cmdline_user_args():
			print(AudioManager.audit_report())
		if "--bench" in OS.get_cmdline_user_args():
			PerfProbe.show_bench_result()
		if _qa_quit:
			GameManager.quit(0)
			return
	# Headless QA has no rendered frame to capture.
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		_snap = ShareCard.grab(get_viewport())   # кадр финиша — для картинки «Поделиться»
	await get_tree().create_timer(1.1, true, false, true).timeout
	hud.show_victory(res, GameManager.has_next_level())
	_qa_share()


## Итоги задания дня: выполнена ли цель (для экрана итогов и награды).
func _daily_result(res: Dictionary, finished: bool) -> void:
	res["daily"] = true
	res["goal_text"] = RunModes.goal_text(_daily)
	# Цель засчитывается только на финише; поражение показывает, что было нужно
	res["goal_ok"] = finished and RunModes.goal_met(_daily, res)
	if _autoplay:
		print("AUTOPLAY: DAILY style=%s goal=%s ok=%s progress=%s" % [_daily.get("style", ""), _daily.get("goal", ""),
				res["goal_ok"], RunModes.goal_progress(_daily, res)])


func _qa_share() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--qa-share="):
			await get_tree().create_timer(0.3, true, false, true).timeout
			await _share()
			if not "--qa-share-stay" in OS.get_cmdline_user_args():
				GameManager.quit(0)


## «Поделиться»: картинка с итогом (ShareCard) — меню «Поделиться» в браузере или файл.
func _share() -> void:
	var r := _result
	var st := TrackStyles.current()
	var info := {"world": st.title, "url": ShareCard.game_url()}
	var text := ""
	match _mode:
		"endless":
			info["line"] = Loc.t("ENDLESS_NAME")
			info["big"] = Loc.t("HUD_METERS", {"n": int(r.get("meters", 0))})
			info["big_label"] = Loc.t("SHARE_COVERED")
			info["badge"] = Loc.t("HUD_NEW_RECORD") if bool(r.get("record", false)) else ""
			text = Loc.t("SHARE_TEXT_ENDLESS", {"n": int(r.get("meters", 0)), "world": st.title})
		"daily":
			info["line"] = Loc.t("DAILY_NAME") + " " + RunModes.date_key()
			info["big"] = str(r.get("score", 0))
			info["big_label"] = Loc.t("SHARE_POINTS")
			info["stars"] = int(r.get("stars", 0))
			info["badge"] = Loc.t("SHARE_GOAL_OK") if bool(r.get("goal_ok", false)) else ""
			text = Loc.t("SHARE_TEXT_DAILY", {"n": int(r.get("score", 0))})
		_:
			info["line"] = Loc.t("LVL_LINE", {"n": GameManager.level_index + 1, "title": GameManager.current_level_title})
			info["big"] = str(r.get("score", 0))
			info["big_label"] = Loc.t("SHARE_POINTS")
			if r.has("stars"):
				info["stars"] = int(r["stars"])
			info["badge"] = Loc.t("WIN_PERFECT") if bool(r.get("perfect", false)) else ""
			text = Loc.t("SHARE_TEXT_LEVEL", {"n": int(r.get("score", 0)), "title": GameManager.current_level_title})
	info["stats"] = [[Loc.t("STAT_MAX_COMBO"), r.get("max_combo", 0)], [Loc.t("STAT_COINS"), r.get("coins", 0)],
			[Loc.t("STAT_TIME"), Loc.t("HUD_SECONDS", {"n": "%.0f" % float(r.get("time", 0.0))})]]
	var img: Image = await ShareCard.render(hud, info, _snap)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--qa-share="):   # QA: сохранить карточку и не открывать папку
			img.save_png(a.trim_prefix("--qa-share="))
			print("AUTOPLAY: SHARE CARD %dx%d" % [img.get_width(), img.get_height()])
			return
	var where := ShareCard.share(img, text)
	if where != "shared":
		hud.tip(Loc.t("SHARE_SAVED", {"file": where.get_file()}), Color("29ffd1"))
	if _autoplay:
		print("AUTOPLAY: SHARE %s %dx%d" % [where, img.get_width(), img.get_height()])


# --- Пауза и переходы -----------------------------------------------------------------

func _pause() -> void:
	if not _running or _ended or _leaving or get_tree().paused:
		return
	GameManager.set_paused(true)
	AudioManager.duck_music(true)
	AudioManager.play("pause", -4.0, 1.0, 0.0)
	hud.show_pause()


func _resume() -> void:
	if not get_tree().paused:
		return
	hud.close_overlay()
	GameManager.set_paused(false)
	AudioManager.duck_music(false)
	AudioManager.play("resume", -4.0, 1.0, 0.0)


## Уход с уровня уже начат («Заново», «Дальше», «Меню»): повторные и одновременные нажатия
## игнорируются. Раньше двойное нажатие «Следующий уровень» перескакивало через уровень.
var _leaving := false


func _leave(action: Callable) -> void:
	if _leaving:
		return
	_leaving = true
	hud.lock_buttons()
	await hud.fade_out(0.2).finished
	action.call()


func _restart() -> void:
	_leave(GameManager.restart)


func _next() -> void:
	_leave(GameManager.next_level)


func _home() -> void:
	_leave(func() -> void:
		if _mode == "daily":
			GameManager.go_to_menu()
		else:
			GameManager.open_level_select(GameManager.style_id))


func _notification(what: int) -> void:
	# Свернули приложение — ставим паузу, чтобы шар не разбился «вслепую»
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_APPLICATION_PAUSED:
		if not _autoplay:
			_pause()
	elif what == NOTIFICATION_WM_GO_BACK_REQUEST:
		_back()


func _back() -> void:
	if _leaving:
		return
	if get_tree().paused:
		_resume()
	elif _running:
		_pause()
	else:
		_home()


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	if not _running and not _ended:   # уровень ещё собирается под экраном загрузки
		return
	match (event as InputEventKey).keycode:
		KEY_ESCAPE, KEY_P:
			_back()
		KEY_R:
			# Быстрый рестарт для тестов на ПК
			_restart()
