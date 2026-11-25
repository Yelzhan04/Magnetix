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


func _ready() -> void:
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
	if not level.load_level(GameManager.current_level_path):
		player.alive = false
		player.visible = false
		hud.show_game_over("Не удалось загрузить уровень", {}, false)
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
	_track_length = maxf(1.0, (level.finish.position - _start).dot(player.forward_dir))
	events.setup(level.events, _start.y)
	collectibles.finalize()

	camera.target = player
	camera.snap()
	stage.cam2d = camera
	stage.build_track(_start.y, level.finish.position.y)
	stage.attach_player(player, Skins.by_id(SaveManager.current_skin()))
	player.view.appear()
	stage.warmup()
	AudioManager.duck_music(false)
	AudioManager.set_intensity(0.0)
	AudioManager.set_danger(false)
	AudioManager.play("respawn", -8.0)

	_connect_game()
	var title := str(level.data.get("title", GameManager.current_level_title))
	hud.set_level(GameManager.level_index + 1, title)
	hud.set_hp(player.health.hp, player.health.max_hp, false)
	hud.set_pole(player.pole, true)
	hud.set_coins(0)
	hud.set_orbs(0)
	hud.set_score(0)
	_running = true

	if _autoplay:
		var bot := preload("res://scripts/core/AutoPilot.gd").new()
		bot.player = player
		bot.obstacles = obstacles
		bot.events = events
		bot.process_mode = Node.PROCESS_MODE_ALWAYS
		add_child(bot)
		_bot = bot


func _connect_hud() -> void:
	hud.pause_requested.connect(_pause)
	hud.resume_requested.connect(_resume)
	hud.restart_requested.connect(_restart)
	hud.next_requested.connect(_next)
	hud.home_requested.connect(_home)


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
	combo.tier_up.connect(_on_tier_up)
	world.mechanic.connect(_on_mechanic)
	world.hint.connect(func(text: String, c: Color) -> void: hud.tip(text, c))
	for g in get_tree().get_nodes_in_group(&"obstacles"):
		if g is EnergyGate:
			(g as EnergyGate).opened.connect(func() -> void:
				hud.popup("ВОРОТА ОТКРЫТЫ", Color("b45cff"), _screen(player.global_position) + Vector2(0, -140), 34))


## Точка трассы → экран (для HUD).
func _screen(p: Vector2) -> Vector2:
	if Stage3D.current:
		return stage.screen_pos(p)
	return get_viewport().get_canvas_transform() * p


func _physics_process(delta: float) -> void:
	if not _running or get_tree().paused:
		return
	_time += delta
	hud.set_progress((player.global_position - _start).dot(player.forward_dir) / _track_length)
	if Engine.get_physics_frames() % 10 == 0:
		_update_music()
	hud.update_bonus_timers(powerups)
	hud.combo_window = combo.window
	var inv := player.field_invert or player.zone_invert
	if inv != _inverted:
		_inverted = inv
		hud.set_inverted(_inverted)
	_update_status()
	_precise_cd = maxf(0.0, _precise_cd - delta)
	if not _precise.is_empty():
		_precise["t"] = float(_precise["t"]) - delta
		if player.health.hits_taken != int(_precise["hits"]):
			_precise = {}
		elif float(_precise["t"]) <= 0.0:
			combo.add("precise", player.global_position)
			_precise = {}


## Динамическая музыка: слой «напряжения» растёт с комбо и во время события мира,
## на последнем сердце музыка глохнет (фильтр), чтобы опасность была слышна.
func _update_music() -> void:
	var k: float = [0.0, 0.35, 0.6, 1.0][combo.level()]
	if not events.active_types().is_empty():
		k = maxf(k, 0.85)
	AudioManager.set_intensity(k)
	AudioManager.set_danger(player.health.hp == 1 and player.health.max_hp > 1)


## Строка состояния: объявления событий, зоны гравитации/времени, конвейер.
func _update_status() -> void:
	var text := ""
	var c := Color("29ffd1")
	for z in get_tree().get_nodes_in_group(&"ball_mods"):
		if z is GravityZone and z.inside:
			var nx: String = z.upcoming(z.t)
			if nx != "":
				text = "СМЕНА: " + {"left": "<< ВЛЕВО", "right": "ВПРАВО >>", "zero": "НЕВЕСОМОСТЬ", "invert": "ИНВЕРСИЯ"}.get(nx, nx)
				c = GravityZone.COLORS.get(nx, c)
	if text == "" and events.status_text != "":
		text = events.status_text
		c = events.status_color
	if text != "" and fmod(_time, 0.4) > 0.28:
		text = " "      # мигание объявления (пробел — та же строка, без перестройки HUD)
	elif text == "":
		if player.zone_magnet < 0.9:
			text = "НЕВЕСОМОСТЬ"
			c = Color("9fd8ff")
		elif player.zone_force < -1.0:
			text = "<< ГРАВИТАЦИЯ ВЛЕВО"
		elif player.zone_force > 1.0:
			text = "ГРАВИТАЦИЯ ВПРАВО >>"
		elif player.zone_fwd > 1.05:
			text = "КОНВЕЙЕР: БЫСТРЕЕ"
			c = Color("f7c613")
		elif player.zone_fwd < 0.95:
			text = "КОНВЕЙЕР: МЕДЛЕННЕЕ"
			c = Color("ff8a5b")
		elif Obstacle.zone_scale < 1.0:
			text = "ВРЕМЯ ЗАМЕДЛЕНО"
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
	camera.shake(0.55)
	combo.break_combo()
	_precise = {}
	hud.popup("-1 HP", Color("ff3b5c"), _screen(player.global_position) + Vector2(0, -80), 38)
	if world.comic_words():
		hud.crash_panel()


func _on_shield_broken() -> void:
	if _autoplay:
		print("AUTOPLAY: SHIELD BROKEN at %s" % player.global_position.round())
	if player.view:
		player.view.shield_break()
	hud.white_flash(0.35)
	camera.shake(0.4)
	hud.popup("ЩИТ СПАС!", Color("5ad7ff"), _screen(player.global_position) + Vector2(0, -90), 34)


func _on_phase_used() -> void:
	hud.popup("ФАЗА!", Color("d9b3ff"), _screen(player.global_position) + Vector2(0, -90), 34)


func _on_picked(kind: String, value: int, at: Vector2) -> void:
	combo.add(kind, at, value)
	hud.fly_to_counter(_screen(at), kind)
	if kind == "coin":
		get_tree().create_timer(0.45, false).timeout.connect(func() -> void: hud.bump_coins(collectibles.coins))


func _on_powerup_picked(kind: String, at: Vector2) -> void:
	combo.add("powerup", at)
	powerups.activate(kind)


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
	var sp := _screen(at) + Vector2(0, -120)
	if world.comic_words():
		var w := world.word_for(kind)
		if w != "":
			hud.comic(w, sp, Color("ffe14d") if kind != "gate_pass" else Color("29ffd1"))
		return
	match kind:
		"portal":
			hud.popup("ТЕЛЕПОРТ!", Color("5ad7ff"), sp, 34)
		"wall_break":
			hud.popup("ПРОБИЛ! +%d" % ComboManager.POINTS["wall_break"], Color("f7c613"), sp, 34)
		"smash":
			hud.popup("+%d" % ComboManager.POINTS["smash"], Color("ffe14d"), sp, 30)
		"gate_pass":
			hud.popup("ТОЧНО В ЦВЕТ!", Color("29ffd1"), sp, 32)


func _on_tier_up(mult: int, _at: Vector2) -> void:
	if not world.comic_words():
		return
	var w := world.word_for_tier(mult)
	if w == "":
		return
	var vs := get_viewport().get_visible_rect().size
	hud.comic(w, Vector2(vs.x * 0.5, 330.0), Color("ff5fa2") if mult >= 7 else Color("ffe14d"), 52 if mult >= 7 else 44, 0.5)
	if mult >= 7:
		hud.halftone_flash(Color("ffe14d") if mult < 10 else Color.WHITE)
		camera.shake(0.3)


func _on_event_started(_type: String, title: String, c: Color) -> void:
	hud.banner(title, c, 1.4)
	if _autoplay:
		print("AUTOPLAY: EVENT %s t=%.2f" % [_type, _time])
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
	camera.shake(1.0)
	hud.damage_flash()
	AudioManager.duck_music(true)
	AudioManager.set_intensity(0.0)
	AudioManager.set_danger(false)
	_result = _stats()
	if _autoplay:
		print("AUTOPLAY: DIED reason=%s pos=%s time=%.2f switches=%d hp_lost=%d progress=%.2f" % [
			reason, player.global_position, _time, player.switch_count, player.health.hp_lost, float(_result["progress"])])
		if _qa_quit:
			GameManager.quit(1)
			return
	# Короткое замедление — поражение читается, а не просто «мигает»
	Engine.time_scale = death_slowmo
	await get_tree().create_timer(0.4, true, false, true).timeout
	Engine.time_scale = 1.0
	AudioManager.play("game_over", -2.0)
	await get_tree().create_timer(0.35, true, false, true).timeout
	hud.show_game_over(reason, _result, false)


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
	SaveManager.record_attempt(false, res)
	res["committed"] = SaveManager.commit_run(GameManager.run_token, GameManager.current_level_id, res)
	hud.set_progress(1.0)
	camera.shake(0.4)
	if perfect:
		hud.banner("PERFECT RUN!", Color("29ffd1"), 1.2)
	AudioManager.victory_sting(perfect)
	if _autoplay:
		print("AUTOPLAY: FINISHED time=%.2f switches=%d hp=%d hp_lost=%d coins=%d/%d orbs=%d crystals=%d score=%d max_combo=%d near=%d precise=%d stars=%d committed=%s" % [
			_time, player.switch_count, hp, player.health.hp_lost, collectibles.coins, collectibles.coins_total,
			collectibles.orbs, collectibles.crystals, combo.score, combo.max_combo, combo.near_misses,
			combo.precise_switches, res["stars"], res["committed"]])
		print("AUTOPLAY: PERF ", _bot.call("perf_line"))
		if _qa_quit:
			GameManager.quit(0)
			return
	await get_tree().create_timer(1.1, true, false, true).timeout
	hud.show_victory(res, GameManager.has_next_level())


# --- Пауза и переходы -----------------------------------------------------------------

func _pause() -> void:
	if not _running or _ended or get_tree().paused:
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


func _restart() -> void:
	await hud.fade_out(0.2).finished
	GameManager.restart()


func _next() -> void:
	await hud.fade_out(0.2).finished
	GameManager.next_level()


func _home() -> void:
	await hud.fade_out(0.2).finished
	GameManager.open_level_select(GameManager.style_id)


func _notification(what: int) -> void:
	# Свернули приложение — ставим паузу, чтобы шар не разбился «вслепую»
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_APPLICATION_PAUSED:
		if not _autoplay:
			_pause()
	elif what == NOTIFICATION_WM_GO_BACK_REQUEST:
		_back()


func _back() -> void:
	if get_tree().paused:
		_resume()
	elif _running:
		_pause()
	else:
		_home()


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	match (event as InputEventKey).keycode:
		KEY_ESCAPE, KEY_P:
			_back()
		KEY_R:
			# Быстрый рестарт для тестов на ПК
			GameManager.restart()
