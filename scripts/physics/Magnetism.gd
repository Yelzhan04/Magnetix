@tool
class_name Magnetism
extends RefCounted
## Общие константы магнитной системы: полюса, цвета, группа поверхностей.

enum Pole { BLUE, RED, NEUTRAL }

const GROUP := &"magnetic_surface"

const COLOR_BLUE := Color("2ea8ff")
const COLOR_RED := Color("ff3b5c")
const COLOR_NEUTRAL := Color("7d869c")
const COLOR_HAZARD := Color("ffd23f")

# Слои физики
const LAYER_WORLD := 1
const LAYER_PLAYER := 2
const LAYER_HAZARD := 4


## Цвет полюса в текущем стиле трассы.
static func pole_color(p: int) -> Color:
	return TrackStyles.current().pole_color(p)


static func style() -> TrackStyle:
	return TrackStyles.current()


## Буква полярности шара: N притягивается к синему, S — к красному.
static func pole_letter(p: int) -> String:
	match p:
		Pole.BLUE:
			return "N"
		Pole.RED:
			return "S"
	return ""


## "blue"/"N" → BLUE, "red"/"S" → RED, "neutral" → NEUTRAL, иначе -1.
static func pole_from_string(s: String) -> int:
	match s.to_lower():
		"blue", "n":
			return Pole.BLUE
		"red", "s":
			return Pole.RED
		"neutral":
			return Pole.NEUTRAL
	return -1


static func opposite(p: int) -> int:
	return Pole.RED if p == Pole.BLUE else Pole.BLUE


# --- Общие визуальные ресурсы (создаются один раз) ---------------------------

static var _glow_tex: Texture2D
static var _band_tex: Texture2D
static var _add_mat: CanvasItemMaterial


## Шрифт текущего стиля нужной насыщенности (100–900).
static func font(weight: int = 700) -> Font:
	return TrackStyles.current().font(weight)


## Мягкое круглое свечение (белое, красится через modulate).
static func glow_texture() -> Texture2D:
	if _glow_tex == null:
		var g := Gradient.new()
		g.offsets = PackedFloat32Array([0.0, 0.25, 0.6, 1.0])
		g.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.45), Color(1, 1, 1, 0.1), Color(1, 1, 1, 0)])
		var t := GradientTexture2D.new()
		t.gradient = g
		t.fill = GradientTexture2D.FILL_RADIAL
		t.fill_from = Vector2(0.5, 0.5)
		t.fill_to = Vector2(1.0, 0.5)
		t.width = 128
		t.height = 128
		_glow_tex = t
	return _glow_tex


## Полоса свечения: яркая в центре по X, гаснет к краям.
static func band_texture() -> Texture2D:
	if _band_tex == null:
		var g := Gradient.new()
		g.offsets = PackedFloat32Array([0.0, 0.5, 1.0])
		g.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
		var t := GradientTexture2D.new()
		t.gradient = g
		t.width = 64
		t.height = 4
		_band_tex = t
	return _band_tex


## Аддитивное смешивание для неонового свечения.
static func additive() -> CanvasItemMaterial:
	if _add_mat == null:
		_add_mat = CanvasItemMaterial.new()
		_add_mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	return _add_mat


## Дочерний узел для аддитивного свечения; рисует через callback.
static func make_fx_layer(parent: CanvasItem, draw_cb: Callable, z: int = 0) -> Node2D:
	var fx := Node2D.new()
	fx.material = TrackStyles.current().fx_material()
	fx.z_index = z
	fx.draw.connect(draw_cb)
	parent.add_child(fx, false, Node.INTERNAL_MODE_FRONT)
	return fx
