class_name SurfaceView3D
extends Node3D
## 3D-вид магнитной поверхности. Яркость неоновой полосы показывает,
## что стена тянет шар (energy) или шар только что прилип (flash).

var inner := Node3D.new()
var accent: StandardMaterial3D
var accent_base := 1.6
var accent_gain := 3.0
var accent_white := false
var pole: int = Magnetism.Pole.NEUTRAL
var _last := -1.0


func _init() -> void:
	add_child(inner)


func refresh(energy: float, flash: float, t: float) -> void:
	if accent == null:
		return
	if accent_white:
		# Мульт-стиль: блик вспыхивает жёлтым при касании и пульсирует, когда стена тянет
		var k := clampf(flash + energy * (0.5 + 0.5 * sin(t * 10.0)) * 0.6, 0.0, 1.0)
		if absf(k - _last) < 0.01:
			return
		_last = k
		accent.albedo_color = Color.WHITE.lerp(Color("ffe14d"), k)
		return
	var e := accent_base + accent_gain * energy * (0.85 + 0.15 * sin(t * 9.0)) + 4.0 * flash
	if absf(e - _last) < 0.02:
		return
	_last = e
	accent.emission_energy_multiplier = e
