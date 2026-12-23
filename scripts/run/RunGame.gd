class_name RunGame
extends Node
## INFINITE RUN: сцена режима. Экран запуска с живым показом, забег, пауза, итоги и мгновенный
## рестарт — без смены сцены. Правила считает RunSim, картинку показывает RunStage.
##
## QA: `-- --infinite [--seed=N] [--infinite-bot] [--goal=м] [--stay] [--perf]` — забег автопилота.
## `--run-world=0..4` — с какого мира начать, `--event-at=м` — где начнётся первое редкое событие.

enum Mode { MENU, PLAY, HOLD, OVER }

const SUB_STEP := 1.0 / 60.0
const SWIPE := 34.0             # px экрана до срабатывания свайпа
const TAP := 22.0

var stage := RunStage.new()
var hud := RunHud.new()
var sim: RunSim
var bot: RunBot
var mode := Mode.MENU
var _menu: RunMenuPanel
var _best := 0
var _record_shown := false
var _world := -1
var _coin_run := 0
var _coin_t := 0.0
var _dead_t := 0.0
var _hold := 0.0
var _result := {}
var _continued := false      # забег продолжен за рекламу
var _continue_coins := 0     # монет на момент первого поражения
var _extra_done := false
var _turn_s := -99.0
var _press := Vector2.ZERO
var _pressed := false
var _swiped := false
var _tip := ""
var _auto := false              # забег ведёт автопилот (QA)
var _goal := INF
var _keep: Array[Resource] = [] # музыка и звуки пяти миров: на смене мира ничего не грузится с диска
var _ready_done := false
var _first_world := -1          # QA: мир первого забега
var _event_i := -1              # какое событие уже объявлено
var _mark := 0                  # сколько отметок по 500 м пройдено
var _stamp_t := 0.0
var weekly := false       # идёт испытание недели («ещё раз» остаётся в нём)
var _week := -1           # неделя, на которой начат забег


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	TrackStyles.set_current("classic")
	var args := OS.get_cmdline_user_args()
	_auto = "--infinite-bot" in args
	weekly = "--weekly" in args
	for a in args:
		if a.begins_with("--goal="):
			_goal = float(a.trim_prefix("--goal="))
		elif a.begins_with("--event-at="):
			RunDirector.event_at = float(a.trim_prefix("--event-at="))
		elif a.begins_with("--event="):
			RunDirector.event_only = int(a.trim_prefix("--event="))
		elif a.begins_with("--run-world="):
			_first_world = int(a.trim_prefix("--run-world="))
	Loading.set_progress(0.15, Loc.t("LOAD_TRACK"))
	add_child(stage)
	add_child(hud)
	hud.pause_pressed.connect(pause)
	hud.resume_pressed.connect(resume)
	hud.restart_pressed.connect(start)
	hud.menu_pressed.connect(leave)
	_new_sim(_seed(), 0)
	stage.setup(sim, Skins.by_id(SaveManager.current_skin()))
	for i in RunStage.KINDS.size():
		stage.prepare(i)
		_load_sounds(TrackStyles.IDS[i])
		Loading.set_progress(0.25 + 0.12 * i, Loc.t("LOAD_LIGHTS"))
		await get_tree().process_frame
		if not is_inside_tree():
			return
	Loading.set_progress(0.88, Loc.t("LOAD_SHADERS"))
	await stage.warmup()
	if not is_inside_tree():
		return
	Loc.bus.changed.connect(_on_language)
	_ready_done = true
	if _auto or "--infinite-start" in args:
		start()
	else:
		show_menu()
	await Loading.finish()


func _exit_tree() -> void:
	Engine.time_scale = 1.0
	AudioManager.set_tempo(1.0)
	AudioManager.set_intensity(0.0)
	AudioManager.set_event(false)
	AudioManager.duck_music(false)


func _seed() -> int:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--seed="):
			return int(a.trim_prefix("--seed="))
	return randi()


func _load_sounds(id: String) -> void:
	for path in ["res://assets/audio/music/music_%s.ogg", "res://assets/audio/music/drive_%s.ogg", "res://assets/audio/ambient/amb_%s.ogg"]:
		if ResourceLoader.exists(path % id):
			_keep.append(load(path % id))
	for e in AudioManager.LOCAL_EVENTS:
		var f := "res://assets/audio/districts/%s/%s.wav" % [id, e]
		if ResourceLoader.exists(f):
			_keep.append(load(f))


# --- Состояния ----------------------------------------------------------------------------------------

func _new_sim(seed_v: int, world: int, gen: int = RunDirector.GEN) -> void:
	RunPath.flat = Stage3D.reduce_motion
	sim = RunSim.new(seed_v, world, gen)
	sim.event.connect(_on_event)
	_world = -1
	_coin_run = 0
	_turn_s = -99.0


## Экран запуска: за ним бежит автопилот.
func show_menu() -> void:
	mode = Mode.MENU
	Engine.time_scale = 1.0
	hud.show_play(false)
	hud.close()
	_new_sim(randi(), randi() % RunStage.KINDS.size())
	stage.reset(sim)
	bot = RunBot.new(sim)
	if _menu and is_instance_valid(_menu):
		_menu.queue_free()
	_menu = RunMenuPanel.new()
	_menu.start_pressed.connect(func(for_week: bool) -> void:
		weekly = for_week
		start())
	_menu.back_pressed.connect(leave)
	hud.root.add_child(_menu)


## Новый забег: сразу, без загрузки. Незаконченный забег сначала засчитывается.
func start() -> void:
	if not _ready_done:
		return
	_commit()
	get_tree().paused = false
	Engine.time_scale = 1.0
	hud.close()
	if _menu and is_instance_valid(_menu):
		_menu.queue_free()
	_menu = null
	GameManager.start_level()
	_week = WeeklyRun.week() if weekly else -1
	var runs := int(SaveManager.infinite()["runs"])
	_best = int(SaveManager.infinite()["best_m"])
	_record_shown = false
	var world := runs % RunStage.KINDS.size() if _first_world < 0 else _first_world   # каждый забег начинается в новом мире
	var seed_v := _seed()
	var gen := RunDirector.GEN
	if weekly:   # испытание недели: одна трасса на всех
		seed_v = int(WeeklyRun.rules(_week)["seed"])
		world = int(WeeklyRun.rules(_week)["world"])
		gen = int(WeeklyRun.rules(_week)["gen"])
	_new_sim(seed_v, world, gen)
	Analytics.track("run_start", {"world": RunStage.KINDS[world], "weekly": weekly})
	bot = RunBot.new(sim) if _auto else null
	stage.reset(sim)
	stage.set_record(_best)
	_result = {}
	_continued = false
	_extra_done = false
	_dead_t = 0.0
	mode = Mode.PLAY
	PerfProbe.begin_run()
	AudioManager.duck_music(false)
	AudioManager.play("run_jump", -8.0)
	hud.show_play(true)
	hud.wipe()
	stage.ball.appear()
	_event_i = -1
	_mark = 0
	_tip = "swipe" if runs < 3 else ""
	if _tip != "":
		hud.tip(Loc.t("RUN_TIP_SWIPE"))


func pause() -> void:
	if mode != Mode.PLAY or not sim.alive or hud.is_open():
		return
	GameManager.set_paused(true)
	AudioManager.play("pause")
	AudioManager.duck_music(true)
	_pressed = false
	hud.show_pause()


## После паузы — короткий отсчёт: на скорости нельзя вернуться «с места».
func resume() -> void:
	if not get_tree().paused:
		return
	hud.close()
	GameManager.set_paused(false)
	AudioManager.play("resume")
	AudioManager.duck_music(false)
	mode = Mode.HOLD
	_hold = 1.35


func leave() -> void:
	if not is_inside_tree():   # второе нажатие подряд: меню уже открывается
		return
	_commit()
	get_tree().paused = false
	GameManager.go_to_menu()


## Засчитать забег: монеты в кошелёк, рекорды, статистика. Второй раз не сработает.
func _commit() -> void:
	if _continued:   # первая часть уже засчитана — добавить только новые монеты
		if not _extra_done and sim != null:
			_extra_done = true
			SaveManager.commit_continue(GameManager.run_token + "|c", sim.coins - _continue_coins)
			_result["coins"] = sim.coins
			_run_end()
		return
	if not _result.is_empty() or mode == Mode.MENU or sim == null or sim.distance() < 1.0:
		return
	_result = {"meters": int(sim.distance()), "score": int(sim.score), "coins": sim.coins, "max_speed": sim.top_speed,
			"gates": sim.gates, "near": sim.near, "used": sim.used, "near_misses": sim.near,
			"reason": {"gate": "REASON_wrong_gate", "fall": "RUN_FELL"}.get(sim.death, "REASON_obstacle")}
	if SaveManager.commit_infinite(GameManager.run_token, _result) and _week >= 0:
		WeeklyRun.commit(_week, _result)
	_run_end()


# --- Кадр -------------------------------------------------------------------------------------------------

func _process(delta: float) -> void:
	if not _ready_done or get_tree().paused:
		return
	delta = minf(delta, 0.1)
	if mode == Mode.HOLD:
		var n0 := ceili(_hold / 0.45)
		_hold -= delta
		if ceili(_hold / 0.45) != n0 or is_equal_approx(_hold + delta, 1.35):
			hud.count(ceili(_hold / 0.45))
		if _hold <= 0.0:
			mode = Mode.PLAY
		stage.update(0.0)
		return
	var left := delta
	while left > 0.0001 and sim.alive:
		if bot:
			bot.think()
		sim.step(minf(left, SUB_STEP))
		left -= SUB_STEP
	stage.update(delta)
	if mode == Mode.MENU:
		if not sim.alive:
			_new_sim(randi(), randi() % RunStage.KINDS.size())
			bot = RunBot.new(sim)
			stage.reset(sim)
		_sound(delta, 0.0)
		return
	hud.refresh(sim, _best, delta)
	hud.animate(delta / maxf(Engine.time_scale, 0.05))
	_sound(delta, 1.0)
	_rare()
	_tips()
	if mode == Mode.PLAY and not _record_shown and _best > 0 and sim.distance() > _best:
		_record_shown = true
		hud.banner(Loc.t("HUD_NEW_RECORD"), Loc.t("HUD_METERS", {"n": _best}), Color("ffd34d"))
		hud.record()
		stage.orb.on_record()
		AudioManager.play("run_record", -3.0)
		AudioManager.vibrate(30)
		Vfx.confetti(stage.holder.global_position + stage.holder.global_basis.y * 9.0 + Vector3(0, 0, 1.5), 60)
	if not sim.alive:
		_dying(delta)
	elif sim.distance() >= _goal:
		_qa_done()


const EVENT_NAMES := ["NEON RUSH", "QUANTUM SHIFT", "COMIC EXPLOSION", "GOLDEN SPIRAL", "FACTORY OVERLOAD",
	"POLAR RHYTHM", "MAGNETIC STORM", "ONCOMING TRAIN", "THE RIFT", "COMIC SMASH", "TREASURY",
	"ECLIPSE", "LETTER PARADE", "CLOCKWORK", "BELT FAILURE",
	"MAGNETIC TUNNEL", "ROTATING PASSAGE", "GRAVITY CORRIDOR", "ENERGY CORRIDOR",
	"NEON HIGHWAY", "QUANTUM BRIDGE", "GOLDEN SPIRAL", "INDUSTRIAL CONVEYOR"]
const EVENT_SOUNDS := ["run_event_neon", "run_event_space", "run_event_toon", "run_event_deco", "run_event_plastic",
	"run_event_neon", "ev_storm", "ev_overload", "ev_gravity", "run_event_toon", "ev_bonus",
	"run_event_space", "run_event_toon", "ev_time", "run_event_plastic",
	"run_event_neon", "ev_time", "ev_gravity", "ev_bonus",
	"run_event_neon", "ev_gravity", "run_event_deco", "run_event_plastic"]


## Редкие события и отметки каждых 500 метров: плашка, звук, волна света.
func _rare() -> void:
	if not sim.alive:
		return
	var ev := sim.event_now()
	if ev.is_empty():
		_event_i = -1
	elif _event_i < 0:
		_event_i = int(ev["kind"])
		var about := _event_i > 4 and not (_event_i == RunDirector.Ev.GRAVITY and RunPath.flat)
		hud.banner(EVENT_NAMES[_event_i], Loc.t("RUN_EV_%d" % _event_i) if about else "", Color(RunStage.EVENT_LIGHT[_event_i]["c"]), 1.9)
		AudioManager.play(EVENT_SOUNDS[_event_i], -2.0)
		AudioManager.vibrate(30)
		stage.pulse()
		stage.zoom_punch(7.0)
	elif _event_i == RunDirector.Ev.CLOCK and sim.time > _stamp_t:
		_stamp_t = sim.time + 0.5
		AudioManager.play("mech_tick", -12.0, 1.0)
	elif _event_i == 4 and sim.time > _stamp_t:   # в цехе слышно, как бьют прессы
		_stamp_t = sim.time + 0.66
		AudioManager.play("run_stamp", -11.0, randf_range(0.9, 1.1))
	_warn_ahead()
	var mark := int(sim.distance() / RunStage.PULSE_STEP)
	if mark > _mark:
		_mark = mark
		hud.punch()
		stage.pulse()
		AudioManager.play("run_check", -7.0)


## Поезд и молния слышны за секунду с лишним, на любой полосе.
func _warn_ahead() -> void:
	for o in sim.director.obstacles:
		var ds := float(o["s"]) - float(o.get("half", 0.0)) - sim.s
		if ds > sim.speed * 1.3:
			return
		if ds < 0.0 or o.has("heard"):
			continue
		if o["kind"] == "bolt":
			o["heard"] = true
			AudioManager.play("warn_electric", -7.0)
		elif o["kind"] == "train" and int(o.get("var", 0)) == 1:
			o["heard"] = true
			AudioManager.play("ev_overload", -7.0, 1.25)
		elif o["kind"] == "rotor" and ds < sim.speed * 0.4:   # колесо встало на место
			o["heard"] = true
			AudioManager.play("mech_clank", -9.0)


func _dying(delta: float) -> void:
	var real := delta / maxf(Engine.time_scale, 0.05)
	_dead_t += real
	if _dead_t > 0.55:
		Engine.time_scale = 1.0
	if _dead_t > 1.05 and mode != Mode.OVER:
		mode = Mode.OVER
		if _auto and not "--stay" in OS.get_cmdline_user_args():
			_qa_done()
			return
		_commit()
		hud.show_play(false)
		hud.show_over(_result, _continue_offer())
		var win := Cosmetics.look("win")   # новый рекорд — купленный эффект победы
		if not win.is_empty() and bool(_result.get("record", false)):
			CosmeticFx.win(stage.holder.global_position, win, self)
		AudioManager.play("run_record" if bool(_result.get("record", false)) else "ui_open", -5.0)


func _run_end() -> void:
	Analytics.track("run_end", {"meters": int(sim.distance()), "coins": sim.coins,
			"reason": sim.death if sim.death != "" else "quit", "continued": _continued})


## Кнопка «продолжить за рекламу» для окна поражения: одна на забег; null — не предлагать.
func _continue_offer() -> Button:
	if _continued:
		return null
	return Ads.offer_button("continue_run", Loc.t("AD_CONTINUE"), continue_run, GameManager.run_token + "|continue")


## Награда подтверждена: тот же забег дальше, после короткого отсчёта.
func continue_run() -> void:
	if mode != Mode.OVER or _continued or sim.alive:
		return
	_continued = true
	_continue_coins = sim.coins
	_result["continued"] = true
	_dead_t = 0.0
	Engine.time_scale = 1.0
	hud.close()
	hud.show_play(true)
	sim.revive()
	stage.ball.revive()
	AudioManager.duck_music(false)
	mode = Mode.HOLD
	_hold = 1.35


## Ветер и музыка следуют за скоростью; на крутых поворотах слышно, как мимо проходит воздух.
func _sound(delta: float, k: float) -> void:
	var fast := clampf((sim.speed - RunDirector.V0) / (RunDirector.V1 - RunDirector.V0), 0.0, 1.3) if sim.alive else 0.0
	AudioManager.set_intensity(0.15 + 0.85 * minf(1.0, fast + (0.4 if sim.smashing() else 0.0)) if sim.alive else 0.0)
	AudioManager.set_tempo(lerpf(1.0, 1.06, minf(1.0, fast)))
	AudioManager.set_wind(k * fast * 0.42, fast)
	AudioManager.set_event(_event_i >= 0 and k > 0.0 and sim.alive)
	if k > 0.0 and sim.alive:
		AudioManager.world_life(delta)
	var world := stage._world_at_ball()   # музыка меняется ровно в портале
	if world != _world:
		var first := _world < 0
		_world = world
		var st := TrackStyles.by_id(TrackStyles.IDS[world])
		AudioManager.play_music(st.music_path, 0.8 if first else 1.2)
		if not first and k > 0.0:
			AudioManager.play("world_" + st.id, -4.0)
			hud.banner(st.title, "", st.ui_accent)
	if k > 0.0 and sim.alive:
		var a := sim.path.ang[sim.path._i(sim.s) % RunPath.N]
		var b := sim.path.ang[sim.path._i(sim.s + 8.0) % RunPath.N]
		if absf(a.x - b.x) > 0.2 and sim.s - _turn_s > 40.0:
			_turn_s = sim.s
			AudioManager.play("run_turn", -9.0, 0.9 + 0.3 * fast)


# --- События забега ------------------------------------------------------------------------------------------

func _on_event(kind: String, info: Dictionary) -> void:
	var at := stage.holder.global_position
	var th := stage.theme
	if mode == Mode.MENU:   # показ за меню — без звуков, только картинка
		if kind == "flip":
			stage.ball.on_switch(stage._pole())
		return
	match kind:
		"lane":
			AudioManager.play("run_lane", -9.0)
			if _tip == "swipe":
				_tip = "wait"
				hud.hide_tip()
		"edge":
			AudioManager.play("land", -14.0, 1.4)
		"flip":
			stage.ball.on_switch(stage._pole())
			AudioManager.play(AudioManager.switch_sound(sim.pole == 0), -5.0)
			AudioManager.vibrate(8)
			if _tip == "tap":
				_tip = ""
				hud.hide_tip()
		"coin":
			_coin_run = _coin_run + 1 if sim.time - _coin_t < 0.7 else 0
			_coin_t = sim.time
			AudioManager.play("coin", -9.0, 1.0 + 0.035 * mini(_coin_run, 12), 0.0)
			stage.orb.gain(th.c_gold, 0.7)
			hud.fly_coin(_on_screen(at))
			Vfx.burst(at, th.c_gold, 5, 3.0, 0.3, 0.09)
		"orb":
			AudioManager.play("orb", -5.0, 1.0 + 0.05 * sim.charge)
			Vfx.burst(at, th.c_special, 14, 4.0, 0.4, 0.1)
			Vfx.shock(at, th.c_special, 1.6, 0.35)
			stage.orb.gain(th.c_special)
		"crate":
			_break(info["it"], th.kind)
		"bonus":
			_on_bonus(info["kind"], at)
		"over":
			hud.toast(Loc.t("RUN_OVERDRIVE"), "", RunHud.SLOTS["over"])
			AudioManager.play("run_over", -2.0)
			AudioManager.vibrate(35)
			stage.zoom_punch(7.0)
			Vfx.shock(at, RunHud.SLOTS["over"], 4.0, 0.6, 2.0)
			Vfx.burst(at, RunHud.SLOTS["over"], 40, 8.0, 0.6, 0.12)
		"gate":
			AudioManager.play("run_gate", -4.0)
			stage.orb.gain(th.pole_color(stage._pole()).lightened(0.3), 0.6)
			Vfx.shock(at, th.pole_color(stage._pole()), 2.6, 0.4)
			Vfx.burst(at, th.pole_color(stage._pole()).lightened(0.3), 16, 6.0, 0.35, 0.09)
			stage.zoom_punch(3.0)
		"push":
			AudioManager.play("run_bump", -7.0, 1.3)
			AudioManager.vibrate(12)
			var o: Dictionary = info["o"]
			stage.shatter(float(o["s"]), float(o["x"]), 0.3, Vector3(1.0, 0.7, 1.2), [th.pole_color(stage._pole()), Color.WHITE], 18, 8.0, 0.3)
			Vfx.shock(at, th.pole_color(stage._pole()), 2.4, 0.4)
		"plate":
			AudioManager.play("magnet", -6.0)
			Vfx.burst(at, th.pole_color(stage._pole()), 14, 4.0, 0.4, 0.08)
		"rail":
			AudioManager.play("attract", -6.0)
			Vfx.burst(at, th.pole_color(stage._pole()), 12, 4.0, 0.4, 0.08)
		"ring":
			if info["own"]:
				var n := int(info["n"])
				AudioManager.play("run_gate", -5.0, 0.95 + 0.05 * mini(n, 9), 0.0)
				AudioManager.vibrate(8)
				stage.orb.gain(th.pole_color(stage._pole()).lightened(0.3), 0.6)
				Vfx.shock(at, th.pole_color(stage._pole()), 3.0, 0.4)
				stage.zoom_punch(2.0)
			else:
				AudioManager.play("land", -14.0, 0.8)
		"rotor":
			AudioManager.play("near_miss", -8.0)
			Vfx.shock(at, Color("5dffb0"), 2.4, 0.35)
			stage.zoom_punch(2.0)
		"near":
			var chain := mini(int(info.get("n", 1)), 5)
			AudioManager.play("near_miss", -8.0, 0.95 + 0.05 * chain)
			hud.toast(Loc.t("RUN_NEAR"), Loc.num("+%d" % int(20.0 * sim.multiplier() * chain)), Color("7af0ff"), 0.35)
		"jump":
			AudioManager.play("run_jump", -4.0)
			AudioManager.vibrate(20)
			stage.zoom_punch(5.0)
			stage.kick(Vector3(0, -2.6, -1.6))
			Vfx.shock(at, Color("5dffb0"), 3.0, 0.5, 1.8)
			Vfx.burst(at, Color("5dffb0"), 24, 7.0, 0.5, 0.1)
		"land":
			AudioManager.play("land", -4.0)
			stage.shake = maxf(stage.shake, 0.35)
			stage.kick(Vector3(0, 0, -5.0))
			stage.orb.impact(Vector3(0, 0, -1), 0.6)
			Vfx.shock(at - stage.holder.global_basis.z * 0.4, Color.WHITE, 2.6, 0.4)
			Vfx.burst(at, Color.WHITE, 16, 4.0, 0.35, 0.08)
			stage.ball.hit_fx(at, Vector3.UP, 0.7)
		"stage":
			var n := int(info["stage"]) + 1
			hud.toast(Loc.t("RUN_STAGE", {"n": n}), Loc.t("RUN_STAGE_%d" % n), Color("ffb14a"), 1.4)
			AudioManager.play("run_stage", -4.0)
			stage.zoom_punch(4.0)
		"smash":
			AudioManager.play("explosion", -6.0, 1.15 + 0.04 * mini(int(info.get("chain", 1)), 10))
			if int(info.get("chain", 1)) > 1 and _event_i == RunDirector.Ev.SMASH:
				hud.toast(Loc.num("×%d" % mini(int(info["chain"]), 10)), "", Color("ffd23d"), 0.4)
			AudioManager.vibrate(12)
			stage.shake = maxf(stage.shake, 0.4)
			stage.kick(Vector3(0, -2.0, 0.8))
			_wreck(info["o"], 26)
			Vfx.burst(at, Color(RunProps.HAZARD[th.kind][2]), 18, 8.0, 0.4, 0.12)
		"shield_break":
			stage.ball.shield_break()
			stage.orb.impact(Vector3(0, 1, 0), 1.0)
			stage.kick(Vector3(0, -4.0, 1.0))
			if not (info["o"] as Dictionary).is_empty():
				_wreck(info["o"], 20)
			stage.debris.burst("neon", stage.holder.global_transform, Vector3(0.7, 0.5, 0.8), sim.speed * 0.7, [RunBall.SHIELD, Color.WHITE], 16, 5.0, 0.16)
			AudioManager.play("shield_break", -2.0)
			AudioManager.vibrate(40)
			stage.shake = maxf(stage.shake, 0.6)
		"stumble":
			AudioManager.play("run_bump", -1.0)
			AudioManager.vibrate(45)
			stage.shake = maxf(stage.shake, 0.7)
			stage.ball.on_hit()
			stage.orb.impact(Vector3(-float(info["dir"]), 0, 0), 1.0)
			stage.kick(Vector3(float(info["dir"]) * 4.5, 0, 0))
			hud.toast(Loc.t("RUN_TIP_BUMP"), "", Color("ff5a6e"), 1.0)
		"ferry":
			AudioManager.play("magnet", -8.0)
		"fx_end":
			AudioManager.play("combo_break", -12.0, 1.2)
		"death":
			_on_death(info, at)


## Краски осколков хрупких предметов — по мирам.
const PANES := {"neon": ["7be9ff", "d8fbff", "2be07f"], "space": ["bff4ff", "cf9dff", "2be07f"], "toon": ["35c4ff", "fff066", "7dff9a"],
	"deco": ["ffd98a", "8fe8c8", "ffb46a"], "plastic": ["aeb8c6", "8d97a8", "2be07f"]}


## Разбить хрупкую панель: стекло, кристаллы, картон или металл — что стоит в этом мире.
func _break(it: Dictionary, kind: String) -> void:
	stage.shatter(float(it["s"]), sim.item_x(it), 0.1, Vector3(0.8, 0.15, 1.35), PANES[kind], 22, 5.5, 0.26)
	stage.orb.impact(Vector3(0, 1, 0), 0.45)
	stage.kick(Vector3(0, -1.2, 0))
	AudioManager.play("run_break_" + kind, -5.0)
	AudioManager.vibrate(10)
	Vfx.burst(stage.holder.global_position, Color(PANES[kind][0]), 10, 5.0, 0.35, 0.09)


## Препятствие разлетается на куски своих цветов.
func _wreck(o: Dictionary, count: int) -> void:
	if o.is_empty() or o["kind"] in ["gate", "shield"]:
		return
	var c: Array = RunProps.HAZARD[RunStage.KINDS[int(o["world"])]]
	stage.shatter(float(o["s"]), sim.ob_x(o), 0.2, Vector3(float(o.get("w", 0.8)), 0.4, 1.2), [c[0], c[1], c[2], c[1]], count, 7.5, 0.42)


func _on_bonus(kind: String, at: Vector3) -> void:
	var col: Color = RunHud.SLOTS.get(kind, Color("7af0ff"))
	var text := Loc.t("RUN_GIFT", {"n": RunSim.GIFT}) if kind == "gift" else Loc.t("PU_" + kind)
	hud.toast(text, "", col, 0.7)
	AudioManager.play({"gift": "crystal", "double": "powerup"}.get(kind, kind), -3.0)
	AudioManager.vibrate(18)
	stage.zoom_punch(3.0)
	stage.orb.gain(col)
	Vfx.shock(at, col, 2.4, 0.45)
	Vfx.burst(at, col.lightened(0.2), 26, 6.0, 0.5, 0.11)


func _on_screen(at: Vector3) -> Vector2:
	return stage.camera.unproject_position(at)


func _on_death(info: Dictionary, at: Vector3) -> void:
	_commit()
	hud.defeat(stage._world_at_ball(), _on_screen(at))
	Engine.time_scale = 0.35
	AudioManager.set_intensity(0.0)
	AudioManager.set_event(false)
	AudioManager.duck_music(true, 7.0)
	AudioManager.vibrate(90)
	hud.hide_tip()
	if info["why"] == "fall":
		AudioManager.play("run_fall", -2.0)
	else:
		AudioManager.play("run_crash", 0.0)
		stage.shake = 1.0
		stage.ball.explode()
		stage.kick(Vector3(0, -6.0, 2.0))
		_defeat_fx(at, stage.theme)
		if not (info["o"] as Dictionary).is_empty():
			_wreck(info["o"], 18)


## Как разлетается шар, зависит от мира: разряды, кристаллы, картон, монеты или искры.
func _defeat_fx(at: Vector3, th: Theme3D) -> void:
	var c: Array = PANES[th.kind]
	stage.debris.burst(th.kind, stage.holder.global_transform, Vector3(0.5, 0.5, 0.6), 2.0, c, 30, 8.0, 0.34)
	match th.kind:
		"neon":
			Vfx.burst(at, Color("7be9ff"), 40, 11.0, 0.5, 0.1)
			Vfx.shock(at, Color("ff3d92"), 5.0, 0.7, 2.0)
		"space":
			Vfx.shock(at, Color("cf9dff"), 6.0, 0.6, 2.2, true)
			Vfx.burst(at, Color("bff4ff"), 34, 5.0, 0.9, 0.12)
		"toon":
			Vfx.confetti(at, 40)
			Vfx.shock(at, Color("fff066"), 4.0, 0.5, 2.0)
		"deco":
			Vfx.burst(at, Color("ffcf68"), 46, 7.0, 1.0, 0.1)
			Vfx.shock(at, Color("ffc04a"), 5.0, 0.8, 1.6)
		_:
			Vfx.burst(at, Color(1.0, 0.6, 0.2), 46, 12.0, 0.7, 0.12)
			Vfx.burst(at, Color("8d97a8"), 20, 3.0, 1.1, 0.3)


## Подсказки первых забегов: свайп, касание перед воротами, развилка.
func _tips() -> void:
	if _tip == "wait":
		for o in sim.director.obstacles:
			var ds := float(o["s"]) - sim.s
			if o["kind"] in ["gate", "shield", "mplate", "pcrate"] and ds > 0.0 and ds < sim.speed * 2.6 and int(o["pole"]) == 1 - sim.pole:
				_tip = "tap"
				hud.tip(Loc.t("RUN_TIP_TAP"))
				return
	elif _tip == "swipe" and sim.time > 9.0:
		_tip = "wait"
		hud.hide_tip()


# --- Управление --------------------------------------------------------------------------------------------------

## Свайп срабатывает на ходу, не дожидаясь отпускания пальца; продолжив движение, можно
## перейти ещё на полосу. Касание без движения меняет полюс, как в обычной игре.
func _unhandled_input(e: InputEvent) -> void:
	if e.is_action_pressed("ui_cancel"):
		_back()
		return
	if mode != Mode.PLAY or get_tree().paused or bot:
		return
	if e is InputEventKey and e.pressed and not e.echo:
		match (e as InputEventKey).physical_keycode:
			KEY_LEFT, KEY_A:
				sim.swipe(-1)
			KEY_RIGHT, KEY_D:
				sim.swipe(1)
			KEY_SPACE, KEY_UP, KEY_W, KEY_ENTER:
				sim.flip()
			KEY_P:
				pause()
	elif e is InputEventMouseButton and (e as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		var b := e as InputEventMouseButton
		if b.pressed:
			_press = b.position
			_pressed = true
			_swiped = false
		elif _pressed:
			_pressed = false
			if not _swiped and b.position.distance_to(_press) < TAP:
				sim.flip()
			elif not _swiped and absf(b.position.x - _press.x) > absf(b.position.y - _press.y):
				sim.swipe(1 if b.position.x > _press.x else -1)
	elif e is InputEventMouseMotion and _pressed:
		var d := (e as InputEventMouseMotion).position - _press
		if absf(d.x) > (SWIPE if not _swiped else SWIPE * 2.4) and absf(d.x) > absf(d.y) * 0.8:
			sim.swipe(1 if d.x > 0.0 else -1)
			_swiped = true
			_press = (e as InputEventMouseMotion).position


func _back() -> void:
	if mode == Mode.MENU or mode == Mode.OVER:
		leave()
	elif get_tree().paused:
		resume()
	else:
		pause()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_APPLICATION_PAUSED:
		if _ready_done and not _auto and DisplayServer.get_name() != "headless":
			pause()
	elif what == NOTIFICATION_WM_GO_BACK_REQUEST:
		_back()


func _on_language() -> void:
	hud.relabel()
	if mode == Mode.MENU:
		show_menu()
	elif get_tree().paused:
		hud.show_pause()
		SettingsPanel.show_with_language(hud.overlay())


func _qa_done() -> void:
	_commit()
	print("INFINITE: %s m=%d score=%d coins=%d stage=%d vmax=%.1f nodes=%d" % ["DIED:" + sim.death if not sim.alive else "GOAL",
			int(sim.distance()), int(sim.score), sim.coins, sim.stage + 1, sim.top_speed, stage.created])
	if "--perf" in OS.get_cmdline_user_args():
		print("PERFX: ", PerfProbe.report_line())
	mode = Mode.OVER
	set_process(false)
	GameManager.quit(0)
