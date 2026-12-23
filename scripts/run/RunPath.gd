class_name RunPath
extends RefCounted
## INFINITE RUN: ось бесконечной трассы. Трасса — это кривая в 3D, записанная точками через STEP
## метров в кольцевой буфер: место, повороты, ширина, просвет развилки, дыры в полотне, миры.
## Всё в режиме живёт в координатах дороги (s — путь вдоль трассы, x — вбок от оси), поэтому шар
## и препятствия не могут съехать с полотна, как бы оно ни изгибалось.
## Тот же буфер лежит в текстуре: по ней шейдеры гнут полотно и декор (shaders/run_path.gdshaderinc).
##
## Оси как во всей игре: X — вправо, Y — вперёд, Z — вверх.

const STEP := 0.5
const N := 1024                # точек в буфере: 512 м, из них видно около 120
const LANE := 1.9              # ширина полосы
const EDGE := 0.25             # обочина за крайней полосой
const REBASE := 1200.0         # дальше этого от нуля мир сдвигается обратно (точность float)

var pos := PackedVector3Array()
var ang := PackedVector3Array()      # курс, тангаж, крен (вместе с «бочкой»)
var twist := PackedFloat32Array()    # только «бочка»: камера крутится вместе с ней
var hw := PackedFloat32Array()       # половина ширины полотна без просвета
var gap := PackedFloat32Array()      # половина просвета между рукавами развилки
var lanes := PackedInt32Array()
var lift := PackedVector2Array()     # высота левого и правого рукава
var hole := PackedInt32Array()       # биты полос, где полотна нет
var light := PackedInt32Array()      # биты полос, отмеченных светом
## «Меньше движения»: дорога не переворачивается. Правила живут в координатах дороги и не меняются.
static var flat := false
var wa := PackedInt32Array()
var wb := PackedInt32Array()
var wt := PackedFloat32Array()

## Номер следующей точки (с начала забега).
var head := 0
var tex: ImageTexture

var _buf := PackedFloat32Array()
var _img: Image
var _dirty := false
var _p := Vector3.ZERO
var _yaw := 0.0
var _hw := 0.0
var _z := 0.0


func _init() -> void:
	pos.resize(N)
	ang.resize(N)
	twist.resize(N)
	hw.resize(N)
	gap.resize(N)
	lanes.resize(N)
	lift.resize(N)
	hole.resize(N)
	light.resize(N)
	wa.resize(N)
	wb.resize(N)
	wt.resize(N)
	_buf.resize(N * 16)
	reset()


func reset() -> void:
	head = 0
	_p = Vector3.ZERO
	_yaw = 0.0
	_z = 0.0
	_hw = width_for(3)
	_buf.fill(0.0)
	_dirty = true


static func width_for(n: int) -> float:
	return n * LANE * 0.5 + EDGE


func length() -> float:
	return head * STEP


## Самая старая точка, которая ещё лежит в буфере.
func tail() -> float:
	return maxf(0.0, (head - N + 2) * STEP)


## Курс и высота конца трассы: по ним генератор решает, куда повернуть.
func end_yaw() -> float:
	return wrapf(_yaw, -PI, PI)   # после спирали курс тот же, хотя угол вырос на полный оборот


func end_z() -> float:
	return _z


## Добавить сегмент. Поля (все необязательны, кроме len и n):
##   len — длина, n — полос, turn — поворот (рад), bend — «змейка» туда и обратно (рад),
##   bends — сколько раз «змейка» качнётся, bank — во сколько раз сильнее обычного наклон в повороте,
##   dh — подъём, wave/waves — волны, twist — обороты «бочки», roll0 — с какого оборота она начата, fork — длина съезда развилки,
##   lift — высота рукавов [лево, право], wa/wb/mix — мир и плавная смена на другой мир.
func append(sec: Dictionary) -> void:
	var count := int(round(float(sec["len"]) / STEP))
	var ln := count * STEP
	sec["s0"] = length()
	sec["len"] = ln
	var n := int(sec["n"])
	var n0 := lanes[(head - 1 + N) % N] if head > 0 else n
	var hw0 := _hw
	var hw1 := width_for(n)
	# чем сильнее меняется ширина, тем длиннее переход: край дороги нигде не ломается
	sec["blend"] = minf(ln, maxf(14.0, absf(hw1 - hw0) * 8.0))
	var blend := float(sec["blend"]) / ln
	var yaw0 := _yaw
	var turn := float(sec.get("turn", 0.0))
	var bend := float(sec.get("bend", 0.0))
	var bends := float(sec.get("bends", 1.0))
	var bank := float(sec.get("bank", 1.0))
	var dh := float(sec.get("dh", 0.0))
	var wave := float(sec.get("wave", 0.0))
	var waves := float(sec.get("waves", 2.0))
	var spins := float(sec.get("twist", 0.0))
	var roll0 := float(sec.get("roll0", 0.0))
	var fork := float(sec.get("fork", 0.0))
	var arms: Array = sec.get("lift", [0.0, 0.0])
	var gap_max := float(sec.get("gap", 0.0))
	var before := _shape(0.0, dh, wave, waves)
	var yaw_was := yaw0
	for k in count:
		var u := float(k + 1) / count
		var i := head % N
		var yaw := yaw0 + turn * ease_in_out(u) + bend * (0.5 - 0.5 * cos(TAU * u) if bends == 1.0 else sin(TAU * bends * u) * sin(PI * u))
		var h := _shape(u, dh, wave, waves)
		var pitch := atan((h - before) / STEP)
		before = h
		var mid := (yaw + yaw_was) * 0.5
		var curve := (yaw - yaw_was) / STEP
		yaw_was = yaw
		pos[i] = _p
		var tw := 0.0 if flat else TAU * (roll0 + spins * ease_in_out(u))
		ang[i] = Vector3(yaw, pitch, clampf(curve * 6.5 * bank, -0.42 * bank, 0.42 * bank) + tw)
		twist[i] = tw
		_p += Vector3(sin(mid) * cos(pitch), cos(mid) * cos(pitch), sin(pitch)) * STEP
		_z += sin(pitch) * STEP
		var w := smoothstep(0.0, 1.0, minf(1.0, u / blend))
		_hw = lerpf(hw0, hw1, w)
		hw[i] = _hw
		lanes[i] = n if w >= 0.5 else n0
		var g := 0.0
		var at := u * ln
		if fork > 0.0:
			g = smoothstep(0.0, 1.0, minf(1.0, (at - float(sec["split"])) / fork)) if at > float(sec["split"]) else 0.0
			g *= 1.0 - smoothstep(0.0, 1.0, clampf((at - (ln - fork)) / fork, 0.0, 1.0))
			if k == count - 1:
				g = 0.0
		gap[i] = g * gap_max
		lift[i] = Vector2(float(arms[0]), float(arms[1])) * g
		hole[i] = 0
		light[i] = 0
		wa[i] = int(sec["wa"])
		wb[i] = int(sec.get("wb", sec["wa"]))
		wt[i] = u if sec.has("mix") else 0.0
		_write(i)
		head += 1
	_yaw = yaw0 + turn


func _shape(u: float, dh: float, wave: float, waves: float) -> float:
	return dh * ease_in_out(u) + wave * sin(TAU * waves * u) * sin(PI * u)


## Плавный старт и финиш: на стыках сегментов нет излома ни курса, ни наклона.
static func ease_in_out(u: float) -> float:
	return u * u * (3.0 - 2.0 * u)


## Убрать полотно на полосах mask между путями a и b.
func cut(a: float, b: float, mask: int) -> void:
	for k in range(int(ceilf(a / STEP)), int(floorf(b / STEP))):
		if k >= head - N and k < head:
			hole[k % N] |= mask
			_mask(k % N)
	_dirty = true


## Отметить полосы mask светом между путями a и b.
func shine(a: float, b: float, mask: int) -> void:
	for k in range(maxi(0, int(ceilf(a / STEP))), int(floorf(b / STEP))):
		if k >= head - N and k < head:
			light[k % N] |= mask
			_mask(k % N)
	_dirty = true


## Дыры и свет едут в шейдер одним числом: младшие 8 бит — дыры, старшие — свет.
func _mask(i: int) -> void:
	_buf[(N * 2 + i) * 4 + 3] = float(hole[i] + light[i] * 256)


func _write(i: int) -> void:
	var o := i * 4
	_buf[o] = pos[i].x
	_buf[o + 1] = pos[i].y
	_buf[o + 2] = pos[i].z
	_buf[o + 3] = hw[i]
	o += N * 4
	_buf[o] = ang[i].x
	_buf[o + 1] = ang[i].y
	_buf[o + 2] = ang[i].z
	_buf[o + 3] = gap[i]
	o += N * 4
	_buf[o] = lift[i].x
	_buf[o + 1] = lift[i].y
	_buf[o + 2] = float(lanes[i])
	_buf[o + 3] = float(hole[i] + light[i] * 256)
	o += N * 4
	_buf[o] = float(wa[i])
	_buf[o + 1] = float(wb[i])
	_buf[o + 2] = wt[i]
	_buf[o + 3] = twist[i]
	_dirty = true


## Отправить буфер в текстуру (раз в кадр, если что-то изменилось).
func upload() -> void:
	if not _dirty:
		return
	_dirty = false
	if _img == null:
		_img = Image.create_from_data(N, 4, false, Image.FORMAT_RGBAF, _buf.to_byte_array())
		tex = ImageTexture.create_from_image(_img)
		return
	_img.set_data(N, 4, false, Image.FORMAT_RGBAF, _buf.to_byte_array())
	tex.update(_img)


## Сдвинуть весь мир на -by (раз в ~километр), чтобы координаты не росли бесконечно.
func shift(by: Vector3) -> void:
	_p -= by
	for i in N:
		pos[i] -= by
		_buf[i * 4] = pos[i].x
		_buf[i * 4 + 1] = pos[i].y
		_buf[i * 4 + 2] = pos[i].z
	_dirty = true


# --- Чтение -------------------------------------------------------------------------

func _i(s: float) -> int:
	return clampi(int(floorf(s / STEP)), maxi(0, head - N), maxi(0, head - 1))


## Рамка дороги в точке s: начало на оси, X — вправо, Y — вперёд, Z — вверх.
## roll_k — доля крена (камера кренится слабее дороги), «бочка» учитывается целиком.
func frame(s: float, roll_k: float = 1.0) -> Transform3D:
	var a := _i(s)
	var b := mini(a + 1, head - 1)
	var f := clampf(s / STEP - a, 0.0, 1.0)
	var ia := a % N
	var ib := b % N
	var e := ang[ia].lerp(ang[ib], f)
	var tw := lerpf(twist[ia], twist[ib], f)
	if absf(twist[ib] - twist[ia]) > 1.0:   # конец «бочки»: 2π и 0 — одно и то же
		tw = twist[ia]
		e.z = ang[ia].z
	return Transform3D(axes(e.x, e.y, (e.z - tw) * roll_k + tw), pos[ia].lerp(pos[ib], f))


static func axes(yaw: float, pitch: float, roll: float) -> Basis:
	var fwd := Vector3(sin(yaw) * cos(pitch), cos(yaw) * cos(pitch), sin(pitch))
	var right := Vector3(cos(yaw), -sin(yaw), 0.0)
	var up := right.cross(fwd)
	return Basis(right * cos(roll) - up * sin(roll), fwd, up * cos(roll) + right * sin(roll))


func lane_count(s: float) -> int:
	return lanes[_i(s) % N]


func gap_at(s: float) -> float:
	return gap[_i(s) % N]


func half_width(s: float) -> float:
	return hw[_i(s) % N]


## Середина полосы (полосы считаются слева, с нуля).
func lane_x(s: float, lane: int) -> float:
	var i := _i(s)
	var j := mini(i + 1, head - 1)
	var n := lanes[i % N]
	var x := (lane - (n - 1) * 0.5) * LANE
	var g := lerpf(gap[i % N], gap[j % N], clampf(s / STEP - i, 0.0, 1.0))
	return x + (g if x > 0.0 else -g)


func nearest_lane(s: float, x: float, bias: float = 0.0) -> int:
	var n := lane_count(s)
	var best := 0
	var d := INF
	for l in n:
		var k := absf(lane_x(s, l) - x - bias * 0.01)
		if k < d:
			d = k
			best = l
	return best


## Высота полотна над осью: у рукавов развилки она разная.
func surface(s: float, x: float) -> float:
	var i := _i(s)
	var j := mini(i + 1, head - 1)
	var h := lift[i % N].lerp(lift[j % N], clampf(s / STEP - i, 0.0, 1.0))
	return h.x if x < 0.0 else h.y


func is_hole(s: float, lane: int) -> bool:
	return (hole[_i(s) % N] >> lane) & 1 == 1


## Мир в точке s: индексы «откуда», «куда» и доля смены 0..1.
func world(s: float) -> Array:
	var i := _i(s) % N
	return [wa[i], wb[i], wt[i]]


## Точка полотна (x вбок, z над ним) с положением предмета: лицом назад, к игроку.
func place(s: float, x: float, z: float = 0.0) -> Transform3D:
	var f := frame(s)
	f.origin += f.basis.x * x + f.basis.z * (z + surface(s, x))
	return f


## Ящик, в который помещается кусок трассы: движок отсекает по нему невидимые куски.
func bounds(s0: float, s1: float, side: float, up: float) -> AABB:
	var box := AABB(frame(s0).origin, Vector3.ZERO)
	var s := s0
	while s < s1:
		s = minf(s + 3.0, s1)
		box = box.expand(frame(s).origin)
	return box.grow(maxf(side, up))
