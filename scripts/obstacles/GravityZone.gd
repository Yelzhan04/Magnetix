class_name GravityZone
extends BallMod
## Зона гравитации (Sci-Fi). Пока шар внутри, гравитация меняется:
##   invert — поле перевёрнуто (тянет к стене другого цвета);
##   left / right — боковая гравитация сносит шар;
##   zero — невесомость: магнит слабее, шар «плывёт» и переключаться надо раньше.
## С "modes": [...] зона по кругу меняет режим каждые period секунд; за warn секунд до смены
## стрелки на полу мигают цветом следующего режима, HUD предупреждает.
## pos — начало зоны, зона идёт вперёд на length.
## JSON: {"type":"gravity","pos":[360,d],"length":900,"mode":"left","force":2300,"magnet":0.32}
##       {"type":"gravity","pos":[360,d],"length":1400,"modes":["left","right"],"period":2.6,"warn":0.9}

const COLORS := {"invert": Color("b45cff"), "left": Color("29ffd1"), "right": Color("29ffd1"), "zero": Color("9fd8ff")}
const ARROWS := {"left": "<<  <<  <<", "right": ">>  >>  >>"}

var length := 900.0
var modes: Array[String] = ["left"]
var period := 2.6
var warn_t := 0.9
var force := 2300.0
var magnet := 0.32

var inside := false
var _mode_now := ""
var _floor_mat: ShaderMaterial
var _arch_mats: Array[StandardMaterial3D] = []
var _labels: Array[Label3D] = []
var _motes: CPUParticles3D


func _init() -> void:
	reason = "gravity"
	hint_kind = "gravity"


func _configure(d: Dictionary) -> void:
	length = float(d.get("length", length))
	modes.clear()
	if d.has("modes"):
		for m in d["modes"]:
			modes.append(str(m))
	else:
		modes.append(str(d.get("mode", "left")))
	period = maxf(0.8, float(d.get("period", period)))
	warn_t = clampf(float(d.get("warn", warn_t)), 0.0, period * 0.6)
	force = float(d.get("force", force))
	magnet = float(d.get("magnet", magnet))
	if modes.size() == 1:
		hint_kind = {"zero": "gravity_zero", "invert": "gravity_invert"}.get(modes[0], "gravity")


func reach() -> float:
	return length + 60.0


## Режим в момент tt (своё время зоны).
func mode_at(tt: float) -> String:
	if modes.size() == 1:
		return modes[0]
	return modes[int(floorf(tt / period)) % modes.size()]


## Скоро смена режима? Возвращает следующий режим или "".
func upcoming(tt: float) -> String:
	if modes.size() < 2:
		return ""
	if fposmod(tt, period) > period - warn_t:
		return mode_at(tt + warn_t + 0.01)
	return ""


func contains(p: Vector2) -> bool:
	var d := global_position.y - p.y
	return d >= 0.0 and d <= length


static func _apply(mode: String, st: Dictionary, f: float, mg: float) -> void:
	match mode:
		"invert":
			st["invert"] = true
		"left":
			st["force"] = float(st["force"]) - f
		"right":
			st["force"] = float(st["force"]) + f
		"zero":
			st["magnet"] = float(st["magnet"]) * mg


func _tick(_dt: float) -> void:
	var pl := near.player(self)
	if pl == null or not pl.alive:
		inside = false
		return
	var now := contains(pl.global_position)
	if now != inside:
		inside = now
		AudioManager.play("phase", -6.0, 0.7 if now else 1.1)
	if not inside:
		return
	match mode_at(t):
		"invert":
			pl.mod_invert = true
		"left":
			pl.add_force(Vector2(-force, 0))
		"right":
			pl.add_force(Vector2(force, 0))
		"zero":
			pl.mod_magnet *= magnet
	var m := mode_at(t)
	if m != _mode_now:
		if _mode_now != "":
			AudioManager.play("whoosh", -6.0, 0.7)
		_mode_now = m


func sim_step(st: Dictionary, dt: float) -> void:
	if contains(st["pos"]):
		GravityZone._apply(mode_at(t + dt), st, force, magnet)


## Для HUD: что сейчас делает зона и что будет (если шар внутри).
func hud_state() -> Dictionary:
	return {"mode": mode_at(t), "next": upcoming(t)}


func on_pulse(_origin: Vector2) -> void:
	pass


func _build_view(root: Node3D) -> void:
	var th := theme
	var L := length * Theme3D.U
	var c: Color = COLORS.get(modes[0], th.c_special)
	# Подложка гасит узор пола, чтобы зона и стрелки не спорили с сотами
	var dim := StandardMaterial3D.new()
	dim.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dim.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dim.albedo_color = Color(0.01, 0.02, 0.06, 0.62)
	dim.render_priority = -1
	var plate := th.mi(th.quad_mesh(Vector2(6.4, L)), dim, Vector3(0, L * 0.5, Theme3D.FLOOR_Z + 0.008), root)
	plate.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_floor_mat = th.new_glow(c, 1, 0.22)
	_floor_mat.set_shader_parameter("freq", length / 160.0)
	var fl := th.mi(th.quad_mesh(Vector2(6.4, L)), _floor_mat, Vector3(0, L * 0.5, Theme3D.FLOOR_Z + 0.012), root)
	fl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Арки входа и выхода
	for y in [0.0, L]:
		var m := th.new_neon(c, 1.5)
		var arch := th.mi(th.torus_mesh(3.4, 3.55, 40), m, Vector3(0, y, Theme3D.FLOOR_Z), root)
		arch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_arch_mats.append(m)
	for x in [-2.98, 2.98]:   # чёткие края зоны вдоль стен
		th.mi(th.quad_mesh(Vector2(0.09, L)), _arch_mats[0], Vector3(x, L * 0.5, Theme3D.FLOOR_Z + 0.016), root).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Надписи-стрелки на полу каждые ~4 м
	var n := maxi(1, int(length / 420.0))
	for i in n:
		var y := (i + 0.5) * L / n
		var l := th.label(_sign_text(modes[0]), 170, c.lightened(0.55), root, Vector3(0, y, Theme3D.FLOOR_Z + 0.02), Color(0, 0, 0, 0.55))
		_labels.append(l)
	if "zero" in modes and Stage3D.current and Stage3D.current.high_quality:
		_motes = CPUParticles3D.new()
		_motes.amount = 24
		_motes.lifetime = 2.4
		_motes.mesh = th.quad_mesh(Vector2(0.06, 0.06))
		_motes.material_override = th.mat_particle()
		_motes.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		_motes.emission_box_extents = Vector3(3.0, L * 0.5, 0.2)
		_motes.position = Vector3(0, L * 0.5, 0.0)
		_motes.direction = Vector3(0, 0, 1)
		_motes.gravity = Vector3.ZERO
		_motes.initial_velocity_min = 0.1
		_motes.initial_velocity_max = 0.3
		_motes.color = COLORS["zero"]
		root.add_child(_motes)


func _update_view(_delta: float) -> void:
	var m := mode_at(t)
	var nxt := upcoming(t)
	var blink := fmod(t, 0.24) < 0.12
	var show := nxt if nxt != "" and blink else m
	var c: Color = COLORS.get(show, Color.WHITE)
	_floor_mat.set_shader_parameter("color", c)
	_floor_mat.set_shader_parameter("strength", 0.38 if inside else 0.22)
	# Полосы бегут по направлению гравитации (для боковых — быстрее)
	_floor_mat.set_shader_parameter("speed", 2.5 if m in ["left", "right"] else 0.6)
	for am in _arch_mats:
		am.emission = c
		am.emission_energy_multiplier = 1.2 + 1.6 * maxf(0.0, sin(t * 5.0)) + (1.0 if inside else 0.0)
	for l in _labels:
		l.text = _sign_text(show)
		l.modulate = c.lightened(0.55)


static func _sign_text(mode: String) -> String:
	match mode:
		"invert":
			return Loc.t("SIGN_INVERSION")
		"zero":
			return Loc.t("STATUS_ZERO_G")
	return ARROWS.get(mode, "")
