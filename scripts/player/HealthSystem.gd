class_name HealthSystem
extends Node
## Здоровье шара: 3 HP, после удара 1.2 с неуязвимости (шар мигает),
## щит поглощает один удар, фазовый сдвиг позволяет пройти одну опасность.
## Некоторые препятствия бьют насмерть (lethal) — их тоже останавливают щит и фаза.

signal hp_changed(hp: int, max_hp: int)
signal damaged(reason: String)
signal healed(hp: int)
signal shield_changed(on: bool)
signal shield_broken
signal phase_changed(on: bool)
signal phase_used
signal depleted(reason: String)

enum { IGNORED, ABSORBED, DAMAGED, DEAD }

@export var max_hp: int = 3
@export var start_hp: int = 3
## Неуязвимость после удара, с.
@export var invuln_time: float = 1.2

var hp := 3
var shield := false
var phase := false
var hits_taken := 0
var hp_lost := 0

var _invuln := 0.0
var _phase_left := 0.0
var _grace := 0.0     # короткий «проход насквозь» после щита/фазы


func _ready() -> void:
	hp = clampi(start_hp, 1, max_hp)


func is_invulnerable() -> bool:
	return _invuln > 0.0 or _grace > 0.0


func hit(reason: String, lethal: bool = false) -> int:
	if hp <= 0 or is_invulnerable():
		return IGNORED
	if phase:
		set_phase(false)
		_grace = 0.9
		phase_used.emit()
		return ABSORBED
	if shield:
		shield = false
		_grace = 0.7
		shield_broken.emit()
		shield_changed.emit(false)
		AudioManager.play("shield_break", -1.0)
		return ABSORBED
	var before := hp
	hp = 0 if lethal else hp - 1
	hits_taken += 1
	hp_lost += before - hp
	hp_changed.emit(hp, max_hp)
	if hp <= 0:
		depleted.emit(reason)
		return DEAD
	_invuln = invuln_time
	damaged.emit(reason)
	return DAMAGED


## +1 HP (не больше максимума). false — здоровье уже полное.
func heal(amount: int = 1) -> bool:
	if hp <= 0 or hp >= max_hp:
		return false
	hp = mini(max_hp, hp + amount)
	hp_changed.emit(hp, max_hp)
	healed.emit(hp)
	return true


func give_shield() -> void:
	if shield:
		return
	shield = true
	shield_changed.emit(true)


func set_phase(on: bool, duration: float = 6.0) -> void:
	phase = on
	_phase_left = duration if on else 0.0
	phase_changed.emit(on)


func phase_time_left() -> float:
	return _phase_left


func _physics_process(delta: float) -> void:
	_invuln = maxf(0.0, _invuln - delta)
	_grace = maxf(0.0, _grace - delta)
	if phase:
		_phase_left -= delta
		if _phase_left <= 0.0:
			set_phase(false)
