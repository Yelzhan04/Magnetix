class_name PowerUpManager
extends Node
## Бонусы с трассы. Мгновенные: аптечка, щит, энергоимпульс. С таймером: магнит (5 с),
## ускорение (4 с), замедление времени (4 с), двойные монеты (10 с), фазовый сдвиг (до 6 с или
## до первой опасности). HUD показывает активные бонусы и остаток времени.

signal activated(kind: String, duration: float)
signal ended(kind: String)
signal message(text: String, color: Color)

const DURATIONS := {"magnet": 5.0, "speed": 4.0, "slowmo": 4.0, "double": 10.0, "phase": 6.0}
const NAMES := {
	"health": "+1 HP", "shield": "ЩИТ", "magnet": "МАГНИТ", "speed": "УСКОРЕНИЕ",
	"slowmo": "ЗАМЕДЛЕНИЕ", "double": "x2 МОНЕТЫ", "phase": "ФАЗОВЫЙ СДВИГ", "pulse": "ЭНЕРГОИМПУЛЬС",
}
const PULSE_RADIUS := 560.0

var player: MagnetBall
var collectibles: CollectibleManager
var obstacles: ObstacleManager
var active := {}     # вид → оставшееся время


func time_left(kind: String) -> float:
	return float(active.get(kind, 0.0))


func is_active(kind: String) -> bool:
	return active.has(kind)


func activate(kind: String) -> void:
	if player == null or not player.alive:
		return
	var st := Stage3D.current
	var col := CollectibleManager.powerup_color(st.theme, kind) if st else Color.WHITE
	match kind:
		"health":
			if player.health.heal(1):
				AudioManager.play("health", -2.0)
				if player.view:
					player.view.on_heal()
				message.emit("+1 HP", col)
			else:
				message.emit("HP ПОЛНОЕ", col)
			activated.emit(kind, 0.0)
			return
		"shield":
			player.health.give_shield()
			AudioManager.play("shield", -2.0)
			if player.view:
				player.view.set_shield(true)
			if st:
				st.zoom_punch(5.0)
			message.emit(NAMES[kind], col)
			activated.emit(kind, 0.0)
			return
		"pulse":
			_pulse(col)
			message.emit(NAMES[kind], col)
			activated.emit(kind, 0.0)
			return
	if not DURATIONS.has(kind):
		push_warning("[PowerUp] неизвестный бонус %s" % kind)
		return
	var fresh := not active.has(kind)
	active[kind] = DURATIONS[kind]
	if fresh:
		_start(kind)
	message.emit(NAMES[kind], col)
	activated.emit(kind, DURATIONS[kind])


func _start(kind: String) -> void:
	var st := Stage3D.current
	match kind:
		"magnet":
			collectibles.magnet_radius = 300.0
			AudioManager.play("magnet", -3.0)
			if player.view:
				player.view.magnet_on = true
		"speed":
			player.speed_mult = 1.45
			AudioManager.play("speed", -2.0)
			if player.view:
				player.view.speed_boost = true
			if st:
				st.set_speed_effect(true)
		"slowmo":
			obstacles.set_slowmo(true)
			AudioManager.play("slowmo", -2.0)
			if st:
				st.set_tint(Color(0.35, 0.45, 1.0, 0.25))
		"double":
			collectibles.coin_mult = 2
		"phase":
			player.health.set_phase(true, DURATIONS["phase"])
			AudioManager.play("phase", -2.0)
			if player.view:
				player.view.phase_on = true


func _end(kind: String) -> void:
	active.erase(kind)
	var st := Stage3D.current
	match kind:
		"magnet":
			collectibles.magnet_radius = 0.0
			if player.view:
				player.view.magnet_on = false
		"speed":
			player.speed_mult = 1.0
			if player.view:
				player.view.speed_boost = false
			if st:
				st.set_speed_effect(false)
		"slowmo":
			obstacles.set_slowmo(false)
			if st:
				st.set_tint(Color(0, 0, 0, 0))
		"double":
			collectibles.coin_mult = 1
		"phase":
			if player.health.phase:
				player.health.set_phase(false)
			if player.view:
				player.view.phase_on = false
	ended.emit(kind)


## Фаза кончается и раньше — когда шар прошёл сквозь опасность.
func on_phase_changed(on: bool) -> void:
	if not on and active.has("phase"):
		_end("phase")


func _pulse(col: Color) -> void:
	var n := obstacles.pulse(player.global_position, PULSE_RADIUS)
	AudioManager.play("pulse", 0.0)
	AudioManager.vibrate(30)
	var st := Stage3D.current
	if st and player.view:
		var at := player.view.global_position
		Vfx.shock(at, col, PULSE_RADIUS * Theme3D.U, 0.6, 2.4)
		Vfx.shock(at, Color.WHITE, PULSE_RADIUS * Theme3D.U * 0.6, 0.4, 1.6)
		Vfx.burst(at, col, 40, 6.0, 0.6, 0.1)
		st.zoom_punch(7.0)
	var cam := get_viewport().get_camera_2d()
	if cam and cam.has_method("shake"):
		cam.shake(0.5)
	if n > 0:
		message.emit("ОТБРОШЕНО: %d" % n, col)


func stop_all() -> void:
	for k in active.keys():
		_end(k)


func _physics_process(delta: float) -> void:
	if active.is_empty():
		return
	for k in active.keys():
		active[k] = float(active[k]) - delta
		if active[k] <= 0.0:
			_end(k)
